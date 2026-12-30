pragma Singleton
import QtQuick 6.5
import QtCore

Settings {
    property string language: StaticData.findSupportedLocale(Qt.locale().name)

    property bool tableZoomEnabled: true

    // Keep seats of players who have left the table (disconnect, kick, leave,
    // knocked out) as invisible placeholders in the ring → the remaining player
    // boxes keep their position (default). false = the ellipse is redistributed
    // without the free seat (the boxes move up).
    property bool keepEmptySeats: true

    // Runtime copy of the ConfigFile key "ShowCommunityContent", which the
    // classic mode and the widgets client read as well (pokerth.qml syncs it at
    // start, GuiSettings writes both). communityContentMigrated: the value
    // stored here before was taken over into the ConfigFile once.
    property bool showCommunityContent: true
    property bool communityContentMigrated: false

    // Forum news (newspaper icon in the top bar with a counter of unread posts,
    // list + post view). Independent of the community content: the forum is the
    // official PokerTH site, not BBC/WEC.
    property bool showForumNews: true

    // Preselected ranking source ("pokerth" | "bbc" | "wec") for table info and
    // player stats when community content is active. For the selection see
    // Config.Community.entries.
    property string defaultCommunity: "pokerth"

    // Optional admin feature: creators of a BBC step/WEC invite game can
    // suggest matching idle players in the chat of the waiting room
    // (Config.BotSuggest). Only effective with community content enabled.
    // OFF by default: only relevant for the few BBC/WEC admins, the masses
    // are only interested in the community rankings.
    property bool showCommunitySuggest: false

    // The blinds and when they rise, in the status bar of the table (BlindsBadge).
    property bool showBlindsBadge: true

    // The hole cards fly to the seats at the start of a hand (DealCardFx).
    property bool dealAnimation: true

    // Tooltips on icon buttons (desktop only – on touch there is no hover).
    property bool showTooltips: true

    // Ace's Help (components/GuideOverlay.qml): on/off, the first-launch offer
    // already made, and the tips already seen ({"<context id>": ms} as JSON).
    property bool guideOn: false
    property bool guideOffered: false
    property string guideSeen: "{}"
}
