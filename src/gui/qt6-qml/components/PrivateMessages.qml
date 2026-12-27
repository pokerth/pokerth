import QtQuick
import "textutils.js" as TextUtils

// The inbox for private messages, without a view: the conversations, the
// selected one and whether something can be sent to it. The modern
// PrivateMessageDialog and the classic MailboxWindow show it. The messages
// themselves are kept by the LobbyHandler (on disk).
QtObject {
    id: inbox

    // The inbox is on the screen: a new message in the open conversation then
    // counts as read (the counter only counts what one does NOT see).
    property bool shown: false
    // The text typed so far.
    property string draft: ""
    // The selected conversation (player name).
    property string activePartner: ""

    readonly property int _pm: Lobby.privateMessagesRevision
    readonly property int _players: Lobby.playerListRevision

    readonly property var partners: { _pm; _players; return Lobby.privateConversationPartners() }
    readonly property var messages: { _pm; return activePartner !== "" ? Lobby.privateConversation(activePartner) : [] }
    readonly property int partnerIndex: { partners; return indexOf(activePartner) }
    // 0 = the partner is currently not in the lobby; the server delivers the
    // message at the next login.
    readonly property int activePartnerId: { _pm; _players; return activePartner !== "" ? Lobby.playerIdByName(activePartner) : 0 }
    readonly property bool guestMode: Lobby.isMyPlayerGuest
    // Guests cannot chat at all on the server side and therefore receive no
    // private messages either – an existing conversation stays readable, but dead.
    readonly property bool partnerIsGuest: activePartnerId !== 0 && Lobby.isPlayerGuest(activePartnerId)
    // At a running table private messages are deliberately blocked (collusion);
    // the server does not deliver them there anyway.
    readonly property bool atTable: Lobby.atRunningTable
    // The partner sits at a running table or is offline: the server holds the
    // messages back until the game is over or the next login. Empty otherwise.
    readonly property string partnerNotice: {
        _pm; _players; Lobby.gameListRevision
        return activePartner !== "" ? Lobby.privateMessageNotice(activePartner) : ""
    }

    readonly property int maxBytes: 128     // the server limits in bytes
    readonly property int usedBytes: TextUtils.utf8Length(draft)
    readonly property bool canSend: activePartner !== "" && !guestMode && !atTable && !partnerIsGuest
                                    && draft.trim() !== "" && usedBytes <= maxBytes

    // "Name (3)" with unread messages
    function label(partner) { return partner.unread > 0 ? partner.name + " (" + partner.unread + ")" : partner.name }

    function indexOf(name) {
        for (var i = 0; i < partners.length; ++i)
            if (partners[i].name === name) return i
        return -1
    }
    function selectFirst() { activePartner = partners.length > 0 ? partners[0].name : "" }
    // An empty name: the conversation that was active last (or the newest).
    function select(playerName) {
        if (playerName) {
            Lobby.ensurePrivateConversation(playerName)
            activePartner = playerName
        } else if (indexOf(activePartner) < 0) {
            selectFirst()
        }
        markRead()
    }
    function markRead() { if (activePartner !== "") Lobby.markPrivateConversationRead(activePartner) }
    function send(text) { Lobby.sendPrivateMessageToName(activePartner, text.trim()) }
    // the next conversation is then selected in onPartnersChanged
    function deleteConversation() { Lobby.deletePrivateConversation(activePartner) }

    onShownChanged: if (shown) markRead()
    onActivePartnerChanged: markRead()
    // The inbox belongs to the account one is logged in with: if somebody else
    // logs in, the conversations of the previous one disappear – one that is
    // still selected must not stay then.
    onPartnersChanged: if (activePartner !== "" && indexOf(activePartner) < 0) selectFirst()

    property Connections _lobby: Connections {
        target: Lobby
        enabled: inbox.shown
        function onPrivateMessagesChanged() { inbox.markRead() }
    }
}
