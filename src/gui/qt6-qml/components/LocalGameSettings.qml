import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Universal
import QtQuick.Layouts

import "../config" as Config

Rectangle {
    id: localGameSettings
    Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
    color: "transparent"

    ColumnLayout {
        id: localGameSettingsContent
        anchors.fill: parent

        SettingsHeader { title: qsTr("Local Game"); topGap: 4 }

        ScrollView {
            id: localScrollView
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            Layout.leftMargin: 12
            clip: true
            contentWidth: availableWidth
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

            ColumnLayout {
                width: parent.width - 12
                spacing: 12

                // Players & starting money
                GroupBox {
                    Layout.fillWidth: true
                    title: qsTr("Players & Starting Capital")

                    GridLayout {
                        anchors.fill: parent
                        columns: 2
                        columnSpacing: 12
                        rowSpacing: 8

                        Label {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: qsTr("Number of Players:")
                            color: Config.StaticData.palette.secondary.col200
                        }

                        CustomSpinBox {
                            id: numberOfPlayers
                            from: 2
                            to: 10
                            value: SettingsManager ? SettingsManager.readConfigInt("NumberOfPlayers") : 10
                            onValueModified: {
                                if (SettingsManager) SettingsManager.writeConfigInt("NumberOfPlayers", value)
                            }
                        }

                        Label {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: qsTr("Starting Capital:")
                            color: Config.StaticData.palette.secondary.col200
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

                        Label {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: qsTr("First Small Blind:")
                            color: Config.StaticData.palette.secondary.col200
                        }

                        CustomSpinBox {
                            id: firstSmallBlindBox
                            from: 5
                            to: 20000
                            stepSize: 5
                            value: SettingsManager ? SettingsManager.readConfigInt("FirstSmallBlind") : 10
                            onValueModified: {
                                if (SettingsManager) SettingsManager.writeConfigInt("FirstSmallBlind", value)
                            }
                        }
                    }
                }

                // Raise blinds
                GroupBox {
                    Layout.fillWidth: true
                    title: qsTr("Increase Blinds")

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 8

                        ButtonGroup {
                            id: raiseBlindsGroup
                        }

                        RadioButton {
                            id: raiseBlindsAtHands
                            text: qsTr("Increase Blinds after Number of Hands")
                            checked: SettingsManager ? SettingsManager.readConfigInt("RaiseBlindsAtHands") !== 0 : true
                            ButtonGroup.group: raiseBlindsGroup
                            onCheckedChanged: {
                                if (SettingsManager && checked) {
                                    SettingsManager.writeConfigInt("RaiseBlindsAtHands", 1)
                                    SettingsManager.writeConfigInt("RaiseBlindsAtMinutes", 0)
                                }
                            }
                        }

                        RowLayout {
                            Layout.leftMargin: 30

                            Label {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: qsTr("Increase Small Blind every:")
                                color: Config.StaticData.palette.secondary.col200
                                enabled: raiseBlindsAtHands.checked
                            }

                            CustomSpinBox {
                                id: raiseSmallBlindEveryHands
                                from: 1
                                to: 100
                                value: SettingsManager ? SettingsManager.readConfigInt("RaiseSmallBlindEveryHands") : 8
                                enabled: raiseBlindsAtHands.checked
                                onValueModified: {
                                    if (SettingsManager) SettingsManager.writeConfigInt("RaiseSmallBlindEveryHands", value)
                                }
                            }

                            Label {
                                text: qsTr("Hands")
                                color: Config.StaticData.palette.secondary.col200
                                enabled: raiseBlindsAtHands.checked
                            }
                        }

                        RadioButton {
                            id: raiseBlindsAtMinutes
                            text: qsTr("Increase Blinds Time-Based")
                            checked: SettingsManager ? SettingsManager.readConfigInt("RaiseBlindsAtMinutes") !== 0 : false
                            ButtonGroup.group: raiseBlindsGroup
                            onCheckedChanged: {
                                if (SettingsManager && checked) {
                                    SettingsManager.writeConfigInt("RaiseBlindsAtHands", 0)
                                    SettingsManager.writeConfigInt("RaiseBlindsAtMinutes", 1)
                                }
                            }
                        }

                        RowLayout {
                            Layout.leftMargin: 30

                            Label {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: qsTr("Increase Small Blind every:")
                                color: Config.StaticData.palette.secondary.col200
                                enabled: raiseBlindsAtMinutes.checked
                            }

                            CustomSpinBox {
                                id: raiseSmallBlindEveryMinutes
                                from: 1
                                to: 60
                                value: SettingsManager ? SettingsManager.readConfigInt("RaiseSmallBlindEveryMinutes") : 5
                                enabled: raiseBlindsAtMinutes.checked
                                onValueModified: {
                                    if (SettingsManager) SettingsManager.writeConfigInt("RaiseSmallBlindEveryMinutes", value)
                                }
                            }

                            Label {
                                text: qsTr("Minutes")
                                color: Config.StaticData.palette.secondary.col200
                                enabled: raiseBlindsAtMinutes.checked
                            }
                        }
                    }
                }

                // Blind raise order
                GroupBox {
                    Layout.fillWidth: true
                    title: qsTr("Blind Raise Order")

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 8

                        ButtonGroup {
                            id: blindsOrderGroup
                        }

                        RadioButton {
                            id: alwaysDoubleBlinds
                            text: qsTr("Always Double Blinds")
                            checked: SettingsManager ? SettingsManager.readConfigInt("AlwaysDoubleBlinds") !== 0 : true
                            ButtonGroup.group: blindsOrderGroup
                            onCheckedChanged: {
                                if (SettingsManager && checked) {
                                    SettingsManager.writeConfigInt("AlwaysDoubleBlinds", 1)
                                    SettingsManager.writeConfigInt("ManualBlindsOrder", 0)
                                }
                            }
                        }

                        RadioButton {
                            id: manualBlindsOrder
                            text: qsTr("Manual Blind Order")
                            checked: SettingsManager ? SettingsManager.readConfigInt("ManualBlindsOrder") !== 0 : false
                            ButtonGroup.group: blindsOrderGroup
                            onCheckedChanged: {
                                if (SettingsManager && checked) {
                                    SettingsManager.writeConfigInt("AlwaysDoubleBlinds", 0)
                                    SettingsManager.writeConfigInt("ManualBlindsOrder", 1)
                                }
                            }
                        }

                        ManualBlindsEditor {
                            Layout.fillWidth: true
                            enabled: manualBlindsOrder.checked
                            firstSmallBlind: firstSmallBlindBox.value
                        }
                    }
                }

                // Spielgeschwindigkeit
                GroupBox {
                    Layout.fillWidth: true
                    title: qsTr("Game Speed")

                    GridLayout {
                        anchors.fill: parent
                        columns: 2
                        columnSpacing: 12
                        rowSpacing: 8

                        Label {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: qsTr("Game Speed\n(1=slow, 11=fast):")
                            color: Config.StaticData.palette.secondary.col200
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

                        ConfigCheckBox {
                            Layout.columnSpan: 2
                            text: qsTr("Pause Between Hands")
                            configKey: "PauseBetweenHands"
                            defaultChecked: false
                        }

                        ConfigCheckBox {
                            Layout.columnSpan: 2
                            text: qsTr("Show Game Settings Dialog for New Game")
                            configKey: "ShowGameSettingsDialogOnNewGame"
                        }
                    }
                }

                // Computerspieler
                GroupBox {
                    Layout.fillWidth: true
                    title: qsTr("Computer players")

                    GridLayout {
                        anchors.fill: parent
                        columns: 2
                        columnSpacing: 12
                        rowSpacing: 8

                        Label {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: qsTr("Playing strength:")
                            color: Config.StaticData.palette.secondary.col200
                        }

                        ComboBox {
                            id: botStrengthSelector
                            // Index 0 = klassische Engine (Config 0),
                            // Index 1 = EV-basierte Engine 4 (Config 4)
                            model: [qsTr("Classic"), qsTr("Strong")]
                            currentIndex: 1   // matches the default value of the configuration
                            Component.onCompleted: {
                                if (SettingsManager)
                                    currentIndex = (SettingsManager.readConfigInt("EngineVersion") >= 4) ? 1 : 0
                            }
                            onActivated: {
                                if (SettingsManager)
                                    SettingsManager.writeConfigInt("EngineVersion", currentIndex === 1 ? 4 : 0)
                            }
                        }

                        Label {
                            Layout.columnSpan: 2
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: qsTr("Applies to local games. In network games the server decides how strong its computer players are.")
                            font.pixelSize: 12
                            color: Config.StaticData.palette.secondary.col300
                        }
                    }
                }

                Item {
                    Layout.fillHeight: true
                }
            }
        }
    }
}
