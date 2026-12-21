import QtQuick

// The arrow of a Fusion spin box button, measured on the widget client:
// four rows of 2/4/6/8 px, the outer pixels half transparent.
Item {
    id: a
    property bool up: true
    property color color: "black"
    width: 8; height: 4
    Repeater {
        model: 4
        Item {
            readonly property int w: 2 + index * 2
            x: (8 - w) / 2
            y: a.up ? index : 3 - index
            width: w; height: 1
            Rectangle { width: 1; height: 1; color: Qt.rgba(a.color.r, a.color.g, a.color.b, 0.31) }
            Rectangle { x: 1; width: Math.max(0, parent.w - 2); height: 1; color: Qt.rgba(a.color.r, a.color.g, a.color.b, 0.63) }
            Rectangle { x: parent.w - 1; width: 1; height: 1; visible: parent.w > 1
                        color: Qt.rgba(a.color.r, a.color.g, a.color.b, index === 0 ? 0.31 : 0.31) }
        }
    }
}
