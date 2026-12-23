import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window

import "../config" as Config

// Content of the right info panel in the game: the tab bar "history" / "odds".
//   • History: the game history (log).
//   • Odds: 10 poker hand categories with a probability + a bar
//     (a port of the CardsChanceMonitor from the Qt widgets client).
// The data source is GameTable (GameHandler): gameLog, cardsChance,
// cardsChanceFolded. It is used both in the floating overlay (GameSidePanel) and
// in the permanently docked desktop mode.
ColumnLayout {
    id: root
    spacing: 8

    // Table theme colours (independent of the light/dark mode of the app – only
    // the table theme is authoritative). The game history text follows them as well: its
    // lines only carry colour roles, which the GameHandler fills with exactly these
    // values (chatcolors.h).
    readonly property color colText:
        (typeof StyleProvider !== "undefined" && StyleProvider) ? StyleProvider.chatLogText : "#eff1f5"
    readonly property color colTextMuted:
        (typeof StyleProvider !== "undefined" && StyleProvider) ? StyleProvider.chatLogTextMuted : "#7787a3"
    readonly property color colBorder:
        (typeof StyleProvider !== "undefined" && StyleProvider) ? StyleProvider.chatLogBorder : "#576378"
    readonly property color colSurface:
        (typeof StyleProvider !== "undefined" && StyleProvider) ? StyleProvider.chatLogSurface : "#394150"
    readonly property color colBackground:
        (typeof StyleProvider !== "undefined" && StyleProvider) ? StyleProvider.chatLogBackground : "#1d222b"
    readonly property color colAccent:
        (typeof StyleProvider !== "undefined" && StyleProvider) ? StyleProvider.chatLogAccent : "#E3C800"
    // Text ON the accent (highlighted text) – with light themes the accent is
    // dark, "#101010" would be unreadable there.
    readonly property color colAccentText:
        (typeof StyleProvider !== "undefined" && StyleProvider) ? StyleProvider.chatLogAccentText : "#101010"
    // Restrained but still clearly readable text for the impossible
    // odds lines. colTextMuted is the colour for placeholders/side matters –
    // applied to ten lines it made the whole list look greyed out.
    // Halfway between the main and the muted text: it dims without swallowing.
    readonly property color colTextDim: Qt.tint(root.colTextMuted,
                                                Config.Theme.withAlpha(root.colText, 0.45))

    // The active tab is controllable from outside (shortcuts/toggle): 0 history · 1 odds
    property alias currentIndex: tabs.currentIndex

    // Font size of the odds texts (category + percentage).
    // Overlay: 12 (the default), docked: 11 (set by the caller).
    property int messageFontSize: 12

    // The game history (log) runs as continuous text like the chat and is set
    // larger than the compact odds list – analogous to the ChatBox
    // (messageFontSize there). +2 keeps the log and the chat at the same size:
    // overlay 14, docked 13.
    property int logFontSize: messageFontSize + 2

    // ── Datenanbindung ────────────────────────────────────────────────────────
    readonly property var chance:
        (typeof GameTable !== "undefined" && GameTable) ? GameTable.cardsChance : []
    readonly property bool folded:
        (typeof GameTable !== "undefined" && GameTable) ? GameTable.cardsChanceFolded : false

    // Category index (0 = high card … 9 = royal flush) → name + SVG icon.
    // The order is identical to the cardsChance indexing in the GameHandler.
    readonly property var handDefs: [
        { name: qsTr("High Card"),  icon: "highcard" },
        { name: qsTr("Pair"),           icon: "onepair" },
        { name: qsTr("Two Pair"),     icon: "twopair" },
        { name: qsTr("Three of a Kind"),       icon: "threeofakind" },
        { name: qsTr("Straight"),         icon: "straight" },
        { name: qsTr("Flush"),          icon: "flush" },
        { name: qsTr("Full House"),     icon: "fullhouse" },
        { name: qsTr("Four of a Kind"),       icon: "fourofakind" },
        { name: qsTr("Straight Flush"), icon: "straightflush" },
        { name: qsTr("Royal Flush"),    icon: "royalflush" }
    ]

    function handIcon(cat) {
        return (cat >= 0 && cat < handDefs.length)
            ? "qrc:resources/hands/" + handDefs[cat].icon + ".svg" : ""
    }

    // Free space on the right for the vertical scrollbar, so that it never
    // overlaps the content (in the overlay style scrollbars otherwise lie above the text).
    readonly property int scrollGutter: 14

    // ── Tab-Leiste ────────────────────────────────────────────────────────────
    CustomTabBar {
        id: tabs
        // "History" and "odds" are always both reachable – the
        // card odds monitor is no longer switched off separately in the settings
        // but shown/hidden via the info panel toggle.
        Layout.fillWidth: true
        Layout.preferredHeight: implicitHeight
        tabHeight: 18
        tabFontPointSize: 8
        // The bar sits on the panel surface of the table theme – its colours
        // have to come from there, not from the app palette.
        colTextActive: root.colText
        colTextIdle:   root.colTextMuted
        colTabActive:  root.colSurface
        colTabIdle:    Config.Theme.withAlpha(root.colBorder, 0.20)
        model: [qsTr("History"), qsTr("Odds")]
    }

    StackLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        currentIndex: tabs.currentIndex

        // ── Tab "history" (game history / log) ────────────────────────────────
        // ONE contiguous rich text document, the shared message history
        // (components/ChatHistory.qml: auto-scroll, line by line, reading
        // position kept) - the classic layout's game log uses the same.
        ChatHistory {
            id: logView
            logModel: (typeof GameTable !== "undefined" && GameTable) ? GameTable.gameLog : null
            scrollGutter: root.scrollGutter
            textEdit.color: root.colText
            textEdit.selectionColor: root.colAccent
            textEdit.selectedTextColor: root.colAccentText
            textEdit.font.family: Config.StaticData.loadedFont.font.family
            textEdit.font.pixelSize: root.logFontSize
            onContextMenuRequested: (link) => logCtxMenu.popup()
        }

        // ── Tab „Chancen" ─────────────────────────────────────────────────────
        Flickable {
            id: chanceFlick
            contentHeight: chanceCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {
                policy: chanceFlick.contentHeight > chanceFlick.height + 2
                        ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
            }

            Column {
                id: chanceCol
                width: chanceFlick.width - root.scrollGutter
                spacing: 0

                // Royal flush at the top, high card at the bottom (as in the widgets client).
                Repeater {
                    model: 10
                    delegate: Item {
                        required property int index
                        // 9 → royal flush … 0 → high card
                        readonly property int cat: 9 - index
                        readonly property var entry:
                            (root.chance && root.chance.length > cat) ? root.chance[cat] : null
                        readonly property int prob: entry ? entry.prob : 0
                        readonly property bool possible: entry ? entry.possible : false

                        width: chanceCol.width
                        height: 26

                        // The probability bar as the row background – it costs
                        // no horizontal width, so that the name gets the full room
                        // (instead of being cut off early with "…").
                        // As in the chat: no bubbles/margins – the lines fill the
                        // full height without spacing and thereby form a continuous,
                        // uniform surface; only the fill bar stands out.
                        Rectangle {
                            anchors.fill: parent
                            color: Config.Theme.withAlpha(root.colBorder, 0.22)
                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: parent.width * Math.max(0, Math.min(100, prob)) / 100
                                color: possible
                                       ? Config.Theme.withAlpha(root.colAccent, 0.42)
                                       : Config.Theme.withAlpha(root.colBorder, 0.34)
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 4
                            anchors.rightMargin: 8
                            spacing: 8

                            Image {
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 22
                                Layout.alignment: Qt.AlignVCenter
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                // Impossible categories stay restrained but
                                // readable – at 0.32 they almost vanished completely on light
                                // table themes.
                                opacity: possible ? 1.0 : 0.5
                                source: root.handIcon(cat)
                                sourceSize.width: Math.ceil(38 * Screen.devicePixelRatio)
                                sourceSize.height: Math.ceil(22 * Screen.devicePixelRatio)
                            }

                            AppText {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: root.handDefs[cat].name
                                // One line per category – compact; with too little room "…".
                                elide: Text.ElideRight
                                font.pixelSize: root.messageFontSize
                                color: possible ? root.colText : root.colTextDim
                            }

                            AppText {
                                Layout.preferredWidth: 40
                                Layout.alignment: Qt.AlignVCenter
                                horizontalAlignment: Text.AlignRight
                                text: prob + "%"
                                font.pixelSize: root.messageFontSize
                                font.bold: possible && prob >= 50
                                color: possible ? root.colText : root.colTextDim
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Right click context menu for the history (copy / select all) ──
    // Styled uniformly, it follows the table theme colours (like the ChatBox).
    component CtxItem: MenuItem {
        height: visible ? implicitHeight : 0
        contentItem: Text {
            text: parent.text
            color: parent.enabled
                   ? (parent.highlighted ? root.colAccent : root.colText)
                   : root.colTextMuted
            font.family: Config.StaticData.loadedFont.font.family
            font.pixelSize: 13
            verticalAlignment: Text.AlignVCenter
            leftPadding: 8
        }
        background: Rectangle {
            color: parent.highlighted ? root.colSurface : "transparent"
        }
    }

    Menu {
        id: logCtxMenu
        background: Rectangle {
            implicitWidth: 160
            color: root.colBackground
            border.width: 1
            border.color: root.colBorder
            radius: 6
        }

        CtxItem {
            text: qsTr("Copy")
            enabled: logView.textEdit.selectedText.length > 0
            onTriggered: logView.textEdit.copy()
        }
        CtxItem {
            text: qsTr("Select all")
            onTriggered: logView.textEdit.selectAll()
        }
    }
}
