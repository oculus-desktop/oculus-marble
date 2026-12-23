/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// Whether an app should show its AI features at all. The setting is global and per user (com.oculusdesktop.ai, key
// "enabled", changed in AI Settings; Family turns it off for a child account). When AI is off, `available` is false and
// the app leaves its AI buttons, menu items and panes out of sight: nothing says they exist. It starts false, so nothing
// flashes up before the answer is known.
//
// A supervised account has a second lock the account cannot change: Family writes what a parent allows to a root-owned
// file, /var/lib/oculus-family-ai/<uid> (one feature per line). When the file exists and does not list "ask", AI is off
// here whatever the setting says. The model service applies the same rule.
//
// A native app reads the setting directly and follows a change at once. A Flatpak has no such schema, so it asks the model
// service (over the socket it already uses) and re-asks when the window gets focus (call refresh ()) and every 30 s.
//
//     AiGate.get_default ().bind_property ("available", ask_button, "visible", BindingFlags.SYNC_CREATE);
public class AiGate : Object {
    public bool available { get; private set; default = false; }

    private static AiGate? instance = null;

    // One gate for the whole app
    public static unowned AiGate get_default () {
        if (instance == null) {
            instance = new AiGate ();
        }
        return instance;
    }

    private ModelsClient client;
    private GLib.Settings? settings = null;
    private uint poll = 0;
    private bool checking = false;

    public AiGate (ModelsClient? client = null) {
        this.client = client ?? new ModelsClient ();
        var source = SettingsSchemaSource.get_default ();
        if (client == null && Environment.get_variable ("OCULUS_MODELS_SOCKET") == null && source != null
            && source.lookup ("com.oculusdesktop.ai", true) != null) {
            settings = new GLib.Settings ("com.oculusdesktop.ai");
            settings.changed["enabled"].connect (refresh);
        }
        refresh ();
        // The policy file is not watched, so a native app looks again too
        poll = Timeout.add_seconds (30, () => {
            refresh ();
            return Source.CONTINUE;
        });
    }

    // Whether a parent has left chat and Ask on for this account (true when no parent restricts it)
    public static bool parent_allows_ask () {
        var dir = Environment.get_variable ("OCULUS_AI_POLICY_DIR") ?? "/var/lib/oculus-family-ai";
        string text;
        try {
            FileUtils.get_contents (Path.build_filename (dir, ((uint) Posix.getuid ()).to_string ()), out text);
        } catch (FileError e) {
            return e.code == FileError.NOENT;
        }
        foreach (var line in text.split ("\n")) {
            if (line.strip () == "ask") {
                return true;
            }
        }
        return false;
    }

    ~AiGate () {
        if (poll != 0) Source.remove (poll);
    }

    public void refresh () {
        if (settings != null) {
            available = settings.get_boolean ("enabled") && parent_allows_ask ();
            return;
        }
        if (checking) return;
        checking = true;
        client.is_enabled.begin (null, (obj, res) => {
            available = client.is_enabled.end (res);
            checking = false;
        });
    }
}

}
