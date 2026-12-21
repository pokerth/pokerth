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
#ifndef CLASSICTABLE_H
#define CLASSICTABLE_H

#include <QObject>
#include <QVariantMap>
#include <boost/shared_ptr.hpp>
#include <functional>

class Game;

/**
 * Classic mode: raw engine values for the classic game table.
 *
 * The GameHandler prepares its values for the modern table; the widget
 * client decides on the raw state of the current hand (gameTableImpl::
 * provideMyActions(), getMyCallAmount(), refreshButton(), ...). This class
 * only reads that state; the decisions are ported 1:1 to QML
 * (classic/components/tablelogic.js).
 */
class ClassicTable : public QObject
{
	Q_OBJECT
public:
	explicit ClassicTable(QObject *parent = nullptr) : QObject(parent) {}

	// The game shown on the table: local, LAN and internet games all run
	// through the GameHandler (one session per kind of game).
	using GameProvider = std::function<boost::shared_ptr<Game>()>;
	void setGameProvider(GameProvider provider) { m_gameProvider = std::move(provider); }

	/**
	 * The state of the current hand, empty without a game:
	 *  round (0 preflop .. 4 post river), highestSet, minimumRaise, fullBetRule,
	 *  smallBlind, activePlayers (size of the active player list),
	 *  my{Cash,Set,Action,Button,SessionActive}, gameId, handId.
	 */
	Q_INVOKABLE QVariantMap handState() const;

private:
	GameProvider m_gameProvider;
};

#endif // CLASSICTABLE_H
