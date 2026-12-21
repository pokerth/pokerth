import QtQuick
import QtQuick.Controls.Fusion

// QScrollBar (Fusion), measured on the widget client: 14 px, arrow buttons
// at both ends (14 px, the first one with a 1 px separator line), the
// groove a gradient across the bar (253 → 242 on the light palette), the
// handle flat (230) with a darker edge, 7 px wide arrows (92).
// Use it as ScrollBar.vertical/horizontal of a Flickable; the caller keeps
// the content out from under it (QAbstractScrollArea shrinks its viewport).
ScrollBar {
    id: sb
    readonly property bool isVert: orientation === Qt.Vertical
    readonly property int extent: 14
    implicitWidth: isVert ? extent : 100
    implicitHeight: isVert ? 100 : extent
    padding: 0
    topPadding: isVert ? extent + 1 : 0
    bottomPadding: isVert ? extent : 0
    leftPadding: isVert ? 0 : extent + 1
    rightPadding: isVert ? 0 : extent
    minimumSize: isVert ? (height > 0 ? 20 / height : 0) : (width > 0 ? 20 / width : 0)
    stepSize: 0.05

    readonly property color win: palette.window
    function shade(f) { return f >= 1 ? Qt.lighter(win, f) : Qt.darker(win, 1 / f) }
    readonly property color grooveA: shade(253 / 236)
    readonly property color grooveB: shade(242 / 236)
    readonly property color edge: shade(196 / 236)
    readonly property color edgeFar: shade(199 / 236)
    readonly property color sep: shade(195 / 236)
    readonly property color handleFill: shade(230 / 236)
    readonly property color handleEdge: shade(188 / 236)
    readonly property color handleFar: shade(217 / 236)
    readonly property color arrow: enabled ? Qt.tint(palette.windowText, Qt.rgba(win.r, win.g, win.b, 0.62))
                                           : shade(170 / 236)

    background: Item {
        // groove (also under the buttons): a gradient across the bar
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: sb.isVert ? Gradient.Horizontal : Gradient.Vertical
                GradientStop { position: 0; color: sb.grooveA }
                GradientStop { position: 1; color: sb.grooveB }
            }
        }
        // the near edge (left/top) and the far edge (right/bottom)
        Rectangle { color: sb.edge
                    width: sb.isVert ? 1 : parent.width; height: sb.isVert ? parent.height : 1 }
        Rectangle { color: sb.edgeFar
                    x: sb.isVert ? parent.width - 1 : 0; y: sb.isVert ? 0 : parent.height - 1
                    width: sb.isVert ? 1 : parent.width; height: sb.isVert ? parent.height : 1 }
        // the outer ends of the buttons
        Rectangle { color: sb.sep; opacity: 0.9
                    width: sb.isVert ? parent.width : 1; height: sb.isVert ? 1 : parent.height }
        Rectangle { color: sb.sep; opacity: 0.9
                    x: sb.isVert ? 0 : parent.width - 1; y: sb.isVert ? parent.height - 1 : 0
                    width: sb.isVert ? parent.width : 1; height: sb.isVert ? 1 : parent.height }
        // separator below/right of the first button
        Rectangle { color: sb.sep
                    x: sb.isVert ? 0 : sb.extent; y: sb.isVert ? sb.extent : 0
                    width: sb.isVert ? parent.width : 1; height: sb.isVert ? 1 : parent.height }
        // arrows
        Canvas {
            id: arrows
            anchors.fill: parent
            property color c: sb.arrow
            onCChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                var g = getContext("2d"); g.reset(); g.fillStyle = c
                function tri(cx, cy, dir) {   // dir: 0 up, 1 down, 2 left, 3 right; 7 px base, 4 px high
                    g.beginPath()
                    if (dir === 0) { g.moveTo(cx - 3.5, cy + 2); g.lineTo(cx + 3.5, cy + 2); g.lineTo(cx, cy - 2) }
                    else if (dir === 1) { g.moveTo(cx - 3.5, cy - 2); g.lineTo(cx + 3.5, cy - 2); g.lineTo(cx, cy + 2) }
                    else if (dir === 2) { g.moveTo(cx + 2, cy - 3.5); g.lineTo(cx + 2, cy + 3.5); g.lineTo(cx - 2, cy) }
                    else { g.moveTo(cx - 2, cy - 3.5); g.lineTo(cx - 2, cy + 3.5); g.lineTo(cx + 2, cy) }
                    g.closePath(); g.fill()
                }
                var e = sb.extent
                if (sb.isVert) { tri(width / 2, 6, 0); tri(width / 2, height - 7, 1) }
                else { tri(6, height / 2, 2); tri(width - 7, height / 2, 3) }
            }
        }
        // the buttons step the bar (QAbstractSlider::SliderSingleStepAdd/Sub)
        MouseArea {
            width: sb.isVert ? parent.width : sb.extent; height: sb.isVert ? sb.extent : parent.height
            onPressed: { sb.decrease(); repeat.dir = -1; repeat.restart() }
            onReleased: repeat.stop()
        }
        MouseArea {
            x: sb.isVert ? 0 : parent.width - sb.extent; y: sb.isVert ? parent.height - sb.extent : 0
            width: sb.isVert ? parent.width : sb.extent; height: sb.isVert ? sb.extent : parent.height
            onPressed: { sb.increase(); repeat.dir = 1; repeat.restart() }
            onReleased: repeat.stop()
        }
        Timer {
            id: repeat
            property int dir: 0
            interval: 50; repeat: true; triggeredOnStart: false
            onTriggered: dir < 0 ? sb.decrease() : sb.increase()
        }
    }

    contentItem: Item {
        implicitWidth: sb.extent; implicitHeight: sb.extent
        Rectangle { anchors.fill: parent; color: sb.handleFill }
        // near edge, far edge, and the two ends
        Rectangle { color: sb.handleEdge
                    width: sb.isVert ? 1 : parent.width; height: sb.isVert ? parent.height : 1 }
        Rectangle { color: sb.handleFar
                    x: sb.isVert ? parent.width - 1 : 0; y: sb.isVert ? 0 : parent.height - 1
                    width: sb.isVert ? 1 : parent.width; height: sb.isVert ? parent.height : 1 }
        Rectangle { color: sb.handleEdge
                    width: sb.isVert ? parent.width : 1; height: sb.isVert ? 1 : parent.height }
        Rectangle { color: sb.sep
                    x: sb.isVert ? 0 : parent.width - 1; y: sb.isVert ? parent.height - 1 : 0
                    width: sb.isVert ? parent.width : 1; height: sb.isVert ? 1 : parent.height }
    }
}
