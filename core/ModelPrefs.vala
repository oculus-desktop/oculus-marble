/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// What a model that runs somewhere else may do for an app. "ask": each time one is picked, the person is shown what would
// leave the computer and agrees. "never": the app does not use models that leave the computer.
public enum CloudPolicy {
    ASK,
    NEVER;

    public string to_string () {
        return this == NEVER ? "never" : "ask";
    }

    public static CloudPolicy from_string (string? text) {
        return text == "never" ? NEVER : ASK;
    }
}

// The person's choices about models, kept per app: which model an app asks, how it treats models that leave the computer,
// and which of those the person has agreed to for good ("Don't ask again for this app"). Where they live, in this order:
//  1. The model service (/oculus/v1/prefs), which keeps them in com.oculusdesktop.ai. A sandboxed app sees the same choices
//     AI Settings shows; the service lets it change only its own model and agreed origins, not the policy.
//  2. com.oculusdesktop.ai itself (`app-models`, `cloud-policy`, `cloud-consent`), when the service is older or not running.
//  3. A file in the app's own settings folder, when there is no such schema. It always starts from the defaults (Ask each
//     time, nothing agreed to).
public class ModelPrefs : Object {
    public string app_id { get; construct; }

    // The choices changed (here or in AI Settings)
    public signal void changed ();

    private GLib.Settings? settings = null;
    private KeyFile file = new KeyFile ();
    private string? path = null;
    private string? socket = null;
    // What the service last said about this app
    private string svc_model = "";
    private string svc_policy = "ask";
    private string svc_consent = "";

    // `path` names the keyfile to use instead of anything else, for tests. `socket` names the service's socket instead of the
    // default one (OCULUS_MODELS_SOCKET).
    public ModelPrefs (string app_id, string? path = null, string? socket = null) {
        Object (app_id: app_id);
        if (path == null) {
            var sock = socket ?? Environment.get_variable ("OCULUS_MODELS_SOCKET")
                ?? Path.build_filename (Environment.get_user_runtime_dir (), "oculus-models", "api.sock");
            this.socket = sock;
            if (reload_from_service ()) return;
            this.socket = null;
            var source = SettingsSchemaSource.get_default ();
            if (source != null && source.lookup ("com.oculusdesktop.ai", true) != null) {
                settings = new GLib.Settings ("com.oculusdesktop.ai");
                foreach (var key in new string[] { "app-models", "cloud-policy", "cloud-consent" }) {
                    settings.changed[key].connect (() => changed ());
                }
                return;
            }
        }
        this.path = path ?? Path.build_filename (Environment.get_user_config_dir (), "marble", "model-prefs.ini");
        try {
            file.load_from_file (this.path, KeyFileFlags.NONE);
        } catch (Error e) {
            // Nothing saved yet
        }
    }

    // Reads the choices again (AI Settings may have changed them). Says nothing when they are the same.
    public void reload () {
        if (socket != null) reload_from_service ();
    }

    // One request to the service over its Unix socket. The answer is small, and the socket is the user's own, so this
    // does not wait on anything slow. Returns the status, or 0 when the service is not there.
    private uint request (string method, string? body, out string reply) {
        reply = "";
        try {
            var client = new SocketClient ();
            var conn = client.connect (new UnixSocketAddress (socket));
            var data = body ?? "";
            var head = "%s /oculus/v1/prefs?app=%s HTTP/1.0\r\nHost: localhost\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n"
                .printf (method, Uri.escape_string (app_id, null, false), data.length);
            conn.output_stream.write_all ((head + data).data, null);
            var input = new DataInputStream (conn.input_stream);
            var status_line = input.read_line (null);
            if (status_line == null) return 0;
            var parts = status_line.split (" ");
            uint status = parts.length > 1 ? (uint) int.parse (parts[1]) : 0;
            string? line;
            while ((line = input.read_line (null)) != null && line.strip () != "") {
                // Headers are not needed
            }
            var sb = new StringBuilder ();
            while ((line = input.read_line (null)) != null) sb.append (line);
            reply = sb.str;
            conn.close ();
            return status;
        } catch (Error e) {
            return 0;
        }
    }

    private bool apply_service_reply (string text) {
        try {
            var o = Json.from_string (text).get_object ();
            svc_model = o.get_string_member ("model");
            svc_policy = o.get_string_member ("policy");
            var all = new string[0];
            foreach (var n in o.get_array_member ("consent").get_elements ()) all += n.get_string ();
            svc_consent = string.joinv (",", all);
            return true;
        } catch (Error e) {
            return false;
        }
    }

    private bool reload_from_service () {
        string reply;
        return request ("GET", null, out reply) == 200 && apply_service_reply (reply);
    }

    // The model id the person picked for this app, or null when they never did
    public string? chosen_model () {
        var m = read ("app-models", "model");
        return m == "" ? null : m;
    }

    public void choose_model (string model_id) {
        write ("app-models", "model", model_id);
    }

    public CloudPolicy cloud_policy () {
        return CloudPolicy.from_string (read ("cloud-policy", "policy"));
    }

    public void set_cloud_policy (CloudPolicy policy) {
        write ("cloud-policy", "policy", policy.to_string ());
    }

    // Whether the person has agreed for good to this app using models of this origin ("cloud:anthropic", "paired:Workshop PC")
    public bool consented (string origin) {
        return origin in (read ("cloud-consent", "origins") ?? "").split (",");
    }

    public void remember_consent (string origin) {
        if (socket != null) {
            send ("{\"consent_add\":%s}".printf (Json.to_string (new Json.Node.alloc ().init_string (origin), false)));
            return;
        }
        var text = (read ("cloud-consent", "origins") ?? "");
        if (origin in text.split (",")) return;
        write ("cloud-consent", "origins", text == "" ? origin : text + "," + origin);
    }

    public void forget_consent () {
        if (socket != null) {
            send ("{\"consent_clear\":true}");
            return;
        }
        write ("cloud-consent", "origins", "");
    }

    // Whether this app may use a model of this origin now. A model on this computer is always allowed; one that leaves it
    // is not when the policy is "never"; with "ask" the app must show the consent sheet first unless `consented`.
    public bool allows (ChatModel model) {
        return model.is_local || cloud_policy () != CloudPolicy.NEVER;
    }

    public bool needs_consent (ChatModel model) {
        return allows (model) && !model.is_local && !consented (model.origin);
    }

    private void send (string json) {
        string reply;
        var status = request ("POST", json, out reply);
        if (status == 200) {
            apply_service_reply (reply);
            changed ();
        } else {
            warning ("Marble: the model service did not take the change (%u)", status);
        }
    }

    // One dictionary of the schema holds every app's value, keyed by the app's ID
    private string? read (string group, string key) {
        if (socket != null) {
            switch (group) {
                case "app-models": return svc_model;
                case "cloud-policy": return svc_policy;
                default: return svc_consent;
            }
        }
        if (settings != null) {
            var map = settings.get_value (group);
            string? value;
            return map.lookup (app_id, "s", out value) ? value : null;
        }
        try {
            return file.get_string (group, app_id + "." + key);
        } catch (Error e) {
            return null;
        }
    }

    private void write (string group, string key, string value) {
        if (socket != null) {
            if (group == "app-models") send ("{\"model\":%s}".printf (quote (value)));
            else if (group == "cloud-policy") send ("{\"policy\":%s}".printf (quote (value)));
            return;
        }
        if (settings != null) {
            var builder = new VariantBuilder (new VariantType ("a{ss}"));
            var map = settings.get_value (group);
            var iter = map.iterator ();
            string k, v;
            while (iter.next ("{ss}", out k, out v)) {
                if (k != app_id) builder.add ("{ss}", k, v);
            }
            if (value != "") builder.add ("{ss}", app_id, value);
            settings.set_value (group, builder.end ());
            return;
        }
        file.set_string (group, app_id + "." + key, value);
        try {
            DirUtils.create_with_parents (Path.get_dirname (path), 0700);
            file.save_to_file (path);
        } catch (Error e) {
            warning ("Marble: could not save %s: %s", path, e.message);
        }
        changed ();
    }

    private static string quote (string text) {
        return Json.to_string (new Json.Node.alloc ().init_string (text), false);
    }
}

}
