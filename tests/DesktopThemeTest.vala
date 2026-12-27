/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// Marble.DesktopTheme against a stand-in settings portal on a bus of the test's own

[DBus (name = "org.freedesktop.portal.Settings")]
public class FakePortal : Object {
    public string theme = "tokyo";

    public signal void setting_changed (string namespace_, string key, Variant value);

    [DBus (name = "Read")]
    public Variant read_setting (string namespace_, string key) throws DBusError, IOError {
        if (namespace_ != "io.elementary.settings-daemon.interface" || key != "theme") {
            throw new DBusError.FAILED ("Requested setting not found");
        }
        // As the real portal does: a variant inside the reply's variant
        return new Variant.variant (new Variant.string (theme));
    }
}

private class Fixture {
    public GLib.TestDBus bus;
    public FakePortal portal = new FakePortal ();
    private MainContext context = new MainContext ();
    private MainLoop loop;
    private Thread<void*> thread;
    private DBusConnection? connection = null;

    public Fixture () {
        bus = new GLib.TestDBus (GLib.TestDBusFlags.NONE);
        bus.up ();

        // The reader calls synchronously, so the portal answers from a thread of its own
        loop = new MainLoop (context);
        var ready = new AsyncQueue<string> ();
        thread = new Thread<void*> ("portal", () => {
            context.push_thread_default ();
            try {
                connection = new DBusConnection.for_address_sync (
                    bus.get_bus_address (),
                    DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION
                );
                connection.register_object ("/org/freedesktop/portal/desktop", portal);
                connection.call_sync (
                    "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName",
                    new Variant ("(su)", "org.freedesktop.portal.Desktop", 4), null, DBusCallFlags.NONE, -1
                );
            } catch (Error e) {
                error (e.message);
            }
            ready.push ("ready");
            loop.run ();
            context.pop_thread_default ();
            return null;
        });
        ready.pop ();
    }

    public void announce (string namespace_, string key, Variant value) {
        try {
            connection.emit_signal (
                null, "/org/freedesktop/portal/desktop", "org.freedesktop.portal.Settings", "SettingChanged",
                new Variant ("(ssv)", namespace_, key, value)
            );
            connection.flush_sync ();
        } catch (Error e) {
            error (e.message);
        }
    }

    public void down () {
        loop.quit ();
        thread.join ();
        try {
            connection.close_sync ();
        } catch (Error e) {
            error (e.message);
        }
        connection = null;
        // The shared connection the reader used outlives this bus
        bus.stop ();
    }
}

private static void settle () {
    var end = get_monotonic_time () + 300 * TimeSpan.MILLISECOND;
    while (get_monotonic_time () < end) {
        MainContext.default ().iteration (false);
        Thread.usleep (5000);
    }
}

private static void test_reads_and_follows () {
    var fixture = new Fixture ();
    var theme = new Marble.DesktopTheme ();
    assert_cmpstr (theme.name, CompareOperator.EQ, Marble.DesktopTheme.TOKYO);

    var changes = 0;
    theme.notify["name"].connect (() => changes++);

    fixture.announce ("io.elementary.settings-daemon.interface", "theme", new Variant.string ("stained-glass"));
    settle ();
    assert_cmpstr (theme.name, CompareOperator.EQ, Marble.DesktopTheme.STAINED_GLASS);
    assert_cmpint (changes, CompareOperator.EQ, 1);

    // The same again, another key and another namespace change nothing
    fixture.announce ("io.elementary.settings-daemon.interface", "theme", new Variant.string ("stained-glass"));
    fixture.announce ("io.elementary.settings-daemon.interface", "accent", new Variant.string ("tokyo"));
    fixture.announce ("org.example", "theme", new Variant.string ("tokyo"));
    settle ();
    assert_cmpstr (theme.name, CompareOperator.EQ, Marble.DesktopTheme.STAINED_GLASS);
    assert_cmpint (changes, CompareOperator.EQ, 1);

    // A theme from a newer desktop, or a value of the wrong type, looks like Watson
    fixture.announce ("io.elementary.settings-daemon.interface", "theme", new Variant.string ("holmes"));
    settle ();
    assert_cmpstr (theme.name, CompareOperator.EQ, Marble.DesktopTheme.WATSON);
    fixture.announce ("io.elementary.settings-daemon.interface", "theme", new Variant.string ("tokyo"));
    settle ();
    fixture.announce ("io.elementary.settings-daemon.interface", "theme", new Variant.boolean (true));
    settle ();
    assert_cmpstr (theme.name, CompareOperator.EQ, Marble.DesktopTheme.WATSON);

    fixture.down ();
}

private static void test_watson_without_a_setting () {
    // No bus at all, as in a bare test or build environment
    Environment.set_variable ("DBUS_SESSION_BUS_ADDRESS", "unix:path=/nonexistent", true);
    var theme = Marble.DesktopTheme.get_default ();
    assert_cmpstr (theme.name, CompareOperator.EQ, Marble.DesktopTheme.WATSON);
    assert_true (theme == Marble.DesktopTheme.get_default ());
}

public static int main (string[] args) {
    Test.init (ref args);

    // Each case in a process of its own: GLib keeps one session bus connection for the life of a process
    Test.add_func ("/desktop-theme/reads-and-follows", () => {
        if (Test.subprocess ()) {
            test_reads_and_follows ();
            return;
        }
        Test.trap_subprocess (null, 30 * TimeSpan.SECOND, TestSubprocessFlags.STDERR);
        Test.trap_assert_passed ();
    });
    Test.add_func ("/desktop-theme/watson-without-a-setting", () => {
        if (Test.subprocess ()) {
            test_watson_without_a_setting ();
            return;
        }
        Test.trap_subprocess (null, 30 * TimeSpan.SECOND, TestSubprocessFlags.STDERR);
        Test.trap_assert_passed ();
    });

    return Test.run ();
}
