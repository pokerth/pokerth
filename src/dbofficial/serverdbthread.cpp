/*****************************************************************************
 * PokerTH - The open source texas holdem engine                             *
 * Copyright (C) 2006-2016 Felix Hammer, Florian Thauer, Lothar May          *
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

#include <dbofficial/serverdbthread.h>
#include <dbofficial/asyncdbauth.h>
#include <dbofficial/asyncdblogin.h>
#include <dbofficial/asyncdbavatarblacklist.h>
#include <dbofficial/asyncdbcreategame.h>
#include <dbofficial/asyncdbendgame.h>
#include <dbofficial/asyncdbgameplace.h>
#include <dbofficial/asyncdbupdatescore.h>
#include <dbofficial/asyncdbreportavatar.h>
#include <dbofficial/asyncdbreportgame.h>
#include <dbofficial/asyncdbadminplayers.h>
#include <dbofficial/asyncdbshadowmute.h>
#include <dbofficial/asyncdbpendingpm.h>
#include <dbofficial/asyncdbblockplayer.h>
#include <dbofficial/asyncdbplayerlastgames.h>
#include <dbofficial/asyncdbsessionstart.h>
#include <dbofficial/asyncdbsessionend.h>
#include <dbofficial/asyncdblivestats.h>
#include <dbofficial/asyncdblobbychat.h>
#include <dbofficial/compositeasyncdbquery.h>
#include <dbofficial/db_table_defs.h>
#include <dbofficial/serverlogfields.h>
#include <core/serverlogqueue.h>
#include <game_defs.h>
#include <algorithm>
#include <ctime>
#include <sstream>
#include <dbofficial/mysqlpp_compat.h>

#include <core/loghelper.h> // @TODO: remove in productive
#include <boost/date_time/posix_time/posix_time.hpp>

// Interval (in seconds) at which the DB thread sends a keepalive ping
// to prevent the MySQL server from closing idle connections.
// 30s is well below typical MySQL wait_timeout values.
#define DB_KEEPALIVE_INTERVAL_SEC		30

// Upper bound for the pending query queue. Reached only if the database is
// unreachable for a long time while clients keep trying to log in. Queries
// beyond that limit are failed immediately instead of growing the queue
// without bound - a caller which gets an error can retry, a caller which
// waits for a reply that never comes cannot.
#define DB_MAX_QUEUE_SIZE				2000
// Log the backlog once it grows beyond this, so a stalling DB is visible in
// the server log while it happens, not only in hindsight.
#define DB_QUEUE_WARN_SIZE				25
// Queries slower than this are logged with their duration.
#define DB_SLOW_QUERY_MS				2000
// Reconnect backoff bounds.
#define DB_RECONNECT_MIN_DELAY_MS		250
#define DB_RECONNECT_MAX_DELAY_MS		5000
// The copy of server_messages.log is written in batches: at the latest after
// this many seconds, earlier if a batch is full. One multi-row INSERT per
// batch, kept well below max_allowed_packet.
#define DB_SERVER_LOG_FLUSH_SEC			2
#define DB_SERVER_LOG_BATCH_LINES		500
#define DB_SERVER_LOG_BATCH_BYTES		(256 * 1024)
// Code points per message: four bytes each still fit into a TEXT column.
#define DB_SERVER_LOG_MAX_MESSAGE_CHARS	16000
#define DB_SERVER_LOG_MAX_NAME_CHARS	64

#define QUERY_NICK_PREPARE				"nick_template"
#define QUERY_LOGIN_PREPARE				"login_template"
#define QUERY_LOGIN_KEEPAVATAR_PREPARE	"login_keepavatar_template"
#define QUERY_AVATAR_BLACKLIST_PREPARE	"avatar_blacklist_template"
#define QUERY_CREATE_GAME_PREPARE		"create_game_template"
#define QUERY_END_GAME_PREPARE			"end_game_template"
#define QUERY_GAME_PLAYER_PREPARE		"game_player_template"
#define QUERY_UPDATE_SCORE_PREPARE		"update_score_template"
#define QUERY_REPORT_AVATAR_PREPARE		"report_avatar_template"
#define QUERY_REPORT_GAME_PREPARE		"report_game_template"
#define QUERY_ADMIN_PLAYER_PREPARE		"admin_player_template"
#define QUERY_BLOCK_PLAYER_PREPARE		"block_player_template"
#define QUERY_PLAYER_LASTGAMES_PREPARE	"player_lastgames_template"
#define QUERY_SESSION_START_PREPARE		"session_start_template"
#define QUERY_SESSION_END_PREPARE		"session_end_template"
#define QUERY_LIVE_STATS_PREPARE		"live_stats_template"
#define QUERY_SHADOW_MUTE_PREPARE		"shadow_mute_template"
#define QUERY_PENDING_PM_LOAD_PREPARE	"pending_pm_load_template"
#define QUERY_PENDING_PM_STORE_PREPARE	"pending_pm_store_template"
#define QUERY_PENDING_PM_DELETE_PREPARE	"pending_pm_delete_template"
#define QUERY_PENDING_PM_EXPIRE_PREPARE	"pending_pm_expire_template"
#define QUERY_PLAYER_ID_BY_NAME_PREPARE	"player_id_by_name_template"
#define QUERY_LOBBY_CHAT_PREPARE		"lobby_chat_template"
// Column sizes of lobby_chat_log, in characters.
#define DB_LOBBY_CHAT_MAX_NAME_CHARS	64
#define DB_LOBBY_CHAT_MAX_MESSAGE_CHARS	128
// Must match SERVER_PENDING_PM_MAX_AGE_SEC of the lobby. A string, because
// mysqlpp::quote only covers the very next piece of the statement.
#define PENDING_PM_MAX_AGE_DAYS			"30"

using namespace std;

struct DBConnectionData {
	DBConnectionData() : conn(false) {}
	string host;
	string user;
	string pwd;
	string database;
	string encryptionKey;
	mysqlpp::Connection conn;
};

ServerDBThread::ServerDBThread(ServerDBCallback &cb, boost::shared_ptr<boost::asio::io_context> ioService)
	: m_ioService(ioService), m_callback(cb), m_queueHighWater(0), m_reconnectDelayMs(DB_RECONNECT_MIN_DELAY_MS),
	  m_isConnected(false), m_permanentError(false), m_previouslyConnected(false)
{
	m_connData.reset(new DBConnectionData);
}

ServerDBThread::~ServerDBThread()
{
}

void
ServerDBThread::SignalTermination()
{
	Thread::SignalTermination();
	// Take the queue lock before notifying: the waiting thread evaluates
	// ShouldTerminate() while holding it, so this cannot be a lost wakeup.
	boost::mutex::scoped_lock lock(m_asyncQueueMutex);
	m_queueCondition.notify_all();
}

void
ServerDBThread::Init(const string &host, const string &user, const string &pwd,
					 const string &database, const string &encryptionKey)
{
	m_connData->host = host;
	m_connData->user = user;
	m_connData->pwd = pwd;
	m_connData->database = database;
	m_connData->encryptionKey = encryptionKey;
}

void
ServerDBThread::Start()
{
	Run();
}

void
ServerDBThread::Stop()
{
	SignalTermination();
	this->Join(THREAD_WAIT_INFINITE);
}

void
ServerDBThread::AsyncPlayerLogin(unsigned requestId, const string &playerName)
{
	// Always queue the request, even if not currently connected.
	// The DB thread will process it once connection is re-established.
	list<string> params;
	params.push_back(m_connData->encryptionKey);
	params.push_back(playerName);
	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBAuth(
			requestId,
			QUERY_NICK_PREPARE,
			params));

	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::AsyncCheckAvatarBlacklist(unsigned requestId, const std::string &avatarHash)
{
	// Always queue the request, even if not currently connected.
	// The DB thread will process it once connection is re-established.
	list<string> params;
	params.push_back(avatarHash);
	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBAvatarBlacklist(
			requestId,
			QUERY_AVATAR_BLACKLIST_PREPARE,
			params));

	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::PlayerPostLogin(DB_id playerId, const std::string &avatarHash, const std::string &avatarType)
{
	list<string> params;
	params.push_back(mysqlpp::DateTime(time(NULL)));
	params.push_back(avatarHash);
	params.push_back(avatarType);
	ostringstream paramStream;
	paramStream << playerId;
	params.push_back(paramStream.str());
	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBLogin(
			playerId,
			QUERY_LOGIN_PREPARE,
			params));

	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::PlayerPostLoginKeepAvatar(DB_id playerId)
{
	list<string> params;
	params.push_back(mysqlpp::DateTime(time(NULL)));
	ostringstream paramStream;
	paramStream << playerId;
	params.push_back(paramStream.str());
	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBLogin(
			playerId,
			QUERY_LOGIN_KEEPAVATAR_PREPARE,
			params));

	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::PlayerLogout(DB_id /*playerId*/)
{
}


void
ServerDBThread::LogSessionStart(unsigned sessionNo, DB_id playerId, const string &nick, bool isGuest,
								unsigned clientBuildId, unsigned clientPlatform, const string &country,
								const string &ip)
{
	if (!IsActivityLoggingEnabled())
		return;

	// The run id is not passed here: it is prepended in AsyncDBSessionStart::Init(),
	// because a guest can reach the lobby before the database connection exists.
	//
	// Note on the parameter encoding: the executor turns a parameter that reads
	// exactly "NULL" into SQL NULL, which is how the optional columns below are
	// left empty. A player whose nick is literally "NULL" therefore loses their
	// activity row (nick is NOT NULL); nothing else about their session is
	// affected.
	list<string> params;
	ostringstream paramStream;
	paramStream << sessionNo;
	params.push_back(paramStream.str());
	if (playerId == DB_ID_INVALID) {
		params.push_back("NULL");
	} else {
		paramStream.str("");
		paramStream << playerId;
		params.push_back(paramStream.str());
	}
	params.push_back(nick);
	params.push_back(isGuest ? "1" : "0");
	if (clientBuildId == 0) {
		params.push_back("NULL");
	} else {
		paramStream.str("");
		paramStream << clientBuildId;
		params.push_back(paramStream.str());
	}
	// platformUnknown (0) means the client did not report an OS - clients
	// before 2.1.9 never do - and is stored as NULL, not as a platform of
	// its own.
	if (clientPlatform == 0) {
		params.push_back("NULL");
	} else {
		paramStream.str("");
		paramStream << clientPlatform;
		params.push_back(paramStream.str());
	}
	params.push_back(country.empty() ? "NULL" : country);
	params.push_back(ip.empty() ? "NULL" : ip);
	params.push_back(mysqlpp::DateTime(time(NULL)));

	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBSessionStart(
			sessionNo,
			QUERY_SESSION_START_PREPARE,
			params));

	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::LogSessionEnd(unsigned sessionNo, unsigned gameId, const string &closeReason)
{
	if (!IsActivityLoggingEnabled())
		return;

	// The row id is appended in AsyncDBSessionEnd::Init().
	list<string> params;
	const string now = mysqlpp::DateTime(time(NULL));
	params.push_back(now);
	// Second copy of the same timestamp: the duration is computed against the
	// stored connect time, so the database does not have to be told it twice.
	params.push_back(now);
	// The lobby knows its own game ids; the column references the game table,
	// so it has to be the database id of that game.
	DB_id gameDbId = gameId ? m_dbIdManager.GetGameDBId(gameId) : DB_ID_INVALID;
	if (gameDbId == DB_ID_INVALID) {
		params.push_back("NULL");
	} else {
		ostringstream paramStream;
		paramStream << gameDbId;
		params.push_back(paramStream.str());
	}
	params.push_back(closeReason.empty() ? "NULL" : closeReason);

	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBSessionEnd(
			sessionNo,
			QUERY_SESSION_END_PREPARE,
			params));

	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::UpdateLiveStats(unsigned playersOnline, unsigned tablesRunning, unsigned playersWaiting)
{
	if (!IsActivityLoggingEnabled() || !IsLiveStatsEnabled())
		return;

	// Unlike a session row, a snapshot is worthless once it is old, so it is
	// not queued while the database is away: a backlog replayed after the
	// reconnect would overwrite the row several times with counts nobody wants
	// to see any more. Nothing is lost by skipping - a website which cannot be
	// told the numbers cannot read them from this database either.
	if (!IsConnected())
		return;

	// The run id is prepended in AsyncDBLiveStats::Init().
	list<string> params;
	ostringstream paramStream;
	paramStream << playersOnline;
	params.push_back(paramStream.str());
	paramStream.str("");
	paramStream << tablesRunning;
	params.push_back(paramStream.str());
	paramStream.str("");
	paramStream << playersWaiting;
	params.push_back(paramStream.str());
	// Server-local wall clock, the same time base as server_session.connected_at:
	// the reader compares both against the same clock.
	params.push_back(mysqlpp::DateTime(time(NULL)));

	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBLiveStats(
			QUERY_LIVE_STATS_PREPARE,
			params));

	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::LogLobbyChat(unsigned sessionNo, DB_id playerId, const string &playerName,
							 const string &message, bool shadowMuted)
{
	if (!IsLobbyChatLogEnabled())
		return;

	// The run id is prepended in AsyncDBLobbyChat::Init().
	list<string> params;
	params.push_back(std::to_string(sessionNo));
	// Server-local wall clock, the same time base as server_log.logged_at.
	params.push_back(mysqlpp::DateTime(time(NULL)));
	params.push_back(std::to_string(playerId));
	// The chat text is not checked for valid UTF-8 on the way in, and a
	// utf8mb4 column rejects invalid bytes - which would lose the line.
	params.push_back(SanitizeServerLogText(playerName, DB_LOBBY_CHAT_MAX_NAME_CHARS));
	params.push_back(SanitizeServerLogText(message, DB_LOBBY_CHAT_MAX_MESSAGE_CHARS));
	params.push_back(shadowMuted ? "1" : "0");

	EnqueueQuery(boost::shared_ptr<AsyncDBQuery>(new AsyncDBLobbyChat(QUERY_LOBBY_CHAT_PREPARE, params)));
}

void
ServerDBThread::AsyncCreateGame(unsigned requestId, const string &gameName)
{
	list<string> params;
	params.push_back(gameName);
	params.push_back(mysqlpp::DateTime(time(NULL)));
	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBCreateGame(
			requestId,
			QUERY_CREATE_GAME_PREPARE,
			params));

	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::SetGamePlayerPlace(unsigned requestId, DB_id playerId, unsigned place)
{
	// The game id param is added later (during init of the async op), because it may be unknown.
	list<string> params;
	ostringstream paramStream;
	paramStream << playerId;
	params.push_back(paramStream.str());
	paramStream.str("");
	paramStream << place;
	params.push_back(paramStream.str());
	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBGamePlace(
			requestId,
			QUERY_GAME_PLAYER_PREPARE,
			params));

	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::SetPlayerLastGames(unsigned requestId, DB_id playerId, std::vector<long> last_games, std::string playerIp)
{

	std::ostringstream oss;
	std::copy(last_games.begin(), last_games.end(), std::ostream_iterator<int>(oss, ","));
	std::string last_gamesFieldValue( oss.str() );
	list<string> params;
	ostringstream paramStream;
	params.push_back(last_gamesFieldValue);
	params.push_back(playerIp);
	paramStream << playerId;
	params.push_back(paramStream.str());
	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBPlayerLastGames(
			requestId,
			QUERY_PLAYER_LASTGAMES_PREPARE,
			params));
	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::EndGame(unsigned requestId)
{
	// Set the end time of the game.
	{
		list<string> params;
		params.push_back(mysqlpp::DateTime(time(NULL)));
		boost::shared_ptr<AsyncDBQuery> asyncQuery(
			new AsyncDBEndGame(
				requestId,
				QUERY_END_GAME_PREPARE,
				params));

		EnqueueQuery(asyncQuery);
	}
	// Update the player scores.
	{
		list<string> params;
		boost::shared_ptr<AsyncDBQuery> asyncQuery(
			new AsyncDBUpdateScore(
				requestId,
				QUERY_UPDATE_SCORE_PREPARE,
				params));

		EnqueueQuery(asyncQuery);
	}
}

void
ServerDBThread::AsyncReportAvatar(unsigned requestId, unsigned replyId, DB_id reportedPlayerId, const std::string &avatarHash, const std::string &avatarType, DB_id *byPlayerId)
{
	list<string> params;
	ostringstream paramStream;
	paramStream << reportedPlayerId;
	params.push_back(paramStream.str());
	params.push_back(avatarHash);
	params.push_back(avatarType);
	if (byPlayerId) {
		paramStream.str("");
		paramStream << *byPlayerId;
		params.push_back(paramStream.str());
	} else {
		params.push_back("NULL");
	}
	params.push_back(mysqlpp::DateTime(time(NULL)));

	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBReportAvatar(
			requestId,
			replyId,
			QUERY_REPORT_AVATAR_PREPARE,
			params));

	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::AsyncReportGame(unsigned requestId, unsigned replyId, DB_id *creatorPlayerId, unsigned gameId, const std::string &gameName, DB_id *byPlayerId)
{
	list<string> params;
	ostringstream paramStream;
	if (creatorPlayerId) {
		paramStream << *creatorPlayerId;
		params.push_back(paramStream.str());
	} else {
		params.push_back("NULL");
	}
	params.push_back(gameName);
	if (byPlayerId) {
		paramStream.str("");
		paramStream << *byPlayerId;
		params.push_back(paramStream.str());
	} else {
		params.push_back("NULL");
	}
	params.push_back(mysqlpp::DateTime(time(NULL)));

	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBReportGame(
			requestId,
			replyId,
			gameId,
			QUERY_REPORT_GAME_PREPARE,
			params));

	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::AsyncQueryAdminPlayers(unsigned requestId)
{
	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBAdminPlayers(
			requestId,
			QUERY_ADMIN_PLAYER_PREPARE));
	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::AsyncQueryShadowMutedPlayers(unsigned requestId)
{
	// Never queue the statement while it is not prepared: executing an unknown
	// prepared statement counts as connection loss and would make the thread
	// reconnect over and over.
	if (!IsShadowMuteEnabled())
		return;
	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBShadowMute(
			requestId,
			QUERY_SHADOW_MUTE_PREPARE));
	EnqueueQuery(asyncQuery);
}

void
ServerDBThread::StorePendingPrivateMessage(unsigned long long messageId, DB_id recipientId, DB_id senderId, const std::string &text)
{
	if (!IsPendingPmEnabled())
		return;
	list<string> params;
	params.push_back(std::to_string(messageId));
	params.push_back(std::to_string(recipientId));
	params.push_back(std::to_string(senderId));
	params.push_back(text);
	EnqueueQuery(boost::shared_ptr<AsyncDBQuery>(new AsyncDBPendingPmUpdate(QUERY_PENDING_PM_STORE_PREPARE, params)));
}

void
ServerDBThread::DeletePendingPrivateMessages(DB_id recipientId, unsigned long long upToMessageId)
{
	if (!IsPendingPmEnabled())
		return;
	list<string> params;
	params.push_back(std::to_string(recipientId));
	params.push_back(std::to_string(upToMessageId));
	EnqueueQuery(boost::shared_ptr<AsyncDBQuery>(new AsyncDBPendingPmUpdate(QUERY_PENDING_PM_DELETE_PREPARE, params)));
}

void
ServerDBThread::DeleteExpiredPendingPrivateMessages()
{
	if (!IsPendingPmEnabled())
		return;
	EnqueueQuery(boost::shared_ptr<AsyncDBQuery>(new AsyncDBPendingPmUpdate(QUERY_PENDING_PM_EXPIRE_PREPARE, list<string>())));
}

void
ServerDBThread::AsyncQueryPlayerIdByName(unsigned requestId, const std::string &playerName)
{
	if (!IsPendingPmEnabled()) {
		boost::asio::post(*m_ioService, boost::bind(&ServerDBCallback::PlayerIdByName, &m_callback, requestId, DB_ID_INVALID, string()));
		return;
	}
	list<string> params;
	params.push_back(playerName);
	EnqueueQuery(boost::shared_ptr<AsyncDBQuery>(new AsyncDBPlayerIdByName(requestId, QUERY_PLAYER_ID_BY_NAME_PREPARE, params)));
}

void
ServerDBThread::AsyncBlockPlayer(unsigned requestId, unsigned replyId, DB_id playerId, int valid, int active)
{
	list<string> params;
	ostringstream paramStream;
	paramStream << valid;
	params.push_back(paramStream.str());
	paramStream.str("");
	paramStream << active;
	params.push_back(paramStream.str());
	paramStream.str("");
	paramStream << playerId;
	params.push_back(paramStream.str());
	boost::shared_ptr<AsyncDBQuery> asyncQuery(
		new AsyncDBBlockPlayer(
			requestId,
			replyId,
			QUERY_BLOCK_PLAYER_PREPARE,
			params));

	EnqueueQuery(asyncQuery);
}

bool
ServerDBThread::IsConnected() const
{
	boost::mutex::scoped_lock lock(m_isConnectedMutex);
	return m_isConnected;
}

void
ServerDBThread::EnqueueQuery(const boost::shared_ptr<AsyncDBQuery> &query)
{
	bool rejected = false;
	size_t size = 0;
	bool warn = false;
	{
		boost::mutex::scoped_lock lock(m_asyncQueueMutex);
		if (m_asyncQueue.size() >= (size_t)DB_MAX_QUEUE_SIZE) {
			rejected = true;
		} else {
			m_asyncQueue.push(query);
			size = m_asyncQueue.size();
			// Report a growing backlog once per new high water mark, so the
			// log shows a stalling database while it is happening.
			if (size >= (size_t)DB_QUEUE_WARN_SIZE && size > m_queueHighWater) {
				m_queueHighWater = size;
				warn = true;
			}
		}
	}
	if (rejected) {
		// Never leave the caller waiting for a reply that cannot come.
		LOG_ERROR("DB query queue full (" << DB_MAX_QUEUE_SIZE
				  << ") - failing query " << query->GetPreparedName() << ".");
		query->HandleError(*m_ioService, m_callback);
		return;
	}
	if (warn)
		LOG_ERROR("DB query backlog growing: " << size << " queries pending.");
	m_queueCondition.notify_one();
}

void
ServerDBThread::RequeueQuery(const boost::shared_ptr<AsyncDBQuery> &query)
{
	{
		boost::mutex::scoped_lock lock(m_asyncQueueMutex);
		m_asyncQueue.push(query);
	}
	m_queueCondition.notify_one();
}

size_t
ServerDBThread::GetQueueSize() const
{
	boost::mutex::scoped_lock lock(m_asyncQueueMutex);
	return m_asyncQueue.size();
}

// Wait until there is at least one query in the queue, termination was
// requested, or the keepalive interval elapsed. The queue itself is the
// predicate - there is no separate counter that could get out of step with
// it, so a query can never end up sitting in the queue unnoticed.
bool
ServerDBThread::WaitForQuery(unsigned timeoutSec)
{
	const boost::posix_time::ptime deadline =
		boost::posix_time::microsec_clock::universal_time()
		+ boost::posix_time::seconds(timeoutSec);
	boost::mutex::scoped_lock lock(m_asyncQueueMutex);
	while (m_asyncQueue.empty() && !ShouldTerminate()) {
		if (!m_queueCondition.timed_wait(lock, deadline))
			break; // Keepalive interval elapsed.
	}
	if (m_asyncQueue.empty())
		m_queueHighWater = 0;
	return !m_asyncQueue.empty();
}

void
ServerDBThread::DrainQueueWithError()
{
	AsyncDBQueryQueue pending;
	{
		boost::mutex::scoped_lock lock(m_asyncQueueMutex);
		pending.swap(m_asyncQueue);
		m_queueHighWater = 0;
	}
	if (!pending.empty())
		LOG_ERROR("DB thread stopping with " << pending.size()
				  << " pending queries - failing them all.");
	while (!pending.empty()) {
		pending.front()->HandleError(*m_ioService, m_callback);
		pending.pop();
	}
}

void
ServerDBThread::Main()
{
	while (!ShouldTerminate() && !HasPermanentError()) {
		if (HasDBConnection()) {
			SetConnected(true);
			// Use a timed wait so we can write the server log copy and send
			// periodic keepalive pings to prevent the MySQL server from
			// closing idle connections (default wait_timeout is often 28800s,
			// but external/cloud MySQL hosts frequently use much shorter values
			// like 60-300s).
			bool hasWork = WaitForQuery(DB_SERVER_LOG_FLUSH_SEC);
			const boost::posix_time::ptime now = boost::posix_time::microsec_clock::universal_time();
			if (hasWork) {
				// Validate the connection is still alive before executing.
				// mysqlpp::Connection::connected() only checks local state;
				// ping() actually talks to the server.
				if (!m_connData->conn.ping()) {
					LOG_ERROR("DB connection lost before query execution, reconnecting...");
					m_connData->conn.disconnect();
					// The query stays queued and is picked up again after the
					// reconnect - nothing was taken out of the queue here.
					continue;
				}
				HandleNextQuery();
				m_lastDBActivity = now;
			} else if (m_lastDBActivity.is_not_a_date_time()
					   || now - m_lastDBActivity >= boost::posix_time::seconds(DB_KEEPALIVE_INTERVAL_SEC)) {
				// Idle for the keepalive interval — send a keepalive ping.
				m_lastDBActivity = now;
				if (!m_connData->conn.ping()) {
					LOG_ERROR("DB keepalive ping failed, reconnecting...");
					m_connData->conn.disconnect();
				}
			}
			FlushServerLog(false);
		} else {
			SetConnected(false);
			EstablishDBConnection();
		}
	}
	SetConnected(false);
	CloseServerRun();
	// The last lines, including the ones about this shutdown. Whatever is
	// logged after this point is only in server_messages.log.
	FlushServerLog(true);
	serverlog_queue_set_enabled(false);
	m_connData->conn.disconnect();
	DrainQueueWithError();
}

bool
ServerDBThread::HasPermanentError() const
{
	return m_permanentError;
}

bool
ServerDBThread::HasDBConnection() const
{
	return m_connData->conn.connected();
}



bool
ServerDBThread::PrepareActivityStatements()
{
	mysqlpp::Query prepareSessionStart = m_connData->conn.query();
	prepareSessionStart
			<< "PREPARE " QUERY_SESSION_START_PREPARE " FROM " << mysqlpp::quote
			<< "INSERT INTO " DB_TABLE_SERVER_SESSION " (" DB_TABLE_SERVER_SESSION_COL_RUNID ", " DB_TABLE_SERVER_SESSION_COL_NO ", " DB_TABLE_SERVER_SESSION_COL_PLAYERID ", " DB_TABLE_SERVER_SESSION_COL_NICK ", " DB_TABLE_SERVER_SESSION_COL_ISGUEST ", " DB_TABLE_SERVER_SESSION_COL_BUILDID ", " DB_TABLE_SERVER_SESSION_COL_PLATFORM ", " DB_TABLE_SERVER_SESSION_COL_COUNTRY ", " DB_TABLE_SERVER_SESSION_COL_IP ", " DB_TABLE_SERVER_SESSION_COL_CONNECTED ") VALUES (?, ?, ?, ?, ?, ?, ?, ?, INET6_ATON(?), ?)";

	mysqlpp::Query prepareSessionEnd = m_connData->conn.query();
	prepareSessionEnd
			<< "PREPARE " QUERY_SESSION_END_PREPARE " FROM " << mysqlpp::quote
			<< "UPDATE " DB_TABLE_SERVER_SESSION " SET " DB_TABLE_SERVER_SESSION_COL_DISCONNECTED " = ?, " DB_TABLE_SERVER_SESSION_COL_DURATION " = TIMESTAMPDIFF(SECOND, " DB_TABLE_SERVER_SESSION_COL_CONNECTED ", ?), " DB_TABLE_SERVER_SESSION_COL_GAMEID " = ?, " DB_TABLE_SERVER_SESSION_COL_CLOSEREASON " = ? WHERE " DB_TABLE_SERVER_SESSION_COL_ID " = ?";

	if (!prepareSessionStart.exec() || !prepareSessionEnd.exec()) {
		LOG_ERROR("Activity logging disabled: cannot prepare statements, is "
				  DB_TABLE_SERVER_SESSION " missing? ("
				  << prepareSessionStart.error() << prepareSessionEnd.error() << ")");
		return false;
	}

	// Outside the all-or-nothing check above for the same reason that check is
	// outside the one for the login statements: the live snapshot is the
	// website's, and a database which has not seen the newer schema yet must
	// still log sessions. The row is a singleton, hence the fixed id 1 and the
	// upsert - it is created once and overwritten from then on.
	mysqlpp::Query prepareLiveStats = m_connData->conn.query();
	prepareLiveStats
			<< "PREPARE " QUERY_LIVE_STATS_PREPARE " FROM " << mysqlpp::quote
			<< "INSERT INTO " DB_TABLE_SERVER_LIVE_STATS " (" DB_TABLE_SERVER_LIVE_STATS_COL_ID ", " DB_TABLE_SERVER_LIVE_STATS_COL_RUNID ", " DB_TABLE_SERVER_LIVE_STATS_COL_ONLINE ", " DB_TABLE_SERVER_LIVE_STATS_COL_TABLES ", " DB_TABLE_SERVER_LIVE_STATS_COL_WAITING ", " DB_TABLE_SERVER_LIVE_STATS_COL_UPDATED ") VALUES (1, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE " DB_TABLE_SERVER_LIVE_STATS_COL_RUNID " = VALUES(" DB_TABLE_SERVER_LIVE_STATS_COL_RUNID "), " DB_TABLE_SERVER_LIVE_STATS_COL_ONLINE " = VALUES(" DB_TABLE_SERVER_LIVE_STATS_COL_ONLINE "), " DB_TABLE_SERVER_LIVE_STATS_COL_TABLES " = VALUES(" DB_TABLE_SERVER_LIVE_STATS_COL_TABLES "), " DB_TABLE_SERVER_LIVE_STATS_COL_WAITING " = VALUES(" DB_TABLE_SERVER_LIVE_STATS_COL_WAITING "), " DB_TABLE_SERVER_LIVE_STATS_COL_UPDATED " = VALUES(" DB_TABLE_SERVER_LIVE_STATS_COL_UPDATED ")";

	// Set either way: a reconnect after the table was finally created should
	// switch the heartbeat back on.
	const bool liveStatsReady = prepareLiveStats.exec();
	if (!liveStatsReady)
		LOG_ERROR("Live statistics disabled: cannot prepare statement, is "
				  DB_TABLE_SERVER_LIVE_STATS " missing? (" << prepareLiveStats.error() << ")");
	SetLiveStatsEnabled(liveStatsReady);

	return true;
}

bool
ServerDBThread::PrepareShadowMuteStatement()
{
	// NOW() rather than a timestamp from the server process: the web backend
	// writes the end date, and comparing against the database clock keeps
	// both sides on the same time zone.
	mysqlpp::Query prepareShadowMute = m_connData->conn.query();
	prepareShadowMute
			<< "PREPARE " QUERY_SHADOW_MUTE_PREPARE " FROM " << mysqlpp::quote
			<< "SELECT " DB_TABLE_PLAYER_COL_ID " FROM " DB_TABLE_PLAYER " WHERE " DB_TABLE_PLAYER_COL_SHADOWMUTEUNTIL " > NOW()";

	if (!prepareShadowMute.exec()) {
		LOG_ERROR("Shadow mute disabled: cannot prepare statement, is "
				  DB_TABLE_PLAYER "." DB_TABLE_PLAYER_COL_SHADOWMUTEUNTIL " missing? ("
				  << prepareShadowMute.error() << ")");
		return false;
	}
	return true;
}

bool
ServerDBThread::PreparePendingPmStatements()
{
	// A LEFT JOIN, so that the rows of deleted accounts still count for the
	// highest id the server continues from. The parameter mechanism turns the
	// string "NULL" into SQL NULL - for a chat line that says just that,
	// COALESCE puts the word back.
	mysqlpp::Query prepareLoad = m_connData->conn.query();
	prepareLoad
			<< "PREPARE " QUERY_PENDING_PM_LOAD_PREPARE " FROM " << mysqlpp::quote
			<< "SELECT m." DB_TABLE_PENDING_PM_COL_ID ", m." DB_TABLE_PENDING_PM_COL_RECIPIENT ", m." DB_TABLE_PENDING_PM_COL_SENDER ", p." DB_TABLE_PLAYER_COL_USERNAME ", TRIM(p." DB_TABLE_PLAYER_COL_COUNTRY "), TIMESTAMPDIFF(SECOND, m." DB_TABLE_PENDING_PM_COL_CREATED ", NOW()), m." DB_TABLE_PENDING_PM_COL_TEXT " FROM " DB_TABLE_PENDING_PM " m LEFT JOIN " DB_TABLE_PLAYER " p ON p." DB_TABLE_PLAYER_COL_ID " = m." DB_TABLE_PENDING_PM_COL_SENDER " ORDER BY m." DB_TABLE_PENDING_PM_COL_ID;

	mysqlpp::Query prepareStore = m_connData->conn.query();
	prepareStore
			<< "PREPARE " QUERY_PENDING_PM_STORE_PREPARE " FROM " << mysqlpp::quote
			<< "INSERT INTO " DB_TABLE_PENDING_PM " (" DB_TABLE_PENDING_PM_COL_ID ", " DB_TABLE_PENDING_PM_COL_RECIPIENT ", " DB_TABLE_PENDING_PM_COL_SENDER ", " DB_TABLE_PENDING_PM_COL_TEXT ", " DB_TABLE_PENDING_PM_COL_CREATED ") VALUES (?, ?, ?, COALESCE(?, 'NULL'), NOW())";

	mysqlpp::Query prepareDelete = m_connData->conn.query();
	prepareDelete
			<< "PREPARE " QUERY_PENDING_PM_DELETE_PREPARE " FROM " << mysqlpp::quote
			<< "DELETE FROM " DB_TABLE_PENDING_PM " WHERE " DB_TABLE_PENDING_PM_COL_RECIPIENT " = ? AND " DB_TABLE_PENDING_PM_COL_ID " <= ?";

	mysqlpp::Query prepareExpire = m_connData->conn.query();
	prepareExpire
			<< "PREPARE " QUERY_PENDING_PM_EXPIRE_PREPARE " FROM " << mysqlpp::quote
			<< "DELETE FROM " DB_TABLE_PENDING_PM " WHERE " DB_TABLE_PENDING_PM_COL_CREATED " < NOW() - INTERVAL " PENDING_PM_MAX_AGE_DAYS " DAY";

	// Only active, not blocked accounts can receive messages.
	mysqlpp::Query prepareIdByName = m_connData->conn.query();
	prepareIdByName
			<< "PREPARE " QUERY_PLAYER_ID_BY_NAME_PREPARE " FROM " << mysqlpp::quote
			<< "SELECT " DB_TABLE_PLAYER_COL_ID ", " DB_TABLE_PLAYER_COL_USERNAME " FROM " DB_TABLE_PLAYER " WHERE " DB_TABLE_PLAYER_COL_USERNAME " = ? AND " DB_TABLE_PLAYER_COL_ACTIVE " = 1 AND " DB_TABLE_PLAYER_COL_VALID " = 0";

	if (!prepareLoad.exec() || !prepareStore.exec() || !prepareDelete.exec()
			|| !prepareExpire.exec() || !prepareIdByName.exec()) {
		LOG_ERROR("Held back private messages disabled: cannot prepare statements, is "
				  DB_TABLE_PENDING_PM " missing? (" << prepareLoad.error() << prepareStore.error()
				  << prepareDelete.error() << prepareExpire.error() << prepareIdByName.error() << ")");
		return false;
	}
	return true;
}

bool
ServerDBThread::PrepareLobbyChatStatement()
{
	// The parameter mechanism turns the string "NULL" into SQL NULL - for a
	// chat line or a name that says just that, COALESCE puts the word back.
	mysqlpp::Query prepareLobbyChat = m_connData->conn.query();
	prepareLobbyChat
			<< "PREPARE " QUERY_LOBBY_CHAT_PREPARE " FROM " << mysqlpp::quote
			<< "INSERT INTO " DB_TABLE_LOBBY_CHAT " (" DB_TABLE_LOBBY_CHAT_COL_RUNID ", " DB_TABLE_LOBBY_CHAT_COL_SESSIONNO ", " DB_TABLE_LOBBY_CHAT_COL_SENT ", " DB_TABLE_LOBBY_CHAT_COL_PLAYERID ", " DB_TABLE_LOBBY_CHAT_COL_PLAYERNAME ", " DB_TABLE_LOBBY_CHAT_COL_MESSAGE ", " DB_TABLE_LOBBY_CHAT_COL_SHADOWMUTED ") VALUES (?, ?, ?, ?, COALESCE(?, 'NULL'), COALESCE(?, 'NULL'), ?)";

	if (!prepareLobbyChat.exec()) {
		LOG_ERROR("Lobby chat log disabled: cannot prepare statement, is "
				  DB_TABLE_LOBBY_CHAT " missing? (" << prepareLobbyChat.error() << ")");
		return false;
	}
	return true;
}

bool
ServerDBThread::IsLobbyChatLogEnabled() const
{
	boost::mutex::scoped_lock lock(m_activityLoggingMutex);
	return m_lobbyChatLog;
}

void
ServerDBThread::SetLobbyChatLogEnabled(bool enabled)
{
	boost::mutex::scoped_lock lock(m_activityLoggingMutex);
	m_lobbyChatLog = enabled;
}

bool
ServerDBThread::IsPendingPmEnabled() const
{
	boost::mutex::scoped_lock lock(m_activityLoggingMutex);
	return m_pendingPm;
}

void
ServerDBThread::SetPendingPmEnabled(bool enabled)
{
	boost::mutex::scoped_lock lock(m_activityLoggingMutex);
	m_pendingPm = enabled;
}

bool
ServerDBThread::IsShadowMuteEnabled() const
{
	boost::mutex::scoped_lock lock(m_activityLoggingMutex);
	return m_shadowMute;
}

void
ServerDBThread::SetShadowMuteEnabled(bool enabled)
{
	boost::mutex::scoped_lock lock(m_activityLoggingMutex);
	m_shadowMute = enabled;
}

bool
ServerDBThread::IsActivityLoggingEnabled() const
{
	boost::mutex::scoped_lock lock(m_activityLoggingMutex);
	return m_activityLogging;
}

void
ServerDBThread::SetActivityLoggingEnabled(bool enabled)
{
	boost::mutex::scoped_lock lock(m_activityLoggingMutex);
	m_activityLogging = enabled;
}

bool
ServerDBThread::IsLiveStatsEnabled() const
{
	boost::mutex::scoped_lock lock(m_activityLoggingMutex);
	return m_liveStats;
}

void
ServerDBThread::SetLiveStatsEnabled(bool enabled)
{
	boost::mutex::scoped_lock lock(m_activityLoggingMutex);
	m_liveStats = enabled;
}

void
ServerDBThread::OpenServerRun()
{
	// Once per process, not once per connection: a database hiccup is not a
	// restart, and a run row for every reconnect would make the downtime
	// between runs unreadable.
	if (m_dbIdManager.GetServerRunId() != DB_ID_INVALID)
		return;

	// Converted up front: the query's generic stream operator would format the
	// wrapper itself, not the SQL timestamp it converts to.
	const string startedAt = mysqlpp::DateTime(time(NULL));

	mysqlpp::Query insertRun = m_connData->conn.query();
	insertRun
			<< "INSERT INTO " DB_TABLE_SERVER_RUN
			" (" DB_TABLE_SERVER_RUN_COL_STARTED ", " DB_TABLE_SERVER_RUN_COL_BUILDID ") VALUES ("
			<< mysqlpp::quote << startedAt << ", "
			// Client type 0 marks this as the server's own version, so a run
			// row can never be mistaken for a client build.
			<< MAKE_BUILD_ID(0, POKERTH_VERSION_MAJOR, POKERTH_VERSION_MINOR, POKERTH_BETA_REVISION) << ")";
	if (!insertRun.exec()) {
		LOG_ERROR("Activity logging disabled: cannot write " DB_TABLE_SERVER_RUN " (" << insertRun.error() << ").");
		return;
	}

	mysqlpp::Query idQuery = m_connData->conn.query();
	idQuery << "SELECT LAST_INSERT_ID()";
	mysqlpp::StoreQueryResult idResult = idQuery.store();
	if (!idResult || idResult.num_rows() != 1) {
		LOG_ERROR("Activity logging disabled: no run id (" << idQuery.error() << ").");
		return;
	}
	DB_id runId = idResult[0][0];
	if (runId == DB_ID_INVALID) {
		LOG_ERROR("Activity logging disabled: run id is zero.");
		return;
	}
	m_dbIdManager.SetServerRunId(runId);

	// Sessions an earlier process left behind cannot be dated - it is unknown
	// when their connection actually went away. Mark them instead of inventing
	// an end time, so that "who is online" queries can skip them.
	mysqlpp::Query cleanup = m_connData->conn.query();
	cleanup
			<< "UPDATE " DB_TABLE_SERVER_SESSION
			" SET " DB_TABLE_SERVER_SESSION_COL_CLOSEREASON " = " << mysqlpp::quote << "server_gone"
			<< " WHERE " DB_TABLE_SERVER_SESSION_COL_DISCONNECTED " IS NULL"
			" AND " DB_TABLE_SERVER_SESSION_COL_CLOSEREASON " IS NULL"
			" AND " DB_TABLE_SERVER_SESSION_COL_RUNID " <> " << runId;
	if (!cleanup.exec())
		LOG_ERROR("Could not mark stale sessions of previous runs (" << cleanup.error() << ").");

	LOG_MSG("Activity logging active, server run #" << runId << ".");
}

void
ServerDBThread::CloseServerRun()
{
	DB_id runId = m_dbIdManager.GetServerRunId();
	if (runId == DB_ID_INVALID || !m_connData->conn.connected())
		return;

	const string now = mysqlpp::DateTime(time(NULL));

	// On a clean shutdown every still-open session ends now, and that is worth
	// recording: the queued close queries are about to be discarded with the
	// rest of the queue, so this is the last chance to date them correctly.
	mysqlpp::Query closeSessions = m_connData->conn.query();
	closeSessions
			<< "UPDATE " DB_TABLE_SERVER_SESSION
			" SET " DB_TABLE_SERVER_SESSION_COL_DISCONNECTED " = " << mysqlpp::quote << now
			<< ", " DB_TABLE_SERVER_SESSION_COL_DURATION " = TIMESTAMPDIFF(SECOND, "
			DB_TABLE_SERVER_SESSION_COL_CONNECTED ", " << mysqlpp::quote << now
			<< "), " DB_TABLE_SERVER_SESSION_COL_CLOSEREASON " = " << mysqlpp::quote << "server_stop"
			<< " WHERE " DB_TABLE_SERVER_SESSION_COL_RUNID " = " << runId
			<< " AND " DB_TABLE_SERVER_SESSION_COL_DISCONNECTED " IS NULL";
	if (!closeSessions.exec())
		LOG_ERROR("Could not close open sessions on shutdown (" << closeSessions.error() << ").");

	// Zero the live snapshot in the same breath, so that the website shows the
	// server as gone immediately instead of waiting for the row to age out. The
	// queued heartbeats are discarded with the rest of the queue right after
	// this, so it has to be written here, on the connection which is still up.
	if (IsLiveStatsEnabled()) {
		mysqlpp::Query clearLiveStats = m_connData->conn.query();
		clearLiveStats
				<< "INSERT INTO " DB_TABLE_SERVER_LIVE_STATS
				" (" DB_TABLE_SERVER_LIVE_STATS_COL_ID ", " DB_TABLE_SERVER_LIVE_STATS_COL_RUNID ", "
				DB_TABLE_SERVER_LIVE_STATS_COL_ONLINE ", " DB_TABLE_SERVER_LIVE_STATS_COL_TABLES ", "
				DB_TABLE_SERVER_LIVE_STATS_COL_WAITING ", " DB_TABLE_SERVER_LIVE_STATS_COL_UPDATED
				") VALUES (1, " << runId << ", 0, 0, 0, " << mysqlpp::quote << now
				<< ") ON DUPLICATE KEY UPDATE " DB_TABLE_SERVER_LIVE_STATS_COL_RUNID " = VALUES(" DB_TABLE_SERVER_LIVE_STATS_COL_RUNID "), "
				DB_TABLE_SERVER_LIVE_STATS_COL_ONLINE " = 0, " DB_TABLE_SERVER_LIVE_STATS_COL_TABLES " = 0, "
				DB_TABLE_SERVER_LIVE_STATS_COL_WAITING " = 0, " DB_TABLE_SERVER_LIVE_STATS_COL_UPDATED
				" = VALUES(" DB_TABLE_SERVER_LIVE_STATS_COL_UPDATED ")";
		if (!clearLiveStats.exec())
			LOG_ERROR("Could not zero " DB_TABLE_SERVER_LIVE_STATS " on shutdown (" << clearLiveStats.error() << ").");
	}

	mysqlpp::Query closeRun = m_connData->conn.query();
	closeRun
			<< "UPDATE " DB_TABLE_SERVER_RUN
			" SET " DB_TABLE_SERVER_RUN_COL_STOPPED " = " << mysqlpp::quote << now
			<< " WHERE " DB_TABLE_SERVER_RUN_COL_ID " = " << runId;
	if (!closeRun.exec())
		LOG_ERROR("Could not close server run #" << runId << " (" << closeRun.error() << ").");
}

void
ServerDBThread::EstablishDBConnection()
{
	m_connData->conn.set_option(new mysqlpp::SetCharsetNameOption("utf8"));
	if (!m_connData->conn.connect(
				m_connData->database.c_str(), m_connData->host.c_str(), m_connData->user.c_str(), m_connData->pwd.c_str())) {
		boost::asio::post(*m_ioService, boost::bind(&ServerDBCallback::ConnectFailed, &m_callback, m_connData->conn.error()));
		if (!m_previouslyConnected) {
			m_permanentError = true;
		} else {
			// Back off instead of hammering a database that is down; this
			// also keeps the log readable during an outage.
			Msleep(m_reconnectDelayMs);
			if (m_reconnectDelayMs < DB_RECONNECT_MAX_DELAY_MS)
				m_reconnectDelayMs = std::min<unsigned>(m_reconnectDelayMs * 2, DB_RECONNECT_MAX_DELAY_MS);
		}
	} else {
		mysqlpp::Query prepareNick = m_connData->conn.query();
		/*
		prepareNick
				<< "PREPARE " QUERY_NICK_PREPARE " FROM " << mysqlpp::quote
				<< "SELECT " DB_TABLE_PLAYER_COL_ID ", AES_DECRYPT(" DB_TABLE_PLAYER_COL_PASSWORD ", ?), " DB_TABLE_PLAYER_COL_VALID ", TRIM(" DB_TABLE_PLAYER_COL_COUNTRY "), " DB_TABLE_PLAYER_COL_LASTLOGIN ", " DB_TABLE_PLAYER_COL_ACTIVE " FROM " DB_TABLE_PLAYER " WHERE BINARY " DB_TABLE_PLAYER_COL_USERNAME " = ?";
		*/
		prepareNick
				<< "PREPARE " QUERY_NICK_PREPARE " FROM " << mysqlpp::quote
				<< "SELECT " DB_TABLE_PLAYER_COL_ID ", AES_DECRYPT(" DB_TABLE_PLAYER_COL_PASSWORD ", ?), " DB_TABLE_PLAYER_COL_VALID ", TRIM(" DB_TABLE_PLAYER_COL_COUNTRY "), " DB_TABLE_PLAYER_COL_LASTLOGIN ", " DB_TABLE_PLAYER_COL_LASTGAMES ", " DB_TABLE_PLAYER_COL_LASTIP ", " DB_TABLE_PLAYER_COL_ACTIVE " FROM " DB_TABLE_PLAYER " WHERE " DB_TABLE_PLAYER_COL_USERNAME " = ?";

		mysqlpp::Query prepareAvatarBlacklist = m_connData->conn.query();
		prepareAvatarBlacklist
				<< "PREPARE " QUERY_AVATAR_BLACKLIST_PREPARE " FROM " << mysqlpp::quote
				<< "SELECT " DB_TABLE_AVATAR_BLACKLIST_COL_ID " FROM " DB_TABLE_AVATAR_BLACKLIST " WHERE BINARY " DB_TABLE_AVATAR_BLACKLIST_COL_AVATAR_HASH " = ?";

		mysqlpp::Query prepareLogin = m_connData->conn.query();
		prepareLogin
				<< "PREPARE " QUERY_LOGIN_PREPARE " FROM " << mysqlpp::quote
				<< "UPDATE " DB_TABLE_PLAYER " SET " DB_TABLE_PLAYER_COL_LASTLOGIN " = ?, " DB_TABLE_PLAYER_COL_AVATARHASH " = ?, " DB_TABLE_PLAYER_COL_AVATARTYPE " = ? WHERE " DB_TABLE_PLAYER_COL_ID " = ?";
		// Only advance the login timestamp: the avatar columns stay as they are
		// if the announced avatar could not be accepted.
		mysqlpp::Query prepareLoginKeepAvatar = m_connData->conn.query();
		prepareLoginKeepAvatar
				<< "PREPARE " QUERY_LOGIN_KEEPAVATAR_PREPARE " FROM " << mysqlpp::quote
				<< "UPDATE " DB_TABLE_PLAYER " SET " DB_TABLE_PLAYER_COL_LASTLOGIN " = ? WHERE " DB_TABLE_PLAYER_COL_ID " = ?";
		mysqlpp::Query prepareCreateGame = m_connData->conn.query();
		prepareCreateGame
				<< "PREPARE " QUERY_CREATE_GAME_PREPARE " FROM " << mysqlpp::quote
				<< "INSERT INTO " DB_TABLE_GAME " (" DB_TABLE_GAME_COL_NAME ", " DB_TABLE_GAME_COL_STARTTIME ") VALUES (?, ?)";
		mysqlpp::Query prepareEndGame = m_connData->conn.query();
		prepareEndGame
				<< "PREPARE " QUERY_END_GAME_PREPARE " FROM " << mysqlpp::quote
				<< "UPDATE " DB_TABLE_GAME " SET " DB_TABLE_GAME_COL_ENDTIME " = ? WHERE " DB_TABLE_GAME_COL_ID " = ?";
		mysqlpp::Query prepareRelation = m_connData->conn.query();
		prepareRelation
				<< "PREPARE " QUERY_GAME_PLAYER_PREPARE " FROM " << mysqlpp::quote
				<< "INSERT INTO " DB_TABLE_GAMEPLAYER " (" DB_TABLE_GAMEPLAYER_COL_GAMEID ", " DB_TABLE_GAMEPLAYER_COL_PLAYERID ", " DB_TABLE_GAMEPLAYER_COL_PLACE ") VALUES (?, ?, ?)";
		mysqlpp::Query prepareScore = m_connData->conn.query();
		prepareScore
				<< "PREPARE " QUERY_UPDATE_SCORE_PREPARE " FROM " << mysqlpp::quote
				<< "CALL updatePointsForGame(?)";

		mysqlpp::Query prepareReportAvatar = m_connData->conn.query();
		prepareReportAvatar
				<< "PREPARE " QUERY_REPORT_AVATAR_PREPARE " FROM " << mysqlpp::quote
				<< "INSERT INTO " DB_TABLE_REP_AVATAR " (" DB_TABLE_REP_AVATAR_COL_PLAYERID ", " DB_TABLE_REP_AVATAR_COL_AVATARHASH ", " DB_TABLE_REP_AVATAR_COL_AVATARTYPE ", " DB_TABLE_REP_AVATAR_COL_BY_PLAYERID ", " DB_TABLE_REP_AVATAR_COL_TIMESTAMP ") VALUES (?, ?, ?, ?, ?)";

		mysqlpp::Query prepareReportGame = m_connData->conn.query();
		prepareReportGame
				<< "PREPARE " QUERY_REPORT_GAME_PREPARE " FROM " << mysqlpp::quote
				<< "INSERT INTO " DB_TABLE_REP_GAME " (" DB_TABLE_REP_GAME_COL_CREATOR ", " DB_TABLE_REP_GAME_COL_GAMENAME ", " DB_TABLE_REP_GAME_COL_BY_PLAYERID ", " DB_TABLE_REP_GAME_COL_TIMESTAMP ", " DB_TABLE_REP_GAME_COL_GAMEID ") VALUES (?, ?, ?, ?, ?)";

		mysqlpp::Query prepareAdminPlayer = m_connData->conn.query();
		prepareAdminPlayer
				<< "PREPARE " QUERY_ADMIN_PLAYER_PREPARE " FROM " << mysqlpp::quote
				<< "SELECT " DB_TABLE_ADMIN_PLAYER_COL_PLAYERID " FROM " DB_TABLE_ADMIN_PLAYER;

		mysqlpp::Query prepareBlockPlayer = m_connData->conn.query();
		prepareBlockPlayer
				<< "PREPARE " QUERY_BLOCK_PLAYER_PREPARE " FROM " << mysqlpp::quote
				<< "UPDATE " DB_TABLE_PLAYER " SET " DB_TABLE_PLAYER_COL_VALID " = ?, " DB_TABLE_PLAYER_COL_ACTIVE " = ? WHERE " DB_TABLE_PLAYER_COL_ID " = ?";
		mysqlpp::Query preparePlayerLastGames = m_connData->conn.query();
		preparePlayerLastGames
				<< "PREPARE " QUERY_PLAYER_LASTGAMES_PREPARE " FROM " << mysqlpp::quote
				<< "UPDATE " DB_TABLE_PLAYER " SET " DB_TABLE_PLAYER_COL_LASTGAMES " = ?, " DB_TABLE_PLAYER_COL_LASTIP " = ? WHERE " DB_TABLE_PLAYER_COL_ID " = ?";
		if (!prepareNick.exec() || !prepareAvatarBlacklist.exec() || !prepareLogin.exec()
				|| !prepareLoginKeepAvatar.exec() || !prepareCreateGame.exec()
				|| !prepareEndGame.exec() || !prepareRelation.exec() || !prepareScore.exec() || !prepareReportAvatar.exec()
				|| !prepareReportGame.exec() || !prepareAdminPlayer.exec() || !prepareBlockPlayer.exec() || !preparePlayerLastGames.exec()) {
			string tmpError = string(prepareNick.error()) + prepareAvatarBlacklist.error() + prepareLogin.error() +
							  prepareLoginKeepAvatar.error() + prepareCreateGame.error() +
							  prepareEndGame.error() + prepareRelation.error() + prepareScore.error() + prepareReportAvatar.error() +
							  prepareReportGame.error() + prepareAdminPlayer.error() + prepareBlockPlayer.error() + preparePlayerLastGames.error();
			m_connData->conn.disconnect();
			boost::asio::post(*m_ioService, boost::bind(&ServerDBCallback::ConnectFailed, &m_callback, tmpError));
			if (!m_previouslyConnected) {
				// Broken schema or credentials at startup - no point retrying.
				m_permanentError = true;
			} else {
				// The statements were fine before, so this is a hiccup of the
				// server we just reconnected to. Retrying is the only sane
				// option: giving up would end the DB thread and leave every
				// future login waiting for a reply forever.
				LOG_ERROR("Failed to prepare statements after reconnect, retrying: " << tmpError);
				Msleep(m_reconnectDelayMs);
				if (m_reconnectDelayMs < DB_RECONNECT_MAX_DELAY_MS)
					m_reconnectDelayMs = std::min<unsigned>(m_reconnectDelayMs * 2, DB_RECONNECT_MAX_DELAY_MS);
			}
		} else {
			boost::asio::post(*m_ioService, boost::bind(&ServerDBCallback::ConnectSuccess, &m_callback));
			m_previouslyConnected = true;
			m_reconnectDelayMs = DB_RECONNECT_MIN_DELAY_MS;
			// Deliberately after the mandatory statements and outside their
			// all-or-nothing check: activity logging is a side channel, and a
			// missing server_session table must cost the activity data, never
			// the ability to log players in.
			if (PrepareActivityStatements())
				OpenServerRun();
			else
				SetActivityLoggingEnabled(false);
			// Same reasoning: a database without the shadow mute column must
			// still let players log in and chat.
			SetShadowMuteEnabled(PrepareShadowMuteStatement());
			// The same once more. The stored messages are read only after the
			// first connect: from then on the lobby holds them in memory.
			SetPendingPmEnabled(PreparePendingPmStatements());
			if (IsPendingPmEnabled() && !m_pendingPmLoaded) {
				m_pendingPmLoaded = true;
				DeleteExpiredPendingPrivateMessages();
				EnqueueQuery(boost::shared_ptr<AsyncDBQuery>(new AsyncDBPendingPmLoad(QUERY_PENDING_PM_LOAD_PREPARE)));
			}
			// The lobby chat log as well: without the table chat goes on,
			// it is just not recorded.
			SetLobbyChatLogEnabled(PrepareLobbyChatStatement());
			// And once more: the server log copy is the least important of all.
			PrepareServerLog();
			const size_t pending = GetQueueSize();
			if (pending)
				LOG_MSG("DB connection ready with " << pending << " pending queries.");
		}
	}
}

// Helper: check whether a MySQL/Qt error message indicates a transient
// failure that is worth retrying (connection loss, deadlock, lock timeout).
static bool IsTransientDBError(const string &error)
{
	// Connection-level errors
	if (error.find("Lost connection") != string::npos)          return true;
	if (error.find("server has gone away") != string::npos)     return true;
	if (error.find("gone away") != string::npos)                return true;
	if (error.find("lost connection") != string::npos)          return true;
	// InnoDB deadlock / lock-wait timeout — safe to retry
	if (error.find("Deadlock") != string::npos)                 return true;
	if (error.find("deadlock") != string::npos)                 return true;
	if (error.find("Lock wait timeout") != string::npos)        return true;
	if (error.find("lock wait timeout") != string::npos)        return true;
	// Qt QMYSQL driver may report these
	if (error.find("QMYSQL: Unable to execute query") != string::npos
			&& (error.find("2006") != string::npos       // CR_SERVER_GONE_ERROR
				|| error.find("2013") != string::npos))  // CR_SERVER_LOST
		return true;
	// The prepared statements live in the MySQL session. If the client library
	// silently reconnected underneath us they are gone, and every query fails
	// with 1243 until we prepare them again - which only happens on a full
	// reconnect. Treat it as connection loss so we do exactly that.
	if (error.find("Unknown prepared statement handler") != string::npos) return true;
	if (error.find("1243") != string::npos)                                return true;
	return false;
}

// Helper: check whether the transient error is specifically a connection loss
// (as opposed to a deadlock that does not require reconnection).
static bool IsConnectionLossError(const string &error)
{
	if (error.find("Lost connection") != string::npos)          return true;
	if (error.find("server has gone away") != string::npos)     return true;
	if (error.find("gone away") != string::npos)                return true;
	if (error.find("lost connection") != string::npos)          return true;
	if (error.find("2006") != string::npos)                     return true;
	if (error.find("2013") != string::npos)                     return true;
	// See IsTransientDBError: lost prepared statements can only be recovered
	// by reconnecting, which re-prepares them.
	if (error.find("Unknown prepared statement handler") != string::npos) return true;
	if (error.find("1243") != string::npos)                     return true;
	return false;
}

void
ServerDBThread::HandleNextQuery()
{
	boost::shared_ptr<AsyncDBQuery> nextQuery;
	{
		boost::mutex::scoped_lock lock(m_asyncQueueMutex);
		if (!m_asyncQueue.empty()) {
			nextQuery = m_asyncQueue.front();
			m_asyncQueue.pop();
		}
	}
	if (nextQuery) {
		const boost::posix_time::ptime queryStart =
			boost::posix_time::microsec_clock::universal_time();
		bool queryFailed = false;
		// Number of immediate retries for transient errors (deadlock etc.)
		// that do NOT require a full reconnect.
		static const int MAX_TRANSIENT_RETRIES = 2;
		int transientRetries = 0;

		// Maximum number of times a query may be deferred (re-queued)
		// because a dependency (e.g. game DB ID from AsyncCreateGame)
		// is not yet available.  This allows the dependent CreateGame
		// query to be processed first.  If the limit is exceeded the
		// dependency will never arrive (permanent CreateGame failure)
		// and we give up with an error.
		static const unsigned MAX_DEFER_COUNT = 50;

retry_query:
		do {
			if (!nextQuery->Init(m_dbIdManager)) {
				// Dependency not available – defer this query.
				nextQuery->IncrementDeferCount();
				if (nextQuery->GetDeferCount() <= MAX_DEFER_COUNT) {
					LOG_ERROR("Deferring query " + nextQuery->GetPreparedName()
							  + " (defer #" + std::to_string(nextQuery->GetDeferCount())
							  + ") – waiting for dependency.");
					RequeueQuery(nextQuery);
					// If this is the only queued query, the query it depends
					// on has not been enqueued yet. Spinning through all
					// deferrals within microseconds would drop it for no
					// reason - give the producer a moment.
					if (GetQueueSize() <= 1)
						Msleep(20);
				} else {
					LOG_ERROR("Query " + nextQuery->GetPreparedName()
							  + " deferred " + std::to_string(MAX_DEFER_COUNT)
							  + " times – dependency never arrived, giving up.");
					nextQuery->HandleError(*m_ioService, m_callback);
				}
				break;
			}
			mysqlpp::Query executeQuery = m_connData->conn.query();
			executeQuery << "EXECUTE " << nextQuery->GetPreparedName();

			list<string> paramList;
			nextQuery->GetParams(paramList);
			if (!paramList.empty()) {
				executeQuery << " using ";
				mysqlpp::Query paramQuery = m_connData->conn.query();
				paramQuery << "SET ";
				unsigned counter = 1;
				list<string>::iterator i = paramList.begin();
				list<string>::iterator end = paramList.end();
				while (i != end) {
					if (counter > 1) {
						paramQuery << ", ";
						executeQuery << ", ";
					}
					paramQuery << "@param" << counter << " = ";
					if (*i == "NULL") {
						paramQuery << "NULL";
					} else {
						paramQuery << mysqlpp::quote << *i;
					}
					executeQuery << "@param" << counter;
					++counter;
					++i;
				}
				if (!paramQuery.exec()) {
					string tmpError = paramQuery.error();
					LOG_ERROR("DB param-set failed for " + nextQuery->GetPreparedName()
							  + ": " + tmpError + " | SQL: " + paramQuery.str());
					if (IsTransientDBError(tmpError)) {
						if (IsConnectionLossError(tmpError) || !m_connData->conn.connected()) {
							m_connData->conn.disconnect();
							queryFailed = true;
							break;
						}
						// Deadlock / lock-wait: retry in-place
						if (++transientRetries <= MAX_TRANSIENT_RETRIES) {
							LOG_ERROR("Transient DB error in param-set (retry "
									  + std::to_string(transientRetries) + "): " + tmpError);
							Msleep(50 * transientRetries);
							goto retry_query;
						}
					}
					// Non-transient error (e.g. syntax): do NOT disconnect,
					// just drop the broken query and continue. HandleError is
					// mandatory here - without it a login query would simply
					// vanish and the client would wait for an answer forever.
					boost::asio::post(*m_ioService, boost::bind(&ServerDBCallback::QueryError, &m_callback, tmpError));
					nextQuery->HandleError(*m_ioService, m_callback);
					break;
				}
			}
			if (nextQuery->RequiresResultSet()) {
				mysqlpp::StoreQueryResult res = executeQuery.store();
				if (res) {
					nextQuery->HandleResult(executeQuery, m_dbIdManager, res, *m_ioService, m_callback);
				} else {
					string error = executeQuery.error();
					LOG_ERROR("DB execute(store) failed for " + nextQuery->GetPreparedName()
							  + ": " + error + " | SQL: " + executeQuery.str());
					if (IsTransientDBError(error)) {
						if (IsConnectionLossError(error) || !m_connData->conn.connected()) {
							m_connData->conn.disconnect();
							queryFailed = true;
							break;
						}
						if (++transientRetries <= MAX_TRANSIENT_RETRIES) {
							LOG_ERROR("Transient DB error in store (retry "
									  + std::to_string(transientRetries) + "): " + error);
							Msleep(50 * transientRetries);
							goto retry_query;
						}
					}
					nextQuery->HandleError(*m_ioService, m_callback);
				}
			} else {
				if (executeQuery.exec()) {
					nextQuery->HandleNoResult(executeQuery, m_dbIdManager, *m_ioService, m_callback);
				} else {
					string error = executeQuery.error();
					LOG_ERROR("DB execute(exec) failed for " + nextQuery->GetPreparedName()
							  + ": " + error + " | SQL: " + executeQuery.str());
					if (IsTransientDBError(error)) {
						if (IsConnectionLossError(error) || !m_connData->conn.connected()) {
							m_connData->conn.disconnect();
							queryFailed = true;
							break;
						}
						if (++transientRetries <= MAX_TRANSIENT_RETRIES) {
							LOG_ERROR("Transient DB error in exec (retry "
									  + std::to_string(transientRetries) + "): " + error);
							Msleep(50 * transientRetries);
							goto retry_query;
						}
					}
					nextQuery->HandleError(*m_ioService, m_callback);
				}
			}
		} while (nextQuery->Next()); // Consider composite queries.

		// If query failed due to connection loss, put it back in the queue
		// so it can be retried after reconnection
		if (queryFailed)
			RequeueQuery(nextQuery);

		const long elapsedMs = (boost::posix_time::microsec_clock::universal_time()
								- queryStart).total_milliseconds();
		if (elapsedMs >= DB_SLOW_QUERY_MS)
			LOG_ERROR("Slow DB query " << nextQuery->GetPreparedName()
					  << ": " << elapsedMs << " ms (" << GetQueueSize() << " queued).");
	}
}

void
ServerDBThread::PrepareServerLog()
{
	// No statement to prepare - the lines go out as one multi-row INSERT per
	// batch, which a prepared statement cannot express. This only checks that
	// the table and every column the INSERT names exist.
	mysqlpp::Query probe = m_connData->conn.query();
	probe << "SELECT " DB_TABLE_SERVER_LOG_COL_RUNID ", " DB_TABLE_SERVER_LOG_COL_LOGGED ", " DB_TABLE_SERVER_LOG_COL_LEVEL ", " DB_TABLE_SERVER_LOG_COL_SESSIONNO ", " DB_TABLE_SERVER_LOG_COL_GAMEID ", " DB_TABLE_SERVER_LOG_COL_PLAYERUID ", " DB_TABLE_SERVER_LOG_COL_PLAYERID ", " DB_TABLE_SERVER_LOG_COL_PLAYERNAME ", " DB_TABLE_SERVER_LOG_COL_IP ", " DB_TABLE_SERVER_LOG_COL_MESSAGE " FROM " DB_TABLE_SERVER_LOG " LIMIT 0";
	const bool ready = probe.exec();
	// Reported once, and again only when it changes - not on every reconnect.
	const bool changed = !m_serverLogChecked || ready != m_serverLog;
	m_serverLogChecked = true;
	m_serverLog = ready;
	if (ready) {
		// Collecting since loghelper_init(), or switched on again after the
		// table was missing on an earlier connect - the lines in between are
		// then only in the file.
		serverlog_queue_set_enabled(true);
		if (changed)
			LOG_MSG("Server log copy to " DB_TABLE_SERVER_LOG " active.");
	} else {
		// Off before the message, so that nothing waits for a table which is
		// not there.
		serverlog_queue_set_enabled(false);
		if (changed)
			LOG_ERROR("Server log copy disabled: is " DB_TABLE_SERVER_LOG " missing? (" << probe.error() << ")");
	}
}

void
ServerDBThread::FlushServerLog(bool force)
{
	if (!m_serverLog)
		return;
	const boost::posix_time::ptime now = boost::posix_time::microsec_clock::universal_time();
	if (!force && serverlog_queue_size() < DB_SERVER_LOG_BATCH_LINES && !m_lastServerLogFlush.is_not_a_date_time()
			&& now - m_lastServerLogFlush < boost::posix_time::seconds(DB_SERVER_LOG_FLUSH_SEC))
		return;
	m_lastServerLogFlush = now;

	// A forced flush runs at shutdown: everything, but not forever if the
	// lines keep coming faster than they can be written.
	for (unsigned batch = 0; batch < (force ? 100u : 1u); ++batch) {
		if (!m_connData->conn.connected())
			return;
		deque<ServerLogLine> lines;
		unsigned long dropped = 0;
		if (!serverlog_queue_take(lines, DB_SERVER_LOG_BATCH_LINES, DB_SERVER_LOG_BATCH_BYTES, dropped))
			return;

		const DB_id runId = m_dbIdManager.GetServerRunId();
		mysqlpp::Query insert = m_connData->conn.query();
		insert << "INSERT INTO " DB_TABLE_SERVER_LOG " (" DB_TABLE_SERVER_LOG_COL_RUNID ", " DB_TABLE_SERVER_LOG_COL_LOGGED ", " DB_TABLE_SERVER_LOG_COL_LEVEL ", " DB_TABLE_SERVER_LOG_COL_SESSIONNO ", " DB_TABLE_SERVER_LOG_COL_GAMEID ", " DB_TABLE_SERVER_LOG_COL_PLAYERUID ", " DB_TABLE_SERVER_LOG_COL_PLAYERID ", " DB_TABLE_SERVER_LOG_COL_PLAYERNAME ", " DB_TABLE_SERVER_LOG_COL_IP ", " DB_TABLE_SERVER_LOG_COL_MESSAGE ") VALUES ";
		// The number columns come out of the parser as plain digits or empty,
		// so they go in unquoted; everything taken from text is quoted.
		auto number = [](const string &digits) {
			return digits.empty() ? string("NULL") : digits;
		};
		bool first = true;
		for (const ServerLogLine &line : lines) {
			const ServerLogFields fields = ParseServerLogFields(line.message);
			// Server-local wall clock, as in the file and in server_session.
			const string loggedAt = mysqlpp::DateTime(line.time);
			if (!first)
				insert << ", ";
			first = false;
			insert << "(";
			if (runId == DB_ID_INVALID)
				insert << "NULL";
			else
				insert << runId;
			insert << ", " << mysqlpp::quote << loggedAt << ", " << mysqlpp::quote << string(line.level)
				   << ", " << number(fields.sessionNo) << ", " << number(fields.gameId)
				   << ", " << number(fields.playerUid) << ", " << number(fields.playerId) << ", ";
			if (fields.playerName.empty())
				insert << "NULL";
			else
				insert << mysqlpp::quote << fields.playerName;
			insert << ", ";
			if (fields.ip.empty())
				insert << "NULL";
			else
				insert << "INET6_ATON(" << mysqlpp::quote << fields.ip << ")";
			insert << ", " << mysqlpp::quote << SanitizeServerLogText(line.message, DB_SERVER_LOG_MAX_MESSAGE_CHARS) << ")";
		}

		if (!insert.exec()) {
			const string error = insert.error();
			if (IsTransientDBError(error) || !m_connData->conn.connected()) {
				// Try again with the next batch, after the reconnect if the
				// connection is gone. Nothing is lost but the order of the
				// lines logged meanwhile, which stays intact as well: they
				// queue up behind these.
				serverlog_queue_put_back(lines);
				if (IsConnectionLossError(error) || !m_connData->conn.connected())
					m_connData->conn.disconnect();
				return;
			}
			// Anything else would fail again with every batch and fill the log
			// with this very message - stop until the next connect checks the
			// table again. Off before the message, for the same reason.
			m_serverLog = false;
			serverlog_queue_set_enabled(false);
			LOG_ERROR("Server log copy disabled: INSERT into " DB_TABLE_SERVER_LOG " failed (" << error << ").");
			return;
		}
		m_lastDBActivity = now;
		if (dropped)
			LOG_ERROR("Server log copy: " << dropped << " lines were dropped because the buffer was full.");
	}
}

void
ServerDBThread::SetConnected(bool isConnected)
{
	boost::mutex::scoped_lock lock(m_isConnectedMutex);
	m_isConnected = isConnected;
}

