import QtQuick
import "classic.js" as C
import QtQuick.Controls.Fusion

// MyActionButton of the widget table with the style sheet of
// GameTableStyleReader::setButtonsStyle(): picture per state, bold text,
// F-key indicator painted at 50 % opacity (MyActionButton::paintEvent).
AbstractButton {
    id: btn
    // "Fold", "CheckCall", "BetRaise", "AllIn" or "ShowMyCards" (style keys)
    property string kind: "Fold"
    // 0 default (hover), 1 no hover, 2 checkable (checkable text colour)
    property int styleMode: 0
    property string fKeyText: ""
    // AccidentallyCallBlocker: swallow clicks for a moment (setEatMyEvents)
    property bool eatEvents: false

    readonly property var st: ClassicStyle.table
    readonly property bool isShowMyCards: kind === "ShowMyCards"

    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    padding: 0

    function pic(suffix) { return st[kind + "Button" + suffix] || "" }

    readonly property string bgSource: {
        if (isShowMyCards)
            return hovered ? pic("Hover") : pic("Default")
        var hover = hovered && styleMode !== 1
        if (checked)
            return hover ? pic("CheckedHover") : pic("Checked")
        return hover ? pic("Hover") : pic("Default")
    }

    background: Item {
        Image {
            anchors.centerIn: parent
            source: btn.bgSource
            cache: true
        }
    }

    contentItem: Item {
        Text {
            renderType: ClassicMode.tableTextRender
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            text: btn.text
            font.family: C.tf.font2
            font.pixelSize: C.tf.button
            font.bold: true
            color: btn.styleMode === 2 && !btn.isShowMyCards
                   ? (btn.st[btn.kind + "ButtonCheckableTextColor"] || "#F0F0F0")
                   : (btn.st[btn.kind + "ButtonTextColor"] || "#F0F0F0")
        }
        Text {
            renderType: ClassicMode.tableTextRender
            x: btn.kind === "AllIn" || btn.isShowMyCards ? 6 : 8
            y: btn.kind === "AllIn" || btn.isShowMyCards ? 6 : 15
            text: btn.isShowMyCards ? (Qt.platform.os === "android" ? "" : "F5") : btn.fKeyText
            font.family: C.tf.font2
            font.pixelSize: 9
            color: btn.st.FKeyIndicatorColor || "#FFFFFF"
            opacity: 0.5
        }
    }

    // Swallow presses while eatEvents is set (MyActionButton::event).
    MouseArea {
        anchors.fill: parent
        enabled: btn.eatEvents
        acceptedButtons: Qt.AllButtons
    }
}
