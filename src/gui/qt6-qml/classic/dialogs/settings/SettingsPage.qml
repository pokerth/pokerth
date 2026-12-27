import QtQuick

import "../../widgets"

// One page of the classic settings dialog. bindings: the plain config
// values of the page, [item, property, key] ("text" is a string) – loaded and
// saved generically; pages override load()/save() for everything else.
Item {
    id: sp
    property var bindings: []
    // fill of a QTabWidget pane (Fusion): window lighter, measured 239 → 251
    readonly property color tabPaneColor: Qt.lighter(palette.window, 1.05)
    readonly property var cs: ClassicMode.settings

    function loadBindings() {
        for (var i = 0; i < bindings.length; ++i) {
            var b = bindings[i]
            if (b[1] === "text") b[0][b[1]] = SettingsManager.readConfigString(b[2])
            else if (b[1] === "checked") b[0].checked = SettingsManager.readConfigInt(b[2]) !== 0
            else b[0][b[1]] = SettingsManager.readConfigInt(b[2])
        }
    }
    function saveBindings() {
        for (var i = 0; i < bindings.length; ++i) {
            var b = bindings[i]
            if (b[1] === "text") cs.writeString(b[2], b[0][b[1]])
            else if (b[1] === "checked") cs.writeInt(b[2], b[0].checked ? 1 : 0)
            else cs.writeInt(b[2], b[0][b[1]])
        }
    }
    // settingsDialogImpl::prepareDialog() / isAccepted() for this page;
    // save() returns false when a value is not accepted (settingsCorrect).
    // runtime state that changes the widget layout (ClassicFormGeometry):
    // st[objectName] = { visible: false } / { items: [...] } for what
    // settingsDialogImpl changes at run time
    function formState(st) {}
    // MyMessageBox::warning/information of settingsDialogImpl
    function warning(title, text) { msgBox.warning(title, text) }
    WMessageBox { id: msgBox }
    function load(inGame) { loadBindings() }
    function save() { saveBindings(); return true }
}
