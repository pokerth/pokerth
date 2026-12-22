import QtQuick
import QtQuick.Controls

import "../config" as Config

// Scrollable emoji picker: shows all available UTF-8 emojis in a grid.
// A click delivers the selected emoji via the picked() signal. It is shown
// above the chat input field (game and lobby chat).
Rectangle {
    id: root

    signal picked(string emoji)

    // Compact mode: >0 = fixed number of rows, scrolling horizontally (a space
    // saving strip, e.g. 2 rows in the GameWait page). 0 = classic vertically
    // scrolling grid (lobby/game chat).
    property int rows: 0

    color: Config.Theme.withAlpha(Config.Theme.colorBox, 0.98)
    border.color: Config.StaticData.palette.secondary.col500
    border.width: 1
    radius: 8

    readonly property var emojis: Config.EmojiCatalog.chatEmojis

    GridView {
        id: grid
        anchors.fill: parent
        anchors.margins: 6
        // Room on the right for the vertical scrollbar so that it does not
        // overlap the last emoji column (only when it is visible).
        anchors.rightMargin: (ScrollBar.vertical && ScrollBar.vertical.visible) ? 16 : 6
        clip: true
        cellWidth: 38
        cellHeight: 38
        model: root.emojis
        // Compact → fill column by column (top→bottom) and scroll horizontally,
        // so that exactly `rows` rows stay visible.
        flow: root.rows > 0 ? GridView.FlowTopToBottom : GridView.FlowLeftToRight
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: root.rows > 0 ? ScrollBar.AsNeeded : ScrollBar.AlwaysOn }
        ScrollBar.horizontal: ScrollBar { policy: root.rows > 0 ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded }

        delegate: Item {
            required property var modelData
            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle {
                anchors.centerIn: parent
                width: 34
                height: 34
                radius: 6
                color: ma.containsMouse ? Config.StaticData.palette.secondary.col500 : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: modelData
                    font.family: Config.StaticData.emojiFamily
                    font.pixelSize: 24
                }
            }
            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.picked(modelData)
            }
        }
    }
}
