import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import "../../components"

// serverlistdialog.ui / serverListDialogImpl: the server list names several
// servers, the connection waits for the choice. Closing it any other way
// cancels the connection.
WDialog {
    id: dlg
    objectName: "ServerListDialog"
    title: qsTranslate("ServerListDialog", "Server List")
    width: 289; height: 241

    FormLayout { id: formLayout; form: "ServerListDialog"; window: dlg }

    signal serverSelected(int serverId)
    property bool answered: false
    property var servers: []
    function start(list) {
        answered = false
        servers = list
        treeWidget_serverList.rows = list.map(function(s) { return { cols: [s.name, s.country] } })
        treeWidget_serverList.currentRow = list.length > 0 ? 0 : -1
        formLayout.relayout()
        open()
    }
    // connectToServer()
    function connectToSelected() {
        var s = servers[treeWidget_serverList.currentRow]
        if (!s) return
        answered = true
        accept()
        serverSelected(s.serverId)
    }
    // the connection failed meanwhile
    function dismiss() { answered = true; close() }
    // the X of the window: QDialog::reject()
    onRejected: answered = true
    onVisibleChanged: if (!visible) Qt.callLater(function() { if (!dlg.answered) dlg.rejected() })
    Shortcut { sequences: ["Return", "Enter"]; enabled: dlg.active; onActivated: dlg.connectToSelected() }

    WTreeWidget {
        id: treeWidget_serverList; objectName: "treeWidget_serverList"
        headers: [qsTranslate("ServerListDialog", "Server Name"), qsTranslate("ServerListDialog", "Country/Region")]
        sortIndicator: false
        resizeToContents: true
        onDoubleClicked: dlg.connectToSelected()
    }
    WDialogButtonBox {
        id: buttonBox; objectName: "buttonBox"
        leftPadding: Math.max(0, (width - buttonsWidth) / 2)     // centerButtons
        onAccepted: dlg.connectToSelected()
        onRejected: dlg.reject()
    }
}
