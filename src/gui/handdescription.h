#ifndef HANDDESCRIPTION_H
#define HANDDESCRIPTION_H

#include <QCoreApplication>
#include <QString>
#include <iterator>

// Display only. The engine's original description remains the fallback for
// untranslated hands, and for older logs without a numeric hand value.
class HandDescription
{
	Q_DECLARE_TR_FUNCTIONS(HandDescription)
public:
	// SQLite stores the English text alongside the numeric hand value. Look
	// up the latter by column name so older layouts can still be displayed.
	static QString fromLog(char *const *row, int columns, int textColumn)
	{
		const QString fallback = QString::fromUtf8(row[columns + textColumn]);
		const QString key = QString::fromUtf8(row[textColumn]).chopped(4) + "int";
		for (int i = 0; i < columns; ++i) {
			if (key == QString::fromUtf8(row[i]))
				return format(QString::fromUtf8(row[columns + i]).toInt(), fallback);
		}
		return fallback;
	}

	static QString format(int value, const QString &fallback)
	{
		// In descending significance, including kickers. %1 is the main rank.
		static constexpr struct {
			int count;
			const char *pattern;
		} hands[] = {
			{5, QT_TR_NOOP("High card: %1 %2 %3 %4 %5")},
			{4, QT_TR_NOOP("Pair: %1-%1, %2 %3 %4")},
			{3, QT_TR_NOOP("Two pair: %1-%1, %2-%2, %3")},
			{3, QT_TR_NOOP("Three of a kind: %1-%1-%1, %2 %3")},
			{1, QT_TR_NOOP("Straight (%1 high)")},
			{5, QT_TR_NOOP("Flush: %1 %2 %3 %4 %5")},
			{2, QT_TR_NOOP("Full house: %1-%1-%1, %2-%2")},
			{2, QT_TR_NOOP("Four of a kind: %1-%1-%1-%1, %2")},
			{1, QT_TR_NOOP("Straight flush (%1 high)")},
			{0, QT_TR_NOOP("Royal Flush")}
		};
		const int category = value / 100000000;
		if (value <= 0 || fallback.isEmpty() || category >= int(std::size(hands)))
			return fallback;
		const auto &hand = hands[category];
		QString text = tr(hand.pattern);
		if (text == QLatin1String(hand.pattern))
			return fallback;

		// CardsValue::cardsValue packs two decimal digits per rank, except
		// that high card and flush split the last two digits into two ranks.
		static constexpr const char *ranks[] = {"2","3","4","5","6","7","8","9","10","J","Q","K","A"};
		const int codes[] = {value / 1000000 % 100, value / 10000 % 100, value / 100 % 100,
							 hand.count == 5 ? value / 10 % 10 : value % 100, value % 10};
		for (int i = 0; i < hand.count; ++i) {
			if (codes[i] >= int(std::size(ranks)))
				return fallback;
			text = text.arg(QLatin1String(ranks[codes[i]]));
		}
		return text;
	}
};

#endif
