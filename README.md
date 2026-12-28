# Marble

Oculus-specific widgets and helpers that apps share, the way Granite carries elementary's (ADR 0041). One repository, one
package per Granite major, and a toolkit-free part under all of them.

| Part | Package | Status |
| --- | --- | --- |
| `core/` the model service client (`Marble.ModelsClient`) | `oculus-marble-core` | built, tested |
| `core/Contractor.vala` (`Marble.Contractor`): the system's actions on files, with their submenus (Photos) | `oculus-marble-core` | built, tested |
| `core/DesktopTheme.vala` (`Marble.DesktopTheme`): the chosen desktop theme, for colours an app draws itself (Terminal, Code) | `oculus-marble-core` | built, tested |
| `widgets/` the Ask panel source, shared by both builds | | |
| `gtk4/SourceList.vala` (`Marble.SourceList`): elementary's source list for app sidebars (Code, Mail) | `oculus-marble7`, `oculus-marble9` | built, tested |
| `Marble.SourceList.places_style`, `drag_and_drop`, `add_footer_action`: a file manager's places sidebar (usage bars, eject, spinner, reorder, file drops as hooks for the app); off by default | `oculus-marble7`, `oculus-marble9` | built, tested, compared off-screen under Granite 9 and libadwaita |
| `gtk4/HeaderSplit.vala` (`Marble.follow_window_controls`): a sidebar header and a content header each get their side of the window's buttons | `oculus-marble7`, `oculus-marble9` | built, tested |
| `gtk4/TabBar.vala` (`Marble.style_tab_bar`): a file manager's tabs for `Adw.TabBar`, with the close button on the side of the window's own, or with `TabStyle.LINED` a browser's (lines under the header and between tabs, narrow pinned tabs); the app supplies New Tab and Closed Tabs as its start and end action widgets | `oculus-marble7`, `oculus-marble9` | built, tested, compared off-screen under Granite 9 and libadwaita |
| `gtk4/Flat.vala` (`Marble.FlatPage`, `FlatSidebar`, `FlatLayout`, `Marble.Flat`): flat windows that themes can make glass | `oculus-marble7`, `oculus-marble9` | built, tested |
| `gtk4/SettingsView.vala` (`Marble.SettingsView`): settings pages with tabs and search (Oculus Web) | `oculus-marble7`, `oculus-marble9` | built, tested |
| `gtk4/FileGrid.vala`, `FileCell.vala`, `FileItem.vala`, `FileView.vala` (`Marble.FileGrid`): a file manager's icon view over an app's own model, no file-system code | `oculus-marble7`, `oculus-marble9` | built, tested, compared off-screen under Granite 9 and libadwaita |
| `gtk4/FileList.vala`, `FileRows.vala` (`Marble.FileList`): the list view, with expandable folders and sortable columns | `oculus-marble7`, `oculus-marble9` | built, tested, compared off-screen under Granite 9 and libadwaita |
| `gtk4/FileColumns.vala` (`Marble.FileColumns`): the column view, with a place for the app's preview of a file | `oculus-marble7`, `oculus-marble9` | built, tested, compared off-screen under Granite 9 and libadwaita |
| `gtk4/EditableLabel.vala` (`Marble.EditableLabel`): renaming in place, one line or wrapped | `oculus-marble7`, `oculus-marble9` | built, tested |
| `gtk4/` widgets for Granite 9 (GTK 4) | `oculus-marble9` | built, checked off-screen |
| `gtk3/` widgets for Granite 6 (GTK 3: Files) | `oculus-marble6` | built, checked off-screen |
| `gtk4/` widgets for Granite 7 (GTK 4: Terminal, Code) | `oculus-marble7` | built |
| `gtk4/NavigationBar.vala` (`Marble.NavigationBar`): the address or path bar of a header bar | `oculus-marble7`, `oculus-marble9` | built, tested, compared off-screen under Granite 9 and libadwaita |
| `gtk4/Breadcrumbs.vala` (`Marble.Breadcrumbs`): a path as chevron crumbs that shrink when too long | `oculus-marble7`, `oculus-marble9` | built, tested, compared off-screen under Granite 9 and libadwaita |

## Flat windows

A window with no header bar of its own is built from `Marble.FlatPage` (append its header bar, then what it shows),
`Marble.FlatSidebar`, or `Marble.FlatLayout` for the two side by side. A layout of your own is marked with
`Marble.Flat.page ()` and `Marble.Flat.sidebar ()`. Under Watson they look like plain boxes. Under Stained Glass the whole
window becomes glass, with no code in the app: it is never given the `glass`, `background` or `glass-pane` classes by
hand. A window with a part that is none of these is left solid. New apps with a flat design use these.

## The client

`ModelsClient` talks to `$XDG_RUNTIME_DIR/oculus-models/api.sock`: `find_chat_model ()` picks the first installed chat or
coding model, `ask ()` streams an answer to a callback and can be cancelled, and `loaded_device ()` says where the model
runs (D-Bus `GetLoaded`). It reports a missing service (`UNAVAILABLE`) and a missing model (`NO_MODEL`) so apps can say so.

## The Ask panel

Every Ask button uses the icon Marble installs: `ai-ask` in colour (header bars with large icons) or `ai-ask-symbolic`.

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
- More packs: `FilesPack` (`files.list`, `files.read` read; `files.rename`, `files.move`, `files.trash` act, over GIO trash; the app
  names the folders it was granted and every tool declares only those: `files:/folder` to read, `files.write:/folder` to change,
  so a path outside cannot be named; `GioFiles` follows links before it compares), `SettingsPack` (`settings.search`,
  `settings.read`; `settings.change` act, from a catalogue of `SettingEntry` the system supplies; a `privileged` entry asks the
  system's `Authorizer` (polkit through Contractor) and its card says so first), `CreatePack` (`create.picture`, `create.music`,
  `create.video`, act: `ModelsCreate` asks oculus-models and saves into a folder; the undo trashes only what it made).
- Read adapters (`core/packs/Adapters.vala`): `WebPageProvider` turns a `ScriptRunner` (Oculus Web gives one over
  `WebKit.WebView.evaluate_javascript`) into the page pack's provider: the scripts only read; text and links are capped. `CleanTerminalProvider`
  does the same for a `TerminalSource` (the ghostty-gtk wrapper): control codes out, the end of long output kept.
- A tool may set `card_style` and implement `explain ()`: the card then shows what the call will change ("Screen brightness 80 → 30")
  before the person decides. The settings tool uses it.
- Every runner writes what its app offers to `$XDG_DATA_HOME/oculus-marble/tools/<app id>.json` (tool, tier, permissions, watched
  arguments, undoable): AI Settings > Tools lists it. A Flatpak app needs `--filesystem=xdg-data/oculus-marble/tools:create` to publish it.
- `tools/check-no-app-actions` (installed in `bindir`) is the lint every app runs in its tests: no new use of the deprecated Ask panel
  API, no asking the model directly, no running a tool itself (`tool.execute (ctx, ...)`), no tool without tier and permissions. Its
  allowlist (`.marble-lint-allow` in the app's source root) starts empty. To adopt it, add to the app's `meson.build`:

  ```meson
  lint = find_program('marble-lint-test', required: false)   # or dependency('marble-core-1').get_variable(pkgconfig: 'lint_test')
  if lint.found()
      test('marble-lint', lint, args: [meson.project_source_root(), 'src'])
  endif
  ```
  It exits 77 (skipped) without python3. `check-no-app-actions --rules` lists the rules.

## Settings pages

`Marble.SettingsView` is a window or dialog's worth of settings (GTK 4 only): `add_page (widget, name, title)` puts a page
behind a `Gtk.StackSwitcher` in the header bar, drawn in the accent colour. Search (the button, Ctrl+F or just typing) finds
the `Adw.PreferencesRow`s of every page by title and subtitle, and choosing one goes to it. `push_subpage`, `pop_subpage`
and `add_toast (Granite.Toast)` cover the rest; set `narrow` from a breakpoint to move the tabs to the bottom, and turn
`searchable` off where the pages have no preference rows. Pages may also be written as the view's
children in Blueprint. Inside an `Adw.NavigationView` (a settings plug) make it with `SettingsView.for_navigation ()`, which
keeps the outer back button. `Marble.StackSwitcher.style ()` gives tabs inside a page the same look.

## The icon view

The three file views share `Marble.FileView`: items are `Marble.FileItem`s (name, icon, thumbnail, emblems, state, colour
tag; emit `changed`), the signals `activated`, `context_menu_requested`, `middle_clicked`, `characters_typed`, `renamed`,
`drag_requested`, `drop_hover` and `dropped` carry items, and `zoom_level`, `select_item`, `select_all`, `reveal_item`,
`rename_selected` and `set_drop_types` work the same. `drop_hover` and `dropped` also pass the actions the source
offers, the pointer in the view and the modifier state (a handler may leave them off). Drags and drop targets offer
`Gdk.DragAction.ASK`: a right-button drag offers only that, so while `drag_requested` has a handler a right click on an
item asks for its menu on release; an answer the source does not offer becomes `ASK`. An `UNAVAILABLE` item is colourless
and fainter than a `CUT` one, name included. `FileList` and `FileColumns` have `folders_first` (on), and `FileList` emits
`expanded_changed` (item, expanded). `single_click_open` (on; all three views) off makes a click select and two clicks
open. `FileList` emits `sort_changed` (column, direction) when a title is clicked, and hidden columns take no width.
`FileColumns` has `selection_changed` (folder), `open_folder` (item) and `go_to_parent`. `Marble.FileGrid` takes a `Gtk.SelectionModel` (zoom 0 to 5).
`Marble.FileList` takes the folder's `GLib.ListModel` and a function giving a folder's children (zoom 0 to 4); add text
columns with `add_column` (a text function and a sorter), and call `resort` after renames. `Marble.FileColumns` takes the
same two (zoom 0 to 3), shows the app's widget for one selected file (`set_preview`), and leaves changing its root to the
app (`set_root`, on `activated` for a folder). Showing hidden files, menus and everything that touches files is the app's.
Geometry does not follow the theme: theme spacing is set to nothing, and only colours and control looks come from
Granite. Give text functions and sorters that do not hold the view's owner, or drop the view's model when closing, as with
any reference cycle.

An application that keeps the desktop theme's own lists and grids sets `theme_style` (theme selection, list headers,
column separators), `hover_marks = false` (no check mark or brightening) and `name_ellipsize` on any of the three;
`FileGrid.compact` and `name_lines`; `FileList.show_expanders`, `set_column_width`, `icon_margin` and `name_spacing`;
`FileColumns.column_width`, `folder_arrows`, `icon_margin`, `name_spacing` and `empty_text` ("" leaves an empty folder an
ordinary column). `FileItem.get_note` is a dim second
text, under the name in the grid and at the end of a row in columns (a list shows it with `add_column`). With
`theme_style` names are drawn with the application's own text rendering, not on whole pixels. Also on all three:
`name_tooltips`, and `renamable`, `user_zoom` and `blank_unselects`, which turn off in-place renaming, size changes by
Ctrl and unselecting by a click on blank space; `FileList` and `FileColumns` have `row_is_item`, for a right click
anywhere on a row to be one on its item.

A compact grid with `fill_columns` shares the whole width among its columns, each tile as wide as its column, with the
name a little lower and wider; `tooltips_on_name` shows a name's tooltip only over the name. `FileItem.get_tooltip`
replaces the name in that tooltip. `drag_actions`
is what a drag out offers (with ask among them, the right button offers only that). `FileList.reserve_emblems = false`
gives a row without emblems their room for its name.

`-Dexamples=true` builds `tests/file-view-example`; `tests/file-view-shots.py` compares it pixel by
pixel with a reference file manager (as a Granite 9 application; with `ELEMENTARY=1`, under the elementary stylesheet),
and `meson test --benchmark` times the views.

## The navigation bar and breadcrumbs

`Marble.NavigationBar` is a header bar's title widget: a left button (`left_icon_name`, `left_popover` or
`left_activated`), a field showing the app's `content` at rest and an entry while edited (`address` is what editing starts
from; `start_editing`, `start_search`, `accepted`, `text_edited`), a refresh button that stops while `loading`, and a
`progress` line. It is drawn as the desktop theme draws linked buttons (27 px, in a 40 px header) under any stylesheet, light and dark, in the system's accent, and widens with the window up to 860. A `Gtk.ListBox` in the suggestions takes the matching row looks. A file manager sets `fill_header` to have the bar take all the room between the header's buttons. The app fills `suggestions.child` and calls
`show_suggestions`, moves its selection on `suggestion_move`, and offers inline completion with `completion`. Ctrl+L edits
the address; `keep_buttons_while_editing` and `select_all_on_click = false` give a file manager's behaviour. A bar that
is crumbs only turns off `show_left_button`, `show_right_button` and `editable` (no editing by a click or Ctrl+L).

For a browser: `flat` gives its even colours, 32 px height and popover frame, all the room about the header's centre,
and a clear icon that leaves the suggestions as they are (without `text_edited`); `progress_line` a thin line along the bottom. `left_widget` puts the app's own widget in the left button's place, `action_button` is the right button (an
action name on it decides its sensitivity), and `text_field` is the `Gtk.Text` edited, with `composing` while an input
method is at work. `header_height` (40) is what the bar's header bar is given, the bar centred in it: an application
with its own header height sets that, again when the colour scheme changes it, or 0 to leave the header to the theme.
`Breadcrumbs.focus_crumbs` lets Tab and the arrows reach the crumbs. `return_pressed` comes before Return ends editing, `resume_editing` brings back the last text and
caret, and `keep_editing_on_header_click` leaves editing on. A button as `content` reads as plain text; suggestions may
be a list box, list view or grid view. In an `Adw.HeaderBar` the bar sets strict centring.

`Marble.Breadcrumbs` shows `Marble.Crumb`s (`set_crumbs`), with `activated` (with the modifiers), `middle_clicked`,
`context_menu_requested`, `drop_hover` and `dropped` by index, the drop signals with the same arguments and `ASK` as the
file views'. `Marble.SourceList`'s `files_dropped` and `files_inserted` pass the actions, pointer and modifiers too. What a
crumb or an address means is the app's.

`Marble.SourceList`: `files_hover` says what a drop would do or refuses it, `Item.draggable` pins an item,
`commit_on_focus_leave` off makes leaving a rename cancel it (`stop_editing` cancels at any time), and `expand_on_select`
off selects without opening what is collapsed around the item.
`-Dexamples=true` builds `tests/navigation-example`.

Under the Tokyo desktop theme the file views, the navigation bar, the breadcrumbs, the tabs and the places sidebar are
flat and square in the theme's colours. Each lays a second sheet over its own (`gtk4/Tokyo.vala`), loaded only while
GTK's theme name ends in `-tokyo`, so a new style with a shadow, a rounded corner or a fixed colour wants its Tokyo rule.

## One source, two toolkits

`widgets/AskPanel.vala` is compiled by both `gtk3/` and `gtk4/`; the few places GTK 3 and GTK 4 differ (adding children,
style classes, the style sheet, `show_all`) are small `#if GTK4` helpers at the top of the file, so the two cannot drift
apart. Build with `-Dgranite=6,9` (the default), `-Dgranite=9` or `-Dgranite=6`.

## Checking it

`meson test` runs the client, the tool policy, the packs and the lint against a stand-in service (`tests/fake-service.py`, which can return scripted `tool_calls`, injected ones included: see `tests/tool-script.json`). `-Dexamples=true` builds
`tests/ask-example` (GTK 4) and `tests/ask-example3` (GTK 3); `ASK_SHOT=<file>[,<seconds>[,<question>]]` saves the window and quits (see `.build/marble-shot.sh`).

## Not built yet

The Granite 7 build, a suggestion card that shows a diff, Family approval for Act tools (`ToolRunner.acts_need_parent`), a "turn on AI" action that installs the default model from
the panel (Drift and Atelier do this themselves), conversation history, and tool-free guards against instructions hidden
in `context_text` (the panel passes it as plain text; apps with untrusted content, mail and web pages, must add their own).

## Versions

Marble is versioned with the Platform: 27.0, released as tags `27.0-1`, `27.0-2`, …
