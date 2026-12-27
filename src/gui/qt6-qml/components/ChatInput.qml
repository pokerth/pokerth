import QtQuick
import "../config" as Config
import "textutils.js" as TextUtils

// The keys and rules of a chat line, without a view – the modern ChatBox and
// the chat lines of the classic layout (ChatEmojiTools) use it:
//  - Tab = nickname completion (it iterates on a repeated Tab),
//  - Up/Down = the lines sent so far,
//  - ":smi…" = shortcode suggestions (EmoteCompleter, drawn by the layout),
//  - Ctrl+C copies the selection of the chat history,
//  - at most as much text as the server accepts.
//
// Let the input line forward its keys (Keys.onPressed → handleKey(event)) and
// send what take() returns.
QtObject {
    id: chat

    // The input line (TextField).
    property Item input: null
    // Nicknames for the Tab completion.
    property var nickList: []
    // The history display (a TextEdit). It never has the focus, so Ctrl+C has
    // to be handled here.
    property Item historyEdit: null
    // Lines sent so far, at most 50, the newest last. Several chat lines of the
    // same channel (lobby/waiting room) can bind THE SAME array and thereby
    // share it – the position in it stays with each of them.
    property var historyStore: []
    property int historyIndex: 0

    property EmoteCompleter emote: EmoteCompleter { input: chat.input }

    property var _nickState: ({ counter: 0, base: "", matches: [] })
    // The server checks VALIDATE_STRING_SIZE(chattext, 1, MAX_CHAT_TEXT_SIZE=128)
    // and cuts the connection if it is too long. Like the widgets client
    // (ChatTools::checkInputLength) limit the input to 128 UTF-8 bytes – NOT to
    // a number of characters, umlauts and emojis occupy more than one byte.
    readonly property int _maxBytes: 128

    // The text to send ("" = nothing), it leaves the line and goes to the history.
    function take() {
        // Android keyboards keep the word being typed as uncommitted preedit
        // text that is not part of the text yet; a send button takes no focus,
        // so nothing else commits it.
        Qt.inputMethod.commit()
        var line = input.text
        if (line.trim() !== "") {
            historyStore.push(line)
            if (historyStore.length > 50) historyStore.shift()
        }
        historyIndex = 0
        input.text = ""
        return line.trim()
    }

    // An emoji of the picker, at the cursor.
    function insert(emoji) {
        input.insert(input.cursorPosition, emoji)
        input.forceActiveFocus()
    }

    function handleKey(event) {
        if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier)
                && input.selectedText.length === 0
                && historyEdit && historyEdit.selectedText.length > 0) {
            event.accepted = true
            historyEdit.copy()
            return
        }
        if (emote.handleKey(event))
            return
        if (event.key === Qt.Key_Tab) {
            event.accepted = true
            var t = Config.StaticData.nickComplete(_nickState, input.text, nickList)
            if (t !== null) _show(t)
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
            event.accepted = true
            // A token at the end of a history line that happens to match must
            // not open the shortcode suggestions.
            emote.suppress()
            historyIndex = event.key === Qt.Key_Up ? Math.min(historyIndex + 1, historyStore.length)
                                                   : Math.max(historyIndex - 1, 0)
            _show(historyIndex > 0 ? historyStore[historyStore.length - historyIndex] : "")
        }
    }

    function _show(text) {
        input.text = text
        input.cursorPosition = input.text.length
    }

    property Connections _input: Connections {
        target: chat.input
        // On every change, so that it covers pasting and the emoji picker too.
        function onTextChanged() {
            // (the line of a guest shows a notice instead, it may be longer)
            var fits = Lobby.isMyPlayerGuest ? chat.input.text
                                             : TextUtils.clampUtf8(chat.input.text, chat._maxBytes)
            if (fits !== chat.input.text) chat._show(fits)
            chat.emote.update()
        }
        // the cursor may now stand in another token
        function onCursorPositionChanged() { chat.emote.update() }
        function onTextEdited() {
            chat.historyIndex = 0
            chat._nickState.counter = 0
            chat.emote.resume()
        }
    }
}
