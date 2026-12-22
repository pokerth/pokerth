import QtQuick

// Shortcode auto-completion (":smi…" → 😄) for a chat input line – the logic
// only, without a view; the modern ChatBox and the classic layout's chat lines
// draw their own suggestion list from `matches`/`index`.
//
// The suggestions come from the same C++ map that replaces them when sending
// (chat_emote_shortcuts.h via Lobby.chatEmoteShortcodes) – so only what really
// works is offered. The trigger: ":" + at least 2 lower case letters before the
// cursor (as in Discord; that way ASCII shortcuts such as ":p"/":s" do not
// collide with the list).
//
// Wiring: call update() on text and cursor changes, suppress() when the text
// is replaced programmatically (history) and resume() on user input
// (textEdited); let handleKey() look at the key presses first.
QtObject {
    id: completer

    // The input line: anything with text and cursorPosition (TextField/TextInput).
    property Item input: null

    property var matches: []
    property int index: 0
    property int tokenStart: -1
    // Esc hides the list until the next input.
    property bool suppressed: false
    readonly property bool active: matches.length > 0 && !suppressed

    property var _codes: []

    function _codeList() {
        if (_codes.length === 0 && typeof Lobby !== "undefined" && Lobby)
            _codes = Lobby.chatEmoteShortcodes()
        return _codes
    }

    function update() {
        if (!input) return
        var upto = input.text.slice(0, input.cursorPosition)
        // The token = ":" (at the beginning or after a space) + 2+ code characters
        // directly before the cursor. The closing ":" ends the token –
        // so finished shortcodes make the list disappear by themselves.
        var m = upto.match(/(?:^|\s):([a-z0-9_+-]{2,})$/)
        if (!m) {
            if (matches.length > 0)
                matches = []
            return
        }
        var typed = m[1]
        tokenStart = upto.length - typed.length - 1
        var list = _codeList()
        var pre = [], sub = []
        for (var i = 0; i < list.length; ++i) {
            var idx = list[i].code.indexOf(typed)
            if (idx === 0) pre.push(list[i])
            else if (idx > 0) sub.push(list[i])
        }
        matches = pre.concat(sub)
        index = 0
    }

    function suppress() { suppressed = true }
    function resume() { suppressed = false }

    // Replaces the typed token (":smi") by the emoji of the chosen
    // suggestion – as an emoji instead of ":smile:", exactly like the emoji picker
    // (WYSIWYG and fewer bytes in the 128 byte server limit).
    function accept(i) {
        if (matches.length === 0 || !input)
            return
        if (i !== undefined) index = i
        var e = matches[Math.min(index, matches.length - 1)]
        var t = input.text
        var newText = t.slice(0, tokenStart) + e.emoji + t.slice(input.cursorPosition)
        var pos = tokenStart + e.emoji.length
        input.text = newText
        input.cursorPosition = Math.min(pos, input.text.length)
        matches = []
    }

    // Up/down = the selection, Tab/Enter = accept, Esc = hide – only while the
    // list is shown. Returns true if the key was used.
    function handleKey(event) {
        if (!active)
            return false
        if (event.key === Qt.Key_Up) {
            index = (index + matches.length - 1) % matches.length
        } else if (event.key === Qt.Key_Down) {
            index = (index + 1) % matches.length
        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Return
                   || event.key === Qt.Key_Enter) {
            accept()
        } else if (event.key === Qt.Key_Escape) {
            suppressed = true
        } else {
            return false
        }
        event.accepted = true
        return true
    }
}
