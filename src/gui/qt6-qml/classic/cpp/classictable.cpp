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

#include "classictable.h"

#include <session.h>
#include <game.h>
#include <handinterface.h>
#include <playerinterface.h>
#include <berointerface.h>

QVariantMap ClassicTable::handState() const
{
	QVariantMap s;
	if (!m_session)
		return s;
	boost::shared_ptr<Game> game = m_session->getCurrentGame();
	if (!game)
		return s;
	boost::shared_ptr<HandInterface> hand = game->getCurrentHand();
	if (!hand)
		return s;
	PlayerList seats = hand->getSeatsList();
	if (!seats || seats->empty())
		return s;
	boost::shared_ptr<PlayerInterface> me = seats->front();
	boost::shared_ptr<BeRoInterface> beRo = hand->getCurrentBeRo();

	s["round"] = static_cast<int>(hand->getCurrentRound());
	s["highestSet"] = beRo ? beRo->getHighestSet() : 0;
	s["minimumRaise"] = beRo ? beRo->getMinimumRaise() : 0;
	s["fullBetRule"] = beRo ? beRo->getFullBetRule() : false;
	s["smallBlind"] = hand->getSmallBlind();
	s["activePlayers"] = static_cast<int>(hand->getActivePlayerList()->size());
	s["myCash"] = me->getMyCash();
	s["mySet"] = me->getMySet();
	s["myAction"] = static_cast<int>(me->getMyAction());
	s["myButton"] = me->getMyButton();
	s["mySessionActive"] = me->isSessionActive();
	s["gameType"] = m_session->getGameType() == Session::GAME_TYPE_LOCAL ? 0
					: m_session->getGameType() == Session::GAME_TYPE_NETWORK ? 1 : 2;
	s["gameId"] = game->getMyGameID();
	s["handId"] = hand->getMyID();
	return s;
}
