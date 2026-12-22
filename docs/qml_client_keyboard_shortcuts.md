# Keyboard Shortcuts (QML Client)

The QML client has two layouts, chosen under Settings → User Interface →
Layout (desktop only):

- **Modern** – the QML client's own layout. Its shortcuts are listed in the
  first part of this page.
- **Classic** – the look of the old Qt Widgets client. It keeps that client's
  shortcuts (menu shortcuts with `Ctrl`), see [Classic layout](#classic-layout).

The shortcuts are defined in the QML files, with source references in
parentheses. The discontinued Qt Widgets client's shortcuts are listed in
[widget_client_keyboard_shortcuts.md](widget_client_keyboard_shortcuts.md).
The differences between the two layouts appear at the end of this page.

On macOS, `Ctrl` is the `Cmd` key.

# Modern layout

## Global (everywhere)

| Key | Action |
|-----|--------|
| `Esc` | Back (close the active top-bar section); otherwise close the side menu |
| `Alt+S` | Toggle settings |
| `F11` | Toggle fullscreen (also active for spectators) |
| `Back` (Android/browser back) | Navigate back |

Source: [pokerth.qml](../src/gui/qt6-qml/pokerth.qml#L823-L857)

## At the game table

The following shortcuts apply while the game page is visible
(context `Qt.ApplicationShortcut`). Source: [pages/GamePage.qml](../src/gui/qt6-qml/pages/GamePage.qml#L260-L364)

### Toggle panels

| Key | Action |
|-----|--------|
| `Alt+L` | Toggle history tab |
| `Alt+I` | Toggle info panel (odds) |
| `Alt+C` | Toggle chat |

> Panel shortcuts are disabled for spectators. Fullscreen (`F11`) deliberately
> sits on the ApplicationWindow instead. See above.

### Game actions – function keys

Default layout:

| Key | Action |
|-----|--------|
| `F1` | Fold |
| `F2` | Call / Check |
| `F3` | Bet / Raise |
| `F4` | All-In |
| `F5` | Show your own cards |

With the **"Reverse function keys"** setting (`AlternateFKeysUserActionMode`) enabled,
the order of F1–F4 is reversed:

| Key | Action (reversed) |
|-----|-------------------|
| `F1` | All-In |
| `F2` | Bet / Raise |
| `F3` | Call / Check |
| `F4` | Fold |

Source: [pages/GamePage.qml](../src/gui/qt6-qml/pages/GamePage.qml#L216-L229)

### Bet amount – mouse wheel

Over the bet slider or the amount field, one mouse wheel step raises or
lowers the bet amount by half a big blind (snapped to whole steps, within
the minimum raise and all-in). Source:
[components/BetWheel.qml](../src/gui/qt6-qml/components/BetWheel.qml)

### Switch playing mode

There are two equivalent key sets for automatic play mode:

| Mode | Letter | Function key |
|------|--------|--------------|
| Manual | `Alt+M` | `F6` |
| Auto Check/Call | `Alt+K` | `F8` |
| Auto Check/Fold | `Alt+F` | `F7` |

## Chat input field

These shortcuts are active only while the chat input field has focus.
Source: [components/ChatBox.qml](../src/gui/qt6-qml/components/ChatBox.qml#L611-L669)

| Key | Action |
|-----|--------|
| `Enter` / `Return` | Send message |
| `Tab` | Nickname completion |
| `↑` / `↓` | Browse the input history |
| `Ctrl+C` | Copy the selected text; if nothing is selected in the input field, copy the selection in the chat history |

### Emote suggestion list (`:` + at least 2 letters)

While the emote popup is open, these keys apply:

| Key | Action |
|-----|--------|
| `↑` / `↓` | Select suggestion |
| `Tab` / `Enter` / `Return` | Accept suggestion |
| `Esc` | Close the suggestion list |

# Classic layout

The Classic layout keeps the Qt Widgets client's keys.

## Start window

Source: [classic/ClassicMain.qml](../src/gui/qt6-qml/classic/ClassicMain.qml)

| Key | Action |
|-----|--------|
| `Ctrl+N` | Start local game ... |
| `Ctrl+I` | Internet game ... |
| `Ctrl+Q` | Quit |

## Game table

Source: [classic/pages/GameTableWindow.qml](../src/gui/qt6-qml/classic/pages/GameTableWindow.qml)

### Menu shortcuts

| Key | Action |
|-----|--------|
| `Ctrl+F` | Fullscreen |
| `Ctrl+T` | Show/hide the chat window (left tool box on the chat tab) |
| `Ctrl+H` | Show/hide the hands window (left tool box on the hands tab) |
| `Ctrl+L` | Show/hide the log window |
| `Ctrl+A` | Show/hide the away window |
| `Ctrl+C` | Show/hide the chance window |
| `Ctrl+X` | Close the game table |

A show/hide shortcut shows the tool box on its tab, hides the tool box when that
tab is already shown, and otherwise switches to the tab.

### Game actions and playing mode

| Key | Action |
|-----|--------|
| `F1` | Fold |
| `F2` | Call / Check |
| `F3` | Bet / Raise |
| `F4` | All-In |
| `F5` | Show your own cards |
| `F6` | Playing mode: manual |
| `F7` | Playing mode: auto check/fold |
| `F8` | Playing mode: auto check/call |
| `Enter` / `Return` | With the focus in the bet field: Bet / Raise |
| `Shift` | Pause / resume the game (local game only) |

`F1`–`F4` are reversed with the **"Reverse function keys"** setting
(`AlternateFKeysUserActionMode`), as in the Modern layout.

The mouse wheel over the bet slider or the bet field changes the amount by
half a big blind per step, as in the Modern layout.

## Chat input

At the table, in the lobby and in the waiting room
(source: [classic/components/ChatEmojiTools.qml](../src/gui/qt6-qml/classic/components/ChatEmojiTools.qml)):

| Key | Action |
|-----|--------|
| `Enter` / `Return` | Send message |
| `Tab` | Nickname completion (repeated `Tab` cycles through the matches) |
| `↑` / `↓` | Browse the input history |

While the emote suggestion list is open (`:` + at least 2 letters): `↑` / `↓`
select, `Tab` / `Enter` / `Return` accept, `Esc` closes it.

## Dialogs

| Key | Action |
|-----|--------|
| `Enter` / `Return` | "Create game" in the create-internet-game dialog, "Connect" in the join-network-game dialog, OK in the create-network-game dialog |
| `Esc` | Close the dialog |
| `Delete` | Delete the selected log file (log file dialog) |
| `Alt` + underlined letter | Press the button (start window and dialog buttons) |

# Differences between the layouts

Identical in both layouts: `F1`–`F4` including the reversal through
`AlternateFKeysUserActionMode`, `F5`, `F6`/`F7`/`F8` for the playing mode, and
the chat keys `Enter`, `Tab` and `↑`/`↓`.

| Function | Modern | Classic |
|----------|--------|---------|
| Fullscreen | `F11` | `Ctrl+F` |
| Chat panel | `Alt+C` | `Ctrl+T` |
| Log / history | `Alt+L` | `Ctrl+L` |
| Odds / chance | `Alt+I` | `Ctrl+C` |
| Hands window | – | `Ctrl+H` |
| Away window | – | `Ctrl+A` |
| Close the game table | – | `Ctrl+X` |
| Start local game / internet game / quit | – | `Ctrl+N` / `Ctrl+I` / `Ctrl+Q` |
| Pause the local game | – | `Shift` |
| Playing mode by letter | `Alt+M` / `Alt+K` / `Alt+F` | – |
| Settings | `Alt+S` | – |
| Back / close the current section | `Esc` | – |
| Copy the chat history selection | `Ctrl+C` | – |
