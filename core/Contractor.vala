/*
 * SPDX-License-Identifier: LGPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop Project
 */

// The system's actions on files (Contractor), arranged the way a context menu shows them. Files does the same;
// Granite's proxy carries neither the submenus nor where an action applies.

namespace Marble {

private struct ContractData {
    string id;
    string name;
    string description;
    string icon;
    string submenu;
}

[DBus (name = "io.elementary.Contractor")]
private interface ContractorService : Object {
    public abstract ContractData[] get_contract_entries_by_mimelist_and_file_size (
        string[] mime_types, int64 file_size
    ) throws GLib.Error;
    // Also leaves out actions that do not apply where the items are (Oculus's Contractor)
    public abstract ContractData[] get_contract_entries_for_uris (
        string[] uris, string[] mime_types, int64 file_size
    ) throws GLib.Error;
    public abstract void execute_with_uri_list (string id, string[] uris) throws GLib.Error;
}

/**
 * One line of the menu: an action, or a submenu holding more of them.
 */
public class ContractorEntry : Object {
    /** What {@link Contractor.execute} takes; empty for a submenu */
    public string id { get; construct; }
    public string name { get; construct; }
    public string description { get; construct; }
    public string icon { get; construct; }
    /** The entries of a submenu, or null for an action */
    public GenericArray<ContractorEntry>? children { get; construct; }

    internal ContractorEntry (string id, string name, string description, string icon,
                              GenericArray<ContractorEntry>? children = null) {
        Object (id: id, name: name, description: description, icon: icon, children: children);
    }
}

/**
 * Asks Contractor what can be done with some files, and does it. A sandboxed app needs
 * --talk-name=io.elementary.Contractor.
 */
public class Contractor : Object {
    private ContractorService? service = null;

    private ContractorService connect_service () throws Error {
        if (service == null) {
            service = Bus.get_proxy_sync (BusType.SESSION, "io.elementary.Contractor", "/io/elementary/contractor");
        }

        return service;
    }

    /**
     * The actions that apply to every one of the files, as the top level of a menu.
     * Files that cannot be read are left out of the question.
     */
    public GenericArray<ContractorEntry> get_entries (File[] files) throws Error {
        var entries = new GenericArray<ContractorEntry> ();
        string[] uris = {};
        string[] mime_types = {};
        foreach (unowned var file in files) {
            try {
                var info = file.query_info (FileAttribute.STANDARD_CONTENT_TYPE, FileQueryInfoFlags.NONE);
                unowned var type = info.get_content_type ();
                if (type != null) {
                    uris += file.get_uri ();
                    mime_types += ContentType.get_mime_type (type) ?? type;
                }
            } catch (Error e) {
                debug ("%s: %s", file.get_uri (), e.message);
            }
        }

        if (uris.length == 0) {
            return entries;
        }

        var contractor = connect_service ();
        ContractData[] contracts;
        try {
            contracts = contractor.get_contract_entries_for_uris (uris, mime_types, -1);
        } catch (DBusError.UNKNOWN_METHOD e) {
            // A Contractor still running from before an update
            contracts = contractor.get_contract_entries_by_mimelist_and_file_size (mime_types, -1);
        }

        var submenus = new HashTable<string, ContractorEntry> (str_hash, str_equal);
        foreach (unowned var contract in contracts) {
            var entry = new ContractorEntry (contract.id, contract.name, contract.description, contract.icon);
            if (contract.submenu == "") {
                entries.add (entry);
            } else {
                submenu (entries, submenus, contract.submenu).children.add (entry);
            }
        }

        return entries;
    }

    // The submenu for a "Parent/Child" path, made where its first entry is listed
    private static ContractorEntry submenu (GenericArray<ContractorEntry> top,
                                            HashTable<string, ContractorEntry> submenus, string path) {
        var existing = submenus[path];
        if (existing != null) {
            return existing;
        }

        var slash = path.last_index_of_char ('/');
        var entry = new ContractorEntry ("", path.substring (slash + 1), "", "",
                                         new GenericArray<ContractorEntry> ());
        if (slash > 0) {
            submenu (top, submenus, path.substring (0, slash)).children.add (entry);
        } else {
            top.add (entry);
        }

        submenus[path] = entry;
        return entry;
    }

    /**
     * Runs the action with this id on the files.
     */
    public void execute (string id, File[] files) throws Error {
        string[] uris = {};
        foreach (unowned var file in files) {
            uris += file.get_uri ();
        }

        connect_service ().execute_with_uri_list (id, uris);
    }
}

}
