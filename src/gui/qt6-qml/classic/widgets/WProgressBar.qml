import QtQuick
import QtQuick.Controls.Fusion

// QProgressBar (Fusion): sunken frame, the highlight chunk from the left, the
// percentage to the right of the bar as in the widget client on Linux.
Item {
    id: pb
    property int value: 0
    property int from: 0
    property int to: 100
    readonly property real fraction: to > from ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0
    readonly property string valueText: Math.round(fraction * 100) + "%"
    FontMetrics { id: fm; font: pb.Window.window ? pb.Window.window.font : Qt.application.font }
    readonly property int textWidth: Math.ceil(fm.advanceWidth("100%")) + 4

    Rectangle {
        id: groove
        width: pb.width - pb.textWidth; height: pb.height
        radius: 2
        color: pb.palette.base
        border.color: Qt.darker(pb.palette.window, 1.3)
        Rectangle {
            x: 1; y: 1
            width: Math.round((groove.width - 2) * pb.fraction); height: groove.height - 2
            radius: 1
            visible: width > 0
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(pb.palette.highlight, 1.15) }
                GradientStop { position: 1; color: pb.palette.highlight }
            }
            border.color: Qt.darker(pb.palette.highlight, 1.2)
        }
    }
    Text {
        x: groove.width + 4; anchors.verticalCenter: parent.verticalCenter
        text: pb.valueText
        font: fm.font
        color: pb.palette.windowText
    }
}
