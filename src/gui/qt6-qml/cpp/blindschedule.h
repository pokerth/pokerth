/*****************************************************************************
 * PokerTH - The open source texas holdem engine                             *
 * Copyright (C) 2006-2025 Felix Hammer, Florian Thauer, Lothar May          *
 *****************************************************************************/
#ifndef BLINDSCHEDULE_H
#define BLINDSCHEDULE_H

#include <gamedata.h>

#include <algorithm>
#include <iterator>

// Looks ahead in the rules of Game::raiseBlinds(). The state of the engine
// itself is no use for that in a network client: after a rejoin its counters
// start anew. Everything is derived from the hand number, the small blind of
// the hand and the settings of the game instead.
namespace BlindSchedule
{

struct NextRaise {
	int smallBlind = 0;   // 0: the blinds do not rise any more
	int steps = 0;        // number of raise intervals until then
};

// maxSmallBlind: the limit of the engine, half of all the chips in the game.
inline NextRaise nextRaise(const GameData &data, int smallBlind, int handNumber, int maxSmallBlind)
{
	const std::list<int> &blinds = data.manualBlindsList;
	const bool manual = data.raiseMode != DOUBLE_BLINDS;

	// The entry of the manual list which is next. With an interval in hands the
	// number of raises so far is known, otherwise the current blind tells.
	size_t position = 0;
	if (manual) {
		if (data.raiseIntervalMode == RAISE_ON_HANDNUMBER) {
			position = std::max(0, handNumber - 1) / std::max(1, data.raiseSmallBlindEveryHandsValue);
		} else {
			const auto last = std::find(blinds.rbegin(), blinds.rend(), smallBlind);
			if (last != blinds.rend())
				position = std::distance(blinds.begin(), last.base());
			else if (smallBlind != data.firstSmallBlind)
				position = blinds.size();
		}
	}

	NextRaise result;
	// A raise may leave the blind as it is (an entry equal to the current blind).
	for (size_t step = 1; step <= blinds.size() + 1; ++step, ++position) {
		long long value = smallBlind;
		if (!manual) {
			value *= 2;
		} else if (position < blinds.size()) {
			value = *std::next(blinds.begin(), position);
		} else if (data.afterManualBlindsMode == AFTERMB_DOUBLE_BLINDS) {
			value *= 2;
		} else if (data.afterManualBlindsMode == AFTERMB_RAISE_ABOUT) {
			value += data.afterMBAlwaysRaiseValue;
		}
		value = std::min<long long>(value, maxSmallBlind);
		if (value != smallBlind) {
			result.smallBlind = static_cast<int>(value);
			result.steps = static_cast<int>(step);
			break;
		}
	}
	return result;
}

// Number of hands until the first of the next raises: 1 = with the next hand.
inline int handsUntilRaise(const GameData &data, int handNumber)
{
	const int interval = std::max(1, data.raiseSmallBlindEveryHandsValue);
	return interval - std::max(0, handNumber - 1) % interval;
}

}

#endif
