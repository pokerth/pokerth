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
#ifndef CLASSICSTYLE_H
#define CLASSICSTYLE_H

#include <QObject>
#include <QVariantMap>
#include <QUrl>
#include <QColor>
#include <QHash>
#include <boost/shared_ptr.hpp>

class ConfigFile;

/**
 * Classic mode: the styles of the widget client for QML.
 *
 * Reads the same files and config keys as the widget client
 * (CurrentGameTableStyle, CurrentCardDeckStyle, Flipside*), so that the
 * classic QML table looks like the widget table with the same settings.
 *  - table: every element of <TableStyle> by name. Picture values are file
 *    URLs (or "" for NULL), colours carry a leading "#".
 *  - cardDir: the folder of the card deck (0.png..51.png, flipside.png).
 *  - flipside: the card back (own file > card back style > deck), as
 *    gameTableImpl::loadFlipside().
 */
class ClassicStyle : public QObject
{
	Q_OBJECT
	Q_PROPERTY(QVariantMap table READ table NOTIFY changed)
	Q_PROPERTY(QUrl tableDir READ tableDir NOTIFY changed)
	Q_PROPERTY(QUrl cardDir READ cardDir NOTIFY changed)
	Q_PROPERTY(QUrl flipside READ flipside NOTIFY changed)
	Q_PROPERTY(bool bigIndexesActionBottom READ bigIndexesActionBottom NOTIFY changed)
	Q_PROPERTY(QUrl appDataDir READ appDataDir CONSTANT)
	Q_PROPERTY(bool darkMode READ darkMode NOTIFY changed)
	Q_PROPERTY(bool dontTranslate READ dontTranslate NOTIFY changed)

public:
	explicit ClassicStyle(boost::shared_ptr<ConfigFile> config, QObject *parent = nullptr);

	QVariantMap table() const { return m_table; }
	QUrl tableDir() const { return m_tableDir; }
	QUrl cardDir() const { return m_cardDir; }
	QUrl flipside() const { return m_flipside; }
	bool bigIndexesActionBottom() const { return m_bigIndexesActionBottom; }
	QUrl appDataDir() const;
	bool darkMode() const;
	bool dontTranslate() const;

	// Card 0..51 of the current deck, -1 → flipside.
	Q_INVOKABLE QUrl card(int index) const;
	// A value of the table style; fallback if the style does not set it (or NULL).
	Q_INVOKABLE QVariant value(const QString &key, const QVariant &fallback = QVariant()) const;
	// A poker string of the style (<key>I18NString), or the English default
	// (as gameTableImpl::refreshGameTableStyle(), DontTranslate... respected).
	Q_INVOKABLE QString i18n(const QString &key, const QString &englishDefault) const;
	// The average colour of a picture's border (top row, left and right
	// column): fills the window beyond the table picture of the responsive
	// classic table. Cached per file.
	Q_INVOKABLE QColor edgeColor(const QString &picture) const;

public slots:
	// Re-read after a settings change (styles, card back, dark mode).
	void reload();

signals:
	void changed();

private:
	mutable QHash<QString, QColor> m_edgeColors;
	void readTableStyle();
	void readCardDeckStyle();
	void readFlipside();
	QString dataPath() const;

	boost::shared_ptr<ConfigFile> m_config;
	QVariantMap m_table;
	QUrl m_tableDir;
	QUrl m_cardDir;
	QUrl m_flipside;
	bool m_bigIndexesActionBottom = false;
};

#endif // CLASSICSTYLE_H
