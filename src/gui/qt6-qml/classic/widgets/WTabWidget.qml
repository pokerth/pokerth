import QtQuick
import QtQuick.Controls.Fusion

import "../components/classic.js" as C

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
    // 24 with the application font; grows with a larger window font
    readonly property int barHeight: 24 + Math.max(0, Math.round(fm.height - baseFm.height))
    FontMetrics { id: baseFm; font.family: C.fontFamily; font.pixelSize: C.fontPx }

    FontMetrics { id: fm; font: tw.Window.window ? tw.Window.window.font : Qt.application.font }
    // QCommonStyle CT_TabBarTab: QFontMetrics::size() (the bounding width,
    // not the advance) + 25
    // (fm.height: the method calls alone do not follow a change of the font)
    function tabWidth(i) { return fm.height > 0 ? Math.round(fm.boundingRect(tabs[i]).width) + 25 : 25 }
    // QColor::darker() with exact rounding per channel (Qt.darker truncates)
    function shade(c, f) { return Qt.rgba(Math.round(c.r * 255 / f) / 255, Math.round(c.g * 255 / f) / 255, Math.round(c.b * 255 / f) / 255, 1) }
    function tabX(i) { var x = 0; for (var k = 0; k < i; ++k) x += tabWidth(k) - 1; return x }

    // QTabBar with usesScrollButtons: tabs wider than the bar are clipped
    // 31 px before the right edge, two 16 x 26 scroll buttons sit there
    readonly property bool overflow: tabs.length > 0 && tabX(tabs.length - 1) + tabWidth(tabs.length - 1) > width
    readonly property int barWidth: overflow ? width - 31 : width
    property int firstTab: 0
    readonly property bool canScrollRight: overflow && tabX(tabs.length - 1) + tabWidth(tabs.length - 1) - tabX(firstTab) > barWidth
    function makeVisible(i) {
        if (!overflow) { firstTab = 0; return }
        if (i < firstTab) firstTab = i
        while (firstTab < i && tabX(i) + tabWidth(i) - tabX(firstTab) > barWidth) ++firstTab
    }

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

    Item {
    id: tabBar
    z: 3
    width: tw.barWidth; height: tw.barHeight + 1
    clip: tw.overflow
    Repeater {
        model: tw.tabs.length
        Item {
            id: tab
            readonly property bool sel: index === tw.currentIndex
            x: tw.tabX(index) - tw.tabX(tw.firstTab)
            y: sel ? 0 : 2
            z: sel ? 3 : 1
            width: tw.tabWidth(index)
            height: sel ? tw.barHeight + 1 : tw.barHeight - 2
            clip: true
            // selected: border 171, white (light palette) → pane colour, open towards the pane
            Rectangle {
                visible: tab.sel
                width: parent.width; height: parent.height + 4
                radius: 3
                border.color: tw.outline
                gradient: Gradient {
                    // Fusion: the pane colour lightened (white in the light
                    // palette, a slightly lighter grey in dark mode)
                    GradientStop { position: 0; color: Qt.lighter(tw.paneColor, 1.04) }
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
    }

    // the scroll buttons (QToolButton, Fusion): border 171 (disabled 196),
    // light top edge, 253 → 237, a 4 x 8 arrow
    Repeater {
        model: tw.overflow ? 2 : 0
        Item {
            id: sb
            readonly property bool isRight: index === 1
            readonly property bool active: isRight ? tw.canScrollRight : tw.firstTab > 0
            z: 3 + index
            x: tw.width - (isRight ? 16 : 31); y: 0
            width: 16; height: 26
            Rectangle {
                anchors.fill: parent
                radius: 2
                border.color: sb.active ? tw.outline : Qt.darker(tw.palette.window, 1.22)
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.lighter(tw.palette.button, 1.06) }
                    GradientStop { position: 1; color: Qt.darker(tw.palette.button, 1.01) }
                }
                Rectangle { x: 1; y: 1; width: parent.width - 2; height: 1; color: Qt.lighter(tw.palette.button, 1.063) }
            }
            Canvas {
                id: arrow
                x: 6; y: 9; width: 5; height: 9
                // 91 enabled, 210 disabled (window 239)
                readonly property color c: sb.active ? Qt.tint(tw.palette.windowText, Qt.rgba(1, 1, 1, 0.357))
                                                     : Qt.darker(tw.palette.window, 1.138)
                onCChanged: requestPaint()
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.reset()
                    ctx.fillStyle = c
                    ctx.beginPath()
                    if (sb.isRight) { ctx.moveTo(0, 0); ctx.lineTo(4, 4); ctx.lineTo(0, 8) }
                    else { ctx.moveTo(4, 0); ctx.lineTo(0, 4); ctx.lineTo(4, 8) }
                    ctx.closePath(); ctx.fill()
                }
            }
            MouseArea {
                anchors.fill: parent
                enabled: sb.active
                onClicked: {
                    tw.firstTab += sb.isRight ? 1 : -1
                }
            }
        }
    }

    Item {
        id: pageHost
        z: 4
        anchors.fill: parent
        onChildrenChanged: tw.updatePages()
    }
    onCurrentIndexChanged: { updatePages(); makeVisible(currentIndex) }
    function updatePages() {
        for (var i = 0; i < pageHost.children.length; ++i)
            pageHost.children[i].visible = (i === tw.currentIndex)
    }
    Component.onCompleted: updatePages()
}
