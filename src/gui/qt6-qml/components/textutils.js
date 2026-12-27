.pragma library
// Small text helpers for both layouts.

// For names and texts of other people inside rich text.
function escapeHtml(value) {
    return String(value === undefined || value === null ? "" : value)
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;")
        .replace(/'/g, "&#39;")
}

// The UTF-8 length of a string (JS strings are UTF-16): the server limits chat
// texts in bytes. A surrogate pair (emoji) counts as 4 bytes.
function utf8Length(str) {
    var n = 0
    for (var i = 0; i < str.length; ++i) {
        var c = str.charCodeAt(i)
        if (c < 0x80) n += 1
        else if (c < 0x800) n += 2
        else if (c >= 0xD800 && c <= 0xDBFF) { n += 4; ++i }
        else n += 3
    }
    return n
}

// Shortens a string from the end until it fits into maxBytes. Surrogate pairs
// are removed as a whole, so that no half emoji is left behind.
function clampUtf8(str, maxBytes) {
    while (str.length > 0 && utf8Length(str) > maxBytes) {
        var last = str.charCodeAt(str.length - 1)
        str = str.slice(0, str.length - (last >= 0xDC00 && last <= 0xDFFF ? 2 : 1))
    }
    return str
}

// The player's profile on pokerth.net.
function profileUrl(nick) {
    return "https://www.pokerth.net/redirect_user_profile.php?nick=" + encodeURIComponent(nick)
}
