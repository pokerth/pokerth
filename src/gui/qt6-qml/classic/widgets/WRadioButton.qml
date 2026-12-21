import QtQuick
import QtQuick.Controls.Fusion
import QtQuick.Controls.Fusion.impl

// QRadioButton (Fusion). The Quick indicator always fills with
// lighter(base); the widget client fills a disabled one with the window colour.
RadioButton {
    id: rb
    padding: 0
    indicator: RadioIndicator {
        control: rb
        x: rb.text ? rb.leftPadding : rb.leftPadding + (rb.availableWidth - width) / 2
        y: rb.topPadding + (rb.availableHeight - height) / 2
        color: rb.down ? pressedColor
                       : (rb.enabled ? Qt.lighter(rb.palette.base, 1.75) : rb.palette.window)
    }
}
