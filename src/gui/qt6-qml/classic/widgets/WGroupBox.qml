import QtQuick
import QtQuick.Controls.Fusion

import "../components/classic.js" as C

// QGroupBox (Fusion), measured on the widget client: title in normal weight
// at (2, 2), the frame from y = 17, x = 1 .. width-1, radius 2; the fill is a
// shade darker than the parent background (nested boxes get darker).
// Children are placed in the coordinates of the box.
Item {
    id: gb
    property string title
    // QGroupBox::checkable: a check box in the title; unchecked disables the content
    property bool checkable: false
    property bool checked: true
    // background of the parent (window or an enclosing group box)
    property color parentColor: palette.window
    // Fusion fills the frame with a faint black overlay: 239 → 236 → 233
    readonly property real fillAlpha: 0.0126
    readonly property color fillColor: Qt.rgba(parentColor.r * (1 - fillAlpha), parentColor.g * (1 - fillAlpha),
                                               parentColor.b * (1 - fillAlpha), 1)
    default property alias content: inner.data
    // 17 with the application font; grows with a larger window font
    readonly property int titleHeight: 17 + Math.max(0, Math.round(fm.height - baseFm.height))
    FontMetrics { id: fm; font: gb.Window.window ? gb.Window.window.font : Qt.application.font }
    FontMetrics { id: baseFm; font.family: C.fontFamily; font.pixelSize: C.fontPx }

    Rectangle {
        x: 1; y: gb.titleHeight
        width: gb.width - 1; height: gb.height - gb.titleHeight
        radius: 2
        color: gb.fillColor
        border.color: Qt.darker(gb.parentColor, 1.11)
        Rectangle {   // inner highlight line (top/left lighter, bottom/right darker)
            anchors.fill: parent; anchors.margins: 1
            radius: 1
            color: "transparent"
            border.color: Qt.darker(gb.fillColor, 1.017)
        }
    }
    WCheckBox {
        id: titleCheck
        visible: gb.checkable
        x: 1; y: 1      // measured: the indicator at (1, 1) of the group box
        spacing: 6      // the title text 21 px right of the indicator, 1 px lower
        Binding { target: titleCheck.contentItem; property: "topPadding"; value: 1 }
        text: gb.title
        checked: gb.checked
        onToggled: gb.checked = checked
    }
    Text {
        visible: !gb.checkable && text !== ""
        x: 2; y: 2
        text: gb.title
        color: gb.enabled ? palette.windowText : palette.disabled.windowText
        Component.onCompleted: font = Qt.binding(function() { return gb.Window.window ? gb.Window.window.font : Qt.application.font })
    }
    Item { id: inner; anchors.fill: parent; enabled: !gb.checkable || gb.checked }
}
