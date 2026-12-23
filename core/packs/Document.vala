/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// What a Craft app (Quill, Cellmere, Lectern) gives the document pack, through the Craft UI glue: the open document. Every
// change goes through the document's own undo stack.
public interface DocumentProvider : Object {
    public abstract async string outline () throws Error;
    // Matches of the text, each with where it is
    public abstract async string find (string query) throws Error;
    // False when the selection is gone or changed since the suggestion was made (the card says so)
    public abstract async bool replace_selection (string text) throws Error;
    public abstract async void insert (string text, string where) throws Error;
    public abstract async void edit_range (int start, int end, string text) throws Error;
    public abstract async void apply_style (string style) throws Error;
    // Engine commands that a tools.json manifest declares (set a cell formula, set slide notes, ...). The arguments are JSON text.
    public abstract async string run_command (string command, string arguments) throws Error;
    // Takes back the last change through the document's undo stack
    public abstract async void undo () throws Error;
}

// document.outline, document.find (read); document.replace_selection, document.insert, document.edit_range (draft);
// document.apply_style (act, undoable). Engine-specific commands come from the engine's tools.json (ToolManifest).
public class DocumentPack : ToolPack {
    public override string id { get { return "document"; } }
    // Tools this app's document cannot do (Quill has no offsets to edit by): they are left out, not registered to fail
    public string[] exclude { get; set; default = {}; }

    private bool wanted (string name) {
        foreach (var e in exclude) {
            if (e == name) return false;
        }
        return true;
    }

    private void add (ToolRegistry registry, Tool tool) throws ToolError {
        if (wanted (tool.name)) registry.add (tool);
    }

    public override void register_tools (ToolRegistry registry) throws ToolError {
        var outline = new DocumentTool ("document.outline", "Get the outline of the open document: its headings, sheets or slides.",
            "{\"type\":\"object\",\"properties\":{}}", ToolTier.READ, { "document.read" });
        outline.taint_source = "the document";
        add (registry, outline);
        var find = new DocumentTool ("document.find", "Find text in the open document.",
            "{\"type\":\"object\",\"properties\":{\"query\":{\"type\":\"string\"}},\"required\":[\"query\"]}", ToolTier.READ, { "document.read" });
        find.taint_source = "the document";
        add (registry, find);
        var replace = new DocumentTool ("document.replace_selection", "Replace the selected text with new text.",
            "{\"type\":\"object\",\"properties\":{\"text\":{\"type\":\"string\"}},\"required\":[\"text\"]}", ToolTier.DRAFT, { "document.write" });
        replace.accept_label = _("Replace Selection");
        add (registry, replace);
        var insert = new DocumentTool ("document.insert", "Insert text at the cursor, or at the start or end of the document.",
            "{\"type\":\"object\",\"properties\":{\"text\":{\"type\":\"string\"},\"where\":{\"type\":\"string\",\"enum\":[\"cursor\",\"start\",\"end\"]}},\"required\":[\"text\"]}",
            ToolTier.DRAFT, { "document.write" });
        insert.accept_label = _("Insert");
        add (registry, insert);
        var edit = new DocumentTool ("document.edit_range", "Replace the characters from start to end (offsets in the text) with new text.",
            "{\"type\":\"object\",\"properties\":{\"start\":{\"type\":\"integer\"},\"end\":{\"type\":\"integer\"},\"text\":{\"type\":\"string\"}},\"required\":[\"start\",\"end\",\"text\"]}",
            ToolTier.DRAFT, { "document.write" });
        edit.accept_label = _("Apply Edit");
        add (registry, edit);
        add (registry, new DocumentTool ("document.apply_style", "Apply a named style (heading level, bold, list) to the selection.",
            "{\"type\":\"object\",\"properties\":{\"style\":{\"type\":\"string\"}},\"required\":[\"style\"]}", ToolTier.ACT, { "document.write" }));
    }
}

class DocumentTool : Tool {
    public override bool undoable { get { return tier == ToolTier.ACT; } }

    public DocumentTool (string name, string description, string schema, ToolTier tier, string[] permissions) {
        Object (name: name, description: description, schema: schema, tier: tier, permissions: permissions);
    }

    private static string text_of (Json.Object a, string key) throws ToolError {
        if (!a.has_member (key) || a.get_member (key).get_node_type () != Json.NodeType.VALUE
            || a.get_member (key).get_value_type () != typeof (string)) {
            throw new ToolError.BAD_ARGUMENTS ("%s is missing".printf (key));
        }
        return a.get_string_member (key);
    }

    private static int int_of (Json.Object a, string key) throws ToolError {
        if (!a.has_member (key)) throw new ToolError.BAD_ARGUMENTS ("%s is missing".printf (key));
        return (int) a.get_int_member (key);
    }

    public override async ToolResult execute (ToolContext ctx, Json.Object args) throws Error {
        var doc = (DocumentProvider) ctx.capability (permissions[0]);
        switch (name) {
            case "document.outline":
                return new ToolResult (yield doc.outline ());
            case "document.find":
                return new ToolResult (yield doc.find (text_of (args, "query")));
            case "document.replace_selection":
                var r = new ToolResult ("Ready.");
                r.preview = text_of (args, "text");
                return r;
            case "document.insert":
                var ri = new ToolResult ("Ready.");
                ri.preview = text_of (args, "text");
                text_of (args, "text");
                return ri;
            case "document.edit_range":
                var re = new ToolResult ("Ready.");
                int_of (args, "start");
                int_of (args, "end");
                re.preview = text_of (args, "text");
                return re;
            default:
                yield doc.apply_style (text_of (args, "style"));
                return new ToolResult ("Applied.");
        }
    }

    public override async void apply (ToolContext ctx, Json.Object args, ToolResult prepared) throws Error {
        var doc = (DocumentProvider) ctx.capability ("document.write");
        switch (name) {
            case "document.replace_selection":
                if (!(yield doc.replace_selection (text_of (args, "text")))) {
                    throw new ToolError.FAILED (_("The selection changed, so the text was not put in."));
                }
                break;
            case "document.insert":
                yield doc.insert (text_of (args, "text"), args.has_member ("where") ? args.get_string_member ("where") : "cursor");
                break;
            default:
                yield doc.edit_range (int_of (args, "start"), int_of (args, "end"), text_of (args, "text"));
                break;
        }
    }

    public override async void undo (ToolContext ctx, Json.Object args, ToolResult done) throws Error {
        yield ((DocumentProvider) ctx.capability ("document.write")).undo ();
    }

    public override string describe (Json.Object args) {
        switch (name) {
            case "document.outline": return _("Look at the outline");
            case "document.find": return _("Find \"%s\"").printf (args.has_member ("query") ? args.get_string_member ("query") : "");
            case "document.replace_selection": return _("Replace the selection");
            case "document.insert": return _("Insert text");
            case "document.edit_range": return _("Change part of the text");
            default: return _("Apply the style \"%s\"").printf (args.has_member ("style") ? args.get_string_member ("style") : "");
        }
    }
}

// A tool an engine declares in its tools.json: the command to run, the arguments, tier, permissions and whether the document's
// undo takes it back. The engines publish these (wordcraft, gridcraft, deckcraft), so a new capability is an engine command and a
// manifest entry, and every Craft app has it.
//
//     {"tools": [{"name": "sheet.set_formula", "description": "...", "schema": {"type":"object",...}, "tier": "draft",
//                 "permissions": ["document.write"], "command": "set_formula", "check": "check_formula", "preview": "formula",
//                 "accept_label": "Put In Cell"}]}
//
// For a draft, "preview" names the argument shown on the card; accepting runs the command. For an act, running it is the
// action and undo is the document's. A read returns the command's output.
public class ManifestTool : Tool {
    public string command { get; construct; }
    public string preview_arg { get; construct; }
    // A draft may name a command that checks the arguments before the card is shown (it throws when they are no good), so a
    // prose answer where a formula was wanted never becomes a card
    public string check_command { get; set; default = ""; }
    private bool can_undo;
    public override bool undoable { get { return can_undo; } }

    public ManifestTool (string name, string description, string schema, ToolTier tier, string[] permissions, string command,
                         string preview_arg, bool can_undo) {
        Object (name: name, description: description, schema: schema, tier: tier, permissions: permissions, command: command,
                preview_arg: preview_arg);
        this.can_undo = can_undo;
    }

    private string args_text (Json.Object args) {
        var gen = new Json.Generator ();
        var node = new Json.Node (Json.NodeType.OBJECT);
        node.set_object (args);
        gen.root = node;
        return gen.to_data (null);
    }

    public override async ToolResult execute (ToolContext ctx, Json.Object args) throws Error {
        var doc = (DocumentProvider) ctx.capability (permissions[0]);
        if (tier == ToolTier.DRAFT) {
            if (check_command != "") yield doc.run_command (check_command, args_text (args));
            var r = new ToolResult ("Ready.");
            r.preview = preview_arg != "" && args.has_member (preview_arg) ? args.get_member (preview_arg).dup_string () ?? args_text (args) : args_text (args);
            return r;
        }
        var out_text = yield doc.run_command (command, args_text (args));
        if (tier == ToolTier.READ && taint_source == null) taint_source = "the document";
        return new ToolResult (out_text);
    }

    public override async void apply (ToolContext ctx, Json.Object args, ToolResult prepared) throws Error {
        yield ((DocumentProvider) ctx.capability ("document.write")).run_command (command, args_text (args));
    }

    public override async void undo (ToolContext ctx, Json.Object args, ToolResult done) throws Error {
        yield ((DocumentProvider) ctx.capability ("document.write")).undo ();
    }

    public override string describe (Json.Object args) {
        return description;
    }

    // Registers the tools of a tools.json file
    public static void register_file (ToolRegistry registry, string path) throws Error {
        string text;
        FileUtils.get_contents (path, out text);
        register_manifest (registry, text);
    }

    // Registers every tool of a manifest. A manifest that declares something the platform refuses fails as a whole.
    public static void register_manifest (ToolRegistry registry, string manifest_json) throws Error {
        var parser = new Json.Parser ();
        parser.load_from_data (manifest_json);
        foreach (var node in parser.get_root ().get_object ().get_array_member ("tools").get_elements ()) {
            var o = node.get_object ();
            string[] perms = {};
            foreach (var p in o.get_array_member ("permissions").get_elements ()) perms += p.get_string ();
            ToolTier tier;
            switch (o.get_string_member ("tier")) {
                case "read": tier = ToolTier.READ; break;
                case "draft": tier = ToolTier.DRAFT; break;
                case "act": tier = ToolTier.ACT; break;
                default: throw new ToolError.BAD_DECLARATION ("%s has the tier '%s'.".printf (o.get_string_member ("name"), o.get_string_member ("tier")));
            }
            var gen = new Json.Generator ();
            gen.root = o.get_member ("schema");
            var tool = new ManifestTool (o.get_string_member ("name"), o.get_string_member ("description"), gen.to_data (null), tier, perms,
                o.get_string_member ("command"), o.has_member ("preview") ? o.get_string_member ("preview") : "",
                tier == ToolTier.ACT || (o.has_member ("undo") && o.get_boolean_member ("undo")));
            if (o.has_member ("accept_label")) tool.accept_label = o.get_string_member ("accept_label");
            if (o.has_member ("check")) tool.check_command = o.get_string_member ("check");
            registry.add (tool);
        }
    }
}

}
