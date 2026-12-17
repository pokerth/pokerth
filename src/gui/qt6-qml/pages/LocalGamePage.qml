import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Universal
import QtQuick.Layouts

import "../config" as Config
import "../components"

Rectangle {
    id: localGamePagePage
    objectName: "localGamePage"
    Layout.fillWidth: true
    Layout.fillHeight: true
    color: Config.StaticData.palette.secondary.col700

    // Default button of the page: Enter starts the game, no matter which field
    // has the focus. A focused button consumes Return itself and keeps
    // precedence (Enter on "cancel" therefore cancels).
    Keys.onReturnPressed: startGameButton.clicked()
    Keys.onEnterPressed: startGameButton.clicked()

    // Initial focus on the main action – as when opening a dialog. Qt.callLater,
    // because the focus would otherwise fizzle out during the stack animation.
    // Without a focus reason there is no focus frame; it appears on the first Tab.
    StackView.onActivated: Qt.callLater(startGameButton.forceActiveFocus)

    // Ace's Help (GuideOverlay): the fields a tour step outlines (label + control).
    function guideTarget(key) {
        switch (key) {
        case "players": return [numPlayersLabel, numPlayers]
        case "stack":   return [startCashLabel, startCash]
        case "blinds":  return blindsBox
        case "speed":   return [gameSpeedLabel, gameSpeed]
        case "actions": return startGameButton.parent
        }
        return null
    }

    // Returns a readable summary of the current blinds settings
    function blindsSummary() {
        if (!SettingsManager) return ""
        var fsb = SettingsManager.readConfigInt("FirstSmallBlind")
        var atHands = SettingsManager.readConfigInt("RaiseBlindsAtHands") !== 0
        var atMins  = SettingsManager.readConfigInt("RaiseBlindsAtMinutes") !== 0
        var alwaysDouble = SettingsManager.readConfigInt("AlwaysDoubleBlinds") !== 0
        var manual = SettingsManager.readConfigInt("ManualBlindsOrder") !== 0

        var raise = ""
        if (atHands) {
            var h = SettingsManager.readConfigInt("RaiseSmallBlindEveryHands")
            raise = qsTr("every %1 hands").arg(h)
        } else if (atMins) {
            var m = SettingsManager.readConfigInt("RaiseSmallBlindEveryMinutes")
            raise = qsTr("every %1 minutes").arg(m)
        }
        var mode = alwaysDouble ? qsTr("double") : (manual ? qsTr("manual") : "")
        return qsTr("Small blind: $%1  •  Raise %2  •  %3").arg(fsb).arg(raise).arg(mode)
    }

    Flickable {
        id: scroller
        anchors.fill: parent
        contentWidth: scroller.width
        contentHeight: scrollContent.height
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        ScrollBar.vertical: ScrollBar {
            // AlwaysOff instead of AsNeeded: AsNeeded shows the bar transiently on
            // every contentHeight change (a fade of several seconds) –
            // visible as a scrollbar flashing up briefly while the page builds,
            // although there is nothing to scroll.
            policy: scroller.contentHeight > scroller.height + 1
                    ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
        }

        Item {
            id: scrollContent
            width: scroller.width
            // Minimum height = viewport (so that the fillHeight spacers keep the
            // vertical centring), but grow as soon as the layout content needs
            // more room → then the Flickable scrolls.
            height: Math.max(scroller.height,
                             pageColumn.implicitHeight + Config.Theme.margin * 2)

    ColumnLayout {
        id: pageColumn
        anchors.fill: parent
        anchors.margins: Config.Theme.margin
        spacing: Config.Theme.spacing

        AppLabel {
            text: qsTr("Local Game")
            font.bold: true
            font.pixelSize: 16
            color: Config.StaticData.palette.secondary.col200
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Config.StaticData.palette.secondary.col500
        }

        Item { Layout.fillHeight: true }

        // Settings card (corresponds to the Qt widgets newGameDialog)
        GroupBox {
            Layout.fillWidth: true
            title: qsTr("Local game settings")

            GridLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                columns: 2
                columnSpacing: 12
                rowSpacing: 10

                // --- Number of players ---
                Label {
                    id: numPlayersLabel
                    text: qsTr("Number of players:")
                    color: Config.StaticData.palette.secondary.col200
                    Layout.fillWidth: true
                }
                CustomSpinBox {
                    id: numPlayers
                    from: 2
                    to: 10
                    value: SettingsManager ? SettingsManager.readConfigInt("NumberOfPlayers") : 10
                    onValueModified: {
                        if (SettingsManager) SettingsManager.writeConfigInt("NumberOfPlayers", value)
                    }
                }

                // --- Startkapital ---
                Label {
                    id: startCashLabel
                    text: qsTr("Start cash:")
                    color: Config.StaticData.palette.secondary.col200
                    Layout.fillWidth: true
                }
                CustomSpinBox {
                    id: startCash
                    from: 1000
                    to: 1000000
                    stepSize: 50
                    value: SettingsManager ? SettingsManager.readConfigInt("StartCash") : 5000
                    onValueModified: {
                        if (SettingsManager) SettingsManager.writeConfigInt("StartCash", value)
                    }
                }

                // --- Blinds ---
                GroupBox {
                    id: blindsBox
                    Layout.columnSpan: 2
                    Layout.fillWidth: true
                    title: qsTr("Blinds")

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 6

                        ButtonGroup { id: blindsChoiceGroup }

                        RadioButton {
                            id: useSavedBlinds
                            text: qsTr("Use saved blinds settings")
                            ButtonGroup.group: blindsChoiceGroup
                            checked: true
                        }

                        // Summary of the currently stored blinds
                        Label {
                            Layout.leftMargin: 28
                            text: localGamePagePage.blindsSummary()
                            color: Config.StaticData.palette.secondary.col400
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                            visible: useSavedBlinds.checked
                        }

                        RadioButton {
                            id: changeBlinds
                            text: qsTr("Change blinds settings …")
                            ButtonGroup.group: blindsChoiceGroup
                        }

                        // Inline blinds editor (only visible when "change" is selected)
                        GridLayout {
                            id: blindsEditor
                            readonly property bool narrow: localGamePagePage.width < 400
                            Layout.leftMargin: narrow ? 0 : 28
                            Layout.fillWidth: true
                            visible: changeBlinds.checked
                            columns: localGamePagePage.width < 560 ? 1 : 2
                            columnSpacing: 12
                            rowSpacing: 8

                            Label {
                                text: qsTr("First small blind:")
                                color: Config.StaticData.palette.secondary.col200
                                Layout.fillWidth: true
                            }
                            CustomSpinBox {
                                id: firstSmallBlind
                                from: 5
                                to: 20000
                                stepSize: 5
                                value: SettingsManager ? SettingsManager.readConfigInt("FirstSmallBlind") : 10
                                onValueModified: {
                                    if (SettingsManager) SettingsManager.writeConfigInt("FirstSmallBlind", value)
                                }
                            }

                            Label {
                                text: qsTr("Raise small blind:")
                                color: Config.StaticData.palette.secondary.col200
                                Layout.fillWidth: true
                            }

                            ColumnLayout {
                                spacing: 4

                                ButtonGroup { id: raiseAtGroup }

                                GridLayout {
                                    columns: blindsEditor.narrow ? 2 : 3
                                    RadioButton {
                                        Layout.columnSpan: blindsEditor.narrow ? 2 : 1
                                        id: raiseAtHands
                                        text: qsTr("every")
                                        ButtonGroup.group: raiseAtGroup
                                        checked: SettingsManager ? SettingsManager.readConfigInt("RaiseBlindsAtHands") !== 0 : true
                                        onCheckedChanged: {
                                            if (SettingsManager && checked) {
                                                SettingsManager.writeConfigInt("RaiseBlindsAtHands", 1)
                                                SettingsManager.writeConfigInt("RaiseBlindsAtMinutes", 0)
                                            }
                                        }
                                    }
                                    CustomSpinBox {
                                        from: 1; to: 100
                                        value: SettingsManager ? SettingsManager.readConfigInt("RaiseSmallBlindEveryHands") : 8
                                        enabled: raiseAtHands.checked
                                        onValueModified: {
                                            if (SettingsManager) SettingsManager.writeConfigInt("RaiseSmallBlindEveryHands", value)
                                        }
                                    }
                                    Label { text: qsTr("hands"); color: Config.StaticData.palette.secondary.col200; enabled: raiseAtHands.checked }
                                }

                                GridLayout {
                                    columns: blindsEditor.narrow ? 2 : 3
                                    RadioButton {
                                        Layout.columnSpan: blindsEditor.narrow ? 2 : 1
                                        id: raiseAtMinutes
                                        text: qsTr("every")
                                        ButtonGroup.group: raiseAtGroup
                                        checked: SettingsManager ? SettingsManager.readConfigInt("RaiseBlindsAtMinutes") !== 0 : false
                                        onCheckedChanged: {
                                            if (SettingsManager && checked) {
                                                SettingsManager.writeConfigInt("RaiseBlindsAtHands", 0)
                                                SettingsManager.writeConfigInt("RaiseBlindsAtMinutes", 1)
                                            }
                                        }
                                    }
                                    CustomSpinBox {
                                        from: 1; to: 60
                                        value: SettingsManager ? SettingsManager.readConfigInt("RaiseSmallBlindEveryMinutes") : 5
                                        enabled: raiseAtMinutes.checked
                                        onValueModified: {
                                            if (SettingsManager) SettingsManager.writeConfigInt("RaiseSmallBlindEveryMinutes", value)
                                        }
                                    }
                                    Label { text: qsTr("minutes"); color: Config.StaticData.palette.secondary.col200; enabled: raiseAtMinutes.checked }
                                }
                            }

                            Label {
                                text: qsTr("Raise mode:")
                                color: Config.StaticData.palette.secondary.col200
                                Layout.fillWidth: true
                            }

                            ColumnLayout {
                                spacing: 4
                                ButtonGroup { id: raiseModeGroup }

                                RadioButton {
                                    text: qsTr("Always double blinds")
                                    ButtonGroup.group: raiseModeGroup
                                    checked: SettingsManager ? SettingsManager.readConfigInt("AlwaysDoubleBlinds") !== 0 : true
                                    onCheckedChanged: {
                                        if (SettingsManager && checked) {
                                            SettingsManager.writeConfigInt("AlwaysDoubleBlinds", 1)
                                            SettingsManager.writeConfigInt("ManualBlindsOrder", 0)
                                        }
                                    }
                                }
                                RadioButton {
                                    text: qsTr("Manual blinds order")
                                    ButtonGroup.group: raiseModeGroup
                                    checked: SettingsManager ? SettingsManager.readConfigInt("ManualBlindsOrder") !== 0 : false
                                    onCheckedChanged: {
                                        if (SettingsManager && checked) {
                                            SettingsManager.writeConfigInt("AlwaysDoubleBlinds", 0)
                                            SettingsManager.writeConfigInt("ManualBlindsOrder", 1)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // --- Spielgeschwindigkeit ---
                Label {
                    id: gameSpeedLabel
                    text: qsTr("Game speed\n(1=slow, 11=fast):")
                    color: Config.StaticData.palette.secondary.col200
                    Layout.fillWidth: true
                }
                CustomSpinBox {
                    id: gameSpeed
                    from: 1
                    to: 11
                    value: SettingsManager ? SettingsManager.readConfigInt("GameSpeed") : 4
                    onValueModified: {
                        if (SettingsManager) SettingsManager.writeConfigInt("GameSpeed", value)
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }

        RowLayout {
            Layout.fillWidth: true
            spacing: Config.Theme.spacing

            CustomButton {
                text: qsTr("Cancel")
                Layout.fillWidth: true
                onClicked: mainStackView.pop()
            }

            CustomButton {
                id: startGameButton
                text: qsTr("Start game")
                Layout.fillWidth: true
                onClicked: {
                    // Double click protection: otherwise two GamePages end up in the stack.
                    if (mainStackView.currentItem
                            && mainStackView.currentItem.objectName === "gamePage")
                        return
                    GameTable.startLocalGame()
                    mainStackView.push("GamePage.qml")
                }
            }
        }

        Item { Layout.fillHeight: true }
    }
        }
    }
}
