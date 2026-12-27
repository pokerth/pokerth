import QtQuick
import QtQuick.Controls.Fusion
import "classic.js" as C
import "qrc:/components" as Shared
import "qrc:/components/externallink.js" as ExtLink

// A player seat of the widget table (groupBox0..9 in gametable.ui) with the
// geometry of the widget client: seats 0-2, 8, 9 are bottom seats (name at
// the bottom), 3-7 top seats (name at the top).
Item {
    id: seat
    property int seatId: 0
    property var player: ({})          // GameTable.players[seatId]
    property bool activeSeat: false     // player to act → playerSeat*Active
    property int activePlayerCount: 0
    property bool showBlindButtons: true
    property url flipside
    property int gameSpeed: 4            // guiGameSpeed
    property bool nameHidden: false      // pot distribution: the winner's name blinks
    property bool winner: false          // main pot winner: getActionPic(7)
    property bool flipAnimation: true    // ShowFlipCardsAnimation
    property bool fadeAnimation: true    // ShowFadeOutCardsAnimation
    property bool antiPeek: false        // AntiPeekMode
    property bool peek: false
    property bool netMode: false         // a network game (ping state light)

    // MyAvatarLabel::contextMenuEvent(): the table opens the menu
    signal avatarMenuRequested(var actions, real x, real y)
    // MyAvatarLabel::startChangePlayerTip(): click on the "i"
    signal noteEditRequested(string playerName)
    // right click on the nick link: the table opens the menu (copy link)
    signal nickMenuRequested(string link, real x, real y)

    // what may be done with this player (shared with the modern layout)
    readonly property var actions: Shared.PlayerSeatActions {
        seatData: seat.present ? seat.player : null
        seatIndex: seat.seatId
    }
    function cfg(k) { SettingsManager.configRevision; return SettingsManager.readConfigInt(k) }

    readonly property bool isBottom: seatId <= 2 || seatId >= 8
    readonly property var st: ClassicStyle.table
    readonly property bool present: player && player.name !== undefined && player.name !== ""
    readonly property bool playerActive: present && !!player.active
    // getCurrentSeatState(): SEAT_STAYONTABLE (knocked out, still seated) and
    // SEAT_AUTOFOLD (connection lost) draw the avatar at 40 % and the nick
    // with alpha 80 (MyAvatarLabel / MyNameLabel "transparent")
    readonly property bool faded: present && (!playerActive || !!player.offline)
    readonly property int rawAction: present ? (player.rawAction || 0) : 0

    width: 190
    height: 142

    // geometry relative to the group box (dumped from the widget table);
    // the action picture over the middle of the cards, at their bottom only
    // for decks with big indexes (checkActionLabelPosition())
    readonly property var g: isBottom ? {
        avatar: [13, 79], name: [70, 117], set: [70, 10], cash: [70, 104], cashH: seatId === 0 ? 12 : 14,
        button: [18, 16], cards: [86, 26], timeout: [12, seatId === 0 ? 64 : 57], stars: seatId === 0 ? 67 : 65,
        tip: [70, 79], status: [67, ClassicStyle.bigIndexesActionBottom ? 67 : 43]
    } : {
        avatar: [13, 13], name: [70, 11], set: [70, 119], cash: [70, 25], cashH: 14,
        button: [18, 88], cards: [86, 39], timeout: [12, 75], stars: 62,
        tip: [70, 50], status: [67, ClassicStyle.bigIndexesActionBottom ? 80 : 56]
    }

    Image {
        source: isBottom ? (activeSeat ? st.PlayerBottomSeatActive : st.PlayerBottomSeatInactive)
                       : (activeSeat ? st.PlayerTopSeatActive : st.PlayerTopSeatInactive)
    }

    // label_Timeout<n> (gameTableImpl::startTimeoutAnimation / stopTimeoutAnimation)
    TimeoutBar {
        x: g.timeout[0]; y: g.timeout[1]
        z: 1
        running: GameTable.timeoutSeatId === seat.seatId
        seconds: GameTable.timeoutSec
    }

    // dealer / blind puck (gameTableImpl::refreshButton)
    Image {
        x: g.button[0]; y: g.button[1]; width: 40; height: 42
        fillMode: Image.Pad
        horizontalAlignment: Image.AlignLeft
        source: {
            if (!seat.playerActive) return ""
            var b = player.button || 0
            if (seat.activePlayerCount > 2) {
                if (b === 1) return st.DealerPuck || ""
                if (b === 2) return seat.showBlindButtons ? (st.SmallBlindPuck || "") : ""
                if (b === 3) return seat.showBlindButtons ? (st.BigBlindPuck || "") : ""
            } else {
                if (b === 2) return st.DealerPuck || ""
                if (b === 3) return seat.showBlindButtons ? (st.BigBlindPuck || "") : ""
            }
            return ""
        }
    }

    // avatar (MyAvatarLabel): own picture or the default avatar of the style;
    // not drawn for ignored players unless DontHideAvatarsOfIgnored
    Item {
        id: avatarBox
        x: g.avatar[0]; y: g.avatar[1]; width: 50; height: 50
        visible: seat.present
        Image {
            anchors.fill: parent
            visible: !seat.actions.ignored || seat.cfg("DontHideAvatarsOfIgnored") !== 0
            opacity: seat.faded ? 0.4 : 1.0
            fillMode: Image.PreserveAspectFit
            source: seat.present ? (player.avatar && player.avatar !== "" ? player.avatar : (st.DefaultAvatar || "")) : ""
        }
        // ShowPingStateInAvatar: the network status light at the own avatar
        readonly property bool showPing: seat.seatId === 0 && seat.netMode
                                         && seat.cfg("ShowPingStateInAvatar") !== 0
        Rectangle {
            x: 1; y: 39; width: 10; height: 10; radius: 5
            visible: avatarBox.showPing && GameTable.pingState > 0
            readonly property color c: GameTable.pingState === 1 ? "green"
                                     : GameTable.pingState === 2 ? "yellow" : "red"
            color: c
            border.color: Qt.darker(c, 2.0)
        }
        // tooltip: the server response times (own seat) or the player note
        readonly property string tip: showPing && GameTable.pingState > 0
            ? "<b>" + qsTranslate("AvatarCardRow", "Server response times") + "</b><br>"
              + qsTranslate("AvatarCardRow", "Average: %1 ms").arg(GameTable.pingAvg) + "<br>"
              + qsTranslate("AvatarCardRow", "Minimum: %1 ms").arg(GameTable.pingMin) + "<br>"
              + qsTranslate("AvatarCardRow", "Maximum: %1 ms").arg(GameTable.pingMax)
            : seat.actions.note
        HoverHandler { id: avatarHover }
        ToolTip.visible: avatarHover.hovered && tip !== ""
        ToolTip.text: tip
        ToolTip.delay: 500
        // only with an own active seat, for fellow players who still sit at
        // the table
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            enabled: seat.seatId !== 0 && seat.actions.hasActions
                     && !!GameTable.players[0] && !!GameTable.players[0].active
            onClicked: (mouse) => seat.avatarMenuRequested(seat.actions, avatarBox.x + mouse.x, avatarBox.y + mouse.y)
        }
    }

    // rating stars (MyAvatarLabel::refreshStars): five links, a click rates
    Row {
        x: 13; y: g.stars
        visible: seat.seatId !== 0 && seat.actions.canEditNote
        Repeater {
            model: 5
            Text {
                width: 10; height: 12
                renderType: ClassicMode.tableTextRender
                font.family: C.tf.font1
                font.pixelSize: Qt.platform.os === "windows" ? 10 : C.isMac ? 7 : 12
                color: st.RatingStarsColor || "#FFD700"
                text: index < seat.actions.rating ? "\u2605" : "\u2606"
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: seat.actions.setRating(index + 1)
                }
            }
        }
    }

    // the "i" of a player with a note (refreshTooltips), the note as tooltip,
    // a click edits it (linkActivated in the widget client)
    Text {
        x: g.tip[0]; y: g.tip[1]; width: 16; height: 16
        visible: seat.seatId !== 0 && seat.actions.canEditNote && seat.actions.note !== ""
        font.family: "serif"; font.pixelSize: 14; font.bold: true
        color: st.PlayerInfoHintTextColor || "#FFFF00"
        text: "i"
        HoverHandler { id: tipHover }
        ToolTip.visible: tipHover.hovered
        ToolTip.text: seat.actions.note
        ToolTip.delay: 300
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: seat.noteEditRequested(seat.actions.playerName)
        }
    }

    // hole cards (MyCardsPixmapLabel): flip when revealed, fade in the
    // showdown / after the own fold, anti-peek for seat 0
    Repeater {
        id: holeCards
        model: 2
        ClassicCard {
            id: hc
            x: g.cards[0] + index * 24; y: g.cards[1]
            card: index === 0 ? (player.card0 !== undefined ? player.card0 : -1)
                              : (player.card1 !== undefined ? player.card1 : -1)
            flipside: seat.flipside
            speed: seat.gameSpeed
            // Folded opponents: no cards (refreshAction sets 1px);
            // seat 0 keeps them and fades them out (startFadeOut(10)).
            visible: seat.playerActive && (seat.seatId === 0 || seat.rawAction !== 1)
            readonly property bool ownFold: seat.seatId === 0 && seat.rawAction === 1
            fadeSpeed: ownFold ? 10 : seat.gameSpeed
            faded: ownFold || (seat.fadeAnimation && seat.present
                   && (!!player.fadeAll || (index === 0 ? !!player.fade0 : !!player.fade1)))
            hideFront: seat.seatId === 0 && seat.antiPeek && !seat.peek && !seat.ownRevealed
        }
    }
    // gameTableImpl::showHoleCards() (GameTable.holeCardsRevealed): the cards
    // are turned over – the own ones too, which ends the anti-peek cover
    property bool ownRevealed: false
    function reveal() {
        if (seatId === 0) ownRevealed = true
        if (flipAnimation)
            for (var i = 0; i < 2; ++i) if (holeCards.itemAt(i).card >= 0) holeCards.itemAt(i).startFlip()
    }
    Connections {
        target: GameTable
        function onHandNumberChanged() { seat.ownRevealed = false; seat.peek = false }
    }

    // anti-peek: pressing the own cards (or the action picture) shows them
    // (gameTableImpl::mouseOverFlipCards: only while seat 0 is active)
    Repeater {
        model: [[g.cards[0], g.cards[1], 72, 76], [g.status[0], g.status[1], 111, 40]]
        MouseArea {
            x: modelData[0]; y: modelData[1]; width: modelData[2]; height: modelData[3]
            enabled: seat.seatId === 0 && seat.antiPeek && seat.playerActive
            onPressed: seat.peek = true
            onReleased: seat.peek = false
            onCanceled: seat.peek = false
        }
    }

    // bet of this round (MySetLabel), centred
    Text {
        renderType: ClassicMode.tableTextRender
        x: g.set[0]; y: g.set[1]; width: 104; height: 14
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.family: C.tf.font2; font.pixelSize: C.tf.set; font.bold: true
        color: st.PlayerBetTextColor || "#FFFF00"
        text: seat.playerActive && player.bet > 0 ? "$" + Number(player.bet).toLocaleString(Qt.locale("en_US"), "f", 0) : ""
    }

    // cash (MyCashLabel)
    Text {
        renderType: ClassicMode.tableTextRender
        x: g.cash[0]; y: g.cash[1]; width: 104; height: g.cashH
        verticalAlignment: Text.AlignVCenter
        font.family: C.tf.font2; font.pixelSize: C.tf.cash; font.bold: true
        color: st.PlayerCashTextColor || "#FFFF00"
        opacity: player.offline ? 0.4 : 1.0
        text: seat.present && (seat.playerActive || player.stack > 0)
              ? "$" + Number(player.stack).toLocaleString(Qt.locale("en_US"), "f", 0) : ""
    }

    // nick (MyNameLabel): in an internet game a link to the table view
    // (ranking game) or to the player's profile
    Text {
        id: nickText
        renderType: ClassicMode.tableTextRender
        x: g.name[0]; y: g.name[1]; width: 104; height: 14
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        font.family: C.tf.font2; font.pixelSize: C.tf.name; font.bold: true
        color: st.PlayerNickTextColor || "#F0F0F0"
        opacity: seat.faded ? 80 / 255 : 1.0
        text: seat.present ? player.name : ""
        visible: !seat.nameHidden
        font.underline: seat.present && seat.actions.hasNickLink
        MouseArea {
            objectName: "nickLink" + seat.seatId
            // only the text is the link, as in a QLabel
            width: Math.min(nickText.implicitWidth, nickText.width); height: nickText.height
            enabled: seat.present && seat.actions.hasNickLink
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: (mouse) => {
                var link = seat.actions.nickLink()
                if (mouse.button === Qt.RightButton)
                    seat.nickMenuRequested(link, nickText.x + mouse.x, nickText.y + mouse.y)
                else
                    ExtLink.open(link)
            }
        }
    }

    // action picture (MyStatusLabel), centred in 111x40
    Image {
        x: g.status[0]; y: g.status[1]; width: 111; height: 40
        fillMode: Image.Pad
        source: {
            // 1 fold, 2 check, 3 call, 4 bet, 5 raise, 6 allin, 7 winner
            var a = seat.winner ? 7 : seat.rawAction
            if (!seat.playerActive || a <= 0) return ""
            var names = ["", "Fold", "Check", "Call", "Bet", "Raise", "AllIn", "Winner"]
            var key = "Action" + names[a] + "I18NPic"
            var styled = st[key]
            if (styled && !ClassicStyle.dontTranslate)
                return styled
            var files = ["", "fold", "check", "call", "bet", "raise", "allin", "winner"]
            return ClassicStyle.appDataDir + "gfx/gui/misc/actionpics/action_" + files[a] + ".png"
        }
    }

    // pushButton_showMyCards (own seat, in front of the cards): after a hand
    // won without showdown, showShowMyCardsButton() / sendShowMyCardsSignal()
    ActionButton {
        x: 72; y: 72; width: 100; height: 25
        z: 10
        kind: "ShowMyCards"
        text: "Show!"
        visible: seat.seatId === 0 && GameTable.canShowCards
        onClicked: GameTable.showMyCards()
    }
}
