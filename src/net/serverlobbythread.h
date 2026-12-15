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
/* Network server lobby thread. */

#ifndef _SERVERLOBBYTHREAD_H_
#define _SERVERLOBBYTHREAD_H_

#include <boost/asio.hpp>
#include <boost/asio/steady_timer.hpp>
#include <boost/enable_shared_from_this.hpp>
#include <boost/uuid/uuid_generators.hpp>
#include <chrono>
#include <deque>

#include <net/sessionmanager.h>
#include <net/netpacket.h>
#include <net/discordwebhook.h>
#include <db/serverdbcallback.h>
#include <gui/guiinterface.h>
#include <gamedata.h>

#define NET_LOBBY_THREAD_TERMINATE_TIMEOUT_MSEC		20000
#define NET_ADMIN_IRC_TERMINATE_TIMEOUT_MSEC		4000


class SenderHelper;
class InternalServerCallback;
class ServerGame;
class ServerBanManager;
class ConfigFile;
class AvatarManager;
class ChatCleanerManager;
class ServerDBInterface;
struct GameData;
class Game;
struct Gsasl;

class ServerLobbyThread : public Thread, public boost::enable_shared_from_this<ServerLobbyThread>
{
public:
	ServerLobbyThread(GuiInterface &gui, ServerMode mode, ConfigFile &serverConfig, AvatarManager &avatarManager,
					  boost::shared_ptr<boost::asio::io_context> ioService);
	virtual ~ServerLobbyThread();

	void Init(const std::string &logDir);
	virtual void SignalTermination();

	void AddConnection(boost::shared_ptr<SessionData> sessionData);
	void ReAddSession(boost::shared_ptr<SessionData> session, int reason, unsigned gameId);
	void MoveSessionToGame(boost::shared_ptr<ServerGame> game, boost::shared_ptr<SessionData> session, bool autoLeave, bool spectateOnly);
	void SessionError(boost::shared_ptr<SessionData> session, int errorCode);
	void CloseSession(boost::shared_ptr<SessionData> session);
	void ResubscribeLobbyMsg(boost::shared_ptr<SessionData> session);
	void NotifyPlayerJoinedLobby(const PlayerData &player);
	void NotifyPlayerLeftLobby(const PlayerData &player);
	void NotifyPlayerJoinedGame(unsigned gameId, unsigned playerId);
	void NotifyPlayerLeftGame(unsigned gameId, unsigned playerId);
	void NotifySpectatorJoinedGame(unsigned gameId, unsigned playerId);
	void NotifySpectatorLeftGame(unsigned gameId, unsigned playerId);
	void NotifyGameAdminChanged(unsigned gameId, unsigned newAdminPlayerId);
	void NotifyStartingGame(unsigned gameId);
	void NotifyReopeningGame(unsigned gameId);
	// Hands over the private messages held back while the player sat at a running table.
	void DeliverPendingPrivateMessages(boost::shared_ptr<SessionData> target);

	void DispatchPacket(boost::shared_ptr<SessionData> session, boost::shared_ptr<NetPacket> packet);
	void HandleGameRetrievePlayerInfo(boost::shared_ptr<SessionData> session, const PlayerInfoRequestMessage &playerInfoRequest);
	void HandleGameRetrieveAvatar(boost::shared_ptr<SessionData> session, const AvatarRequestMessage &retrieveAvatar);
	void HandleGameReportGame(boost::shared_ptr<SessionData> session, const ReportGameMessage &reportGame);
	void HandleChatRequest(boost::shared_ptr<SessionData> session, const ChatRequestMessage &chatRequest);
	void HandleAdminRemoveGame(boost::shared_ptr<SessionData> session, const AdminRemoveGameMessage &removeGame);
	void HandleAdminBanPlayer(boost::shared_ptr<SessionData> session, const AdminBanPlayerMessage &banPlayer);
	void HandleAdminGlobalNotice(boost::shared_ptr<SessionData> session, const AdminGlobalNoticeMessage &globalNotice);

	bool KickPlayerByName(const std::string &playerName);
	bool RemoveGameByPlayerName(const std::string &playerName);
	std::string GetPlayerIPAddress(const std::string &playerName) const;
	std::string GetPlayerNameFromId(unsigned playerId) const;
	void RemovePlayer(unsigned playerId, unsigned errorCode);
	void MutePlayerInGame(unsigned playerId);

	bool IsPlayerInLobby(unsigned playerId) const;
	bool IsPlayerInAnotherGame(unsigned playerId, unsigned currentGameId) const;

	void SendGlobalChat(const std::string &message);
	void SendGlobalMsgBox(const std::string &message);
	void SendChatBotMsg(const std::string &message);
	void SendChatBotMsg(unsigned gameId, const std::string &message);
	void ReconnectChatBot();

	void AddComputerPlayer(boost::shared_ptr<PlayerData> player);
	void RemoveComputerPlayer(boost::shared_ptr<PlayerData> player);

	bool SendToLobbyPlayer(unsigned playerId, boost::shared_ptr<NetPacket> packet);

	u_int32_t GetNextSessionId();
	u_int32_t GetNextUniquePlayerId();
	u_int32_t GetNextGameId();
	ServerCallback &GetCallback();

	AvatarManager &GetAvatarManager();
	ChatCleanerManager &GetChatCleaner();

	ServerStats GetStats() const;
	boost::posix_time::ptime GetStartTime() const;
	ServerMode GetServerMode() const;

	SenderHelper &GetSender();
	boost::asio::io_context &GetIOService();
	boost::shared_ptr<ServerDBInterface> GetDatabase();
	ServerBanManager &GetBanManager();

	SessionDataCallback &GetSessionDataCallback();

	// True for addresses which are allowed to announce the real client address
	// in a PROXY protocol v1 header or, on the websocket port, in an X-Real-IP
	// header, configured via "ServerProxyProtocolTrustedIPs" (the web client
	// proxy and the web server).
	bool IsProxyProtocolTrusted(const std::string &peerAddr) const;

protected:

	typedef std::deque<boost::shared_ptr<boost::asio::ip::tcp::socket> > ConnectQueue;
	typedef std::list<boost::shared_ptr<SessionData> > SessionList;
	typedef std::list<SessionId> SessionIdList;
	typedef std::map<SessionId, boost::timers::portable::microsec_timer> TimerSessionMap;
	typedef std::map<unsigned, boost::shared_ptr<ServerGame> > GameMap;
	// Brute force protection state per client address. A token bucket rather
	// than a plain "one init per interval" lock: several clients can share one
	// address (NAT, mobile carrier CGNAT, the web client proxy), and after a
	// network hiccup a whole table reconnects at once. A hard one-per-interval
	// lock turns both into a minutes-long lockout, while the sustained rate -
	// the part that actually matters against password guessing - is the same.
	struct LoginRateLimit {
		unsigned tokens;
		boost::timers::portable::microsec_timer lastRefill;
		// Whether the current lockout was already logged, so that a flood
		// produces one line per address instead of one per attempt.
		bool refusalLogged;
	};
	typedef std::map<std::string, LoginRateLimit> TimerClientAddressMap;
	struct GameCreateRateLimit {
		unsigned tokens;
		std::chrono::steady_clock::time_point lastRefill;
	};
	typedef std::map<std::string, GameCreateRateLimit> GameCreateRateLimitMap;
	// Failed password logins, per client address and per account. The login
	// rate limit above counts every init, so a client that paces itself just
	// below it can still guess thousands of passwords a day; this counts only
	// failures and blocks the password login for a while once there are too many.
	struct AuthFailureState {
		unsigned failures = 0;
		std::chrono::steady_clock::time_point windowStart;
		std::chrono::steady_clock::time_point blockedUntil;
	};
	typedef std::map<std::string, AuthFailureState> AuthFailureMap;
	typedef std::list<unsigned> RemoveGameList;

	// Main function of the thread.
	virtual void Main();
	void RegisterTimers();
	void CancelTimers();
	void InitAuthContext();
	void ClearAuthContext();
	void InitChatCleaner();

	void HandlePacket(boost::shared_ptr<SessionData> session, boost::shared_ptr<NetPacket> packet);
	void HandleNetPacketInit(boost::shared_ptr<SessionData> session, const InitMessage &initMessage);
	void HandleNetPacketAuthClientResponse(boost::shared_ptr<SessionData> session, const AuthClientResponseMessage &clientResponse);
	void HandleNetPacketAvatarHeader(boost::shared_ptr<SessionData> session, const AvatarHeaderMessage &avatarHeader);
	void HandleNetPacketUnknownAvatar(boost::shared_ptr<SessionData> session, const UnknownAvatarMessage &unknownAvatar);
	void HandleNetPacketAvatarFile(boost::shared_ptr<SessionData> session, const AvatarDataMessage &avatarData);
	void HandleNetPacketAvatarEnd(boost::shared_ptr<SessionData> session, const AvatarEndMessage &avatarEnd);
	void HandleNetPacketRetrievePlayerInfo(boost::shared_ptr<SessionData> session, const PlayerInfoRequestMessage &playerInfoRequest);
	void HandleNetPacketRetrieveAvatar(boost::shared_ptr<SessionData> session, const AvatarRequestMessage &retrieveAvatar);
	void HandleNetPacketCreateGame(boost::shared_ptr<SessionData> session, const JoinNewGameMessage &newGame);
	void HandleNetPacketJoinGame(boost::shared_ptr<SessionData> session, const JoinExistingGameMessage &joinGame);
	void HandleNetPacketRejoinGame(boost::shared_ptr<SessionData> session, const RejoinExistingGameMessage &rejoinGame);
	void HandleNetPacketChatRequest(boost::shared_ptr<SessionData> session, const ChatRequestMessage &chatRequest);
	void HandleNetPacketRejectGameInvitation(boost::shared_ptr<SessionData> session, const RejectGameInvitationMessage &reject);
	void HandleNetPacketReportGame(boost::shared_ptr<SessionData> session, const ReportGameMessage &report);
	void HandleNetPacketAdminRemoveGame(boost::shared_ptr<SessionData> session, const AdminRemoveGameMessage &removeGame);
	void HandleNetPacketAdminBanPlayer(boost::shared_ptr<SessionData> session, const AdminBanPlayerMessage &banPlayer);
	void HandleNetPacketAdminGlobalNotice(boost::shared_ptr<SessionData> session, const AdminGlobalNoticeMessage &globalNotice);
	// TODO would be better to use state pattern here.
	void AuthChallenge(boost::shared_ptr<SessionData> session, const std::string &secret);
	void CheckAvatarBlacklist(boost::shared_ptr<SessionData> session);
	void AvatarBlacklisted(unsigned playerId);
	void AvatarOK(unsigned playerId);
	void InitAfterLogin(boost::shared_ptr<SessionData> session);
	void EstablishSession(boost::shared_ptr<SessionData> session);
	void AuthenticatePlayer(boost::shared_ptr<SessionData> session);
	void UserValid(unsigned playerId, const DBPlayerData &dbPlayerData);
	void UserInvalid(unsigned playerId);
	void UserBlocked(unsigned playerId);

	void SendReportAvatarResult(unsigned byPlayerId, unsigned reportedPlayerId, bool success);
	void SendReportGameResult(unsigned byPlayerId, unsigned reportedGameId, bool success);
	void SendAdminBanPlayerResult(unsigned byPlayerId, unsigned reportedPlayerId, bool success);
	void RequestPlayerAvatar(boost::shared_ptr<SessionData> session);
	void TimerRemoveGame(const boost::system::error_code &ec);
	void TimerRemovePlayer(const boost::system::error_code &ec);
	void TimerUpdateClientLoginLock(const boost::system::error_code &ec);
	// Consumes one login token for the given address. Returns false if the
	// address is currently rate limited.
	bool AcquireLoginToken(const std::string &clientAddr);
	// Rate-limit game creation by account, or by address for guests and
	// no-auth servers. The state survives reconnecting with a new session.
	bool AcquireGameCreateToken(boost::shared_ptr<SessionData> session);
	// True for addresses excluded from brute force protection, configured via
	// "ServerBruteForceProtectionExempt" (e.g. a web client proxy, whose users
	// all share its address).
	bool IsLoginRateLimitExempt(const std::string &clientAddr) const;
	// Failed password protection (see AuthFailureState). IsPasswordLoginBlocked()
	// is asked before the database is; the Record functions are called with
	// the result of the database lookup. An empty account name means that the
	// account does not exist - that counts for the address only.
	bool IsPasswordLoginBlocked(const std::string &clientAddr, const std::string &accountName);
	void RecordPasswordLoginFailure(const std::string &clientAddr, const std::string &accountName);
	void RecordPasswordLoginSuccess(const std::string &accountName);
	void CleanupAuthFailures();
	void TimerCleanupAvatarCache(const boost::system::error_code &ec);
	void TimerRefreshShadowMute(const boost::system::error_code &ec);

	bool IsGameNameInUse(const std::string &gameName) const;
	boost::shared_ptr<ServerGame> InternalGetGameFromId(unsigned gameId);
	void InternalAddGame(boost::shared_ptr<ServerGame> game);
	void InternalRemoveGame(boost::shared_ptr<ServerGame> game);
	void InternalRemovePlayer(unsigned playerId, unsigned errorCode);
	void InternalMutePlayerInGame(unsigned playerId);
	void InternalResubscribeMsg(boost::shared_ptr<SessionData> session);

	void HandleReAddedSession(boost::shared_ptr<SessionData> session);

	// Private messages to a player at a running table or offline are held
	// back and delivered once the player is out of the running game, or at
	// the next login. They are kept by database id in memory and written
	// through to the database (docs/server_pending_pm_schema.sql).
	enum PendingPmResult { PendingPmQueued, PendingPmLimit, PendingPmUnavailable };
	PendingPmResult QueuePendingPrivateMessage(boost::shared_ptr<PlayerData> sender, DB_id targetDBId, const std::string &text);
	// To an offline player: the account id is looked up first. Returns false
	// if held back messages are not available.
	bool RequestOfflinePrivateMessage(boost::shared_ptr<SessionData> sender, const std::string &targetName, const std::string &text);
	void HandlePendingPrivateMessagesLoaded(const std::list<DBPendingPrivateMessage> &messages);
	void HandlePlayerIdByName(unsigned requestId, DB_id playerId);
	void SendPrivateChatLimitReject(boost::shared_ptr<SessionData> sender, const std::string &text, unsigned targetPlayerId, const std::string &targetName);
	void RemoveExpiredPendingPrivateMessages();
	boost::shared_ptr<SessionData> GetSessionByDBId(DB_id dbId) const;
	static bool IsOutsideRunningGame(boost::shared_ptr<SessionData> session);

	void SessionTimeoutWarning(boost::shared_ptr<SessionData> session, unsigned remainingSec);

	void CleanupSessionMap();

	void SendError(boost::shared_ptr<SessionData> s, int errorCode);
	void SendJoinGameFailed(boost::shared_ptr<SessionData> s, unsigned gameId, int reason);
	void SendPlayerList(boost::shared_ptr<SessionData> s);
	void SendGameList(boost::shared_ptr<SessionData> s);
	void UpdateStatisticsNumberOfPlayers();
	void UpdateLiveStats();
	// Hidden service accounts (bbcbot, admin-bot) currently online, so that
	// they can be left out of the player counts.
	void CountHiddenLobbyAccounts(unsigned &inLobby, unsigned &inGame) const;
	void BroadcastStatisticsUpdate(const ServerStats &stats);

	void ReadStatisticsFile();
	void TimerSaveStatisticsFile(const boost::system::error_code &ec);

	InternalServerCallback &GetSenderCallback();
	GuiInterface &GetGui();

	unsigned GetPlayerId(const std::string &name) const;

	static boost::shared_ptr<NetPacket> CreateNetPacketPlayerListNew(unsigned playerId);
	static boost::shared_ptr<NetPacket> CreateNetPacketPlayerInfoReply(unsigned playerId, boost::shared_ptr<PlayerData> player);
	static boost::shared_ptr<NetPacket> CreateNetPacketPlayerListLeft(unsigned playerId);
	static boost::shared_ptr<NetPacket> CreateNetPacketGameListNew(const ServerGame &game);
	static boost::shared_ptr<NetPacket> CreateNetPacketGameListUpdate(unsigned gameId, GameMode mode);

	u_int32_t GetRejoinGameIdForPlayer(const std::string &playerName, const std::string &guid, unsigned &outPlayerUniqueId);
	void LogMissingRejoinOffer(boost::shared_ptr<SessionData> session);

private:

	boost::shared_ptr<boost::asio::io_context> m_ioService;

	boost::shared_ptr<InternalServerCallback> m_internalServerCallback;
	boost::shared_ptr<SenderHelper> m_sender;

	SessionManager m_sessionManager;
	SessionManager m_gameSessionManager;

	Gsasl *m_authContext;

	TimerClientAddressMap m_timerClientAddressMap;
	GameCreateRateLimitMap m_gameCreateRateLimitMap;
	AuthFailureMap m_authFailuresByAddress;
	AuthFailureMap m_authFailuresByAccount;
	mutable boost::mutex m_clientRateLimitMutex;

	RemoveGameList m_removeGameList;
	mutable boost::mutex m_removeGameListMutex;

	PlayerDataMap m_computerPlayers;
	mutable boost::mutex m_computerPlayersMutex;

	GameMap m_gameMap;

	struct PendingPrivateMessage {
		unsigned long long id;
		boost::shared_ptr<PlayerData> sender;
		std::string text;
		std::chrono::steady_clock::time_point queuedAt;
	};
	// Key is the database id of the receiving player.
	typedef std::map<DB_id, std::deque<PendingPrivateMessage> > PendingPrivateMessageMap;
	PendingPrivateMessageMap m_pendingPrivateMessages;
	// Off until the stored messages are loaded - without the table for good.
	bool m_pendingPmLoaded;
	// The server assigns the ids, see ServerDBInterface::StorePendingPrivateMessage.
	unsigned long long m_nextPendingPmId;
	struct PendingPmNameLookup {
		boost::weak_ptr<SessionData> sender;
		std::string targetName;
		std::string text;
	};
	std::map<unsigned, PendingPmNameLookup> m_pendingPmLookups;
	unsigned m_curPendingPmLookupId;

	GuiInterface &m_gui;
	AvatarManager &m_avatarManager;

	const ServerMode m_mode;
	std::string m_statisticsFileName;
	ConfigFile &m_serverConfig;
	u_int32_t m_curGameId;

	u_int32_t m_curUniquePlayerId;
	u_int32_t m_curSessionId;
	mutable boost::mutex m_curUniquePlayerIdMutex;

	ServerStats m_statData;
	bool m_statDataChanged;
	mutable boost::mutex m_statMutex;

	boost::shared_ptr<ServerBanManager> m_banManager;
	boost::shared_ptr<ChatCleanerManager> m_chatCleanerManager;
	boost::shared_ptr<DiscordWebhookSender> m_discordWebhook;
	// Lobby chat goes to lobby_chat_log (ServerLobbyChatLogDb).
	bool m_lobbyChatLogDb{false};
	boost::shared_ptr<ServerDBInterface> m_database;

	boost::asio::steady_timer m_removeGameTimer;
	boost::asio::steady_timer m_saveStatisticsTimer;
	boost::asio::steady_timer m_loginLockTimer;
	boost::asio::steady_timer m_avatarCleanupTimer;
	boost::asio::steady_timer m_shadowMuteTimer;

	boost::uuids::random_generator m_sessionIdGenerator;

	const boost::posix_time::ptime m_startTime;

	friend class InternalServerCallback;
};

#endif
