import QtQuick
import QtQuick.Controls.Fusion

// QScrollArea (Fusion): a sunken frame around its content widget
// (scrollAreaWidgetContents), which the caller places.
Rectangle {
    id: sa
    default property alias content: inner.data
    color: "transparent"
    border.color: Qt.darker(palette.window, 1.3)
    clip: true
    Item { id: inner; width: sa.width; height: sa.height }
}
