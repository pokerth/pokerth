.pragma library
// Helpers of the classic mode (the layout of the widget client).

// The application font of the widget client (pokerth.cpp, QApplication style
// sheet): Nimbus Sans L 12px on Linux, 12px on Windows, 11px on macOS.
var fontFamily = Qt.platform.os === "linux" ? "Nimbus Sans L" : ""
var fontPx = Qt.platform.os === "osx" || Qt.platform.os === "macos" ? 11 : 12

// "&1 Start Local Game" → rich text with the underlined mnemonic, as the
// widget client draws it ("&&" is a literal "&").
function mnemonic(text) {
    var out = ""
    for (var i = 0; i < text.length; ++i) {
        var c = text.charAt(i)
        if (c === "&" && i + 1 < text.length) {
            var n = text.charAt(++i)
            out += n === "&" ? "&amp;" : "<u>" + esc(n) + "</u>"
        } else {
            out += esc(c)
        }
    }
    return out
}

// The mnemonic key of "&1 Start" → "1" (for an Alt+<key> shortcut).
function mnemonicKey(text) {
    var m = /&([^&])/.exec(text)
    return m ? m[1] : ""
}

function plain(text) {
    return text.replace(/&(.)/g, "$1")
}

function esc(s) {
    return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}

// "$1,234" as the widget client formats money (thousands separator ",").
function money(value) {
    var s = String(Math.abs(value)).replace(/\B(?=(\d{3})+(?!\d))/g, ",")
    return (value < 0 ? "-$" : "$") + s
}
