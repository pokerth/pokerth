import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects

import "../config" as Config

// Status bar at the top of the table: on the left the pot info (total/bets), on the
// right the game phase, game ID and hand number – analogous to the Qt widgets client
// next to the community cards. Height/layout are set by the caller via Layout.*.
Rectangle {
    color: Qt.rgba(0, 0, 0, 0.78)

    // Horizontally centred at the top: table name (network games only). For local
    // games Lobby.currentGameId == 0 → currentGameName() is empty and the display
    // disappears automatically. The binding references currentGameId so that it is
    // re-evaluated reactively when changing/joining a game.
    readonly property string tableName:
        (typeof Lobby !== "undefined" && Lobby && Lobby.currentGameId > 0)
            ? Lobby.currentGameName() : ""

    // The free space between the columns at the edges.
    readonly property real freeLeft: columns.x + freeSpace.x + 6
    readonly property real freeRight: columns.x + freeSpace.x + freeSpace.width - 6

    // As a spectator: with "Spectating" written out the right side would reach
    // into the middle (a phone in portrait) - then the eye turns yellow instead.
    readonly property bool shortSpectating: {
        const middle = Math.max(Math.min(tableNameLabel.implicitWidth, width * 0.5),
                                blindsBadge.visible ? blindsBadge.fullWidth : 0)
        const right = columns.anchors.rightMargin + phaseColumn.implicitWidth
                    + spectatorRow.implicitWidth + 12 + spectatingBadge.implicitWidth + 10
        return width / 2 - right < middle / 2 + 6
    }

    // URL of the table statistics overview of the running network table, built from
    // the live seats of the GameHandler (1:1 like the widgets client). Bound to
    // GameTable.players so that it is re-evaluated reactively on join/leave/knockout.
    // For local games it returns empty.
    readonly property string tableStatsUrl:
        (GameTable && GameTable.players) ? GameTable.tableStatsUrl() : ""

    // Opens the table ranking as a native page (XHR on the JSON endpoint of the
    // pokerth.net table view) – like the community ranking pages, no browser
    // needed. mainStackView resolves via the context chain (pattern
    // GameWaitPage), because GameStatusBar sits deep inside GamePage and the
    // StackView attached properties are not available there.
    function openTableStatsPage() {
        if (tableStatsUrl === "" || !GameTable)
            return
        // Double click protection: do not push the page twice on top of each other.
        if (mainStackView.currentItem
                && mainStackView.currentItem.objectName === "gameTableStatsPage")
            return
        mainStackView.push("../pages/GameTableStatsPage.qml", {
            nicks: GameTable.tableStatsNicks(),
            tableName: tableName,
            // Pass the settings of the running table along as a snapshot.
            gameInfo: (typeof Lobby !== "undefined" && Lobby)
                      ? Lobby.currentGameInfo() : ({})
        })
    }

    // Browser fallback (context menu): the original pokerth.net page via
    // the same AppImage safe opener as "Show Player Stats".
    function openTableStats() {
        if (tableStatsUrl !== "" && typeof Lobby !== "undefined" && Lobby)
            Lobby.openExternalUrl(tableStatsUrl)
    }

    AppText {
        id: tableNameLabel
        objectName: "tableNameLabel"
        z: 1
        // Together with the blinds: above them, in the low bar to the left of them.
        readonly property bool besideBlinds: blindsBadge.inBar && Config.Responsive.landscapeCompact
        readonly property real blindsSpace: besideBlinds ? blindsBadge.width + 8 : 0
        // In the middle of the bar, but never over the columns at the edges.
        x: Math.max(freeLeft, Math.min((parent.width - width - blindsSpace) / 2,
                                       freeRight - width - blindsSpace))
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: blindsBadge.inBar && !besideBlinds ? -10 : 0
        width: Math.max(0, Math.min(implicitWidth, Math.min(parent.width * 0.5, freeRight - freeLeft) - blindsSpace))
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        visible: text !== ""
        text: tableName
        color: "#FFFFFF"
        font.pixelSize: Config.Responsive.landscapeCompact ? 12 : 14
        font.weight: Font.DemiBold
        font.letterSpacing: 0.5
        readonly property bool clickable: tableStatsUrl !== ""
        font.underline: clickable && nameMouse.containsMouse
    }

    // In the middle like the table name, but never over the columns at the edges.
    // Without enough room between them (a spectator on a phone) just below the bar.
    BlindsBadge {
        id: blindsBadge
        objectName: "blindsBadge"
        z: 3
        readonly property bool belowBar: freeRight - freeLeft < fullWidth * 0.75
        readonly property bool inBar: visible && !belowBar
        readonly property real centered: tableNameLabel.besideBlinds && tableNameLabel.visible
                                         ? tableNameLabel.x + tableNameLabel.width + 8
                                         : (parent.width - width) / 2
        maximumWidth: belowBar ? parent.width : freeRight - freeLeft
        x: belowBar ? centered : Math.max(freeLeft, Math.min(centered, freeRight - width))
        y: belowBar ? parent.height + 2
                    : (parent.height - height) / 2
                      + (tableNameLabel.visible && !tableNameLabel.besideBlinds ? 9 : 0)
    }

    // Click area as a SIBLING of the label (not as a child of the Text) and with
    // a higher z – that way it does not depend on peculiarities of the text size and
    // lies safely above the RowLayout. Only active/clickable when a URL is present.
    MouseArea {
        id: nameMouse
        z: 2
        anchors.fill: tableNameLabel
        visible: tableNameLabel.visible
        enabled: tableNameLabel.visible && tableStatsUrl !== ""
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        // A left click opens the native page directly; a right click offers the
        // menu with the browser fallback.
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton)
                tableNameMenu.popup()
            else
                openTableStatsPage()
        }

        Menu {
            id: tableNameMenu
            MenuItem {
                text: qsTr("Show table ranking")
                onTriggered: openTableStatsPage()
            }
            MenuItem {
                text: qsTr("Open in browser")
                onTriggered: openTableStats()
            }
        }
    }

    RowLayout {
        id: columns
        anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
        spacing: 0

        // Left: pot info (1:1 like the widget client to the left of the community cards)
        // "Total" = accumulated pot (getPot), "Bets" = running bets of this round (getSets)
        Column {
            Layout.alignment: Qt.AlignVCenter | Qt.AlignLeft
            spacing: 0
            Row {
                spacing: 4
                AppText {
                    text: qsTr("Total:")
                    color: "#9e9e9e"
                    font.pixelSize: Config.Responsive.landscapeCompact ? 11 : 13
                    font.weight: Font.Medium
                }
                AppText {
                    text: "$%1".arg(GameTable ? GameTable.pot : 0)
                    color: "#99D500"
                    font.pixelSize: Config.Responsive.landscapeCompact ? 11 : 13
                    font.bold: true
                }
            }
            Row {
                spacing: 4
                AppText {
                    text: qsTr("Bets:")
                    color: "#9e9e9e"
                    font.pixelSize: Config.Responsive.landscapeCompact ? 10 : 11
                    font.weight: Font.Medium
                }
                AppText {
                    text: "$%1".arg(GameTable ? (GameTable.totalPot - GameTable.pot) : 0)
                    color: "#7aa800"
                    font.pixelSize: Config.Responsive.landscapeCompact ? 10 : 11
                    font.weight: Font.Medium
                }
            }
        }

        Item {
            id: freeSpace
            Layout.fillWidth: true
        }

        // A clear hint that we are only spectating: otherwise the table looks
        // (apart from the missing action bar) like a normal game.
        Rectangle {
            id: spectatingBadge
            objectName: "spectatingBadge"
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: 10
            visible: GameTable ? GameTable.spectating && !shortSpectating : false
            implicitWidth: spectatingLabel.implicitWidth + 14
            implicitHeight: spectatingLabel.implicitHeight + 6
            radius: height / 2
            color: Config.Theme.withAlpha(Config.Theme.colorAccent, 0.18)
            border.color: Config.Theme.colorAccent
            border.width: 1

            AppText {
                id: spectatingLabel
                anchors.centerIn: parent
                text: qsTr("Spectating")
                color: Config.Theme.colorAccent
                font.pixelSize: Config.Responsive.landscapeCompact ? 10 : 12
                font.bold: true
            }
        }

        // Spectator display (eye + count) to the left of the right-aligned
        // phase/game info. Only visible if the running game has at least
        // one spectator – analogous to the Qt widgets client. Names in the tooltip.
        // Yellow: we are spectating ourselves and there is no room for the text.
        Row {
            id: spectatorRow
            objectName: "spectatorRow"
            readonly property bool ownHint: GameTable ? GameTable.spectating && shortSpectating : false
            readonly property color hintColor: ownHint ? Config.Theme.colorAccent : "#FFFFFF"
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: 12
            spacing: 4
            visible: GameTable ? GameTable.spectatorCount > 0 || ownHint : false

            SvgIcon {
                anchors.verticalCenter: parent.verticalCenter
                width: Config.Responsive.landscapeCompact ? 14 : 16
                height: width
                source: "../resources/eye.svg"
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: spectatorRow.hintColor
                }
            }
            AppText {
                anchors.verticalCenter: parent.verticalCenter
                visible: GameTable ? GameTable.spectatorCount > 0 : false
                text: GameTable ? GameTable.spectatorCount : 0
                color: spectatorRow.hintColor
                font.pixelSize: Config.Responsive.landscapeCompact ? 11 : 13
                font.bold: true
            }

            HoverHandler { id: spectatorHover }
            AppToolTip {
                visible: spectatorHover.hovered && text.length > 0
                         && Config.Parameters.showTooltips
                text: GameTable ? GameTable.spectatorNames.join("\n") : ""
            }
        }

        // Right: phase + game ID + hand number (1:1 like the widget client to the right of the community cards)
        Column {
            id: phaseColumn
            Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
            spacing: 0
            AppText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: GameTable ? GameTable.phaseText : qsTr("Preflop")
                color: "#FFFFFF"
                font.pixelSize: Config.Responsive.landscapeCompact ? 11 : 13
                font.weight: Font.DemiBold
                font.letterSpacing: 0.5
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                AppText {
                    text: qsTr("Game: %1").arg(GameTable ? GameTable.gameId : 0)
                    color: "#9e9e9e"
                    font.pixelSize: Config.Responsive.landscapeCompact ? 9 : 11
                    font.weight: Font.Medium
                }
                AppText {
                    text: qsTr("Hand: %1").arg(GameTable ? GameTable.handNumber : 1)
                    color: "#9e9e9e"
                    font.pixelSize: Config.Responsive.landscapeCompact ? 9 : 11
                    font.weight: Font.Medium
                }
            }
        }
    }
}
