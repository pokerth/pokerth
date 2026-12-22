import QtQuick

// The chat translate symbol for one chat history – the logic only, shared by
// the modern ChatBox and the classic layout's chat displays.
//
// The handler's ChatTranslator shows the globe symbol only on the line under
// the mouse cursor (setHoveredLine) and translates a line when its symbol, the
// pseudo link "pokerthtranslate:<id>", is clicked (requestTranslation).
//
// The history is ONE rich text document, so a "line" is the index of the
// chat entry. The entries are joined with <br> and are thus present in the
// document separated by line separators (U+2028): the line index at a position
// = the number of separators before it. Chat entries never contain line breaks
// themselves (one chat line = one entry), so the mapping is 1:1.
QtObject {
    id: hover

    // Lobby.chatTranslator / GameTable.chatTranslator; null = no translation
    property var translator: null
    // the TextEdit that shows the history
    property Item textEdit: null

    // the range of the currently marked line: only the (cheap) position query
    // is needed per mouse movement, not counting through the whole history
    property int _from: -1
    property int _to: -1

    function _isLineSep(code) { return code === 0x2028 || code === 0x2029 }

    // A new message (or a symbol being shown/hidden) shifts all positions
    // behind it: call this whenever the history text changes.
    function reset() { _from = -1; _to = -1 }

    function update(x, y) {
        if (!translator || !textEdit)
            return
        // While something is selected, do NOT write into the document: showing/
        // hiding the symbol replaces the text completely and would destroy the
        // selection (or a drag in progress).
        if (textEdit.selectedText.length > 0)
            return
        var pos = textEdit.positionAt(x, y)
        if (pos >= _from && pos <= _to)
            return                       // still the same line
        var all = textEdit.getText(0, textEdit.length)
        var line = 0, from = 0, i
        for (i = 0; i < pos && i < all.length; ++i) {
            if (_isLineSep(all.charCodeAt(i))) { ++line; from = i + 1 }
        }
        var to = all.length
        for (i = pos; i < all.length; ++i) {
            if (_isLineSep(all.charCodeAt(i))) { to = i; break }
        }
        _from = from
        _to = to
        translator.setHoveredLine(line)
    }

    function clear() {
        _from = -1
        _to = -1
        if (translator)
            translator.setHoveredLine(-1)
    }

    // A clicked link: the globe symbol is translated here (returns true);
    // anything else is a real link for the caller to open.
    function handleLink(link) {
        if (link.indexOf("pokerthtranslate:") !== 0)
            return false
        if (translator)
            translator.requestTranslation(parseInt(link.substring(17)))
        return true
    }
}
