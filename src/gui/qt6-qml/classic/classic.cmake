# Classic mode of the QML client: the layout of the widget client in QML.
# Everything of it lives in this folder; included by ../CMakeLists.txt.
#
# The classic pages take their texts from the translations of the widget
# client (data/translations/pokerth_<lang>.qm, qsTranslate("<widget class>", ...)),
# so they are deliberately NOT part of the QML client's .ts files.

list(APPEND POKERTH_QML_CLIENT_SRC
    classic/cpp/classicmode.cpp
    classic/cpp/classicstyle.cpp
    classic/cpp/classictable.cpp
    classic/cpp/classicsettings.cpp
    ../qt/styles/cardbackstylereader.cpp
    ../qt/qttools/darkmodehelper.cpp)

qt_add_resources(POKERTH_QML_CLIENT_SRC classic/classic.qrc)
# The pictures of the widget client (prefixes /gfx and /cflags), unchanged.
qt_add_resources(POKERTH_QML_CLIENT_SRC ../qt/resources/pokerth.qrc)
