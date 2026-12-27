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
#include <memory>
#include "classicformgeometry.h"

#include "ui_settingsdialog.h"
#include "ui_gamelobbydialog.h"
#include "ui_connecttoserverdialog.h"
#include "ui_internetgamelogindialog.h"
#include "ui_createinternetgamedialog.h"
#include "ui_manualblindsorderdialog.h"
#include "ui_selectavatardialog.h"
#include "ui_aboutpokerth.h"
#include "ui_logfiledialog.h"
#include "ui_createnetworkgamedialog.h"
#include "ui_joinnetworkgamedialog.h"
#include "ui_startnetworkgamedialog.h"
#include "ui_serverlistdialog.h"
#include "qt/qttools/appstylesheet.h"

#include <QComboBox>
#include <QGridLayout>
#include <QGroupBox>
#include <QHBoxLayout>
#include <QDialog>
#include <QLabel>
#include <QLayout>
#include <QAbstractButton>
#include <QCoreApplication>
#include <QResizeEvent>
#include <QScrollArea>
#include <QStackedWidget>
#include <QTabWidget>
#include <QDialogButtonBox>
#include <QPushButton>
#include <QStyle>
#include <QPixmap>

namespace
{
// A widget client form as its dialog builds it: the application style sheet
// of the widget client (it changes sizes and gives the dialog buttons their
// icons), then setupUi().
template<class U>
struct UiForm : QDialog {
	U ui;
	UiForm()
	{
		setStyleSheet(AppStyleSheet::desktopFont() + AppStyleSheet::dialogButtons());
		ui.setupUi(this);
	}
};

// aboutPokerthImpl's constructor: the logo and the size of the version label
// (the texts come with the state)
struct AboutForm : UiForm<Ui::aboutPokerth> {
	AboutForm()
	{
		ui.label_logo->setPixmap(QPixmap(":/gfx/logoChip3D.png"));
		ui.label_pokerthVersion->setStyleSheet("QLabel { font-size: 16px; font-weight: bold;}");
	}
};

// startNetworkGameDialogImpl: ChatTools' emoji action makes the chat input
// 28 px high (as in the lobby)
struct StartNetworkForm : UiForm<Ui::startNetworkGameDialog> {
	StartNetworkForm()
	{
		ui.lineEdit_ChatInput->setMinimumHeight(28);
	}
};

// (settingsDialogImpl changes the layout only on Android)
// classic only: the layout choice (modern / classic) as the first row of the
// "Common" tab, where the modern settings have it too
struct SettingsForm : UiForm<Ui::settingsDialog> {
	SettingsForm()
	{
		QGridLayout *g = ui.gridLayout_6;
		struct Cell {
			QLayoutItem *item;
			int row, col, rowSpan, colSpan;
		};
		QList<Cell> cells;
		while (g->count() > 0) {
			Cell c;
			g->getItemPosition(0, &c.row, &c.col, &c.rowSpan, &c.colSpan);
			c.item = g->takeAt(0);
			cells.append(c);
		}
		for (const Cell &c : cells)
			g->addItem(c.item, c.row + 1, c.col, c.rowSpan, c.colSpan);
		auto *label = new QLabel(this);
		label->setObjectName(QStringLiteral("label_layout"));
		auto *combo = new QComboBox(this);
		combo->setObjectName(QStringLiteral("comboBox_layout"));
		auto *row = new QHBoxLayout();
		row->addWidget(label);
		row->addWidget(combo);
		row->addStretch();
		g->addLayout(row, 0, 0);
	}
};

// gameLobbyDialogImpl's constructor: a (hidden) "Suggest players" row above
// the lobby chat
struct LobbyForm : UiForm<Ui::gameLobbyDialog> {
	LobbyForm()
	{
		auto *suggest = new QPushButton(QStringLiteral("Suggest players"), this);
		suggest->setObjectName(QStringLiteral("pushButton_suggestPlayers"));
		suggest->setVisible(false);
		if (auto *chatGrid = qobject_cast<QGridLayout *>(ui.groupBox_lobbyChat->layout())) {
			chatGrid->removeWidget(ui.textBrowser_ChatDisplay);
			chatGrid->removeWidget(ui.lineEdit_ChatInput);
			auto *row = new QHBoxLayout();
			row->addStretch();
			row->addWidget(suggest);
			chatGrid->addLayout(row, 0, 0);
			chatGrid->addWidget(ui.textBrowser_ChatDisplay, 1, 0);
			chatGrid->addWidget(ui.lineEdit_ChatInput, 2, 0);
		}
		// ChatTools: the emoji action (22 px icon, BiggerActionIconStyle)
		// makes the chat input 28 px high
		ui.lineEdit_ChatInput->setMinimumHeight(28);
		// classic only: the private message inbox as a link label (with the
		// 16 px mail icon) in the status row, left of pokerth.net
		auto *mailbox = new QLabel(this);
		mailbox->setObjectName(QStringLiteral("label_mailbox"));
		if (auto *row = qobject_cast<QHBoxLayout *>(findLayoutOf(layout(), ui.label_pokerthDotNet))) {
			const int at = row->indexOf(ui.label_pokerthDotNet);
			row->insertWidget(at, mailbox);
			row->insertSpacing(at + 1, 12);
		}
	}
	static QLayout *findLayoutOf(QLayout *l, QWidget *w)
	{
		if (!l)
			return nullptr;
		for (int i = 0; i < l->count(); ++i) {
			QLayoutItem *it = l->itemAt(i);
			if (it->widget() == w)
				return l;
			if (QLayout *r = findLayoutOf(it->layout(), w))
				return r;
		}
		return nullptr;
	}
};
// createInternetGameDialogImpl: the ranking labels in the blinds group and
// the community template row at the bottom of the settings grid.
struct CreateInternetForm : UiForm<Ui::createInternetGameDialog> {
	CreateInternetForm()
	{
		auto *startBlind = new QLabel(this);
		startBlind->setObjectName(QStringLiteral("label_startBlind"));
		auto *raiseMode = new QLabel(this);
		raiseMode->setObjectName(QStringLiteral("label_raiseMode"));
		startBlind->hide();
		raiseMode->hide();
		if (auto *g = qobject_cast<QGridLayout *>(ui.groupBox_blinds->layout())) {
			g->addWidget(startBlind, 0, 0, 1, 1);
			g->addWidget(raiseMode, 1, 0, 1, 1);
		}
		auto *label = new QLabel(this);
		label->setObjectName(QStringLiteral("label_communityTemplate"));
		auto *combo = new QComboBox(this);
		combo->setObjectName(QStringLiteral("comboBox_communityTemplate"));
		auto *row = new QHBoxLayout();
		row->addWidget(label);
		row->addWidget(combo);
		ui.gridLayout->addLayout(row, ui.gridLayout->rowCount(), 0, 1, 2);
	}
};
} // namespace

ClassicFormGeometry::ClassicFormGeometry(QObject *parent) : QObject(parent) {}

ClassicFormGeometry::~ClassicFormGeometry() = default;

// A fresh form for every layout: like a dialog the widget client opens anew.
// (A reused form keeps size hints cached from its first show – QComboBox's
// AdjustToContentsOnFirstShow – and would drift from the widget client.)
QDialog *ClassicFormGeometry::form(const QString &name)
{
	QDialog *d = nullptr;
	if (name == QLatin1String("settingsDialog"))
		d = new SettingsForm;
	else if (name == QLatin1String("gameLobbyDialog"))
		d = new LobbyForm;
	else if (name == QLatin1String("connectToServerDialog"))
		d = new UiForm<Ui::connectToServerDialog>;
	else if (name == QLatin1String("internetGameLoginDialog"))
		d = new UiForm<Ui::internetGameLoginDialog>;
	else if (name == QLatin1String("manualBlindsOrderDialog"))
		d = new UiForm<Ui::manualBlindsOrderDialog>;
	else if (name == QLatin1String("selectAvatarDialog"))
		d = new UiForm<Ui::selectAvatarDialog>;
	else if (name == QLatin1String("aboutPokerth"))
		d = new AboutForm;
	else if (name == QLatin1String("LogFileDialog"))
		d = new UiForm<Ui::LogFileDialog>;
	else if (name == QLatin1String("ServerListDialog"))
		d = new UiForm<Ui::ServerListDialog>;
	else if (name == QLatin1String("createNetworkGameDialog"))
		d = new UiForm<Ui::createNetworkGameDialog>;
	else if (name == QLatin1String("joinNetworkGameDialog"))
		d = new UiForm<Ui::joinNetworkGameDialog>;
	else if (name == QLatin1String("startNetworkGameDialog"))
		d = new StartNetworkForm;
	else if (name == QLatin1String("createInternetGameDialog"))
		d = new CreateInternetForm;
	if (d) {
		d->setAttribute(Qt::WA_DontShowOnScreen);   // never shown
		if (!m_formSize.contains(name))
			m_formSize.insert(name, d->size());      // the .ui size
	}
	return d;
}

// Lays out w's subtree top-down as Qt does for shown widgets. The form is
// shown (off screen), but only the current page of a stack is visible – and
// tab widgets lay out their pages only while visible (setUpLayout) – so every
// page of every stack is made current once while its subtree is placed.
void ClassicFormGeometry::place(QWidget *w)
{
	if (auto *tw = qobject_cast<QTabWidget *>(w)) {
		QResizeEvent ev(tw->size(), tw->size());
		QCoreApplication::sendEvent(tw, &ev);
	}
	if (w->layout())
		w->layout()->setGeometry(w->testAttribute(Qt::WA_LayoutOnEntireRect) ? w->rect() : w->contentsRect());
	// A QScrollArea decides its scroll bars and sizes its content widget in its
	// own resize handling, which the hidden form does not run on its own: one
	// pass sets the ranges, the next shows a needed bar and narrows the content
	// (widgetResizable), as the widget client shows it.
	if (auto *sa = qobject_cast<QScrollArea *>(w)) {
		for (int pass = 0; pass < 3; ++pass) {
			QResizeEvent ev(sa->size(), sa->size());
			QCoreApplication::sendEvent(sa, &ev);
			QCoreApplication::sendPostedEvents(sa);
		}
	}
	if (auto *sw = qobject_cast<QStackedWidget *>(w)) {
		const int current = sw->currentIndex();
		for (int i = 0; i < sw->count(); ++i) {
			sw->setCurrentIndex(i);
			sw->widget(i)->setGeometry(sw->contentsRect());
			place(sw->widget(i));
		}
		sw->setCurrentIndex(current);
		return;
	}
	for (QObject *o : w->children())
		if (auto *c = qobject_cast<QWidget *>(o); c && !c->isWindow())
			place(c);
}

QVariantMap ClassicFormGeometry::layout(const QString &formName, const QVariantMap &state, int width, int height,
		int fontPx, qreal zoom)
{
	QVariantMap result;
	const std::unique_ptr<QDialog> form_(form(formName));
	QDialog *d = form_.get();
	if (!d)
		return result;

	if (fontPx > 0)
		d->setStyleSheet(d->styleSheet() + QStringLiteral(" QApplication, QWidget, QDialog { font-size: %1px; }").arg(fontPx));

	const QList<QWidget *> widgets = d->findChildren<QWidget *>();
	if (zoom > 1.0) {
		const auto scaled = [zoom](int v) {
			return v >= QWIDGETSIZE_MAX ? v : qRound(v * zoom);
		};
		for (QWidget *w : widgets) {
			// (the own widgets of Qt's controls keep their sizes)
			if (w->objectName().isEmpty() || w->objectName().startsWith(QLatin1String("qt_")))
				continue;
			const QSize min = w->minimumSize(), max = w->maximumSize();
			w->setMaximumSize(scaled(max.width()), scaled(max.height()));
			w->setMinimumSize(scaled(min.width()), scaled(min.height()));
		}
	}
	for (QWidget *w : widgets) {
		const QVariantMap st = state.value(w->objectName()).toMap();
		if (st.isEmpty())
			continue;
		if (st.contains("visible"))
			w->setVisible(st.value("visible").toBool());   // hidden widgets leave the layout
		if (auto *c = qobject_cast<QComboBox *>(w); c && st.contains("items")) {
			c->clear();
			c->addItems(st.value("items").toStringList());
		}
		if (st.contains("currentIndex")) {
			if (auto *tw = qobject_cast<QTabWidget *>(w))
				tw->setCurrentIndex(st.value("currentIndex").toInt());
			else if (auto *sw = qobject_cast<QStackedWidget *>(w))
				sw->setCurrentIndex(st.value("currentIndex").toInt());
		}
		if (st.contains("text")) {
			if (auto *l = qobject_cast<QLabel *>(w))
				l->setText(st.value("text").toString());
			else if (auto *b = qobject_cast<QAbstractButton *>(w))
				b->setText(st.value("text").toString());
		}
	}

	// size as the widget client shows the dialog: its .ui size, at least the
	// minimum size of its layout
	for (QWidget *w : widgets)
		w->ensurePolished();
	const QSize min = d->minimumSizeHint().expandedTo(d->minimumSize());
	QSize size = (width > 0 && height > 0) ? QSize(width, height) : m_formSize.value(formName, d->size());
	d->resize(size.expandedTo(min));
	d->show();   // WA_DontShowOnScreen: no window appears
	place(d);
	QVariantMap items;
	for (QWidget *w : widgets) {
		if (w->objectName().isEmpty() || w->objectName().startsWith(QLatin1String("qt_")))
			continue;
		const QPoint p = w->mapTo(d, QPoint(0, 0));
		items.insert(w->objectName(), QVariantMap{ { "x", p.x() }, { "y", p.y() }, { "w", w->width() }, { "h", w->height() } });
	}
	result["items"] = items;
	result["dialog"] = QVariantMap{ { "w", d->width() }, { "h", d->height() }, { "minW", min.width() }, { "minH", min.height() } };
	return result;
}

QString ClassicFormGeometry::text(const QString &formName, const QString &objectName)
{
	const std::unique_ptr<QDialog> d(form(formName));
	if (!d)
		return QString();
	QWidget *w = d->findChild<QWidget *>(objectName);
	if (auto *l = qobject_cast<QLabel *>(w))
		return l->text();
	if (auto *b = qobject_cast<QAbstractButton *>(w))
		return b->text();
	return QString();
}
