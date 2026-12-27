import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Universal
import QtQuick.Layouts

import "../config" as Config
import "../components"

// "Create network game" – ported from the Qt widgets createNetworkGameDialog.
// Configures the game rules and starts an embedded local server
// (NetworkGame.createGame) that hosts the game and leads the host through the
// existing lobby/waiting room flow (ServerConnection.showLobby → LobbyPage →
// GameWaitPage).
Rectangle {
    id: networkGameCreatePage
    objectName: "networkGameCreatePage"
    Layout.fillWidth: true
    Layout.fillHeight: true
    color: Config.StaticData.palette.secondary.col700

    property bool connecting: false
    property string statusMessage: ""

    // Default button of the page: Enter creates the game, no matter where the focus is.
    // A focused button consumes Return itself and keeps precedence.
    // While the server starts, the waiting view lies on top – then not.
    Keys.onReturnPressed: if (!networkGameCreatePage.connecting) createGameButton.clicked()
    Keys.onEnterPressed: if (!networkGameCreatePage.connecting) createGameButton.clicked()

    // Initial focus on the main action (Qt.callLater: during the stack animation
    // the focus would otherwise not take).
    StackView.onActivated: Qt.callLater(createGameButton.forceActiveFocus)

    // Back step: while the server is starting, Escape/Android back cancels it
    // instead of leaving the page. Asked by navigateBackFromTopBar().
    function handleBack() {
        if (networkGameCreatePage.connecting) {
            cancelHostingButton.clicked()
            return true
        }
        return false
    }

    // Ace's Help (GuideOverlay): the rows a tour step outlines.
    function guideTarget(key) {
        switch (key) {
        case "players":  return maxPlayersSpinBox.parent
        case "stack":    return startCashSpinBox.parent
        case "blind":    return firstBlindSpinBox.parent
        case "interval": return raiseByHandsRadio.parent.parent
        case "double":   return doubleBlindsSwitch.parent
        case "timeout":  return timeoutSpinBox.parent
        case "delay":    return delaySpinBox.parent
        case "actions":  return createGameButton.parent
        }
        return null
    }

    function cfgInt(key, dflt) {
        if (typeof SettingsManager !== "undefined" && SettingsManager) {
            var v = SettingsManager.readConfigInt(key)
            if (v !== undefined && v !== null)
                return v
        }
        return dflt
    }

    Component.onCompleted: {
        maxPlayersSpinBox.value      = cfgInt("NetNumberOfPlayers", 10)
        startCashSpinBox.value       = cfgInt("NetStartCash", 3000)
        firstBlindSpinBox.value      = cfgInt("NetFirstSmallBlind", 10)
        raiseEveryHandsSpinBox.value = cfgInt("NetRaiseSmallBlindEveryHands", 8)
        raiseEveryMinutesSpinBox.value = cfgInt("NetRaiseSmallBlindEveryMinutes", 5)
        var byHands = cfgInt("NetRaiseBlindsAtHands", 1) === 1
        raiseByHandsRadio.checked = byHands
        raiseByMinutesRadio.checked = !byHands
        doubleBlindsSwitch.checked = cfgInt("NetAlwaysDoubleBlinds", 1) === 1
        timeoutSpinBox.value = cfgInt("NetTimeOutPlayerAction", 20)
        delaySpinBox.value   = cfgInt("NetDelayBetweenHands", 7)
    }

    // ── Backend signals: navigation into the lobby/waiting room flow ──────────
    Connections {
        target: (typeof ServerConnection !== "undefined") ? ServerConnection : null
        function onShowLobby() {
            mainStackView.replace(mainStackView.currentItem, "LobbyPage.qml")
        }
        function onConnectionFailed(errorMessage) {
            networkGameCreatePage.connecting = false
            networkGameCreatePage.statusMessage = errorMessage
        }
    }
    Connections {
        target: (typeof NetworkGame !== "undefined") ? NetworkGame : null
        function onHostingFailed(message) {
            networkGameCreatePage.connecting = false
            networkGameCreatePage.statusMessage = message
        }
    }

    function startHosting() {
        if (typeof NetworkGame === "undefined" || !NetworkGame) return
        networkGameCreatePage.statusMessage = ""
        networkGameCreatePage.connecting = true
        NetworkGame.createGame(
            maxPlayersSpinBox.value,
            startCashSpinBox.value,
            firstBlindSpinBox.value,
            raiseByHandsRadio.checked,
            raiseEveryHandsSpinBox.value,
            raiseEveryMinutesSpinBox.value,
            doubleBlindsSwitch.checked,
            timeoutSpinBox.value,
            delaySpinBox.value)
    }

    // ── Formular ──────────────────────────────────────────────────────────────
    ScrollView {
        id: scrollView
        anchors.fill: parent
        contentWidth: availableWidth
        clip: true
        visible: !networkGameCreatePage.connecting
        // AlwaysOff instead of the transient default: otherwise the scrollbar
        // flashes up for seconds while the page builds, although there is nothing to scroll.
        ScrollBar.vertical.policy: scrollView.contentHeight > scrollView.height + 1
                                   ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
        // The scrollbar lies as an overlay above the content and is not
        // included in availableWidth - without subtracting it, it cuts into
        // the text in a narrow window.
        readonly property real scrollBarSpace: ScrollBar.vertical.visible ? 12 : 0

        ColumnLayout {
            width: scrollView.availableWidth - scrollView.scrollBarSpace
            spacing: 0

            // Header
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 56
                color: Config.StaticData.palette.secondary.col600

                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    spacing: 10

                    CustomButton {
                        text: qsTr("← Back")
                        implicitWidth: 90
                        implicitHeight: 36
                        onClicked: mainStackView.pop()
                    }
                    AppLabel {
                        Layout.fillWidth: true
                        text: qsTr("Create Network Game")
                        color: Config.StaticData.palette.secondary.col100
                        font.pixelSize: 18
                        font.bold: true
                    }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Config.StaticData.palette.secondary.col500
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.topMargin: 12
                Layout.bottomMargin: 8
                spacing: 12

                // ── Spiel-Einstellungen ──────────────────────────────────────
                AppLabel {
                    text: qsTr("Game settings")
                    color: Config.StaticData.palette.secondary.col300
                    font.pixelSize: 13
                    font.bold: true
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    AppLabel {
                        text: qsTr("Max. players")
                        color: Config.StaticData.palette.secondary.col200
                        font.pixelSize: 12
                        Layout.preferredWidth: 150
                        verticalAlignment: Text.AlignVCenter
                    }
                    CustomSpinBox {
                        id: maxPlayersSpinBox
                        from: 2
                        to: 10
                        value: 10
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    AppLabel {
                        text: qsTr("Start cash")
                        color: Config.StaticData.palette.secondary.col200
                        font.pixelSize: 12
                        Layout.preferredWidth: 150
                        verticalAlignment: Text.AlignVCenter
                    }
                    CustomSpinBox {
                        id: startCashSpinBox
                        from: 1000
                        to: 1000000
                        stepSize: 50
                        value: 3000
                        textFromValue: function(val) { return "$ " + val }
                        valueFromText: function(text) { return parseInt(text.replace(/[^0-9]/g, "")) || 0 }
                    }
                }

                // ── Blind-Einstellungen ──────────────────────────────────────
                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Config.StaticData.palette.secondary.col500
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                }
                AppLabel {
                    text: qsTr("Blind settings")
                    color: Config.StaticData.palette.secondary.col300
                    font.pixelSize: 13
                    font.bold: true
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    AppLabel {
                        text: qsTr("First small blind")
                        color: Config.StaticData.palette.secondary.col200
                        font.pixelSize: 12
                        Layout.preferredWidth: 150
                        verticalAlignment: Text.AlignVCenter
                    }
                    CustomSpinBox {
                        id: firstBlindSpinBox
                        from: 5
                        to: 20000
                        value: 10
                        textFromValue: function(val) { return "$ " + val }
                        valueFromText: function(text) { return parseInt(text.replace(/[^0-9]/g, "")) || 0 }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    AppLabel {
                        text: qsTr("Blinds raise interval")
                        color: Config.StaticData.palette.secondary.col200
                        font.pixelSize: 12
                    }
                    RowLayout {
                        spacing: 8
                        Layout.preferredHeight: 36
                        RadioButton {
                            id: raiseByHandsRadio
                            checked: true
                            text: qsTr("Every")
                        }
                        CustomSpinBox {
                            id: raiseEveryHandsSpinBox
                            from: 1
                            to: 999
                            value: 8
                            enabled: raiseByHandsRadio.checked
                            implicitWidth: 110
                        }
                        AppLabel {
                            text: qsTr("hands")
                            color: raiseByHandsRadio.checked
                                ? Config.StaticData.palette.secondary.col200
                                : Config.StaticData.palette.secondary.col400
                            font.pixelSize: 12
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                    RowLayout {
                        spacing: 8
                        Layout.preferredHeight: 36
                        RadioButton {
                            id: raiseByMinutesRadio
                            checked: false
                            text: qsTr("Every")
                        }
                        CustomSpinBox {
                            id: raiseEveryMinutesSpinBox
                            from: 1
                            to: 60
                            value: 5
                            enabled: raiseByMinutesRadio.checked
                            implicitWidth: 110
                        }
                        AppLabel {
                            text: qsTr("minutes")
                            color: raiseByMinutesRadio.checked
                                ? Config.StaticData.palette.secondary.col200
                                : Config.StaticData.palette.secondary.col400
                            font.pixelSize: 12
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    AppLabel {
                        text: qsTr("Always double blinds")
                        color: Config.StaticData.palette.secondary.col200
                        font.pixelSize: 12
                        Layout.preferredWidth: 150
                        verticalAlignment: Text.AlignVCenter
                    }
                    Switch {
                        id: doubleBlindsSwitch
                        checked: true
                    }
                }

                // ── Zeitlimits ───────────────────────────────────────────────
                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Config.StaticData.palette.secondary.col500
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                }
                AppLabel {
                    text: qsTr("Time limits")
                    color: Config.StaticData.palette.secondary.col300
                    font.pixelSize: 13
                    font.bold: true
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    AppLabel {
                        text: qsTr("Player action time limit")
                        color: Config.StaticData.palette.secondary.col200
                        font.pixelSize: 12
                        Layout.preferredWidth: 150
                        verticalAlignment: Text.AlignVCenter
                    }
                    CustomSpinBox {
                        id: timeoutSpinBox
                        from: 5
                        to: 60
                        value: 20
                        textFromValue: function(val) { return val + " s" }
                        valueFromText: function(text) { return parseInt(text) || 0 }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    AppLabel {
                        text: qsTr("Delay between hands")
                        color: Config.StaticData.palette.secondary.col200
                        font.pixelSize: 12
                        Layout.preferredWidth: 150
                        verticalAlignment: Text.AlignVCenter
                    }
                    CustomSpinBox {
                        id: delaySpinBox
                        from: 5
                        to: 20
                        value: 7
                        textFromValue: function(val) { return val + " s" }
                        valueFromText: function(text) { return parseInt(text) || 0 }
                    }
                }

                AppLabel {
                    visible: networkGameCreatePage.statusMessage !== ""
                    text: networkGameCreatePage.statusMessage
                    color: "#ef4444"
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                    font.pixelSize: 12
                }

                // ── Aktionen ─────────────────────────────────────────────────
                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Config.StaticData.palette.secondary.col500
                    Layout.topMargin: 8
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 10
                    CustomButton {
                        text: qsTr("Cancel")
                        Layout.fillWidth: true
                        onClicked: mainStackView.pop()
                    }
                    CustomButton {
                        id: createGameButton
                        text: qsTr("Create Game")
                        Layout.fillWidth: true
                        onClicked: networkGameCreatePage.startHosting()
                    }
                }
            }
        }
    }

    // ── Verbindungsaufbau-Ansicht ─────────────────────────────────────────────
    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width * 0.8, 360)
        spacing: 20
        visible: networkGameCreatePage.connecting

        BusyIndicator {
            running: networkGameCreatePage.connecting
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 48
            implicitHeight: 48
        }
        AppLabel {
            text: qsTr("Starting server …")
            Layout.alignment: Qt.AlignHCenter
            color: Config.StaticData.palette.secondary.col200
            font.pixelSize: Config.Theme.fontSizeTitle
            font.bold: true
        }
        CustomButton {
            id: cancelHostingButton
            text: qsTr("Cancel")
            Layout.fillWidth: true
            onClicked: {
                if (typeof ServerConnection !== "undefined" && ServerConnection)
                    ServerConnection.cancelConnection()
                // the embedded server too, others could still join it
                if (typeof NetworkGame !== "undefined" && NetworkGame)
                    NetworkGame.stopHosting()
                networkGameCreatePage.connecting = false
            }
        }
    }
}
