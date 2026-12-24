/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

namespace Marble {

// Read adapters for the page and terminal packs. They are toolkit-free: the web and terminal wrappers (Oculus Web's WebKit
// wrapper, the ghostty-gtk wrapper) supply the one thing that needs the toolkit, and these classes do the rest, so every app
// that shows a page or a terminal gives the model the same, capped text.

// Where the text of the web and terminal adapters is cut. The model sees the start of a page and the end of terminal output.
public const int ADAPTER_MAX_CHARS = 20000;

// What Oculus Web's WebKit wrapper supplies: runs a script in the page and gives back what it returned as text
// (WebKit.WebView.evaluate_javascript, the result's to_string ()).
public abstract class ScriptRunner : Object {
    public abstract async string run_script (string script) throws Error;
}

// page.read_text, page.read_selection and page.find_links over a ScriptRunner. It never clicks, types, navigates or submits:
// the scripts only read.
public class WebPageProvider : Object, PageProvider {
    public ScriptRunner runner { get; construct; }

    // Rendered text only (innerText leaves out scripts, styles and anything hidden)
    public const string TEXT_SCRIPT = "(function(){var b=document.body;return b?String(b.innerText||''):'';})()";
    public const string SELECTION_SCRIPT = "(function(){var s=window.getSelection();return s?String(s):'';})()";
    // "text - address" for each http or https link, once each, at most 200
    public const string LINKS_SCRIPT = "(function(){var seen={},out=[];var as=document.querySelectorAll('a[href]');"
        + "for(var i=0;i<as.length&&out.length<200;i++){var h=as[i].href;if(!/^https?:/i.test(h)||seen[h])continue;seen[h]=1;"
        + "var t=(as[i].innerText||as[i].getAttribute('aria-label')||'').replace(/\\s+/g,' ').trim();out.push((t||h)+' - '+h);}"
        + "return out.join('\\n');})()";

    public WebPageProvider (ScriptRunner runner) {
        Object (runner: runner);
    }

    public async string read_text () throws Error {
        return TerminalText.limit (tidy (yield runner.run_script (TEXT_SCRIPT)), ADAPTER_MAX_CHARS, false);
    }

    public async string read_selection () throws Error {
        return TerminalText.limit (tidy (yield runner.run_script (SELECTION_SCRIPT)), ADAPTER_MAX_CHARS, false);
    }

    public async string find_links () throws Error {
        var links = (yield runner.run_script (LINKS_SCRIPT)).strip ();
        return links != "" ? TerminalText.limit (links, ADAPTER_MAX_CHARS, false) : "There are no links on this page.";
    }

    // The page shows the translation where the person can see it (a sheet over the page, for example). The wrapper overrides this.
    public virtual async void show_translation (string text) throws Error {
        throw new ToolError.FAILED ("This page cannot show a translation.");
    }

    // Runs of blank lines are one blank line
    private static string tidy (string text) {
        try {
            return new Regex ("\\n{3,}").replace (text.strip (), -1, 0, "\n\n");
        } catch (RegexError e) {
            return text.strip ();
        }
    }
}

// What the ghostty-gtk wrapper supplies: the raw text of the last command's output and of the selection
public abstract class TerminalSource : Object {
    public abstract async string last_output () throws Error;
    public abstract async string selection () throws Error;
}

// terminal.read_last_output and terminal.read_selection over a TerminalSource: terminal control codes removed, the end of long
// output kept (that is where the error is).
public class CleanTerminalProvider : Object, TerminalProvider {
    public TerminalSource source { get; construct; }

    public CleanTerminalProvider (TerminalSource source) {
        Object (source: source);
    }

    public async string read_last_output () throws Error {
        return TerminalText.limit (TerminalText.clean (yield source.last_output ()), ADAPTER_MAX_CHARS, true);
    }

    public async string read_selection () throws Error {
        return TerminalText.limit (TerminalText.clean (yield source.selection ()), ADAPTER_MAX_CHARS, true);
    }
}

public class TerminalText : Object {
    // Takes out escape sequences (colors, cursor moves, window titles) and control characters, keeps tabs and new lines, and
    // lets a carriage return overwrite its line the way a terminal does (progress bars)
    public static string clean (string raw) {
        var out_text = new StringBuilder ();
        var line = new StringBuilder ();
        unowned uint8[] d = raw.data;
        int i = 0;
        var n = d.length;
        while (i < n) {
            uint8 c = d[i];
            if (c == 0x1b) {
                i++;
                if (i >= n) break;
                if (d[i] == 0x5b) {
                    // CSI: parameters, then a final byte 0x40 to 0x7e
                    i++;
                    while (i < n && !(d[i] >= 0x40 && d[i] <= 0x7e)) i++;
                    i++;
                } else if (d[i] == 0x5d) {
                    // OSC: up to BEL or ESC \
                    i++;
                    while (i < n && d[i] != 0x07 && !(d[i] == 0x1b && i + 1 < n && d[i + 1] == 0x5c)) i++;
                    i += (i < n && d[i] == 0x1b) ? 2 : 1;
                } else {
                    i++;
                }
                continue;
            }
            if (c == 0x0d) {
                if (i + 1 < n && d[i + 1] == 0x0a) {
                    i++;
                    continue;
                }
                line.truncate (0);
                i++;
                continue;
            }
            if (c == 0x0a) {
                out_text.append (line.str);
                out_text.append_c ('\n');
                line.truncate (0);
            } else if (c == 0x09 || c >= 0x20 && c != 0x7f) {
                line.append_c ((char) c);
            }
            i++;
        }
        out_text.append (line.str);
        return out_text.str.make_valid ().strip ();
    }

    // At most max characters, cut at the start (keep_end) or at the end, with a note where it was cut
    public static string limit (string text, int max, bool keep_end) {
        if (text.char_count () <= max) return text;
        if (keep_end) {
            var from = text.index_of_nth_char (text.char_count () - max);
            return "[earlier output left out]\n" + text.substring (from);
        }
        var to = text.index_of_nth_char (max);
        return text.substring (0, to) + "\n[the rest left out]";
    }
}

}
