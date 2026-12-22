import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import "qrc:/components/externallink.js" as ExtLink

// Generated from the widget client (settingsdialog.ui, page "page_8") by
// uidriver/gen/settings_gen.py, then maintained by hand.
SettingsPage {
    id: page
    objectName: "page_8"
    width: 567; height: 469
    // config bindings: [item, property, key, type] (settingsDialogImpl)
    bindings: [
        [radioButton_flipsideTux, "checked", "FlipsideTux", "int"],
        [radioButton_flipsideStyle, "checked", "FlipsideStyle", "int"],
        [radioButton_flipsideOwn, "checked", "FlipsideOwn", "int"],
        [lineEdit_OwnFlipsideFilename, "text", "FlipsideOwnFile", "string"],
    ]

    // settingsDialogImpl: style lists, the active entry carries rating.png
    // in column 0, the state icon in column 2
    property var tableList: []
    property var deckList: []
    property var backList: []
    property string activeTable
    property string activeDeck
    property string activeBack
    readonly property url ratingIcon: cs.fileUrl(SettingsManager.readConfigString("AppDataDir") + "gfx/gui/misc/rating.png")
    function rowsOf(list, active) {
        var r = []
        for (var i = 0; i < list.length; ++i)
            r.push({ cols: [list[i].description, list[i].maintainer, ""],
                     icon0: list[i].file === active ? ratingIcon : "",
                     icon2: list[i].ok ? "qrc:/gfx/dialog_ok_apply.png" : "qrc:/gfx/emblem-important.png",
                     tip: list[i].file })
        return r
    }
    function indexOf(list, file) {
        for (var i = 0; i < list.length; ++i) if (list[i].file === file) return i
        return -1
    }
    // the configured style, otherwise the default style, otherwise the first
    function pick(list, file, defaultSuffix) {
        var i = indexOf(list, file)
        if (i < 0) for (var k = 0; k < list.length; ++k) if (list[k].file.endsWith(defaultSuffix)) { i = k; break }
        return i < 0 && list.length ? 0 : i
    }
    readonly property var curTable: treeWidget_gameTableStyles.currentRow >= 0 ? tableList[treeWidget_gameTableStyles.currentRow] : null
    readonly property var curDeck: treeWidget_cardDeckStyles.currentRow >= 0 ? deckList[treeWidget_cardDeckStyles.currentRow] : null
    readonly property var curBack: treeWidget_cardBackStyles.currentRow >= 0 ? backList[treeWidget_cardBackStyles.currentRow] : null

    function load(inGame) {
        loadBindings()
        tableList = cs.tableStyles()
        var t = pick(tableList, SettingsManager.readConfigString("CurrentGameTableStyle"), "gfx/gui/table/default/defaulttablestyle.xml")
        activeTable = t >= 0 ? tableList[t].file : ""
        treeWidget_gameTableStyles.currentRow = t
        deckList = cs.cardDeckStyles()
        var d = pick(deckList, SettingsManager.readConfigString("CurrentCardDeckStyle"), "")
        activeDeck = d >= 0 ? deckList[d].file : ""
        treeWidget_cardDeckStyles.currentRow = d
        backList = cs.cardBackStyles()
        var b = pick(backList, SettingsManager.readConfigString("FlipsideStyleFile"), "")
        activeBack = b >= 0 ? backList[b].file : ""
        treeWidget_cardBackStyles.currentRow = b
        // without a single usable card back style the option has nothing to offer
        radioButton_flipsideStyle.enabled = backList.length > 0
        if (!backList.length && radioButton_flipsideStyle.checked) radioButton_flipsideTux.checked = true
    }
    function save() {
        if (radioButton_flipsideOwn.checked && (lineEdit_OwnFlipsideFilename.text === "" || !cs.fileExists(lineEdit_OwnFlipsideFilename.text))) {
            msg.warning(qsTranslate("settingsDialogImpl", "Settings Error"),
                        qsTranslate("settingsDialogImpl", "The entered flipside picture doesn't exist.\nPlease enter an valid picture!"))
            return false
        }
        cs.writeInt("FlipsideTux", radioButton_flipsideTux.checked ? 1 : 0)
        cs.writeInt("FlipsideOwn", radioButton_flipsideOwn.checked ? 1 : 0)
        cs.writeInt("FlipsideStyle", radioButton_flipsideStyle.checked ? 1 : 0)
        if (curBack) cs.writeString("FlipsideStyleFile", curBack.file)
        if (radioButton_flipsideOwn.checked) cs.writeString("FlipsideOwnFile", lineEdit_OwnFlipsideFilename.text)
        var extra = []
        for (var i = 0; i < tableList.length; ++i) if (!tableList[i].distributed) extra.push(tableList[i].file)
        cs.writeStringList("GameTableStylesList", extra)
        if (activeTable) cs.writeString("CurrentGameTableStyle", activeTable)
        extra = []
        for (i = 0; i < deckList.length; ++i) if (!deckList[i].distributed) extra.push(deckList[i].file)
        cs.writeStringList("CardDeckStylesList", extra)
        if (activeDeck) cs.writeString("CurrentCardDeckStyle", activeDeck)
        return true
    }
    function sorted(list) {
        return list.slice().sort(function(a, b) { return a.description.toLowerCase() < b.description.toLowerCase() ? -1 : a.description.toLowerCase() > b.description.toLowerCase() ? 1 : 0 })
    }
    // addGameTableStyle() / addCardDeckStyle()
    function addStyle(table) {
        var lastKey = table ? "LastGameTableStyleDir" : "LastCardDeckStyleDir"
        var dir = SettingsManager.readConfigString(lastKey)
        var file = cs.openFileName(table ? qsTranslate("settingsDialogImpl", "Please select your game table style")
                                         : qsTranslate("settingsDialogImpl", "Please select your card deck style"),
                                   cs.dirExists(dir) ? dir : "",
                                   table ? qsTranslate("settingsDialogImpl", "PokerTH game table styles (*.xml)")
                                         : qsTranslate("settingsDialogImpl", "PokerTH card deck styles (*.xml)"))
        if (file === "") return
        var list = table ? tableList : deckList
        if (indexOf(list, file) >= 0) {
            msg.warning(table ? qsTranslate("settingsDialogImpl", "Game Table Style Error") : qsTranslate("settingsDialogImpl", "Card Deck Style Error"),
                        table ? qsTranslate("settingsDialogImpl", "Selected game table style file is already in the list. \nPlease select another one to add!")
                              : qsTranslate("settingsDialogImpl", "Selected card deck style file is already in the list. \nPlease select another one to add!"))
        } else {
            var e = table ? cs.tableStyle(file, false) : cs.cardDeckStyle(file, false)
            if (!e.fallback && e.loaded) {
                list = sorted(list.concat([e]))
                if (table) { tableList = list; activeTable = file; treeWidget_gameTableStyles.currentRow = indexOf(list, file) }
                else { deckList = list; activeDeck = file; treeWidget_cardDeckStyles.currentRow = indexOf(list, file) }
                if (!e.ok) msg.warning(table ? qsTranslate("GameTableStyleReader", "Game Table Style Error") : qsTranslate("CardDeckStyleReader", "Card Deck Style Error"), e.stateTip)
            } else {
                msg.warning(table ? qsTranslate("settingsDialogImpl", "Game Table Style File Error") : qsTranslate("settingsDialogImpl", "Card Deck Style File Error"),
                            table ? qsTranslate("settingsDialogImpl", "Could not load game table style file correctly. \nStyle will not be placed into list!")
                                  : qsTranslate("settingsDialogImpl", "Could not load card deck style file correctly. \nStyle will not be placed into list!"))
            }
        }
        var slash = file.lastIndexOf("/")
        cs.writeString(lastKey, slash > 0 ? file.substring(0, slash) : file)
    }
    // removeGameTableStyle() / removeCardDeckStyle(): only additional styles;
    // the active one passes its mark to the first entry
    function removeStyle(table) {
        var tree = table ? treeWidget_gameTableStyles : treeWidget_cardDeckStyles
        var list = (table ? tableList : deckList).slice()
        var e = list[tree.currentRow]
        if (!e || e.distributed) return
        list.splice(tree.currentRow, 1)
        var wasActive = e.file === (table ? activeTable : activeDeck)
        if (table) { tableList = list; if (wasActive) activeTable = list.length ? list[0].file : "" }
        else { deckList = list; if (wasActive) activeDeck = list.length ? list[0].file : "" }
        tree.currentRow = -1
    }
    WMessageBox { id: msg; iconSource: "image://classicicon/warning" }
    WLabel {
        id: label_28; objectName: "label_28"
        x: 9; y: 9; width: 549; height: 14
        text: qsTranslate("settingsDialog", "Style")
        horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
        font.bold: true
    }
    WLine {
        id: line_7; objectName: "line_7"
        x: 9; y: 29; width: 549; height: 3
    }
    WTabWidget {
        id: tabWidget; objectName: "tabWidget"
        x: 9; y: 38; width: 549; height: 422
        tabs: [qsTranslate("settingsDialog", "Game Table"), qsTranslate("settingsDialog", "Card Deck"), qsTranslate("settingsDialog", "Card Back")]
        Item {
            id: tab_3; objectName: "tab_3"
            x: 2; y: 26; width: 545; height: 394
            WPushButton {
                id: pushButton_addGameTableStyle; objectName: "pushButton_addGameTableStyle"
                x: 456; y: 9; width: 80; height: 22
                text: qsTranslate("settingsDialog", "Add ...")
                onClicked: page.addStyle(true)
            }
            WPushButton {
                id: pushButton_removeGameTableStyle; objectName: "pushButton_removeGameTableStyle"
                enabled: page.curTable !== null && page.curTable !== undefined && !page.curTable.distributed
                onClicked: page.removeStyle(true)
                x: 456; y: 37; width: 80; height: 22
                text: qsTranslate("settingsDialog", "Remove")
            }
            WGroupBox {
                id: groupBox_13; objectName: "groupBox_13"
                x: 9; y: 204; width: 527; height: 161
                title: qsTranslate("settingsDialog", "Preview - Information:")
                parentColor: tabPaneColor
                WLabel {
                    id: label_gameTableStylePreview; objectName: "label_gameTableStylePreview"
                    x: 12; y: 29; width: 160; height: 120
                    horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
                    // the preview scaled into 160x120 when too large, else native size
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        source: page.curTable ? page.curTable.preview : ""
                        readonly property bool scaled: page.curTable ? page.curTable.scalePreview : false
                        width: scaled ? 160 : implicitWidth; height: scaled ? 120 : implicitHeight
                        fillMode: Image.PreserveAspectFit; horizontalAlignment: Image.AlignLeft
                        smooth: true; mipmap: scaled
                    }
                }
                WLabel {
                    id: label_gameTableStyleInfo; objectName: "label_gameTableStyleInfo"
                    x: 178; y: 29; width: 337; height: 120
                    text: page.curTable ? page.curTable.info : ""
                    textFormat: Text.RichText
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignTop
                }
            }
            WLabel {
                id: label_55; objectName: "label_55"
                x: 9; y: 371; width: 527; height: 14
                text: qsTranslate("settingsDialog", "<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.0//EN\" \"http://www.w3.org/TR/REC-html40/strict.dtd\">\n<html><head><meta name=\"qrichtext\" content=\"1\" /><style type=\"text/css\">\np, li { white-space: pre-wrap; }\n</style></head><body>\n<p style=\" margin-top:0px; margin-bottom:0px; margin-left:0px; margin-right:0px; -qt-block-indent:0; text-indent:0px;\"><a href=\"https://gtstyles.pokerth.net/\"><span style=\" text-decoration: underline; color:#0000ff;\">Get new PokerTH game table styles ...</span></a></p></body></html>")
                textFormat: Text.RichText
                onLinkActivated: function(link) { ExtLink.open(link) }
                horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
            }
            WTreeWidget {
                id: treeWidget_gameTableStyles; objectName: "treeWidget_gameTableStyles"
                x: 9; y: 9; width: 441; height: 189
                resizeToContents: true
                rows: page.rowsOf(page.tableList, page.activeTable)
                onActivated: function(row) { page.activeTable = page.tableList[row].file }
                // showCurrent...StylePreview(): selecting a style activates it
                onCurrentRowChanged: if (currentRow >= 0 && page.tableList[currentRow]) page.activeTable = page.tableList[currentRow].file
                headers: [qsTranslate("settingsDialog", "Description"), qsTranslate("settingsDialog", "Maintainer"), qsTranslate("settingsDialog", "State")]
            }
        }
        Item {
            id: tab_4; objectName: "tab_4"
            x: 2; y: 26; width: 545; height: 394
            WPushButton {
                id: pushButton_addCardDeckStyle; objectName: "pushButton_addCardDeckStyle"
                x: 456; y: 9; width: 80; height: 22
                text: qsTranslate("settingsDialog", "Add ...")
                onClicked: page.addStyle(false)
            }
            WPushButton {
                id: pushButton_removeCardDeckStyle; objectName: "pushButton_removeCardDeckStyle"
                enabled: page.curDeck !== null && page.curDeck !== undefined && !page.curDeck.distributed
                onClicked: page.removeStyle(false)
                x: 456; y: 37; width: 80; height: 22
                text: qsTranslate("settingsDialog", "Remove")
            }
            WGroupBox {
                id: groupBox_14; objectName: "groupBox_14"
                x: 9; y: 204; width: 527; height: 161
                title: qsTranslate("settingsDialog", "Preview - Information:")
                parentColor: tabPaneColor
                WLabel {
                    id: label_cardDeckStylePreview; objectName: "label_cardDeckStylePreview"
                    x: 12; y: 29; width: 160; height: 120
                    horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
                    // the preview scaled into 160x120 when too large, else native size
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        source: page.curDeck ? page.curDeck.preview : ""
                        readonly property bool scaled: page.curDeck ? page.curDeck.scalePreview : false
                        width: scaled ? 160 : implicitWidth; height: scaled ? 120 : implicitHeight
                        fillMode: Image.PreserveAspectFit; horizontalAlignment: Image.AlignLeft
                        smooth: true; mipmap: scaled
                    }
                }
                WLabel {
                    id: label_cardDeckStyleInfo; objectName: "label_cardDeckStyleInfo"
                    x: 178; y: 29; width: 337; height: 120
                    text: page.curDeck ? page.curDeck.info : ""
                    textFormat: Text.RichText
                    horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignTop
                }
            }
            WLabel {
                id: label_56; objectName: "label_56"
                x: 9; y: 371; width: 527; height: 14
                text: qsTranslate("settingsDialog", "<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.0//EN\" \"http://www.w3.org/TR/REC-html40/strict.dtd\">\n<html><head><meta name=\"qrichtext\" content=\"1\" /><style type=\"text/css\">\np, li { white-space: pre-wrap; }\n</style></head><body>\n<p style=\" margin-top:0px; margin-bottom:0px; margin-left:0px; margin-right:0px; -qt-block-indent:0; text-indent:0px;\"><a href=\"https://cdstyles.pokerth.net/\"><span style=\" text-decoration: underline; color:#0000ff;\">Get new PokerTH card deck styles ...</span></a></p></body></html>")
                textFormat: Text.RichText
                onLinkActivated: function(link) { ExtLink.open(link) }
                horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
            }
            WTreeWidget {
                id: treeWidget_cardDeckStyles; objectName: "treeWidget_cardDeckStyles"
                x: 9; y: 9; width: 441; height: 189
                resizeToContents: true
                rows: page.rowsOf(page.deckList, page.activeDeck)
                onActivated: function(row) { page.activeDeck = page.deckList[row].file }
                // showCurrent...StylePreview(): selecting a style activates it
                onCurrentRowChanged: if (currentRow >= 0 && page.deckList[currentRow]) page.activeDeck = page.deckList[currentRow].file
                headers: [qsTranslate("settingsDialog", "Description"), qsTranslate("settingsDialog", "Maintainer"), qsTranslate("settingsDialog", "State")]
            }
        }
        Item {
            id: tab; objectName: "tab"
            x: 2; y: 26; width: 545; height: 394
            WRadioButton {
                id: radioButton_flipsideTux; objectName: "radioButton_flipsideTux"
                x: 9; y: 9; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Use card back from card style")
                checked: true
            }
            WRadioButton {
                id: radioButton_flipsideStyle; objectName: "radioButton_flipsideStyle"
                x: 9; y: 35; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Use separate card back style:")
            }
            WTreeWidget {
                id: treeWidget_cardBackStyles; objectName: "treeWidget_cardBackStyles"
                enabled: radioButton_flipsideStyle.checked
                x: 9; y: 61; width: 425; height: 192
                resizeToContents: true
                rows: page.rowsOf(page.backList, page.activeBack)
                onActivated: function(row) { page.activeBack = page.backList[row].file }
                headers: [qsTranslate("settingsDialog", "Description"), qsTranslate("settingsDialog", "Maintainer"), qsTranslate("settingsDialog", "State")]
            }
            WLabel {
                id: label_cardBackStylePreview; objectName: "label_cardBackStylePreview"
                x: 440; y: 97; width: 96; height: 120
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                // the card back is its own preview, at its native size
                Image { anchors.centerIn: parent; source: page.curBack ? page.curBack.preview : "" }
            }
            WRadioButton {
                id: radioButton_flipsideOwn; objectName: "radioButton_flipsideOwn"
                x: 9; y: 262; width: 208; height: 20
                text: qsTranslate("settingsDialog", "Use custom card back picture:")
            }
            WLineEdit {
                id: lineEdit_OwnFlipsideFilename; objectName: "lineEdit_OwnFlipsideFilename"
                enabled: radioButton_flipsideOwn.checked
                x: 219; y: 261; width: 288; height: 22
            }
            WPushButton {
                id: pushButton_openFlipsidePicture; objectName: "pushButton_openFlipsidePicture"
                enabled: radioButton_flipsideOwn.checked
                // setFlipsidePicFileName()
                onClicked: {
                    var cur = SettingsManager.readConfigString("FlipsideOwnFile")
                    var f = cs.openFileName(qsTranslate("settingsDialogImpl", "Select your flipside picture"),
                                            cs.fileExists(cur) ? cur : "",
                                            qsTranslate("settingsDialogImpl", "Images (*.png *.jpg *.gif)"))
                    if (f !== "") lineEdit_OwnFlipsideFilename.text = f
                }
                x: 509; y: 259; width: 27; height: 26
                icon.source: cs.fileUrl(SettingsManager.readConfigString("AppDataDir") + "gfx/gui/misc/fileopen16.png")
            }
            WLabel {
                id: label_57; objectName: "label_57"
                x: 9; y: 285; width: 527; height: 13
                text: qsTranslate("settingsDialog", "<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.0//EN\" \"http://www.w3.org/TR/REC-html40/strict.dtd\">\n<html><head><meta name=\"qrichtext\" content=\"1\" /><style type=\"text/css\">\np, li { white-space: pre-wrap; }\n</style></head><body style=\" font-family:'Nimbus Sans L'; font-size:8pt; font-weight:400; font-style:normal;\">\n<table style=\"-qt-table-type: root; margin-top:4px; margin-bottom:4px; margin-left:4px; margin-right:4px;\">\n<tr>\n<td style=\"border: none;\">\n<p style=\" margin-top:0px; margin-bottom:0px; margin-left:0px; margin-right:0px; -qt-block-indent:0; text-indent:0px;\"><span style=\" font-style:italic;\">Note: Best quality with image ratio like </span><span style=\" font-weight:600; font-style:italic;\">width=48, height=76.</span></p></td></tr></table></body></html>")
                textFormat: Text.RichText
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignLeft; verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
