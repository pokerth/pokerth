import QtQuick

// MyTimeoutLabel of the widget table (52 x 10): nothing during the first
// 3 seconds, then a bar shrinking with the real time from 52 px to 0,
// drawn as drawRect(0, 1, width - 1, 8) with a black cosmetic pen and one
// red-yellow-green gradient from x 0 to 47. Frame interval as in
// startTimeOutAnimation() (kept at >= 100 ms).
Item {
    id: tb
    property bool running: false     // timeoutSeatId === this seat
    property int seconds: 0          // GameTable.timeoutSec

    width: 52; height: 10

    property int barWidth: 52
    property int frame: 0
    property int waitFrames: 0
    property double startMs: 0
    readonly property bool animating: timer.running

    function start() {
        if (seconds < 4) { timer.stop(); return }
        barWidth = 52
        frame = 1
        var pre = Math.floor((seconds - 3) * 1000 / 52), iv = pre
        while (iv < 100)
            iv += (seconds <= 9 && seconds >= 6) ? pre + 5 : pre
        timer.interval = iv
        waitFrames = Math.floor(3000 / iv)
        startMs = Date.now()
        timer.restart()
    }
    onRunningChanged: running ? start() : timer.stop()
    onSecondsChanged: if (running) start()
    Component.onCompleted: if (running) start()

    Timer {
        id: timer
        repeat: true
        onTriggered: {
            if (tb.barWidth < 0) { stop(); return }
            if (tb.frame > tb.waitFrames) {
                var el = Date.now() - tb.startMs
                tb.barWidth = 52 - Math.floor((el - 3000) * 52 / ((tb.seconds - 3) * 1000))
            }
            tb.frame++
        }
    }

    Item {
        visible: timer.running && tb.frame > tb.waitFrames && tb.barWidth > 0
        width: Math.max(0, tb.barWidth); height: 10
        clip: true
        Rectangle {
            x: 0; y: 1; width: 48; height: 9
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#ff0000" }
                GradientStop { position: 0.5; color: "#ffff00" }
                GradientStop { position: 1.0; color: "#00ff00" }
            }
        }
        Rectangle {
            x: 0; y: 1; width: parent.width; height: 9
            color: "transparent"
            border.color: "#000000"
            border.width: 1
        }
    }
}
