import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects

import "../config" as Config
import "../components"

Rectangle {
    id: lobbyPage
    objectName: "lobbyPage"
    Layout.fillWidth: true
    Layout.fillHeight: true
    clip: true
    color: Config.StaticData.palette.secondary.col700

    // Portrait-mode overlay state
    property bool showingPlayerList: false
    property bool showingGameInfo: false
    property var selectedGame: null
    property int playerListCollapseResetCounter: 0

    readonly property int gameListRevision: Lobby ? Lobby.gameListRevision : 0
    readonly property bool selectedGameJoinable: {
        var _gameRev = gameListRevision
        return (Lobby && selectedGame) ? Lobby.canJoinGame(selectedGame.gameId || 0) : false
    }
    readonly property var selectedGamePlayers: {
        var _playerRev = Lobby ? Lobby.playerListRevision : 0
        var _gameRev = gameListRevision
        var gid = selectedGame ? selectedGame.gameId : 0
        return (Lobby && gid) ? Lobby.gamePlayersInGame(gid) : []
    }

    // Ace's Help (GuideOverlay): the controls a tip outlines – "createGame" or
    // "game:<id>", the row of a table (only while it is built, i.e. in view).
    function guideTarget(key) {
        if (key === "createGame")
            return createGameButton
        if (key.indexOf("game:") === 0) {
            var gid = parseInt(key.substring(5))
            var rows = gameListView.contentItem.children
            for (var i = 0; i < rows.length; ++i) {
                if (rows[i].rowGameId === gid)
                    return rows[i]
            }
        }
        return null
    }

    function gameTypeIconSource(gameType) {
        if (gameType === 2) return "../resources/userSquare.svg"
        if (gameType === 3) return "../resources/users.svg"
        if (gameType === 4) return "../resources/chipStack.svg"
        return "../resources/user.svg"
    }

    function gameStatusColor(mode, count, maxPlayers) {
        if (mode === 2) return Config.Theme.colorStatusRunning
        if (mode === 3) return Config.Theme.colorStatusClosed
        return count < maxPlayers ? Config.Theme.colorStatusOpen : Config.Theme.colorStatusFull
    }

    function escapeHtml(value) {
        return String(value === undefined || value === null ? "" : value)
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
            .replace(/"/g, "&quot;")
            .replace(/'/g, "&#39;")
    }

    // Context actions for the selected game (confirmation as in the widget client)
    function requestReportGame() {
        if (!selectedGame || (Lobby && Lobby.isMyPlayerGuest)) return
        reportGamePopup.openWith(
            qsTr("Report game name"),
            qsTr("Are you sure you want to report the game name:\n\"%1\" as inappropriate?")
                .arg(Config.StaticData.gameDisplayName(selectedGame.gameName, selectedGame.gameId)),
            qsTr("Report"))
    }

    function requestSpectateGame(gameId, gameName) {
        if (!gameId) return
        spectateGamePopup.pendingGameId = gameId
        spectateGamePopup.openWith(
            qsTr("Spectate game"),
            qsTr("Are you sure you want to spectate the game:\n\"%1\"?")
                .arg(Config.StaticData.gameDisplayName(gameName, gameId)),
            qsTr("Spectate"))
    }

    function requestCloseGame() {
        if (!selectedGame) return
        closeGamePopup.openWith(
            qsTr("Close game"),
            qsTr("Are you sure you want to close the game:\n\"%1\"?")
                .arg(Config.StaticData.gameDisplayName(selectedGame.gameName, selectedGame.gameId)),
            qsTr("Close"))
    }

    // A notice about an avatar of your own that the server no longer delivers.
    // Your own preview still shows it, but the fellow players see
    // nothing – without this notice nobody notices. The SettingsManager issues the
    // warning only once per program run.
    function checkMyAvatar() {
        if (!SettingsManager || !SettingsManager.takeMyAvatarWarning())
            return
        myAvatarWarningPopup.openWith(
            qsTr("Your avatar is no longer shown"),
            qsTr("Other players do not see your avatar any more: the image exceeds the dimensions the server accepts.\n\nPokerTH can scale it down for you. The new avatar becomes active the next time you log in."),
            qsTr("Scale down"))
    }

    function resetPlayerListDelegates() {
        playerListCollapseResetCounter += 1
        playerPanelList.currentIndex = -1
        playerListView.currentIndex = -1
    }

    function applyPlayerListFilter(mode) {
        if (!Lobby) {
            return
        }

        if (Lobby.playerListFilterMode !== mode) {
            Lobby.playerListFilterMode = mode
        }

        resetPlayerListDelegates()
    }

    Connections {
        target: Lobby

        function onPlayerListFilterModeChanged() {
            if (playerListFilterCompact.currentIndex !== Lobby.playerListFilterMode) {
                playerListFilterCompact.currentIndex = Lobby.playerListFilterMode
            }
            if (playerListFilterWide.currentIndex !== Lobby.playerListFilterMode) {
                playerListFilterWide.currentIndex = Lobby.playerListFilterMode
            }
            lobbyPage.resetPlayerListDelegates()
        }

        function onGameListFilterModeChanged() {
            if (gameListFilter.currentIndex !== Lobby.gameListFilterMode) {
                gameListFilter.currentIndex = Lobby.gameListFilterMode
            }
        }

        function onSelfJoinedGame() {
            // console.log("[NAV] onSelfJoinedGame | depth before:", mainStackView.depth, "| currentItem:", mainStackView.currentItem ? (mainStackView.currentItem.objectName || mainStackView.currentItem.toString()) : "null")
            // pop(lobbyPage) removes everything ABOVE lobbyPage; if lobbyPage is already on top, nothing happens
            mainStackView.pop(lobbyPage, StackView.Immediate)
            // console.log("[NAV]   pushing GameWaitPage | depth now:", mainStackView.depth)
            mainStackView.push("GameWaitPage.qml")
        }
    }

    // ── Compact: Player list panel (slides in from left) ───────────────────
    Rectangle {
        id: playerPanel
        width: lobbyPage.width
        height: lobbyPage.height
        // Use lobbyPage.width/height (not mainWindow) so it always fills the StackView item
        y: 0
        x: lobbyPage.showingPlayerList ? 0 : -width
        z: 3
        color: Config.Theme.colorBox
        visible: Config.Responsive.compact

        Behavior on x {
            NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
        }

        // Right border line
        Rectangle {
            anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
            width: 1
            color: Config.StaticData.palette.secondary.col500
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 6

            RowLayout {
                Layout.fillWidth: true

                AppLabel {
                    text: qsTr("Players")
                    font.bold: true
                    font.pixelSize: 15
                    color: Config.StaticData.palette.secondary.col200
                    Layout.fillWidth: true
                }

                Rectangle {
                    width: 30
                    height: 30
                    radius: 4
                    color: closePlayerArea.containsMouse
                           ? Config.StaticData.palette.secondary.col600
                           : "transparent"

                    Image {
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        source: "../resources/close.svg"
                        sourceSize: Qt.size(28, 28)
                        smooth: true
                        antialiasing: true
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Config.Theme.colorTextSecondary
                        }
                    }

                    MouseArea {
                        id: closePlayerArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: lobbyPage.showingPlayerList = false
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Config.StaticData.palette.secondary.col500
            }

            TextField {
                id: playerSearchField
                Layout.fillWidth: true
                placeholderText: qsTr("search for player ...")
                font.family: Config.StaticData.loadedFont.font.family
                color: Config.StaticData.palette.secondary.col200
                background: Rectangle {
                    color: Config.Theme.colorField
                    radius: 3
                    border.width: 1
                    border.color: playerSearchField.activeFocus
                                  ? Config.Theme.withAlpha(Config.Theme.colorAccent, 0.75)
                                  : "transparent"
                    Behavior on border.color { ColorAnimation { duration: 140 } }
                }
                placeholderTextColor: Qt.lighter(Config.StaticData.palette.secondary.col200, 1.5)
            }

            ListView {
                id: playerPanelList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                property int expandedPlayerIndex: -1
                model: Lobby ? Lobby.playerListProxyModel : null

                delegate: PlayerListItem {
                    collapseResetCounter: lobbyPage.playerListCollapseResetCounter
                    listView: playerPanelList
                    searchFilter: playerSearchField.text
                    onPrivateMessageRequested: (playerId, playerName) =>
                        mainWindow.openPrivateMessages(playerName)
                }
            }

            ComboBox {
                id: playerListFilterCompact
                Layout.fillWidth: true
                font.family: Config.StaticData.loadedFont.font.family
                model: [
                    qsTr("Sort alphabetically"),
                    qsTr("Sort by country"),
                    qsTr("Display idle players")
                ]
                currentIndex: Lobby ? Lobby.playerListFilterMode : 0
                onCurrentIndexChanged: {
                    lobbyPage.applyPlayerListFilter(currentIndex)
                }
            }
        }
    }

    // ── Compact: Game info overlay (slides in from right) ──────────────────
    Rectangle {
        id: gameInfoOverlay
        width: lobbyPage.width
        height: lobbyPage.height
        y: 0
        x: lobbyPage.showingGameInfo ? 0 : lobbyPage.width
        z: 2
        color: lobbyPage.color
        visible: Config.Responsive.compact

        Behavior on x {
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Config.Theme.margin
            spacing: Config.Theme.spacing

            // Header: back arrow + title
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    implicitWidth: 38
                    implicitHeight: 38
                    radius: 5
                    color: backArea.containsMouse
                           ? Config.StaticData.palette.secondary.col600
                           : Config.Theme.colorBox
                    border.color: Config.StaticData.palette.secondary.col500
                    border.width: 1

                    Image {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: "../resources/caretLeft.svg"
                        sourceSize: Qt.size(36, 36)
                        smooth: true
                        antialiasing: true
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Config.StaticData.palette.secondary.col200
                        }
                    }

                    MouseArea {
                        id: backArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: lobbyPage.showingGameInfo = false
                    }
                }

                AppLabel {
                    text: qsTr("Game Info")
                    font.bold: true
                    font.pixelSize: 16
                    color: Config.StaticData.palette.secondary.col200
                    Layout.fillWidth: true
                }

                // Context actions for the selected game
                Row {
                    visible: lobbyPage.selectedGame !== null
                    spacing: 2
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter

                    PlayerActionIcon {
                        visible: Lobby && !Lobby.isMyPlayerGuest
                        iconSize: 22
                        source: "qrc:/resources/flag.svg"
                        baseColor: Config.StaticData.chartColor(6, true)
                        tooltipText: qsTr("Report inappropriate game name")
                        onTriggered: lobbyPage.requestReportGame()
                    }
                    PlayerActionIcon {
                        visible: Lobby && Lobby.isCurrentPlayerAdmin
                        iconSize: 22
                        source: "qrc:/resources/gavel.svg"
                        baseColor: Config.StaticData.chartColor(5, true)
                        tooltipText: qsTr("Close game (admin)")
                        onTriggered: lobbyPage.requestCloseGame()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Config.StaticData.palette.secondary.col500
            }

            // Game details card
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: Config.Theme.colorPanel
                radius: 6

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10

                    AppLabel {
                        text: lobbyPage.selectedGame
                              ? Config.StaticData.gameDisplayName(lobbyPage.selectedGame.gameName, lobbyPage.selectedGame.gameId)
                              : ""
                        font.bold: true
                        font.pixelSize: 15
                        color: Config.StaticData.palette.secondary.col100
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }

                    AppLabel {
                        text: lobbyPage.selectedGame
                              ? qsTr("Players: %1 / %2")
                                .arg(lobbyPage.selectedGame.playerCount || 0)
                                .arg(lobbyPage.selectedGame.maxPlayers || 10)
                              : ""
                        font.pixelSize: 13
                        color: Config.StaticData.palette.secondary.col200
                    }

                    AppLabel {
                        text: {
                            if (!lobbyPage.selectedGame) return ""
                            var mode = lobbyPage.selectedGame.gameMode || 1
                            var cnt = lobbyPage.selectedGame.playerCount || 0
                            var max = lobbyPage.selectedGame.maxPlayers || 10
                            return qsTr("Status: %1").arg(Lobby ? Lobby.gameStatusText(mode, cnt, max) : "")
                        }
                        font.pixelSize: 13
                        color: {
                            if (!lobbyPage.selectedGame) return Config.StaticData.palette.secondary.col300
                            var mode = lobbyPage.selectedGame.gameMode || 1
                            var cnt = lobbyPage.selectedGame.playerCount || 0
                            var max = lobbyPage.selectedGame.maxPlayers || 10
                            return lobbyPage.gameStatusColor(mode, cnt, max)
                        }
                    }

                    RowLayout {
                        visible: lobbyPage.selectedGame !== null
                        Layout.fillWidth: true
                        spacing: 6

                        Image {
                            Layout.preferredWidth: 14
                            Layout.preferredHeight: 14
                            source: lobbyPage.gameTypeIconSource((lobbyPage.selectedGame && lobbyPage.selectedGame.gameType) || 1)
                            sourceSize: Qt.size(28, 28)
                            smooth: true
                            antialiasing: true
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Config.StaticData.palette.secondary.col300
                            }
                        }

                        AppLabel {
                            text: lobbyPage.selectedGame
                                  ? qsTr("Type: %1").arg(Lobby ? Lobby.gameTypeText(lobbyPage.selectedGame.gameType || 1) : "")
                                  : ""
                            font.pixelSize: 13
                            color: Config.StaticData.palette.secondary.col200
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                        }
                    }

                    AppLabel {
                        text: lobbyPage.selectedGame
                              ? qsTr("Small blind: %1").arg(lobbyPage.selectedGame.firstSmallBlind || 10)
                              : ""
                        font.pixelSize: 13
                        color: Config.StaticData.palette.secondary.col200
                    }

                    AppLabel {
                        text: lobbyPage.selectedGame
                              ? qsTr("Start cash: %1").arg(lobbyPage.selectedGame.startMoney || 0)
                              : ""
                        font.pixelSize: 13
                        color: Config.StaticData.palette.secondary.col200
                    }

                    AppLabel {
                        text: {
                            if (!lobbyPage.selectedGame) return ""
                            var mode = lobbyPage.selectedGame.raiseIntervalMode || 1
                            if (mode === 1) {
                                return qsTr("Blinds raise interval: %1 hands").arg(lobbyPage.selectedGame.raiseEveryHands || 0)
                            }
                            return qsTr("Blinds raise interval: %1 minutes").arg(lobbyPage.selectedGame.raiseEveryMinutes || 0)
                        }
                        font.pixelSize: 13
                        color: Config.StaticData.palette.secondary.col200
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }

                    AppLabel {
                        text: lobbyPage.selectedGame
                              ? qsTr("Blinds raise mode: %1").arg((lobbyPage.selectedGame.raiseMode || 1) === 1
                                  ? qsTr("double blinds") : qsTr("manual blinds order"))
                              : ""
                        font.pixelSize: 13
                        color: Config.StaticData.palette.secondary.col200
                        Layout.fillWidth: true
                    }

                    AppLabel {
                        visible: lobbyPage.selectedGame && (lobbyPage.selectedGame.raiseMode || 1) !== 1 &&
                                 (lobbyPage.selectedGame.manualBlindsText || "").length > 0
                        text: lobbyPage.selectedGame
                              ? qsTr("Blinds list: %1").arg(lobbyPage.selectedGame.manualBlindsText || "")
                              : ""
                        font.pixelSize: 13
                        color: Config.StaticData.palette.secondary.col200
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }

                    AppLabel {
                        text: lobbyPage.selectedGame
                              ? qsTr("Game timing: %1 sec (action)\n%2 sec (hand delay)")
                                .arg(lobbyPage.selectedGame.playerActionTimeoutSec || 0)
                                .arg(lobbyPage.selectedGame.delayBetweenHandsSec || 0)
                              : ""
                        font.pixelSize: 13
                        color: Config.StaticData.palette.secondary.col200
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }

                    AppLabel {
                        visible: lobbyPage.selectedGame !== null
                        text: qsTr("Players in game (%1)").arg(lobbyPage.selectedGamePlayers.length)
                        font.bold: true
                        font.pixelSize: 13
                        color: Config.StaticData.palette.secondary.col100
                    }

                    ListView {
                        visible: lobbyPage.selectedGame !== null
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        model: lobbyPage.selectedGamePlayers
                        spacing: 4

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool gameAdmin: !!modelData.isGameAdmin
                            width: ListView.view ? ListView.view.width : 0
                            height: 32
                            radius: 4
                            color: gameAdmin ? Config.Theme.colorGameAdminRow
                                             : Config.Theme.colorPanelRow

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                spacing: 6

                                Rectangle {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: 11
                                    color: "transparent"
                                    clip: true

                                    Image {
                                        anchors.fill: parent
                                        visible: (modelData.avatarUrl || "").length > 0
                                        source: modelData.avatarUrl || ""
                                        fillMode: Image.PreserveAspectCrop
                                        smooth: true
                                    }

                                    SvgIcon {
                                        visible: !((modelData.avatarUrl || "").length > 0)
                                        anchors.fill: parent
                                        source: "../resources/pokerth.svg"
                                    }
                                }

                                Image {
                                    visible: (modelData.countryCode || "") !== ""
                                    source: (modelData.countryCode || "") !== ""
                                        ? "qrc:/resources/cflags/" + (modelData.countryCode || "").toLowerCase() + ".svg"
                                        : ""
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 14
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                }

                                AppText {
                                    text: modelData.playerName || ""
                                    font.pixelSize: 12
                                    color: Config.StaticData.palette.secondary.col200
                                    font.bold: false
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }

                                // Highlight the table admin (host) – as in the widget client
                                GameAdminBadge {
                                    visible: gameAdmin
                                    Layout.alignment: Qt.AlignVCenter
                                }
                            }
                        }
                    }

                }
            }

            // Join button
            CustomButton {
                text: (Lobby && Lobby.isInGame) ? qsTr("Leave Game") : qsTr("Join Game")
                Layout.fillWidth: true
                visible: (Lobby && Lobby.isInGame) || lobbyPage.selectedGameJoinable
                enabled: (Lobby && Lobby.isInGame) || lobbyPage.selectedGameJoinable
                onClicked: {
                    if (Lobby && Lobby.isInGame) {
                        Lobby.leaveGame()
                    } else if (lobbyPage.selectedGame && lobbyPage.selectedGameJoinable) {
                        if (lobbyPage.selectedGame.isPrivate) {
                            joinPasswordPopup.pendingGameId = lobbyPage.selectedGame.gameId
                            joinPasswordPopup.open()
                        } else {
                            Lobby.joinGame(lobbyPage.selectedGame.gameId, "")
                        }
                        lobbyPage.showingGameInfo = false
                    }
                }
            }
        }
    }

    // ── Main layout ────────────────────────────────────────────────────────
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Config.Theme.margin
        spacing: Config.Theme.spacing

        // Filter row
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            // Compact: player list toggle button
            Rectangle {
                visible: Config.Responsive.compact
                implicitWidth: 38
                implicitHeight: 38
                radius: 5
                color: playerToggleArea.containsMouse
                       ? Config.StaticData.palette.secondary.col600
                       : Config.Theme.colorBox
                border.color: Config.StaticData.palette.secondary.col500
                border.width: 1

                Image {
                    anchors.centerIn: parent
                    width: 24
                    height: 24
                    source: "../resources/users.svg"
                    sourceSize: Qt.size(48, 48)
                    smooth: true
                    antialiasing: true
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Config.StaticData.palette.secondary.col200
                    }
                }

                MouseArea {
                    id: playerToggleArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: lobbyPage.showingPlayerList = !lobbyPage.showingPlayerList
                }
            }

            // Wide: player search in filter bar
            TextField {
                id: searchPlayerField
                visible: !Config.Responsive.compact
                Layout.fillWidth: true
                placeholderText: qsTr("search for player ...")
                font.family: Config.StaticData.loadedFont.font.family
                color: Config.StaticData.palette.secondary.col200
                background: Rectangle {
                    color: Config.Theme.colorField
                    radius: 3
                    border.width: 1
                    border.color: searchPlayerField.activeFocus
                                  ? Config.Theme.withAlpha(Config.Theme.colorAccent, 0.75)
                                  : "transparent"
                    Behavior on border.color { ColorAnimation { duration: 140 } }
                }
                placeholderTextColor: Qt.lighter(Config.StaticData.palette.secondary.col200, 1.5)
            }

            ComboBox {
                id: gameListFilter
                Layout.fillWidth: true
                font.family: Config.StaticData.loadedFont.font.family
                model: [
                    qsTr("No game list filter"),
                    qsTr("Show open games"),
                    qsTr("Show open & non-full games"),
                    qsTr("Show open & non-full & non-private games"),
                    qsTr("Show open & non-full & private games"),
                    qsTr("Show open & non-full & ranking games")
                ]
                currentIndex: Lobby ? Lobby.gameListFilterMode : 0
                onCurrentIndexChanged: {
                    if (Lobby && Lobby.gameListFilterMode !== currentIndex) {
                        Lobby.gameListFilterMode = currentIndex
                    }
                }
            }
        }

        // Main content — desktop: three resizable columns (player list |
        // game list/chat | game info/chat) with minimum/maximum widths, so that
        // all three columns always stay usefully visible. Compact: only the
        // middle column is visible, the side columns are dropped.
        SplitView {
            id: lobbyContentSplit
            Layout.fillWidth: true
            Layout.fillHeight: true
            orientation: Qt.Horizontal
            handle: ResizeHandle { horizontal: true }

            // Wide: Player list (hidden in compact — uses slide panel instead)
            // Initial 1:2:1 ratio (1/4 width)
            Rectangle {
                visible: !Config.Responsive.compact
                SplitView.preferredWidth: lobbyContentSplit.width / 4
                SplitView.minimumWidth: 160
                color: Config.Theme.colorPanel
                radius: 5

                PanelShadow { anchors.fill: parent; radius: parent.radius; color: parent.color }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 5
                    spacing: 5

                    AppLabel {
                        text: qsTr("Connected Players")
                        font.bold: true
                        color: Config.StaticData.palette.secondary.col200
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                    }

                    SectionDivider {}

                    ListView {
                        id: playerListView
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        property int expandedPlayerIndex: -1
                        model: Lobby ? Lobby.playerListProxyModel : null

                        delegate: PlayerListItem {
                            collapseResetCounter: lobbyPage.playerListCollapseResetCounter
                            listView: playerListView
                            searchFilter: searchPlayerField.text
                            onPrivateMessageRequested: (playerId, playerName) =>
                                mainWindow.openPrivateMessages(playerName)
                        }
                    }

                    ComboBox {
                        id: playerListFilterWide
                        Layout.fillWidth: true
                        font.family: Config.StaticData.loadedFont.font.family
                        model: [
                            qsTr("Sort alphabetically"),
                            qsTr("Sort by country"),
                            qsTr("Display idle players")
                        ]
                        currentIndex: Lobby ? Lobby.playerListFilterMode : 0
                        onCurrentIndexChanged: {
                            lobbyPage.applyPlayerListFilter(currentIndex)
                        }
                    }
                }
            }

            // Center: Game list + (compact: chat below)
            ColumnLayout {
                SplitView.fillWidth: true
                SplitView.minimumWidth: 280
                spacing: 5

                // Compact: the game list and the chat are resizable vertically
                // (a minimum height of 1/3 each). Wide: only the game list, it fills the room.
                SplitView {
                    id: lobbyCenterSplit
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    orientation: Qt.Vertical
                    handle: ResizeHandle { horizontal: false }

                // Game list: same height as chat in compact
                Rectangle {
                    SplitView.fillHeight: true
                    SplitView.minimumHeight: Config.Responsive.compact ? lobbyCenterSplit.height / 3 : 0
                    color: Config.Theme.colorPanel
                    radius: 5

                    PanelShadow { anchors.fill: parent; radius: parent.radius; color: parent.color }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 5
                        spacing: 5

                        AppLabel {
                            text: qsTr("Game List")
                            font.bold: true
                            color: Config.StaticData.palette.secondary.col200
                        }

                        SectionDivider {}

                        // Game list
                        ListView {
                            id: gameListView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            model: Lobby ? Lobby.gameListProxyModel : null

                            // Keyboard operation: Tab leads into the list, the arrows
                            // change the row, Enter joins (like the
                            // double click). The selection is only tracked
                            // while the list has the focus – otherwise merely
                            // entering the lobby would select a row.
                            activeFocusOnTab: true
                            keyNavigationEnabled: true
                            onCurrentItemChanged: {
                                if (activeFocus && currentItem)
                                    currentItem.selectRow()
                            }
                            onActiveFocusChanged: {
                                if (activeFocus && currentItem)
                                    currentItem.selectRow()
                            }
                            Keys.onReturnPressed: if (currentItem) currentItem.activateRow()
                            Keys.onEnterPressed: if (currentItem) currentItem.activateRow()

                            delegate: ItemDelegate {
                                id: gameRow
                                width: gameListView.width
                                height: 54
                                // Found by guideTarget() (Ace's Help outlines a table).
                                readonly property int rowGameId: model.gameId || 0

                                readonly property bool selected: ListView.isCurrentItem

                                ColumnLayout {
                                    anchors {
                                        fill: parent
                                        leftMargin: 8; rightMargin: 8
                                        topMargin: 5; bottomMargin: 5
                                    }
                                    spacing: 3

                                    AppText {
                                        text: Config.StaticData.gameDisplayName(model.gameName, model.gameId)
                                        font.bold: true
                                        font.pixelSize: 13
                                        color: Config.StaticData.palette.secondary.col200
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 5

                                        AppText {
                                            text: (model.playerCount || 0) + "/" + (model.maxPlayers || 10)
                                            font.pixelSize: 12
                                            color: Config.StaticData.palette.secondary.col300
                                        }
                                        Text {
                                            text: "·"
                                            font.pixelSize: 12
                                            color: Config.StaticData.palette.secondary.col500
                                        }
                                        AppText {
                                            readonly property int gm: (model.gameMode || 1)
                                            readonly property int cnt: (model.playerCount || 0)
                                            readonly property int max: (model.maxPlayers || 10)
                                            text: Lobby ? Lobby.gameStatusText(gm, cnt, max) : ""
                                            font.pixelSize: 12
                                            color: {
                                                if (gm === 2) return Config.Theme.colorStatusRunning
                                                if (gm === 3) return Config.Theme.colorStatusClosed
                                                return cnt < max ? Config.Theme.colorStatusOpen : Config.Theme.colorStatusFull
                                            }
                                        }
                                        Text {
                                            text: "·"
                                            font.pixelSize: 12
                                            color: Config.StaticData.palette.secondary.col500
                                        }
                                        AppText {
                                            readonly property int actionSec: model.playerActionTimeoutSec > 0 ? model.playerActionTimeoutSec : 0
                                            readonly property int handDelaySec: model.delayBetweenHandsSec > 0 ? model.delayBetweenHandsSec : 0
                                            text: qsTr("Time: %1s/%2s").arg(actionSec).arg(handDelaySec)
                                            font.pixelSize: 12
                                            color: Config.StaticData.palette.secondary.col300
                                        }
                                        Text {
                                            text: "·"
                                            font.pixelSize: 12
                                            color: Config.StaticData.palette.secondary.col500
                                        }
                                        AppText {
                                            text: model.isPrivate ? qsTr("Private") : qsTr("Public")
                                            font.pixelSize: 12
                                            color: Config.StaticData.palette.secondary.col300
                                        }
                                        Text {
                                            text: "·"
                                            font.pixelSize: 12
                                            color: Config.StaticData.palette.secondary.col500
                                            visible: model.gameType === 4
                                        }
                                        AppText {
                                            text: qsTr("Ranking")
                                            font.pixelSize: 12
                                            color: Config.StaticData.palette.secondary.col300
                                            visible: model.gameType === 4
                                        }
                                        Item { Layout.fillWidth: true }

                                        // Spectate: only for running games that
                                        // allow spectators, and only while we sit at
                                        // no table.
                                        PlayerActionIcon {
                                            visible: {
                                                // Re-evaluation when the game list changes
                                                // (game start/end); isInGame binds itself.
                                                var _rev = lobbyPage.gameListRevision
                                                return Lobby && !Lobby.isInGame
                                                       && Lobby.canSpectateGame(model.gameId || 0)
                                            }
                                            iconSize: 16
                                            source: "qrc:/resources/eye.svg"
                                            baseColor: Config.Theme.colorAccent
                                            tooltipText: qsTr("Spectate game")
                                            onTriggered: lobbyPage.requestSpectateGame(
                                                model.gameId, model.gameName)
                                        }
                                    }
                                }

                                background: Rectangle {
                                    color: gameRow.selected
                                           ? Config.Theme.withAlpha(Config.Theme.colorAccent, 0.13)
                                           : gameRow.hovered
                                             ? Config.Theme.colorHoverStrong
                                             : "transparent"
                                    radius: 3
                                    Behavior on color { ColorAnimation { duration: 130 } }

                                    // A subtle gold accent bar on the left when selected
                                    Rectangle {
                                        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                                        width: 3
                                        radius: width / 2
                                        color: Config.Theme.colorAccent
                                        opacity: gameRow.selected ? 0.85 : 0
                                        Behavior on opacity { NumberAnimation { duration: 130 } }
                                    }
                                }

                                // Adopt the selection – shared by the mouse click and
                                // the keyboard navigation.
                                function selectRow() {
                                    lobbyPage.selectedGame = {
                                        gameId: model.gameId,
                                        gameName: model.gameName,
                                        playerCount: model.playerCount,
                                        maxPlayers: model.maxPlayers,
                                        gameMode: model.gameMode,
                                        isPrivate: model.isPrivate,
                                        gameType: model.gameType,
                                        firstSmallBlind: model.firstSmallBlind,
                                        startMoney: model.startMoney,
                                        raiseIntervalMode: model.raiseIntervalMode,
                                        raiseEveryHands: model.raiseEveryHands,
                                        raiseEveryMinutes: model.raiseEveryMinutes,
                                        raiseMode: model.raiseMode,
                                        manualBlindsText: model.manualBlindsText,
                                        playerActionTimeoutSec: model.playerActionTimeoutSec,
                                        delayBetweenHandsSec: model.delayBetweenHandsSec
                                    }
                                }

                                // Activate the row – shared by the double click (desktop)
                                // and the Enter key.
                                function activateRow() {
                                    // Compact layout: activating shows the
                                    // game info (like a tap), joining is done
                                    // from there.
                                    if (Config.Responsive.compact) {
                                        lobbyPage.showingGameInfo = true
                                        return
                                    }
                                    if (!Lobby || Lobby.isInGame) return
                                    if (!lobbyPage.selectedGame || !lobbyPage.selectedGameJoinable) return
                                    if (lobbyPage.selectedGame.isPrivate) {
                                        joinPasswordPopup.pendingGameId = lobbyPage.selectedGame.gameId
                                        joinPasswordPopup.open()
                                    } else {
                                        Lobby.joinGame(lobbyPage.selectedGame.gameId, "")
                                    }
                                    lobbyPage.showingGameInfo = false
                                }

                                onClicked: {
                                    gameListView.currentIndex = index
                                    gameRow.selectRow()
                                    if (Config.Responsive.compact)
                                        lobbyPage.showingGameInfo = true
                                }

                                // Desktop lobby: a double click joins directly
                                // (like the "join game" button). selectedGame is
                                // already set by onClicked above.
                                onDoubleClicked: gameRow.activateRow()
                            }
                        }
                    }
                }

                // Compact: lobby chat — resizable vertically, minimum height 1/3
                Rectangle {
                    visible: Config.Responsive.compact
                    SplitView.preferredHeight: lobbyCenterSplit.height / 2
                    SplitView.minimumHeight: lobbyCenterSplit.height / 3
                    color: Config.Theme.colorPanel
                    radius: 5

                    PanelShadow { anchors.fill: parent; radius: parent.radius; color: parent.color }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 5
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            AppLabel {
                                text: qsTr("Lobby Chat")
                                font.bold: true
                                color: Config.StaticData.palette.secondary.col200
                                Layout.fillWidth: true
                            }

                            PlayerActionIcon {
                                visible: Lobby && Lobby.isCurrentPlayerAdmin
                                iconSize: 20
                                source: "qrc:/resources/campaign.svg"
                                baseColor: Config.StaticData.chartColor(2, true)
                                tooltipText: qsTr("Global notice (admin)")
                                onTriggered: globalNoticePopup.openWith()
                            }
                        }

                        SectionDivider {}

                        ChatBox {
                            id: lobbyChatBoxCompact
                            historyStore: Config.StaticData.lobbyChatHistory
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            chatSource: (typeof Lobby !== "undefined" && Lobby) ? Lobby : null
                            chatTranslator: (typeof Lobby !== "undefined" && Lobby) ? Lobby.chatTranslator : null
                            // The complete (unfiltered) player list for the
                            // Tab completion – so that players in
                            // (open) games are completed as well, which the
                            // player list filter may hide.
                            nickList: {
                                var _r = (typeof Lobby !== "undefined" && Lobby) ? Lobby.playerListRevision : 0
                                return (typeof Lobby !== "undefined" && Lobby) ? Lobby.playerNickList() : []
                            }
                            pickerInlineHeight: 140
                            onSendRequested: (text) => {
                                if (typeof Lobby !== "undefined" && Lobby)
                                    Lobby.sendChatMessage(text)
                            }
                        }
                    }
                }
                } // lobbyCenterSplit

                // Action buttons
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    AppLabel {
                        text: qsTr("Player: %1").arg(
                            Lobby && Lobby.myPlayerName !== "" ? Lobby.myPlayerName : "Guest")
                        font.bold: true
                        font.pixelSize: 14
                        color: Config.StaticData.palette.secondary.col100
                    }

                    Button {
                        id: createGameButton
                        text: qsTr("Create Game")
                        font.family: Config.StaticData.loadedFont.font.family
                        Layout.fillWidth: true
                        onClicked: mainStackView.push("LobbyCreateGamePage.qml")
                    }

                    Button {
                        text: (Lobby && Lobby.isInGame) ? qsTr("Leave Game") : qsTr("Join Game")
                        font.family: Config.StaticData.loadedFont.font.family
                        Layout.fillWidth: true
                        visible: !Config.Responsive.compact && ((Lobby && Lobby.isInGame) || lobbyPage.selectedGameJoinable)
                        enabled: (Lobby && Lobby.isInGame) || lobbyPage.selectedGameJoinable
                        onClicked: {
                            if (Lobby && Lobby.isInGame) {
                                Lobby.leaveGame()
                            } else if (lobbyPage.selectedGame && lobbyPage.selectedGameJoinable) {
                                if (lobbyPage.selectedGame.isPrivate) {
                                    joinPasswordPopup.pendingGameId = lobbyPage.selectedGame.gameId
                                    joinPasswordPopup.open()
                                } else {
                                    Lobby.joinGame(lobbyPage.selectedGame.gameId, "")
                                }
                            }
                        }
                    }
                }
            }

            // Wide: right panel — game info + chat, resizable vertically
            // (a minimum height of 1/3 each), so that the game info can be shrunk and the chat
            // enlarged (and the other way round).
            SplitView {
                id: lobbyRightSplit
                visible: !Config.Responsive.compact
                SplitView.preferredWidth: lobbyContentSplit.width / 4
                SplitView.minimumWidth: 200
                orientation: Qt.Vertical
                handle: ResizeHandle { horizontal: false }

                // Game Info
                Rectangle {
                    SplitView.preferredHeight: 200
                    SplitView.minimumHeight: lobbyRightSplit.height / 3
                    color: Config.Theme.colorPanel
                    radius: 5

                    PanelShadow { anchors.fill: parent; radius: parent.radius; color: parent.color }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 5

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            AppLabel {
                                text: qsTr("Game Info")
                                font.bold: true
                                font.pixelSize: 14
                                color: Config.StaticData.palette.secondary.col200
                                Layout.fillWidth: true
                            }

                            // Context actions for the selected game
                            PlayerActionIcon {
                                visible: lobbyPage.selectedGame !== null && Lobby && !Lobby.isMyPlayerGuest
                                source: "qrc:/resources/flag.svg"
                                baseColor: Config.StaticData.chartColor(6, true)
                                tooltipText: qsTr("Report inappropriate game name")
                                onTriggered: lobbyPage.requestReportGame()
                            }
                            PlayerActionIcon {
                                visible: lobbyPage.selectedGame !== null && Lobby && Lobby.isCurrentPlayerAdmin
                                source: "qrc:/resources/gavel.svg"
                                baseColor: Config.StaticData.chartColor(5, true)
                                tooltipText: qsTr("Close game (admin)")
                                onTriggered: lobbyPage.requestCloseGame()
                            }
                        }

                        SectionDivider {}

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Image {
                                visible: lobbyPage.selectedGame !== null
                                Layout.preferredWidth: 14
                                Layout.preferredHeight: 14
                                source: lobbyPage.gameTypeIconSource((lobbyPage.selectedGame && lobbyPage.selectedGame.gameType) || 1)
                                sourceSize: Qt.size(28, 28)
                                smooth: true
                                antialiasing: true
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Config.StaticData.palette.secondary.col300
                                }
                            }

                            AppLabel {
                                text: lobbyPage.selectedGame
                                      ? qsTr("Type: %1").arg(Lobby ? Lobby.gameTypeText(lobbyPage.selectedGame.gameType || 1) : "")
                                      : qsTr("Select a game to see details")
                                font.pixelSize: 12
                                color: Config.StaticData.palette.secondary.col300
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }

                        AppLabel {
                            visible: lobbyPage.selectedGame !== null
                            text: lobbyPage.selectedGame
                                  ? qsTr("SB: %1 | Start cash: %2")
                                    .arg(lobbyPage.selectedGame.firstSmallBlind || 10)
                                    .arg(lobbyPage.selectedGame.startMoney || 0)
                                  : ""
                            font.pixelSize: 12
                            color: Config.StaticData.palette.secondary.col300
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        AppLabel {
                            visible: lobbyPage.selectedGame !== null
                            text: qsTr("Players in game (%1)").arg(lobbyPage.selectedGamePlayers.length)
                            font.bold: true
                            font.pixelSize: 12
                            color: Config.StaticData.palette.secondary.col200
                        }

                        ListView {
                            visible: lobbyPage.selectedGame !== null
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            model: lobbyPage.selectedGamePlayers
                            spacing: 4

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool gameAdmin: !!modelData.isGameAdmin
                                width: ListView.view ? ListView.view.width : 0
                                height: 30
                                radius: 4
                                color: gameAdmin ? Config.Theme.colorGameAdminRow
                                                 : Config.Theme.colorPanelRow

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    spacing: 6

                                    Rectangle {
                                        Layout.preferredWidth: 20
                                        Layout.preferredHeight: 20
                                        radius: 10
                                        color: "transparent"
                                        clip: true

                                        Image {
                                            anchors.fill: parent
                                            visible: (modelData.avatarUrl || "").length > 0
                                            source: modelData.avatarUrl || ""
                                            fillMode: Image.PreserveAspectCrop
                                            smooth: true
                                        }

                                        SvgIcon {
                                            visible: !((modelData.avatarUrl || "").length > 0)
                                            anchors.fill: parent
                                            source: "../resources/pokerth.svg"
                                        }
                                    }

                                    Image {
                                        visible: (modelData.countryCode || "") !== ""
                                        source: (modelData.countryCode || "") !== ""
                                            ? "qrc:/resources/cflags/" + (modelData.countryCode || "").toLowerCase() + ".svg"
                                            : ""
                                        Layout.preferredWidth: 16
                                        Layout.preferredHeight: 12
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                    }

                                    AppText {
                                        text: modelData.playerName || ""
                                        font.pixelSize: 11
                                        color: Config.StaticData.palette.secondary.col200
                                        font.bold: false
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }

                                    // Highlight the table admin (host) – as in the widget client
                                    GameAdminBadge {
                                        visible: gameAdmin
                                        Layout.alignment: Qt.AlignVCenter
                                    }
                                }
                            }
                        }
                    }
                }

                // Lobby Chat
                Rectangle {
                    SplitView.fillHeight: true
                    SplitView.minimumHeight: lobbyRightSplit.height / 3
                    color: Config.Theme.colorPanel
                    radius: 5

                    PanelShadow { anchors.fill: parent; radius: parent.radius; color: parent.color }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 5
                        spacing: 5

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            AppLabel {
                                text: qsTr("Lobby Chat")
                                font.bold: true
                                color: Config.StaticData.palette.secondary.col200
                                Layout.fillWidth: true
                            }

                            PlayerActionIcon {
                                visible: Lobby && Lobby.isCurrentPlayerAdmin
                                iconSize: 20
                                source: "qrc:/resources/campaign.svg"
                                baseColor: Config.StaticData.chartColor(2, true)
                                tooltipText: qsTr("Global notice (admin)")
                                onTriggered: globalNoticePopup.openWith()
                            }
                        }

                        SectionDivider {}

                        ChatBox {
                            id: lobbyChatBoxWide
                            historyStore: Config.StaticData.lobbyChatHistory
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            chatSource: (typeof Lobby !== "undefined" && Lobby) ? Lobby : null
                            chatTranslator: (typeof Lobby !== "undefined" && Lobby) ? Lobby.chatTranslator : null
                            // The complete (unfiltered) player list for the
                            // Tab completion – so that players in
                            // (open) games are completed as well, which the
                            // player list filter may hide.
                            nickList: {
                                var _r = (typeof Lobby !== "undefined" && Lobby) ? Lobby.playerListRevision : 0
                                return (typeof Lobby !== "undefined" && Lobby) ? Lobby.playerNickList() : []
                            }
                            pickerInlineHeight: 150
                            onSendRequested: (text) => {
                                if (typeof Lobby !== "undefined" && Lobby)
                                    Lobby.sendChatMessage(text)
                            }
                        }
                    }
                }
            }
        }
    }

    // Accumulated HTML for the chat areas (avoids full-document reassignment)

    Connections {
        target: Lobby
        function onLobbyChatMentionDetected() {
            // TODO: play lobbychatnotify sound (requires SoundEffect + runtime path)
        }
    }


    // ── Preview / Demo sequence ────────────────────────────────────────────
    SequentialAnimation {
        id: previewSequence
        running: false

        // 1. Lobby sichtbar — kurz einatmen
        PauseAnimation { duration: 600 }

        // 2. Spielerliste einblenden (slide from left)
        ScriptAction { script: lobbyPage.showingPlayerList = true }
        PauseAnimation { duration: 1200 }

        // 3. close the player list
        ScriptAction { script: lobbyPage.showingPlayerList = false }
        PauseAnimation { duration: 700 }

        // 4. Erstes Spiel selektieren + Game-Info einblenden (slide from right)
        ScriptAction {
            script: {
                var game = (typeof Lobby !== "undefined" && Lobby
                            && Lobby.gameListModel
                            && Lobby.gameListModel.rowCount() > 0)
                    ? Lobby.gameListModel.get(0)
                    : ({ gameName: qsTr("My Online Game"), gameId: 1,
                         playerCount: 3, maxPlayers: 10 })
                lobbyPage.selectedGame = game
                lobbyPage.showingGameInfo  = true
            }
        }
        PauseAnimation { duration: 1500 }

        // 5. close the game info
        ScriptAction {
            script: {
                lobbyPage.showingGameInfo = false
                lobbyPage.selectedGame    = null
            }
        }
        PauseAnimation { duration: 500 }

        // 6. CUT — back to the previous page
        ScriptAction { script: StackView.view.pop() }
    }

    // ── Confirmation popups for the game context actions ─────────────────────
    ConfirmPopup {
        id: reportGamePopup
        onConfirmed: {
            if (Lobby && lobbyPage.selectedGame)
                Lobby.reportGameName(lobbyPage.selectedGame.gameId)
        }
    }

    ConfirmPopup {
        id: closeGamePopup
        onConfirmed: {
            if (Lobby && lobbyPage.selectedGame)
                Lobby.adminCloseGame(lobbyPage.selectedGame.gameId)
        }
    }

    // A server-wide announcement (server admins only; the server checks the rights)
    GlobalNoticePopup {
        id: globalNoticePopup
        onAccepted: (noticeText) => {
            if (Lobby)
                Lobby.adminSendGlobalNotice(noticeText)
        }
    }

    // At page level (not in the list delegate): the row can be destroyed while
    // scrolling or on a list update while the popup is open.
    ConfirmPopup {
        id: spectateGamePopup
        property int pendingGameId: 0
        onConfirmed: {
            if (Lobby && pendingGameId > 0)
                Lobby.spectateGame(pendingGameId)
        }
    }

    // The avatar is too large (see checkMyAvatar): offer to convert it and afterwards
    // say what became of it. The result comes via Qt.callLater,
    // so that the two modal popups do not fight over the focus.
    ConfirmPopup {
        id: myAvatarWarningPopup
        onConfirmed: Qt.callLater(function() {
            if (SettingsManager && SettingsManager.fixMyAvatar()) {
                myAvatarResultPopup.openWith(
                    qsTr("Avatar adjusted"),
                    qsTr("Your avatar has been scaled down. Other players will see it again after your next login."),
                    qsTr("OK"))
            } else {
                myAvatarResultPopup.openWith(
                    qsTr("Avatar not adjusted"),
                    qsTr("The image could not be converted. Please pick a different avatar in the settings."),
                    qsTr("OK"))
            }
        })
    }

    ConfirmPopup {
        id: myAvatarResultPopup
        showCancel: false
    }

    // ── Password popup for private games ─────────────────────────────────────
    Popup {
        id: joinPasswordPopup
        anchors.centerIn: parent
        modal: true
        padding: 20
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        // Without focus:true the initial focus from onOpened went nowhere and the
        // popup swallowed Escape without closing.
        focus: true

        property int pendingGameId: 0

        background: Rectangle {
            color: Config.Theme.colorBox
            border.color: Config.StaticData.palette.secondary.col400
            border.width: 1
            radius: 8
        }

        ColumnLayout {
            spacing: 12
            width: Math.min(lobbyPage.width * 0.85, 360)

            AppLabel {
                Layout.fillWidth: true
                text: qsTr("Private game")
                color: Config.StaticData.palette.secondary.col100
                font.pixelSize: 15
                font.bold: true
            }
            AppLabel {
                Layout.fillWidth: true
                text: qsTr("Please enter the password to join.")
                color: Config.StaticData.palette.secondary.col300
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }

            TextField {
                id: joinPasswordField
                Layout.fillWidth: true
                echoMode: TextInput.Password
                placeholderText: qsTr("Password …")
                font.family: Config.StaticData.loadedFont.font.family
                color: Config.StaticData.palette.secondary.col100
                background: Rectangle {
                    radius: 6
                    color: Config.StaticData.palette.secondary.col600
                    border.color: joinPasswordField.activeFocus
                        ? Config.Theme.withAlpha(Config.Theme.colorAccent, 0.85)
                        : Config.StaticData.palette.secondary.col400
                    border.width: 1
                    Behavior on border.color { ColorAnimation { duration: 140 } }
                }
                placeholderTextColor: Config.Theme.colorTextMuted
                Keys.onReturnPressed: joinPasswordPopup.doJoin()
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                CustomButton {
                    text: qsTr("Cancel")
                    Layout.fillWidth: true
                    onClicked: joinPasswordPopup.close()
                }
                CustomButton {
                    text: qsTr("Join")
                    Layout.fillWidth: true
                    onClicked: joinPasswordPopup.doJoin()
                }
            }
        }

        function doJoin() {
            Lobby.joinGame(pendingGameId, joinPasswordField.text)
            joinPasswordField.clear()
            close()
        }
        onOpened: {
            joinPasswordField.clear()
            joinPasswordField.forceActiveFocus()
        }
    }

    // ── Incoming game invitation (invite-only games) ───────────────────────
    // A yes/no popup analogous to the Qt widgets client. Closing without a choice
    // (Escape) = decline, so that the inviter gets an answer.
    Popup {
        id: inviteGamePopup
        // This popup appears unprompted (somebody invites) while the
        // user may just be typing. The initial focus is therefore on DECLINE – the same
        // effect as Escape; to join, press Tab once.
        focus: true
        anchors.centerIn: parent
        modal: true
        padding: 20
        closePolicy: Popup.CloseOnEscape

        property int inviteGameId: 0
        property string inviteGameName: ""
        property string inviteFromName: ""
        property bool answered: false

        background: Rectangle {
            color: Config.Theme.colorBox
            border.color: Config.StaticData.palette.secondary.col400
            border.width: 1
            radius: 8
        }

        ColumnLayout {
            spacing: 12
            width: Math.min(lobbyPage.width * 0.85, 360)

            AppLabel {
                Layout.fillWidth: true
                text: qsTr("Game invitation")
                color: Config.StaticData.palette.secondary.col100
                font.pixelSize: 15
                font.bold: true
            }
            AppLabel {
                Layout.fillWidth: true
                text: qsTr("You have been invited to the game <b>%1</b> by <b>%2</b>.<br>Would you like to join this game?")
                      .arg(lobbyPage.escapeHtml(inviteGamePopup.inviteGameName))
                      .arg(lobbyPage.escapeHtml(inviteGamePopup.inviteFromName))
                textFormat: Text.RichText
                color: Config.StaticData.palette.secondary.col200
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                CustomButton {
                    id: inviteDeclineButton
                    text: qsTr("Decline")
                    Layout.fillWidth: true
                    onClicked: inviteGamePopup.respond(false)
                }
                CustomButton {
                    text: qsTr("Join")
                    Layout.fillWidth: true
                    onClicked: inviteGamePopup.respond(true)
                }
            }
        }

        function respond(accepted) {
            // console.log("[INVITE QML] respond: accepted=" + accepted + " gameId=" + inviteGameId)
            answered = true
            if (accepted)
                Lobby.acceptGameInvitation(inviteGameId)
            else
                Lobby.rejectGameInvitation(inviteGameId, 0)   // 0 = DENY_GAME_INVITATION_NO
            close()
        }
        onOpened: {
            // console.log("[INVITE QML] popup opened: gameId=" + inviteGameId + " game=" + inviteGameName + " from=" + inviteFromName)
            inviteDeclineButton.forceActiveFocus()
        }
        onClosed: {
            // console.log("[INVITE QML] popup closed: answered=" + answered + " gameId=" + inviteGameId)
            // Closed without a choice (Escape) → decline, so that the server and
            // pending state are reset cleanly.
            if (!answered)
                Lobby.rejectGameInvitation(inviteGameId, 0)
        }
    }

    Connections {
        target: Lobby
        function onGameInvitationReceived(gameId, gameName, fromName) {
            // console.log("[INVITE QML] onGameInvitationReceived: gameId=" + gameId + " game=" + gameName + " from=" + fromName)
            // Fold in the slide-in panels, so that the popup is not covered
            // in compact mode and can be operated correctly.
            lobbyPage.showingPlayerList = false
            lobbyPage.showingGameInfo = false
            inviteGamePopup.inviteGameId = gameId
            inviteGamePopup.inviteGameName = gameName
            inviteGamePopup.inviteFromName = fromName
            inviteGamePopup.answered = false
            inviteGamePopup.open()
        }
    }

    // ── Rejoin after a connection loss ──────────────────────────────────────
    // At the login the server recognised a game session that is still running
    // (InitAck.rejoinGameId → Lobby.rejoinOfferGameId). A yes/no popup analogous
    // to the Qt widgets client (callRejoinPossibleDialog).
    Popup {
        id: rejoinGamePopup
        // It appears right after the login as a question to the user: the initial focus is on
        // the obvious answer (rejoin), Escape/no stays next to it.
        focus: true
        onOpened: rejoinButton.forceActiveFocus()
        anchors.centerIn: parent
        modal: true
        padding: 20
        closePolicy: Popup.CloseOnEscape

        property bool answered: false

        background: Rectangle {
            color: Config.Theme.colorBox
            border.color: Config.StaticData.palette.secondary.col400
            border.width: 1
            radius: 8
        }

        ColumnLayout {
            spacing: 12
            width: Math.min(lobbyPage.width * 0.85, 360)

            AppLabel {
                Layout.fillWidth: true
                text: qsTr("Rejoin possible")
                color: Config.StaticData.palette.secondary.col100
                font.pixelSize: 15
                font.bold: true
            }
            AppLabel {
                Layout.fillWidth: true
                text: qsTr("There is an existing session with a previous game.<br>Do you want to rejoin this game?")
                textFormat: Text.RichText
                color: Config.StaticData.palette.secondary.col200
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                CustomButton {
                    text: qsTr("No")
                    Layout.fillWidth: true
                    onClicked: rejoinGamePopup.respond(false)
                }
                CustomButton {
                    id: rejoinButton
                    text: qsTr("Rejoin")
                    Layout.fillWidth: true
                    onClicked: rejoinGamePopup.respond(true)
                }
            }
        }

        function respond(accepted) {
            answered = true
            if (accepted)
                Lobby.acceptRejoin()
            else
                Lobby.declineRejoin()
            close()
        }
        onClosed: {
            // Closed without a choice (Escape) → discard the offer, so that it
            // does not pop up again every time the page is opened.
            if (!answered)
                Lobby.declineRejoin()
        }
    }

    Connections {
        target: Lobby
        function onRejoinOfferChanged() {
            if (Lobby.rejoinOfferGameId !== 0) {
                lobbyPage.showingPlayerList = false
                lobbyPage.showingGameInfo = false
                rejoinGamePopup.answered = false
                rejoinGamePopup.open()
            }
        }
        // A network (LAN) game takes the player back without waiting for the
        // answer: the open question would lie above the table and block it.
        function onGameStarted() {
            rejoinGamePopup.close()
        }
    }

    Component.onCompleted: {
        // The rejoin offer arrives with the InitAck, before this page is
        // instantiated (the StackView loads asynchronously) → catch up on loading.
        if (Lobby.rejoinOfferGameId !== 0) {
            rejoinGamePopup.answered = false
            Qt.callLater(function() { rejoinGamePopup.open() })
        } else {
            // Only without a rejoin offer: two modal popups on top of each other could not
            // be operated. The warning stays until the lobby is entered the next
            // time, it is only "consumed" when it is shown.
            Qt.callLater(checkMyAvatar)
        }
        // console.log("LobbyPage loaded")
        // console.log("My player name:", Lobby.myPlayerName)
        // console.log("Player model count:", Lobby.playerListModel.rowCount())
        // console.log("Game model count:", Lobby.gameListModel.rowCount())
        // Restore the chat history that is already there (e.g. after returning
        // from a game).
        // Refresh the counter of the forum news when entering the lobby
        // (as in the web client); the TTL in the singleton slows the fetches down.
        Config.ForumNews.refresh(false)
    }

    // A destroyed popup emits no closed() - decline an unanswered invitation
    // here, otherwise the pending state in the LobbyHandler stays set and all
    // further invitations are auto-rejected with "busy".
    Component.onDestruction: {
        if (inviteGamePopup.inviteGameId !== 0 && inviteGamePopup.opened && !inviteGamePopup.answered) {
            inviteGamePopup.answered = true
            Lobby.rejectGameInvitation(inviteGamePopup.inviteGameId, 0)
        }
    }
}
