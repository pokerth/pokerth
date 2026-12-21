import QtQuick
import QtQuick.Window
import QtQuick.Controls.Fusion

import "../components"
import "../components/classic.js" as C

// A QDialog of the widget client: its own window, application modal,
// widget palette and font. accept()/reject() as in QDialog.
ApplicationWindow {
    id: dlg
    PaletteSync { window: dlg }
    flags: Qt.Dialog
    modality: Qt.ApplicationModal
    visible: false
    font.family: C.fontFamily
    font.pixelSize: C.fontPx
    color: palette.window

    property int result: 0      // QDialog::Rejected / Accepted
    signal accepted()
    signal rejected()

    function open() { result = 0; show(); raise(); requestActivate() }
    function accept() { result = 1; close(); accepted() }
    function reject() { result = 0; close(); rejected() }

    Shortcut { sequence: "Escape"; onActivated: dlg.reject() }
}
