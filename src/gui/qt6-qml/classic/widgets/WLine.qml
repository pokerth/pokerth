import QtQuick

// QFrame HLine/VLine (Sunken): a dark and a light line.
Item {
    id: ln
    property bool vertical: false
    Rectangle {
        x: ln.vertical ? Math.floor(ln.width / 2) - 1 : 0
        y: ln.vertical ? 0 : Math.floor(ln.height / 2) - 1
        width: ln.vertical ? 1 : ln.width
        height: ln.vertical ? ln.height : 1
        color: Qt.darker(palette.window, 1.5)    // 239 → 159
    }
    Rectangle {
        x: ln.vertical ? Math.floor(ln.width / 2) : 0
        y: ln.vertical ? 0 : Math.floor(ln.height / 2)
        width: ln.vertical ? 1 : ln.width
        height: ln.vertical ? ln.height : 1
        color: palette.light
    }
}
