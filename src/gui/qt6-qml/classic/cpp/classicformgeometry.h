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

#include <QHash>
#include <QObject>
#include <QSize>
#include <QVariantMap>

class QDialog;
class QWidget;

// Geometry of the classic dialogs from Qt's own layouts: the widget client's
// form (uic, the same .ui) is built once, invisibly, with the application's
// style and translations; for a request it takes over the visibility and the
// dynamic combo box contents of the QML items, lets QLayout lay it out and
// returns every named widget's rectangle relative to the dialog. The QML
// side positions its items from that (relative to the nearest named
// ancestor), so the classic dialogs follow the widget client's layouts in
// every language.
class ClassicFormGeometry : public QObject
{
	Q_OBJECT
public:
	explicit ClassicFormGeometry(QObject *parent = nullptr);
	~ClassicFormGeometry() override;

	// form: "settingsDialog". state: { "<objectName>": { visible: bool,
	// items: [strings] (combo box), text: string,
	// currentIndex: int (tab/stacked widget) } }. size: requested dialog
	// size (0x0: the form's size, at least its minimum size).
	// fontPx: font size of the form (0: the application's); zoom: factor for
	// the fixed minimum/maximum sizes of its widgets.
	// Returns { dialog: {w, h, minW, minH}, items: { "<objectName>": {x, y, w, h} } }.
	Q_INVOKABLE QVariantMap layout(const QString &form, const QVariantMap &state, int width = 0, int height = 0,
								   int fontPx = 0, qreal zoom = 1.0);
	// The translated text of a label/button of the form, for texts whose
	// translation key is the whole rich text of the .ui (retranslateUi)
	Q_INVOKABLE QString text(const QString &form, const QString &objectName);

private:
	QDialog *form(const QString &name);
	static void place(QWidget *w);
	QHash<QString, QSize> m_formSize;
};
