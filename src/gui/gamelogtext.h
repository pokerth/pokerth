#ifndef GAMELOGTEXT_H
#define GAMELOGTEXT_H

#include <QCoreApplication>
#include <QString>
#include <game_defs.h>
#include <net/socket_msg.h>

// Display text shared by both clients. Keep the SQL log and exports independent
// of the UI language. Substitute all arguments at once: names can contain "%2".
class GameLogText
{
	Q_DECLARE_TR_FUNCTIONS(GameLogText)
public:
	static QString action(const QString &name, int action, int amount)
	{
		switch (action) {
		case PLAYER_ACTION_FOLD:
			return tr("%1 folds.").arg(name);
		case PLAYER_ACTION_CHECK:
			return tr("%1 checks.").arg(name);
		case PLAYER_ACTION_CALL:
			return tr("%1 calls $%2.").arg(name, QString::number(amount));
		case PLAYER_ACTION_BET:
			return tr("%1 bets $%2.").arg(name, QString::number(amount));
		case PLAYER_ACTION_RAISE:
			//: %2 includes the call. It is the amount put in on this turn, not the raise or the total bet.
			return tr("%1 raises (adds $%2 to the pot).").arg(name, QString::number(amount));
		case PLAYER_ACTION_ALLIN:
			return tr("%1 is all in with $%2.").arg(name, QString::number(amount));
		default:
			return {};
		}
	}

	static QString postsSmallBlind(const QString &name, int amount)
	{
		return tr("%1 posts small blind ($%2)").arg(name, QString::number(amount));
	}

	static QString postsBigBlind(const QString &name, int amount)
	{
		return tr("%1 posts big blind ($%2)").arg(name, QString::number(amount));
	}

	static QString header(int gameId, int handId)
	{
		return tr("Game: %1 | Hand: %2").arg(gameId).arg(handId);
	}

	static QString wins(const QString &name, int amount, bool main)
	{
		return (main ? tr("%1 wins $%2") : tr("%1 wins $%2 (side pot)")).arg(name, QString::number(amount));
	}

	static QString winsGame(const QString &name, int gameId)
	{
		return tr("%1 wins game %2!").arg(name, QString::number(gameId));
	}

	static QString sitsOut(const QString &name)
	{
		return tr("%1 sits out").arg(name);
	}

	static QString cards(const QString &name, const QString &cards, bool shows)
	{
		return (shows ? tr("%1 shows [%2]") : tr("%1 has [%2]")).arg(name, cards);
	}

	static QString round(int roundId)
	{
		switch (roundId) {
		case GAME_STATE_FLOP:
			return tr("Flop");
		case GAME_STATE_TURN:
			return tr("Turn");
		case GAME_STATE_RIVER:
			return tr("River");
		default:
			return {};
		}
	}

	static QString playerLeft(const QString &name, int reason)
	{
		switch (reason) {
		case NTF_NET_REMOVED_KICKED:
			return tr("%1 was kicked from the game").arg(name);
		case NTF_NET_INTERNAL:
			return tr("%1 was disconnected").arg(name);
		default:
			return tr("%1 has left the game").arg(name);
		}
	}
	// Saved games use English action identifiers. Translate them only in the
	// on-screen preview. The log readers add the cards and the HTML styling.
	static QString previewAction(const QString &name, const QString &verb, const QString &value, int gameId)
	{
		const int amount = value.toInt();
		if (verb == "folds")
			return action(name, PLAYER_ACTION_FOLD, amount);
		if (verb == "checks")
			return action(name, PLAYER_ACTION_CHECK, amount);
		if (verb == "calls")
			return action(name, PLAYER_ACTION_CALL, amount);
		if (verb == "bets")
			return action(name, PLAYER_ACTION_BET, amount);
		if (verb == "is all in with")
			return action(name, PLAYER_ACTION_ALLIN, amount);
		if (verb == "wins" || verb == "wins (side pot)")
			return wins(name, amount, verb == "wins");
		if (verb == "wins game")
			return winsGame(name, gameId);
		if (verb == "sits out")
			return sitsOut(name);
		if (verb == "shows")
			return tr("%1 shows").arg(name);
		if (verb == "has")
			return tr("%1 has").arg(name);
		if (verb == "has left the game")
			return playerLeft(name, NTF_NET_REMOVED_ON_REQUEST);
		if (verb == "was kicked from the game")
			return playerLeft(name, NTF_NET_REMOVED_KICKED);
		if (verb == "is game admin now")
			return tr("%1 is game admin now!").arg(name);
		if (verb == "has joined the game")
			return tr("%1 has joined the game!").arg(name);
		if (verb == "starts as dealer")
			return tr("%1 starts as dealer.").arg(name);
		if (verb == "posts small blind")
			return postsSmallBlind(name, amount);
		if (verb == "posts big blind")
			return postsBigBlind(name, amount);
		return name + " " + verb + (value.isEmpty() ? QString() : " $" + value);
	}
};

#endif
