import QtQuick
import QtQuick.Controls.Fusion

// QComboBox with item icons (16x16, as addItem(QIcon, text)).
// model: list of strings, icons: list of urls (same order).
WComboBox {
    id: cb
    property var icons: []
    contentItem: Item {
        implicitWidth: 120
        Image {
            id: ic
            x: 0; anchors.verticalCenter: parent.verticalCenter
            width: 16; height: 16; sourceSize.width: 16; sourceSize.height: 16
            source: cb.icons[cb.currentIndex] || ""
            visible: source != ""
            opacity: cb.enabled ? 1 : 0.5
        }
        Text {
            x: ic.visible ? 20 : 0
            width: parent.width - x; height: parent.height
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: cb.displayText
            font: cb.font
            color: cb.enabled ? cb.palette.buttonText : cb.palette.disabled.buttonText
        }
    }
    delegate: MenuItem {
        required property int index
        required property var modelData
        width: ListView.view ? ListView.view.width : implicitWidth
        text: modelData
        icon.source: cb.icons[index] || ""
        icon.width: 16; icon.height: 16; icon.color: "transparent"
        highlighted: cb.highlightedIndex === index
        font: cb.font
    }
}
