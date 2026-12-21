import QtQuick
import QtQuick.Controls.Fusion

// The page list of the settings dialog (QListWidget with 32 px icons).
// items: [{ text, icon }]
Rectangle {
    id: nl
    property var items: []
    property int currentRow: 0
    color: palette.base
    border.color: Qt.darker(palette.window, 1.3)
    Column {
        x: 1; y: 1
        Repeater {
            model: nl.items
            Item {
                width: nl.width - 2; height: 34
                // Fusion selection: decoration and text cell, each with a
                // gradient and an outline highlight.darker(111)
                Repeater {
                    model: index === nl.currentRow ? [[0, 38], [38, nl.width - 2 - 38]] : []
                    Rectangle {
                        x: modelData[0]; width: modelData[1]; height: 34
                        border.color: Qt.darker(nl.palette.highlight, 1.11)
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.lighter(nl.palette.highlight, 1.03) }
                            GradientStop { position: 1; color: Qt.darker(nl.palette.highlight, 1.02) }
                        }
                    }
                }
                Image { x: 3; anchors.verticalCenter: parent.verticalCenter; source: modelData.icon
                        width: 32; height: 32; sourceSize.width: 32; sourceSize.height: 32 }
                Text {
                    x: 41; anchors.verticalCenter: parent.verticalCenter
                    text: modelData.text
                    font: nl.Window.window ? nl.Window.window.font : Qt.application.font
                    color: index === nl.currentRow ? nl.palette.highlightedText : nl.palette.text
                }
                MouseArea { anchors.fill: parent; onClicked: nl.currentRow = index }
            }
        }
    }
}
