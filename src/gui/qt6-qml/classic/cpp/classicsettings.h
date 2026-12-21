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
#ifndef CLASSICSETTINGS_H
#define CLASSICSETTINGS_H

#include <QObject>
#include <QQuickImageProvider>
#include <QVariant>
#include <boost/shared_ptr.hpp>

class ConfigFile;

// Classic mode: what the settings dialog of the widget client gets from C++
// (settingsDialogImpl, the style readers): the style lists with the same
// checks and info texts, languages, network capabilities, factory reset.
class ClassicSettings : public QObject
{
	Q_OBJECT
public:
	explicit ClassicSettings(boost::shared_ptr<ConfigFile> config, QObject *parent = nullptr);

	// [{ file, description, maintainer, distributed, ok, stateTip, info, preview, scalePreview, fallback, loaded }]
	Q_INVOKABLE QVariantList tableStyles() const;
	Q_INVOKABLE QVariantList cardDeckStyles() const;
	Q_INVOKABLE QVariantList cardBackStyles() const;
	// one style file (for "Add ..."): same map, loaded == false if unusable
	Q_INVOKABLE QVariantMap tableStyle(const QString &file, bool distributed = false) const;
	Q_INVOKABLE QVariantMap cardDeckStyle(const QString &file, bool distributed = false) const;
	Q_INVOKABLE QVariantMap cardBackStyle(const QString &file) const;

	// [{ code, label }] (the widget client fills a QSet, i.e. in no fixed order)
	Q_INVOKABLE QVariantList languages() const;
	Q_INVOKABLE bool hasIpv6() const;
	Q_INVOKABLE bool hasSctp() const;
	Q_INVOKABLE bool fileExists(const QString &path) const;
	Q_INVOKABLE bool dirExists(const QString &path) const;
	Q_INVOKABLE QString localPath(const QUrl &url) const;
	Q_INVOKABLE QUrl fileUrl(const QString &path) const;
	// Write into the config buffer only; one SettingsManager.saveConfig() at the
	// end writes the file once (settingsDialogImpl::isAccepted(): writeBuffer()).
	Q_INVOKABLE void writeInt(const QString &key, int value);
	Q_INVOKABLE void writeString(const QString &key, const QString &value);
	Q_INVOKABLE void writeStringList(const QString &key, const QStringList &list);
	Q_INVOKABLE void writeIntList(const QString &key, const QVariantList &list);
	// settingsDialogImpl::resetSettings(): delete the config and quit
	Q_INVOKABLE void resetAndQuit();
	// selectAvatarDialogImpl: an external avatar picture as the server accepts it
	// (AvatarImport::isUsable) and its scaled copy under <UserDataDir>
	// (AvatarImport::importImage; empty if the conversion failed)
	Q_INVOKABLE bool avatarUsable(const QString &path) const;
	Q_INVOKABLE QString importAvatar(const QString &path) const;
	// QFileDialog::getOpenFileName / getExistingDirectory as the widget client
	// calls them (AppImageUtils::fileDialogOptions()); empty when cancelled.
	Q_INVOKABLE QString openFileName(const QString &title, const QString &dir, const QString &filter) const;
	Q_INVOKABLE QString existingDirectory(const QString &title, const QString &dir) const;
	// aboutPokerthImpl: the texts of the about dialog (version, title, info,
	// project, thanks, licence, third party libs, changelog)
	Q_INVOKABLE QVariantMap aboutTexts() const;

private:
	QString dataPath() const;
	boost::shared_ptr<ConfigFile> m_config;
};

// image://classicicon/warning|information|question|critical – the message
// box icons of the application style, as QMessageBox shows them.
class ClassicIconProvider : public QQuickImageProvider
{
public:
	ClassicIconProvider() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
	QPixmap requestPixmap(const QString &id, QSize *size, const QSize &requestedSize) override;
};

#endif // CLASSICSETTINGS_H
