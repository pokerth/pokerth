import QtQuick
import QtQuick.Controls.Fusion

// QScrollArea (Fusion): a sunken frame around its content widget
// (scrollAreaWidgetContents), which the caller (FormLayout) places. The
// viewport inside the 1 px frame scrolls: a content taller than it gets the
// Fusion scroll bar at the right edge - the form geometry (ClassicFormGeometry)
// already narrows the content by the bar, as the widget client does.
Rectangle {
    id: sa
    default property alias content: viewport.data
    color: "transparent"
    border.color: Qt.darker(palette.window, 1.3)
    clip: true

    // the content's extent: the children FormLayout placed
    readonly property real contentExtentW: {
        var m = 0
        for (var i = 0; i < viewport.children.length; ++i) {
            var c = viewport.children[i]
            m = Math.max(m, c.x + c.width)
        }
        return m
    }
    readonly property real contentExtentH: {
        var m = 0
        for (var i = 0; i < viewport.children.length; ++i) {
            var c = viewport.children[i]
            m = Math.max(m, c.y + c.height)
        }
        return m
    }

    Flickable {
        id: flick
        x: 1; y: 1
        width: sa.width - 2; height: sa.height - 2
        clip: true
        contentWidth: Math.max(width, sa.contentExtentW)
        contentHeight: Math.max(height, sa.contentExtentH)
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        ScrollBar.vertical: WScrollBar {
            policy: flick.contentHeight > flick.height + 0.5 ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
        }
        Item { id: viewport; width: flick.contentWidth; height: flick.contentHeight }
    }
}
