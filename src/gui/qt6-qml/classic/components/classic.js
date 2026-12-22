.pragma library
// Helpers of the classic mode (the layout of the widget client).

// The application font of the widget client (pokerth.cpp, QApplication style
// sheet): Nimbus Sans L 12px on Linux, the system font with 12px on Windows and
// 11px on macOS. Never an empty family: Windows resolves "" to the bitmap font
// "MS Sans Serif", and every text layout then logs "Failed to compute
// left/right minimum bearings".
var isMac = Qt.platform.os === "osx" || Qt.platform.os === "macos"
var fontFamily = Qt.platform.os === "linux" ? "Nimbus Sans L" : Qt.application.font.family
var fontPx = isMac ? 11 : 12

// The game table fonts per platform (GameTableStyleReader's constructor):
// font1 for the chat/log and the tabs, font2 (bold) for names, money, the
// board texts, the bet value and the action buttons.
var tf = Qt.platform.os === "windows"
    ? { font1: "Arial", font2: "DejaVu Sans", cash: 11, set: 11, name: 11,
        smallBoard: 13, bigBoard: 18, button: 14, betValue: 11 }
    : isMac
    ? { font1: "Lucida Grande", font2: "Lucida Grande", cash: 10, set: 10, name: 11,
        smallBoard: 13, bigBoard: 17, button: 12, betValue: 10 }
    : { font1: "Nimbus Sans L", font2: "DejaVu Sans", cash: 10, set: 10, name: 11,
        smallBoard: 13, bigBoard: 17, button: 12, betValue: 10 }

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

// ChatTools::nickHtml() / nickColorForBackground(): the violet nick colour,
// lightness pushed away from the background up to a contrast of 4.5:1
function nickColor(bgColor) {
    var bg = Qt.lighter(bgColor, 1.0)   // a color value from a "#rrggbb" string
    function lin(c) { return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4) }
    function lum(c) { return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b) }
    function contrast(a, b) { var la = lum(a), lb = lum(b); return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05) }
    var dark = lum(bg) < 0.18
    var l = dark ? 0.70 : 0.42
    var nick = Qt.hsla(285 / 360, 0.72, l, 1)
    for (var i = 0; i < 30 && contrast(nick, bg) < 4.5; ++i) {
        l += dark ? 0.02 : -0.02
        if (l > 0.92 || l < 0.20) break
        nick = Qt.hsla(285 / 360, 0.72, l, 1)
    }
    return nick
}
// the game chat lines with the nick in that colour ("<b>name:</b>" / "<i>* name")
function colorNicks(lines, color) {
    var c = String(color)
    return lines.map(function(line) {
        return line.replace(/<b>([^<]*):<\/b>/, '<b><span style="color:' + c + ';">$1:</span></b>')
    })
}
