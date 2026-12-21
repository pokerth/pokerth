import QtQuick
import QtQuick.Controls.Fusion

// QListWidget (Fusion) with plain text items: 1 px frame window.darker(130),
// base fill (window when disabled), one selectable row at a time.
Rectangle {
    id: lw
    property var model: []
    property int currentRow: -1
    readonly property int count: model.length
    color: enabled ? palette.base : palette.window
    border.color: Qt.darker(palette.window, 1.3)

    function itemText(i) { return String(model[i]) }

    ListView {
        id: view
        anchors.fill: parent
        anchors.margins: 1
        clip: true
        model: lw.model
        currentIndex: lw.currentRow
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: WScrollBar { policy: view.contentHeight > view.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
        delegate: Rectangle {
            required property int index
            required property var modelData
            width: view.width - (view.contentHeight > view.height ? 14 : 0)
            height: 14      // row pitch of the widget client (12 px font)
            color: index === lw.currentRow ? lw.palette.highlight : "transparent"
            Text {
                x: 3
                anchors.verticalCenter: parent.verticalCenter
                text: String(parent.modelData)
                font: lw.Window.window ? lw.Window.window.font : Qt.application.font
                color: index === lw.currentRow ? lw.palette.highlightedText
                                               : (lw.enabled ? lw.palette.text : lw.palette.disabled.text)
            }
            MouseArea { anchors.fill: parent; onClicked: lw.currentRow = parent.index }
        }
    }
}
