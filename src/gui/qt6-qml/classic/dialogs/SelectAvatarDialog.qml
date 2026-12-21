import QtQuick
import QtQuick.Controls.Fusion

import "../widgets"
import "../components"

// selectavatardialog.ui / selectAvatarDialogImpl: one of the bundled avatars
// (people / miscellaneous, icon view) or an external picture (checked and,
// if the server would reject it, scaled down on request).
//   dlg.select(function(path) { ... })
WDialog {
    id: dlg
    objectName: "selectAvatarDialog"
    title: qsTranslate("selectAvatarDialog", "Please select an avatar")
    width: 548; height: 500
    readonly property var cs: ClassicMode.settings

    FormLayout { id: formLayout; form: "selectAvatarDialog"; window: dlg }

    // the order of selectAvatarDialogImpl (the "No. n" of each picture)
    readonly property var peopleList: ["95df673e5ee4d02f0f95d5c7ff091cfb","490ed3a748f6f4d6c261436198f2368f","e3e1ae15f7d808fce16c26c049e2cbe9","237c518f2bb6ac99f6eb1012e18460b9","9f49fc3d6062ddc08dc6bbd9ef9b399d","bed234c6672d512bdb4c2768f0b3f90c","d6f8a45e9243b7e7e4e2c8e41df1c9f5","ef0975f38a367a45cb8042b438957304","bc28d08c451a775f9e332c14a397096b","cbd2e0c6ee579fb8e0f3942639cf988d","d66940c138c207c68a338769d683e691","16b702a87f681c4343486523a1a867e8","45e16bc214942321a3814fb43a84a88e","d21268e1d2ec969367ee5b54bd34738b","14e3f39cc775608bcecf5597248b3558","0c04318e6fa54534935e3e6cfe12c4a1","6ecea83d9fac6b4cae97e2fccd09a5f6","74672ebfa2ab02968386c4e441a08668","e54e67ebd5265cf549362a2cda5a999c","da34195981d255656f39c05481de3b6a","6ad16e2c3e4b8e4e6da47032d4372f4b","c018b15b8164a303b9395b1e89c51004","0c24b06358f7b308d6b47c59ebace73d","c6d57064672b9a6c78a06248d2a60770","39fa73528e8dc1a5a478938affe79100"]
    readonly property var miscList: ["d9a4712147692ace05d5b87a5f76223f","cd78743ae833cb838395e126ddc4b298","e604d933cf5dcbef120c516c66083b13","3036f43bab1f56a3c3dd693c0551bbd8","663f3d7a9ad330b2c77aa5f542fedf38","c10142a7b42f9e5c89ad4c644c570b74","e6e6b9af8c7bea68e359538e1298efd6","ed1dc23e53b713ab69850f808e39498e","9ff203623c75d8570126599d45922aa3","0f2ca195ebaec613ffc8626185415b18","32955c19e24eba10fd63f1dcc75b5a25","276648a9e4397177ba6e065bb8392a0f","82487a6a11cfd4174d3c56c13f47c03e","7b7d565bf61d15722085e0489c474078","aafbbe402e1883657b2db3e2f7574e5a","00a0b3d26a67841239b8883183b7a8f0","f4893bf7b611d72231e94fa487cc74e9","f12b7ce0222d0303a0de70c7dfa9ac0f","2d5248926bda0c674f31e25981de33a4","71348dd09e29dbe4ee6accc25d74bc94","192f2abb785082aa9cbd745f763c7afb","9ae421286ad12b4a5e7d2ca767e3d9a3","08e18c4e25a5052575e6a409e71959f5","dccda20e75901d151e199cf0d74451d4","f08cff60124b7690f13319fcf67a0b26","eb427f89e4773e87afb87505885cf698","f48c98f3814cafa82e1c444915ceb0a7","88fdee1614fdbf125d0a82bc349da0ff","a8c3d13377c17b06341b3904185ca30d","e6a7b4c2d32f5c5ff8cd895b928b5594","8426dadd34be5db4f4cdfa12ec1e8c53","53d7f2bda9b904adf62153a9341d48db","030a14c105d3fd164cb4bae54bad6191","d0b3c777001d2548fc87c112a181ddbf","d2e74be7f80276f90091f90b2a78ddfb","70bf201de8b46b19a30b94d6ea717043","20f0819f145c3a6e7272adc2909f35e7","20e7e95df017855a44a16ff54bb8252a","d7204e29016ca8963c02f46d4d41dc7d","5858abb9942a4d7faabfb6e7ff2520fd","c824fc964b0f051569d961d24d0897cd","778eca12f78519ac598f8858bdaf5ffa","e4e0c2850b68a65dcce6e83512e60665","5e802a524d92f339ad1adedf5675c467","9a106f3f5f9647c77174da1977dcb3c1","6b1ae8bfc14ffb2ae3247c7327b1f5ed","44d23de146bd9d753571915226c44cfd","bb2ae3396e8523545a955ceec97a273b","76fcf5f16951e17a63e4ff50d09278f7","41c06d77495fbcd69cfbb4457ebc11dc","92875006f8786c9fa082ca13ae188a28","d2dfc050bd61af58f05853864d5f9c4e","2b0fca47b50e2cc4f910eba9ffa858a9","85de4941160836a15745859dfcd9828e","fee2595e8a7be7ea50a39604e8c72e5e","f69440dd7d5483cc33d93c52cbb2c64d","f3e4763d3f5ba1a4bde813667efa82a1","150bfd890394dceb33c66ec8d033b7f4","7ee6c7e39bdecf872f782f7fefeffc6c","3956df277e41217641829542a4591c5f","910800128fa4afacd15c61a67e6d01a5","eb7612a2b515bd826babec8f649b44cf","08ced517579b3d258c947aec6c0a0dd4","9044a981404116ba67a9213a03c0da14"]
    readonly property string avatarDir: SettingsManager.readConfigString("AppDataDir") + "gfx/avatars/default/"
    readonly property var currentList: {
        var cat = comboBox_avatarViewCategorie.currentIndex === 0 ? "people" : "misc"
        var l = cat === "people" ? peopleList : miscList
        return l.map(function(h, i) { return { path: dlg.avatarDir + cat + "/" + h + ".png", name: "No. " + (i + 1) } })
    }

    property var callback: null
    property string externalDir: ""
    // exec()
    function select(cb) {
        callback = cb
        lineEdit.text = ""
        listWidget.currentIndex = -1
        formLayout.relayout()
        open()
    }
    // isAccepted()
    function tryAccept() {
        var tr = function(s) { return qsTranslate("selectAvatarDialogImpl", s) }
        if (groupBox.checked) {
            if (listWidget.currentIndex < 0) {
                msg.warning(tr("Avatar File Error"), tr("Please select an avatar from the list!"))
                return
            }
            finish(currentList[listWidget.currentIndex].path)
            return
        }
        if (groupBox_2.checked) {
            if (!cs.fileExists(lineEdit.text)) {
                msg.warning(tr("Avatar File Error"), tr("The entered avatar picture doesn't exist.\nPlease enter an valid picture!"))
                return
            }
            if (cs.avatarUsable(lineEdit.text)) { finish(lineEdit.text); return }
            scaleQuestion.open()
            return
        }
        finish("")
    }
    function finish(path) {
        var cb = callback
        accept()
        if (cb) cb(path)
    }
    WMessageBox {
        id: scaleQuestion
        title: qsTranslate("selectAvatarDialogImpl", "Avatar picture not usable")
        text: qsTranslate("selectAvatarDialogImpl", "The chosen picture exceeds what the server accepts - either in file size or in image dimensions. Other players would not see it.\n\nShall PokerTH scale it down for you?")
        iconSource: "image://classicicon/question"
        buttons: ["yes", "no"]
        onAccepted: {
            var converted = dlg.cs.importAvatar(lineEdit.text)
            if (converted !== "") { lineEdit.text = converted; dlg.finish(converted) }
            else msg.warning(qsTranslate("selectAvatarDialogImpl", "Avatar File Error"),
                             qsTranslate("selectAvatarDialogImpl", "The picture could not be converted.\nPlease choose a smaller picture!"))
        }
    }

    WGroupBox {
        id: groupBox; objectName: "groupBox"
        title: qsTranslate("selectAvatarDialog", "Select an avatar")
        checkable: true; checked: true
        // toggleGroupBox1()
        onCheckedChanged: if (checked) groupBox_2.checked = false
        WComboBox {
            id: comboBox_avatarViewCategorie; objectName: "comboBox_avatarViewCategorie"
            model: [qsTranslate("selectAvatarDialog", "People"), qsTranslate("selectAvatarDialog", "Miscellaneous")]
            onCurrentIndexChanged: listWidget.currentIndex = -1
        }
        // QListWidget in IconMode: 50x50 icons, spacing 20, the name below
        Rectangle {
            id: listWidget; objectName: "listWidget"
            property int currentIndex: -1
            color: groupBox.checked ? palette.base : palette.window
            border.color: Qt.darker(palette.window, 1.4)
            clip: true
            GridView {
                id: grid
                anchors.fill: parent; anchors.margins: 1
                // IconMode, spacing 20: a 56 x 67 item every 76 x 87 px
                leftMargin: 20; topMargin: 21
                cellWidth: 76; cellHeight: 87
                model: dlg.currentList
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: WScrollBar { policy: grid.contentHeight > grid.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
                delegate: Item {
                    required property int index
                    required property var modelData
                    width: 76; height: 87
                    readonly property bool sel: listWidget.currentIndex === index
                    Rectangle {
                        x: 0; y: -2; width: 56; height: 70
                        color: parent.sel ? palette.highlight : "transparent"
                        opacity: 0.35
                        radius: 2
                    }
                    Image { x: 3; y: 0; width: 50; height: 50; source: dlg.cs.fileUrl(modelData.path)
                            sourceSize.width: 50; sourceSize.height: 50; asynchronous: true }
                    Text { x: 28 - width / 2; y: 52; text: modelData.name
                           font: dlg.font; color: palette.text }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: listWidget.currentIndex = index
                        onDoubleClicked: { listWidget.currentIndex = index; dlg.tryAccept() }
                    }
                }
            }
        }
    }
    WGroupBox {
        id: groupBox_2; objectName: "groupBox_2"
        title: qsTranslate("selectAvatarDialog", "Load avatar from external file")
        checkable: true; checked: false
        onCheckedChanged: if (checked) groupBox.checked = false
        WPushButton {
            id: pushButton_OpenAvatarFile; objectName: "pushButton_OpenAvatarFile"
            icon.source: dlg.cs.fileUrl(SettingsManager.readConfigString("AppDataDir") + "gfx/gui/misc/fileopen16.png")
            // setExternalAvatar()
            onClicked: {
                var f = dlg.cs.openFileName(qsTranslate("selectAvatarDialogImpl", "Select external avatar picture"),
                                            dlg.externalDir, qsTranslate("selectAvatarDialogImpl", "Images (*.png *.jpg *.gif)"))
                if (f !== "") { lineEdit.text = f; dlg.externalDir = f }
            }
        }
        WLineEdit { id: lineEdit; objectName: "lineEdit" }
    }
    WDialogButtonBox {
        id: buttonBox; objectName: "buttonBox"
        rightAlign: true
        onAccepted: dlg.tryAccept()
        onRejected: dlg.reject()
    }
    WMessageBox { id: msg }
}
