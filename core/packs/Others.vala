/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// ---- calendar and tasks (Evolution Data Server) ----

// What the calendar pack needs: the person's events and tasks. Times are ISO 8601 text.
public interface CalendarProvider : Object {
    public abstract async string list_events (string from, string to) throws Error;
    public abstract async string find_free_time (int minutes, string from, string to) throws Error;
    public abstract async string list_tasks () throws Error;
    // Returns an id the undo can use
    public abstract async string add_event (string title, string start, string end, string calendar) throws Error;
    public abstract async string add_task (string title, string due) throws Error;
    public abstract async void remove_item (string id) throws Error;
}

// calendar.list_events, calendar.find_free_time, tasks.list (read); calendar.add_event, tasks.add (act, undoable)
public class CalendarPack : ToolPack {
    public override string id { get { return "calendar"; } }
    // Tools this app cannot do (Stamp has no mail store for tools): they are left out, not registered to fail
    public string[] exclude { get; set; default = {}; }

    private void add (ToolRegistry registry, Tool tool) throws ToolError {
        foreach (var e in exclude) {
            if (e == tool.name) return;
        }
        registry.add (tool);
    }

    public override void register_tools (ToolRegistry registry) throws ToolError {
        var range = "{\"type\":\"object\",\"properties\":{\"from\":{\"type\":\"string\"},\"to\":{\"type\":\"string\"}},\"required\":[\"from\",\"to\"]}";
        var events = new CalendarTool ("calendar.list_events", "List the person's calendar events between two times (ISO 8601).", range, ToolTier.READ, { "calendar.read" });
        events.taint_source = "the calendar";
        add (registry, events);
        add (registry, new CalendarTool ("calendar.find_free_time", "Find free time of a given length between two times.",
            "{\"type\":\"object\",\"properties\":{\"minutes\":{\"type\":\"integer\"},\"from\":{\"type\":\"string\"},\"to\":{\"type\":\"string\"}},\"required\":[\"minutes\",\"from\",\"to\"]}",
            ToolTier.READ, { "calendar.read" }));
        var tasks = new CalendarTool ("tasks.list", "List the person's open tasks.", "{\"type\":\"object\",\"properties\":{}}", ToolTier.READ, { "tasks.read" });
        tasks.taint_source = "the task list";
        add (registry, tasks);
        var add_event = new CalendarTool ("calendar.add_event", "Add an event to a calendar.",
            "{\"type\":\"object\",\"properties\":{\"title\":{\"type\":\"string\"},\"start\":{\"type\":\"string\"},\"end\":{\"type\":\"string\"},\"calendar\":{\"type\":\"string\"}},\"required\":[\"title\",\"start\",\"end\"]}",
            ToolTier.ACT, { "calendar.write" });
        add_event.watched = { "calendar" };
        add (registry, add_event);
        add (registry, new CalendarTool ("tasks.add", "Add a task.",
            "{\"type\":\"object\",\"properties\":{\"title\":{\"type\":\"string\"},\"due\":{\"type\":\"string\"}},\"required\":[\"title\"]}",
            ToolTier.ACT, { "tasks.write" }));
    }
}

class CalendarTool : Tool {
    public override bool undoable { get { return tier == ToolTier.ACT; } }

    public CalendarTool (string name, string description, string schema, ToolTier tier, string[] permissions) {
        Object (name: name, description: description, schema: schema, tier: tier, permissions: permissions);
    }

    private static string str (Json.Object a, string key, bool required = true) throws ToolError {
        if (!a.has_member (key)) {
            if (required) throw new ToolError.BAD_ARGUMENTS ("%s is missing".printf (key));
            return "";
        }
        return a.get_string_member (key);
    }

    public override async ToolResult execute (ToolContext ctx, Json.Object args) throws Error {
        var cal = (CalendarProvider) ctx.capability (permissions[0]);
        switch (name) {
            case "calendar.list_events":
                return new ToolResult (yield cal.list_events (str (args, "from"), str (args, "to")));
            case "calendar.find_free_time":
                if (!args.has_member ("minutes")) throw new ToolError.BAD_ARGUMENTS ("minutes is missing");
                return new ToolResult (yield cal.find_free_time ((int) args.get_int_member ("minutes"), str (args, "from"), str (args, "to")));
            case "tasks.list":
                return new ToolResult (yield cal.list_tasks ());
            case "calendar.add_event":
                var id = yield cal.add_event (str (args, "title"), str (args, "start"), str (args, "end"), str (args, "calendar", false));
                var r = new ToolResult ("Added.");
                r.undo_data = new Variant.string (id);
                return r;
            default:
                var tid = yield cal.add_task (str (args, "title"), str (args, "due", false));
                var rt = new ToolResult ("Added.");
                rt.undo_data = new Variant.string (tid);
                return rt;
        }
    }

    public override async void undo (ToolContext ctx, Json.Object args, ToolResult done) throws Error {
        if (done.undo_data == null) throw new ToolError.FAILED ("It cannot be taken back.");
        yield ((CalendarProvider) ctx.capability (permissions[0])).remove_item (done.undo_data.get_string ());
    }

    public override string describe (Json.Object args) {
        switch (name) {
            case "calendar.list_events": return _("Look at your calendar");
            case "calendar.find_free_time": return _("Look for free time");
            case "tasks.list": return _("Look at your tasks");
            case "calendar.add_event": return _("Add \"%s\" to your calendar").printf (args.has_member ("title") ? args.get_string_member ("title") : "");
            default: return _("Add the task \"%s\"").printf (args.has_member ("title") ? args.get_string_member ("title") : "");
        }
    }
}

// ---- page (the WebKit wrapper) and terminal (the ghostty-gtk wrapper) ----

public interface PageProvider : Object {
    public abstract async string read_text () throws Error;
    public abstract async string read_selection () throws Error;
    public abstract async string find_links () throws Error;
    // Shows a translation of the page the person accepted
    public abstract async void show_translation (string text) throws Error;
}

// page.read_text, page.read_selection, page.find_links (read); page.translate (draft). No browsing actions.
public class PagePack : ToolPack {
    public override string id { get { return "page"; } }

    public override void register_tools (ToolRegistry registry) throws ToolError {
        var none = "{\"type\":\"object\",\"properties\":{}}";
        foreach (var t in new PageTool[] {
                new PageTool ("page.read_text", "Read the text of the page that is open.", none, ToolTier.READ, { "page.read" }),
                new PageTool ("page.read_selection", "Read the text selected on the page.", none, ToolTier.READ, { "page.read" }),
                new PageTool ("page.find_links", "List the links on the page.", none, ToolTier.READ, { "page.read" }) }) {
            t.taint_source = "the web page";
            registry.add (t);
        }
        var tr = new PageTool ("page.translate", "Translate text from the page and show it for the person to accept.",
            "{\"type\":\"object\",\"properties\":{\"text\":{\"type\":\"string\"},\"language\":{\"type\":\"string\"}},\"required\":[\"text\"]}",
            ToolTier.DRAFT, { "page.write" });
        tr.accept_label = _("Show Translation");
        registry.add (tr);
    }
}

class PageTool : Tool {
    public PageTool (string name, string description, string schema, ToolTier tier, string[] permissions) {
        Object (name: name, description: description, schema: schema, tier: tier, permissions: permissions);
    }

    public override async ToolResult execute (ToolContext ctx, Json.Object args) throws Error {
        var page = (PageProvider) ctx.capability (permissions[0]);
        switch (name) {
            case "page.read_text": return new ToolResult (yield page.read_text ());
            case "page.read_selection":
                var s = yield page.read_selection ();
                return new ToolResult (s != "" ? s : "Nothing is selected.");
            case "page.find_links": return new ToolResult (yield page.find_links ());
            default:
                if (!args.has_member ("text")) throw new ToolError.BAD_ARGUMENTS ("text is missing");
                var r = new ToolResult ("Ready.");
                r.preview = args.get_string_member ("text");
                return r;
        }
    }

    public override async void apply (ToolContext ctx, Json.Object args, ToolResult prepared) throws Error {
        yield ((PageProvider) ctx.capability ("page.write")).show_translation (args.get_string_member ("text"));
    }

    public override string describe (Json.Object args) {
        switch (name) {
            case "page.read_text": return _("Read the page");
            case "page.read_selection": return _("Read the selection on the page");
            case "page.find_links": return _("Look at the links on the page");
            default: return _("Translate text from the page");
        }
    }
}

public interface TerminalProvider : Object {
    public abstract async string read_last_output () throws Error;
    public abstract async string read_selection () throws Error;
}

// terminal.read_last_output, terminal.read_selection (read). No tools that run anything: running commands is the agent's
// domain (oculus-agent), and a command is never a tool.
public class TerminalPack : ToolPack {
    public override string id { get { return "terminal"; } }

    public override void register_tools (ToolRegistry registry) throws ToolError {
        var none = "{\"type\":\"object\",\"properties\":{}}";
        var last = new TerminalTool ("terminal.read_last_output", "Read the output of the last command in the terminal.", none, ToolTier.READ, { "terminal.read" });
        last.taint_source = "the terminal";
        registry.add (last);
        var sel = new TerminalTool ("terminal.read_selection", "Read the text selected in the terminal.", none, ToolTier.READ, { "terminal.read" });
        sel.taint_source = "the terminal";
        registry.add (sel);
    }
}

class TerminalTool : Tool {
    public TerminalTool (string name, string description, string schema, ToolTier tier, string[] permissions) {
        Object (name: name, description: description, schema: schema, tier: tier, permissions: permissions);
    }

    public override async ToolResult execute (ToolContext ctx, Json.Object args) throws Error {
        var term = (TerminalProvider) ctx.capability ("terminal.read");
        if (name == "terminal.read_last_output") return new ToolResult (yield term.read_last_output ());
        var s = yield term.read_selection ();
        return new ToolResult (s != "" ? s : "Nothing is selected.");
    }

    public override string describe (Json.Object args) {
        return name == "terminal.read_last_output" ? _("Read the last command's output") : _("Read the selection in the terminal");
    }
}

}
