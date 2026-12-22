import QtQuick
import QtQuick.Controls.Fusion

import "../widgets"
import "../components"
import "qrc:/components/externallink.js" as ExtLink

// aboutpokerth.ui / aboutPokerthImpl: version and logo, changelog, project,
// translators, thanks, licence and third party libraries in tabs.
WDialog {
    id: dlg
    objectName: "aboutPokerth"
    title: texts.title || ""
    width: 560; height: 415

    function tr(s) { return qsTranslate("aboutPokerth", s) }

    property var texts: ({})

    FormLayout {
        id: formLayout
        form: "aboutPokerth"
        window: dlg
        collectState: function(st) {
            st["label_pokerthVersion"] = { text: label_pokerthVersion.text }
            st["label_infotext"] = { text: label_infotext.text }
        }
    }

    function start() {
        texts = ClassicMode.settings.aboutTexts()
        tabWidget.currentIndex = 0
        tabWidget.firstTab = 0
        formLayout.relayout()
        open()
    }

    WTabWidget {
        id: tabWidget; objectName: "tabWidget"
        tabs: [dlg.tr("About"), dlg.tr("Changelog"), dlg.tr("Project"), dlg.tr("Translation"),
               dlg.tr("Thanks to"), dlg.tr("License"), dlg.tr("Third party libs")]
        Item {
            id: tab; objectName: "tab"
            WLabel {
                id: label_pokerthVersion; objectName: "label_pokerthVersion"
                text: dlg.texts.version || ""
                font.pixelSize: 16; font.bold: true
            }
            Image {
                id: label_logo; objectName: "label_logo"
                source: "qrc:/gfx/logoChip3D.png"
                fillMode: Image.Pad
                horizontalAlignment: Image.AlignLeft; verticalAlignment: Image.AlignVCenter
            }
            WLabel {
                id: label_infotext; objectName: "label_infotext"
                text: dlg.texts.info || ""
                verticalAlignment: Text.AlignTop
            }
            WLabel {
                id: label_3; objectName: "label_3"
                textFormat: Text.RichText
                horizontalAlignment: Text.AlignRight
                text: "<a href=\"https://www.pokerth.net\">https://www.pokerth.net</a>"
                onLinkActivated: function(link) { ExtLink.open(link) }
            }
        }
        Item {
            id: tab_changelog; objectName: "tab_changelog"
            WTextBrowser { id: textBrowser_changelog; objectName: "textBrowser_changelog"
                           autoScroll: false; text: dlg.texts.changelog || "" }
        }
        Item {
            id: tab_2; objectName: "tab_2"
            WTextBrowser { id: textBrowser_2; objectName: "textBrowser_2"
                           autoScroll: false; text: dlg.texts.project || ""
                           onLinkActivated: function(link) { ExtLink.open(link) } }
        }
        Item {
            id: tab_5; objectName: "tab_5"
            WTextBrowser { id: textBrowser_4; objectName: "textBrowser_4"
                           autoScroll: false; text: SettingsManager.translatorsHtml()
                           onLinkActivated: function(link) { ExtLink.open(link) } }
        }
        Item {
            id: tab_4; objectName: "tab_4"
            WTextBrowser { id: textBrowser_3; objectName: "textBrowser_3"
                           autoScroll: false; text: dlg.texts.thanks || "" }
        }
        Item {
            id: tab_3; objectName: "tab_3"
            WTextBrowser { id: textBrowser_licence; objectName: "textBrowser_licence"
                           autoScroll: false; text: dlg.texts.licence || ""
                           onLinkActivated: function(link) { ExtLink.open(link) } }
        }
        Item {
            id: tab_6; objectName: "tab_6"
            WTextBrowser { id: textBrowser_thirdPartyLicenceText; objectName: "textBrowser_thirdPartyLicenceText"
                           autoScroll: false; textFormat: TextEdit.PlainText; text: dlg.texts.thirdParty || "" }
        }
    }
    WPushButton {
        id: okButton; objectName: "okButton"
        text: dlg.tr("Close")
        highlighted: true
        onClicked: dlg.accept()
    }
}
