import QtQuick
import QtQuick.Controls.Fusion

// QTabWidget (Fusion, tabs on top), measured on the widget client:
// tabs overlap by 1 px, the text starts 13 px into the tab; the selected tab
// is 2 px higher, white → pane colour and open towards the pane; unselected
// tabs 232 → 225 with a light inner edge. The pages are the children
// (Items), placed by the caller relative to the tab widget.
Item {
    id: tw
    property var tabs: []
    property int currentIndex: 0
    default property alias pages: pageHost.data

    readonly property color outline: Qt.darker(palette.window, 1.4)          // 171
    readonly property color paneColor: Qt.lighter(palette.window, 1.05)      // 251
    readonly property int barHeight: 24

    FontMetrics { id: fm; font: tw.Window.window ? tw.Window.window.font : Qt.application.font }
    // QCommonStyle CT_TabBarTab: QFontMetrics::size() (the bounding width,
    // not the advance) + 25
    function tabWidth(i) { return Math.round(fm.boundingRect(tabs[i]).width) + 25 }
    // QColor::darker() with exact rounding per channel (Qt.darker truncates)
    function shade(c, f) { return Qt.rgba(Math.round(c.r * 255 / f) / 255, Math.round(c.g * 255 / f) / 255, Math.round(c.b * 255 / f) / 255, 1) }
    function tabX(i) { var x = 0; for (var k = 0; k < i; ++k) x += tabWidth(k) - 1; return x }

    // unselected tabs (z 1), pane (z 2), selected tab (z 3)
    Rectangle {
        z: 2
        y: tw.barHeight
        width: tw.width; height: tw.height - tw.barHeight - 1
        color: tw.paneColor
        border.color: tw.outline
        radius: 1
    }
    Rectangle {   // shadow line under the pane
        z: 2
        y: tw.height - 1; x: 1
        width: tw.width - 2; height: 1
        color: Qt.darker(palette.window, 1.062)
    }

    Repeater {
        model: tw.tabs.length
        Item {
            id: tab
            readonly property bool sel: index === tw.currentIndex
            x: tw.tabX(index)
            y: sel ? 0 : 2
            z: sel ? 3 : 1
            width: tw.tabWidth(index)
            height: sel ? tw.barHeight + 1 : tw.barHeight - 2
            clip: true
            // selected: border 171, white → pane colour, open towards the pane
            Rectangle {
                visible: tab.sel
                width: parent.width; height: parent.height + 4
                radius: 3
                border.color: tw.outline
                gradient: Gradient {
                    GradientStop { position: 0; color: "#ffffff" }
                    GradientStop { position: 0.8; color: tw.paneColor }
                }
            }
            Rectangle {
                visible: tab.sel
                x: 1; y: parent.height - 1; width: parent.width - 2; height: 1
                color: tw.paneColor
            }
            // unselected: border outline.lighter(110), fill 232, light inner
            // edge, the last two rows darker (229, 225)
            Rectangle {
                visible: !tab.sel
                width: parent.width; height: parent.height + 4
                radius: 3
                color: tw.shade(tw.palette.window, 1.0302)            // 232
                border.color: Qt.lighter(tw.outline, 1.1)
                Rectangle {
                    x: 1; y: 1; width: parent.width - 2; height: parent.height
                    color: "transparent"; radius: 2
                    border.color: tw.shade(tw.palette.window, 1.0170)   // 235
                }
            }
            // last two rows: edge 232 / fill 229, then edge 229 / fill 225
            Rectangle { visible: !tab.sel; x: 1; y: parent.height - 2; width: parent.width - 2; height: 1; color: tw.shade(tw.palette.window, 1.0302) }
            Rectangle { visible: !tab.sel; x: 2; y: parent.height - 2; width: parent.width - 4; height: 1; color: tw.shade(tw.palette.window, 1.0437) }
            Rectangle { visible: !tab.sel; x: 1; y: parent.height - 1; width: parent.width - 2; height: 1; color: tw.shade(tw.palette.window, 1.0437) }
            Rectangle { visible: !tab.sel; x: 2; y: parent.height - 1; width: parent.width - 4; height: 1; color: tw.shade(tw.palette.window, 1.0622) }
            Text {
                x: 12
                y: tab.sel ? 6 : 4
                text: tw.tabs[index]
                font: fm.font
                color: tw.palette.windowText
            }
            MouseArea { anchors.fill: parent; onClicked: tw.currentIndex = index }
        }
    }

    Item {
        id: pageHost
        z: 4
        anchors.fill: parent
        onChildrenChanged: tw.updatePages()
    }
    onCurrentIndexChanged: updatePages()
    function updatePages() {
        for (var i = 0; i < pageHost.children.length; ++i)
            pageHost.children[i].visible = (i === tw.currentIndex)
    }
    Component.onCompleted: updatePages()
}
