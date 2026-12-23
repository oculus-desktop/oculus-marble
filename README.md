# Marble

Oculus-specific widgets and helpers that apps share, the way Granite carries elementary's (ADR 0039). One repository, one
package per Granite major, and a toolkit-free part under all of them.

| Part | Package | Status |
| --- | --- | --- |
| `core/` the model service client (`Marble.ModelsClient`) | `oculus-marble-core` | built, tested |
| `gtk4/` widgets for Granite 9 (`Marble.AskPanel`) | `oculus-marble9` | built, checked off-screen |
| widgets for Granite 7 (GTK 4) | `oculus-marble7` | not written |
| widgets for Granite 6 (GTK 3: Mail, Files) | `oculus-marble6` | not written |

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

## Checking it

`meson test` runs the client against a stand-in service (`tests/fake-service.py`). `-Dexamples=true` builds
`tests/ask-example`; `ASK_SHOT=<file>[,<seconds>[,<question>]]` saves the window and quits (see `.build/marble-shot.sh`).

## Not built yet

The Granite 7 and 6 builds, a suggestion card that shows a diff, a "turn on AI" action that installs the default model from
the panel (Drift and Atelier do this themselves), conversation history, and tool-free guards against instructions hidden
in `context_text` (the panel passes it as plain text; apps with untrusted content, mail and web pages, must add their own).
