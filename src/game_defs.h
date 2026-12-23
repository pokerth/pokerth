/*****************************************************************************
 * PokerTH - The open source texas holdem engine                             *
 * Copyright (C) 2006-2012 Felix Hammer, Florian Thauer, Lothar May          *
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
 *                                                                           *
 *                                                                           *
 * Additional permission under GNU AGPL version 3 section 7                  *
 *                                                                           *
 * If you modify this program, or any covered work, by linking or            *
 * combining it with the OpenSSL project's OpenSSL library (or a             *
 * modified version of that library), containing parts covered by the        *
 * terms of the OpenSSL or SSLeay licenses, the authors of PokerTH           *
 * (Felix Hammer, Florian Thauer, Lothar May) grant you additional           *
 * permission to convey the resulting work.                                  *
 * Corresponding Source for a non-source form of such a combination          *
 * shall include the source code for the parts of OpenSSL used as well       *
 * as that of the covered work.                                              *
 *****************************************************************************/
#ifndef GAME_DEFS_H
#define GAME_DEFS_H

#define MIN_NUMBER_OF_PLAYERS		2
#define MAX_NUMBER_OF_PLAYERS		10

#define MIN_GUI_SPEED			1
#define MAX_GUI_SPEED			11

#define DEBUG_MODE			0
#define SQLITE_LOG			1
#define HTML_LOG			0

#define POKERTH_VERSION_MAJOR	2
#define POKERTH_VERSION_MINOR	2
#define POKERTH_VERSION			((POKERTH_VERSION_MAJOR << 8) | POKERTH_VERSION_MINOR)

#define POKERTH_BETA_REVISION	0
#define POKERTH_BETA_RELEASE_STRING	 "2.2.0"

// --- Client type identifiers (encoded in high byte of buildId) ---
#define CLIENT_TYPE_QT_WIDGET	0x01	// Qt Widget client (final version: 2.1.9, bugfix builds 2.1.9.x; no official server login since 2.2.0)
#define CLIENT_TYPE_QML			0x02	// QML client (starting at 2.1.0)
#define CLIENT_TYPE_WEB			0x03	// Browser client (pokerth-web-client, WebSocket)

// --- Build ID encoding: (clientType << 24) | (major << 16) | (minor << 8) | revision ---
#define MAKE_BUILD_ID(type, major, minor, rev) \
	(((unsigned)(type) << 24) | ((unsigned)(major) << 16) | ((unsigned)(minor) << 8) | (unsigned)(rev))
#define BUILD_ID_GET_TYPE(id)		(((id) >> 24) & 0xFF)
#define BUILD_ID_GET_VERSION(id)	((id) & 0x00FFFFFF)
#define BUILD_ID_GET_MAJOR(id)		(((id) >> 16) & 0xFF)
#define BUILD_ID_GET_MINOR(id)		(((id) >> 8) & 0xFF)
#define BUILD_ID_GET_REVISION(id)	((id) & 0xFF)

// --- Qt Widget client version ---
// The widget client is discontinued and stays on 2.1.9 towards the server.
// Bugfix builds only count WIDGET_VERSION_PATCH up (2.1.9.1, 2.1.9.2, ...);
// the patch level is not part of the build ID, so every 2.1.9.x reports 2.1.9.
// Its own major/minor, so that the release version (POKERTH_VERSION_*) can move on.
#define WIDGET_VERSION_MAJOR	2
#define WIDGET_VERSION_MINOR	1
#define WIDGET_VERSION_REVISION	9
#define WIDGET_VERSION_PATCH	4
#define WIDGET_RELEASE_STRING	"2.1.9.4"

// Build ID for the Qt Widget client (this binary)
#define POKERTH_BUILD_ID	MAKE_BUILD_ID(CLIENT_TYPE_QT_WIDGET, WIDGET_VERSION_MAJOR, WIDGET_VERSION_MINOR, WIDGET_VERSION_REVISION)

// --- QML client version ---
// The QML client carries the release version (2.2.0 on).
#define QML_VERSION_MAJOR		2
#define QML_VERSION_MINOR		2
#define QML_VERSION_REVISION	0

// Build ID of the current QML release. The command line tools that log in to a
// server (pokerth_bot, pokerth_globalnotice) report it, since the official
// server accepts no widget client logins any more.
#define QML_BUILD_ID	MAKE_BUILD_ID(CLIENT_TYPE_QML, QML_VERSION_MAJOR, QML_VERSION_MINOR, QML_VERSION_REVISION)

// --- QML client production mode ---
// Enabled since v2.1.1: the official server (pokerth.net, v2.1.0+) supports CLIENT_TYPE_QML,
// so the QML client now identifies itself with its real client type and version.
// (While 0, it identified as CLIENT_TYPE_QT_WIDGET for compatibility with servers < 2.1.0.)
#define QML_CLIENT_PRODUCTION_MODE	1

// --- Minimum supported build IDs (server rejects anything below) ---
// Policy: current and previous release are allowed for each client type.
// Qt Widget: no login to the official server (POKERTH_OFFICIAL_SERVER) at all
// since 2.2.0 - the client is discontinued, its users move to the QML client
// (classic mode for the old look). Other dedicated servers and LAN games still
// take it from 2.1.9 on for good (all of its bugfix builds report 2.1.9).
#define MIN_BUILD_ID_QT_WIDGET	MAKE_BUILD_ID(CLIENT_TYPE_QT_WIDGET, 2, 1, 9)
// QML: min 2.1.12, current 2.2.0 (both allowed); update min to previous release with each new release
#define MIN_BUILD_ID_QML		MAKE_BUILD_ID(CLIENT_TYPE_QML, 2, 1, 12)
// Web: the browser client is developed and deployed independently of the
// desktop releases, so no version floor is enforced (any 0.0.0+ build is
// accepted). The exact version still ends up in the log and in the activity
// row, which is what the client type is there for.
#define MIN_BUILD_ID_WEB		MAKE_BUILD_ID(CLIENT_TYPE_WEB, 0, 0, 0)

#define SQLITE_LOG_VERSION		1

#define RANKING_GAME_START_CASH 10000
#define RANKING_GAME_NUMBER_OF_PLAYERS 10
#define RANKING_GAME_START_SBLIND 50
#define RANKING_GAME_RAISE_EVERY_HAND 11

enum ServerMode {
	SERVER_MODE_LAN,
	SERVER_MODE_INTERNET_NOAUTH,
	SERVER_MODE_INTERNET_AUTH
};

enum ServerTransportProtocol {
	TRANSPORT_PROTOCOL_TCP = 1,
	TRANSPORT_PROTOCOL_SCTP = 2,
	TRANSPORT_PROTOCOL_TCP_SCTP = 3,
	TRANSPORT_PROTOCOL_WEBSOCKET = 4,
	TRANSPORT_PROTOCOL_TCP_WEBSOCKET = 5,
	TRANSPORT_PROTOCOL_TCP_SCTP_WEBSOCKET = 7
};

enum GameState {
	GAME_STATE_PREFLOP = 0,
	GAME_STATE_FLOP,
	GAME_STATE_TURN,
	GAME_STATE_RIVER,
	GAME_STATE_POST_RIVER,
	GAME_STATE_PREFLOP_SMALL_BLIND = 0xF0,
	GAME_STATE_PREFLOP_BIG_BLIND = 0xF1
};

enum PlayerAction {
	PLAYER_ACTION_NONE = 0,
	PLAYER_ACTION_FOLD,
	PLAYER_ACTION_CHECK,
	PLAYER_ACTION_CALL,
	PLAYER_ACTION_BET,
	PLAYER_ACTION_RAISE,
	PLAYER_ACTION_ALLIN
};

enum PlayerActionCode {
	ACTION_CODE_VALID = 0,
	ACTION_CODE_INVALID_STATE,
	ACTION_CODE_NOT_YOUR_TURN,
	ACTION_CODE_NOT_ALLOWED
};

enum PlayerActionLog {
	LOG_ACTION_NONE = 0,
	LOG_ACTION_DEALER,      // starts as dealer
	LOG_ACTION_SMALL_BLIND, // posts small blind
	LOG_ACTION_BIG_BLIND,   // posts big blind
	LOG_ACTION_FOLD,        // folds
	LOG_ACTION_CHECK,       // checks
	LOG_ACTION_CALL,        // calls
	LOG_ACTION_BET,         // bets
	LOG_ACTION_ALL_IN,      // is all in with
	LOG_ACTION_SHOW,        // shows
	LOG_ACTION_HAS,         // has
	LOG_ACTION_WIN,         // wins
	LOG_ACTION_WIN_SIDE_POT,// wins (side pot)
	LOG_ACTION_SIT_OUT,     // sits out
	LOG_ACTION_WIN_GAME,    // wins game
	LOG_ACTION_LEFT,		// has left the game
	LOG_ACTION_KICKED,		// was kicked from the game
	LOG_ACTION_ADMIN,		// is game admin now
	LOG_ACTION_JOIN			// has joined the game
};

#define LOG_UPLOAD_ID_SIZE		40
#define LOG_UPLOAD_OK_STR		"OK"
#define LOG_UPLOAD_ERROR_STR	"ERROR"

enum LogUploadErrorCode {
	LOG_UPLOAD_ERROR_NO_FILE = 1,
	LOG_UPLOAD_ERROR_OPEN_DB = 2,
	LOG_UPLOAD_ERROR_MAX_NUM_TOTAL = 3,
	LOG_UPLOAD_ERROR_MAX_NUM_IP = 4,
	LOG_UPLOAD_ERROR_FILE_SIZE = 5,
	LOG_UPLOAD_ERROR_FILE_EXT = 6,
	LOG_UPLOAD_ERROR_FILE_HEAD = 7,
	LOG_UPLOAD_ERROR_ID = 8,
	LOG_UPLOAD_ERROR_FILE_MOVE = 9,
	LOG_UPLOAD_ERROR_INSERT_DB = 10
};

enum DenyKickPlayerReason {
	KICK_DENIED_INVALID_STATE = 0,
	KICK_DENIED_TOO_FEW_PLAYERS,
	KICK_DENIED_TEMPORARY,
	KICK_DENIED_OTHER_IN_PROGRESS,
	KICK_DENIED_INVALID_PLAYER_ID
};

enum DenyGameInvitationReason {
	DENY_GAME_INVITATION_NO = 0,
	DENY_GAME_INVITATION_BUSY
};

enum Button {
	BUTTON_NONE = 0,
	BUTTON_DEALER,
	BUTTON_SMALL_BLIND,
	BUTTON_BIG_BLIND
};

enum NetTimeoutReason {
	NETWORK_TIMEOUT_GENERIC = 0,
	NETWORK_TIMEOUT_GAME_ADMIN_IDLE,
	NETWORK_TIMEOUT_KICK_AFTER_AUTOFOLD
};

#endif
