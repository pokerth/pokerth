// Opens a link in the external browser, for both layouts (modern and classic).
// NOT Qt.openUrlExternally directly: in the AppImage/bundle QDesktopServices
// hands the bundled LD_LIBRARY_PATH on to xdg-open, which then crashes and
// nothing opens. Lobby.openExternalUrl starts the host tools with a cleaned
// environment; Qt.openUrlExternally only as the fallback.
// (No .pragma library: the importing component's context provides Lobby.)

function open(link) {
    if (!link || String(link) === "")
        return false
    var url = String(link)
    var opened = false
    if (typeof Lobby !== "undefined" && Lobby)
        opened = Lobby.openExternalUrl(url)
    if (!opened)
        opened = Qt.openUrlExternally(url)
    if (!opened)
        console.warn("externallink: could not open", url)
    return opened
}
