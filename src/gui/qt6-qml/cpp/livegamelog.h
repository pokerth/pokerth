#ifndef LIVEGAMELOG_H
#define LIVEGAMELOG_H

#include <QCoreApplication>
#include <QString>
#include <configfile.h>
#include <game_defs.h>
#include <net/socket_msg.h>

// Display text for the QML client's live history. The saved log uses its own
// English identifiers. Substitute all arguments together as names can contain %2.
class LiveGameLog
{
	Q_DECLARE_TR_FUNCTIONS(LiveGameLog)
public:
	explicit LiveGameLog(const ConfigFile *config)
		: englishTerms(config && config->readConfigInt("DontTranslateInternationalPokerStringsFromStyle"))
	{
	}

	QString action(const QString &name, int action, int amount) const
	{
		switch (action) {
		case PLAYER_ACTION_FOLD:
			return pokerText(QT_TR_NOOP("%1 folds.")).arg(name);
		case PLAYER_ACTION_CHECK:
			return pokerText(QT_TR_NOOP("%1 checks.")).arg(name);
		case PLAYER_ACTION_CALL:
			return pokerText(QT_TR_NOOP("%1 calls $%2.")).arg(name, QString::number(amount));
		case PLAYER_ACTION_BET:
		case PLAYER_ACTION_RAISE:
			// Both actions log the amount added to the pot, as in the saved history.
			return pokerText(QT_TR_NOOP("%1 bets $%2.")).arg(name, QString::number(amount));
		case PLAYER_ACTION_ALLIN:
			return pokerText(QT_TR_NOOP("%1 is all in with $%2.")).arg(name, QString::number(amount));
		default:
			return {};
		}
	}

	QString smallBlind(const QString &name, int amount) const
	{
		return pokerText(QT_TR_NOOP("%1 posts small blind ($%2)")).arg(name, QString::number(amount));
	}

	QString bigBlind(const QString &name, int amount) const
	{
		return pokerText(QT_TR_NOOP("%1 posts big blind ($%2)")).arg(name, QString::number(amount));
	}

	QString wins(const QString &name, int amount, bool main) const
	{
		return pokerText(main ? QT_TR_NOOP("%1 wins $%2") : QT_TR_NOOP("%1 wins $%2 (side pot)"))
			   .arg(name, QString::number(amount));
	}

	QString sitsOut(const QString &name) const
	{
		return pokerText(QT_TR_NOOP("%1 sits out")).arg(name);
	}

	QString round(int roundId) const
	{
		switch (roundId) {
		case GAME_STATE_FLOP:
			return pokerText(QT_TR_NOOP("Flop"));
		case GAME_STATE_TURN:
			return pokerText(QT_TR_NOOP("Turn"));
		case GAME_STATE_RIVER:
			return pokerText(QT_TR_NOOP("River"));
		default:
			return {};
		}
	}

	static QString header(int gameId, int handId)
	{
		return tr("## Game: %1 | Hand: %2 ##").arg(gameId).arg(handId);
	}

	static QString winsGame(const QString &name, int gameId)
	{
		return tr("%1 wins game %2!").arg(name, QString::number(gameId));
	}

	static QString cards(const QString &name, const QString &first, const QString &second, bool shows)
	{
		return (shows ? tr("%1 shows [%2, %3]") : tr("%1 has [%2, %3]")).arg(name, first, second);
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

private:
	QString pokerText(const char *source) const
	{
		return englishTerms ? QString::fromUtf8(source) : tr(source);
	}

	const bool englishTerms;
};

#endif
