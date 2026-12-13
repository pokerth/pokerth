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
/* Server database thread. */

#ifndef _SERVERDBTHREAD_H_
#define _SERVERDBTHREAD_H_

#include <boost/asio.hpp>
#include <boost/date_time/posix_time/posix_time_types.hpp>
#include <boost/thread/condition_variable.hpp>
#include <boost/enable_shared_from_this.hpp>
#include <queue>
#include <db/serverdbinterface.h>
#include <db/serverdbcallback.h>
#include <dbofficial/dbidmanager.h>
#include <core/thread.h>


struct DBConnectionData;
class AsyncDBQuery;

class ServerDBThread : public ServerDBInterface, public Thread, public boost::enable_shared_from_this<ServerDBThread>
{
public:
	ServerDBThread(ServerDBCallback &cb, boost::shared_ptr<boost::asio::io_context> ioService);
	virtual ~ServerDBThread();

	virtual void SignalTermination();

	virtual void Init(const std::string &host, const std::string &user, const std::string &pwd,
					  const std::string &database, const std::string &encryptionKey);

	virtual void Start();
	virtual void Stop();

	virtual void AsyncPlayerLogin(unsigned requestId, const std::string &playerName);
	virtual void AsyncCheckAvatarBlacklist(unsigned requestId, const std::string &avatarHash);
	virtual void PlayerPostLogin(DB_id playerId, const std::string &avatarHash, const std::string &avatarType);
	virtual void PlayerPostLoginKeepAvatar(DB_id playerId);
	virtual void PlayerLogout(DB_id playerId);

	virtual void AsyncCreateGame(unsigned requestId, const std::string &gameName);
	virtual void SetGamePlayerPlace(unsigned requestId, DB_id playerId, unsigned place);
	virtual void SetPlayerLastGames(unsigned requestId, DB_id playerId, std::vector<long> last_games, std::string playerIp);
	virtual void EndGame(unsigned requestId);

	virtual void AsyncReportAvatar(unsigned requestId, unsigned replyId, DB_id reportedPlayerId, const std::string &avatarHash, const std::string &avatarType, DB_id *byPlayerId);
	virtual void AsyncReportGame(unsigned requestId, unsigned replyId, DB_id *creatorPlayerId, unsigned gameId, const std::string &gameName, DB_id *byPlayerId);

	virtual void AsyncQueryAdminPlayers(unsigned requestId);
	virtual void AsyncQueryShadowMutedPlayers(unsigned requestId);
	virtual void AsyncBlockPlayer(unsigned requestId, unsigned replyId, DB_id playerId, int valid, int active);

	virtual void LogSessionStart(unsigned sessionNo, DB_id playerId, const std::string &nick, bool isGuest,
								 unsigned clientBuildId, unsigned clientPlatform, const std::string &country,
								 const std::string &ip);
	virtual void LogSessionEnd(unsigned sessionNo, unsigned gameId, const std::string &closeReason);

	virtual void UpdateLiveStats(unsigned playersOnline, unsigned tablesRunning, unsigned playersWaiting);
	virtual void LogLobbyChat(unsigned sessionNo, DB_id playerId, const std::string &playerName,
							  const std::string &message, bool shadowMuted);

	virtual void StorePendingPrivateMessage(unsigned long long messageId, DB_id recipientId, DB_id senderId, const std::string &text);
	virtual void DeletePendingPrivateMessages(DB_id recipientId, unsigned long long upToMessageId);
	virtual void DeleteExpiredPendingPrivateMessages();
	virtual void AsyncQueryPlayerIdByName(unsigned requestId, const std::string &playerName);

	bool IsConnected() const;

protected:
	typedef std::queue<boost::shared_ptr<AsyncDBQuery> > AsyncDBQueryQueue;

	// Main function of the thread.
	virtual void Main();

	bool HasPermanentError() const;
	bool HasDBConnection() const;
	void EstablishDBConnection();
	// Activity logging bookkeeping, both run inside the database thread.
	void OpenServerRun();
	void CloseServerRun();
	bool PrepareActivityStatements();
	bool IsActivityLoggingEnabled() const;
	void SetActivityLoggingEnabled(bool enabled);
	bool IsLiveStatsEnabled() const;
	void SetLiveStatsEnabled(bool enabled);
	bool PrepareShadowMuteStatement();
	bool PreparePendingPmStatements();
	bool PrepareLobbyChatStatement();
	bool IsLobbyChatLogEnabled() const;
	void SetLobbyChatLogEnabled(bool enabled);
	bool IsPendingPmEnabled() const;
	void SetPendingPmEnabled(bool enabled);
	bool IsShadowMuteEnabled() const;
	void SetShadowMuteEnabled(bool enabled);
	void HandleNextQuery();
	// Copy of server_messages.log, both run inside the database thread.
	void PrepareServerLog();
	// Writes the queued log lines, at most once per flush interval unless a
	// batch is full or force is set; force also writes every batch, not one.
	void FlushServerLog(bool force);

	// Queue handling. The queue itself is the only source of truth for
	// "is there work?" - there is deliberately no second counter which
	// could drift out of sync with it.
	void EnqueueQuery(const boost::shared_ptr<AsyncDBQuery> &query);
	void RequeueQuery(const boost::shared_ptr<AsyncDBQuery> &query);
	bool WaitForQuery(unsigned timeoutSec);
	size_t GetQueueSize() const;
	// Fail all pending queries, so that no caller waits for a reply forever.
	void DrainQueueWithError();

	void SetConnected(bool isConnected);
private:

	boost::shared_ptr<boost::asio::io_context> m_ioService;
	ServerDBCallback &m_callback;
	boost::shared_ptr<DBConnectionData> m_connData;
	mutable boost::mutex m_asyncQueueMutex;
	boost::condition_variable m_queueCondition;
	AsyncDBQueryQueue m_asyncQueue;
	size_t m_queueHighWater;
	unsigned m_reconnectDelayMs;
	DBIdManager m_dbIdManager;

	mutable boost::mutex m_activityLoggingMutex;
	// Optimistic on purpose: sessions may need logging before the first
	// database connection exists. Only a failing PREPARE turns it off.
	bool m_activityLogging{true};
	// Tracked separately from m_activityLogging: server_live_stats was added
	// later, and a database which only lacks that table must still log
	// sessions.
	bool m_liveStats{true};
	// Unlike the two above pessimistic: the shadow mute query must not be
	// queued before its statement exists, see AsyncQueryShadowMutedPlayers().
	bool m_shadowMute{false};
	// Pessimistic like the shadow mute, for the same reason.
	bool m_pendingPm{false};
	// Only touched by the database thread.
	bool m_pendingPmLoaded{false};
	// Pessimistic as well: lobby chat needs a logged in account, so nothing
	// is lost before the first connect prepared the statement.
	bool m_lobbyChatLog{false};
	// Only touched by the database thread: server_log exists and is written.
	bool m_serverLog{false};
	bool m_serverLogChecked{false};
	boost::posix_time::ptime m_lastServerLogFlush;
	// Last statement sent over the connection, for the idle keepalive.
	boost::posix_time::ptime m_lastDBActivity;

	mutable boost::mutex m_isConnectedMutex;
	bool m_isConnected;
	bool m_permanentError;
	bool m_previouslyConnected;
};

#endif
