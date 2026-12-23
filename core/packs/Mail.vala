/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

public class MailSummary : Object {
    public string id { get; set; default = ""; }
    public string from { get; set; default = ""; }
    public string subject { get; set; default = ""; }
    public string date { get; set; default = ""; }
}

public class MailMessage : Object {
    public string id { get; set; default = ""; }
    // The addresses of the headers (From, To, Cc): what the program knows, not what the body says
    public string[] addresses { get; set; default = {}; }
    public string from { get; set; default = ""; }
    public string to { get; set; default = ""; }
    public string subject { get; set; default = ""; }
    public string date { get; set; default = ""; }
    public string body { get; set; default = ""; }
}

// What an app that has mail (Mail through Camel, Stamp through its conversation view) gives the mail pack. Nothing here sends,
// forwards or deletes for good: open_compose only opens the place where a person writes and presses Send themselves (the
// email portal's compose window).
public interface MailProvider : Object {
    public abstract async GenericArray<MailSummary> search (string query, int limit) throws Error;
    public abstract async MailMessage read_message (string id) throws Error;
    public abstract async GenericArray<MailMessage> read_thread (string id) throws Error;
    public abstract async void open_compose (string to, string cc, string subject, string body, string? reply_to_id) throws Error;
    public abstract async void set_label (string id, string label, bool on) throws Error;
    public abstract async void set_read (string id, bool read) throws Error;
    // Returns the folder it was in
    public abstract async string move_to_folder (string id, string folder) throws Error;
    // The names of the folders a message can be moved to, so a model need not guess them. An app that cannot say leaves this.
    public virtual async string[] list_folders () throws Error {
        throw new ToolError.FAILED ("This app cannot list its folders.");
    }
}

// mail.search, mail.read_message, mail.read_thread, mail.list_folders (read); mail.draft_reply, mail.draft_new (draft); mail.label, mail.mark_read,
// mail.move_to_folder (act). Sending, forwarding and deleting for good are never tools.
public class MailPack : ToolPack {
    public override string id { get { return "mail"; } }
    // Tools this app cannot do (Stamp has no mail store for tools): they are left out, not registered to fail
    public string[] exclude { get; set; default = {}; }

    private void add (ToolRegistry registry, Tool tool) throws ToolError {
        foreach (var e in exclude) {
            if (e == tool.name) return;
        }
        registry.add (tool);
    }

    public override void register_tools (ToolRegistry registry) throws ToolError {
        var s_id = "{\"type\":\"object\",\"properties\":{\"id\":{\"type\":\"string\"}},\"required\":[\"id\"]}";
        var search = new MailTool ("mail.search", "Search the person's mail. Returns id, sender, subject and date of matches.",
            "{\"type\":\"object\",\"properties\":{\"query\":{\"type\":\"string\"},\"limit\":{\"type\":\"integer\"}},\"required\":[\"query\"]}",
            ToolTier.READ, { "mail.read" });
        search.taint_source = "mail";
        add (registry, search);
        var read = new MailTool ("mail.read_message", "Read one message by id.", s_id, ToolTier.READ, { "mail.read" });
        read.taint_source = "mail";
        add (registry, read);
        var thread = new MailTool ("mail.read_thread", "Read every message of the conversation a message belongs to.", s_id, ToolTier.READ, { "mail.read" });
        thread.taint_source = "mail";
        add (registry, thread);
        // A reply goes to whoever wrote the message and has its subject: the model gives only the words, so the card shows
        // exactly the address the compose window gets and a message cannot talk the model into another one
        var reply = new MailTool ("mail.draft_reply", "Draft a reply to the sender of a message. It opens in a compose window for the person to look over and send. Give the message id and the text of the reply; the address and subject are filled in.",
            "{\"type\":\"object\",\"properties\":{\"id\":{\"type\":\"string\"},\"body\":{\"type\":\"string\"}},\"required\":[\"id\",\"body\"]}",
            ToolTier.DRAFT, { "mail.read", "mail.write" });
        reply.accept_label = _("Open Draft");
        add (registry, reply);
        var fresh = new MailTool ("mail.draft_new", "Draft a new message. It opens in a compose window for the person to look over and send.",
            "{\"type\":\"object\",\"properties\":{\"to\":{\"type\":\"string\"},\"cc\":{\"type\":\"string\"},\"subject\":{\"type\":\"string\"},\"body\":{\"type\":\"string\"}},\"required\":[\"to\",\"body\"]}",
            ToolTier.DRAFT, { "mail.write" });
        fresh.watched = { "to", "cc" };
        fresh.accept_label = _("Open Draft");
        add (registry, fresh);
        var folders = new MailTool ("mail.list_folders", "List the names of the mail folders, for moving a message.",
            "{\"type\":\"object\",\"properties\":{}}", ToolTier.READ, { "mail.read" });
        add (registry, folders);
        add (registry, new MailTool ("mail.label", "Add a label to a message.",
            "{\"type\":\"object\",\"properties\":{\"id\":{\"type\":\"string\"},\"label\":{\"type\":\"string\"}},\"required\":[\"id\",\"label\"]}",
            ToolTier.ACT, { "mail.write" }));
        add (registry, new MailTool ("mail.mark_read", "Mark a message read or unread.",
            "{\"type\":\"object\",\"properties\":{\"id\":{\"type\":\"string\"},\"read\":{\"type\":\"boolean\"}},\"required\":[\"id\"]}",
            ToolTier.ACT, { "mail.write" }));
        add (registry, new MailTool ("mail.move_to_folder", "Move a message to another folder (never deletes it for good).",
            "{\"type\":\"object\",\"properties\":{\"id\":{\"type\":\"string\"},\"folder\":{\"type\":\"string\"}},\"required\":[\"id\",\"folder\"]}",
            ToolTier.ACT, { "mail.write" }));
    }
}

class MailTool : Tool {
    public override bool undoable { get { return tier == ToolTier.ACT; } }

    public MailTool (string name, string description, string schema, ToolTier tier, string[] permissions) {
        Object (name: name, description: description, schema: schema, tier: tier, permissions: permissions);
    }

    private static string str (Json.Object a, string key, string fallback = "") throws ToolError {
        if (!a.has_member (key)) return fallback;
        var n = a.get_member (key);
        if (n.get_node_type () != Json.NodeType.VALUE || n.get_value_type () != typeof (string)) {
            throw new ToolError.BAD_ARGUMENTS ("%s must be text".printf (key));
        }
        return n.get_string ();
    }

    private static string need (Json.Object a, string key) throws ToolError {
        var v = str (a, key);
        if (v == "") throw new ToolError.BAD_ARGUMENTS ("%s is missing".printf (key));
        return v;
    }

    private static string format (MailMessage m) {
        return "id: %s\nFrom: %s\nTo: %s\nSubject: %s\nDate: %s\n\n%s".printf (m.id, m.from, m.to, m.subject, m.date, m.body);
    }

    public override async ToolResult execute (ToolContext ctx, Json.Object args) throws Error {
        var mail = (MailProvider) ctx.capability (permissions[0]);
        switch (name) {
            case "mail.search":
                var found = yield mail.search (need (args, "query"), args.has_member ("limit") ? (int) args.get_int_member ("limit") : 10);
                var sb = new StringBuilder ();
                string[] addresses = {};
                for (int i = 0; i < found.length; i++) {
                    var m = found[i];
                    sb.append ("%s | %s | %s | %s\n".printf (m.id, m.from, m.subject, m.date));
                }
                var rs = new ToolResult (sb.len > 0 ? sb.str : "No messages found.");
                rs.visible = addresses;
                return rs;
            case "mail.read_message":
                var m = yield mail.read_message (need (args, "id"));
                var r = new ToolResult (format (m));
                // The headers are what the program knows about the message; the body is whatever the sender wrote
                r.visible = m.addresses;
                return r;
            case "mail.read_thread":
                var all = yield mail.read_thread (need (args, "id"));
                var b = new StringBuilder ();
                string[] seen = {};
                for (int i = 0; i < all.length; i++) {
                    b.append (format (all[i]) + "\n\n====\n\n");
                    foreach (var a in all[i].addresses) seen += a;
                }
                var rt = new ToolResult (b.str);
                rt.visible = seen;
                return rt;
            case "mail.list_folders":
                var names = yield mail.list_folders ();
                return new ToolResult (names.length > 0 ? string.joinv ("\n", names) : "No folders.");
            case "mail.draft_reply":
                var rbody = need (args, "body");
                var target = yield reply_target (ctx, need (args, "id"));
                var rp = new ToolResult ("Ready.");
                rp.preview = "To: %s\nSubject: %s\n\n%s".printf (target.to != "" ? target.to : _("the sender"),
                                                               target.subject, rbody);
                return rp;
            case "mail.draft_new":
                var body = need (args, "body");
                var preview = "To: %s\n%sSubject: %s\n\n%s".printf (str (args, "to"),
                    str (args, "cc") != "" ? "Cc: %s\n".printf (str (args, "cc")) : "", str (args, "subject"), body);
                var rd = new ToolResult ("Ready.");
                rd.preview = preview;
                return rd;
            case "mail.label":
                yield mail.set_label (need (args, "id"), need (args, "label"), true);
                return new ToolResult ("Labelled.");
            case "mail.mark_read":
                yield mail.set_read (need (args, "id"), !args.has_member ("read") || args.get_boolean_member ("read"));
                return new ToolResult ("Marked.");
            default:
                var from = yield mail.move_to_folder (need (args, "id"), need (args, "folder"));
                var rm = new ToolResult ("Moved.");
                rm.undo_data = new Variant.string (from);
                return rm;
        }
    }

    // Who a reply goes to and its subject, from the message itself. Empty where the app cannot say (its compose window fills it).
    private class ReplyTarget {
        public string to = "";
        public string subject = "";
    }

    private async ReplyTarget reply_target (ToolContext ctx, string id) {
        var t = new ReplyTarget ();
        try {
            var m = yield ((MailProvider) ctx.capability ("mail.read")).read_message (id);
            t.to = m.from;
            t.subject = m.subject.down ().has_prefix ("re:") ? m.subject : "Re: " + m.subject;
        } catch (Error e) {
            debug ("No reply target: %s", e.message);
        }
        return t;
    }

    public override async void apply (ToolContext ctx, Json.Object args, ToolResult prepared) throws Error {
        var mail = (MailProvider) ctx.capability ("mail.write");
        // Only opens the compose window: the person reads it and presses Send there
        if (name == "mail.draft_reply") {
            var target = yield reply_target (ctx, need (args, "id"));
            yield mail.open_compose (target.to, "", target.subject, need (args, "body"), need (args, "id"));
            return;
        }
        yield mail.open_compose (str (args, "to"), str (args, "cc"), str (args, "subject"), need (args, "body"), null);
    }

    public override async void undo (ToolContext ctx, Json.Object args, ToolResult done) throws Error {
        var mail = (MailProvider) ctx.capability ("mail.write");
        switch (name) {
            case "mail.label":
                yield mail.set_label (need (args, "id"), need (args, "label"), false);
                break;
            case "mail.mark_read":
                yield mail.set_read (need (args, "id"), args.has_member ("read") && !args.get_boolean_member ("read"));
                break;
            default:
                if (done.undo_data == null) throw new ToolError.FAILED ("The message cannot be put back.");
                yield mail.move_to_folder (need (args, "id"), done.undo_data.get_string ());
                break;
        }
    }

    public override string describe (Json.Object args) {
        try {
            switch (name) {
                case "mail.search": return _("Search mail for \"%s\"").printf (str (args, "query"));
                case "mail.read_message": return _("Read a message");
                case "mail.read_thread": return _("Read a conversation");
                case "mail.list_folders": return _("List the mail folders");
                case "mail.draft_reply": return _("Draft a reply to the sender");
                case "mail.draft_new": return _("Draft a message to %s").printf (str (args, "to"));
                case "mail.label": return _("Label a message \"%s\"").printf (str (args, "label"));
                case "mail.mark_read": return !args.has_member ("read") || args.get_boolean_member ("read") ? _("Mark a message read") : _("Mark a message unread");
                default: return _("Move a message to %s").printf (str (args, "folder"));
            }
        } catch (Error e) {
            return description;
        }
    }
}

}
