import QtQuick
import QtQuick.Layouts

import "classic.js" as C

// QTabWidget of the widget table with the style sheet of
// GameTableStyleReader::setTabWidgetStyle() (geometry measured on the widget
// client): tab bar 5 px from the left, tab = text advance + 20 (measured),
// the selected tab is 2 px taller and overlaps its neighbours by 2 px, the
// pane has a 2 px border.
Item {
    id: tw
    property var tabs: []               // titles
    property int currentIndex: 0
    default property alias pages: stack.data
    readonly property var st: ClassicStyle.table
    readonly property color borderColor: st.TabWidgetBorderColor || "#286400"
    readonly property color bgColor: st.TabWidgetBgColor || "#145300"
    readonly property color textColor: st.TabWidgetTextColor || "#99D500"
    readonly property bool onlyOne: tabs.length === 1
    readonly property int barHeight: onlyOne ? 18 : 20

    signal tabClicked(int index)

    FontMetrics { id: fm; font.family: C.fontFamily; font.pixelSize: 11 }
    function tabWidth(i) { return Math.ceil(fm.advanceWidth(tw.tabs[i])) + 20 }
    function tabX(i) { var x = 5; for (var k = 0; k < i; ++k) x += tabWidth(k); return x }

    // pane
    Rectangle {
        y: tw.barHeight
        width: parent.width
        height: parent.height - tw.barHeight
        color: tw.bgColor
        border.color: tw.borderColor
        border.width: 2
        radius: 2
        StackLayout {
            id: stack
            anchors.fill: parent
            anchors.margins: 2
            currentIndex: tw.currentIndex
        }
    }

    // unselected tabs first, the selected one on top
    Repeater {
        model: tw.tabs.length
        delegate: Item {
            readonly property bool sel: index === tw.currentIndex
            readonly property bool first: index === 0
            readonly property bool last: index === tw.tabs.length - 1
            x: tw.tabX(index) - (sel && !first && !tw.onlyOne ? 2 : 0)
            y: sel || tw.onlyOne ? 0 : 2
            z: sel ? 2 : 1
            width: tw.tabWidth(index) + (sel && !tw.onlyOne ? ((first ? 0 : 2) + (last ? 0 : 2)) : 0)
            height: tw.barHeight - y
            clip: true

            // the shape: rounded top, square bottom
            Rectangle {
                width: parent.width
                height: parent.height + 4
                radius: 4
                color: tw.bgColor
                border.color: tw.borderColor
                border.width: 2
                clip: true
            }
            Rectangle {   // cut away the rounding at the bottom
                y: parent.height - 2
                width: parent.width
                height: 2
                color: sel ? tw.bgColor : tw.borderColor
                Rectangle { width: 2; height: 2; color: tw.borderColor }
                Rectangle { x: parent.width - 2; width: 2; height: 2; color: tw.borderColor }
            }
            Text {
                renderType: ClassicMode.tableTextRender
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: (sel && !tw.onlyOne ? ((first ? 0 : 1) - (last ? 0 : 1)) : 0) - (tw.onlyOne ? 1 : 0)
                anchors.verticalCenterOffset: 1   // measured against the widget client
                text: tw.tabs[index]
                font.family: C.fontFamily
                font.pixelSize: 11
                color: tw.textColor
            }
            MouseArea {
                anchors.fill: parent
                onClicked: { tw.currentIndex = index; tw.tabClicked(index) }
            }
        }
    }
}
