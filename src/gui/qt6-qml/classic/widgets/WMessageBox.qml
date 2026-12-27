import QtQuick
import QtQuick.Controls.Fusion
import "qrc:/components/externallink.js" as ExtLink

// MyMessageBox / QMessageBox: icon, text, one Close button.
WDialog {
    id: mb
    property string text
    // QMessageBox::setInformativeText(): a second paragraph below the text
    property string informativeText: ""
    property url iconSource: ""     // QMessageBox takes it from the style (todo)
    property int iconSize: 32       // myMessageDialogImpl uses 64 px pictures
    // ["close"] (default), ["ok"], ["yes", "no"] (QMessageBox::question) or
    // [] (QMessageBox::NoButton)
    property var buttons: ["close"]
    readonly property bool question: buttons.indexOf("yes") >= 0
    readonly property bool okButton: buttons.indexOf("ok") >= 0
    // myMessageDialogImpl: a message with a MESSAGE_CONTENT id has the check box
    // "Do not show this message again." and asks wanted() before it opens. The
    // answers are shared with the widget client (IfInfoMessageShowList, "0,<id>").
    property int messageId: 0
    function wanted() {
        var l = SettingsManager.readConfigStringList("IfInfoMessageShowList")
        for (var i = 0; i < l.length; ++i) {
            var p = l[i].split(",")
            if (p[1] === String(messageId)) return p[0] !== "0"
        }
        return true
    }
    // writeConfig(): with every answer, also when the window is just closed
    onClosing: {
        if (messageId === 0 || !hideBox.checked) return
        var l = SettingsManager.readConfigStringList("IfInfoMessageShowList")
                    .filter(function(e) { return e.split(",")[1] !== String(messageId) })
        l.push("0," + messageId)
        ClassicMode.settings.writeStringList("IfInfoMessageShowList", l)
        SettingsManager.saveConfig()
    }
    onVisibleChanged: if (visible) hideBox.checked = false
    // the OK button of the timeout box is disabled once the countdown expired
    property bool buttonsEnabled: true
    // fixed size from the content (separate values: min/max bound to the
    // window's own width/height would loop)
    readonly property int boxWidth: Math.max(260, row.implicitWidth + 40)
    readonly property int boxHeight: row.implicitHeight + 70
    width: boxWidth; height: boxHeight
    minimumWidth: boxWidth; maximumWidth: boxWidth
    minimumHeight: boxHeight; maximumHeight: boxHeight

    // QMessageBox: Return presses the default button (the first one), unless
    // No has the focus
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: mb.active && mb.buttons.length > 0
        onActivated: {
            if (mb.question ? noButton.activeFocus : !mb.okButton) mb.reject()
            else if (mb.buttonsEnabled) mb.accept()
        }
    }

    // QMessageBox::warning / information: the icon of the application style
    function warning(title, text) { mb.title = title; mb.text = text; iconSource = "image://classicicon/warning"; open() }
    function information(title, text) { mb.title = title; mb.text = text; iconSource = "image://classicicon/information"; open() }

    Row {
        id: row
        x: 20; y: 20
        spacing: 12
        Image { visible: mb.iconSource != ""; source: mb.iconSource
                width: mb.iconSize; height: mb.iconSize; sourceSize.width: mb.iconSize; sourceSize.height: mb.iconSize }
        Column {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        // QMessageBox: Qt::AutoText (server notices carry <br> and links) and
        // word wrap once the text is wider than the box allows.
        WLabel {
            id: msgLabel
            text: mb.text
            textFormat: Text.AutoText
            wrapMode: Text.WordWrap
            width: Math.min(unwrapped.implicitWidth, 460)
            onLinkActivated: function(link) { ExtLink.open(link) }
            HoverHandler { cursorShape: msgLabel.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
            WLabel { id: unwrapped; visible: false; text: mb.text; textFormat: Text.AutoText; font: msgLabel.font }
        }
        WLabel {
            visible: mb.informativeText !== ""
            text: mb.informativeText
            textFormat: Text.AutoText
            wrapMode: Text.WordWrap
            width: Math.min(unwrappedInfo.implicitWidth, 460)
            WLabel { id: unwrappedInfo; visible: false; text: mb.informativeText; textFormat: Text.AutoText }
        }
        WCheckBox {
            id: hideBox
            visible: mb.messageId !== 0
            text: qsTranslate("myMessageDialog", "Do not show this message again.")
        }
        }
    }
    Row {
        visible: mb.question
        anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.margins: 11
        spacing: 6
        WPushButton { width: 80; height: 24; text: qsTranslate("QDialogButtonBox", "&Yes").replace("&", "")
                      enabled: mb.buttonsEnabled; onClicked: mb.accept() }
        WPushButton { id: noButton
                      width: 80; height: 24; text: qsTranslate("QDialogButtonBox", "&No").replace("&", "")
                      onClicked: mb.reject() }
    }
    WPushButton {
        visible: mb.buttons.indexOf("close") >= 0
        anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.margins: 11
        width: 80; height: 24
        text: qsTranslate("QDialogButtonBox", "Close")
        icon.source: "qrc:/gfx/dialog_close.png"
        onClicked: mb.reject()
    }
    WPushButton {
        visible: mb.okButton
        enabled: mb.buttonsEnabled
        anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.margins: 11
        width: 80; height: 24
        text: qsTranslate("QDialogButtonBox", "OK")
        icon.source: "qrc:/gfx/dialog_ok_apply.png"
        onClicked: mb.accept()
    }
}
