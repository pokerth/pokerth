# Classic mode of the QML client: the layout of the widget client in QML.
# Everything of it lives in this folder; included by ../CMakeLists.txt.
#
# The classic pages use the widget client's strings (qsTranslate("<widget
# class>", ...)); their translations are imported into the QML client's .ts
# files (classic/tools/import_widget_translations.py).

list(APPEND POKERTH_QML_CLIENT_SRC
    classic/cpp/classicmode.cpp
    classic/cpp/classicstyle.cpp
    classic/cpp/classictable.cpp
    classic/cpp/classicsettings.cpp
    classic/cpp/classicformgeometry.cpp
    ../qt/settingsdialog/myavatarbutton.cpp
    ../qt/settingsdialog/myhpavatarbutton.cpp
    ../qt/styles/cardbackstylereader.cpp
    ../qt/qttools/darkmodehelper.cpp)

qt_add_resources(POKERTH_QML_CLIENT_SRC classic/classic.qrc)
# The pictures of the widget client (prefixes /gfx and /cflags), unchanged.
qt_add_resources(POKERTH_QML_CLIENT_SRC ../qt/resources/pokerth.qrc)

# The widget client's forms, built invisibly by ClassicFormGeometry: Qt's own
# layouts give the classic dialogs their geometry in every language.
# (AUTOUIC generates ui_<form>.h from the include in classicformgeometry.cpp)
list(APPEND CMAKE_AUTOUIC_SEARCH_PATHS ${CMAKE_CURRENT_SOURCE_DIR}/../qt)
include_directories(${CMAKE_CURRENT_SOURCE_DIR}/../qt/settingsdialog)
