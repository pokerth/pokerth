import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Universal
import QtQuick.Effects
import QtQuick.Layouts

import "../config" as Config
import "../components"

Rectangle {
    id: preLoaderPage
    objectName: "preLoaderPage"
    visible: true
    width: mainWindow.width
    height: mainWindow.height
    color: "transparent"

    // Setting "disable splash screen on startup" (config key
    // DisableSplashScreenOnStartup). If it is on, the PreLoader is not shown at
    // all but replaced by the StartPage right away.
    readonly property bool splashDisabled:
        (typeof SettingsManager !== "undefined" && SettingsManager)
            ? SettingsManager.disableSplashScreen : false

    // A switch from the classic layout at run time: no splash, and a running
    // local game is taken over (StartPage → GamePage; leaving the game pops
    // back to the StartPage, see performLeaveGame).
    readonly property bool liveSwitch:
        (typeof ClassicMode !== "undefined" && ClassicMode) ? ClassicMode.liveSwitch : false

    Component.onCompleted: {
        if (preLoaderPage.splashDisabled || preLoaderPage.liveSwitch) {
            preLoaderProgressInfoTextTimer.running = false
            preLoaderDoneTimer.running = false
            // Rebuild the stack only after construction has finished (not synchronously
            // in onCompleted of the initialItem).
            var resumeGame = preLoaderPage.liveSwitch
                    && typeof GameTable !== "undefined" && GameTable && GameTable.isLocalGameRunning()
            // switched during an internet session (connected to the server):
            // the lobby, the waiting room of the joined game, the running table
            var resumeLobby = preLoaderPage.liveSwitch
                    && typeof GameTable !== "undefined" && GameTable && GameTable.isInternetGameRunning()
            Qt.callLater(function() {
                mainStackView.replaceCurrentItem(mainWindow.startPage)
                if (resumeGame) {
                    mainStackView.push("GamePage.qml")
                } else if (resumeLobby) {
                    mainStackView.push("LobbyPage.qml")
                    if (Lobby.isInGame) mainStackView.push("GameWaitPage.qml")
                    if (Lobby.atRunningTable) mainStackView.push("GamePage.qml")
                }
            })
        }
    }

    Image {
        id: preLoaderBackground
        anchors.fill: parent
        source: "../resources/startWindowBackground.png"
        fillMode: Image.PreserveAspectCrop
        visible: false
    }

    MultiEffect {
        source: preLoaderBackground
        anchors.fill: preLoaderBackground
        blurEnabled: true
        blurMax: 64
        blur: 0.3
    }

    ColumnLayout {
        id: preLoaderContentLayout
        anchors.fill: parent
        Rectangle {
            id: progressBox
            Layout.alignment: Qt.AlignCenter
            Layout.preferredWidth: 270
            Layout.preferredHeight: 180
            color: Config.Theme.colorBox
            radius: 5
            opacity: 0.8

            ColumnLayout {
                id: preLoaderProgressRows
                anchors.fill: parent

                SvgIcon {
                    id: preLoaderProgressIconPokerTH
                    Layout.alignment: Qt.AlignCenter
                    Layout.preferredWidth: 96
                    Layout.preferredHeight: 96
                    Layout.topMargin: 10
                    source: "../resources/pokerth.svg"
                }

                ProgressBar {
                    id: preLoaderProgressBar
                    indeterminate: true
                    Layout.alignment: Qt.AlignCenter
                    Layout.preferredWidth: parent.width / 6 * 4
                    Universal.accent: Config.StaticData.palette.secondary.col200
                }

                RowLayout {
                    id: preLoaderProgressInfo
                    Layout.alignment: Qt.AlignBottom
                    Layout.fillHeight: true
                    Layout.margins: 8
                    spacing: 8

                    SvgIcon {
                        id: preLoaderProgressInfoIconConsole
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        source: "../resources/terminal.svg"
                        //color: Config.StaticData.palette.secondary.col200
                    }

                    AppText {
                        id: preLoaderProgressInfoText
                        property int messageIndex: Math.floor(Math.random() * Config.StaticData.progressMessages.length)
                        text: Config.StaticData.progressMessages[messageIndex]
                        color: Config.StaticData.palette.secondary.col200
                        font.pointSize: 12

                        Timer {
                            id: preLoaderProgressInfoTextTimer
                            interval: 1500
                            running: true
                            repeat: true
                            onTriggered: preLoaderProgressInfoText.messageIndex = Math.floor(Math.random() * Config.StaticData.progressMessages.length)
                        }

                        Timer {
                            id: preLoaderDoneTimer
                            interval: 5000 // @FIXME: increase in productive mode
                            running: true
                            repeat: false
                            onTriggered: {
                                preLoaderProgressInfoTextTimer.running = false;
                                mainStackView.replaceCurrentItem(mainWindow.startPage);
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            id: preLoaderFooter
            Layout.alignment: Qt.AlignBottom
            Layout.fillHeight: true
            Layout.preferredWidth: parent.width
            Layout.leftMargin: parent.width / 2 - preLoaderFooterText.width / 2

            Item {
                Layout.preferredHeight: 16
                Layout.bottomMargin: 12

                AppText {
                    id: preLoaderFooterText
                    text: qsTr("PokerTH - v2.1.12")
                    color: Config.StaticData.palette.secondary.col200
                    font.pointSize: 12
                    style: Text.Outline
                    styleColor: Config.StaticData.palette.secondary.col600
                }

                MultiEffect {
                    source: preLoaderFooterText
                    anchors.fill: preLoaderFooterText
                    shadowEnabled: true
                    shadowColor: Config.StaticData.palette.secondary.col700
                    shadowHorizontalOffset: 2
                    shadowVerticalOffset: 2
                    shadowOpacity: 1
                    autoPaddingEnabled: true
                }
            }
        }
    }
}
