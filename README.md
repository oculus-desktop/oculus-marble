# Marble

Oculus-specific widgets and helpers that apps share, the way Granite carries elementary's (ADR 0041). One repository, one
package per Granite major, and a toolkit-free part under all of them.

| Part | Package | Status |
| --- | --- | --- |
| `core/` the model service client (`Marble.ModelsClient`) | `oculus-marble-core` | built, tested |
| `widgets/` the Ask panel source, shared by both builds | | |
| `gtk4/` widgets for Granite 9 (GTK 4) | `oculus-marble9` | built, checked off-screen |
| `gtk3/` widgets for Granite 6 (GTK 3: Mail, Files) | `oculus-marble6` | built, checked off-screen |
| widgets for Granite 7 (GTK 4) | `oculus-marble7` | not written |

## The client

`ModelsClient` talks to `$XDG_RUNTIME_DIR/oculus-models/api.sock`: `find_chat_model ()` picks the first installed chat or
coding model, `ask ()` streams an answer to a callback and can be cancelled, and `loaded_device ()` says where the model
runs (D-Bus `GetLoaded`). It reports a missing service (`UNAVAILABLE`) and a missing model (`NO_MODEL`) so apps can say so.

## The Ask panel

`Marble.AskPanel` is the panel Quill, Cellmere, Lectern, Web and Mail use. The app sets `system_prompt` (how to behave),
`context_text` (the selection or the part the person chose to share, sent only when they click Ask), `hint` and
`accept_label`, and listens for `accepted (text)` and `rejected ()`. **The panel never changes a document**: accepting is
the app's decision, through its own undo. With no model or no service it shows a prompt that opens Settings, AI. The line
under the answer names the model and where it runs.

## One source, two toolkits

`widgets/AskPanel.vala` is compiled by both `gtk3/` and `gtk4/`; the few places GTK 3 and GTK 4 differ (adding children,
style classes, the style sheet, `show_all`) are small `#if GTK4` helpers at the top of the file, so the two cannot drift
apart. Build with `-Dgranite=6,9` (the default), `-Dgranite=9` or `-Dgranite=6`.

## Checking it

`meson test` runs the client against a stand-in service (`tests/fake-service.py`). `-Dexamples=true` builds
`tests/ask-example` (GTK 4) and `tests/ask-example3` (GTK 3); `ASK_SHOT=<file>[,<seconds>[,<question>]]` saves the window and quits (see `.build/marble-shot.sh`).

## Not built yet

The Granite 7 build, a suggestion card that shows a diff, a "turn on AI" action that installs the default model from
the panel (Drift and Atelier do this themselves), conversation history, and tool-free guards against instructions hidden
in `context_text` (the panel passes it as plain text; apps with untrusted content, mail and web pages, must add their own).
