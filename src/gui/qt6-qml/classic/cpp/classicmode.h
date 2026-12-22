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
#ifndef CLASSICMODE_H
#define CLASSICMODE_H

#include <QObject>
#include <QUrl>
#include <QColor>
#include <QVariantMap>
#include <functional>
#include <boost/shared_ptr.hpp>

class ConfigFile;
class QQmlApplicationEngine;
class QQuickWindow;
#include "classicstyle.h"
#include "classictable.h"
#include "classicsettings.h"
#include "classicformgeometry.h"

/**
 * Switches the QML client between the modern layout (qrc:/pokerth.qml) and
 * the classic mode (qrc:/classic/ClassicMain.qml, the layout of the widget
 * client). Both share the handlers (GameTable, Lobby, ...); a switch replaces
 * only the root window. Config key: QmlClassicMode.
 *
 * In classic mode the widget palette (DarkModeHelper) and the translations
 * of the widget client (data/translations/pokerth_<lang>.qm, used by the
 * classic pages via qsTranslate("<widget class>", ...)) are active.
 */
class ClassicMode : public QObject
{
	Q_OBJECT
	Q_PROPERTY(bool active READ active NOTIFY activeChanged)
	// Classic mode is desktop only; mobile always uses the modern layout.
	Q_PROPERTY(bool available READ available CONSTANT)
	// Software scene graph (config QmlSoftwareRendering, applied at start);
	// softwareRenderingActive tells whether this run uses it.
	Q_PROPERTY(bool softwareRendering READ softwareRendering WRITE setSoftwareRendering NOTIFY softwareRenderingChanged)
	Q_PROPERTY(bool softwareRenderingActive READ softwareRenderingActive NOTIFY softwareRenderingChanged)
	Q_PROPERTY(ClassicStyle *style READ style CONSTANT)
	Q_PROPERTY(ClassicTable *table READ table CONSTANT)
	Q_PROPERTY(ClassicSettings *settings READ settings CONSTANT)
	Q_PROPERTY(ClassicFormGeometry *forms READ forms CONSTANT)
	// true in a root loaded by setActive() (a switch at run time, not the
	// start): no splash screen, a running game is taken over.
	Q_PROPERTY(bool liveSwitch READ liveSwitch CONSTANT)
	// The render type for the texts of the game table (Text.renderType): native
	// glyphs as in the widget client at the original size, scalable (distance
	// field) glyphs as soon as the table is scaled – natively rasterised glyphs
	// would be magnified as pixels (maximised window). Set by the table window.
	// The application palette (DarkModeHelper) for the classic windows, as
	// { active|inactive|disabled: { window: …, windowText: …, … } }: Quick
	// Controls windows take their colours from the platform theme, not from
	// QApplication::setPalette(), so PaletteSync writes these into each window.
	Q_PROPERTY(QVariantMap palette READ paletteMap NOTIFY paletteChanged)
	Q_PROPERTY(int tableTextRender READ tableTextRender WRITE setTableTextRender NOTIFY tableTextRenderChanged)

public:
	ClassicMode(QQmlApplicationEngine *engine, boost::shared_ptr<ConfigFile> config, QObject *parent = nullptr);
	~ClassicMode() override;

	bool active() const { return m_active; }
	static bool available();
	bool softwareRendering() const;
	void setSoftwareRendering(bool on);
	static bool softwareRenderingActive();
	ClassicStyle *style() const { return m_style; }
	ClassicTable *table() const { return m_table; }
	ClassicSettings *settings() const { return m_settings; }
	ClassicFormGeometry *forms() const { return m_forms; }
	bool liveSwitch() const { return m_liveSwitch; }
	QVariantMap paletteMap() const;
	int tableTextRender() const { return m_tableTextRender; }
	void setTableTextRender(int t)
	{
		if (t == m_tableTextRender)
			return;
		m_tableTextRender = t;
		emit tableTextRenderChanged();
	}

	// Load the root of the current mode (once at the start).
	void loadRoot();
	// Called for every new root window (repaint guard in main).
	void setRootLoadedCallback(std::function<void(QQuickWindow *)> cb) { m_rootLoaded = std::move(cb); }

	// Switch the mode; replaces the root window right away.
	Q_INVOKABLE void setActive(bool active);
	// Re-apply the widget palette after a dark mode change (classic only).
	Q_INVOKABLE void applyPalette();
	// The modern client's link colour (Theme.colorLink, per dark/light):
	// rich text (chat, about, forum) takes its links from the application
	// palette, whose default blue is unreadable on the dark modern ground.
	Q_INVOKABLE void setModernLinkColor(const QColor &color);

signals:
	void activeChanged();
	void softwareRenderingChanged();
	void tableTextRenderChanged();
	void paletteChanged();

private:
	QUrl rootUrl() const;

	QQmlApplicationEngine *m_engine;
	boost::shared_ptr<ConfigFile> m_config;
	ClassicStyle *m_style;
	QColor m_modernLink;
	ClassicTable *m_table;
	ClassicSettings *m_settings;
	ClassicFormGeometry *m_forms;
	bool m_active = false;
	int m_tableTextRender = 1; // Text.NativeRendering
	bool m_liveSwitch = false;
	std::function<void(QQuickWindow *)> m_rootLoaded;
};

#endif // CLASSICMODE_H
