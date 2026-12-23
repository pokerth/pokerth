.pragma library

// A history (the game log, a chat) as ONE rich text document that is kept
// line by line: every line is a paragraph of its own. Appending a paragraph,
// removing the first ones or replacing one lays out only those paragraphs –
// replacing the whole document cost ~22 µs per line on every change.
// getText() separates the paragraphs with U+2029.

// The whole history (an array of rich text lines) as the document text.
function documentFor(lines) {
    return lines.length ? "<div>" + lines.join("</div><div>") + "</div>" : ""
}

// Append one line.
function appendLine(edit, html) {
    if (edit.length === 0)
        edit.text = "<div>" + html + "</div>"   // no empty first paragraph
    else
        edit.append(html)
}

// Remove the first n lines; only the start of the document is read.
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

// Replace the line at index (its paragraph keeps its place). Returns false
// if the document has no such line - the caller loads it anew then.
function replaceLine(edit, index, html) {
    var all = edit.getText(0, edit.length)
    var from = 0
    for (var k = 0; k < index; ++k) {
        var p = all.indexOf("\u2029", from)
        if (p < 0) return false
        from = p + 1
    }
    var to = all.indexOf("\u2029", from)
    if (to < 0) to = all.length
    edit.remove(from, to)
    edit.insert(from, html)
    return true
}
