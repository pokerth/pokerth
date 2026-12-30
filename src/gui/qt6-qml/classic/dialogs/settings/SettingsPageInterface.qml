import QtQuick
import QtQuick.Controls.Fusion

import "../../widgets"
import "../../../config" as Config

// Generated from the widget client (settingsdialog.ui, page "page") by
// uidriver/gen/settings_gen.py, then maintained by hand.
SettingsPage {
    id: page
    objectName: "page"
    width: 567; height: 469
    // config bindings: [item, property, key] (settingsDialogImpl)
    bindings: [
        [checkBox_showRightToolbox, "checked", "ShowRightToolBox"],
        [checkBox_showFadeOutCardsAnimation, "checked", "ShowFadeOutCardsAnimation"],
        [checkBox_alternateFKeysUserActionMode, "checked", "AlternateFKeysUserActionMode"],
        [checkBox_showBlindButtons, "checked", "ShowBlindButtons"],
        [checkBox_showPotPercentButtons, "checked", "ShowPotPercentButtons"],
        [checkBox_dontTranslatePokerStrings, "checked", "DontTranslateInternationalPokerStringsFromStyle"],
        [checkBox_cardsChanceMonitor, "checked", "ShowCardsChanceMonitor"],
        [checkBox_antiPeekMode, "checked", "AntiPeekMode"],
        [checkBox_showFlipCardsAnimation, "checked", "ShowFlipCardsAnimation"],
        [checkBox_showLeftToolbox, "checked", "ShowLeftToolBox"],
        [checkBox_disableSplashscreen, "checked", "DisableSplashScreenOnStartup"],
        [checkBox_showCountryFlagInAvatar, "checked", "ShowCountryFlagInAvatar"],
        [checkBox_UseLobbyChat, "checked", "UseLobbyChat"],
        [checkBox_enableBetInputFocusSwitch, "checked", "EnableBetInputFocusSwitch"],
        [checkBox_enableAccidentallyCallBlocker, "checked", "AccidentallyCallBlocker"],
        [checkBox_dontHideAvatarsOfIgnored, "checked", "DontHideAvatarsOfIgnored"],
        [checkBox_showPingStateInAvatar, "checked", "ShowPingStateInAvatar"],
        [checkBox_disableEmojiReactions, "checked", "DisableEmojiReactions"],
        [checkBox_allowChatTranslation, "checked", "AllowChatTranslation"],
        [checkBox_ShowCommunityContent, "checked", "ShowCommunityContent"],
        [checkBox_softwareRendering, "checked", "QmlSoftwareRendering"],
        [checkBox_chatTimestamp, "checked", "ShowChatTimestamp"],
    ]
    // One option set for both layouts: the QML client's options plus the
    // widget client's. The modern layout's own options are shown greyed out
    // (the classic layout does not use them); the strings come from the modern
    // settings (context GuiSettings), so that they are translated only once.
    property bool inGame: false
    // the language list is filled at run time
    function formState(st) {
        st["comboBox_switchLanguage"] = { items: comboBox_switchLanguage.model }
        st["label_layout"] = { text: label_layout.text }
        st["comboBox_layout"] = { items: comboBox_layout.model }
    }
    // settingsDialogImpl's language list (codes of the config file), in a
    // fixed order (the widget client's QSet order is random)
    property var languages: []
    property int loadedLanguageIndex: -1
    function load(isInGame) {
        loadBindings()
        inGame = isInGame
        languages = ClassicMode.settings.languages()
        // findData(): no entry selected for an unknown language
        var cur = String(SettingsManager.language).split("_")[0]
        var idx = -1
        for (var i = 0; i < languages.length; ++i)
            if (languages[i].code === cur) idx = i
        comboBox_switchLanguage.currentIndex = idx
        loadedLanguageIndex = idx
        comboBox_darkMode.currentIndex = Config.StaticData.darkModeChoice()
        comboBox_layout.currentIndex = 1
        checkBox_reduceEffects.checked = SettingsManager.readConfigInt("QmlReduceEffects") !== 0
        checkBox_blindsBadge.checked = Config.Parameters.showBlindsBadge
        checkBox_dealAnimation.checked = Config.Parameters.dealAnimation
        checkBox_tooltips.checked = Config.Parameters.showTooltips
        checkBox_guide.checked = Config.Parameters.guideOn
        checkBox_keepSeats.checked = Config.Parameters.keepEmptySeats
        checkBox_forumNews.checked = Config.Parameters.showForumNews
        checkBox_communitySuggest.checked = Config.Parameters.showCommunitySuggest
    }
    function save() {
        saveBindings()
        // the language takes effect right away (the widget client needed a
        // restart): QML retranslates the whole interface
        // only a selection the user changed is written
        var lang = languages[comboBox_switchLanguage.currentIndex]
        if (lang && comboBox_switchLanguage.currentIndex !== loadedLanguageIndex)
            Config.StaticData.chooseLanguage(Config.StaticData.configLanguageToLocale(lang.code), lang.code)
        if (Config.StaticData.chooseDarkMode(comboBox_darkMode.currentIndex))
            ClassicMode.applyPalette()
        // the QML client keeps a runtime copy (Config.Parameters)
        Config.Parameters.showCommunityContent = checkBox_ShowCommunityContent.checked
        return true
    }
    // switching the layout replaces the whole window, after the dialog closed
    function afterSave() {
        if (comboBox_layout.currentIndex === 0)
            ClassicMode.setActive(false)
    }

    WLabel {
        id: label_19; objectName: "label_19"
        x: 9; y: 9; width: 549; height: 14
        text: qsTranslate("settingsDialog", "Interface")
        font.bold: true
    }
    WLine {
        id: line_6; objectName: "line_6"
        x: 9; y: 29; width: 549; height: 3
    }
    WTabWidget {
        id: tabWidget_3; objectName: "tabWidget_3"
        x: 9; y: 38; width: 549; height: 422
        tabs: [qsTranslate("settingsDialog", "Common"), qsTranslate("settingsDialog", "Network / Internet Game"),
               qsTranslate("GuiSettings", "Layout")]
        Item {
            id: tab_7; objectName: "tab_7"
            x: 2; y: 26; width: 545; height: 394
            // classic only (not in settingsdialog.ui, added by ClassicFormGeometry):
            // the layout choice as the first row, as in the modern settings
            WLabel {
                id: label_layout; objectName: "label_layout"
                x: 9; y: 9; width: 64; height: 22
                text: qsTranslate("GuiSettings", "Layout:")
            }
            WComboBox {
                id: comboBox_layout; objectName: "comboBox_layout"
                // switching replaces the whole window; a local game and an
                // internet session are taken over by the other layout, a network
                // (LAN) game is not
                enabled: !(Lobby.isInGame && !GameTable.isInternetGameRunning())
                x: 79; y: 9; width: 253; height: 22
                model: [qsTranslate("GuiSettings", "Modern"), qsTranslate("GuiSettings", "Classic (widget client)")]
            }
            WLabel {
                id: label_14; objectName: "label_14"
                x: 9; y: 9; width: 64; height: 22
                text: qsTranslate("settingsDialog", "Language:")
            }
            WComboBox {
                id: comboBox_switchLanguage; objectName: "comboBox_switchLanguage"
                x: 79; y: 9; width: 253; height: 22
                model: page.languages.map(function(l) { return l.label })
            }
            WLabel {
                id: label_darkMode; objectName: "label_darkMode"
                x: 338; y: 9; width: 76; height: 22
                text: qsTranslate("settingsDialog", "Appearance:")
            }
            WComboBox {
                id: comboBox_darkMode; objectName: "comboBox_darkMode"
                x: 420; y: 9; width: 116; height: 22
                model: [qsTranslate("settingsDialog", "Auto (System)"), qsTranslate("settingsDialog", "Light"), qsTranslate("settingsDialog", "Dark")]
            }
            WCheckBox {
                id: checkBox_showRightToolbox; objectName: "checkBox_showRightToolbox"
                x: 9; y: 37; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Show right toolbox")
                checked: true
            }
            WCheckBox {
                id: checkBox_showFadeOutCardsAnimation; objectName: "checkBox_showFadeOutCardsAnimation"
                x: 9; y: 89; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Show fade-out animation for non-winning cards")
                checked: true
            }
            WCheckBox {
                id: checkBox_alternateFKeysUserActionMode; objectName: "checkBox_alternateFKeysUserActionMode"
                x: 9; y: 141; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Reverse order of F-Keys (F1 - F4)")
            }
            WCheckBox {
                id: checkBox_showBlindButtons; objectName: "checkBox_showBlindButtons"
                x: 9; y: 167; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Show buttons for small blind and big blind")
                checked: true
            }
            WCheckBox {
                id: checkBox_showPotPercentButtons; objectName: "checkBox_showPotPercentButtons"
                x: 9; y: 297; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Show 33%/50%/100% pot bet sizing buttons")
                checked: true
            }
            WCheckBox {
                id: checkBox_dontTranslatePokerStrings; objectName: "checkBox_dontTranslatePokerStrings"
                x: 9; y: 271; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Don't translate poker strings like check, call, raise from game table style")
            }
            WCheckBox {
                id: checkBox_cardsChanceMonitor; objectName: "checkBox_cardsChanceMonitor"
                x: 9; y: 193; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Show cards chance monitor")
                checked: true
            }
            WCheckBox {
                id: checkBox_antiPeekMode; objectName: "checkBox_antiPeekMode"
                x: 9; y: 219; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Show own cards only on mouse click")
            }
            WCheckBox {
                id: checkBox_showFlipCardsAnimation; objectName: "checkBox_showFlipCardsAnimation"
                x: 9; y: 115; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Show flip-card animation")
                checked: true
            }
            WCheckBox {
                id: checkBox_showLeftToolbox; objectName: "checkBox_showLeftToolbox"
                x: 9; y: 63; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Show left toolbox")
                checked: true
            }
            WCheckBox {
                id: checkBox_disableSplashscreen; objectName: "checkBox_disableSplashscreen"
                x: 9; y: 245; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Disable splashscreen on startup")
            }
        }
        Item {
            id: tab_8; objectName: "tab_8"
            x: 2; y: 26; width: 545; height: 394
            WCheckBox {
                id: checkBox_showCountryFlagInAvatar; objectName: "checkBox_showCountryFlagInAvatar"
                x: 9; y: 9; width: 340; height: 20
                text: qsTranslate("settingsDialog", "Show country flag in the corner of avatar")
                checked: true
            }
            WCheckBox {
                id: checkBox_UseLobbyChat; objectName: "checkBox_UseLobbyChat"
                x: 9; y: 139; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Show lobby chat")
                checked: true
            }
            WCheckBox {
                id: checkBox_enableBetInputFocusSwitch; objectName: "checkBox_enableBetInputFocusSwitch"
                x: 9; y: 61; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Switch keyboard focus to bet-input-field if it's your turn")
            }
            WCheckBox {
                id: checkBox_enableAccidentallyCallBlocker; objectName: "checkBox_enableAccidentallyCallBlocker"
                x: 9; y: 87; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Activate the \"accidentally call after big raise\" blocker")
                checked: true
            }
            WCheckBox {
                id: checkBox_dontHideAvatarsOfIgnored; objectName: "checkBox_dontHideAvatarsOfIgnored"
                x: 9; y: 113; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Do not hide avatars of players which are on the ignore list")
            }
            WCheckBox {
                id: checkBox_showPingStateInAvatar; objectName: "checkBox_showPingStateInAvatar"
                x: 9; y: 35; width: 340; height: 20
                text: qsTranslate("settingsDialog", "Show network state color in the corner of the avatar")
                checked: true
            }
            WCheckBox {
                id: checkBox_disableEmojiReactions; objectName: "checkBox_disableEmojiReactions"
                x: 9; y: 165; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Disable emoji reactions")
            }
            WCheckBox {
                id: checkBox_allowChatTranslation; objectName: "checkBox_allowChatTranslation"
                ToolTip.text: qsTranslate("settingsDialog", "Shows a globe symbol next to incoming chat messages. Tapping it translates that message into your selected language using an external service (Google Translate, or MyMemory as a fallback). Nothing is sent until you tap it."); ToolTip.visible: hovered
                x: 9; y: 265; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Offer chat translation (globe symbol next to messages)")
                checked: true
            }
            WCheckBox {
                id: checkBox_ShowCommunityContent; objectName: "checkBox_ShowCommunityContent"
                ToolTip.text: qsTranslate("settingsDialog", "Enables the official community tournament templates (BBC Steps, Monthly Cup, WEC) in the create-game dialog and the \"Suggest players\" button in the waiting room of your own BBC/WEC invite game. Only relevant for the few BBC/WEC hosts."); ToolTip.visible: hovered
                x: 9; y: 365; width: 527; height: 20
                text: qsTranslate("settingsDialog", "Community tournaments (BBC/WEC templates + player suggestion)")
            }
        }
        Item {
            id: tab_layout; objectName: "tab_layout"
            // not part of settingsdialog.ui: the geometry of the other tab pages
            x: tab_7.x; y: tab_7.y; width: tab_7.width; height: tab_7.height
            WCheckBox {
                id: checkBox_softwareRendering; objectName: "checkBox_softwareRendering"
                x: 9; y: 9; width: 527; height: 20
                text: qsTranslate("GuiSettings", "Software rendering – for old graphics hardware (after restart)")
            }
            // a QML client option the classic chats use as well
            WCheckBox {
                id: checkBox_chatTimestamp; objectName: "checkBox_chatTimestamp"
                x: 9; y: 35; width: 527; height: 20
                text: qsTranslate("GuiSettings", "Show timestamp in chat")
            }
            WGroupBox {
                id: groupBox_modernOnly; objectName: "groupBox_modernOnly"
                x: 9; y: 64; width: 527; height: 240
                title: qsTranslate("GuiSettings", "Modern layout only:")
                parentColor: tabPaneColor
                enabled: false
                WCheckBox { id: checkBox_reduceEffects; x: 12; y: 25; width: 503; height: 20
                            text: qsTranslate("GuiSettings", "Reduce graphics effects (shadows/glow) – for low-end systems") }
                WCheckBox { id: checkBox_tooltips; x: 12; y: 51; width: 503; height: 20
                            text: qsTranslate("GuiSettings", "Show tooltips") }
                WCheckBox { id: checkBox_guide; x: 12; y: 77; width: 503; height: 20
                            text: qsTranslate("GuiSettings", "Ace’s Help: explain each screen the first time") }
                WCheckBox { id: checkBox_keepSeats; x: 12; y: 103; width: 503; height: 20
                            text: qsTranslate("GuiSettings", "Keep seats of players who left the table (remaining player boxes stay in place)") }
                WCheckBox { id: checkBox_forumNews; x: 12; y: 129; width: 503; height: 20
                            text: qsTranslate("GuiSettings", "Show forum news") }
                WCheckBox { id: checkBox_communitySuggest; x: 12; y: 155; width: 503; height: 20
                            text: qsTranslate("GuiSettings", "Suggest players in your own community games") }
                WCheckBox { id: checkBox_blindsBadge; x: 12; y: 181; width: 503; height: 20
                            text: qsTranslate("GuiSettings", "Show the blinds and their next raise in the status bar") }
                WCheckBox { id: checkBox_dealAnimation; x: 12; y: 207; width: 503; height: 20
                            text: qsTranslate("GuiSettings", "Card dealing animation (flying cards)") }
            }
        }
    }
}
