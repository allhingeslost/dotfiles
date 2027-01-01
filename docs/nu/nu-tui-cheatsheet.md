## `tui`

Build interactive terminal UIs by composing tui subcommands.

You must use one of the following subcommands. Using this command as-is will only produce this help message.

Builders (tui table, tui split, ...) append widgets to a tui value. tui run shows it and returns one record: {action, focused, selected, page, values, rows, live, context}, where values holds every widget's state by id. tui debug returns the same record plus the painted screen and the resolved layout, for scripts and tests.

Data: a value piped into a builder is the shared data list. Builders never read a stream: a list stream, a range, or an external command's output is kept in the tui value and read while the TUI runs, so its rows appear as they are produced (1.. | each {|n| sleep 1sec; $n} | tui log). A stream keeps its newest 100k rows (older rows are dropped in batches, so up to 12.5k more may show). When the TUI closes, a stream still producing is stopped: an external command piped straight into a builder at once, and one behind other commands (^tail -f app.log | lines | tui log) at once in an interactive shell, elsewhere the next time it writes. Nushell code in a stream (an each closure) finishes the row it is on, and what it prints while the TUI runs lands on the TUI's screen. A tui value saved with let reads its stream the first time it runs; if that run read it to the end, later runs show the same rows. A widget can have its own rows with --data, or by piping into it inside a container's child list: tui split [(ls | tui table) (ps | tui table)]. A widget can also follow the highlighted row of a table, tree, or select. A closure on tui table, tree, log, progress, or label turns that row into what the widget shows, and --from <id> picks which one to follow; without it the widget follows the focused one, else the nearest, else one on another tab page, but never one that follows it back. --from without a closure shows the row itself. A widget with nothing to follow is an error when the TUI starts, and --data cannot be combined with --from or a closure.

Hooks: tui bind, menu actions, tui button, --on-select, and the tui run refresh closure all receive the state record and may return nothing, a new data list, {action: submit|quit, selected: ...}, or {action: select, index: 7} to move a table, tree, or select's highlight (id names the list, else the focused one; data replaces the data list first). A new data list replaces the shared data for the rest of the run: a piped stream no longer adds to it. tui context gives the app a record hooks read as $state.context and write with {action: context, value: {...}}, the state that is not in any widget.

Layout: tui split --sizes [30% 1fr] arranges children; tui box groups them with a border; tui tab makes a page. Bordered widgets take --title to rename their border (tui table --title files shows files (12)); tui label --titlebar fills the bar at the top. Colors come from $env.config.tui, and tui theme lays a TUI's own over them; --border on a widget or $env.config.tui.border_type picks its border lines by table --theme name (rounded, double, heavy, ...).

Search terms: ratatui, interactive, popup, terminal

Usage:
  > tui 

Subcommands:
  tui bind - Run a hook when a key is pressed anywhere in the TUI.
  tui box - Group widgets inside a titled, bordered box.
  tui button - Add a button that runs a hook, or submits its label, when activated.
  tui context - Give this TUI a record of its own state, shared by every hook.
  tui debug - Render a TUI without a terminal and return the screen plus the resolved layout, focus order, and pages.
  tui image - Add an image: a file by path, or its bytes.
  tui label - Add static text: inline, or as the title bar (--titlebar) or status bar (--status).
  tui log - Add an append-only log view. Streamed rows appear at the bottom.
  tui menu - Add a menu bar with mnemonics, dropdown items, and actions.
  tui preview - Show text or an image for the selected table, tree, or select row. Tab to it to scroll the text or zoom and pan the image.
  tui progress - Add a progress bar.
  tui run - Run a composed TUI until the user quits or submits a selection.
  tui search - Add a search box that filters tables, logs, trees, and selects as you type.
  tui select - Add a radio list of items, or a checkbox list with --multi.
  tui split - Lay out child widgets side by side (or stacked with --vertical) with draggable dividers.
  tui tab - Group widgets as a page in the tab bar.
  tui table - Add a navigable table. Pipeline rows become the rows; scalars show as one item column.
  tui textbox - Add an editable text field. Tab to focus it, then type.
  tui theme - Give this TUI its own colors, over those in $env.config.tui.
  tui tree - Add a tree for nested records or a directory walk.

Flags:
  -h, --help: Display the help message for this command

Command Type:
  > built-in

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ string │
  ╰───┴─────────┴────────╯

Examples:
  List TUI subcommands
  > tui

---

## `tui bind`

Run a hook when a key is pressed anywhere in the TUI.

The key is a chord string like ctrl+s, alt+r, f5, or x, or a reedline-style record {modifier: control, keycode: char_s} as in $env.config.keybindings. Chords separated by spaces make a sequence: m s fires on m then s. After m, a panel lists the keys that can follow with their `--label`s; a key that continues no sequence cancels it.

The hook receives the state record ({action, focused, selected, page, values, rows, live, context}) as $in and as its first parameter. Return nothing to change nothing, a value to replace the data list, or {action: submit, selected: ...} / {action: quit} to end the TUI.

A hook can also change one widget: {action: focus, id: view}; {action: resize, id: layout, sizes: [0 1fr]} gives a split new sizes; {action: context, value: {dir: /tmp}} merges into the app's tui context record ($state.context), and with id: view into that widget's part of it, running the closures that see the change again; {action: scroll, id: view, line: 40} scrolls a preview's text (a negative line counts from the end); {action: columns, id: files, columns: [name size]} changes which columns a table shows; {action: select, id: files, index: 3} moves a table, tree, or select's highlight to that row (counted as values.<id>.index counts; without id the focused list moves; add data: [...] to replace the rows first). A list of such records applies each in turn, and {action: data, value: [...]} in such a list replaces the data as a returned list would, so new rows and a highlight can go together. action is reserved: a record naming an unknown action, or a list mixing actions with other values, is an error, so return rows that have an action column as {action: data, value: $rows}.

{action: suspend, hook: {|state| ... }} lends the terminal to the hook: raw mode and mouse capture go off, the normal screen comes back, and a full-screen program (an editor, fzf) can run; what the hook returns is then applied as above, so a list replaces the data and nothing leaves things as they were. Add area: <widget id> to keep the TUI on screen round the hook's output instead: the cursor starts at that widget's top-left corner and $state.area holds its {x, y, width, height}, for a program that can draw in a region (fzf with --height and --margin).

A key cannot both fire on its own and start a sequence: tui bind m beside tui bind "m s" is an error when both have the same --when, or either has none and so is live whatever is focused.

--when <id> scopes the bind to the time that widget is focused; an id no widget has is an error when the TUI starts. If the hook then returns nothing, the key goes on to the widget as if the bind were not there, so a bind can claim a key for some rows and leave it for others.

Binds take precedence over the built-in keys, except Ctrl+C. A bind without a modifier does not fire while typing in a search or text box.

Search terms: keybinding, shortcut, hotkey

Usage:
  > tui bind {flags} <key> <hook> 

Flags:
  -h, --help: Display the help message for this command
  --when <string>: Only while this widget id is focused; a hook returning nothing passes the key on.
  --label <string>: What the key panel says this bind does, while a sequence awaits its next key.

Command Type:
  > built-in

Parameters:
  key <oneof<string, record>>: Chord like 'ctrl+s', a sequence like 'm s', or a {modifier, keycode} record.
  hook <closure(any)>: Closure run with the state record.

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  Reload the rows with Ctrl+R
  > ls | tui table | tui bind ctrl+r {|| ls } | tui run

  Submit the highlighted row's name with s
  > ls | tui table | tui bind s {|state| {action: submit, selected: $state.selected.name} } | tui run

  Page a PDF preview with PgDn only while the preview is focused
  > ls | tui split [(tui table) (tui preview --id view --on-change {|| {page: 1} } {|row, ctx| pdftoppm -png -singlefile -f $ctx.page -l $ctx.page $row.name | complete | get stdout })] | tui bind --when view pagedown {|s| {action: context, id: view, value: {page: ($s.values.view.context.page + 1)}} } | tui run

  Choose the columns with a two-key sequence; m alone shows the choices
  > ls | tui table --id files --columns [name size] | tui bind "m s" --label "size" {|| {action: columns, id: files, columns: [name size]} } | tui bind "m t" --label "modified" {|| {action: columns, id: files, columns: [name modified]} } | tui run

  Jump to the last row with g
  > [a b c] | tui table --id t | tui bind g {|state| {action: select, id: t, index: 2} } | tui debug --keys g | get values.t.row

  Use a reedline-style key record
  > [a b] | tui table | tui bind {modifier: control, keycode: char_q} {|| {action: quit} } | tui debug --keys ctrl+q | get action

---

## `tui box`

Group widgets inside a titled, bordered box.

Children stack vertically inside the border. Boxes nest and can sit inside tui split. Children are tui values built in parentheses: tui box "files" [(tui search) (tui table)].

Usage:
  > tui box {flags} <title> <children> 

Flags:
  -h, --help: Display the help message for this command
  --border <string>: Border lines, named like table --theme (rounded, double, heavy, ...).
  --id <string>: Widget id.
  --focus: Start with this widget focused.

Command Type:
  > built-in

Parameters:
  title <string>: Box title.
  children <list<any>>: Widgets inside the box, e.g. [(tui search) (tui table)].

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  A titled box inside a split
  > ls | tui split [(tui box "list" [(tui table)]) (tui preview)] | tui run

---

## `tui button`

Add a button that runs a hook, or submits its label, when activated.

Tab to the button and press Enter or Space, or click it. With a hook closure the button behaves like tui bind: the closure receives the state record and may return a new data list or {action: submit|quit, ...}. Without one, activating submits the label, so tui button Yes | tui button No is a confirm dialog.

Usage:
  > tui button {flags} <label> (hook) 

Flags:
  -h, --help: Display the help message for this command
  --id <string>: Widget id.
  --focus: Start with this widget focused.

Command Type:
  > built-in

Parameters:
  label <string>: Button text.
  hook <closure(any)>: Closure run with the state record when activated. (optional)

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  A yes/no confirm
  > tui label "Delete everything?" | tui button Yes | tui button No | tui debug --keys [tab enter] | get selected

  A button that saves the text box and quits
  > tui textbox --id name | tui button Save {|s| $s.values.name | save name.txt; {action: quit} } | tui run

---

## `tui context`

Give this TUI a record of its own state, shared by every hook.

The record is what a TUI knows that no widget holds: the directory a file browser is in, whether it shows dotfiles. Every hook reads it as $state.context, and tui run returns it. A hook changes it with {action: context, value: {...}}, which merges key by key (a nested record replaces the one under its key); a hook's $env changes end with the hook, so this is where such state lives.

Its views record keeps one part per widget id: views.view is what tui preview --id view --on-change returns for each new file and {action: context, id: view, value: {...}} merges into. A preview's closure sees the record without views and with its own part laid over as $ctx, and runs again when any key it sees changes. A second tui context merges over the first.

Search terms: state, shared, hook

Usage:
  > tui context <context> 

Flags:
  -h, --help: Display the help message for this command

Command Type:
  > built-in

Parameters:
  context <record>: What the TUI starts with.

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  A directory the hooks list, kept outside the rows
  > ls | tui table | tui context {dir: (pwd)} | tui bind backspace {|s| let up = $s.context.dir | path dirname; [{action: context, value: {dir: $up}} {action: data, value: (ls $up)}] } | tui run

  Shared keys a preview closure reads beside its own --on-change part
  > ls | tui split [(tui table) (tui preview --id view --on-change {|| {page: 1} } {|row, ctx| pdftoppm -png -singlefile -f $ctx.page -scale-to $ctx.width $row.name | complete | get stdout })] | tui context {width: 1600} | tui run

---

## `tui debug`

Render a TUI without a terminal and return the screen plus the resolved layout, focus order, and pages.

Use this to test a TUI in a script or CI, or to see why it looks the way it does. The result record has the same fields as tui run (action, focused, selected, page, values, rows, live, context) plus:
- screen: the painted buffer as a string
- widgets: the widget tree with each widget's layout rect, focusable, and per-kind fields: tables show resolved_columns and filtered rows; searches show their query; previews and --from widgets show the source they follow; lists show the search_scope that filters them
- focus: the tab order and the default focus
- pages: the tab bar entries

--keys replays tokens before painting, as a comma-separated string or a list: enter, esc, tab, shift+tab, up, down, left, right, home, end, pageup, pagedown, backspace, delete, space, insert, ctrl+c, alt+a, f1, a single character, type:hello, click:COL,ROW, drag:COL,ROW, scroll-up, scroll-down. action is render when the keys finished without Enter or quit. --until {|state| ...} stops the replay early once the closure returns true.

Piped streams are read until they end, for up to 5 seconds, before painting; each keeps its newest rows, as in tui run. live says whether one was still producing. A hook closure runs once with the state record, as tui run would.

Search terms: headless, test, render, inspect

Usage:
  > tui debug {flags} (hook) 

Flags:
  -h, --help: Display the help message for this command
  -k, --keys <oneof<list<string>, string>>: Key tokens to replay before painting.
  -u, --until <closure(any)>: Stop replaying keys once this returns true for the state record.
  -s, --size <list<int>>: Canvas [width height]. Default [80 24].
  -d, --dialog: Paint as a floating popup.

Command Type:
  > built-in

Parameters:
  hook <closure(any)>: Hook whose output replaces the data list, run once. (optional)

Input/output types:
  ╭───┬───────┬────────╮
  │ # │ input │ output │
  ├───┼───────┼────────┤
  │ 0 │ tui   │ record │
  │ 1 │ any   │ record │
  ╰───┴───────┴────────╯

Examples:
  Paint a title and status bar
  > tui label --titlebar "Demo" | tui label --status "ready" | tui debug | get screen

  Replay keys and read the selection
  > [{name: a}, {name: b}] | tui table | tui debug --keys [down enter] | get selected.name

  See where each widget landed
  > ls | tui split [(tui table) (tui preview)] | tui debug | get widgets.0.children | select id rect

  Stop replaying once a condition holds
  > [a b c] | tui table | tui debug --keys [down down down] --until {|s| $s.values.table-0.index == 1 } | get values.table-0.index

---

## `tui image`

Add an image: a file by path, or its bytes.

The same widget as tui preview, showing one fixed image instead of the highlighted row's file, so it needs no list to follow and several can sit side by side: tui split [(tui image a.png) (tui image b.png)]. It takes the same --image-fit, --image-width, and --image-height flags, and $env.config.tui.image_protocol applies.

The file is read and the image decoded on a thread, so a large one does not hold up the rest of the TUI; the pane says (loading...) until it is ready.

Usage:
  > tui image {flags} <source> 

Flags:
  -h, --help: Display the help message for this command
  --title <string>: Border title, in place of the widget's name. Counts, state, or the previewed file follow in parentheses.
  --border <string>: Border lines, named like table --theme (rounded, double, heavy, ...).
  --image-fit <string>: How an image is sized in its pane: fit (shrink to the pane, never grow), scale (fill the pane), crop (one pixel per pixel, clipped). Default: fit.
  --image-width <oneof<int, string>>: Widest an image may be: cells, or a percentage of the pane like "50%".
  --image-height <oneof<int, string>>: Tallest an image may be: cells, or a percentage of the pane like "50%".
  --id <string>: Widget id.
  --focus: Start with this widget focused.

Command Type:
  > built-in

Parameters:
  source <oneof<path, binary>>: Path of an image file, or its bytes.

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  Show an image file
  > tui image logo.png | tui run

  Two images side by side, each at most 40 cells wide
  > tui split [(tui image a.png --image-width 40) (tui image b.png --image-width 40)] | tui run

  Read an image's size and format without a terminal
  > tui image logo.png | tui debug | get values.image-0.image

---

## `tui label`

Add static text: inline, or as the title bar (--titlebar) or status bar (--status).

Without a flag the text is drawn where it appears in the layout. --titlebar puts it on the one-line bar at the top (also used as the dialog title). --status puts it on the bottom bar, where live focus/filter/row hints are appended, and key hints for the keys that do something (tab:focus with more than one widget to focus, [:page with tab pages, q:quit) unless a tui bind takes the key. ANSI colors in the status text are drawn; the title bar drops them.

A closure instead of text makes the label follow a list: it receives the highlighted row of --from (or the nearest table/tree/select) and its output is shown. A closure with no table, tree, or select to follow is an error when the TUI starts.

Usage:
  > tui label {flags} (text) 

Flags:
  -h, --help: Display the help message for this command
  --titlebar: Show as the title bar at the top.
  --title: Show as the title bar at the top (deprecated, use --titlebar).
  --status: Show as the status bar at the bottom.
  --id <string>: Widget id.
  --focus: Start with this widget focused.
  --data <any>: Data for this widget alone, instead of the outer pipeline's. Not with --from or a closure.
  --from <string>: Id of the table, tree, or select whose highlighted row drives this widget.

Command Type:
  > built-in

Parameters:
  text <oneof<string, closure(any)>>: Label text, or a closure over the source row. (optional)

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  Title and status around a table
  > ls | tui label --titlebar "files" | tui table | tui label --status "enter: pick  q: quit" | tui run

  Inline text above a text box
  > tui label "new name" | tui textbox | tui debug | get screen

  A label that follows the highlighted row
  > ls | tui table | tui label {|row| $"size: ($row.size)" } | tui run

---

## `tui log`

Add an append-only log view. Streamed rows appear at the bottom.

Follows the tail as new items arrive. Mouse wheel and Up/Down scroll; scrolling up pauses follow until you hit the bottom again. --max-lines keeps that many newest lines in the view. Each item is one line: line breaks in it show as spaces. A stream keeps its newest 100,000 rows, or --max-lines if that is more.

With a closure the log shows the closure's output for the highlighted row of a table, tree, or select instead of the piped data, e.g. tui log --from table-0 {|row| open $row.name | lines }. It follows the one named by --from, else the focused one, else the nearest, which may be on another tab page. A closure with no table, tree, or select to follow is an error when the TUI starts; to show a stream, pipe it in without a closure.

Usage:
  > tui log {flags} (source) 

Flags:
  -h, --help: Display the help message for this command
  --title <string>: Border title, in place of the widget's name. Counts, state, or the previewed file follow in parentheses.
  --border <string>: Border lines, named like table --theme (rounded, double, heavy, ...).
  --max-lines <int>: Keep only the last N lines (default 10000).
  --id <string>: Widget id.
  --focus: Start with this widget focused.
  --data <any>: Data for this widget alone, instead of the outer pipeline's. Not with --from or a closure.
  --from <string>: Id of the table, tree, or select whose highlighted row drives this widget.

Command Type:
  > built-in

Parameters:
  source <closure(any)>: Closure over the highlighted row of --from, or of the nearest table, tree, or select, whose output is shown. (optional)

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  Live log of a slow stream
  > 1.. | each {|n| sleep 100ms; $"tick ($n)"} | tui label --titlebar "ticks" | tui log | tui run

---

## `tui menu`

Add a menu bar with mnemonics, dropdown items, and actions.

Each entry is a string, or a record {name, items?, action?}. items is a list of the same shape and opens as a dropdown; action is a hook closure.

Mnemonics: & before a letter in a name picks it ("&File" shows as File with F underlined); otherwise the first letter is used. Alt+letter opens that bar item from anywhere except a text field. Inside an open dropdown, the letter alone picks the item. Left/Right (or h/l) move along the bar, Down/Enter open a dropdown, Up/Down move inside it, Esc closes it.

Activating an item with an action runs it as a hook: it receives the state record, a returned value replaces the data list, {action: submit|quit} ends the TUI, and an error goes to the status bar. Activating an item without an action submits it: selected is {menu: "File", item: "Open", row: <highlighted row>} for a dropdown entry, or the bar item's name.

The menu is top-level chrome and cannot be nested in tui split or tui box. --border sets the lines around its dropdowns.

Usage:
  > tui menu {flags} <items> 

Flags:
  -h, --help: Display the help message for this command
  --border <string>: Border lines, named like table --theme (rounded, double, heavy, ...).
  --id <string>: Widget id.
  --focus: Start with this widget focused.

Command Type:
  > built-in

Parameters:
  items <list<any>>: Bar entries: strings or {name, items?, action?} records.

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  A plain bar; Enter submits the item name
  > tui label --titlebar "Editor" | tui menu ["&File" "&Edit" "&View"] | tui table | tui debug --keys "alt+e,enter" | get selected

  Dropdowns with actions that reload the table, and a Quit entry that submits
  > ls | tui menu [{name: "&File", items: [{name: "&Reload", action: {|| ls }} "&Quit"]} {name: "&View", items: [{name: "&Sizes", action: {|| ls | sort-by size }}]}] | tui table | tui run

---

## `tui preview`

Show text or an image for the selected table, tree, or select row. Tab to it to scroll the text or zoom and pan the image.

Without a closure, the row's name (or the row itself when it is a string) is read as a file path, up to --max-bytes. Directories and binary files show a short note.

An image file (PNG, JPEG, GIF, WebP, BMP, ICO, TIFF) is drawn with the terminal's graphics protocol: Kitty, Sixel, or iTerm2, else as colored half blocks. --image-fit sizes it in the pane and --image-width / --image-height cap that size; every mode keeps the aspect ratio. Images decode on a thread, so the list keeps moving while a large one loads.

With --threads, the file read or the closure runs on a thread and the pane says (loading...) until it is done, so holding an arrow key over slow sources keeps the list moving. Moving on before it finishes interrupts the closure and kills any external it started. Images always decode on a thread.

The pane takes focus with Tab or a click. Text then scrolls with the arrows, j/k, PageUp/PageDown, Home/End. An image zooms with +/-, pans with the arrows or hjkl, and 0 shows it as first drawn; the zoom and pan are in the widget's image value and reset when the previewed file changes. $env.config.tui.image_protocol forces a protocol, or none to describe images as text. Under Kitty each widget transmits its images under one id, so a new image replaces the last one in the terminal, and the id is freed when the TUI exits. tui image shows a fixed image the same way.

A closure with no parameters transforms that file text: it receives the contents as $in, with content_type in pipeline metadata, so { nu-highlight } colors source files. Images skip it.

A closure with one parameter is the source: it receives the selected row and whatever it returns is shown. Nothing is read from disk, so any column or computed value can be previewed: {|row| $row.event | to nuon } or {|row| open --raw $row.path }. Bytes it returns are drawn as an image when they are one.

A second parameter receives the context: the app's tui context record with this pane's own part laid over, views.<id> of it. When the file on show changes (for rows with no name column, the row), that part starts over as what the --on-change hook returns ({|s| {page: 1} }, or nothing without one), until a hook returns {action: context, id: <this id>, value: {...}}, which merges into it; a change to any key the closure sees runs it again. That is how a key turns a PDF page: {|row, ctx| ... -f $ctx.page ...}. The context and the text scroll are in the widget's value as context and scroll; a hint string in the context replaces the status bar hint while the pane is focused, and {action: scroll, id, line} moves the text.

The preview follows the focused list, else the nearest one in the same container. --from names one explicitly.

The border shows the previewed file's name. With --title, the title comes first and the file name follows in parentheses: --title src shows src (Cargo.toml).

Usage:
  > tui preview {flags} (transform) 

Flags:
  -h, --help: Display the help message for this command
  --title <string>: Border title, in place of the widget's name. Counts, state, or the previewed file follow in parentheses.
  --border <string>: Border lines, named like table --theme (rounded, double, heavy, ...).
  --image-fit <string>: How an image is sized in its pane: fit (shrink to the pane, never grow), scale (fill the pane), crop (one pixel per pixel, clipped). Default: fit.
  --image-width <oneof<int, string>>: Widest an image may be: cells, or a percentage of the pane like "50%".
  --image-height <oneof<int, string>>: Tallest an image may be: cells, or a percentage of the pane like "50%".
  --from <string>: Table, tree, or select id to follow.
  --max-bytes <int>: Maximum bytes to read from a file (default 65536).
  --on-change <closure(any)>: A hook run when the file on show changes (for rows with no name column, the row), with the state record (values.<id>.row is the new row); what it returns is this pane's part of the app context (views.<id>) until {action: context, id} hooks change it.
  -t, --threads: Read the file or run the closure on a thread, so a slow source (a PDF rasteriser) does not hold up the list.
  --id <string>: Widget id.
  --focus: Start with this widget focused.

Command Type:
  > built-in

Parameters:
  transform <closure(any, any)>: No parameters: transform file text ($in). One parameter: produce text from the row. Two: the row and the context. (optional)

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  File list on the left, highlighted contents on the right
  > ls | tui split [(tui table) (tui preview { nu-highlight })] | tui run

  Preview a value from the row instead of a file
  > $env.config.keybindings | tui split [(tui table) (tui preview {|row| $row.event | to nuon })] | tui run

  Images at most half the pane wide, never scaled up
  > ls | tui split [(tui table) (tui preview --image-width "50%")] | tui run

---

## `tui progress`

Add a progress bar.

The bar shows --value, or otherwise reads its data: a number, a {value, total} record's value, or the last number in a list, so a streamed counter drives it live. Values above 1 are read out of --total (default 100).

With a closure the bar follows the highlighted row of a table, tree, or select instead, e.g. tui progress --from table-0 {|row| $row.pct }. It follows the one named by --from, else the focused one, else the nearest, which may be on another tab page. A closure with no table, tree, or select to follow is an error when the TUI starts. --value and --data cannot be combined with --from or a closure.

Usage:
  > tui progress {flags} (source) 

Flags:
  -h, --help: Display the help message for this command
  -v, --value <number>: Fixed value to show.
  -t, --total <number>: Value that fills the bar (default 1, or 100 for values above 1).
  -l, --label <string>: Text before the percentage.
  --id <string>: Widget id.
  --focus: Start with this widget focused.
  --data <any>: Data for this widget alone, instead of the outer pipeline's. Not with --from or a closure.
  --from <string>: Id of the table, tree, or select whose highlighted row drives this widget.

Command Type:
  > built-in

Parameters:
  source <closure(any)>: Closure over the highlighted row of --from, or of the nearest table, tree, or select, that yields the value. (optional)

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  A static bar at 40%
  > tui progress --value 0.4 --label copying | tui debug | get screen

  A bar driven by a stream
  > 1..100 | each {|n| sleep 50ms; $n } | tui progress --total 100 | tui run

---

## `tui run`

Run a composed TUI until the user quits or submits a selection.

Interactive keys:
- Tab / Shift+Tab: move focus between widgets
- [ / ] or Ctrl+Tab: switch tabs; 1-9: jump to a tab
- Arrows, hjkl, PageUp/PageDown, Home/End: move in lists; scroll logs
- Space: check a row in a --multi list
- Type in a focused search box or text box; q is a character there
- Mouse: click to focus/select, scroll, drag split handles and dialog chrome
- Enter: submit the focused widget's selection and return a record
- q / Esc (when not typing, or typing with nothing else to focus) or Ctrl+C: quit

The result is {action, focused, selected, page, values, rows, live, context}. action is submit or quit; selected is the focused widget's selection (a table row, checked rows with --multi, a text box's text, ...); values holds every widget's state by id, e.g. values.table-0.index.

A closure runs as a hook with the state record as $in: its output replaces the data list (a piped stream then stops adding to it), {action: submit, selected: ...} ends the TUI, {action: select, index: 3} moves the focused list's highlight, null does nothing. --refresh 1sec { ls } re-runs it on that interval; without --refresh it runs once at start.
--dialog opens a floating popup on the alternate screen; --size [70 20] sets its size. A hook can run a tui run --dialog of its own to ask for a value: it opens over the running TUI, which stays in view behind it. A hook error shows in the status bar, or on the bottom border without one; a later hook that succeeds clears it.

To render without a terminal, or to replay keys in a test, use tui debug.

Search terms: interactive, display, popup

Usage:
  > tui run {flags} (hook) 

Flags:
  -h, --help: Display the help message for this command
  -d, --dialog: Show a floating, draggable, resizable popup on the alternate screen.
  -s, --size <list<int>>: Popup [width height] with --dialog. Default: 3/4 of the terminal.
  -r, --refresh <duration>: How often to re-run the hook (e.g. 1sec).
  --no-mouse: Disable mouse capture.

Command Type:
  > built-in

Parameters:
  hook <closure(any)>: Hook whose output replaces the data list. Used with --refresh. (optional)

Input/output types:
  ╭───┬───────┬────────╮
  │ # │ input │ output │
  ├───┼───────┼────────┤
  │ 0 │ tui   │ record │
  │ 1 │ any   │ record │
  ╰───┴───────┴────────╯

Examples:
  Pick a file
  > ls | tui label --titlebar "files" | tui table | tui run | get selected.name

  Refresh a file list every second, in a popup
  > ls | tui table | tui run --dialog --refresh 1sec { ls }

  Read a text box by id after submit
  > tui textbox --id name | tui run | get values.name

---

## `tui search`

Add a search box that filters tables, logs, trees, and selects as you type.

--bind focuses this search box from anywhere except a text field (for example --bind / or --bind ctrl+r). Esc clears the query; Esc again leaves the box. Enter submits the selection of the list it filters: its highlighted row, or its checked rows with --multi. The highlight and checks stay on their rows while the query changes (when the query hides the highlighted row, the highlight moves to the next row shown, else the last), and checked rows the query hides are still submitted.

Matching is a case-insensitive substring over every field by default. --fuzzy uses the same matcher as input list --fuzzy, --case-sensitive respects case, and --columns [name] matches only those columns.

Scope comes from position: a search box in the outer pipeline filters every list; one placed inside tui split [...] or tui box "name" [...] filters only the widgets in that container.

Usage:
  > tui search {flags} 

Flags:
  -h, --help: Display the help message for this command
  --title <string>: Border title, in place of the widget's name. Counts, state, or the previewed file follow in parentheses.
  --border <string>: Border lines, named like table --theme (rounded, double, heavy, ...).
  --placeholder <string>: Placeholder text (default: the --title, else 'search').
  --bind <string>: Key that focuses search, for example '/' or 'ctrl+r'.
  -f, --fuzzy: Fuzzy matching instead of substring.
  -s, --case-sensitive: Respect case when matching.
  --columns <list<string>>: Match only these record columns.
  --id <string>: Widget id.
  --focus: Start with this widget focused.

Command Type:
  > built-in

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  Filter a table from a search box
  > [{name: alpha},{name: beta}] | tui search --placeholder "filter" --bind / | tui table | tui debug --keys "/,type:be,tab,enter" | get selected.name

  Fuzzy match on one column
  > [{name: alpha},{name: gamma}] | tui search --fuzzy --columns [name] | tui table | tui debug --keys "tab,type:gm,enter" | get selected.name

---

## `tui select`

Add a radio list of items, or a checkbox list with --multi.

Items come from the list argument, from --data, or from the pipeline. Up/Down move, Space checks (with --multi), Enter submits the chosen item(s); --index submits their positions in the unfiltered items instead.

--display picks the text shown for each item: a column name for records, or a closure over the item. The original item is what gets selected, as with input list --display.

Usage:
  > tui select {flags} (items) 

Flags:
  -h, --help: Display the help message for this command
  --title <string>: Border title, in place of the widget's name. Counts, state, or the previewed file follow in parentheses.
  --border <string>: Border lines, named like table --theme (rounded, double, heavy, ...).
  -d, --display <oneof<string, closure(any)>>: Column or closure that produces each item's label.
  -i, --index: Select item indexes instead of items.
  --id <string>: Widget id.
  --focus: Start with this widget focused.
  --data <any>: Data for this widget alone, instead of the outer pipeline's. Not with --from or a closure.
  --from <string>: Id of the table, tree, or select whose highlighted row drives this widget.
  --on-select <closure(any)>: Hook run when the highlighted row changes; receives the state record.
  -m, --multi: Space toggles rows; the selection is the checked rows.

Command Type:
  > built-in

Parameters:
  items <list<any>>: Items to choose from. Defaults to the widget's data rows. (optional)

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  Pick one of three options
  > tui select [small medium large] | tui debug --keys [down enter] | get selected

  Check several files by name
  > ls | tui select --multi --display name | tui run | get selected.name

---

## `tui split`

Lay out child widgets side by side (or stacked with --vertical) with draggable dividers.

Children are tui values built in parentheses: tui split [(tui table) (tui preview)]. A child can carry its own rows: [(ls | tui table) (ps | tui table)]. Splits nest.

--sizes gives one size per child: an int is cells (20), "30%" a share of the split, "1fr" a share of what is left ("2fr" twice as much), "min:10" / "max:40" bounds. Missing entries are 1fr. --ratio 60 is shorthand for --sizes [60% 1fr]. Drag a divider with the mouse, or Tab to the split and use arrows/hjkl to move the first divider: one cell per press, or a few on splits wider than 100 cells.

Usage:
  > tui split {flags} <children> 

Flags:
  -h, --help: Display the help message for this command
  -v, --vertical: Stack children top to bottom.
  -s, --sizes <list<any>>: One size per child: cells, "30%", "1fr", "min:N", "max:N".
  -r, --ratio <int>: Percent of space for the first child; the rest share the remainder.
  --id <string>: Widget id.
  --focus: Start with this widget focused.

Command Type:
  > built-in

Parameters:
  children <list<any>>: Widgets to arrange, e.g. [(tui table) (tui preview)].

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  Table on the left, file preview on the right
  > ls | tui split --sizes [40% 1fr] [(tui table --columns [name size]) (tui preview)] | tui run

  A fixed 30-cell sidebar
  > ls | tui split --sizes [30 1fr] [(tui tree --walk) (tui preview)] | tui run

  Two tables with their own rows
  > tui split [(ls | tui table) (ps | tui table)] | tui run

---

## `tui tab`

Group widgets as a page in the tab bar.

Each tui tab in the outer pipeline is a page and the tab bar shows whenever any exists. Click a tab, press 1-9, or use [ ] / Ctrl+Tab to switch. Chrome (title, menu, search, status) stays visible on every page.

Tabs cannot be nested; for a titled box inside a split use tui box.

Children are tui values built in parentheses: tui tab "files" [(tui table) (tui preview)].

Usage:
  > tui tab {flags} <title> <children> 

Flags:
  -h, --help: Display the help message for this command
  --id <string>: Widget id.
  --focus: Start with this widget focused.

Command Type:
  > built-in

Parameters:
  title <string>: Tab title.
  children <list<any>>: Widgets on this tab, e.g. [(tui table) (tui preview)].

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  The same rows as a table and as a tree, on two tabs
  > ls | tui tab "table" [(tui table)] | tui tab "tree" [(tui tree --walk)] | tui run

---

## `tui table`

Add a navigable table. Pipeline rows become the rows; scalars show as one item column.

Up/Down, j/k, PageUp/PageDown, Home/End, and mouse wheel move the selection. Enter submits the current row (--index submits its index in the input, as values.<id>.index holds it). With --multi, Space checks rows and the selection is the checked rows. A tui search widget filters rows as you type; the highlight and checks stay on their rows, and checked rows the filter hides are still submitted. Streams append while the TUI runs; a stream keeps its newest 100,000 rows.

--data gives this table its own rows; a closure makes it a detail view of the highlighted row of another table, tree, or select (the one named by --from, else the focused one, else the nearest, which may be on another tab page): tui table --from tree-0 {|node| ls $node.name }. A closure with no other table, tree, or select to follow is an error when the TUI starts. --on-select runs a hook whenever the highlight moves.

--capture-keys turns a chord pressed on the focused table (for example Ctrl+R) into the filter query, so a keybinding table filters to bindings that match that chord. Rows with modifier/keycode fields match reedline-style chords.

Usage:
  > tui table {flags} (source) 

Flags:
  -h, --help: Display the help message for this command
  --title <string>: Border title, in place of the widget's name. Counts, state, or the previewed file follow in parentheses.
  --border <string>: Border lines, named like table --theme (rounded, double, heavy, ...).
  --columns <list<string>>: Columns to show. Defaults to the columns of the input table.
  --column-sizes <list<any>>: One width per shown column, as in tui split --sizes; missing entries are "1fr".
  --capture-keys: A chord pressed on the focused table becomes the filter query.
  -i, --index: Select row indexes instead of rows.
  -o, --icons: Put each path cell's file icon before it, as table --icons does (needs a Nerd Font).
  --path-columns <list<string>>: Columns to color and icon as paths (LS_COLORS, under the rules of $env.config.tui.file_styles), as metadata set --path-columns marks them: for a column of bare names beside the data's own name.
  --id <string>: Widget id.
  --focus: Start with this widget focused.
  --data <any>: Data for this widget alone, instead of the outer pipeline's. Not with --from or a closure.
  --from <string>: Id of the table, tree, or select whose highlighted row drives this widget.
  --on-select <closure(any)>: Hook run when the highlighted row changes; receives the state record.
  -m, --multi: Space toggles rows; the selection is the checked rows.

Command Type:
  > built-in

Parameters:
  source <closure(any)>: Closure over the highlighted row of --from, or of the nearest other table, tree, or select, whose output is this table's rows. (optional)

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  List files with their icons, the names shown bare but colored and iconed as paths
  > ls | insert file { $in.name | path basename } | tui table --columns [file size] --icons --path-columns [file] | tui run

  Show a small table and pick a row
  > [{name: foo, size: 1}, {name: bar, size: 2}] | tui table --columns [name size] | tui debug --keys down,enter | get selected.name

  Rename the border title; the row count stays
  > ls | tui table --title files | tui debug | get screen

  A narrow first column; the second takes the rest
  > [{time: '12:34:56', entry: 'A very long entry'}] | tui table --column-sizes [10 1fr] | tui debug | get screen

  Check several rows and submit them
  > [a b c] | tui table --multi | tui debug --keys [space down space enter] | get selected

  A detail table driven by a tree
  > ls | tui split [(tui tree --walk) (tui table --from tree-0 {|node| ls $node.name })] | tui run

  Keybinding explorer: press a chord to filter
  > $env.config.keybindings | tui table --capture-keys --columns [name modifier keycode] | tui run

---

## `tui textbox`

Add an editable text field. Tab to focus it, then type.

While focused, q is a character, Esc leaves the field, Enter submits the TUI with the text as selected. The text is also returned under values keyed by widget id.

Usage:
  > tui textbox {flags} 

Flags:
  -h, --help: Display the help message for this command
  --title <string>: Border title, in place of the widget's name. Counts, state, or the previewed file follow in parentheses.
  --border <string>: Border lines, named like table --theme (rounded, double, heavy, ...).
  --placeholder <string>: Shown when empty.
  --value <string>: Initial text.
  --id <string>: Widget id.
  --focus: Start with this widget focused.

Command Type:
  > built-in

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  Type into a text box and submit (headless)
  > tui textbox --placeholder "name" | tui debug --keys "type:Ada,enter" | get selected

---

## `tui theme`

Give this TUI its own colors, over those in $env.config.tui.

The record's keys are the slots of $env.config.tui, all but image_protocol, which only the config sets; the config's slots are checked the same way when a TUI starts. Colors: title_bar, status_bar, border, border_focused, selected, header, muted, highlight, tab_active, tab_inactive, progress, button, surface, backdrop; each takes a color name, #rrggbb, or {fg, bg, attr}. border_type takes a table --theme name.

file_styles is a list of rules for path cells, the first one a file matches winning. A rule can ask for kind (dir, file, symlink, orphan, a symlink whose target is gone), mime_type and mode (globs, as image/* and ??x*, the mode as ls -l shows it, which Windows lacks), and ext (ignoring case); the last three also take a list, any of which may match. All it asks for must hold. It looks like fg, bg, and attr, and under --icons icon replaces the file's glyph. A rule changes only what it sets: the rest, and a file no rule matches, follows LS_COLORS as ls does. A TUI's list replaces the config's.

Glyphs: title_caps, status_caps, tab_caps, and selected_caps take {open, close}, a one-cell glyph each (or empty), drawn in the text's fill color at the ends of the title bar's text, each status segment, each tab's title, and the highlighted row of a table, select, or tree: powerline's half circles, {open: "\u{e0b6}", close: "\u{e0b4}"} in a Nerd Font, make pills as yazi's. With caps the title and status bars no longer fill their line. check (--multi marks) and radio (tui select) take {on, off} of one width; tree_open and tree_closed an arrow each; progress_fill the gauge's one-cell fill.

Slots left out keep the config's value, so a script can expose its look as $env.<app>.theme and lay that over the user's config.

Search terms: color, style, palette

Usage:
  > tui theme <slots> 

Flags:
  -h, --help: Display the help message for this command

Command Type:
  > built-in

Parameters:
  slots <record>: Slot names to colors, as in $env.config.tui.

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  A solid highlight bar and red directories for one TUI
  > ls | tui table | tui theme {selected: {bg: "#3b4252"}, file_styles: [{kind: dir, fg: red}]} | tui run

  Powerline pills on the bars and tabs, and round the highlighted row (needs a Nerd Font)
  > ls | tui label --titlebar files | tui tab a [(tui table)] | tui theme {title_caps: {open: "\u{e0b6}", close: "\u{e0b4}"}, tab_caps: {open: "\u{e0b6}", close: "\u{e0b4}"}, selected_caps: {open: "\u{e0b6}", close: "\u{e0b4}"}} | tui run

  Let users restyle a script through an env record
  > ls | tui table | tui theme ($env.browser?.theme? | default {}) | tui run

---

## `tui tree`

Add a tree for nested records or a directory walk.

Up/Down move. Right or l expands, Left or h collapses. Enter submits the selected node; with --multi, Space checks nodes, and checked nodes that a collapsed parent or a filter hides are still submitted. --walk treats type == dir rows as folders and lists them on expand; --column names the path column for that walk. A tui preview or a --from widget next to this tree follows the selected node.

Usage:
  > tui tree {flags} (source) 

Flags:
  -h, --help: Display the help message for this command
  --title <string>: Border title, in place of the widget's name. Counts, state, or the previewed file follow in parentheses.
  --border <string>: Border lines, named like table --theme (rounded, double, heavy, ...).
  --walk: Expand directories on disk when a node is opened.
  --column <string>: Path/name column (default name).
  --id <string>: Widget id.
  --focus: Start with this widget focused.
  --data <any>: Data for this widget alone, instead of the outer pipeline's. Not with --from or a closure.
  --from <string>: Id of the table, tree, or select whose highlighted row drives this widget.
  --on-select <closure(any)>: Hook run when the highlighted row changes; receives the state record.
  -m, --multi: Space toggles rows; the selection is the checked rows.

Command Type:
  > built-in

Parameters:
  source <closure(any)>: Closure over the highlighted row of --from, or of the nearest other table, tree, or select, whose output is this tree's data. (optional)

Input/output types:
  ╭───┬─────────┬────────╮
  │ # │  input  │ output │
  ├───┼─────────┼────────┤
  │ 0 │ nothing │ tui    │
  │ 1 │ tui     │ tui    │
  │ 2 │ any     │ tui    │
  ╰───┴─────────┴────────╯

Examples:
  Nested record as a tree
  > {a: {b: 1, c: 2}, d: [3, 4]} | tui tree | tui debug | get screen

  Directory walk next to a preview
  > ls | tui split [(tui tree --walk) (tui preview)] | tui run