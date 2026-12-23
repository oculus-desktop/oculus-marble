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

`Marble.AskPanel` is the panel Quill, Cellmere, Lectern, Terminal, Web and Mail use. The app sets `system_prompt` (how to
behave), `context_text` (the selection or the part the person chose to share, sent only when they click Ask) and `hint`, and
gives the panel its tools with `use_tools (registry, app_id, draft_tool, draft_arg)`. **The panel never changes a document and
neither does app code reacting to it**: with tools registered there is no `accepted` signal. What a model may do is a tool
(below); a suggestion's Accept button is the button on a Draft tool's card. **Deprecated, still working:** `accepted`,
`rejected` and `accept_label` keep their old suggest-and-accept behaviour for an app that has not called `use_tools ()` yet
(tests/AskLegacyTest.vala). They are removed once every app has moved to tools; the lint flags new uses. With no model or no service it shows a prompt that opens AI Settings. The line
under the answer names the model and where it runs.

## Tools (ADR 0041)

Every action a model can cause is a `Marble.Tool`, registered with a `ToolRegistry`: a name, a description, an argument schema,
a **tier** and the **permissions** it needs. `ToolPolicy` (pure code, unit tested) refuses a bad declaration (a write permission
as Read, an Act with no undo, `network` below Act, anything that would send, forward, delete for good, unsubscribe, purchase or
run a command) and decides each call: the person's allow/ask/never per app and permission (`ToolSettings`, key `tool-permissions`
in `com.oculusdesktop.ai`), what the model supports (`ChatModel.tools`, `small`), taint, provenance and per-turn caps.

- **Read** runs and is logged; **Draft** runs but is inert until Accept on its card (the tool's `apply`); **Act** asks on its card
  (undoable); the policy never lets "always allow" apply in a turn that read outside text, or for a call with a name or address
  the person did not type and cannot see. An app whose `context_text` is outside text (a message, a web page) sets
  `AskPanel.context_source`: that turn counts as having read outside text, and the text vouches for no address. `context_known`
  lists what the app knows is on screen (the sender of the message in view). A card shows a new name or address apart, in bold.
- Handlers get a `ToolContext` that hands out only the capability objects of the permissions the tool declared.
- `ToolRunner` is the loop over `ModelsClient.chat ()`; `HumanGate` makes the card's Allow and Accept count only after a real
  click or key press (`tests/gate-wrapper.sh`); every call is logged to Activity (verb "used", kind "tool").
- `mail.draft_reply` takes only the message id and the text: the card shows, and the compose window gets, the message's sender and
  subject, so no message can talk the model into another address. `MailProvider.list_folders` (optional) backs `mail.list_folders`.
- A model that answers in words only still ends in a card: `draft_from_text` turns the answer into a call of the app's draft tool.
- Packs (`core/packs/`): `CorePack`, `DocumentPack` (plus `ManifestTool` for an engine's `tools.json`), `MailPack`,
  `CalendarPack`, `PagePack`, `TerminalPack`. An app registers the packs it wants, supplies the providers they ask for
  (`DocumentProvider`, `MailProvider`, ...), may leave tools out (`MailPack.exclude`, `CalendarPack.exclude`, `DocumentPack.exclude`),
  and adds its own tools through `Marble.FuncTool` or a `Marble.Tool` subclass.
- `tools/check-no-app-actions` (installed in `bindir`) is the lint every app runs in its tests: no new use of the deprecated Ask panel
  API, no asking the model directly, no tool without tier and permissions. Its allowlist (`.marble-lint-allow`) starts empty.

## One source, two toolkits

`widgets/AskPanel.vala` is compiled by both `gtk3/` and `gtk4/`; the few places GTK 3 and GTK 4 differ (adding children,
style classes, the style sheet, `show_all`) are small `#if GTK4` helpers at the top of the file, so the two cannot drift
apart. Build with `-Dgranite=6,9` (the default), `-Dgranite=9` or `-Dgranite=6`.

## Checking it

`meson test` runs the client, the tool policy, the packs and the lint against a stand-in service (`tests/fake-service.py`, which can return scripted `tool_calls`, injected ones included: see `tests/tool-script.json`). `-Dexamples=true` builds
`tests/ask-example` (GTK 4) and `tests/ask-example3` (GTK 3); `ASK_SHOT=<file>[,<seconds>[,<question>]]` saves the window and quits (see `.build/marble-shot.sh`).

## Not built yet

The Granite 7 build, a suggestion card that shows a diff, an AI Settings > Tools page, Family approval for Act tools (`ToolRunner.acts_need_parent`), the create, files and settings packs, a "turn on AI" action that installs the default model from
the panel (Drift and Atelier do this themselves), conversation history, and tool-free guards against instructions hidden
in `context_text` (the panel passes it as plain text; apps with untrusted content, mail and web pages, must add their own).
