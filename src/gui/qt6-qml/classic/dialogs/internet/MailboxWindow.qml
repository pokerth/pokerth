import QtQuick
import QtQuick.Window
import QtQuick.Controls.Fusion

import "../../widgets"
import "../../components"
import "../../components/classic.js" as C
import "qrc:/components/externallink.js" as ExtLink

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


    property string activePartner: ""
    readonly property int pmRevision: Lobby.privateMessagesRevision
    readonly property var partners: { pmRevision; Lobby.playerListRevision; return Lobby.privateConversationPartners() }
    readonly property var messages: { pmRevision; return activePartner !== "" ? Lobby.privateConversation(activePartner) : [] }
    readonly property int activePartnerId: { Lobby.playerListRevision; return activePartner !== "" ? Lobby.playerIdByName(activePartner) : 0 }
    readonly property bool partnerIsGuest: activePartnerId !== 0 && Lobby.isPlayerGuest(activePartnerId)
    readonly property string notice: { pmRevision; Lobby.playerListRevision; Lobby.gameListRevision
                                       return activePartner !== "" ? Lobby.privateMessageNotice(activePartner) : "" }
    readonly property int maxBytes: 128
    readonly property int usedBytes: {
        var s = input.text, b = 0
        for (var i = 0; i < s.length; ++i) {
            var c = s.charCodeAt(i)
            if (c < 0x80) b += 1
            else if (c < 0x800) b += 2
            else if (c >= 0xd800 && c <= 0xdbff) { b += 4; ++i }
            else b += 3
        }
        return b
    }
    readonly property bool canSend: activePartner !== "" && !Lobby.isMyPlayerGuest && !Lobby.atRunningTable
                                    && !partnerIsGuest && input.text.trim() !== "" && usedBytes <= maxBytes

    // An empty name: the conversation that was active last (or the newest).
    function openWith(playerName) {
        if (playerName && playerName !== "") {
            Lobby.ensurePrivateConversation(playerName)
            activePartner = playerName
        } else if (activePartner === "" || !hasPartner(activePartner)) {
            activePartner = partners.length > 0 ? partners[0].name : ""
        }
        markRead()
        show(); raise(); requestActivate()
        input.forceActiveFocus()
    }
    function hasPartner(n) {
        for (var i = 0; i < partners.length; ++i) if (partners[i].name === n) return true
        return false
    }
    function markRead() { if (activePartner !== "") Lobby.markPrivateConversationRead(activePartner) }
    function send() {
        if (!canSend) return
        Lobby.sendPrivateMessageToName(activePartner, input.text.trim())
        input.text = ""
    }
    onPartnersChanged: if (activePartner !== "" && !hasPartner(activePartner))
                           activePartner = partners.length > 0 ? partners[0].name : ""
    onActivePartnerChanged: markRead()
    Connections {
        target: Lobby
        enabled: mb.visible && mb.active
        function onPrivateMessagesChanged() { mb.markRead() }
    }
    onActiveChanged: if (active) markRead()

    function esc(s) { return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
    readonly property string historyHtml: {
        var out = []
        for (var i = 0; i < messages.length; ++i) {
            var m = messages[i]
            var who = m.fromMe ? Lobby.myPlayerName : activePartner
            out.push("<span style='color:#808080'>[" + esc(m.time) + "]</span> "
                     + "<b" + (m.fromMe ? " style='color:" + (palette.base.hslLightness < 0.5 ? "#8fb3ff" : "#0000c0") + "'" : "") + ">" + esc(who) + ":</b> "
                     + esc(m.text))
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
            return { cols: [p.unread > 0 ? p.name + " (" + p.unread + ")" : p.name],
                     icons: [p.playerId ? "qrc:/gfx/mail.png" : ""],
                     bold: p.unread > 0, italic: !p.playerId }
        })
        currentRow: { for (var i = 0; i < mb.partners.length; ++i) if (mb.partners[i].name === mb.activePartner) return i; return -1 }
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
              : mb.partnerIsGuest ? qsTranslate("ChatTools", "Guests cannot receive private messages.")
              : mb.notice
    }
    WLineEdit {
        id: input
        x: 188; y: mb.height - 9 - height; width: mb.width - 197 - sendButton.width - 6; height: 24
        enabled: mb.activePartner !== "" && !Lobby.isMyPlayerGuest
        onAccepted: mb.send()
        color: mb.usedBytes > mb.maxBytes ? "#c00000" : palette.text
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
        onAccepted: { var gone = mb.activePartner; mb.activePartner = ""; Lobby.deletePrivateConversation(gone) }
    }
}
