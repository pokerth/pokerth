import QtQuick

import "classic.js" as C

// MyChanceLabel of the widget table (paintEvent, non-800x480 geometry):
// ten rows of 13 px, the hand name right-aligned in 2..85, the bar at
// x 89 (max 108 px, 7 px high, black outline, one blue-yellow-red gradient
// from (89,3) to (197,10) for all rows) and the percentage right-aligned in
// 196..236. Without hole cards everything is reset (0 %, impossible colour,
// no bars); after a fold the reachable bars stay, at 40 % opacity.
Item {
    id: cl
    property var chance: []          // GameTable.cardsChance
    property bool folded: false      // GameTable.cardsChanceFolded
    property color possibleColor: "#9CD500"
    property color impossibleColor: "#55632F"

    readonly property var names: ["Royal Flush", "Straight Flush", "Four of a Kind", "Full House",
        "Flush", "Straight", "Three of a Kind", "Two Pair", "One Pair", "Highest Card"]
    // GameTable.cardsChance is indexed like calcCardsChance: 0 = highest card .. 9 = royal flush
    function entry(i) { return cl.chance && cl.chance.length === 10 ? cl.chance[9 - i] : null }
    function prob(i) { var e = entry(i); return e ? e.prob : 0 }
    function reachable(i) { var e = entry(i); return e ? (e.reachable !== undefined ? e.reachable : e.possible) : false }

    onChanceChanged: bars.requestPaint()
    onFoldedChanged: bars.requestPaint()

    Repeater {
        model: 10
        delegate: Item {
            readonly property color col: (!cl.reachable(index) || cl.folded) ? cl.impossibleColor : cl.possibleColor
            Text {
                renderType: ClassicMode.tableTextRender
                x: 2; y: index * 13; width: 83; height: 13
                text: cl.names[index]
                horizontalAlignment: Text.AlignRight
                color: parent.col
                font.family: C.fontFamily; font.pixelSize: 10
            }
            Text {
                renderType: ClassicMode.tableTextRender
                x: 196; y: index * 13; width: 40; height: 13
                text: cl.prob(index) + "%"
                horizontalAlignment: Text.AlignRight
                color: parent.col
                font.family: C.fontFamily; font.pixelSize: 10
            }
        }
    }

    Canvas {
        id: bars
        x: 0; y: 0; width: 240; height: 135
        opacity: cl.folded ? 0.4 : 1.0
        renderStrategy: Canvas.Cooperative
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var g = ctx.createLinearGradient(89, 3, 197, 10)
            g.addColorStop(0, "#0000ff")
            g.addColorStop(0.5, "#ffff00")
            g.addColorStop(1, "#ff0000")
            ctx.fillStyle = g
            ctx.strokeStyle = "#000000"
            ctx.lineWidth = 1
            for (var i = 0; i < 10; ++i) {
                if (!cl.reachable(i))
                    continue
                var w = Math.floor(108 * cl.prob(i) / 100)
                var y = i * 13 + 3
                // QPainter::drawRect with a cosmetic pen: fill w x h, outline
                // covers (w+1) x (h+1)
                ctx.fillRect(89, y, w, 7)
                ctx.strokeRect(89.5, y + 0.5, w, 7)
            }
        }
    }
}
