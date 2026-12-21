import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "../config" as Config

// A setting of the classic layout (widget client look) shown in the modern
// settings: one option set for both layouts, the modern layout ignores it,
// so it is greyed out unless the classic layout is active (desktop only).
RowLayout {
    id: choice
    property alias text: caption.text
    property alias model: combo.model
    property alias currentIndex: combo.currentIndex
    Layout.fillWidth: true
    Layout.topMargin: 8
    visible: typeof ClassicMode !== "undefined" && ClassicMode && ClassicMode.available
    enabled: visible && ClassicMode.active

    Label {
        id: caption
        color: Config.StaticData.palette.secondary.col200
        font.pointSize: 12
    }
    ComboBox {
        id: combo
        Layout.fillWidth: true
        Layout.maximumWidth: 320
    }
}
