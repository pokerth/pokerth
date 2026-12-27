import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Universal
import QtQuick.Layouts

import "../config" as Config
import "blindslist.js" as BlindsList

// The manual blind order of the local and the network game settings
// (manualBlindsOrderDialog of the widget client): the list and what comes
// after it. Every change is stored at once.
GroupBox {
    id: editor

    // The config keys: "" = the local game, "Net" = the network game
    property string keyPrefix: ""
    // The blinds of the list start above it.
    property int firstSmallBlind: 0

    // The server accepts no more (NetPacketValidator).
    readonly property int maxBlinds: 30
    property var blinds: BlindsList.sorted(SettingsManager.readConfigIntList(keyPrefix + "ManualBlindsList"))
    property int selectedIndex: -1

    function setBlinds(list) {
        blinds = list
        // the entries have moved
        selectedIndex = -1
        SettingsManager.writeConfigIntList(keyPrefix + "ManualBlindsList", list)
    }
    function add(value) {
        if (blinds.length < maxBlinds && blinds.indexOf(value) === -1)
            setBlinds(BlindsList.added(blinds, value))
    }
    function removeAt(index) { setBlinds(BlindsList.without(blinds, index)) }

    // the translations of the local game page, where the editor comes from
    function tr(s) { return qsTranslate("LocalGameSettings", s) }

    title: tr("Manual Blind Order")

    // One of the three ways to go on after the list
    component AfterButton: RadioButton {
        property string key
        ButtonGroup.group: afterGroup
        checked: SettingsManager.readConfigInt(editor.keyPrefix + key) !== 0
        onCheckedChanged: {
            if (!checked) return
            var keys = ["AfterMBAlwaysDoubleBlinds", "AfterMBAlwaysRaiseAbout", "AfterMBStayAtLastBlind"]
            for (var i = 0; i < keys.length; ++i)
                SettingsManager.writeConfigInt(editor.keyPrefix + keys[i], keys[i] === key ? 1 : 0)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        // List of the configured blinds
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 120
            color: Config.Theme.colorBox
            border.color: Config.StaticData.palette.secondary.col500
            border.width: 1
            radius: 3
            clip: true

            ListView {
                anchors.fill: parent
                anchors.margins: 2
                model: editor.blinds
                clip: true

                delegate: ItemDelegate {
                    width: ListView.view.width
                    height: 28
                    // not currentIndex: a new model sets it to the first entry
                    highlighted: index === editor.selectedIndex
                    text: "$" + modelData
                    font.pixelSize: 13
                    onClicked: editor.selectedIndex = index
                }
            }
        }

        // Input + add/delete
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            CustomSpinBox {
                id: newBlindInput
                Layout.fillWidth: true
                from: editor.firstSmallBlind + 1
                to: 20000
                value: editor.firstSmallBlind + 5
                stepSize: 5
                editable: true
            }

            Button {
                objectName: "addBlindButton"
                // also on macOS: a typed value counts when its box loses the focus
                focusPolicy: Qt.StrongFocus
                text: editor.tr("Add")
                enabled: editor.blinds.length < editor.maxBlinds
                onClicked: editor.add(newBlindInput.value)
            }

            Button {
                objectName: "deleteBlindButton"
                text: editor.tr("Delete")
                enabled: editor.selectedIndex >= 0
                onClicked: editor.removeAt(editor.selectedIndex)
            }
        }
        Label {
            visible: editor.blinds.length >= editor.maxBlinds
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: qsTranslate("manualBlindsOrderDialogImpl", "You cannot set more than 30 manual blinds.")
            color: Config.StaticData.palette.secondary.col200
        }

        GroupBox {
            Layout.fillWidth: true
            title: editor.tr("After that:")

            ColumnLayout {
                anchors.fill: parent
                spacing: 4

                ButtonGroup { id: afterGroup }

                AfterButton {
                    key: "AfterMBAlwaysDoubleBlinds"
                    text: editor.tr("Always Double Blinds")
                }
                RowLayout {
                    spacing: 6
                    AfterButton {
                        id: afterRaise
                        key: "AfterMBAlwaysRaiseAbout"
                        text: editor.tr("Always raise by:")
                    }
                    CustomSpinBox {
                        from: 0
                        to: 20000
                        stepSize: 5
                        editable: true
                        value: SettingsManager.readConfigInt(editor.keyPrefix + "AfterMBAlwaysRaiseValue")
                        enabled: afterRaise.checked
                        onValueModified: SettingsManager.writeConfigInt(editor.keyPrefix + "AfterMBAlwaysRaiseValue", value)
                    }
                    Label {
                        text: "$"
                        color: Config.StaticData.palette.secondary.col200
                        enabled: afterRaise.checked
                    }
                }
                AfterButton {
                    key: "AfterMBStayAtLastBlind"
                    text: editor.tr("Keep last blind")
                }
            }
        }
    }
}
