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
// and which of those the person has agreed to for good ("Don't ask again for this app"). They live in com.oculusdesktop.ai
// (`app-models`, `cloud-policy` and `cloud-consent`, dictionaries from the app's ID) so AI Settings can show and change
// them. An app whose sandbox has no such schema keeps the choices in its own settings folder instead, and always starts
// from the defaults (Ask each time, nothing agreed to).
public class ModelPrefs : Object {
    public string app_id { get; construct; }

    // The choices changed (here or in AI Settings)
    public signal void changed ();

    private GLib.Settings? settings = null;
    private KeyFile file = new KeyFile ();
    private string? path = null;

    // `path` names the keyfile to use instead of GSettings, for tests and for sandboxes without the schema
    public ModelPrefs (string app_id, string? path = null) {
        Object (app_id: app_id);
        if (path == null && Environment.get_variable ("OCULUS_MODELS_SOCKET") == null) {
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

    // The model id the person picked for this app, or null when they never did
    public string? chosen_model () {
        return read ("app-models", "model");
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
        var all = (read ("cloud-consent", "origins") ?? "").split (",");
        if (origin in all) return;
        var text = (read ("cloud-consent", "origins") ?? "");
        write ("cloud-consent", "origins", text == "" ? origin : text + "," + origin);
    }

    public void forget_consent () {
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

    // One dictionary of the schema holds every app's value, keyed by the app's ID
    private string? read (string group, string key) {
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
}

}
