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
#include "classicsettings.h"
#include <QFontMetricsF>
#include <QPainterPath>
#include <QPainter>

#include "configfile.h"
#include "game_defs.h"
#include "core/appimage_utils.h"
#include "core/avatarimport.h"
#include "net/socket_startup.h"
#include "qt/styles/cardbackstylereader.h"

#include <QApplication>
#include <QCoreApplication>
#include <QDate>
#include <QDir>
#include <QRegularExpression>
#include <QTextStream>
#include <QFileDialog>
#include <QDomDocument>
#include <QDomElement>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QStyle>
#include <QUrl>
#include <algorithm>
#include <cstdlib>

namespace
{

// enum StyleType of settingsDialogImpl
enum { POKERTH_DISTRIBUTED_STYLE, ADDITIONAL_STYLE };

const int GT_STYLE_FILE_VERSION = 3;   // POKERTH_GT_STYLE_FILE_VERSION
const int CD_STYLE_FILE_VERSION = 2;   // POKERTH_CD_STYLE_FILE_VERSION

QString wtr(const char *context, const char *text)
{
	return QCoreApplication::translate(context, text);
}

bool isPicture(const QString &value)
{
	const QString v = value.toLower();
	return v.endsWith(".png") || v.endsWith(".jpg") || v.endsWith(".jpeg")
		   || v.endsWith(".gif") || v.endsWith(".svg") || v.endsWith(".bmp");
}

// tag -> value of one section of a style file
QMap<QString, QString> readSection(const QString &file, const QString &section, bool *otherSection = nullptr,
								   const QString &other = QString())
{
	QMap<QString, QString> m;
	QFile f(file);
	if (!f.open(QIODevice::ReadOnly))
		return m;
	QDomDocument doc;
	doc.setContent(f.readAll());
	if (doc.documentElement().isNull())
		return m;
	if (otherSection)
		*otherSection = !other.isEmpty() && !doc.documentElement().firstChildElement(other).isNull();
	const QDomElement list = doc.documentElement().firstChildElement(section);
	for (QDomElement n = list.firstChildElement(); !n.isNull(); n = n.nextSiblingElement())
		m.insert(n.tagName(), n.attribute("value"));
	return m;
}

QVariantMap baseEntry(const QString &file, const QString &description, const QString &maintainer, bool distributed)
{
	QVariantMap e;
	e["file"] = file;
	e["description"] = description;
	e["maintainer"] = maintainer;
	e["distributed"] = distributed;
	e["type"] = distributed ? POKERTH_DISTRIBUTED_STYLE : ADDITIONAL_STYLE;
	return e;
}

// the preview as the widget client shows it: scaled into 160x120 when it is
// higher than 160 or wider than 120 (sic, settingsDialogImpl)
void setPreview(QVariantMap &e, const QString &previewFile)
{
	e["preview"] = previewFile.isEmpty() ? QUrl() : QUrl::fromLocalFile(previewFile);
	const QSize s = QImageReader(previewFile).size();
	e["scalePreview"] = s.height() > 160 || s.width() > 120;
}

} // namespace

ClassicSettings::ClassicSettings(boost::shared_ptr<ConfigFile> config, QObject *parent)
	: QObject(parent), m_config(std::move(config))
{
}

QString ClassicSettings::dataPath() const
{
	return m_config ? QString::fromUtf8(m_config->readConfigString("AppDataDir").c_str()) : QString();
}

// GameTableStyleReader::readStyleFile() with myW set (settings dialog):
// fields missing against the default style, pictures that do not exist,
// the style file version.
QVariantMap ClassicSettings::tableStyle(const QString &file, bool distributed) const
{
	const QString defaultFile = dataPath() + "gfx/gui/table/default/defaulttablestyle.xml";
	bool fallback = !QFile::exists(file);
	const QString current = fallback ? defaultFile : file;
	const QString dir = QFileInfo(current).absolutePath() + "/";

	bool isDeck = false;
	const QMap<QString, QString> st = readSection(current, "TableStyle", &isDeck, "CardDeck");
	const QMap<QString, QString> def = readSection(defaultFile, "TableStyle");

	QVariantMap e = baseEntry(file, st.value("StyleDescription"), st.value("StyleMaintainerName"), distributed);
	e["fallback"] = fallback;
	e["loaded"] = !st.isEmpty() && !isDeck;
	if (st.isEmpty())
		return e;

	bool fieldsLeft = false, picsLeft = false;
	for (auto it = def.constBegin(); it != def.constEnd(); ++it) {
		const QString v = st.value(it.key());
		if (v.isEmpty()) {
			fieldsLeft = true;
		} else if (isPicture(it.value()) && v != "NULL" && !QFile::exists(dir + v)) {
			picsLeft = true;
		}
	}
	const QString version = st.value("PokerTHStyleFileVersion");
	QString tip;
	bool ok = false;
	if (!fieldsLeft && !picsLeft && !version.isEmpty() && version.toInt() == GT_STYLE_FILE_VERSION) {
		ok = true;
		tip = wtr("GameTableStyleReader", "Everything OK!");
	} else if (!version.isEmpty() && version.toInt() != GT_STYLE_FILE_VERSION) {
		tip = wtr("GameTableStyleReader", "This style is outdated, please contact style maintainer for this issue.");
	} else if (picsLeft) {
		tip = wtr("GameTableStyleReader", "Some pictures are missing, please contact style maintainer for this issue.");
	} else if (fieldsLeft) {
		tip = wtr("GameTableStyleReader", "Some style fields are missing, please contact style maintainer for this issue.");
	}
	e["ok"] = ok;
	e["stateTip"] = tip;

	// settingsDialogImpl::showCurrentGameTableStylePreview()
	auto field = [&](const QString &k) { const QString v = st.value(k); return v.isEmpty() ? def.value(k) : v; };
	const QString maintainerName = wtr("settingsDialogImpl", "Maintainer Name");
	QString windows;
	if (field("IfFixedWindowSize").toInt()) {
		windows = "<b>" + wtr("settingsDialogImpl", "Window behavior") + ":</b> " + wtr("settingsDialogImpl", "fixed")
				  + "<br><b>" + wtr("settingsDialogImpl", "Fixed Size") + ":</b> " + field("FixedWindowWidth") + "x"
				  + field("FixedWindowHeight");
	} else {
		windows = "<b>" + wtr("settingsDialogImpl", "Window behavior") + ":</b> " + wtr("settingsDialogImpl", "scalable")
				  + "<br><b>" + wtr("settingsDialogImpl", "Minimum Size") + ":</b> " + field("MinimumWindowWidth") + "x"
				  + field("MinimumWindowHeight") + "<br><b>" + wtr("settingsDialogImpl", "Maximum Size") + ":</b> "
				  + field("MaximumWindowWidth") + "x" + field("MaximumWindowHeight");
	}
	QString mail;
	const QString m = st.value("StyleMaintainerEMail");
	if (m != "NULL" && !m.isEmpty())
		mail = "<b>" + wtr("settingsDialogImpl", "Maintainer EMail") + ":</b> " + m + "<br>";
	e["info"] = "<b>" + maintainerName + ":</b> " + st.value("StyleMaintainerName") + "<br>" + mail + "<b>"
				+ wtr("settingsDialogImpl", "Create Date") + ":</b> " + st.value("StyleCreateDate") + "<br>" + windows
				+ "<br><b>" + wtr("settingsDialogImpl", "State") + ": </b>" + tip;
	const QString preview = st.value("Preview");
	setPreview(e, preview.isEmpty() ? QString() : dir + preview);
	return e;
}

// CardDeckStyleReader::readStyleFile() with myW set
QVariantMap ClassicSettings::cardDeckStyle(const QString &file, bool distributed) const
{
	const QString defaultFile = dataPath() + "gfx/cards/default_800x480/defaultdeckstyle_800x480.xml";
	bool fallback = !QFile::exists(file);
	const QString current = fallback ? defaultFile : file;
	const QString dir = QFileInfo(current).absolutePath() + "/";

	bool isTable = false;
	const QMap<QString, QString> st = readSection(current, "CardDeck", &isTable, "TableStyle");
	QVariantMap e = baseEntry(file, st.value("StyleDescription"), st.value("StyleMaintainerName"), distributed);
	e["fallback"] = fallback;
	e["loaded"] = !isTable && QFile::exists(current);
	if (isTable)
		return e;

	bool fieldsLeft = false;
	for (const char *k : { "StyleDescription", "StyleMaintainerName", "StyleMaintainerEMail", "StyleCreateDate",
						   "PokerTHStyleFileVersion", "BigIndexesActionBottom" })
		if (st.value(k).isEmpty())
			fieldsLeft = true;
	bool cardsLeft = !QDir(dir).exists("flipside.png");
	for (int i = 0; i < 52 && !cardsLeft; ++i)
		cardsLeft = !QDir(dir).exists(QString::number(i) + ".png");

	const QString version = st.value("PokerTHStyleFileVersion");
	QString tip;
	bool ok = false;
	if (!fieldsLeft && !cardsLeft && !version.isEmpty() && version.toInt() == CD_STYLE_FILE_VERSION) {
		ok = true;
		tip = wtr("CardDeckStyleReader", "Everything OK!");
	} else if (!version.isEmpty() && version.toInt() != CD_STYLE_FILE_VERSION) {
		tip = wtr("CardDeckStyleReader", "This style is outdated, please contact style maintainer for this issue.");
	} else if (cardsLeft) {
		tip = wtr("CardDeckStyleReader", "Some pictures are missing, please contact style maintainer for this issue.");
	} else if (fieldsLeft) {
		tip = wtr("CardDeckStyleReader", "Some style fields are missing, please contact style maintainer for this issue.");
	}
	e["ok"] = ok;
	e["stateTip"] = tip;

	// settingsDialogImpl::showCurrentCardDeckStylePreview()
	QString mail;
	const QString m = st.value("StyleMaintainerEMail");
	if (m != "NULL" && !m.isEmpty())
		mail = "<b>" + wtr("settingsDialogImpl", "Maintainer EMail") + ":</b> " + m + "<br>";
	e["info"] = "<b>" + wtr("settingsDialogImpl", "Maintainer Name") + ":</b> " + st.value("StyleMaintainerName")
				+ "<br>" + mail + "<b>" + wtr("settingsDialogImpl", "Create Date") + ":</b> " + st.value("StyleCreateDate");
	const QString preview = st.value("Preview");
	setPreview(e, preview.isEmpty() ? QString() : dir + preview);
	return e;
}

QVariantMap ClassicSettings::cardBackStyle(const QString &file) const
{
	CardBackStyleReader r;
	r.readStyleFile(file);
	QVariantMap e = baseEntry(file, r.getStyleDescription(), r.getStyleMaintainerName(), true);
	e["loaded"] = r.getLoadedSuccessfull();
	e["ok"] = r.getState() == 0;
	e["stateTip"] = r.getMyStateToolTipInfo();
	e["preview"] = r.getBackside().isEmpty() ? QUrl() : QUrl::fromLocalFile(r.getBackside());
	e["scalePreview"] = false;
	return e;
}

namespace
{
void sortStyles(QVariantList &l)
{
	// QTreeWidget::sortItems(0, Qt::AscendingOrder)
	std::stable_sort(l.begin(), l.end(), [](const QVariant &a, const QVariant &b) {
		return QString::compare(a.toMap().value("description").toString(), b.toMap().value("description").toString(),
								Qt::CaseInsensitive) < 0;
	});
}
// The style XMLs (*<suffix>) in the subdirectories of dir.
QStringList distributedStyleFiles(const QString &dir, const QString &suffix, const QStringList &excludeDirs)
{
	QStringList files;
	const QDir base(dir);
	for (const QString &sub : base.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
		if (excludeDirs.contains(sub))
			continue;
		const QDir d(base.filePath(sub));
		for (const QString &f : d.entryList({ "*" + suffix }, QDir::Files, QDir::Name))
			files << d.filePath(f);
	}
	return files;
}
} // namespace

QVariantList ClassicSettings::tableStyles() const
{
	QVariantList l;
	auto add = [&](const QVariantMap &e) { if (!e.value("fallback").toBool() && e.value("loaded").toBool()) l.append(e); };
	// Every table style below gfx/gui/table ships with PokerTH (the widget
	// client's five plus the gallery styles); default_800x480 is Android only.
	for (const QString &f : distributedStyleFiles(dataPath() + "gfx/gui/table", "tablestyle.xml", { "default_800x480" }))
		add(tableStyle(f, true));
	if (m_config)
		for (const std::string &s : m_config->readConfigStringList("GameTableStylesList"))
			add(tableStyle(QString::fromUtf8(s.c_str()), false));
	sortStyles(l);
	return l;
}

QVariantList ClassicSettings::cardDeckStyles() const
{
	QVariantList l;
	for (const QString &f : distributedStyleFiles(dataPath() + "gfx/cards", "deckstyle.xml", {}) +
								 distributedStyleFiles(dataPath() + "gfx/cards", "deckstyle_800x480.xml", {})) {
		const QVariantMap e = cardDeckStyle(f, true);
		if (e.value("loaded").toBool())
			l.append(e);
	}
	if (m_config)
		for (const std::string &s : m_config->readConfigStringList("CardDeckStylesList")) {
			const QVariantMap e = cardDeckStyle(QString::fromUtf8(s.c_str()), false);
			if (!e.value("fallback").toBool() && e.value("loaded").toBool())
				l.append(e);
		}
	sortStyles(l);
	return l;
}

QVariantList ClassicSettings::cardBackStyles() const
{
	QVariantList l;
	for (const char *f : { "gfx/gui/backside/mile_high_club/milehighclubbacksidestyle.xml",
						   "gfx/gui/backside/terminus_hotel_2/terminushotel2backsidestyle.xml",
						   "gfx/gui/backside/bbc_anthem/bbcanthembacksidestyle.xml" }) {
		const QVariantMap e = cardBackStyle(dataPath() + f);
		if (e.value("loaded").toBool())
			l.append(e);
	}
	sortStyles(l);
	return l;
}

QVariantList ClassicSettings::languages() const
{
	// settingsDialogImpl: code, label (English name and native name)
	static const char *langs[][3] = {
		{ "af", "Afrikaans", "Afrikaans" }, { "bg", "Bulgarian", "Български" }, { "ca", "Catalan", "Català" },
		{ "zhcn", "Chinese", "简体中文" }, { "cz", "Czech", "čeština" }, { "dk", "Danish", "Dansk" },
		{ "nl", "Dutch", "Nederlands" }, { "en", "English", "English" }, { "fi", "Finnish", "suomi" },
		{ "fr", "French", "français" }, { "gl", "Galician", "Galego" }, { "de", "German", "Deutsch" },
		{ "gr", "Greek", "Ελληνικά" }, { "hu", "Hungarian", "Magyar" }, { "it", "Italian", "italiano" },
		{ "jp", "Japanese", "日本語" }, { "lt", "Lithuania", "Lietuviškai" }, { "no", "Norwegian", "Norsk" },
		{ "pl", "Polish", "polski" }, { "ptbr", "Portuguese-Brazilian", "português brasileiro" },
		{ "ptpt", "Portuguese-Portuguese", "português português" }, { "ru", "Russian", "Pyccĸий" },
		{ "gd", "Scottish Gaelic", "Gàidhlig" }, { "sk", "Slovak", "Slovenčina" }, { "es", "Spanish", "Español" },
		{ "sv", "Swedish", "svenska" }, { "ta", "Tamil", "தமிழ்" }, { "tr", "Turkish", "Tϋrkçe" },
		{ "vi", "Vietnamese", "Tiếng Việt" } };
	QVariantList l;
	for (const auto &lang : langs) {
		// settingsDialogImpl::Language::getLanguageLabel()
		const QString label = wtr("settingsDialogImpl", lang[1]) + " (" + QString::fromUtf8(lang[2]) + ")";
		l.append(QVariantMap { { "code", QString::fromLatin1(lang[0]) }, { "label", label } });
	}
	return l;
}

bool ClassicSettings::hasIpv6() const { return socket_has_ipv6(); }
bool ClassicSettings::hasSctp() const { return socket_has_sctp(); }
bool ClassicSettings::fileExists(const QString &path) const { return !path.isEmpty() && QFileInfo(path).isFile(); }
bool ClassicSettings::dirExists(const QString &path) const { return !path.isEmpty() && QDir(path).exists(); }
QString ClassicSettings::localPath(const QUrl &url) const { return url.isLocalFile() ? url.toLocalFile() : url.toString(); }
QUrl ClassicSettings::fileUrl(const QString &path) const { return path.isEmpty() ? QUrl() : QUrl::fromLocalFile(path); }

void ClassicSettings::writeInt(const QString &key, int value)
{
	if (m_config)
		m_config->writeConfigInt(key.toStdString(), value);
}

void ClassicSettings::writeString(const QString &key, const QString &value)
{
	if (m_config)
		m_config->writeConfigString(key.toStdString(), value.toUtf8().constData());
}

void ClassicSettings::writeStringList(const QString &key, const QStringList &list)
{
	if (!m_config)
		return;
	std::list<std::string> l;
	for (const QString &s : list)
		l.push_back(s.toUtf8().constData());
	m_config->writeConfigStringList(key.toStdString(), l);
}

void ClassicSettings::writeIntList(const QString &key, const QVariantList &list)
{
	if (!m_config)
		return;
	std::list<int> l;
	for (const QVariant &v : list)
		l.push_back(v.toInt());
	m_config->writeConfigIntList(key.toStdString(), l);
}

void ClassicSettings::resetAndQuit()
{
	if (m_config)
		m_config->deleteConfigFile();
	std::exit(0);
}

bool ClassicSettings::avatarUsable(const QString &path) const
{
	return AvatarImport::isUsable(path);
}

QString ClassicSettings::importAvatar(const QString &path) const
{
	if (!m_config)
		return QString();
	return AvatarImport::importImage(path, QString::fromUtf8(m_config->readConfigString("UserDataDir").c_str()));
}

// GameTableStyleReader::renderActionStyleText(): black text with a yellow
// 3 px outline (like action_winner.png), DejaVu Sans bold
static QPixmap renderActionStyleText(const QString &text, int pixelSize, qreal scale)
{
	if (text.isEmpty())
		return QPixmap();
	QFont font("DejaVu Sans");
	font.setPixelSize(qRound(pixelSize * scale));
	font.setBold(true);
	QFontMetricsF fm(font);
	const int outlineWidth = qRound(3 * scale);
	const int padding = qRound(6 * scale);
	QRectF textBounds = fm.boundingRect(QRectF(0, 0, 10000, 10000), Qt::AlignLeft | Qt::AlignTop, text);
	int w = static_cast<int>(textBounds.width()) + 2 * outlineWidth + 2 * padding;
	int h = static_cast<int>(textBounds.height()) + 2 * outlineWidth + 2 * padding;
	QPixmap pixmap(w, h);
	pixmap.fill(Qt::transparent);
	QPainter painter(&pixmap);
	painter.setRenderHint(QPainter::Antialiasing);
	painter.setRenderHint(QPainter::TextAntialiasing);
	QPainterPath path;
	path.addText(padding + outlineWidth, padding + outlineWidth + fm.ascent(), font, text);
	painter.setPen(QPen(Qt::yellow, outlineWidth, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
	painter.setBrush(Qt::NoBrush);
	painter.drawPath(path);
	painter.setPen(Qt::NoPen);
	painter.setBrush(Qt::black);
	painter.drawPath(path);
	return pixmap;
}

QPixmap ClassicIconProvider::requestPixmap(const QString &id, QSize *size, const QSize &requestedSize)
{
	// image://classicicon/actiontext/<pixel size>/<scale>/<text> (label_WinningCombination;
	// the scale of the game table, so that it is rendered sharp when magnified)
	if (id.startsWith(QLatin1String("actiontext/"))) {
		const int slash = id.indexOf(QLatin1Char('/'), 11);
		const int slash2 = id.indexOf(QLatin1Char('/'), slash + 1);
		const int px = id.mid(11, slash - 11).toInt();
		qreal scale = id.mid(slash + 1, slash2 - slash - 1).toDouble();
		if (scale < 0.25 || scale > 8)
			scale = 1;
		const QPixmap pm = renderActionStyleText(QUrl::fromPercentEncoding(id.mid(slash2 + 1).toUtf8()), px > 0 ? px : 17, scale);
		if (size)
			*size = pm.size();
		return pm;
	}
	QStyle::StandardPixmap sp = QStyle::SP_MessageBoxInformation;
	if (id == "warning")
		sp = QStyle::SP_MessageBoxWarning;
	else if (id == "question")
		sp = QStyle::SP_MessageBoxQuestion;
	else if (id == "critical")
		sp = QStyle::SP_MessageBoxCritical;
	// QMessageBox: PM_MessageBoxIconSize of the style
	const int ext = QApplication::style()->pixelMetric(QStyle::PM_MessageBoxIconSize);
	const QSize s = requestedSize.isValid() && !requestedSize.isEmpty() ? requestedSize : QSize(ext, ext);
	const QPixmap pm = QApplication::style()->standardIcon(sp).pixmap(s);
	if (size)
		*size = pm.size();
	return pm;
}

QString ClassicSettings::openFileName(const QString &title, const QString &dir, const QString &filter) const
{
	return QFileDialog::getOpenFileName(QApplication::activeWindow(), title, dir, filter, nullptr,
										AppImageUtils::fileDialogOptions());
}

QString ClassicSettings::existingDirectory(const QString &title, const QString &dir) const
{
	return QFileDialog::getExistingDirectory(QApplication::activeWindow(), title, dir,
											 QFileDialog::ShowDirsOnly | QFileDialog::DontResolveSymlinks
												 | AppImageUtils::fileDialogOptions());
}

// aboutPokerthImpl's constructor and fillChangelog(), with the texts of AboutPage.qml
QVariantMap ClassicSettings::aboutTexts() const
{
	// Window title from the widget dialog's context; every other text is shared
	// with the modern about page, so both layouts use one translation.
	auto trTitle = [](const char *s) { return wtr("aboutPokerthImpl", s); };
	auto tr = [](const char *s) { return wtr("AboutPage", s); };
	auto readFile = [this](const QString &name) {
		QFile f(QDir::toNativeSeparators(dataPath() + "misc/" + name));
		QString text;
		if (f.exists() && f.open(QIODevice::ReadOnly)) {
			QTextStream stream(&f);
			text = stream.readAll();
		}
		return text;
	};
	QVariantMap m;
	m["version"] = tr("PokerTH %1").arg(POKERTH_BETA_RELEASE_STRING);
	m["title"] = trTitle("About PokerTH %1").arg(POKERTH_BETA_RELEASE_STRING);

	QString thx;
	thx.append(tr("- Wikimedia Commons: for a variety of avatar images") + "<br>");
	thx.append(tr("- Benedikt, Erhard, Felix, Florian, Linus, Lothar, Steffi, Caro: for avatar images of people") + "<br>");
	thx.append(tr("- ZeiZei: for miscellaneous avatar images") + "<br>");
	thx.append(tr("- kde-look.org: for various GPL-licensed sounds") + "<br>");
	thx.append(tr("- doc_dos: for self-recorded chip sounds") + "<br>");
	thx.append(tr("- thiger, dunkanx, BerndA, coldz, drull: for various patches") + "<br>");
	thx.append(tr("- kraut: for hosting and administering the internet game server") + "<br>");
	thx.append(tr("- danuxi: for the start-window background and danuxi1 table background") + "<br>");
	thx.append(tr("- heyn: for moderating the forum and organizing the bug tracker and feature requests") + "<br>");
	thx.append(tr("- texas_outlaw: for new table sounds") + "<br>");
	m["thanks"] = thx;

	QString info;
	info.append(tr("- Texas Hold'em poker engine") + "\n");
	info.append(tr("- Single-player games with up to 9 computer opponents") + "\n");
	info.append(tr("- Multiplayer network games") + "\n");
	info.append(tr("- Online games") + "\n");
	info.append(tr("- Customizable GUI with an online style gallery") + "\n");
	info.append(tr("- Online ranking website with result tables") + "\n");
	info.append("\n");
	info.append("(c)2006-" + QDate::currentDate().toString("yyyy") + ", Kai Philipp, Felix Hammer, Florian Thauer, Lothar May");
	m["info"] = info;

	const QString in4 = "&nbsp;&nbsp;&nbsp;&nbsp;";
	const QString in8 = in4 + in4;
	QString project;
	project.append("<b>" + tr("Project page:") + "</b><br>");
	project.append(in4 + "<a href='https://www.pokerth.net'>https://www.pokerth.net</a><br>");
	project.append("<b>" + tr("Authors:") + "</b><br>");
	project.append(in4 + "Felix Hammer (<a href=mailto:doitux@pokerth.net>doitux@pokerth.net</a>)<br>");
	project.append(in8 + "- " + tr("initial idea, basic architecture, GUI implementation, graphics editing, Linux package") + "<br>");
	project.append(in4 + "Florian Thauer (<a href=mailto:floty@pokerth.net>floty@pokerth.net</a>)<br>");
	project.append(in8 + "- " + tr("initial idea, basic architecture, engine development") + "<br>");
	project.append(in4 + "Lothar May (<a href=mailto:lotodore@pokerth.net>lotodore@pokerth.net</a>)<br>");
	project.append(in8 + "- " + tr("basic architecture, network development, Windows package, macOS package") + "<br>");
	project.append(in4 + "Oskar Lindqvist (<a href=mailto:tranberry@pokerth.net>tranberry@pokerth.net</a>)<br>");
	project.append(in8 + "- " + tr("initial GUI graphics design") + "<br>");
	project.append(in4 + "Kai Philipp (<a href=mailto:kphilipp@inquies.de>kphilipp@inquies.de</a>)<br>");
	project.append(in8 + "- " + tr("code modernization, QML layout") + "<br>");
	project.append(in4 + "Arnaud Obscur (<a href=mailto:narmod@pokerth.net>narmod@pokerth.net</a>)<br>");
	project.append(in8 + "- " + tr("web client development") + "<br>");
	m["project"] = project;

	m["licence"] = readFile("agpl.html");
	m["thirdParty"] = readFile("third_party_libs.txt");

	// ChangeLog: version lines in bold
	const QString changelog = readFile("ChangeLog");
	if (changelog.isEmpty()) {
		m["changelog"] = "<i>" + tr("No changelog available.") + "</i>";
	} else {
		const QRegularExpression versionLine("^\\d{4}-\\d{2}-\\d{2}\\s+version\\s");
		QString html;
		for (const QString &line : changelog.split('\n')) {
			if (line.trimmed().isEmpty()) {
				html.append("<br>");
				continue;
			}
			const QString escaped = line.toHtmlEscaped();
			html.append(versionLine.match(line).hasMatch() ? "<b>" + escaped + "</b><br>" : escaped + "<br>");
		}
		m["changelog"] = html;
	}
	return m;
}
