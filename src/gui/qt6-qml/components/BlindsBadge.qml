import QtQuick

import "../config" as Config

// The blinds of the running hand and when they rise: "10/20 ↑ 8" (hands) or
// "10/20 ↑ 4:58" (minutes). The amounts after the raise are shown on hover, and
// on a click/tap for a few seconds.
Rectangle {
    id: badge

    // The text shrinks to fit into this width.
    property real maximumWidth: Infinity
    readonly property real fullWidth: label.implicitWidth + 14

    readonly property int smallBlind: GameTable ? GameTable.smallBlind : 0
    readonly property int nextSmallBlind: GameTable ? GameTable.nextSmallBlind : 0
    readonly property int handsLeft: GameTable ? GameTable.blindsHandsLeft : 0
    readonly property int raiseMinutes: GameTable ? GameTable.blindsRaiseMinutes : 0
    // -1 = unknown: we joined the running game and have not seen a raise yet
    property int secondsLeft: -1

    readonly property string blindsText: smallBlind + "/" + smallBlind * 2
    readonly property string timeText:
        (GameTable && GameTable.blindsTimeEstimated ? "~" : "")
        + Math.floor(secondsLeft / 60) + ":" + String(secondsLeft % 60).padStart(2, "0")
    readonly property string raiseText: {
        if (nextSmallBlind <= 0) return ""
        if (handsLeft > 0) return " ↑ " + handsLeft
        return secondsLeft >= 0 ? " ↑ " + timeText : ""
    }
    readonly property string details: {
        var lines = [qsTr("Blinds: %1").arg("$" + smallBlind + "/$" + smallBlind * 2)]
        if (nextSmallBlind <= 0) {
            lines.push(qsTr("The blinds do not rise any more"))
        } else {
            lines.push(qsTr("Next blinds: %1").arg("$" + nextSmallBlind + "/$" + nextSmallBlind * 2))
            if (handsLeft === 1 || (handsLeft === 0 && secondsLeft === 0))
                lines.push(qsTr("Raise with the next hand"))
            else if (handsLeft > 0)
                lines.push(qsTr("Hands until the raise: %1").arg(handsLeft))
            else if (secondsLeft > 0)
                lines.push(qsTr("Time until the raise: %1").arg(timeText))
            else
                lines.push(qsTr("Blinds raise interval: %1 minutes").arg(raiseMinutes))
        }
        return lines.join("\n")
    }

    function updateTime() {
        secondsLeft = GameTable ? GameTable.blindsSecondsLeft() : -1
    }

    visible: smallBlind > 0 && Config.Parameters.showBlindsBadge
    implicitWidth: Math.min(fullWidth, maximumWidth)
    implicitHeight: label.implicitHeight + 2
    radius: height / 2
    color: Config.Theme.withAlpha(Config.Theme.colorAccent, 0.18)
    border.color: Config.Theme.colorAccent
    border.width: 1

    Component.onCompleted: updateTime()

    Connections {
        target: GameTable
        function onBlindsChanged() { badge.updateTime() }
    }

    Timer {
        interval: 1000
        repeat: true
        running: badge.visible && badge.raiseMinutes > 0
        onTriggered: badge.updateTime()
    }

    AppText {
        id: label
        anchors.fill: parent
        anchors.leftMargin: 7
        anchors.rightMargin: 7
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: badge.blindsText + badge.raiseText
        color: Config.Theme.colorAccent
        font.pixelSize: Config.Responsive.landscapeCompact ? 11 : 12
        font.bold: true
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 7
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        anchors.margins: -4   // easier to hit with a finger
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tapTimer.running ? tapTimer.stop() : tapTimer.start()
    }
    Timer {
        id: tapTimer
        interval: 4000
    }

    AppToolTip {
        y: badge.height + 6
        visible: badge.visible
                 && (tapTimer.running || (mouse.containsMouse && Config.Parameters.showTooltips))
        text: badge.details
    }
}
