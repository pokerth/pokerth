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

#include "classicstyle.h"
#include <QImage>

#include "configfile.h"

#include <QDir>
#include <QDomDocument>
#include <QDomElement>
#include <QFile>
#include <QFileInfo>
#include <QApplication>
#include <QPalette>

namespace
{

QDomElement readStyleRoot(const QString &fileName, const QString &section)
{
	QFile f(fileName);
	if (!f.open(QIODevice::ReadOnly))
		return QDomElement();
	QDomDocument doc;
	if (!doc.setContent(&f))
		return QDomElement();
	return doc.documentElement().firstChildElement(section);
}

bool isPicture(const QString &value)
{
	const QString v = value.toLower();
	return v.endsWith(".png") || v.endsWith(".jpg") || v.endsWith(".jpeg")
		   || v.endsWith(".gif") || v.endsWith(".svg") || v.endsWith(".bmp");
}

} // namespace

ClassicStyle::ClassicStyle(boost::shared_ptr<ConfigFile> config, QObject *parent)
	: QObject(parent), m_config(std::move(config))
{
	reload();
}

QString ClassicStyle::dataPath() const
{
	return m_config ? QString::fromUtf8(m_config->readConfigString("AppDataDir").c_str()) : QString();
}

QUrl ClassicStyle::appDataDir() const
{
	return QUrl::fromLocalFile(dataPath());
}

bool ClassicStyle::darkMode() const
{
	// Like DarkModeHelper::isDarkMode() of the widget client: 0 light,
	// 1 dark, 2 follow the system.
	const int mode = m_config ? m_config->readConfigInt("DarkMode") : 2;
	if (mode == 0) return false;
	if (mode == 1) return true;
	return QApplication::palette().color(QPalette::Window).lightness() < 128;
}

void ClassicStyle::reload()
{
	readTableStyle();
	readCardDeckStyle();
	readFlipside();
	emit changed();
}

void ClassicStyle::readTableStyle()
{
	// As GameTableStyleReader::readStyleFile(): the configured file,
	// otherwise the default style.
	QString fileName = m_config ? QString::fromUtf8(m_config->readConfigString("CurrentGameTableStyle").c_str()) : QString();
	QDomElement root = readStyleRoot(fileName, "TableStyle");
	if (root.isNull()) {
		fileName = dataPath() + "gfx/gui/table/default/defaulttablestyle.xml";
		root = readStyleRoot(fileName, "TableStyle");
	}
	const QString dir = QFileInfo(fileName).absolutePath() + "/";
	m_tableDir = QUrl::fromLocalFile(dir);

	m_table.clear();
	for (QDomElement n = root.firstChildElement(); !n.isNull(); n = n.nextSiblingElement()) {
		const QString key = n.tagName();
		QString value = n.attribute("value");
		if (value == "NULL") {
			m_table.insert(key, QString());
		} else if (isPicture(value)) {
			// Pictures are relative to the XML; a missing file counts as NULL.
			m_table.insert(key, QFile::exists(dir + value) ? QUrl::fromLocalFile(dir + value).toString() : QString());
		} else if (key.endsWith("Color")) {
			m_table.insert(key, QString("#") + value);
		} else {
			bool ok = false;
			const int i = value.toInt(&ok);
			m_table.insert(key, ok ? QVariant(i) : QVariant(value));
		}
	}
}

void ClassicStyle::readCardDeckStyle()
{
	QString fileName = m_config ? QString::fromUtf8(m_config->readConfigString("CurrentCardDeckStyle").c_str()) : QString();
	QDomElement root = readStyleRoot(fileName, "CardDeck");
	if (root.isNull()) {
		fileName = dataPath() + "gfx/cards/default_800x480/defaultdeckstyle_800x480.xml";
		root = readStyleRoot(fileName, "CardDeck");
	}
	m_cardDir = QUrl::fromLocalFile(QFileInfo(fileName).absolutePath() + "/");
	m_bigIndexesActionBottom = root.firstChildElement("BigIndexesActionBottom").attribute("value") == "1";
}

void ClassicStyle::readFlipside()
{
	// gameTableImpl::loadFlipside(): own file > card back style > deck.
	m_flipside = QUrl();
	if (m_config) {
		const QString own = QString::fromUtf8(m_config->readConfigString("FlipsideOwnFile").c_str());
		const QString styleFile = QString::fromUtf8(m_config->readConfigString("FlipsideStyleFile").c_str());
		if (m_config->readConfigInt("FlipsideOwn") && !own.isEmpty() && QFile::exists(own)) {
			m_flipside = QUrl::fromLocalFile(own);
		} else if (m_config->readConfigInt("FlipsideStyle") && !styleFile.isEmpty()) {
			QDomElement root = readStyleRoot(styleFile, "CardBack");
			const QString dir = QFileInfo(styleFile).absolutePath() + "/";
			const QString back = root.firstChildElement("Backside").attribute("value");
			if (!back.isEmpty() && QFile::exists(dir + back))
				m_flipside = QUrl::fromLocalFile(dir + back);
		}
	}
	if (m_flipside.isEmpty())
		m_flipside = m_cardDir.resolved(QUrl("flipside.png"));
}

QUrl ClassicStyle::card(int index) const
{
	if (index < 0 || index > 51)
		return m_flipside;
	return m_cardDir.resolved(QUrl(QString::number(index) + ".png"));
}

QVariant ClassicStyle::value(const QString &key, const QVariant &fallback) const
{
	const QVariant v = m_table.value(key);
	if (!v.isValid() || (v.typeId() == QMetaType::QString && v.toString().isEmpty()))
		return fallback;
	return v;
}

bool ClassicStyle::dontTranslate() const
{
	return m_config && m_config->readConfigInt("DontTranslateInternationalPokerStringsFromStyle") != 0;
}

QString ClassicStyle::i18n(const QString &key, const QString &englishDefault) const
{
	if (dontTranslate())
		return englishDefault;
	const QString v = m_table.value(key + "I18NString").toString();
	return v.isEmpty() ? englishDefault : v;
}

QColor ClassicStyle::edgeColor(const QString &picture) const
{
	if (picture.isEmpty())
		return QColor(Qt::black);
	auto it = m_edgeColors.constFind(picture);
	if (it != m_edgeColors.constEnd())
		return *it;
	const QString path = picture.startsWith(QLatin1String("file:")) ? QUrl(picture).toLocalFile() : picture;
	QImage img(path);
	QColor c(Qt::black);
	if (!img.isNull()) {
		img = img.convertToFormat(QImage::Format_RGB32);
		qint64 r = 0, g = 0, b = 0, n = 0;
		auto add = [&](int x, int y) {
			const QRgb p = img.pixel(x, y);
			r += qRed(p); g += qGreen(p); b += qBlue(p); ++n;
		};
		for (int x = 0; x < img.width(); ++x)
			add(x, 0);
		for (int y = 1; y < img.height(); ++y) {
			add(0, y);
			add(img.width() - 1, y);
		}
		if (n)
			c = QColor(int(r / n), int(g / n), int(b / n));
	}
	m_edgeColors.insert(picture, c);
	return c;
}
