.pragma library

// The game log as ONE rich text document that grows line by line
// (GameLogModel: every line is a paragraph of its own). Appending a
// paragraph or removing the first ones lays out only those paragraphs –
// replacing the whole document cost ~22 µs per line on every new line.

// Append one line (the rich text of GameLogModel.lineAppended).
function appendLine(edit, html) {
    if (edit.length === 0)
        edit.text = "<div>" + html + "</div>"   // no empty first paragraph
    else
        edit.append(html)
}

// Remove the first n lines (GameLogModel.linesRemoved). getText() separates
// the paragraphs with U+2029; only the start of the document is read.
function removeLines(edit, n) {
    var end = 0
    for (var k = 0; k < n; ++k) {
        var p = -1
        for (var win = 256; ; win *= 4) {
            var to = Math.min(edit.length, end + win)
            p = edit.getText(end, to).indexOf("\u2029")
            if (p >= 0 || to >= edit.length)
                break
        }
        if (p < 0) { edit.text = ""; return }
        end += p + 1
    }
    if (end > 0)
        edit.remove(0, end)
}
