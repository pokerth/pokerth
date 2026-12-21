import QtQuick
import QtQuick.Controls.Fusion

// QSlider with GameTableStyleReader::setSliderStyle(): 3 px groove with a
// 1 px border, 12 px wide handle.
Slider {
    id: s
    readonly property var st: ClassicStyle.table
    padding: 0
    focusPolicy: Qt.NoFocus
    background: Rectangle {
        x: s.leftPadding
        y: (s.height - height) / 2
        width: s.availableWidth
        height: 5
        radius: 2
        color: s.st.BetSpeedSliderGrooveBgColor || "#145300"
        border.color: s.st.BetSpeedSliderGrooveBorderColor || "#286400"
        border.width: 1
    }
    handle: Rectangle {
        x: s.leftPadding + s.visualPosition * (s.availableWidth - width)
        y: (s.height - height) / 2
        width: 14
        height: 17
        radius: 4
        color: s.st.BetSpeedSliderHandleBgColor || "#99D500"
        border.color: s.st.BetSpeedSliderHandleBorderColor || "#286400"
        border.width: 1
        opacity: s.enabled ? 1 : 0.5
    }
}
