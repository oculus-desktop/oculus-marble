/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// One setting the model may look at and change. The list is a catalogue the system gives the pack: a setting that is not in it
// cannot be named, so the model never reaches an arbitrary key.
public class SettingEntry : Object {
    // "display.night-light"
    public string id { get; construct; }
    // "Night Light"
    public string label { get; construct; }
    public string description { get; construct; default = ""; }
    // "bool" (on, off), "choice" (one of choices), "number" (min to max) or "text"
    public string kind { get; construct; default = "bool"; }
    public string[] choices { get; construct set; default = {}; }
    public double min { get; set; default = 0; }
    public double max { get; set; default = 100; }
    // Changing it needs the person's authorization from the system (polkit), through Contractor, on top of the card
    public bool privileged { get; set; default = false; }

    public SettingEntry (string id, string label, string kind = "bool", string description = "") {
        Object (id: id, label: label, kind: kind, description: description);
    }

    // The value as the settings store keeps it, or throws BAD_ARGUMENTS with what is allowed
    public string validate (string value) throws ToolError {
        var v = value.strip ();
        switch (kind) {
            case "bool":
                var low = v.down ();
                if (low == "on" || low == "true" || low == "yes") return "on";
                if (low == "off" || low == "false" || low == "no") return "off";
                throw new ToolError.BAD_ARGUMENTS ("%s is on or off".printf (label));
            case "choice":
                foreach (var c in choices) {
                    if (c.down () == v.down ()) return c;
                }
                throw new ToolError.BAD_ARGUMENTS ("%s is one of: %s".printf (label, string.joinv (", ", choices)));
            case "number":
                double d;
                if (!double.try_parse (v, out d) || d < min || d > max) {
                    throw new ToolError.BAD_ARGUMENTS ("%s is a number from %s to %s".printf (label, min.to_string (), max.to_string ()));
                }
                return d.to_string ();
            default:
                if (v.length > 200) throw new ToolError.BAD_ARGUMENTS ("%s is too long".printf (label));
                return v;
        }
    }

    public string describe_value (string value) {
        if (kind == "bool") return value == "on" ? _("On") : _("Off");
        return value;
    }
}

// Asks the system whether the person may do something that needs authorization (polkit, through Contractor). The authorization
// dialog is the system's own, and it is the person who answers it.
public interface Authorizer : Object {
    public abstract async bool authorize (string setting_id, string message) throws Error;
}

// What the settings pack needs: the catalogue, the values, and the change.
public interface SettingsProvider : Object {
    public abstract SettingEntry[] entries ();
    public abstract async string read_value (string id) throws Error;
    // Stores a value already validated by the entry. A privileged entry has been authorized before this is called.
    public abstract async void write_value (string id, string value) throws Error;
    // Asked for a privileged setting before it is changed; null means this system has no way to authorize, so it is not changed
    public abstract Authorizer? authorizer { get; }
}

// settings.search, settings.read (read); settings.change (act, undoable). A setting that needs the system's authorization asks
// for it when the person allows the card: the card says so first.
public class SettingsPack : ToolPack {
    public override string id { get { return "settings"; } }

    public override void register_tools (ToolRegistry registry) throws ToolError {
        registry.add (new SettingsTool ("settings.search", "Find settings by what they are called or what they do.",
            "{\"type\":\"object\",\"properties\":{\"query\":{\"type\":\"string\"}},\"required\":[\"query\"]}", ToolTier.READ, { "settings.read" }));
        registry.add (new SettingsTool ("settings.read", "Read the current value of a setting.",
            "{\"type\":\"object\",\"properties\":{\"id\":{\"type\":\"string\"}},\"required\":[\"id\"]}", ToolTier.READ, { "settings.read" }));
        var change = new SettingsTool ("settings.change", "Change a setting. Use settings.search to find its id.",
            "{\"type\":\"object\",\"properties\":{\"id\":{\"type\":\"string\"},\"value\":{\"type\":\"string\"}},\"required\":[\"id\",\"value\"]}",
            ToolTier.ACT, { "settings.write" });
        change.card_style = "settings";
        registry.add (change);
    }
}

class SettingsTool : Tool {
    public override bool undoable { get { return tier == ToolTier.ACT; } }

    public SettingsTool (string name, string description, string schema, ToolTier tier, string[] permissions) {
        Object (name: name, description: description, schema: schema, tier: tier, permissions: permissions);
    }

    private static SettingEntry? find (SettingsProvider settings, string id) {
        foreach (var e in settings.entries ()) {
            if (e.id == id) return e;
        }
        return null;
    }

    private static SettingEntry entry_of (SettingsProvider settings, Json.Object args) throws ToolError {
        if (!args.has_member ("id")) throw new ToolError.BAD_ARGUMENTS ("id is missing");
        var e = find (settings, args.get_string_member ("id"));
        if (e == null) throw new ToolError.BAD_ARGUMENTS ("There is no setting called %s. Use settings.search.".printf (args.get_string_member ("id")));
        return e;
    }

    public override async ToolResult execute (ToolContext ctx, Json.Object args) throws Error {
        var settings = (SettingsProvider) ctx.capability (permissions[0]);
        switch (name) {
            case "settings.search":
                if (!args.has_member ("query")) throw new ToolError.BAD_ARGUMENTS ("query is missing");
                var words = args.get_string_member ("query").down ().split (" ");
                var lines = new GenericArray<string> ();
                foreach (var e in settings.entries ()) {
                    var hay = (e.id + " " + e.label + " " + e.description).down ();
                    bool all = true;
                    foreach (var w in words) {
                        if (w != "" && !hay.contains (w)) all = false;
                    }
                    if (!all) continue;
                    string now;
                    try {
                        now = e.describe_value (yield settings.read_value (e.id));
                    } catch (Error err) {
                        now = "unknown";
                    }
                    lines.add ("%s: %s, now %s%s".printf (e.id, e.label, now, e.privileged ? " (needs the system's authorization)" : ""));
                    if (lines.length >= 20) break;
                }
                return new ToolResult (lines.length == 0 ? "No setting matches." : string.joinv ("\n", lines.data));
            case "settings.read":
                var entry = entry_of (settings, args);
                return new ToolResult ("%s is %s.".printf (entry.label, entry.describe_value (yield settings.read_value (entry.id))));
            default:
                var entry = entry_of (settings, args);
                if (!args.has_member ("value")) throw new ToolError.BAD_ARGUMENTS ("value is missing");
                var value = entry.validate (args.get_string_member ("value"));
                var before = yield settings.read_value (entry.id);
                if (before == value) return done (entry, before, value, "%s is already %s.".printf (entry.label, entry.describe_value (value)));
                if (entry.privileged) {
                    var auth = settings.authorizer;
                    if (auth == null) throw new ToolError.DENIED ("This computer cannot authorize changing %s from here.".printf (entry.label));
                    if (!(yield auth.authorize (entry.id, _("Change %s").printf (entry.label)))) {
                        throw new ToolError.DENIED ("The system did not authorize changing %s.".printf (entry.label));
                    }
                }
                yield settings.write_value (entry.id, value);
                return done (entry, before, value, "%s is now %s.".printf (entry.label, entry.describe_value (value)));
        }
    }

    private static ToolResult done (SettingEntry entry, string before, string after, string text) {
        var r = new ToolResult (text);
        r.undo_data = new Variant ("(sss)", entry.id, before, after);
        r.summary = text;
        return r;
    }

    // The card for a change says what the setting is now and what it will be, and whether the system will ask for authorization
    public override async string explain (ToolContext ctx, Json.Object args) throws Error {
        if (name != "settings.change") return "";
        var settings = (SettingsProvider) ctx.capability (permissions[0]);
        var entry = entry_of (settings, args);
        if (!args.has_member ("value")) throw new ToolError.BAD_ARGUMENTS ("value is missing");
        var value = entry.validate (args.get_string_member ("value"));
        var now = yield settings.read_value (entry.id);
        var text = "%s\n%s  \u2192  %s".printf (entry.label, entry.describe_value (now), entry.describe_value (value));
        if (entry.privileged) text += "\n" + _("Your computer will ask you to confirm this with your password.");
        return text;
    }

    public override async void undo (ToolContext ctx, Json.Object args, ToolResult result) throws Error {
        if (result.undo_data == null) throw new ToolError.FAILED ("It cannot be taken back.");
        string id, before, after;
        result.undo_data.get ("(sss)", out id, out before, out after);
        var settings = (SettingsProvider) ctx.capability (permissions[0]);
        var entry = find (settings, id);
        if (entry == null) throw new ToolError.FAILED ("That setting is gone.");
        if (entry.privileged) {
            var auth = settings.authorizer;
            if (auth == null || !(yield auth.authorize (id, _("Change %s back").printf (entry.label)))) {
                throw new ToolError.DENIED ("The system did not authorize it.");
            }
        }
        yield settings.write_value (id, before);
    }

    public override string describe (Json.Object args) {
        switch (name) {
            case "settings.search": return _("Look for a setting");
            case "settings.read": return _("Look at a setting");
            default: return _("Change a setting");
        }
    }
}

}
