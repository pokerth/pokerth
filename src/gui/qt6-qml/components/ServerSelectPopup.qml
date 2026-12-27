import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "../config" as Config

// The server list names several servers (serverListDialogImpl of the widgets
// client): one button per server, a tap connects. Closing the popup without a
// choice cancels the connection.
Popup {
    id: root

    property var servers: []        // [{ serverId, name, country }]
    property bool answered: false
    signal serverSelected(int serverId)
    signal canceled()

    function openWith(list) {
        servers = list
        answered = false
        open()
    }
    // the connection failed meanwhile: nothing left to choose or to cancel
    function dismiss() {
        answered = true
        close()
    }

    parent: Overlay.overlay
    anchors.centerIn: parent
    modal: true
    padding: 20
    width: Math.min((parent ? parent.width : 360) * 0.85, 380)
    // Not on a press outside: that would cancel the connection by accident.
    closePolicy: Popup.CloseOnEscape
    // Without focus:true the popup gets no keyboard input (see ConfirmPopup).
    focus: true
    onOpened: {
        serverView.currentIndex = 0
        serverView.forceActiveFocus()
    }
    onClosed: if (!answered) { answered = true; canceled() }

    background: Rectangle {
        color: Config.Theme.colorBox
        border.color: Config.StaticData.palette.secondary.col400
        border.width: 1
        radius: 8
    }

    ColumnLayout {
        spacing: 12
        width: root.availableWidth

        AppLabel {
            Layout.fillWidth: true
            text: qsTr("Choose a server")
            color: Config.StaticData.palette.secondary.col100
            font.pixelSize: 15
            font.bold: true
            wrapMode: Text.WordWrap
        }

        ListView {
            id: serverView
            objectName: "serverSelectView"
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, (root.parent ? root.parent.height : 600) * 0.5)
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: true
            model: root.servers
            ScrollBar.vertical: ScrollBar {}
            delegate: CustomButton {
                required property int index
                required property var modelData
                objectName: "serverSelectButton" + index
                width: ListView.view.width
                focus: ListView.isCurrentItem
                text: modelData.name + (modelData.country !== "" ? " (" + modelData.country + ")" : "")
                onClicked: {
                    root.answered = true
                    root.close()
                    root.serverSelected(modelData.serverId)
                }
            }
        }

        CustomButton {
            objectName: "serverSelectCancel"
            Layout.fillWidth: true
            text: qsTr("Cancel")
            onClicked: root.close()
        }
    }
}
