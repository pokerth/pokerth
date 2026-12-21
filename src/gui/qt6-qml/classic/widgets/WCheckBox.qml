import QtQuick
import QtQuick.Controls.Fusion

// QCheckBox (Fusion widget look): 14 px frame outline.lighter(110) with
// rounded corners, a faint top shadow, the check mark as a 1.8 px path in
// text.darker(120) (QFusionStyle::drawPrimitive, PE_IndicatorCheckBox).
CheckBox {
    id: cb
    padding: 0
    spacing: 5
    // QCheckBox with an icon (16x16): indicator, icon, text
    property url iconSource: ""
    Image {
        visible: cb.iconSource != ""
        x: cb.leftPadding + 14 + cb.spacing; anchors.verticalCenter: parent.verticalCenter
        width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16
        source: cb.iconSource
        opacity: cb.enabled ? 1 : 0.5
    }
    Binding { target: cb.contentItem; property: "leftPadding"; when: cb.iconSource != ""
              value: 14 + cb.spacing + 16 + 4 }
    indicator: Rectangle {
        x: cb.leftPadding
        y: cb.topPadding + Math.round((cb.availableHeight - height) / 2)
        width: 14; height: 14
        radius: 1
        color: cb.down ? Qt.darker(cb.palette.base, 1.1) : (cb.enabled ? cb.palette.base : cb.palette.window)
        border.color: Qt.lighter(Qt.darker(cb.palette.window, 1.4), 1.1)
        Rectangle { x: 1; y: 1; width: 12; height: 1; color: Qt.rgba(0, 0, 0, 0.059); visible: cb.enabled }
        Canvas {
            id: mark
            anchors.fill: parent
            visible: cb.checkState !== Qt.Unchecked
            property color markColor: cb.enabled ? Qt.darker(cb.palette.text, 1.2) : cb.palette.disabled.text
            onMarkColorChanged: requestPaint()
            onPaint: {
                var c = getContext("2d"); c.reset()
                c.strokeStyle = markColor; c.lineWidth = 1.6
                // points measured on the widget client (14 px indicator)
                c.beginPath()
                c.moveTo(3.2, 6.4)
                c.lineTo(6.0, 10.4)
                c.lineTo(10.0, 3.0)
                c.stroke()
            }
        }
    }
}
