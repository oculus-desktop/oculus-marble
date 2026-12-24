/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

public errordomain ToolError {
    // A tool was declared in a way the platform refuses (a write permission as Read, or something that is never a tool)
    BAD_DECLARATION,
    // The policy, the person's settings or the tool's declared permissions do not allow it
    DENIED,
    UNKNOWN_TOOL,
    BAD_ARGUMENTS,
    // The last step needs a real click or key press from the person
    NEEDS_HUMAN,
    FAILED
}

// How much a tool can do. The platform decides what runs, never the model.
public enum ToolTier {
    // Runs on its own, scoped to what the person pointed at, logged
    READ,
    // Runs on its own but its result is inert until the person accepts it on the card (the Accept button runs the apply step)
    DRAFT,
    // The card asks every time (unless the person allowed it in AI Settings and nothing in the turn came from outside); undoable
    ACT;

    public string to_string () {
        switch (this) {
            case READ: return "read";
            case DRAFT: return "draft";
            default: return "act";
        }
    }
}

// The person's choice for an app and a permission (AI Settings > Tools)
public enum Choice {
    ALLOW,
    ASK,
    NEVER;

    public static Choice? parse (string text) {
        switch (text) {
            case "allow": return ALLOW;
            case "ask": return ASK;
            case "never": return NEVER;
            default: return null;
        }
    }

    public string to_string () {
        switch (this) {
            case ALLOW: return "allow";
            case ASK: return "ask";
            default: return "never";
        }
    }
}

// What the model in use can do with tools: from the catalog's `tools` and `small` flags
public enum ToolSupport {
    // Answers in words only (the NPU helper)
    NONE,
    // A small model: reads, nothing that changes anything, because text it reads can mislead it
    READ_ONLY,
    FULL
}

public enum Verdict {
    RUN,
    ASK,
    DENY
}

// What the policy says about one call
public class Decision : Object {
    public Verdict verdict { get; construct; }
    public string reason { get; construct; }
    // Argument values the person cannot see anywhere (a new recipient, another calendar): the card points them out
    public string[] flagged { get; construct; }
    // False in a turn that read outside text: "always allow" is not offered for an action there
    public bool offer_always_allow { get; construct; }

    public Decision (Verdict verdict, string reason = "", string[] flagged = {}, bool offer_always_allow = false) {
        Object (verdict: verdict, reason: reason, flagged: flagged, offer_always_allow: offer_always_allow);
    }
}

// The state of one question and its answer: what has been read, what came from outside, how many calls have been made.
// Text the person wrote or chose to share is what they can see; text from messages, pages and terminal output taints the turn.
public class TurnState : Object {
    public const int MAX_ROUNDS = 6;
    public const int MAX_CALLS = 12;
    public const int MAX_ACTS = 3;
    public const int MAX_DRAFTS = 5;

    // How many times this turn may ask the model, and how many calls it may make: an app whose question is a long piece of
    // work (investigating a fault) raises them on its ToolRunner
    public int max_rounds { get; set; default = MAX_ROUNDS; }
    public int max_calls { get; set; default = MAX_CALLS; }

    public bool tainted { get; private set; default = false; }
    private string[] _sources = {};
    public string[] sources { get { return _sources; } }
    public int calls { get; set; default = 0; }
    public int acts { get; set; default = 0; }
    public int drafts { get; set; default = 0; }

    private GenericArray<string> seen = new GenericArray<string> ();

    // Something the person can see: their question, the selection they shared, values a tool vouches for (the real sender
    // of a message, not a name in its body)
    public void see (string text) {
        if (text != "") seen.add (text.down ());
    }

    // Outside text came into the turn
    public void taint (string source) {
        tainted = true;
        foreach (var s in _sources) {
            if (s == source) return;
        }
        _sources += source;
    }

    public bool has_seen (string value) {
        var v = value.strip ().down ();
        if (v == "") return true;
        for (int i = 0; i < seen.length; i++) {
            if (seen[i].contains (v)) return true;
        }
        return false;
    }
}

// The rules, as pure code: declarations are checked when a tool registers, calls when the model asks for one. Nothing here
// touches the toolkit, the bus or a file, so the tests run it with plain values.
public class ToolPolicy : Object {
    // Whole words that make a tool one a model must never have: it would send, forward, delete for good, unsubscribe,
    // purchase or run a command. The pack may only open the place where a person does it.
    private const string[] NEVER_WORDS = { "send", "forward", "unsubscribe", "purchase", "buy", "pay", "execute", "exec", "run", "sudo" };
    private const string[] READ_VERBS = { "read", "list", "search", "find", "outline", "get" };
    private const string[] FOR_GOOD = { "permanent", "permanently", "forever", "shred", "wipe", "purge", "empty" };

    private static string[] words (string text) {
        string[] result = {};
        var word = new StringBuilder ();
        var lower = text.down ();
        unichar c;
        for (var i = 0; lower.get_next_char (ref i, out c);) {
            if (c.isalnum ()) {
                word.append_unichar (c);
            } else {
                if (word.len > 0) result += word.str;
                word.truncate (0);
            }
        }
        if (word.len > 0) result += word.str;
        return result;
    }

    private static bool has (string[] list, string word) {
        foreach (var w in list) {
            if (w == word) return true;
        }
        return false;
    }

    // "document.write" has the verb "write"; "files:/home/me" is about files (the part after ':' is where)
    // A scoped permission with no verb ("files:/home/me") is a read; "files.write:/home/me" writes.
    public static string verb_of (string permission) {
        var head = permission.split (":", 2)[0];
        if (!head.contains (".") && permission.contains (":")) return "read";
        var parts = head.split (".");
        return parts[parts.length - 1];
    }

    public static bool is_read_permission (string permission) {
        return has (READ_VERBS, verb_of (permission));
    }

    // True for a name or permission that stands for something that is never a tool
    public static bool is_never (string text) {
        var w = words (text);
        foreach (var n in NEVER_WORDS) {
            if (has (w, n)) return true;
        }
        if (has (w, "delete") || has (w, "remove") || has (w, "erase")) {
            foreach (var f in FOR_GOOD) {
                if (has (w, f)) return true;
            }
            if (has (w, "for") && has (w, "good")) return true;
        }
        return false;
    }

    // Checks what a tool declares. Throws BAD_DECLARATION with the reason; the registry refuses the tool then.
    public static void validate (string name, ToolTier tier, string[] permissions, bool undoable) throws ToolError {
        if (name == "" || !Regex.match_simple ("^[a-z][a-z0-9_.]*$", name)) {
            throw new ToolError.BAD_DECLARATION ("The tool name '%s' is not a lowercase name such as document.outline.", name);
        }
        if (is_never (name)) {
            throw new ToolError.BAD_DECLARATION ("%s would send, forward, delete for good, unsubscribe, purchase or run a command: that is never a tool. Open the place where the person does it instead.", name);
        }
        if (permissions.length == 0) {
            throw new ToolError.BAD_DECLARATION ("%s declares no permissions.", name);
        }
        foreach (var p in permissions) {
            if (p == "" || !Regex.match_simple ("^[a-z][a-z0-9_.-]*(:[^\\s]+)?$", p)) {
                throw new ToolError.BAD_DECLARATION ("%s declares the permission '%s', which is not a name such as mail.read or files:/folder.", name, p);
            }
            if (is_never (p.split (":", 2)[0])) {
                throw new ToolError.BAD_DECLARATION ("%s declares %s, which is never a tool's permission.", name, p);
            }
            // Reading is only reading: a tool that can change something cannot say it is Read
            if (tier == ToolTier.READ && !is_read_permission (p)) {
                throw new ToolError.BAD_DECLARATION ("%s declares %s, which changes things, so it cannot be a Read tool.", name, p);
            }
            // Reaching the network sends the person's text away: that is an action
            if (p == "network" && tier != ToolTier.ACT) {
                throw new ToolError.BAD_DECLARATION ("%s declares network, which only an Act tool may.", name);
            }
        }
        if (tier == ToolTier.ACT && !undoable) {
            throw new ToolError.BAD_DECLARATION ("%s is an Act tool and has no way to undo it.", name);
        }
    }

    // What the person's choices for the app say for a tool, from the choices on each permission it declares. Anything not set
    // gets the tier's default: Read and Draft run (a draft is inert), Act asks.
    // chosen holds a Choice for each permission, or -1 where the person has not chosen
    public static Choice combine (ToolTier tier, int[] chosen) {
        bool any_ask = false, all_allow = chosen.length > 0;
        bool any_set = false;
        foreach (var c in chosen) {
            if (c < 0) {
                all_allow = false;
                continue;
            }
            any_set = true;
            if (c == Choice.NEVER) return Choice.NEVER;
            if (c == Choice.ASK) any_ask = true;
            if (c != Choice.ALLOW) all_allow = false;
        }
        if (any_ask) return Choice.ASK;
        if (any_set && all_allow) return Choice.ALLOW;
        return tier == ToolTier.ACT ? Choice.ASK : Choice.ALLOW;
    }

    // The decision for one call
    public static Decision decide (ToolTier tier, Choice choice, ToolSupport support, TurnState turn, string[] flagged,
                                   bool child_needs_parent = false) {
        if (support == ToolSupport.NONE) {
            return new Decision (Verdict.DENY, _("This model answers in words only."));
        }
        if (support == ToolSupport.READ_ONLY && tier != ToolTier.READ) {
            return new Decision (Verdict.DENY, _("A small model may only read: text it reads can mislead it."));
        }
        if (choice == Choice.NEVER) {
            return new Decision (Verdict.DENY, _("You turned this off in AI Settings."));
        }
        if (turn.calls >= turn.max_calls) {
            return new Decision (Verdict.DENY, _("That is as many steps as one question may take."));
        }
        if (tier == ToolTier.ACT && turn.acts >= TurnState.MAX_ACTS) {
            return new Decision (Verdict.DENY, _("That is as many changes as one question may make."));
        }
        if (tier == ToolTier.DRAFT && turn.drafts >= TurnState.MAX_DRAFTS) {
            return new Decision (Verdict.DENY, _("That is as many suggestions as one question may make."));
        }
        if (tier == ToolTier.ACT && child_needs_parent) {
            return new Decision (Verdict.DENY, _("A parent has to allow this."));
        }
        switch (tier) {
            case ToolTier.READ:
                return new Decision (choice == Choice.ASK ? Verdict.ASK : Verdict.RUN, "", flagged);
            case ToolTier.DRAFT:
                // A draft is inert, so it runs; the card says what is new in it
                return new Decision (Verdict.RUN, "", flagged);
            default:
                // Allowed in AI Settings only counts when nothing in this turn came from outside and nothing in the call is new
                var pre = choice == Choice.ALLOW && !turn.tainted && flagged.length == 0;
                // "Always allow" is never offered where outside text steered the turn or the call holds something new: a standing
                // permission must not be given on the say-so of a message
                return new Decision (pre ? Verdict.RUN : Verdict.ASK, "", flagged, !turn.tainted && flagged.length == 0);
        }
    }
}

}
