import QtQuick
import QtQuick.Window
import QtQuick.Controls.Fusion

import "../../widgets"
import "../../components"
import "../../components/classic.js" as C
import "qrc:/components" as Shared
import "qrc:/components/externallink.js" as ExtLink
import "qrc:/components/textutils.js" as TextUtils

// The private message inbox in the widget look: the conversations on the
// left (unread ones bold with the count), the history on the right, the
// input below. Same data as the modern inbox (LobbyHandler, kept on disk).
ApplicationWindow {
    id: mb
    PaletteSync { window: mb }
    objectName: "mailboxWindow"
    title: qsTranslate("PrivateMessageDialog", "Private messages")
    width: 600; height: 400
    minimumWidth: 420; minimumHeight: 260
    visible: false
    font.family: C.fontFamily
    font.pixelSize: C.fontPx
    color: palette.window

    // the conversations, shared with the modern inbox
    Shared.PrivateMessages {
        id: inbox
        shown: mb.visible && mb.active
        draft: input.text
    }
    property alias activePartner: inbox.activePartner
    readonly property alias partners: inbox.partners
    readonly property alias messages: inbox.messages
    readonly property alias activePartnerId: inbox.activePartnerId
    readonly property alias notice: inbox.partnerNotice
    readonly property alias usedBytes: inbox.usedBytes
    readonly property alias canSend: inbox.canSend

    // An empty name: the conversation that was active last (or the newest).
    function openWith(playerName) {
        inbox.select(playerName)
        show(); raise(); requestActivate()
        input.forceActiveFocus()
    }
    function send() {
        if (!canSend) return
        inbox.send(input.text)
        input.text = ""
    }

    readonly property string historyHtml: {
        var out = []
        for (var i = 0; i < messages.length; ++i) {
            var m = messages[i]
            var who = m.fromMe ? Lobby.myPlayerName : activePartner
            out.push("<span style='color:#808080'>[" + TextUtils.escapeHtml(m.time) + "]</span> "
                     + "<b" + (m.fromMe ? " style='color:" + (palette.base.hslLightness < 0.5 ? "#8fb3ff" : "#0000c0") + "'" : "") + ">" + TextUtils.escapeHtml(who) + ":</b> "
                     + TextUtils.escapeHtml(m.text))
        }
        return out.join("<br>")
    }

    WTreeWidget {
        id: partnerList
        x: 9; y: 9; width: 170; height: mb.height - 18 - deleteButton.height - 6
        headers: [qsTranslate("PrivateMessageDialog", "Conversations")]
        columnWidths: [168]
        sortIndicator: false
        rows: mb.partners.map(function(p) {
            return { cols: [inbox.label(p)],
                     icons: [p.playerId ? "qrc:/gfx/mail.png" : ""],
                     bold: p.unread > 0, italic: !p.playerId }
        })
        currentRow: inbox.partnerIndex
        onActivated: function(row) { if (mb.partners[row]) mb.activePartner = mb.partners[row].name }
    }
    WPushButton {
        id: deleteButton
        x: 9; y: mb.height - 9 - height; width: 170; height: 24
        enabled: mb.activePartner !== ""
        text: qsTranslate("PrivateMessageDialog", "Delete conversation")
        icon.source: "qrc:/gfx/list-remove.png"
        onClicked: confirm.open()
    }
    WLabel {
        id: header
        x: 188; y: 9; width: mb.width - 197; height: 20
        font.bold: true
        text: mb.activePartner !== "" ? qsTranslate("PrivateMessageDialog", "Conversation with %1").arg(mb.activePartner) : qsTranslate("PrivateMessageDialog", "No conversation selected")
    }
    WTextBrowser {
        id: history
        x: 188; y: 31; width: mb.width - 197
        height: mb.height - y - 9 - input.height - 6 - (noticeLabel.visible ? noticeLabel.height + 4 : 0)
        text: mb.historyHtml
        onLinkActivated: function(link) { ExtLink.open(link) }
    }
    WLabel {
        id: noticeLabel
        x: 188; y: input.y - height - 4; width: mb.width - 197
        visible: text !== ""
        wrapMode: Text.WordWrap
        font.italic: true
        text: Lobby.isMyPlayerGuest ? qsTranslate("gameLobbyDialogImpl", "Chat is only available to registered players.")
              : inbox.partnerIsGuest ? qsTranslate("ChatTools", "Guests cannot receive private messages.")
              : mb.notice
    }
    WLineEdit {
        id: input
        x: 188; y: mb.height - 9 - height; width: mb.width - 197 - sendButton.width - 6; height: 24
        enabled: mb.activePartner !== "" && !Lobby.isMyPlayerGuest
        onAccepted: mb.send()
        color: mb.usedBytes > inbox.maxBytes ? "#c00000" : palette.text
    }
    WPushButton {
        id: sendButton
        x: mb.width - 9 - width; y: input.y; width: 80; height: 24
        enabled: mb.canSend
        text: qsTranslate("PrivateMessageDialog", "Send")
        icon.source: "qrc:/gfx/mail.png"
        onClicked: mb.send()
    }
    WMessageBox { id: confirm
        title: qsTranslate("PrivateMessageDialog", "Delete conversation")
        text: qsTranslate("PrivateMessageDialog", "Delete the conversation with \"%1\"?").arg(mb.activePartner)
        buttons: ["yes", "no"]
        onAccepted: inbox.deleteConversation()
    }
}
