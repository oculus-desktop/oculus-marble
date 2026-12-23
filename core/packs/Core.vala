/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// What every app gives the core pack: the text the person is pointing at. The read adapters live in the shared widget libraries
// (Craft UI glue, the WebKit wrapper, the ghostty-gtk wrapper), not in apps.
public interface ContextProvider : Object {
    // The current document, page, message or output, as much as the model may see
    public abstract async string read_context () throws Error;
    // What is selected, or "" when nothing is
    public abstract async string read_selection () throws Error;
}

// Asks the person a question and waits for the answer (the Ask panel provides it)
public interface AskUserProvider : Object {
    public abstract async string ask_user (string question, Cancellable? cancel) throws Error;
}

// What undo_last needs: the runner of the turn, which knows the model's last action
public interface HistoryProvider : Object {
    public abstract string? last_action_title ();
    public abstract async void undo_last_action () throws Error;
}

// context.read, selection.read, ask_user, undo_last: every app registers this pack
public class CorePack : ToolPack {
    public override string id { get { return "core"; } }

    public override void register_tools (ToolRegistry registry) throws ToolError {
        registry.add (new CoreTool ("context.read", "Read the document, page, message or output the person is working with.",
                                    "{\"type\":\"object\",\"properties\":{}}", ToolTier.READ, { "context.read" }));
        registry.add (new CoreTool ("selection.read", "Read the text the person has selected.",
                                    "{\"type\":\"object\",\"properties\":{}}", ToolTier.READ, { "selection.read" }));
        registry.add (new CoreTool ("ask_user", "Ask the person a short clarifying question and wait for the answer.",
                                    "{\"type\":\"object\",\"properties\":{\"question\":{\"type\":\"string\"}},\"required\":[\"question\"]}",
                                    ToolTier.READ, { "ui.read" }));
        // Taking back the model's own last action is a suggestion the person accepts, like any change
        registry.add (new CoreTool ("undo_last", "Suggest taking back the last change you made.",
                                    "{\"type\":\"object\",\"properties\":{}}", ToolTier.DRAFT, { "history.write" }));
    }
}

class CoreTool : Tool {
    public CoreTool (string name, string description, string schema, ToolTier tier, string[] permissions) {
        Object (name: name, description: description, schema: schema, tier: tier, permissions: permissions);
        if (name == "context.read" || name == "selection.read") taint_source = "the document";
        if (name == "undo_last") accept_label = _("Undo It");
    }

    public override async ToolResult execute (ToolContext ctx, Json.Object args) throws Error {
        switch (name) {
            case "context.read":
                return new ToolResult (yield ((ContextProvider) ctx.capability ("context.read")).read_context ());
            case "selection.read":
                var s = yield ((ContextProvider) ctx.capability ("selection.read")).read_selection ();
                return new ToolResult (s != "" ? s : "Nothing is selected.");
            case "ask_user":
                if (!args.has_member ("question")) throw new ToolError.BAD_ARGUMENTS ("question is missing");
                var answer = yield ((AskUserProvider) ctx.capability ("ui.read")).ask_user (args.get_string_member ("question"), ctx.cancel);
                var r = new ToolResult (answer);
                // The person typed it: they can see it
                r.visible = { answer };
                return r;
            default:
                var last = ((HistoryProvider) ctx.capability ("history.write")).last_action_title ();
                if (last == null) throw new ToolError.FAILED ("There is nothing to undo.");
                var r = new ToolResult ("Ready.");
                r.preview = _("Take back: %s").printf (last);
                return r;
        }
    }

    public override async void apply (ToolContext ctx, Json.Object args, ToolResult prepared) throws Error {
        yield ((HistoryProvider) ctx.capability ("history.write")).undo_last_action ();
    }

    public override string describe (Json.Object args) {
        switch (name) {
            case "context.read": return _("Read what you are working on");
            case "selection.read": return _("Read the selection");
            case "ask_user": return args.has_member ("question") ? args.get_string_member ("question") : _("Ask you");
            default: return _("Take back the last change");
        }
    }
}

}
