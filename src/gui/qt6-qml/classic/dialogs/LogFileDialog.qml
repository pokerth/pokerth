import QtQuick
import QtQuick.Controls.Fusion

import "../widgets"
import "../components"

// logfiledialog.ui / LogFileDialog: the SQLite logs of the log directory
// (the current one red), the games of the selected log, a preview, export,
// save as, delete and the upload for the web analysis. The work is done by
// the QML client's LogHandler (LogStore), a port of guiLog.
WDialog {
    id: dlg
    objectName: "LogFileDialog"
    title: qsTranslate("LogFileDialog", "Dialog")
    width: 618; height: 392

    function tr(s) { return qsTranslate("LogFileDialog", s) }

    FormLayout { id: formLayout; form: "LogFileDialog"; window: dlg }

    // refreshLogFileList(): newest name first, the current log red on white
    property var files: []
    function refreshList() {
        LogStore.refresh()
        var l = LogStore.logFiles.slice()
        l.sort(function(a, b) { return a.name < b.name ? 1 : a.name > b.name ? -1 : 0 })
        files = l
        treeWidget_logFiles.rows = l.map(function(f) {
            return f.current ? { cols: [f.name], bg: "red", fg: "white" } : { cols: [f.name] }
        })
        treeWidget_logFiles.currentRow = l.length > 0 ? 0 : -1
        showPreview(true)
    }
    function start() {
        formLayout.relayout()
        open()
        refreshList()
        treeWidget_logFiles.forceActiveFocus()
    }
    readonly property var selected: treeWidget_logFiles.currentRow >= 0 ? files[treeWidget_logFiles.currentRow] : null

    // showLogFilePreview(INIT_VIEW / SELECTED_VIEW)
    function showPreview(init) {
        if (init) {
            comboBox.model = selected ? LogStore.gameList(selected.path).map(function(g) { return String(g) }) : []
            comboBox.currentIndex = comboBox.count > 0 ? 0 : -1
        }
        textBrowser_logPreview.text = selected
                ? LogStore.previewHtml(selected.path, comboBox.currentIndex >= 0 ? parseInt(comboBox.currentText) : 0) : ""
    }

    // deleteLogFile(): all selected logs but the current one
    function deletable() {
        return treeWidget_logFiles.selectedRows.map(function(r) { return files[r] })
                                               .filter(function(f) { return !!f && !f.current })
                                               .map(function(f) { return f.path })
    }
    function deleteLog() {
        if (deletable().length > 0) confirmDelete.open()
    }

    WLabel { id: label; objectName: "label"; text: dlg.tr("Game:") }
    WComboBox {
        id: comboBox; objectName: "comboBox"
        onActivated: dlg.showPreview(false)
    }
    WTreeWidget {
        id: treeWidget_logFiles; objectName: "treeWidget_logFiles"
        headers: [dlg.tr("Log File")]
        sortIndicator: false
        extendedSelection: true
        onCurrentRowChanged: dlg.showPreview(true)
        onActivated: forceActiveFocus()     // the Delete key
        Keys.onDeletePressed: dlg.deleteLog()
    }
    WLabel { id: label_37; objectName: "label_37"; text: dlg.tr("Preview:") }
    WTextBrowser {
        id: textBrowser_logPreview; objectName: "textBrowser_logPreview"
        autoScroll: false
    }
    WPushButton {
        id: pushButton_exportLogHtml; objectName: "pushButton_exportLogHtml"
        text: dlg.tr("Export as HTML"); icon.source: "qrc:/gfx/text-html.png"
        onClicked: if (dlg.selected) LogStore.exportHtmlDialog(dlg.selected.path)
    }
    WPushButton {
        id: pushButton_exportLogTxt; objectName: "pushButton_exportLogTxt"
        text: dlg.tr("Export as txt"); icon.source: "qrc:/gfx/text-plain.png"
        onClicked: if (dlg.selected) LogStore.exportTxtDialog(dlg.selected.path)
    }
    WPushButton {
        id: pushButton_saveLogAs; objectName: "pushButton_saveLogAs"
        text: dlg.tr("Save as ..."); icon.source: "qrc:/gfx/filesave.png"
        onClicked: if (dlg.selected) LogStore.saveAsDialog(dlg.selected.path)
    }
    WPushButton {
        id: pushButton_deleteLog; objectName: "pushButton_deleteLog"
        text: dlg.tr("Delete"); icon.source: "qrc:/gfx/editdelete.png"
        onClicked: dlg.deleteLog()
    }
    WPushButton {
        id: pushButton_analyseLogfile; objectName: "pushButton_analyseLogfile"
        text: dlg.tr("Analyse Logfile ...")
        icon.source: "qrc:/gfx/view-statistics.png"
        icon.width: 32; icon.height: 32
        enabled: !LogStore.uploadInProgress
        onClicked: if (dlg.selected) LogStore.analyse(dlg.selected.path)
        // uploadInProgressAnimationStart(): the loader next to the button
        AnimatedImage {
            visible: LogStore.uploadInProgress
            playing: visible
            source: "qrc:/gfx/loader.gif"
            x: 8; anchors.verticalCenter: parent.verticalCenter
            width: 32; height: 32
        }
    }
    WLine { id: line; objectName: "line" }
    WDialogButtonBox {
        id: buttonBox; objectName: "buttonBox"
        rightAlign: true
        onAccepted: dlg.accept()
        onRejected: dlg.reject()
    }

    WMessageBox {
        id: confirmDelete
        title: qsTranslate("LogFileDialog", "PokerTH - Delete log files")
        text: qsTranslate("LogFileDialog", "Do you really want to delete the selected log files?")
        iconSource: "image://classicicon/warning"
        buttons: ["yes", "no"]
        onAccepted: {
            if (!LogStore.deleteFiles(dlg.deletable()))
                msg.warning(qsTranslate("LogFileDialog", "Remove log file"),
                            qsTranslate("LogFileDialog", "PokerTH cannot remove this log file, please verify that you have write access to this file!"))
            dlg.refreshList()
        }
    }
    WMessageBox { id: msg }
    Connections {
        target: LogStore
        function onAnalyseFailed(message) { msg.warning(qsTranslate("LogFileDialog", "Uploading log file"), message) }
    }
}
