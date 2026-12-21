/*****************************************************************************
 * PokerTH - The open source texas holdem engine                             *
 * Copyright (C) 2006-2026 PokerTH developers                                *
 *                                                                           *
 * This program is free software: you can redistribute it and/or modify      *
 * it under the terms of the GNU Affero General Public License as            *
 * published by the Free Software Foundation, either version 3 of the        *
 * License, or (at your option) any later version.                           *
 *                                                                           *
 * This program is distributed in the hope that it will be useful,           *
 * but WITHOUT ANY WARRANTY; without even the implied warranty of            *
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the             *
 * GNU Affero General Public License for more details.                       *
 *                                                                           *
 * You should have received a copy of the GNU Affero General Public License  *
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.     *
 *****************************************************************************/
#pragma once

#include <QString>

// The application style sheet of the widget client (pokerth.cpp), shared with
// the classic mode of the QML client: the style sheet turns every widget
// style into QStyleSheetStyle, which changes sizes (e.g. spin boxes), so the
// classic dialogs' geometry (ClassicFormGeometry) needs the very same one.
namespace AppStyleSheet
{
// font of all widgets on the desktop platforms
inline QString desktopFont()
{
#ifdef _WIN32
	return QStringLiteral("QApplication, QWidget, QDialog { font-size: 12px; }");
#elif __APPLE__
	return QStringLiteral("QApplication, QWidget, QDialog { font-size: 11px; }");
#else
	return QStringLiteral("QApplication, QWidget, QDialog { font-family: \"Nimbus Sans L\"; font-size: 12px; }");
#endif
}

// icons of the dialog buttons
inline QString dialogButtons()
{
	return QStringLiteral(" QDialogButtonBox, QMessageBox { dialogbuttonbox-buttons-have-icons: 1; dialog-ok-icon: url(:/gfx/dialog_ok_apply.png); dialog-cancel-icon: url(:/gfx/dialog_close.png); dialog-close-icon: url(:/gfx/dialog_close.png); dialog-yes-icon: url(:/gfx/dialog_ok_apply.png); dialog-no-icon: url(:/gfx/dialog_close.png) }");
}
} // namespace AppStyleSheet
