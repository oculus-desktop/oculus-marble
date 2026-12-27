/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// Marble.Contractor against a stand-in for the service on a bus of the test's own

public struct FakeContract {
    string id;
    string name;
    string description;
    string icon;
    string submenu;
}

[DBus (name = "io.elementary.Contractor")]
public class FakeContractor : Object {
    public string[] asked_uris = {};
    public string[] asked_types = {};
    public string executed_id = "";
    public string[] executed_uris = {};

    private static FakeContract contract (string id, string name, string submenu) {
        return { id, name, name + " description", "icon-" + id, submenu };
    }

    public FakeContract[] get_contract_entries_by_mimelist_and_file_size (
        string[] mime_types, int64 file_size
    ) throws DBusError, IOError {
        asked_types = mime_types;
        return { contract ("old", "Send Files", "") };
    }

    public FakeContract[] get_contract_entries_for_uris (
        string[] uris, string[] mime_types, int64 file_size
    ) throws DBusError, IOError {
        asked_uris = uris;
        asked_types = mime_types;
        return {
            contract ("zip", "Zip", "Compress To"),
            contract ("history", "File History", ""),
            contract ("xz", "tar.xz", "Compress To"),
            contract ("deep", "Deep", "Compress To/Other"),
        };
    }

    public void execute_with_uri_list (string id, string[] uris) throws DBusError, IOError {
        executed_id = id;
        executed_uris = uris;
    }
}

// A Contractor from before it could be told where the items are
[DBus (name = "io.elementary.Contractor")]
public class OldContractor : Object {
    public FakeContract[] get_contract_entries_by_mimelist_and_file_size (
        string[] mime_types, int64 file_size
    ) throws DBusError, IOError {
        return { { "old", "Send Files", "", "", "" } };
    }
}

// The service answers on a thread, as the client's calls wait for it
private class Server {
    public FakeContractor fake = new FakeContractor ();

    private MainContext context = new MainContext ();
    private MainLoop loop;
    private Thread<void> thread;
    private int ready = 0;

    public Server (string address, bool old = false) {
        loop = new MainLoop (context);
        thread = new Thread<void> ("contractor", () => {
            context.push_thread_default ();
            try {
                var connection = new DBusConnection.for_address_sync (
                    address, DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION
                );
                if (old) {
                    connection.register_object ("/io/elementary/contractor", new OldContractor ());
                } else {
                    connection.register_object ("/io/elementary/contractor", fake);
                }

                Bus.own_name_on_connection (connection, "io.elementary.Contractor", BusNameOwnerFlags.NONE,
                                            () => AtomicInt.set (ref ready, 1));
                loop.run ();
                connection.close_sync ();
            } catch (Error e) {
                error (e.message);
            }

            context.pop_thread_default ();
        });

        while (AtomicInt.get (ref ready) == 0) {
            Thread.usleep (1000);
        }
    }

    public void stop () {
        var source = new IdleSource ();
        source.set_callback (() => {
            loop.quit ();
            return Source.REMOVE;
        });
        source.attach (context);
        thread.join ();
    }
}

private class Fixture {
    public TestDBus bus = new TestDBus (TestDBusFlags.NONE);
    public File file;
    public File missing;

    public Fixture () {
        // Before anything touches a file: that alone connects to the session bus, which would then be the real one
        bus.up ();
        missing = File.new_for_path ("/nonexistent/file.txt");
        try {
            FileIOStream stream;
            file = File.new_tmp ("contractor-XXXXXX.txt", out stream);
            stream.output_stream.write ("text".data);
        } catch (Error e) {
            error (e.message);
        }
    }

    public void down () {
        FileUtils.remove (file.get_path ());
        // Not down (): that waits for the connection, which the client keeps for as long as it lives
        bus.stop ();
    }
}

private void test_menu_and_execute () {
    var fixture = new Fixture ();
    var server = new Server (fixture.bus.get_bus_address ());
    var contractor = new Marble.Contractor ();
    try {
        var entries = contractor.get_entries ({ fixture.file, fixture.missing });
        assert_cmpuint (server.fake.asked_uris.length, CompareOperator.EQ, 1);
        assert_cmpstr (server.fake.asked_uris[0], CompareOperator.EQ, fixture.file.get_uri ());
        assert_cmpstr (server.fake.asked_types[0], CompareOperator.EQ, "text/plain");

        // The submenu stands where its first entry was listed, and holds the rest
        assert_cmpuint (entries.length, CompareOperator.EQ, 2);
        assert_cmpstr (entries[0].name, CompareOperator.EQ, "Compress To");
        assert_cmpstr (entries[0].id, CompareOperator.EQ, "");
        assert_cmpuint (entries[0].children.length, CompareOperator.EQ, 3);
        assert_cmpstr (entries[0].children[0].id, CompareOperator.EQ, "zip");
        assert_cmpstr (entries[0].children[1].id, CompareOperator.EQ, "xz");
        assert_cmpstr (entries[0].children[2].name, CompareOperator.EQ, "Other");
        assert_cmpstr (entries[0].children[2].children[0].id, CompareOperator.EQ, "deep");
        assert_cmpstr (entries[1].name, CompareOperator.EQ, "File History");
        assert_cmpstr (entries[1].icon, CompareOperator.EQ, "icon-history");
        assert_null (entries[1].children);

        contractor.execute ("zip", { fixture.file });
        assert_cmpstr (server.fake.executed_id, CompareOperator.EQ, "zip");
        assert_cmpstr (server.fake.executed_uris[0], CompareOperator.EQ, fixture.file.get_uri ());
    } catch (Error e) {
        error (e.message);
    }

    server.stop ();
    fixture.down ();
}

private void test_nothing_readable () {
    var fixture = new Fixture ();
    try {
        // Nothing to ask about, so nothing is asked: there is no service here to answer
        var entries = new Marble.Contractor ().get_entries ({ fixture.missing });
        assert_cmpuint (entries.length, CompareOperator.EQ, 0);
    } catch (Error e) {
        error (e.message);
    }

    fixture.down ();
}

private void test_older_service () {
    var fixture = new Fixture ();
    var server = new Server (fixture.bus.get_bus_address (), true);
    try {
        var entries = new Marble.Contractor ().get_entries ({ fixture.file });
        assert_cmpuint (entries.length, CompareOperator.EQ, 1);
        assert_cmpstr (entries[0].id, CompareOperator.EQ, "old");
    } catch (Error e) {
        error (e.message);
    }

    server.stop ();
    fixture.down ();
}

// Each case in a process of its own: the session bus connection is shared and lasts as long as the process
private void isolated (string name, owned TestFunc body) {
    Test.add_data_func ("/contractor/" + name, () => {
        if (Test.subprocess ()) {
            body ();
            return;
        }

        Test.trap_subprocess (null, 0, TestSubprocessFlags.DEFAULT);
        Test.trap_assert_passed ();
    });
}

public int main (string[] args) {
    Test.init (ref args);
    isolated ("menu-and-execute", test_menu_and_execute);
    isolated ("nothing-readable", test_nothing_readable);
    isolated ("older-service", test_older_service);
    return Test.run ();
}
