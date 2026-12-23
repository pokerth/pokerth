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

#include "classicmode.h"
#include "classicstyle.h"

#include "configfile.h"
#include "qt/qttools/darkmodehelper.h"

#include <QApplication>
#include <QFontDatabase>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QTimer>

ClassicMode::ClassicMode(QQmlApplicationEngine *engine, boost::shared_ptr<ConfigFile> config, QObject *parent)
	: QObject(parent), m_engine(engine), m_config(config), m_style(new ClassicStyle(config, this)), m_table(new ClassicTable(this)),
	  m_settings(new ClassicSettings(config, this)), m_forms(new ClassicFormGeometry(this))
{
	// message box icons of the style (QMessageBox look), image://classicicon/<kind>
	m_engine->addImageProvider(QStringLiteral("classicicon"), new ClassicIconProvider);
	// Remember the system palette before classic mode changes it, so that
	// the modern layout gets it back after a switch.
	DarkModeHelper::storeSystemPalette();
	// The fonts of the widget client, registered as in pokerth.cpp: Nimbus Sans L,
	// the application font on Linux (classic.js fontFamily, the table's font1),
	// and the table's bold font (GameTableStyleReader's font2) - Windows has no
	// DejaVu Sans of its own.
	if (m_config) {
		const QString fonts = QString::fromUtf8(m_config->readConfigString("AppDataDir").c_str())
							  + QStringLiteral("fonts/");
		if (QFontDatabase::families().indexOf(QStringLiteral("Nimbus Sans L")) < 0)
			QFontDatabase::addApplicationFont(fonts + QStringLiteral("n019003l.pfb"));
		if (QFontDatabase::families().indexOf(QStringLiteral("DejaVu Sans")) < 0)
			QFontDatabase::addApplicationFont(fonts + QStringLiteral("DejaVuSans-Bold.ttf"));
	}
	m_active = available() && m_config && m_config->readConfigInt("QmlClassicMode") != 0;
}

bool ClassicMode::available()
{
#if defined(Q_OS_ANDROID) || defined(Q_OS_IOS)
	return false;
#else
	return true;
#endif
}

bool ClassicMode::softwareRendering() const
{
	return m_config && m_config->readConfigInt("QmlSoftwareRendering") != 0;
}

void ClassicMode::setSoftwareRendering(bool on)
{
	if (!m_config || on == softwareRendering())
		return;
	m_config->writeConfigInt("QmlSoftwareRendering", on ? 1 : 0);
	m_config->writeBuffer();
	emit softwareRenderingChanged();
}

bool ClassicMode::softwareRenderingActive()
{
	// what a live window really uses (falls back to the requested backend)
	for (QWindow *w : QGuiApplication::topLevelWindows()) {
		if (auto *qw = qobject_cast<QQuickWindow *>(w)) {
			if (QSGRendererInterface *ri = qw->rendererInterface())
				return ri->graphicsApi() == QSGRendererInterface::Software;
		}
	}
	return QQuickWindow::sceneGraphBackend() == QLatin1String("software");
}

ClassicMode::~ClassicMode() = default;

QUrl ClassicMode::rootUrl() const
{
	return QUrl(m_active ? QStringLiteral("qrc:/classic/ClassicMain.qml") : QStringLiteral("qrc:/pokerth.qml"));
}

void ClassicMode::applyPalette()
{
	if (m_active) {
		DarkModeHelper::applyPalette(m_config.get());
	} else {
		QPalette pal = DarkModeHelper::createLightPalette();
		if (m_modernLink.isValid()) {
			pal.setColor(QPalette::Link, m_modernLink);
			pal.setColor(QPalette::LinkVisited, m_modernLink);
		}
		QApplication::setPalette(pal);
	}
	m_style->reload();
	emit paletteChanged();
}

void ClassicMode::setModernLinkColor(const QColor &color)
{
	if (color == m_modernLink)
		return;
	m_modernLink = color;
	if (!m_active)
		applyPalette();
}

QVariantMap ClassicMode::paletteMap() const
{
	static const struct { const char *name; QPalette::ColorRole role; } roles[] = {
		{"window", QPalette::Window}, {"windowText", QPalette::WindowText},
		{"base", QPalette::Base}, {"alternateBase", QPalette::AlternateBase},
		{"text", QPalette::Text}, {"button", QPalette::Button},
		{"buttonText", QPalette::ButtonText}, {"brightText", QPalette::BrightText},
		{"highlight", QPalette::Highlight}, {"highlightedText", QPalette::HighlightedText},
		{"link", QPalette::Link}, {"linkVisited", QPalette::LinkVisited},
		{"light", QPalette::Light}, {"midlight", QPalette::Midlight},
		{"mid", QPalette::Mid}, {"dark", QPalette::Dark}, {"shadow", QPalette::Shadow},
		{"toolTipBase", QPalette::ToolTipBase}, {"toolTipText", QPalette::ToolTipText},
		{"placeholderText", QPalette::PlaceholderText},
	};
	static const struct { const char *name; QPalette::ColorGroup group; } groups[] = {
		{"active", QPalette::Active}, {"inactive", QPalette::Inactive}, {"disabled", QPalette::Disabled},
	};
	const QPalette pal = QApplication::palette();
	QVariantMap result;
	for (const auto &g : groups) {
		QVariantMap colors;
		for (const auto &r : roles)
			colors.insert(QLatin1String(r.name), pal.color(g.group, r.role));
		result.insert(QLatin1String(g.name), colors);
	}
	return result;
}

void ClassicMode::loadRoot()
{
	// The widget client's strings are part of the QML translations
	// (classic/tools/import_widget_translations.py); the root installs them.
	applyPalette();
	// Classic: glyphs from the native rasterizer like the widget client
	// (distance field text looks different at 12 px); applies to text
	// items created from now on, i.e. the new root.
	QQuickWindow::setTextRenderType(m_active ? QQuickWindow::NativeTextRendering
											 : QQuickWindow::QtTextRendering);
	m_engine->load(rootUrl());
	const auto roots = m_engine->rootObjects();
	if (!roots.isEmpty())
		if (auto *w = qobject_cast<QQuickWindow *>(roots.last()); w && m_rootLoaded)
			m_rootLoaded(w);
}

void ClassicMode::setActive(bool active)
{
	if (active == m_active || (active && !available()))
		return;
	m_active = active;
	if (m_config) {
		m_config->writeConfigInt("QmlClassicMode", active ? 1 : 0);
		m_config->writeBuffer();
	}
	emit activeChanged();

	// Deferred: the call usually comes from a button of the old root.
	QTimer::singleShot(0, this, [this]() {
		// Deleted right away (we are out of the old root's handler here):
		// with deleteLater() the old types would still be alive during
		// clearComponentCache() and get mixed with the new root's
		// ("Unable to assign StackView_QMLTYPE_x to StackView_QMLTYPE_y").
		const QList<QObject *> roots = m_engine->rootObjects();
		for (QObject *root : roots) {
			if (auto *w = qobject_cast<QQuickWindow *>(root))
				w->hide();
			delete root;
		}
		m_engine->collectGarbage();
		m_engine->clearComponentCache();
		m_liveSwitch = true;
		loadRoot();
	});
}
