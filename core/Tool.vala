/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// What a tool gives back
public class ToolResult : Object {
    // What the model is told
    public string text { get; set; default = ""; }
    // For a Draft tool: what the card shows for the person to accept or turn down
    public string preview { get; set; default = ""; }
    // Values the person can see and may be used in later calls without a flag (the real sender of a message)
    public string[] visible { get; set; default = {}; }
    // What the tool needs to take its action back
    public Variant? undo_data { get; set; default = null; }
    // Said on the card after it ran ("Replaced 12 words")
    public string summary { get; set; default = ""; }

    public ToolResult (string text = "") {
        Object (text: text);
    }
}

// What a handler receives from Marble instead of the mail store, the files or the network: only what the tool declared.
// A handler that asks for anything else fails (and so fails the tests).
public class ToolContext : Object {
    public string app_id { get; construct; }
    public Tool tool { get; construct; }
    public Cancellable? cancel { get; construct; }
    private ToolRegistry registry;

    public ToolContext (ToolRegistry registry, string app_id, Tool tool, Cancellable? cancel = null) {
        Object (app_id: app_id, tool: tool, cancel: cancel);
        this.registry = registry;
    }

    // The object that stands for a permission (a message store for mail.read, the open document for document.write). It exists
    // only if the tool declared the permission.
    public Object capability (string permission) throws ToolError {
        if (!tool.declares (permission)) {
            throw new ToolError.DENIED ("%s did not declare %s.".printf (tool.name, permission));
        }
        var found = registry.provider_for (permission);
        if (found == null) {
            throw new ToolError.FAILED ("This app gives no %s to its tools.".printf (permission));
        }
        return found;
    }
}

// One thing a model may ask an app to do. Marble holds the declaration; the policy decides whether a call runs.
//
// An app registers its own tool with a FuncTool (plain functions) or a subclass (when the work is asynchronous). The handler
// bodies are the only action code an app has: nothing in an app reacts to model output directly.
public abstract class Tool : Object {
    public string name { get; construct; }
    public string description { get; construct; }
    // The arguments as a JSON schema object, as text: {"type":"object","properties":{...},"required":[...]}
    public string schema { get; construct; }
    public ToolTier tier { get; construct; }
    public string[] permissions { get; construct; }
    // The label of the Accept button on a Draft card ("Replace Selection"); empty means "Accept"
    public string accept_label { get; set; default = ""; }
    // Names of arguments that hold things the person must be able to see (recipients, a calendar): a value they cannot see
    // anywhere in the turn is pointed out on the card
    public string[] watched { get; construct set; default = {}; }
    // The result is text from outside (a message, a page, terminal output): it taints the turn
    public string? taint_source { get; construct set; default = null; }
    // Gives the card its own look and layout ("settings": what changes, from and to). Empty: the ordinary card.
    public string card_style { get; set; default = ""; }
    // Whether the action can be taken back (an Act tool must be)
    public virtual bool undoable { get { return false; } }

    public bool declares (string permission) {
        foreach (var p in permissions) {
            if (p == permission) return true;
            // files:/home/me declares everything below it
            var colon = p.index_of_char (':');
            if (colon > 0 && permission.has_prefix (p + "/") && permission.has_prefix (p.substring (0, colon + 1))) return true;
        }
        return false;
    }

    // Read: reads and returns what the model asked for. Draft: prepares the suggestion and changes nothing (the preview goes on the
    // card). Act: does the action.
    public abstract async ToolResult execute (ToolContext ctx, Json.Object args) throws Error;

    // Draft only: what accepting does. It runs only when the person presses Accept.
    public virtual async void apply (ToolContext ctx, Json.Object args, ToolResult prepared) throws Error {
        throw new ToolError.FAILED ("%s has nothing to apply.".printf (name));
    }

    // Act only: takes the action back
    public virtual async void undo (ToolContext ctx, Json.Object args, ToolResult done) throws Error {
        throw new ToolError.FAILED ("%s cannot be undone.".printf (name));
    }

    // Act only: what the card shows under the title before the person decides (a setting's value now and after). Reads the
    // current state and changes nothing; may throw (the card then says why).
    public virtual async string explain (ToolContext ctx, Json.Object args) throws Error {
        return "";
    }

    // One line for the card: what the call is about to do
    public virtual string describe (Json.Object args) {
        return description;
    }
}

// A tool made of plain functions
public class FuncTool : Tool {
    public delegate ToolResult Run (ToolContext ctx, Json.Object args) throws Error;
    public delegate void Apply (ToolContext ctx, Json.Object args, ToolResult prepared) throws Error;
    public delegate void Undo (ToolContext ctx, Json.Object args, ToolResult done) throws Error;
    public delegate string Describe (Json.Object args);

    private Run run_func;
    private Apply? apply_func;
    private Undo? undo_func;
    private Describe? describe_func;

    public override bool undoable { get { return undo_func != null; } }

    public FuncTool (string name, string description, string schema, ToolTier tier, string[] permissions, owned Run run,
                     owned Apply? apply = null, owned Undo? undo = null, owned Describe? describe = null) {
        Object (name: name, description: description, schema: schema, tier: tier, permissions: permissions);
        run_func = (owned) run;
        apply_func = (owned) apply;
        undo_func = (owned) undo;
        describe_func = (owned) describe;
    }

    public override async ToolResult execute (ToolContext ctx, Json.Object args) throws Error {
        return run_func (ctx, args);
    }

    public override async void apply (ToolContext ctx, Json.Object args, ToolResult prepared) throws Error {
        if (apply_func == null) throw new ToolError.FAILED ("%s has nothing to apply.".printf (name));
        apply_func (ctx, args, prepared);
    }

    public override async void undo (ToolContext ctx, Json.Object args, ToolResult done) throws Error {
        if (undo_func == null) throw new ToolError.FAILED ("%s cannot be undone.".printf (name));
        undo_func (ctx, args, done);
    }

    public override string describe (Json.Object args) {
        return describe_func != null ? describe_func (args) : description;
    }
}

// A set of tools that many apps share (core, document, mail, ...). A pack registers its tools; the app supplies the providers
// the pack's permissions stand for.
public abstract class ToolPack : Object {
    public abstract string id { get; }
    public abstract void register_tools (ToolRegistry registry) throws ToolError;
}

// The tools of one app: the shared packs plus what the app registers itself. Every tool is checked as it comes in.
public class ToolRegistry : Object {
    private HashTable<string, Tool> tools = new HashTable<string, Tool> (str_hash, str_equal);
    private HashTable<string, Object> providers = new HashTable<string, Object> (str_hash, str_equal);
    private GenericArray<string> order = new GenericArray<string> ();

    public signal void changed ();

    public void add (Tool tool) throws ToolError {
        ToolPolicy.validate (tool.name, tool.tier, tool.permissions, tool.undoable);
        if (tools.contains (tool.name)) {
            throw new ToolError.BAD_DECLARATION ("A tool called %s is already registered.", tool.name);
        }
        tools[tool.name] = tool;
        order.add (tool.name);
        changed ();
    }

    public void add_pack (ToolPack pack) throws ToolError {
        pack.register_tools (this);
    }

    public unowned Tool? find (string name) {
        return tools[name];
    }

    public string[] names () {
        string[] result = {};
        foreach (var n in order.data) result += n;
        return result;
    }

    // The object a permission stands for in this app (a pack asks for it by name through ToolContext.capability)
    public void provide (string permission, Object provider) {
        providers[permission] = provider;
    }

    public Object? provider_for (string permission) {
        var exact = providers[permission];
        if (exact != null) return exact;
        // files:/home/me/Docs is served by the provider of files:/home/me
        Object? best = null;
        int best_len = -1;
        var iter = HashTableIter<string, Object> (providers);
        string key;
        Object value;
        while (iter.next (out key, out value)) {
            if (key.contains (":") && permission.has_prefix (key + "/") && key.length > best_len) {
                best = value;
                best_len = key.length;
            }
        }
        return best;
    }

    // What this app offers, as JSON the AI Settings > Tools page reads: each tool's tier, permissions and whether it can be undone.
    // Written to $XDG_DATA_HOME/oculus-marble/tools/<app id>.json
    public string declaration (string app_id, string app_name) {
        var b = new Json.Builder ();
        b.begin_object ();
        b.set_member_name ("app").add_string_value (app_id);
        b.set_member_name ("name").add_string_value (app_name);
        b.set_member_name ("tools").begin_array ();
        foreach (var name in order.data) {
            var t = tools[name];
            b.begin_object ();
            b.set_member_name ("name").add_string_value (t.name);
            b.set_member_name ("description").add_string_value (t.description);
            b.set_member_name ("tier").add_string_value (t.tier.to_string ());
            b.set_member_name ("permissions").begin_array ();
            foreach (var p in t.permissions) b.add_string_value (p);
            b.end_array ();
            b.set_member_name ("watched").begin_array ();
            foreach (var w in t.watched) b.add_string_value (w);
            b.end_array ();
            b.set_member_name ("undoable").add_boolean_value (t.undoable);
            b.end_object ();
        }
        b.end_array ().end_object ();
        var gen = new Json.Generator () { pretty = true };
        gen.root = b.get_root ();
        return gen.to_data (null);
    }

    // Writes the declaration where AI Settings looks for it. Failing is harmless: the page just does not list this app.
    public void publish_declaration (string app_id) {
        try {
            var dir = Path.build_filename (Environment.get_user_data_dir (), "oculus-marble", "tools");
            DirUtils.create_with_parents (dir, 0755);
            var name = Environment.get_application_name () ?? app_id.substring (app_id.last_index_of_char ('.') + 1);
            FileUtils.set_contents (Path.build_filename (dir, app_id + ".json"), declaration (app_id, name));
        } catch (Error e) {
            debug ("Could not publish the tool declaration: %s", e.message);
        }
    }

    // The tools array of a chat request: those a model with this support may be offered, minus any the person turned off
    public Json.Array specs (ToolSupport support, string app_id, ToolSettings settings) {
        var array = new Json.Array ();
        if (support == ToolSupport.NONE) return array;
        foreach (var name in order.data) {
            var tool = tools[name];
            if (support == ToolSupport.READ_ONLY && tool.tier != ToolTier.READ) continue;
            if (settings.choice_for (app_id, tool) == Choice.NEVER) continue;
            var fn = new Json.Object ();
            fn.set_string_member ("name", tool.name);
            fn.set_string_member ("description", tool.description);
            var parser = new Json.Parser ();
            try {
                parser.load_from_data (tool.schema);
                fn.set_member ("parameters", parser.steal_root ());
            } catch (Error e) {
                warning ("Tool %s has a schema that is not JSON: %s", tool.name, e.message);
                continue;
            }
            var spec = new Json.Object ();
            spec.set_string_member ("type", "function");
            spec.set_object_member ("function", fn);
            array.add_object_element (spec);
        }
        return array;
    }
}

}
