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

#include <net/serverlobbythread.h>
#include <net/servergame.h>
#include <net/servergamestate.h>
#include <net/serverbanmanager.h>
#include <net/serverexception.h>
#include <net/receivebuffer.h>
#include <net/senderhelper.h>
#include <net/socket_msg.h>
#include <net/chatcleanermanager.h>
#include <net/net_helper.h>
#include <db/serverdbinterface.h>
#ifdef POKERTH_OFFICIAL_SERVER
#include <dbofficial/serverdbfactoryinternal.h>
#else
#include <db/serverdbfactorygeneric.h>
#endif
#include <core/avatarmanager.h>
#include <core/loghelper.h>
#include <core/openssl_wrapper.h>
#include <configfile.h>
#include <playerinterface.h>

#include <fstream>
#include <sstream>
#include <algorithm>
#include <cctype>
#include <boost/lambda/lambda.hpp>
#include <boost/filesystem.hpp>
#include <boost/bind/bind.hpp>
#include <boost/foreach.hpp>
#include <boost/uuid/uuid.hpp>
#include <boost/algorithm/string.hpp>
#include <boost/lexical_cast.hpp>
#include <ctime>
#include <string>

#define SERVER_MAX_NUM_LOBBY_SESSIONS				1536		// Maximum number of idle users in lobby.
#define SERVER_MAX_NUM_TOTAL_SESSIONS				2000	// Total maximum of sessions, fitting a 2048 handle limit
#define SERVER_MAX_NUM_OPEN_GAMES					SERVER_MAX_NUM_TOTAL_SESSIONS

#define SERVER_SAVE_STATISTICS_INTERVAL_SEC			45		// heartbeat interval (s): keeps NAT alive, feeds client connection monitor
#define SERVER_CHECK_SESSION_TIMEOUTS_INTERVAL_MSEC	500
#define SERVER_REMOVE_GAME_INTERVAL_MSEC			500
#define SERVER_REMOVE_PLAYER_INTERVAL_MSEC			100
#define SERVER_UPDATE_LOGIN_LOCK_INTERVAL_MSEC		1000
#define SERVER_PROCESS_SEND_INTERVAL_MSEC			10
#define SERVER_AVATAR_CACHE_CLEANUP_INTERVAL_SEC		86400
#define SERVER_SHADOW_MUTE_REFRESH_INTERVAL_SEC		10		// how long a new or lifted shadow mute may take to apply
#define SERVER_MAX_PENDING_PM_PER_SENDER			2		// held back private messages from one sender to one player
#define SERVER_MAX_PENDING_PM_PER_TARGET			20		// held back private messages to one player, all senders together
#define SERVER_MAX_PENDING_PM_FROM_SENDER			20		// held back private messages of one sender, all players together
#define SERVER_PENDING_PM_MAX_AGE_SEC				(30 * 86400)	// held back private messages are dropped after this

#define SERVER_INIT_LOGIN_CLIENT_LOCK_SEC			NetHelper::GetLoginLockSec()
#define SERVER_INIT_LOGIN_CLIENT_BURST				5		// inits one address may send back to back before the rate limit applies
// Failed password logins (see ServerLobbyThread::AuthFailureState).
#define SERVER_AUTH_FAIL_WINDOW_SEC					3600	// failures are counted within this time
#define SERVER_AUTH_FAIL_ADDRESS_LIMIT				5		// failures from one address before it is blocked
#define SERVER_AUTH_FAIL_ADDRESS_BLOCK_SEC			3600
#define SERVER_AUTH_FAIL_ACCOUNT_LIMIT				10		// failures for one account, all addresses together
#define SERVER_AUTH_FAIL_ACCOUNT_BLOCK_SEC			900
#define SERVER_GAME_CREATE_REFILL_SEC				5
#define SERVER_GAME_CREATE_BURST					3

#define SERVER_INIT_SESSION_TIMEOUT_SEC				60
#define SERVER_TIMEOUT_WARNING_REMAINING_SEC		60
#define SERVER_SESSION_ACTIVITY_TIMEOUT_SEC			1200	// 20 min, MUST be > SERVER_TIMEOUT_WARNING_REMAINING_SEC
#define SERVER_INGAME_ACTIVITY_TIMEOUT_SEC			1260	// 21 min (warning at 20 min) - only real UI activity resets
#define SERVER_SESSION_FORCED_TIMEOUT_SEC			604800	// 7 days - reset on every client activity

#define SERVER_ADDRESS_LOCALHOST_STR_V4				"127.0.0.1"
#define SERVER_ADDRESS_LOCALHOST_STR_V4V6			"::ffff:127.0.0.1"
#define SERVER_ADDRESS_LOCALHOST_STR				"::1"

#define SERVER_STATISTICS_FILE_NAME					"server_statistics.log"
#define SERVER_STATISTICS_STR_TOTAL_PLAYERS			"TotalNumPlayersLoggedIn"
#define SERVER_STATISTICS_STR_TOTAL_GAMES			"TotalNumGamesCreated"
#define SERVER_STATISTICS_STR_MAX_GAMES				"MaxGamesOpen"
#define SERVER_STATISTICS_STR_MAX_PLAYERS			"MaxPlayersLoggedIn"
#define SERVER_STATISTICS_STR_CUR_GAMES				"CurGamesOpen"
#define SERVER_STATISTICS_STR_CUR_PLAYERS			"CurPlayersLoggedIn"

using namespace std;
using boost::asio::ip::tcp;

#ifdef BOOST_ASIO_HAS_STD_CHRONO
using namespace std::chrono;
#else
using namespace boost::chrono;
#endif

// Helper function: checks whether a user name belongs to the test/dev accounts
static bool IsTestOrDevAccount(const std::string &username)
{
	// test* Bots (test1, test2, ..., test100)
	if (username.length() >= 4 && username.substr(0, 4) == "test") {
		return true;
	}
	// Developer accounts for tests
	if (username == "sp0ck" || username == "q4z1" || username == "boehmi") {
		return true;
	}
	return false;
}

// Service accounts which never appear in the lobby player list. They are
// online like everybody else (PMs by name, admin functions), only the
// other players do not see them. Names are matched exactly, like the login.
static const char *const HIDDEN_LOBBY_ACCOUNTS[] = { "bbcbot", "admin-bot" };

static bool IsHiddenLobbyAccount(const std::string &username)
{
	for (const char *hidden : HIDDEN_LOBBY_ACCOUNTS) {
		if (username == hidden)
			return true;
	}
	return false;
}

// Helper function: client type from the high byte of the buildId as plain text.
// Single token without spaces, so that log analysis can grep for it.
static const char *GetClientTypeName(unsigned clientType)
{
	switch (clientType) {
	case CLIENT_TYPE_QT_WIDGET:
		return "QtWidget";
	case CLIENT_TYPE_QML:
		return "QML";
	case CLIENT_TYPE_WEB:
		return "Web";
	default:
		return "unknown";
	}
}

// Helper function: reported platform as plain text. A token without spaces as
// well, for the same reason as with the client type.
static const char *GetClientPlatformName(unsigned platform)
{
	switch (platform) {
	case InitMessage::platformWindows:
		return "Windows";
	case InitMessage::platformLinux:
		return "Linux";
	case InitMessage::platformMac:
		return "Mac";
	case InitMessage::platformAndroid:
		return "Android";
	case InitMessage::platformIos:
		return "iOS";
	default:
		return "unknown";
	}
}

// Helper function: buildId and platform as "<type>/<platform> <major>.<minor>.<revision>"
// for the logs. Clients before 2.1.9 report no platform, their lines stay
// at the plain "<type> <version>".
static std::string FormatClientBuildId(unsigned buildId, unsigned platform)
{
	std::ostringstream stream;
	stream << GetClientTypeName(BUILD_ID_GET_TYPE(buildId));
	if (platform != InitMessage::platformUnknown) {
		stream << '/' << GetClientPlatformName(platform);
	}
	stream << ' ' << BUILD_ID_GET_MAJOR(buildId)
		   << '.' << BUILD_ID_GET_MINOR(buildId)
		   << '.' << BUILD_ID_GET_REVISION(buildId);
	return stream.str();
}

class InternalServerCallback : public SessionDataCallback, public ChatCleanerCallback, public ServerDBCallback
{
public:
	InternalServerCallback(ServerLobbyThread &server) : m_server(server) {}
	virtual ~InternalServerCallback() {}

	virtual void CloseSession(boost::shared_ptr<SessionData> session)
	{
		m_server.CloseSession(session);
	}

	virtual void SessionError(boost::shared_ptr<SessionData> session, int errorCode)
	{
		m_server.SessionError(session, errorCode);
	}

	virtual void SessionTimeoutWarning(boost::shared_ptr<SessionData> session, unsigned remainingSec)
	{
		m_server.SessionTimeoutWarning(session, remainingSec);
	}

	virtual void HandlePacket(boost::shared_ptr<SessionData> session, boost::shared_ptr<NetPacket> packet)
	{
		m_server.DispatchPacket(session, packet);
	}

	virtual void SignalChatBotMessage(const string &msg)
	{
		m_server.SendChatBotMsg(msg);
	}

	virtual void SignalChatBotMessage(unsigned gameId, const std::string &msg)
	{
		m_server.SendChatBotMsg(gameId, msg);
	}

	virtual void SignalKickPlayer(unsigned playerId)
	{
		LOG_MSG("Chat cleaner kicks player \"" << m_server.GetPlayerNameFromId(playerId) << "\" (id:" << playerId << ").");
		m_server.RemovePlayer(playerId, ERR_NET_PLAYER_KICKED);
	}

	virtual void SignalBanPlayer(unsigned playerId)
	{
		string playerName(m_server.GetPlayerNameFromId(playerId));
		if (!playerName.empty()) {
			LOG_MSG("Chat cleaner bans player \"" << playerName << "\" (id:" << playerId << ").");
			m_server.GetBanManager().BanPlayerName(playerName, 1);
			m_server.RemovePlayer(playerId, ERR_NET_PLAYER_KICKED);
		}
	}

	virtual void SignalMutePlayer(unsigned playerId)
	{
		m_server.MutePlayerInGame(playerId);
	}

	virtual void ConnectSuccess()
	{
		LOG_MSG("Successfully connected to database.");
	}

	virtual void ConnectFailed(string error)
	{
		LOG_ERROR("DB connect error: " << error);
	}

	virtual void QueryError(string error)
	{
		LOG_ERROR("DB query error: " << error);
	}

	virtual void PlayerLoginSuccess(unsigned requestId, boost::shared_ptr<DBPlayerData> dbPlayerData)
	{
		m_server.UserValid(requestId, *dbPlayerData);
	}

	virtual void PlayerLoginFailed(unsigned requestId)
	{
		m_server.UserInvalid(requestId);
	}

	virtual void PlayerLoginBlocked(unsigned requestId)
	{
		m_server.UserBlocked(requestId);
	}

	virtual void AvatarIsBlacklisted(unsigned requestId)
	{
		m_server.AvatarBlacklisted(requestId);
	}

	virtual void AvatarIsOK(unsigned requestId)
	{
		m_server.AvatarOK(requestId);
	}

	virtual void CreateGameSuccess(unsigned /*requestId*/)
	{
		// Nothing to do.
	}

	virtual void CreateGameFailed(unsigned requestId)
	{
		// TODO maybe handle request id.
		LOG_ERROR("DB create game failed for request " << requestId);
	}

	virtual void ReportAvatarSuccess(unsigned requestId, unsigned replyId)
	{
		m_server.SendReportAvatarResult(requestId, replyId, true);
	}

	virtual void ReportAvatarFailed(unsigned requestId, unsigned replyId)
	{
		m_server.SendReportAvatarResult(requestId, replyId, false);
	}

	virtual void ReportGameSuccess(unsigned requestId, unsigned replyId)
	{
		m_server.SendReportGameResult(requestId, replyId, true);
	}

	virtual void ReportGameFailed(unsigned requestId, unsigned replyId)
	{
		m_server.SendReportGameResult(requestId, replyId, false);
	}

	virtual void PlayerAdminList(unsigned /*requestId*/, std::list<DB_id> adminList)
	{
		m_server.GetBanManager().SetAdminPlayerIds(adminList);
	}

	virtual void ShadowMutedPlayerList(unsigned /*requestId*/, std::list<DB_id> mutedList)
	{
		m_server.GetBanManager().SetShadowMutedPlayerIds(mutedList);
	}

	virtual void BlockPlayerSuccess(unsigned requestId, unsigned replyId)
	{
		m_server.SendAdminBanPlayerResult(requestId, replyId, true);
	}

	virtual void BlockPlayerFailed(unsigned requestId, unsigned replyId)
	{
		m_server.SendAdminBanPlayerResult(requestId, replyId, false);
	}

	virtual void PendingPrivateMessagesLoaded(std::list<DBPendingPrivateMessage> messages)
	{
		m_server.HandlePendingPrivateMessagesLoaded(messages);
	}

	virtual void PlayerIdByName(unsigned requestId, DB_id playerId, std::string /*playerName*/)
	{
		m_server.HandlePlayerIdByName(requestId, playerId);
	}

private:
	ServerLobbyThread &m_server;
};


ServerLobbyThread::ServerLobbyThread(GuiInterface &gui, ServerMode mode, ConfigFile &serverConfig,
									 AvatarManager &avatarManager, boost::shared_ptr<boost::asio::io_context> ioService)
	: m_ioService(ioService), m_authContext(NULL), m_gui(gui), m_avatarManager(avatarManager),
	  m_mode(mode), m_serverConfig(serverConfig), m_curGameId(0), m_curUniquePlayerId(0), m_curSessionId(INVALID_SESSION + 1),
	  m_pendingPmLoaded(false), m_nextPendingPmId(1), m_curPendingPmLookupId(0),
	  m_statDataChanged(false), m_removeGameTimer(*ioService),
	  m_saveStatisticsTimer(*ioService), m_loginLockTimer(*ioService),
	  m_avatarCleanupTimer(*ioService), m_shadowMuteTimer(*ioService),
	  m_startTime(boost::posix_time::second_clock::local_time())
{
	m_internalServerCallback.reset(new InternalServerCallback(*this));
	m_sender.reset(new SenderHelper(m_ioService));
	m_banManager.reset(new ServerBanManager(m_ioService));
	m_chatCleanerManager.reset(new ChatCleanerManager(*m_internalServerCallback, m_ioService));

	std::string discordUrl = m_serverConfig.readConfigString("DiscordChatWebhookUrl");
	m_discordWebhook.reset(new DiscordWebhookSender(discordUrl));
	if (m_discordWebhook->IsEnabled()) {
		LOG_MSG("Discord chat webhook enabled.");
	}
	// Lobby chat log for moderation in the database. Dedicated servers only -
	// clients host LAN games and have no database anyway.
	m_lobbyChatLogDb = mode != SERVER_MODE_LAN && m_serverConfig.readConfigInt("ServerLobbyChatLogDb") != 0;
	if (m_lobbyChatLogDb) {
		LOG_MSG("Lobby chat log to the database enabled.");
	}
	DBFactory dbFactory;
	m_database = dbFactory.CreateServerDBObject(*m_internalServerCallback, m_ioService);
}

ServerLobbyThread::~ServerLobbyThread()
{
}

void
ServerLobbyThread::Init(const string &logDir)
{
	// Read previous server statistics.
	if (!logDir.empty()) {
		boost::filesystem::path logPath(logDir);
		if (!logDir.empty()) {
			logPath /= SERVER_STATISTICS_FILE_NAME;
			m_statisticsFileName = logPath.string();
			ReadStatisticsFile();
		}
	}
	m_database->Init(
		m_serverConfig.readConfigString("DBServerAddress"),
		m_serverConfig.readConfigString("DBServerUser"),
		m_serverConfig.readConfigString("DBServerPassword"),
		m_serverConfig.readConfigString("DBServerDatabaseName"),
		m_serverConfig.readConfigString("DBServerEncryptionKey"));
	m_database->AsyncQueryAdminPlayers(0);

	GetBanManager().InitGameNameBadWordList(m_serverConfig.readConfigStringList("GameNameBadWordList"));
}

void
ServerLobbyThread::SignalTermination()
{
	Thread::SignalTermination();
	m_ioService->stop();
}

void
ServerLobbyThread::AddConnection(boost::shared_ptr<SessionData> sessionData)
{
	// Create a new session.
	m_sessionManager.AddSession(sessionData);

	LOG_VERBOSE(sessionData->GetRemoteIPAddressFromSocket() << " Accepted connection - session #" << sessionData->GetId() << ".");

	sessionData->StartTimerInitTimeout(SERVER_INIT_SESSION_TIMEOUT_SEC);
	sessionData->StartTimerGlobalTimeout(SERVER_SESSION_FORCED_TIMEOUT_SEC);
	sessionData->StartTimerActivityTimeout(SERVER_SESSION_ACTIVITY_TIMEOUT_SEC, SERVER_TIMEOUT_WARNING_REMAINING_SEC);

	unsigned numLobbySessions = m_sessionManager.GetRawSessionCount();
	unsigned numGameSessions = m_gameSessionManager.GetRawSessionCount();
	if (numLobbySessions <= SERVER_MAX_NUM_LOBBY_SESSIONS
			&& numLobbySessions + numGameSessions <= SERVER_MAX_NUM_TOTAL_SESSIONS) {
		string ipAddress = sessionData->GetRemoteIPAddressFromSocket();
		if (!ipAddress.empty()) {
			sessionData->SetClientAddr(ipAddress);

			boost::shared_ptr<NetPacket> packet(new NetPacket);
			packet->GetMsg()->set_messagetype(PokerTHMessage::Type_AnnounceMessage);
			AnnounceMessage *netAnnounce = packet->GetMsg()->mutable_announcemessage();
			netAnnounce->mutable_protocolversion()->set_majorversion(NET_VERSION_MAJOR);
			netAnnounce->mutable_protocolversion()->set_minorversion(NET_VERSION_MINOR);
			netAnnounce->mutable_latestgameversion()->set_majorversion(POKERTH_VERSION_MAJOR);
			netAnnounce->mutable_latestgameversion()->set_minorversion(POKERTH_VERSION_MINOR);
			netAnnounce->set_latestbetarevision(POKERTH_BETA_REVISION);
			switch (GetServerMode()) {
			case SERVER_MODE_LAN:
				netAnnounce->set_servertype(AnnounceMessage::serverTypeLAN);
				break;
			case SERVER_MODE_INTERNET_NOAUTH:
				netAnnounce->set_servertype(AnnounceMessage::serverTypeInternetNoAuth);
				break;
			case SERVER_MODE_INTERNET_AUTH:
				netAnnounce->set_servertype(AnnounceMessage::serverTypeInternetAuth);
				break;
			}
			{
				boost::mutex::scoped_lock lock(m_statMutex);
				netAnnounce->set_numplayersonserver(m_statData.numberOfPlayersOnServer);
			}
			GetSender().Send(sessionData, packet);
			sessionData->GetReceiveBuffer().StartAsyncRead(sessionData);
		} else {
			// We do not accept sessions if we cannot
			// retrieve the client address.
			SessionError(sessionData, ERR_NET_INVALID_SESSION);
		}
	} else {
		// Server is full.
		// Gracefully close this session.
		SessionError(sessionData, ERR_NET_SERVER_FULL);
	}
}

void
ServerLobbyThread::ReAddSession(boost::shared_ptr<SessionData> session, int reason, unsigned gameId)
{
	if (session && session->GetPlayerData()) {
		boost::shared_ptr<NetPacket> packet(new NetPacket);
		packet->GetMsg()->set_messagetype(PokerTHMessage::Type_RemovedFromGameMessage);
		RemovedFromGameMessage *removed = packet->GetMsg()->mutable_removedfromgamemessage();
		removed->set_gameid(gameId);

		switch (reason) {
		case NTF_NET_REMOVED_GAME_FULL :
			removed->set_removedfromgamereason(RemovedFromGameMessage::gameIsFull);
			break;
		case NTF_NET_REMOVED_ALREADY_RUNNING :
			removed->set_removedfromgamereason(RemovedFromGameMessage::gameIsRunning);
			break;
		case NTF_NET_REMOVED_KICKED :
			removed->set_removedfromgamereason(RemovedFromGameMessage::kickedFromGame);
			break;
		case NTF_NET_REMOVED_TIMEOUT :
			removed->set_removedfromgamereason(RemovedFromGameMessage::gameTimeout);
			break;
		case NTF_NET_REMOVED_START_FAILED :
			removed->set_removedfromgamereason(RemovedFromGameMessage::removedStartFailed);
			break;
		case NTF_NET_REMOVED_GAME_CLOSED :
			removed->set_removedfromgamereason(RemovedFromGameMessage::gameClosed);
			break;
		default :
			removed->set_removedfromgamereason(RemovedFromGameMessage::removedOnRequest);
			break;
		}
		GetSender().Send(session, packet);

		HandleReAddedSession(session);
	}
}

void
ServerLobbyThread::MoveSessionToGame(boost::shared_ptr<ServerGame> game, boost::shared_ptr<SessionData> session, bool autoLeave, bool spectateOnly)
{
	// Remove session from the lobby.
	m_sessionManager.RemoveSession(session->GetId());
	// Session is now in game state.
	session->SetState(spectateOnly ? SessionData::Spectating : SessionData::Game);
	// Store it in the list of game sessions.
	m_gameSessionManager.AddSession(session);
	// Set the game id of the session.
	session->SetGame(game);
	// Switch to a shorter activity timeout for in-game AFK detection.
	// Only real user activity (chat, votes, ResetTimeout) resets this timer;
	// auto-check/fold/call do NOT (MyActionRequestMessage excluded from
	// IsClientActivity).
	session->StartTimerActivityTimeout(SERVER_INGAME_ACTIVITY_TIMEOUT_SEC, SERVER_TIMEOUT_WARNING_REMAINING_SEC);
	// Add session to the game.
	game->AddSession(session, spectateOnly);
	// Optionally enable auto leave after game finish.
	if (autoLeave)
		game->SetPlayerAutoLeaveOnFinish(session->GetPlayerData()->GetUniqueId());
}

void
ServerLobbyThread::CloseSession(boost::shared_ptr<SessionData> session)
{
	if (session && session->GetState() != SessionData::Closed) { // Make this call reentrant.
		try {
			{
				std::string playerName = "(unknown)";
				std::string gameInfo;
				if (session->GetPlayerData() && !session->GetPlayerData()->GetName().empty()) {
					playerName = session->GetPlayerData()->GetName();
				}
				boost::shared_ptr<ServerGame> g = session->GetGame();
				if (g) {
					gameInfo = " game=" + boost::lexical_cast<std::string>(g->GetId());
				}
				LOG_MSG("Closing session #" << session->GetId() << " player=\"" << playerName << "\" ip=" << session->GetClientAddr() << gameInfo << ".");
			}

			// Save the session state FIRST before any other operation
			SessionData::State oldState = session->GetState();
			session->SetState(SessionData::Closed);

			// Complete the activity row, but only for sessions that have one:
			// LogSessionStart() runs when a session reaches the lobby, so
			// anything closing before that never opened a row.
			if (oldState & (SessionData::Established | SessionData::Game
							| SessionData::Spectating | SessionData::SpectatorWaiting)) {
				boost::shared_ptr<ServerGame> lastGame = session->GetGame();
				m_database->LogSessionEnd(
					session->GetId(),
					lastGame ? lastGame->GetId() : 0,
					session->GetCloseReason());
			}

			// Cancel all timers FIRST to prevent timer callbacks from accessing closing session
			try {
				session->CancelTimers();
			} catch (const std::exception& e) {
				LOG_ERROR("Exception cancelling timers for session #" << session->GetId() << ": " << e.what());
			}

			try {
				boost::shared_ptr<ServerGame> tmpGame = session->GetGame();
				if (tmpGame) {
					// Pass the state from before the close: a spectator must be
					// announced with GameSpectatorLeftMessage, not GamePlayerLeftMessage.
					tmpGame->RemoveSession(session, NTF_NET_INTERNAL, oldState);
				}
				session->SetGame(boost::shared_ptr<ServerGame>());
			} catch (const std::exception& e) {
				LOG_ERROR("Exception removing session #" << session->GetId() << " from game: " << e.what());
			}

			try {
				m_sessionManager.RemoveSession(session->GetId());
				m_gameSessionManager.RemoveSession(session->GetId());
			} catch (const std::exception& e) {
				LOG_ERROR("Exception removing session #" << session->GetId() << " from managers: " << e.what());
			}

			try {
				if (session->GetPlayerData()) {
					NotifyPlayerLeftLobby(*session->GetPlayerData());
				}
			} catch (const std::exception& e) {
				LOG_ERROR("Exception notifying player left for session #" << session->GetId() << ": " << e.what());
			}

			// Update stats (if needed).
			try {
				UpdateStatisticsNumberOfPlayers();
			} catch (...) {}

			// Close sockets - wrap in try-catch to prevent exceptions from propagating
			try {
				// Shutdown and close sockets
				if (session->IsSsl()) {
					auto sslStream = session->GetSslStream();
					if (sslStream) {
						boost::system::error_code ec;
						sslStream->lowest_layer().cancel(ec);  // Cancel pending async ops
						sslStream->lowest_layer().shutdown(boost::asio::ip::tcp::socket::shutdown_both, ec);
						sslStream->lowest_layer().close(ec);
					}
				} else {
					boost::shared_ptr<boost::asio::ip::tcp::socket> sock = session->GetAsioSocket();
					if (sock) {
						boost::system::error_code ec;
						sock->cancel(ec);  // Cancel pending async ops
						sock->shutdown(boost::asio::ip::tcp::socket::shutdown_both, ec);
						sock->close(ec);
					}
				}
			} catch (const std::exception& e) {
				LOG_ERROR("Exception closing socket for session #" << session->GetId() << ": " << e.what());
			} catch (...) {
				LOG_ERROR("Unknown exception closing socket for session #" << session->GetId());
			}

			// Note: We no longer use CloseSocketHandle() recursively or SetCloseAfterSend
			// since we already closed the socket above
		} catch (const std::exception& e) {
			LOG_ERROR("Exception in CloseSession for session #" << session->GetId() << ": " << e.what());
		} catch (...) {
			LOG_ERROR("Unknown exception in CloseSession");
		}
	}
}

void
ServerLobbyThread::ResubscribeLobbyMsg(boost::shared_ptr<SessionData> session)
{
	InternalResubscribeMsg(session);
}

void
ServerLobbyThread::NotifyPlayerJoinedLobby(const PlayerData &player)
{
	if (IsHiddenLobbyAccount(player.GetName()))
		return;
	boost::shared_ptr<NetPacket> notify = CreateNetPacketPlayerListNew(player.GetUniqueId());
	m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), notify, SessionData::Established);
	m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), notify, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::NotifyPlayerLeftLobby(const PlayerData &player)
{
	if (IsHiddenLobbyAccount(player.GetName()))
		return;
	boost::shared_ptr<NetPacket> notify = CreateNetPacketPlayerListLeft(player.GetUniqueId());
	m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), notify, SessionData::Established);
	m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), notify, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::NotifyPlayerJoinedGame(unsigned gameId, unsigned playerId)
{
	// Send notification to players in lobby.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_GameListPlayerJoinedMessage);
	GameListPlayerJoinedMessage *netListMsg = packet->GetMsg()->mutable_gamelistplayerjoinedmessage();
	netListMsg->set_gameid(gameId);
	netListMsg->set_playerid(playerId);

	m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Established);
	m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::NotifyPlayerLeftGame(unsigned gameId, unsigned playerId)
{
	// Send notification to players in lobby.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_GameListPlayerLeftMessage);
	GameListPlayerLeftMessage *netListMsg = packet->GetMsg()->mutable_gamelistplayerleftmessage();
	netListMsg->set_gameid(gameId);
	netListMsg->set_playerid(playerId);

	m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Established);
	m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::NotifySpectatorJoinedGame(unsigned gameId, unsigned playerId)
{
	// Send notification to players in lobby.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_GameListSpectatorJoinedMessage);
	GameListSpectatorJoinedMessage *netListMsg = packet->GetMsg()->mutable_gamelistspectatorjoinedmessage();
	netListMsg->set_gameid(gameId);
	netListMsg->set_playerid(playerId);

	m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Established);
	m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::NotifySpectatorLeftGame(unsigned gameId, unsigned playerId)
{
	// Send notification to players in lobby.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_GameListSpectatorLeftMessage);
	GameListSpectatorLeftMessage *netListMsg = packet->GetMsg()->mutable_gamelistspectatorleftmessage();
	netListMsg->set_gameid(gameId);
	netListMsg->set_playerid(playerId);

	m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Established);
	m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::NotifyGameAdminChanged(unsigned gameId, unsigned newAdminPlayerId)
{
	// Send notification to players in lobby.
	// Send notification to players in lobby.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_GameListAdminChangedMessage);
	GameListAdminChangedMessage *netListMsg = packet->GetMsg()->mutable_gamelistadminchangedmessage();
	netListMsg->set_gameid(gameId);
	netListMsg->set_newadminplayerid(newAdminPlayerId);

	m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Established);
	m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::NotifyStartingGame(unsigned gameId)
{
	boost::shared_ptr<NetPacket> packet = CreateNetPacketGameListUpdate(gameId, GAME_MODE_STARTED);
	m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Established);
	m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::NotifyReopeningGame(unsigned gameId)
{
	boost::shared_ptr<NetPacket> packet = CreateNetPacketGameListUpdate(gameId, GAME_MODE_CREATED);
	m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Established);
	m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::HandleGameRetrievePlayerInfo(boost::shared_ptr<SessionData> session, const PlayerInfoRequestMessage &playerInfoRequest)
{
	// Someone within a game requested player info.
	HandleNetPacketRetrievePlayerInfo(session, playerInfoRequest);
}

void
ServerLobbyThread::HandleGameRetrieveAvatar(boost::shared_ptr<SessionData> session, const AvatarRequestMessage &retrieveAvatar)
{
	// Someone within a game requested an avatar.
	HandleNetPacketRetrieveAvatar(session, retrieveAvatar);
}

void
ServerLobbyThread::HandleGameReportGame(boost::shared_ptr<SessionData> session, const ReportGameMessage &reportGame)
{
	// Someone within a game reportet a game name.
	HandleNetPacketReportGame(session, reportGame);
}

void
ServerLobbyThread::HandleChatRequest(boost::shared_ptr<SessionData> session, const ChatRequestMessage &chatRequest)
{
	// Someone within a game sent a lobby message.
	HandleNetPacketChatRequest(session, chatRequest);
}

void
ServerLobbyThread::HandleAdminRemoveGame(boost::shared_ptr<SessionData> session, const AdminRemoveGameMessage &removeGame)
{
	// An admin within a game sent a remove game message.
	HandleNetPacketAdminRemoveGame(session, removeGame);
}

void
ServerLobbyThread::HandleAdminBanPlayer(boost::shared_ptr<SessionData> session, const AdminBanPlayerMessage &banPlayer)
{
	// An admin within a game sent a ban player message.
	HandleNetPacketAdminBanPlayer(session, banPlayer);
}

void
ServerLobbyThread::HandleAdminGlobalNotice(boost::shared_ptr<SessionData> session, const AdminGlobalNoticeMessage &globalNotice)
{
	// An admin within a game sent a global notice.
	HandleNetPacketAdminGlobalNotice(session, globalNotice);
}

bool
ServerLobbyThread::KickPlayerByName(const std::string &playerName)
{
	bool retVal = false;
	boost::shared_ptr<SessionData> session = m_sessionManager.GetSessionByPlayerName(playerName);
	if (!session)
		session = m_gameSessionManager.GetSessionByPlayerName(playerName);

	if (session && session->GetPlayerData()) {
		RemovePlayer(session->GetPlayerData()->GetUniqueId(), ERR_NET_PLAYER_KICKED);
		retVal = true;
	}

	return retVal;
}

bool
ServerLobbyThread::RemoveGameByPlayerName(const std::string &playerName)
{
	bool retVal = false;
	boost::shared_ptr<SessionData> session = m_gameSessionManager.GetSessionByPlayerName(playerName);

	if (session) {
		boost::shared_ptr<ServerGame> game = session->GetGame();
		if (game) {
			boost::asio::post(*m_ioService, boost::bind(&ServerLobbyThread::InternalRemoveGame, shared_from_this(), game));
			retVal = true;
		}
	}

	return retVal;
}

string
ServerLobbyThread::GetPlayerIPAddress(const std::string &playerName) const
{
	string ipAddress;
	boost::shared_ptr<SessionData> session = m_sessionManager.GetSessionByPlayerName(playerName);
	if (!session)
		session = m_gameSessionManager.GetSessionByPlayerName(playerName);

	if (session)
		ipAddress = session->GetClientAddr();

	return ipAddress;
}

std::string
ServerLobbyThread::GetPlayerNameFromId(unsigned playerId) const
{
	string name;
	boost::shared_ptr<SessionData> session = m_sessionManager.GetSessionByUniquePlayerId(playerId);
	if (!session)
		session = m_gameSessionManager.GetSessionByUniquePlayerId(playerId);

	if (session && session->GetPlayerData())
		name = session->GetPlayerData()->GetName();

	return name;
}

void
ServerLobbyThread::RemovePlayer(unsigned playerId, unsigned errorCode)
{
	boost::asio::post(*m_ioService, boost::bind(&ServerLobbyThread::InternalRemovePlayer, shared_from_this(), playerId, errorCode));
}

void
ServerLobbyThread::MutePlayerInGame(unsigned playerId)
{
	boost::asio::post(*m_ioService, boost::bind(&ServerLobbyThread::InternalMutePlayerInGame, shared_from_this(), playerId));
}

bool
ServerLobbyThread::IsPlayerInLobby(unsigned playerId) const
{
	return m_sessionManager.IsPlayerConnected(playerId);
}

bool
ServerLobbyThread::IsPlayerInAnotherGame(unsigned playerId, unsigned currentGameId) const
{
	boost::shared_ptr<SessionData> session = m_gameSessionManager.GetSessionByUniquePlayerId(playerId);
	if (session && session->GetPlayerData()) {
		boost::shared_ptr<ServerGame> game = session->GetGame();
		if (game && game->GetId() != currentGameId) {
			return true;
		}
	}
	return false;
}

void
ServerLobbyThread::SendGlobalChat(const string &message)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatMessage);
	ChatMessage *netChat = packet->GetMsg()->mutable_chatmessage();
	netChat->set_chattype(ChatMessage::chatTypeBroadcast);
	netChat->set_chattext(message);

	m_sessionManager.SendToAllSessions(GetSender(), packet, SessionData::Established);
	m_gameSessionManager.SendToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::SendGlobalMsgBox(const string &message)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_DialogMessage);
	DialogMessage *netDialog = packet->GetMsg()->mutable_dialogmessage();
	netDialog->set_notificationtext(message);

	m_sessionManager.SendToAllSessions(GetSender(), packet, SessionData::Established);
	m_gameSessionManager.SendToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::SendChatBotMsg(const std::string &message)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatMessage);
	ChatMessage *netChat = packet->GetMsg()->mutable_chatmessage();
	netChat->set_chattype(ChatMessage::chatTypeBot);
	netChat->set_chattext(message);

	m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Established);
	m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::SendChatBotMsg(unsigned gameId, const std::string &message)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatMessage);
	ChatMessage *netChat = packet->GetMsg()->mutable_chatmessage();
	netChat->set_chattype(ChatMessage::chatTypeBot);
	netChat->set_gameid(gameId);
	netChat->set_chattext(message);

	GameMap::const_iterator pos = m_gameMap.find(gameId);
	if (pos != m_gameMap.end()) {
		pos->second->SendToAllPlayers(packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
	}
}

void
ServerLobbyThread::ReconnectChatBot()
{
	m_chatCleanerManager->ReInit();
}

void
ServerLobbyThread::AddComputerPlayer(boost::shared_ptr<PlayerData> player)
{
	boost::mutex::scoped_lock lock(m_computerPlayersMutex);
	m_computerPlayers.insert(PlayerDataMap::value_type(player->GetUniqueId(), player));
}

void
ServerLobbyThread::RemoveComputerPlayer(boost::shared_ptr<PlayerData> player)
{
	boost::mutex::scoped_lock lock(m_computerPlayersMutex);
	m_computerPlayers.erase(player->GetUniqueId());
}

bool
ServerLobbyThread::SendToLobbyPlayer(unsigned playerId, boost::shared_ptr<NetPacket> packet)
{
	bool retVal = false;
	boost::shared_ptr<SessionData> tmpSession = m_sessionManager.GetSessionByUniquePlayerId(playerId);
	if (tmpSession) {
		GetSender().Send(tmpSession, packet);
		retVal = true;
	}
	return retVal;
}

AvatarManager &
ServerLobbyThread::GetAvatarManager()
{
	return m_avatarManager;
}

ChatCleanerManager &
ServerLobbyThread::GetChatCleaner()
{
	assert(m_chatCleanerManager);
	return *m_chatCleanerManager;
}

ServerStats
ServerLobbyThread::GetStats() const
{
	boost::mutex::scoped_lock lock(m_statMutex);
	return m_statData;
}

boost::posix_time::ptime
ServerLobbyThread::GetStartTime() const
{
	return m_startTime;
}

ServerMode
ServerLobbyThread::GetServerMode() const
{
	return m_mode;
}

SenderHelper &
ServerLobbyThread::GetSender()
{
	assert(m_sender);
	return *m_sender;
}

boost::asio::io_context &
ServerLobbyThread::GetIOService()
{
	assert(m_ioService);
	return *m_ioService;
}

boost::shared_ptr<ServerDBInterface>
ServerLobbyThread::GetDatabase()
{
	return m_database;
}

ServerBanManager &
ServerLobbyThread::GetBanManager()
{
	assert(m_banManager);
	return *m_banManager;
}

SessionDataCallback &
ServerLobbyThread::GetSessionDataCallback()
{
	return *m_internalServerCallback;
}

u_int32_t
ServerLobbyThread::GetNextSessionId()
{
	return m_curSessionId++;
}

u_int32_t
ServerLobbyThread::GetNextUniquePlayerId()
{
	boost::mutex::scoped_lock lock(m_curUniquePlayerIdMutex);
	m_curUniquePlayerId++;
	if (m_curUniquePlayerId == 0) // 0 is an invalid id.
		m_curUniquePlayerId++;

	return m_curUniquePlayerId;
}

u_int32_t
ServerLobbyThread::GetNextGameId()
{
	m_curGameId++;
	if (m_curGameId == 0) // 0 is an invalid id.
		m_curGameId++;

	return m_curGameId;
}

void
ServerLobbyThread::Main()
{
	try {
		InitAuthContext();

		InitChatCleaner();
		// Start database engine.
		m_database->Start();
		// Register all timers.
		RegisterTimers();

		// Use poll() instead of run() to prevent blocking on long-running handlers
		// This ensures accept operations are processed promptly
		auto work = boost::asio::make_work_guard(*m_ioService);
		while (!m_ioService->stopped()) {
			try {
				size_t handlers = m_ioService->poll();  // Non-blocking: process ready handlers
				if (handlers == 0) {
					Thread::Msleep(1);  // Only sleep if no handlers were processed
				}
			} catch (const std::exception& e) {
				LOG_ERROR("[SERVER-MAIN] Exception in poll loop: " << e.what());
				// Continue running - don't let one bad handler crash the server
			} catch (...) {
				LOG_ERROR("[SERVER-MAIN] Unknown exception in poll loop");
				// Continue running
			}
		}

	} catch (const PokerTHException &e) {
		GetCallback().SignalNetServerError(e.GetErrorId(), e.GetOsErrorCode());
		LOG_ERROR("Lobby exception: " << e.what());
	} catch (const std::exception& e) {
		LOG_ERROR("[SERVER-MAIN] Fatal exception in Main(): " << e.what());
	} catch (...) {
		LOG_ERROR("[SERVER-MAIN] Unknown fatal exception in Main()");
	}
	// Clear all sessions and games.
	m_sessionManager.Clear();
	m_gameSessionManager.Clear();
	BOOST_FOREACH(const GameMap::value_type& tmpGame, m_gameMap) {
		tmpGame.second->Exit();
	}
	m_gameMap.clear();
	// Cancel pending timer callbacks.
	CancelTimers();
	// Stop database engine.
	m_database->Stop();

	ClearAuthContext();
}

void
ServerLobbyThread::RegisterTimers()
{
	// Remove closed games.
	m_removeGameTimer.expires_after(milliseconds(SERVER_REMOVE_GAME_INTERVAL_MSEC));
	m_removeGameTimer.async_wait(
		boost::bind(
			&ServerLobbyThread::TimerRemoveGame, shared_from_this(), boost::asio::placeholders::error));
	// Update the statistics file.
	m_saveStatisticsTimer.expires_after(seconds(SERVER_SAVE_STATISTICS_INTERVAL_SEC));
	m_saveStatisticsTimer.async_wait(
		boost::bind(
			&ServerLobbyThread::TimerSaveStatisticsFile, shared_from_this(), boost::asio::placeholders::error));
	// Update the avatar upload locks.
	m_loginLockTimer.expires_after(milliseconds(SERVER_UPDATE_LOGIN_LOCK_INTERVAL_MSEC));
	m_loginLockTimer.async_wait(
		boost::bind(
			&ServerLobbyThread::TimerUpdateClientLoginLock, shared_from_this(), boost::asio::placeholders::error));
#ifndef POKERTH_OFFICIAL_SERVER
	// Remove stale and excess avatar cache entries periodically. The limit
	// is also enforced after each new upload. The official server keeps
	// every avatar (see Session::init).
	m_avatarCleanupTimer.expires_after(seconds(SERVER_AVATAR_CACHE_CLEANUP_INTERVAL_SEC));
	m_avatarCleanupTimer.async_wait(
		boost::bind(
			&ServerLobbyThread::TimerCleanupAvatarCache, shared_from_this(), boost::asio::placeholders::error));
#endif

	m_shadowMuteTimer.expires_after(seconds(SERVER_SHADOW_MUTE_REFRESH_INTERVAL_SEC));
	m_shadowMuteTimer.async_wait(
		boost::bind(
			&ServerLobbyThread::TimerRefreshShadowMute, shared_from_this(), boost::asio::placeholders::error));
}

void
ServerLobbyThread::CancelTimers()
{
	m_removeGameTimer.cancel();
	m_saveStatisticsTimer.cancel();
	m_loginLockTimer.cancel();
	m_avatarCleanupTimer.cancel();
	m_shadowMuteTimer.cancel();
}

void
ServerLobbyThread::InitAuthContext()
{
	// GSASL removed: no SCRAM negotiation performed anymore.
	// Keep m_authContext NULL for compatibility with older code paths.
	m_authContext = NULL;
}

void
ServerLobbyThread::ClearAuthContext()
{
	// nothing to clear (gsasl removed)
	m_authContext = NULL;
}

void
ServerLobbyThread::InitChatCleaner()
{
	if (m_serverConfig.readConfigInt("UseChatCleaner") != 0) {
		m_chatCleanerManager->Init(
			m_serverConfig.readConfigString("ChatCleanerHostAddress"),
			m_serverConfig.readConfigInt("ChatCleanerPort"),
			m_serverConfig.readConfigInt("ChatCleanerUseIpv6") != 0,
			m_serverConfig.readConfigString("ChatCleanerClientAuth"),
			m_serverConfig.readConfigString("ChatCleanerServerAuth"));
	}
}

void
ServerLobbyThread::DispatchPacket(boost::shared_ptr<SessionData> session, boost::shared_ptr<NetPacket> packet)
{
	if (session) {
		// Retrieve current game, if applicable.
		boost::shared_ptr<ServerGame> game = session->GetGame();
		if (game) {
			// We need to catch game-specific exceptions, so that they do not affect the server.
			try {
				game->HandlePacket(session, packet);
			} catch (const PokerTHException &e) {
				LOG_ERROR("Game " << game->GetId() << " - Read handler exception: " << e.what()
						  << " (triggered by session #" << session->GetId() << " player=\""
						  << (session->GetPlayerData() ? session->GetPlayerData()->GetName() : "?") << "\")");
				game->RemoveAllSessions();
			}
		} else
			HandlePacket(session, packet);
	}
}

void
ServerLobbyThread::HandlePacket(boost::shared_ptr<SessionData> session, boost::shared_ptr<NetPacket> packet)
{
	if (session && packet && session->GetState() != SessionData::Closed) {
		if (packet->IsClientActivity()) {
			session->ResetActivityTimer();
			session->ResetGlobalTimeout();
		}

		if (session->GetState() == SessionData::Init) {
			if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_InitMessage) {
				HandleNetPacketInit(session, packet->GetMsg()->initmessage());
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_AuthClientResponseMessage) {
				HandleNetPacketAuthClientResponse(session, packet->GetMsg()->authclientresponsemessage());
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_AvatarHeaderMessage) {
				HandleNetPacketAvatarHeader(session, packet->GetMsg()->avatarheadermessage());
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_UnknownAvatarMessage) {
				HandleNetPacketUnknownAvatar(session, packet->GetMsg()->unknownavatarmessage());
			} else {
				SessionError(session, ERR_SOCK_INVALID_STATE);
			}
		} else if (session->GetState() == SessionData::ReceivingAvatar) {
			if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_AvatarDataMessage) {
				HandleNetPacketAvatarFile(session, packet->GetMsg()->avatardatamessage());
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_AvatarEndMessage) {
				HandleNetPacketAvatarEnd(session, packet->GetMsg()->avatarendmessage());
			} else {
				SessionError(session, ERR_SOCK_INVALID_STATE);
			}
		} else {
			if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_PlayerInfoRequestMessage)
				HandleNetPacketRetrievePlayerInfo(session, packet->GetMsg()->playerinforequestmessage());
			else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_AvatarRequestMessage)
				HandleNetPacketRetrieveAvatar(session, packet->GetMsg()->avatarrequestmessage());
			else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_ResetTimeoutMessage) {
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_SubscriptionRequestMessage) {
				const SubscriptionRequestMessage &subscriptionRequest = packet->GetMsg()->subscriptionrequestmessage();
				if (subscriptionRequest.subscriptionaction() == SubscriptionRequestMessage::resubscribeGameList)
					InternalResubscribeMsg(session);
				else
					session->ResetWantsLobbyMsg();
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_JoinNewGameMessage) {
				HandleNetPacketCreateGame(session, packet->GetMsg()->joinnewgamemessage());
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_JoinExistingGameMessage) {
				HandleNetPacketJoinGame(session, packet->GetMsg()->joinexistinggamemessage());
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_RejoinExistingGameMessage) {
				HandleNetPacketRejoinGame(session, packet->GetMsg()->rejoinexistinggamemessage());
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_ChatRequestMessage) {
				HandleNetPacketChatRequest(session, packet->GetMsg()->chatrequestmessage());
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_RejectGameInvitationMessage) {
				HandleNetPacketRejectGameInvitation(session, packet->GetMsg()->rejectgameinvitationmessage());
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_ReportGameMessage) {
				HandleNetPacketReportGame(session, packet->GetMsg()->reportgamemessage());
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_LeaveGameRequestMessage) {
				// Ignore "leave game" in this state.
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_AdminRemoveGameMessage) {
				HandleNetPacketAdminRemoveGame(session, packet->GetMsg()->adminremovegamemessage());
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_AdminBanPlayerMessage) {
				HandleNetPacketAdminBanPlayer(session, packet->GetMsg()->adminbanplayermessage());
			} else if (packet->GetMsg()->messagetype() == PokerTHMessage::Type_AdminGlobalNoticeMessage) {
				HandleNetPacketAdminGlobalNotice(session, packet->GetMsg()->adminglobalnoticemessage());
			} else {
				SessionError(session, ERR_SOCK_INVALID_STATE);
			}
		}
	}
}

void
ServerLobbyThread::HandleNetPacketInit(boost::shared_ptr<SessionData> session, const InitMessage &initMessage)
{
	LOG_VERBOSE("Received init for session #" << session->GetId() << ".");

	// Before any other processing, perform some denial of service and brute
	// force attack prevention by rate limiting Init packets per address.
	if (m_serverConfig.readConfigInt("ServerBruteForceProtection") != 0
			&& !IsLoginRateLimitExempt(session->GetClientAddr())) {
		if (!AcquireLoginToken(session->GetClientAddr())) {
			SessionError(session, ERR_NET_INIT_BLOCKED);
			return;
		}
	}

	// Check the protocol version.
	if (initMessage.requestedversion().majorversion() != NET_VERSION_MAJOR
			|| session->GetPlayerData()) { // Has this session already sent an init?
		SessionError(session, ERR_NET_VERSION_NOT_SUPPORTED);
		return;
	}

	// Check client version via buildId.
	// buildId encoding: (clientType << 24) | (major << 16) | (minor << 8) | revision
	{
		unsigned clientBuildId = initMessage.buildid();
		unsigned clientType = BUILD_ID_GET_TYPE(clientBuildId);
		// Kept beyond this check so that the activity log can report which
		// client versions are actually in use.
		session->SetClientBuildId(clientBuildId);
		// Optional since 2.1.9, and the only way to tell an Android login from
		// a desktop one: both are the QML client type.
		session->SetClientPlatform(initMessage.has_clientplatform()
								   ? initMessage.clientplatform()
								   : InitMessage::platformUnknown);

		if (clientBuildId == 0) {
			// Legacy client (pre-2.0.6) sends buildId=0 - no longer supported.
			LOG_MSG("Rejected legacy client (buildId=0) from " << session->GetClientAddr()
					<< " - legacy clients are no longer supported.");
			SessionError(session, ERR_NET_VERSION_NOT_SUPPORTED);
			return;
		} else if (clientType == CLIENT_TYPE_QT_WIDGET) {
#ifdef POKERTH_OFFICIAL_SERVER
			// The widget client is discontinued: no login to the official server
			// with any version since 2.2.0. Other dedicated servers and LAN games
			// still take it.
			LOG_MSG("Rejected Qt Widget client from " << session->GetClientAddr()
					<< " - widget clients are no longer supported (buildId: 0x" << std::hex << clientBuildId
					<< std::dec << ").");
			SessionError(session, ERR_NET_VERSION_NOT_SUPPORTED);
			return;
#endif
			if (clientBuildId < MIN_BUILD_ID_QT_WIDGET) {
				LOG_MSG("Rejected Qt Widget client from " << session->GetClientAddr()
						<< " - outdated version (buildId: 0x" << std::hex << clientBuildId
						<< ", min required: 0x" << MIN_BUILD_ID_QT_WIDGET << std::dec << ").");
				SessionError(session, ERR_NET_VERSION_NOT_SUPPORTED);
				return;
			}
		} else if (clientType == CLIENT_TYPE_QML) {
			if (clientBuildId < MIN_BUILD_ID_QML) {
				LOG_MSG("Rejected QML client from " << session->GetClientAddr()
						<< " - outdated version (buildId: 0x" << std::hex << clientBuildId
						<< ", min required: 0x" << MIN_BUILD_ID_QML << std::dec << ").");
				SessionError(session, ERR_NET_VERSION_NOT_SUPPORTED);
				return;
			}
		} else if (clientType == CLIENT_TYPE_WEB) {
			if (clientBuildId < MIN_BUILD_ID_WEB) {
				LOG_MSG("Rejected Web client from " << session->GetClientAddr()
						<< " - outdated version (buildId: 0x" << std::hex << clientBuildId
						<< ", min required: 0x" << MIN_BUILD_ID_WEB << std::dec << ").");
				SessionError(session, ERR_NET_VERSION_NOT_SUPPORTED);
				return;
			}
		} else {
			LOG_MSG("Rejected client with unknown type from " << session->GetClientAddr()
					<< " (buildId: 0x" << std::hex << clientBuildId << std::dec << ").");
			SessionError(session, ERR_NET_VERSION_NOT_SUPPORTED);
			return;
		}
	}

#ifndef POKERTH_OFFICIAL_SERVER
	// Check (clear text) server password (skip for official server, they are open to everyone).
	string serverPassword;
	if (initMessage.has_authserverpassword()) {
		serverPassword = initMessage.authserverpassword();
	}
	if (serverPassword != m_serverConfig.readConfigString("ServerPassword")) {
		LOG_MSG("Invalid server password attempt from " << session->GetClientAddr() << ".");
		SessionError(session, ERR_NET_INVALID_PASSWORD);
		return;
	}
#endif

	string playerName;
	MD5Buf avatarMD5;
	bool noAuth = false;
	bool validGuest = false;

	if (initMessage.login() == InitMessage::guestLogin) {
		// Gast-Login
		// Optional restriction (off by default): allow only one guest per IP
		// address and at most SERVER_MAX_GUEST_USERS_LOBBY guests in the lobby.
		// The session itself does not have player data yet, so it is not
		// counted by IsGuestAllowedToConnect().
		if (m_serverConfig.readConfigInt("ServerRestrictGuestLogin") != 0
				&& !m_sessionManager.IsGuestAllowedToConnect(session->GetClientAddr())) {
			LOG_MSG("Rejected guest login from " << session->GetClientAddr()
					<< " - guest login is restricted on this server.");
			SessionError(session, ERR_NET_SERVER_FULL);
			return;
		}
		playerName = initMessage.nickname();
		validGuest = true;
		if (initMessage.has_avatarhash()) {
			memcpy(avatarMD5.GetData(), initMessage.avatarhash().data(), MD5_DATA_SIZE);
		}
		noAuth = true;
	} else if (initMessage.login() == InitMessage::unauthenticatedLogin) {
		// The no-auth login is for LAN and dedicated no-auth servers only.
		// Do not let a raw client bypass the account check on the official
		// login server just by choosing a different protocol login type.
		if (GetServerMode() == SERVER_MODE_INTERNET_AUTH) {
			SessionError(session, ERR_NET_INVALID_PASSWORD);
			return;
		}
		playerName = initMessage.nickname();
		if (initMessage.has_avatarhash()) {
			memcpy(avatarMD5.GetData(), initMessage.avatarhash().data(), MD5_DATA_SIZE);
		}
		noAuth = true;
	} else if (initMessage.login() == InitMessage::authenticatedLogin) {
		playerName = initMessage.nickname();
		if (initMessage.has_avatarhash()) {
			memcpy(avatarMD5.GetData(), initMessage.avatarhash().data(), MD5_DATA_SIZE);
		}
		if (initMessage.has_clientuserdata()) {
			session->AuthSetPassword(initMessage.clientuserdata());
		}
		noAuth = false;
	} else {
		SessionError(session, ERR_NET_INVALID_PASSWORD);
		return;
	}

	// Always trim the player name, just like the game name (see
	// HandleNetPacketCreateGame). The name sent by the client becomes the
	// session's display name below - it is never replaced by the value stored in
	// the database. Trailing whitespace used to slip through: the login compares
	// with "WHERE username = ?" on a PAD SPACE collation, which ignores trailing
	// spaces, so "name " authenticated fine against the account "name" but was
	// announced to every other client as "name ". Everything that maps by name
	// (community player lists, ignore list, ban manager, chat) then treated that
	// session as a different player. Trimming does not change which account is
	// found - PAD SPACE matches the same row either way.
	boost::trim(playerName);

	// Check whether the player name is correct.
	// Partly, this is also done in netpacket.
	// However, some disallowed names are checked only here.
	// A name consisting of nothing but whitespace is empty after the trim above
	// and is rejected here.
	if (playerName.empty()
			|| playerName[0] == '#'
			|| playerName.substr(0, sizeof(SERVER_COMPUTER_PLAYER_NAME) - 1) == SERVER_COMPUTER_PLAYER_NAME) {
		SessionError(session, ERR_NET_INVALID_PLAYER_NAME);
		return;
	}
#ifdef POKERTH_OFFICIAL_SERVER
	// A guest has no account, so its name proves nothing. Only accept the
	// names the clients generate ("Guest" followed by digits): a raw client
	// could otherwise pick any name - the one of a registered player who is
	// offline, or markup like <img src=...> which some clients render as
	// rich text for everyone who sees the name.
	if (validGuest) {
		const std::string prefix(SERVER_GUEST_PLAYER_NAME);
		const std::string digits = playerName.substr(0, prefix.size()) == prefix
								   ? playerName.substr(prefix.size()) : std::string();
		if (digits.empty() || digits.size() > 8
				|| !std::all_of(digits.begin(), digits.end(), [](char c) { return c >= '0' && c <= '9'; })) {
			LOG_MSG("Rejected guest login from " << session->GetClientAddr()
					<< " - invalid guest name \"" << playerName << "\".");
			SessionError(session, ERR_NET_INVALID_PLAYER_NAME);
			return;
		}
	}
#endif

	// Check whether the player name is banned.
	if (GetBanManager().IsPlayerBanned(playerName)) {
		SessionError(session, ERR_NET_PLAYER_BANNED);
		return;
	}
	// Check whether the peer IP address is banned.
	if (GetBanManager().IsIPAddressBanned(session->GetClientAddr())) {
		SessionError(session, ERR_NET_PLAYER_BANNED);
		return;
	}

	// Create player data object.
	boost::shared_ptr<PlayerData> tmpPlayerData(
		new PlayerData(GetNextUniquePlayerId(), 0, PLAYER_TYPE_HUMAN, validGuest ? PLAYER_RIGHTS_GUEST : PLAYER_RIGHTS_NORMAL, false));
	tmpPlayerData->SetName(playerName);
	tmpPlayerData->SetAvatarMD5(avatarMD5);
	// Remember what the client announced: the error paths clear
	// SetAvatarMD5(), and without this value it would no longer be possible
	// to tell afterwards whether the player has no avatar at all.
	tmpPlayerData->SetAnnouncedAvatarMD5(avatarMD5);
	if (initMessage.has_mylastsessionid()) {
		tmpPlayerData->SetOldGuid(initMessage.mylastsessionid());
	}

	// Set player data for session.
	m_sessionManager.SetSessionPlayerData(session->GetId(), tmpPlayerData);
	session->SetPlayerData(tmpPlayerData);

	if (noAuth)
		InitAfterLogin(session);
	else if (m_serverConfig.readConfigInt("ServerBruteForceProtection") != 0
			 && IsPasswordLoginBlocked(session->GetClientAddr(), playerName))
		// Refused before the database is asked, so a blocked client learns
		// nothing about the password - not even whether the account exists.
		SessionError(session, ERR_NET_INIT_BLOCKED);
	else
		AuthenticatePlayer(session);
}

void
ServerLobbyThread::HandleNetPacketAuthClientResponse(boost::shared_ptr<SessionData> session, const AuthClientResponseMessage &/*clientResponse*/)
{
	if (!session)
		return;

	LOG_VERBOSE("Received AuthClientResponseMessage but SCRAM removed; ignoring and advancing step.");
	try {
		int curStep = session->AuthGetCurStepNum();
		session->AuthStep(curStep + 1, std::string());
	} catch (...) {
	}
}

void
ServerLobbyThread::HandleNetPacketAvatarHeader(boost::shared_ptr<SessionData> session, const AvatarHeaderMessage &avatarHeader)
{
	if (session->GetPlayerData()) {
		if (session->IsAuthenticationPending()) {
			SessionError(session, ERR_SOCK_INVALID_STATE);
			return;
		}
		if (avatarHeader.avatarsize() >= MIN_AVATAR_FILE_SIZE && avatarHeader.avatarsize() <= MAX_AVATAR_FILE_SIZE) {
			boost::shared_ptr<AvatarFile> tmpAvatarFile(new AvatarFile);
			tmpAvatarFile->fileData.reserve(avatarHeader.avatarsize());
			tmpAvatarFile->fileType = static_cast<AvatarFileType>(avatarHeader.avatartype());
			tmpAvatarFile->reportedSize = avatarHeader.avatarsize();
			// Ignore request id for now.

			session->GetPlayerData()->SetNetAvatarFile(tmpAvatarFile);

			// Session is now receiving an avatar.
			session->SetState(SessionData::ReceivingAvatar);
		} else
			SessionError(session, ERR_NET_AVATAR_TOO_LARGE);
	}
}

void
ServerLobbyThread::HandleNetPacketUnknownAvatar(boost::shared_ptr<SessionData> session, const UnknownAvatarMessage &/*unknownAvatar*/)
{
	if (session->GetPlayerData()) {
		if (session->IsAuthenticationPending()) {
			SessionError(session, ERR_SOCK_INVALID_STATE);
			return;
		}
		// Free memory (just in case).
		session->GetPlayerData()->SetNetAvatarFile(boost::shared_ptr<AvatarFile>());
		session->GetPlayerData()->SetAvatarMD5(MD5Buf());
		// Start session.
		EstablishSession(session);
	}
}

void
ServerLobbyThread::HandleNetPacketAvatarFile(boost::shared_ptr<SessionData> session, const AvatarDataMessage &avatarData)
{
	if (session->GetPlayerData()) {
		boost::shared_ptr<AvatarFile> tmpAvatar = session->GetPlayerData()->GetNetAvatarFile();
		const string &avatarBlock = avatarData.avatarblock();
		if (tmpAvatar && tmpAvatar->fileData.size() + avatarBlock.size() <= tmpAvatar->reportedSize) {
			std::copy(&avatarBlock[0], &avatarBlock[avatarBlock.size()], back_inserter(tmpAvatar->fileData));
		}
	}
}

void
ServerLobbyThread::HandleNetPacketAvatarEnd(boost::shared_ptr<SessionData> session, const AvatarEndMessage &/*avatarEnd*/)
{
	if (session->GetPlayerData()) {
		if (session->IsAuthenticationPending()) {
			SessionError(session, ERR_SOCK_INVALID_STATE);
			return;
		}
		boost::shared_ptr<AvatarFile> tmpAvatar = session->GetPlayerData()->GetNetAvatarFile();
		MD5Buf avatarMD5 = session->GetPlayerData()->GetAvatarMD5();
		if (!avatarMD5.IsZero() && tmpAvatar.get()) {
			unsigned avatarSize = (unsigned)tmpAvatar->fileData.size();
			if (avatarSize == tmpAvatar->reportedSize) {
				if (!GetAvatarManager().StoreAvatarInCache(avatarMD5, tmpAvatar->fileType, &tmpAvatar->fileData[0], avatarSize, true)) {
					session->GetPlayerData()->SetAvatarMD5(MD5Buf());
					LOG_ERROR("Failed to store avatar in cache directory.");
				}
#ifndef POKERTH_OFFICIAL_SERVER
				// Keep the cache bounded when a remote peer causes a new
				// avatar to be stored. The official server keeps every
				// avatar (see Session::init).
				else
					GetAvatarManager().RemoveOldAvatarCacheEntries();
#endif

				// Free memory.
				session->GetPlayerData()->SetNetAvatarFile(boost::shared_ptr<AvatarFile>());
				// Set avatar file name.
				string avatarFileName;
				if (GetAvatarManager().GetAvatarFileName(avatarMD5, avatarFileName))
					session->GetPlayerData()->SetAvatarFile(avatarFileName);
				else {
					// A hash without a file is not a valid state: the hash
					// would end up in every player info without an avatar
					// type being determinable for it. Better to carry on
					// without an avatar than to make the player unfindable.
					session->GetPlayerData()->SetAvatarMD5(MD5Buf());
					LOG_ERROR("Avatar of session #" << session->GetId()
							  << " was stored but cannot be resolved - continuing without avatar.");
				}
				// Init finished - start session.
				EstablishSession(session);
				LOG_VERBOSE("Client \"" << session->GetClientAddr() << "\" uploaded avatar \""
							<< boost::filesystem::path(avatarFileName).string() << "\".");
			} else
				SessionError(session, ERR_NET_WRONG_AVATAR_SIZE);
		}
	}
}

void
ServerLobbyThread::HandleNetPacketRetrievePlayerInfo(boost::shared_ptr<SessionData> session, const PlayerInfoRequestMessage &playerInfoRequest)
{
	BOOST_FOREACH(unsigned playerId, playerInfoRequest.playerid()) {
		// Find player in lobby or in a game.
		boost::shared_ptr<SessionData> tmpSession = m_sessionManager.GetSessionByUniquePlayerId(playerId);
		if (!tmpSession) {
			tmpSession = m_gameSessionManager.GetSessionByUniquePlayerId(playerId);
		}
		boost::shared_ptr<PlayerData> tmpPlayer;
		if (tmpSession) {
			tmpPlayer = tmpSession->GetPlayerData();
		}

		if (!tmpPlayer) {
			boost::mutex::scoped_lock lock(m_computerPlayersMutex);
			PlayerDataMap::const_iterator pos = m_computerPlayers.find(playerId);
			if (pos != m_computerPlayers.end())
				tmpPlayer = pos->second;
		}

		GetSender().Send(session, CreateNetPacketPlayerInfoReply(playerId, tmpPlayer));
	}
}

void
ServerLobbyThread::HandleNetPacketRetrieveAvatar(boost::shared_ptr<SessionData> session, const AvatarRequestMessage &retrieveAvatar)
{
	bool avatarFound = false;

	string tmpFile;
	MD5Buf tmpMD5;
	memcpy(tmpMD5.GetData(), retrieveAvatar.avatarhash().data(), MD5_DATA_SIZE);
	if (GetAvatarManager().GetAvatarFileName(tmpMD5, tmpFile)) {
		NetPacketList tmpPackets;
		if (GetAvatarManager().AvatarFileToNetPackets(tmpFile, retrieveAvatar.requestid(), tmpPackets) == 0) {
			avatarFound = true;
			GetSender().Send(session, tmpPackets);
		} else
			LOG_ERROR("Failed to read avatar file for network transmission.");
	}

	if (!avatarFound) {
		// Notify client we didn't find the avatar.
		boost::shared_ptr<NetPacket> unknownAvatar(new NetPacket);
		unknownAvatar->GetMsg()->set_messagetype(PokerTHMessage::Type_UnknownAvatarMessage);
		UnknownAvatarMessage *netAvatarReply = unknownAvatar->GetMsg()->mutable_unknownavatarmessage();
		netAvatarReply->set_requestid(retrieveAvatar.requestid());

		GetSender().Send(session, unknownAvatar);
	}
}

void
ServerLobbyThread::HandleNetPacketCreateGame(boost::shared_ptr<SessionData> session, const JoinNewGameMessage &newGame)
{
	LOG_VERBOSE("Creating new game, initiated by session #" << session->GetId() << ".");

	string password;
	if (newGame.has_password())
		password = newGame.password();

	// Create a new game.
	GameData tmpData;
	NetPacket::GetGameData(newGame.gameinfo(), tmpData);
	string gameName(newGame.gameinfo().gamename());
	// Always trim the game name.
	boost::trim(gameName);
	boost::replace_all(gameName, "\n", " ");
	boost::replace_all(gameName, "\r", " ");
	boost::replace_all(gameName, "\t", " ");
	boost::replace_all(gameName, "\v", " ");
	boost::replace_all(gameName, "\f", " ");
	unsigned gameId = GetNextGameId();

	// Creating a game fans several notifications out to every subscribed
	// session. Bound that work before any map scan, settings validation, game
	// allocation, or broadcast. The generic failure remains compatible with
	// older clients, whose protocol has no rate-limit failure reason.
	if (!AcquireGameCreateToken(session)) {
		SendJoinGameFailed(session, gameId, NTF_NET_JOIN_GAME_INVALID);
	} else if (gameName.empty() || !isprint(gameName[0])
			   // '<' and '>' are not wanted in game names: clients which show text
			   // as rich text would render them as markup (e.g. <img src=...>,
			   // fetched from the network by everyone who sees the game list).
			   || gameName.find_first_of("<>") != string::npos) {
		SendJoinGameFailed(session, gameId, NTF_NET_JOIN_GAME_BAD_NAME);
	} else if (IsGameNameInUse(gameName)) {
		SendJoinGameFailed(session, gameId, NTF_NET_JOIN_GAME_NAME_IN_USE);
	} else if (GetBanManager().IsBadGameName(gameName)) {
		SendJoinGameFailed(session, gameId, NTF_NET_JOIN_GAME_BAD_NAME);
	} else if (session->GetPlayerData()->GetRights() == PLAYER_RIGHTS_GUEST
			   && tmpData.gameType != GAME_TYPE_NORMAL) {
		SendJoinGameFailed(session, gameId, NTF_NET_JOIN_GUEST_FORBIDDEN);
	} else if (!ServerGame::CheckSettings(tmpData, password, GetServerMode())) {
		SendJoinGameFailed(session, gameId, NTF_NET_JOIN_INVALID_SETTINGS);
	} else if (!session->GetPlayerData()->IsPlayerAllowedToJoinCreateLimitRank(m_serverConfig.readConfigString("ServerLimitRankNum"), m_serverConfig.readConfigString("ServerLimitRankPeriod"))
			   && tmpData.gameType == GAME_TYPE_RANKING
			   // Exception: test/dev accounts may create ranking games (for the test infrastructure)
			   && !IsTestOrDevAccount(session->GetPlayerData()->GetName())) {
		LOG_ERROR("not allowed due to ranklimit");
		SendJoinGameFailed(session, gameId, NTF_NET_JOIN_IP_BLOCKED);
	} else if (m_gameMap.size() >= SERVER_MAX_NUM_OPEN_GAMES) {
		// A disconnected creator leaves an empty game behind until the periodic
		// cleanup. Never let those transient objects grow past the server's
		// existing upper bound for connected sessions.
		SendJoinGameFailed(session, gameId, NTF_NET_JOIN_GAME_INVALID);
	} else {
		boost::shared_ptr<ServerGame> game(
			new ServerGame(
				shared_from_this(),
				gameId,
				gameName,
				password,
				tmpData,
				session->GetPlayerData()->GetUniqueId(),
				session->GetPlayerData()->GetDBId(),
				GetGui(),
				m_serverConfig));
		game->Init();

		// Add game to list of games.
		InternalAddGame(game);

		MoveSessionToGame(game, session, newGame.autoleave(), false);
	}
}

void
ServerLobbyThread::HandleNetPacketJoinGame(boost::shared_ptr<SessionData> session, const JoinExistingGameMessage &joinGame)
{
	string password;
	if (joinGame.has_password())
		password = joinGame.password();

	// Join an existing game.
	GameMap::iterator pos = m_gameMap.find(joinGame.gameid());

	if (pos != m_gameMap.end()) {
		boost::shared_ptr<ServerGame> game = pos->second;
		const GameData &tmpData = game->GetGameData();
		if (joinGame.spectateonly()) {
			if (!tmpData.allowSpectators) {
				SendJoinGameFailed(session, joinGame.gameid(), NTF_NET_JOIN_NO_SPECTATORS);
			} else {
				MoveSessionToGame(game, session, joinGame.autoleave(), true);
			}
		} else {
			// LOG_ERROR("JoinGame pre validation");
			// As guest, you are only allowed to join normal games.
			if (session->GetPlayerData()->GetRights() == PLAYER_RIGHTS_GUEST
					&& tmpData.gameType != GAME_TYPE_NORMAL) {
				SendJoinGameFailed(session, joinGame.gameid(), NTF_NET_JOIN_GUEST_FORBIDDEN);
			} else if (tmpData.gameType == GAME_TYPE_INVITE_ONLY
					   && !game->IsPlayerInvited(session->GetPlayerData()->GetUniqueId())) {
				SendJoinGameFailed(session, joinGame.gameid(), NTF_NET_JOIN_NOT_INVITED);
			} else if (!game->CheckPassword(password)) {
				SendJoinGameFailed(session, joinGame.gameid(), NTF_NET_JOIN_INVALID_PASSWORD);
			} else if (tmpData.gameType == GAME_TYPE_RANKING && !session->GetPlayerData()->IsPlayerAllowedToJoinCreateLimitRank(m_serverConfig.readConfigString("ServerLimitRankNum"), m_serverConfig.readConfigString("ServerLimitRankPeriod"))) {
				SendJoinGameFailed(session, joinGame.gameid(), NTF_NET_JOIN_IP_BLOCKED);
			} else if (tmpData.gameType == GAME_TYPE_RANKING && !joinGame.spectateonly()
					   && session->GetClientAddr() != SERVER_ADDRESS_LOCALHOST_STR
					   && session->GetClientAddr() != SERVER_ADDRESS_LOCALHOST_STR_V4V6
					   && session->GetClientAddr() != SERVER_ADDRESS_LOCALHOST_STR_V4
					   // Exception: test/dev accounts may have several from the same IP (for the test infrastructure)
					   && !IsTestOrDevAccount(session->GetPlayerData()->GetName())
					   && game->IsClientAddressConnected(session->GetClientAddr())) {
				SendJoinGameFailed(session, joinGame.gameid(), NTF_NET_JOIN_IP_BLOCKED);
			} else {
				MoveSessionToGame(game, session, joinGame.autoleave(), false);
			}
		}
	} else {
		SendJoinGameFailed(session, joinGame.gameid(), NTF_NET_JOIN_GAME_INVALID);
	}
}

void
ServerLobbyThread::HandleNetPacketRejoinGame(boost::shared_ptr<SessionData> session, const RejoinExistingGameMessage &rejoinGame)
{
	// Rejoin a running game.
	GameMap::iterator pos = m_gameMap.find(rejoinGame.gameid());
	const std::string playerName = session->GetPlayerData() ? session->GetPlayerData()->GetName() : std::string("(unknown)");

	if (pos != m_gameMap.end()) {
		boost::shared_ptr<ServerGame> game = pos->second;
		if (game->IsRunning()) {
			LOG_MSG("Player \"" << playerName << "\" session #" << session->GetId()
					<< " requests rejoin of game " << rejoinGame.gameid() << ".");
			MoveSessionToGame(game, session, rejoinGame.autoleave(), false);
		} else {
			LOG_MSG("Rejoin of game " << rejoinGame.gameid() << " by player \"" << playerName
					<< "\" failed: game not running.");
			SendJoinGameFailed(session, rejoinGame.gameid(), NTF_NET_JOIN_REJOIN_FAILED);
		}
	} else {
		LOG_MSG("Rejoin of game " << rejoinGame.gameid() << " by player \"" << playerName
				<< "\" failed: game does not exist.");
		SendJoinGameFailed(session, rejoinGame.gameid(), NTF_NET_JOIN_GAME_INVALID);
	}
}

void
ServerLobbyThread::HandleNetPacketChatRequest(boost::shared_ptr<SessionData> session, const ChatRequestMessage &chatRequest)
{
	bool chatSent = false;
	// Guests are not allowed to chat.
	if (session->GetPlayerData() && session->GetPlayerData()->GetRights() != PLAYER_RIGHTS_GUEST) {
		if (!chatRequest.has_targetgameid() && !chatRequest.has_targetplayerid()) {
			if (!session->AcquireChatToken()) {
				boost::shared_ptr<NetPacket> packet(new NetPacket);
				packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatRejectMessage);
				ChatRejectMessage *netReject = packet->GetMsg()->mutable_chatrejectmessage();
				netReject->set_chattext(chatRequest.chattext());
				GetSender().Send(session, packet);
				return;
			}

			string chatMsg(chatRequest.chattext());

			boost::shared_ptr<NetPacket> packet(new NetPacket);
			packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatMessage);
			ChatMessage *netChat = packet->GetMsg()->mutable_chatmessage();
			netChat->set_chattype(ChatMessage::chatTypeLobby);
			netChat->set_playerid(session->GetPlayerData()->GetUniqueId());
			netChat->set_chattext(chatMsg);

			const bool shadowMuted = GetBanManager().IsShadowMuted(session->GetPlayerData()->GetDBId());
			if (m_lobbyChatLogDb) {
				m_database->LogLobbyChat(
					session->GetId(),
					session->GetPlayerData()->GetDBId(),
					session->GetPlayerData()->GetName(),
					chatMsg,
					shadowMuted);
			}

			if (shadowMuted) {
				// Shadow mute: echo to the sender only, exactly the packet
				// everybody else would have received. Keep the chat cleaner
				// out of it as well - a bot warning about lines nobody saw
				// would give the mute away.
				GetSender().Send(session, packet);
				return;
			}

			if (IsHiddenLobbyAccount(session->GetPlayerData()->GetName())) {
				// Hidden accounts are not in the player list, so the clients
				// do not know the name and would drop the message. Send the
				// name along first - this does not add a list entry.
				boost::shared_ptr<NetPacket> info = CreateNetPacketPlayerInfoReply(
														session->GetPlayerData()->GetUniqueId(), session->GetPlayerData());
				m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), info, SessionData::Established);
				m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), info, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
			}
			m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Established);
			m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);

			// Send the message to the chat cleaner bot.
			m_chatCleanerManager->HandleLobbyChatText(
				session->GetPlayerData()->GetUniqueId(),
				session->GetPlayerData()->GetName(),
				chatMsg);

			// Forward lobby chat to Discord.
			if (m_discordWebhook && m_discordWebhook->IsEnabled()) {
				m_discordWebhook->SendChatMessage(
					session->GetPlayerData()->GetName(),
					chatMsg);
			}
			chatSent = true;
		} else if (!chatRequest.has_targetgameid() && (chatRequest.has_targetplayerid() || chatRequest.has_targetplayername())) {
			boost::shared_ptr<SessionData> targetSession;
			if (chatRequest.has_targetplayername()) {
				// Written to by name from an existing conversation - the
				// player may be offline, or online after all.
				targetSession = m_sessionManager.GetSessionByPlayerName(chatRequest.targetplayername());
				if (!targetSession)
					targetSession = m_gameSessionManager.GetSessionByPlayerName(chatRequest.targetplayername());
			} else {
				targetSession = m_sessionManager.GetSessionByUniquePlayerId(chatRequest.targetplayerid());
				if (!targetSession)
					targetSession = m_gameSessionManager.GetSessionByUniquePlayerId(chatRequest.targetplayerid());
			}

			if (targetSession && targetSession->GetPlayerData()) {
				// Only allow private messages to players which are not in running games.
				boost::shared_ptr<ServerGame> tmpGame = targetSession->GetGame();
				if (!tmpGame || !tmpGame->IsRunning()) {
					if (session->AcquireChatToken()) {
						boost::shared_ptr<NetPacket> packet(new NetPacket);
						packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatMessage);
						ChatMessage *netChat = packet->GetMsg()->mutable_chatmessage();
						netChat->set_chattype(ChatMessage::chatTypePrivate);
						netChat->set_playerid(session->GetPlayerData()->GetUniqueId());
						netChat->set_chattext(chatRequest.chattext());

						// Hidden accounts are not in the player list - send the
						// name along, otherwise the client drops the message.
						if (IsHiddenLobbyAccount(session->GetPlayerData()->GetName()))
							GetSender().Send(targetSession, CreateNetPacketPlayerInfoReply(
												 session->GetPlayerData()->GetUniqueId(), session->GetPlayerData()));
						GetSender().Send(targetSession, packet);
						chatSent = true;
					}
				} else if (session->AcquireChatToken()) {
					// No private messages at a running table (collusion), but
					// hold them back until the player is out of the game.
					const PendingPmResult result = QueuePendingPrivateMessage(
													   session->GetPlayerData(), targetSession->GetPlayerData()->GetDBId(), chatRequest.chattext());
					if (result == PendingPmQueued) {
						chatSent = true;
					} else if (result == PendingPmLimit) {
						SendPrivateChatLimitReject(session, chatRequest.chattext(),
												   targetSession->GetPlayerData()->GetUniqueId(), targetSession->GetPlayerData()->GetName());
						return;
					}
				}
			} else if (chatRequest.has_targetplayername() && session->AcquireChatToken()) {
				chatSent = RequestOfflinePrivateMessage(session, chatRequest.targetplayername(), chatRequest.chattext());
			}
		}
	}
	// Other chat types are not allowed in the lobby.
	if (!chatSent) {
		boost::shared_ptr<NetPacket> packet(new NetPacket);
		packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatRejectMessage);
		ChatRejectMessage *netReject = packet->GetMsg()->mutable_chatrejectmessage();
		netReject->set_chattext(chatRequest.chattext());
		GetSender().Send(session, packet);
	}
}

void
ServerLobbyThread::HandleNetPacketRejectGameInvitation(boost::shared_ptr<SessionData> session, const RejectGameInvitationMessage &reject)
{
	GameMap::iterator pos = m_gameMap.find(reject.gameid());

	if (pos != m_gameMap.end() && session->GetPlayerData()) {
		ServerGame &game = *pos->second;
		unsigned tmpPlayerId = session->GetPlayerData()->GetUniqueId();
		if (game.IsPlayerInvited(tmpPlayerId)) {
			// If he actively rejects, he is no longer invited.
			if (reject.myrejectreason() == RejectGameInvitationMessage::rejectReasonNo) {
				game.RemovePlayerInvitation(tmpPlayerId);
			}
			// Send reject notification.
			boost::shared_ptr<NetPacket> packet(new NetPacket);
			packet->GetMsg()->set_messagetype(PokerTHMessage::Type_RejectInvNotifyMessage);
			RejectInvNotifyMessage *netReject = packet->GetMsg()->mutable_rejectinvnotifymessage();
			netReject->set_gameid(reject.gameid());
			netReject->set_playerid(tmpPlayerId);
			netReject->set_playerrejectreason(reject.myrejectreason());

			game.SendToAllPlayers(packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
		}
	}
}

void
ServerLobbyThread::HandleNetPacketReportGame(boost::shared_ptr<SessionData> session, const ReportGameMessage &report)
{
	GameMap::iterator pos = m_gameMap.find(report.reportedgameid());

	// Guests are not allowed to report, the reporter must be known.
	if (pos != m_gameMap.end() && session->GetPlayerData()
			&& session->GetPlayerData()->GetRights() != PLAYER_RIGHTS_GUEST) {
		boost::shared_ptr<ServerGame> tmpGame(pos->second);
		if (!tmpGame->IsNameReported()) {
			// Temporarily note that this game was reported.
			// This prevents spamming of the game report.
			tmpGame->SetNameReported();
			unsigned creatorDBId = tmpGame->GetCreatorDBId();
			unsigned reporterDBId = session->GetPlayerData()->GetDBId();
			GetDatabase()->AsyncReportGame(
				session->GetPlayerData()->GetUniqueId(),
				tmpGame->GetId(),
				creatorDBId != 0 ? &creatorDBId : NULL,
				tmpGame->GetId(),
				tmpGame->GetName(),
				reporterDBId != 0 ? &reporterDBId : NULL
			);
		} else {
			boost::shared_ptr<NetPacket> packet(new NetPacket);
			packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ReportGameAckMessage);
			ReportGameAckMessage *netReportAck = packet->GetMsg()->mutable_reportgameackmessage();
			netReportAck->set_reportedgameid(report.reportedgameid());
			netReportAck->set_reportgameresult(ReportGameAckMessage::gameReportDuplicate);
			GetSender().Send(session, packet);
		}
	} else {
		boost::shared_ptr<NetPacket> packet(new NetPacket);
		packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ReportGameAckMessage);
		ReportGameAckMessage *netReportAck = packet->GetMsg()->mutable_reportgameackmessage();
		netReportAck->set_reportedgameid(report.reportedgameid());
		netReportAck->set_reportgameresult(ReportGameAckMessage::gameReportInvalid);
		GetSender().Send(session, packet);
	}
}

void
ServerLobbyThread::HandleNetPacketAdminRemoveGame(boost::shared_ptr<SessionData> session, const AdminRemoveGameMessage &removeGame)
{
	GameMap::iterator pos = m_gameMap.find(removeGame.removegameid());

	// Create Ack-Packet.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_AdminRemoveGameAckMessage);
	AdminRemoveGameAckMessage *netRemoveAck = packet->GetMsg()->mutable_adminremovegameackmessage();
	netRemoveAck->set_removegameid(removeGame.removegameid());

	// Check whether game id is valid and whether the player is an admin.
	if (pos != m_gameMap.end() && session->GetPlayerData() && GetBanManager().IsAdminPlayer(session->GetPlayerData()->GetDBId())) {
		LOG_ERROR("Player " << session->GetPlayerData()->GetName() << "(" << session->GetPlayerData()->GetDBId() << ") removes game '" << pos->second->GetName() << "'");
		InternalRemoveGame(pos->second);
		netRemoveAck->set_removegameresult(AdminRemoveGameAckMessage::gameRemoveAccepted);
	} else {
		netRemoveAck->set_removegameresult(AdminRemoveGameAckMessage::gameRemoveInvalid);
	}
	GetSender().Send(session, packet);
}

void
ServerLobbyThread::HandleNetPacketAdminBanPlayer(boost::shared_ptr<SessionData> session, const AdminBanPlayerMessage &banPlayer)
{
	// Create Ack-Packet.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_AdminBanPlayerAckMessage);
	AdminBanPlayerAckMessage *netBanAck = packet->GetMsg()->mutable_adminbanplayerackmessage();
	netBanAck->set_banplayerid(banPlayer.banplayerid());

	if (session && session->GetPlayerData() && GetBanManager().IsAdminPlayer(session->GetPlayerData()->GetDBId())) {

		boost::shared_ptr<SessionData> tmpSession = m_sessionManager.GetSessionByUniquePlayerId(banPlayer.banplayerid());
		if (!tmpSession) {
			tmpSession = m_gameSessionManager.GetSessionByUniquePlayerId(banPlayer.banplayerid());
		}
		boost::shared_ptr<PlayerData> tmpPlayer;
		if (tmpSession) {
			tmpPlayer = tmpSession->GetPlayerData();
		}
		if (tmpPlayer && !GetBanManager().IsAdminPlayer(tmpPlayer->GetDBId())) {
			// Ban the player's IP address for 24 hours.
			GetBanManager().BanIPAddress(tmpSession->GetClientAddr(), 24);
			// Kick the player.
			RemovePlayer(tmpPlayer->GetUniqueId(), ERR_NET_PLAYER_KICKED);
			// Permanently ban the player in the database.
			if (tmpPlayer->GetDBId() != DB_ID_INVALID) {
				LOG_ERROR("Player " << session->GetPlayerData()->GetName() << "(" << session->GetPlayerData()->GetDBId()
						  << ") bans player " << tmpPlayer->GetName() << "(" << tmpPlayer->GetDBId()
						  << ") who has IP " << tmpSession->GetClientAddr());
				GetDatabase()->AsyncBlockPlayer(session->GetPlayerData()->GetUniqueId(), tmpPlayer->GetUniqueId(), tmpPlayer->GetDBId(), 0, 4);
				netBanAck->set_banplayerresult(AdminBanPlayerAckMessage::banPlayerPending);
			} else {
				netBanAck->set_banplayerresult(AdminBanPlayerAckMessage::banPlayerNoDB);
			}
		} else {
			netBanAck->set_banplayerresult(AdminBanPlayerAckMessage::banPlayerInvalid);
		}
	} else {
		netBanAck->set_banplayerresult(AdminBanPlayerAckMessage::banPlayerInvalid);
	}
	GetSender().Send(session, packet);
}

void
ServerLobbyThread::HandleNetPacketAdminGlobalNotice(boost::shared_ptr<SessionData> session, const AdminGlobalNoticeMessage &globalNotice)
{
	// Create Ack-Packet.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_AdminGlobalNoticeAckMessage);
	AdminGlobalNoticeAckMessage *netNoticeAck = packet->GetMsg()->mutable_adminglobalnoticeackmessage();

	// Same authorisation as kickban / close game: server admin flag from the database.
	if (session && session->GetPlayerData() && GetBanManager().IsAdminPlayer(session->GetPlayerData()->GetDBId())
			&& !globalNotice.noticetext().empty()) {
		LOG_ERROR("Global notice by " << session->GetPlayerData()->GetName() << "("
				  << session->GetPlayerData()->GetDBId() << "): " << globalNotice.noticetext());
		SendGlobalChat(globalNotice.noticetext());
		netNoticeAck->set_globalnoticeresult(AdminGlobalNoticeAckMessage::globalNoticeAccepted);
	} else {
		// Log the rejection as well: otherwise it is impossible to tell in the server
		// log whether the packet did not arrive at all or the rights were missing.
		LOG_ERROR("Global notice rejected: player "
				  << (session && session->GetPlayerData() ? session->GetPlayerData()->GetName() : "<no player>")
				  << " (dbId " << (session && session->GetPlayerData() ? (int)session->GetPlayerData()->GetDBId() : -1)
				  << ", admin " << (session && session->GetPlayerData()
									&& GetBanManager().IsAdminPlayer(session->GetPlayerData()->GetDBId()))
				  << ", textLen " << globalNotice.noticetext().size() << ")");
		netNoticeAck->set_globalnoticeresult(AdminGlobalNoticeAckMessage::globalNoticeInvalid);
	}
	GetSender().Send(session, packet);
}

void
ServerLobbyThread::AuthChallenge(boost::shared_ptr<SessionData> session, const string &secret)
{
	if (session && session->GetPlayerData() && session->AuthGetCurStepNum() == 1) {
		session->AuthSetPassword(secret); // For this auth session.
		string outChallenge(session->AuthGetNextOutMsg());

		boost::shared_ptr<NetPacket> packet(new NetPacket);
		packet->GetMsg()->set_messagetype(PokerTHMessage::Type_AuthServerChallengeMessage);
		AuthServerChallengeMessage *challenge = packet->GetMsg()->mutable_authserverchallengemessage();
		challenge->set_serverchallenge(outChallenge);
		GetSender().Send(session, packet);
	}
}

void
ServerLobbyThread::CheckAvatarBlacklist(boost::shared_ptr<SessionData> session)
{
	if (session && session->GetPlayerData()) {
		const MD5Buf &avatarMD5 = session->GetPlayerData()->GetAvatarMD5();
		if (!avatarMD5.IsZero())
			m_database->AsyncCheckAvatarBlacklist(session->GetPlayerData()->GetUniqueId(), avatarMD5.ToString());
		else
			InitAfterLogin(session);
	}
}

void
ServerLobbyThread::AvatarBlacklisted(unsigned playerId)
{
	boost::shared_ptr<SessionData> tmpSession = m_sessionManager.GetSessionByUniquePlayerId(playerId, true);
	if (tmpSession && tmpSession->GetPlayerData()) {
		tmpSession->GetPlayerData()->SetAvatarMD5(MD5Buf()); // Reset avatar if blacklisted.
		InitAfterLogin(tmpSession);
	}
}

void
ServerLobbyThread::AvatarOK(unsigned playerId)
{
	boost::shared_ptr<SessionData> tmpSession = m_sessionManager.GetSessionByUniquePlayerId(playerId, true);
	InitAfterLogin(tmpSession);
}

void
ServerLobbyThread::InitAfterLogin(boost::shared_ptr<SessionData> session)
{
	if (session && session->GetPlayerData()) {
		const MD5Buf &avatarMD5 = session->GetPlayerData()->GetAvatarMD5();
		string avatarFileName;
		if (!avatarMD5.IsZero()
				&& !GetAvatarManager().GetAvatarFileName(avatarMD5, avatarFileName)) {
			RequestPlayerAvatar(session);
		} else {
			if (!avatarFileName.empty())
				session->GetPlayerData()->SetAvatarFile(avatarFileName);
			EstablishSession(session);
		}
	}
}

void
ServerLobbyThread::EstablishSession(boost::shared_ptr<SessionData> session)
{
	if (!session->GetPlayerData())
		throw ServerException(__FILE__, __LINE__, ERR_NET_INVALID_SESSION, 0);

	unsigned rejoinPlayerId = 0;
	u_int32_t rejoinGameId = GetRejoinGameIdForPlayer(session->GetPlayerData()->GetName(), session->GetPlayerData()->GetOldGuid(), rejoinPlayerId);

	if (rejoinGameId != 0) {
		LOG_MSG("Offering rejoin of game " << rejoinGameId << " to player \"" << session->GetPlayerData()->GetName()
				<< "\" session #" << session->GetId() << ".");
		// Offer rejoin, and disconnect current player with the same name.
		InternalRemovePlayer(rejoinPlayerId, ERR_NET_PLAYER_NAME_IN_USE);
		// The seat keeps the old id and guid until the rejoin is performed at
		// the start of the next hand. A second login with the same old guid in
		// that window (e.g. a client retrying its reconnect) is offered the
		// rejoin as well, while the session of the first login lives on under
		// a different id - two sessions with the same name, the older one a
		// ghost in all lobby lists. Disconnect it, too.
		const std::string &playerName = session->GetPlayerData()->GetName();
		for (SessionManager *manager : {&m_sessionManager, &m_gameSessionManager}) {
			boost::shared_ptr<SessionData> otherSession = manager->GetSessionByPlayerName(playerName);
			if (otherSession && otherSession != session && otherSession->GetPlayerData()
					&& otherSession->GetPlayerData()->GetUniqueId() != rejoinPlayerId) {
				LOG_MSG("Disconnecting session #" << otherSession->GetId() << " of player \"" << playerName
						<< "\": replaced by rejoin session #" << session->GetId() << ".");
				InternalRemovePlayer(otherSession->GetPlayerData()->GetUniqueId(), ERR_NET_PLAYER_NAME_IN_USE);
			}
		}
	} else {
		LogMissingRejoinOffer(session);
		// Check whether this player is already connected.
		unsigned previousPlayerId = GetPlayerId(session->GetPlayerData()->GetName());
		if (previousPlayerId != 0 && previousPlayerId != session->GetPlayerData()->GetUniqueId()) {
#ifdef POKERTH_OFFICIAL_SERVER
			// A guest has no account credential and must not replace an
			// existing session just because it selected the same nickname.
			// Preserve the established reconnect behavior for authenticated
			// native clients.
			if (session->GetWebData()
					|| session->GetPlayerData()->GetRights() == PLAYER_RIGHTS_GUEST) {
				SessionError(session, ERR_NET_PLAYER_NAME_IN_USE);
				return;
			} else {
				// If this is not a websocket connection, disconnect the already connected player.
				InternalRemovePlayer(previousPlayerId, ERR_NET_PLAYER_NAME_IN_USE);
			}
#else
			// If this is a server without password protection, close this new session and return.
			SessionError(session, ERR_NET_PLAYER_NAME_IN_USE);
			return;
#endif
		}
	}

	// Run postlogin for DB
	string tmpAvatarHash;
	string tmpAvatarType;
	if (!session->GetPlayerData()->GetAvatarMD5().IsZero()) {
		tmpAvatarHash = session->GetPlayerData()->GetAvatarMD5().ToString();
		tmpAvatarType = AvatarManager::GetAvatarFileExtension(AvatarManager::GetAvatarFileType(session->GetPlayerData()->GetAvatarFile()));
		if (!tmpAvatarType.empty())
			tmpAvatarType.erase(0, 1); // Only store extension without the "."
	}
	// The client announced an avatar, but it is not usable here
	// (upload rejected, file not resolvable, client does not know it any
	// more). Then the avatar columns stay as they are: the stored
	// hash still belongs to this player - the image put onto the web server
	// by the upload is still there, and the website finds it
	// only via this hash. Clearing it here would not be recoverable, because
	// no client ever sends the old hash again. Without an avatar the player
	// still plays on in this session.
	if (tmpAvatarHash.empty() && !session->GetPlayerData()->GetAnnouncedAvatarMD5().IsZero()) {
		LOG_MSG("Player \"" << session->GetPlayerData()->GetName()
				<< "\" announced avatar " << session->GetPlayerData()->GetAnnouncedAvatarMD5().ToString()
				<< " which could not be used - keeping the stored avatar in the database.");
		m_database->PlayerPostLoginKeepAvatar(session->GetPlayerData()->GetDBId());
	} else {
		m_database->PlayerPostLogin(session->GetPlayerData()->GetDBId(), tmpAvatarHash, tmpAvatarType);
	}

	// Generate a new GUID.
	boost::uuids::uuid sessionGuid(m_sessionIdGenerator());
	session->GetPlayerData()->SetGuid(string((char *)&sessionGuid, boost::uuids::uuid::static_size()));


	// Send ACK to client.
	boost::shared_ptr<NetPacket> ack(new NetPacket);
	ack->GetMsg()->set_messagetype(PokerTHMessage::Type_InitAckMessage);
	InitAckMessage *netInitAck = ack->GetMsg()->mutable_initackmessage();
	netInitAck->set_yoursessionid(session->GetPlayerData()->GetGuid());
	netInitAck->set_yourplayerid(session->GetPlayerData()->GetUniqueId());

	if (rejoinGameId != 0) {
		netInitAck->set_rejoingameid(rejoinGameId);
	}
	GetSender().Send(session, ack);

	// Send the connected players list to the client.
	SendPlayerList(session);
	// Send the game list to the client.
	SendGameList(session);
	// Back at a running table, the held back private messages wait until the
	// player is out of the game again.
	if (rejoinGameId == 0)
		DeliverPendingPrivateMessages(session);

	// Session is now established.
	session->SetState(SessionData::Established);

	LOG_MSG("Player \"" << session->GetPlayerData()->GetName() << "\" (id:" << session->GetPlayerData()->GetUniqueId()
			<< ", dbId:" << session->GetPlayerData()->GetDBId() << ") connected from " << session->GetClientAddr()
			<< " - session #" << session->GetId()
			<< " - client: " << FormatClientBuildId(session->GetClientBuildId(), session->GetClientPlatform()) << ".");

	// Open the activity row for this connection. Only sessions which got this
	// far are logged, so that port scans and rejected clients do not show up as
	// players. CloseSession() completes the row.
	m_database->LogSessionStart(
		session->GetId(),
		session->GetPlayerData()->GetDBId(),
		session->GetPlayerData()->GetName(),
		session->GetPlayerData()->GetRights() == PLAYER_RIGHTS_GUEST,
		session->GetClientBuildId(),
		session->GetClientPlatform(),
		session->GetPlayerData()->GetCountry(),
		session->GetClientAddr());

	{
		boost::mutex::scoped_lock lock(m_statMutex);
		++m_statData.totalPlayersEverLoggedIn;
		m_statDataChanged = true;
	}
	// Notify all players.
	NotifyPlayerJoinedLobby(*session->GetPlayerData());

	UpdateStatisticsNumberOfPlayers();

}

void
ServerLobbyThread::AuthenticatePlayer(boost::shared_ptr<SessionData> session)
{
	if(session->GetPlayerData()) {
		session->SetAuthenticationPending(true);
		m_database->AsyncPlayerLogin(session->GetPlayerData()->GetUniqueId(), session->GetPlayerData()->GetName());
	}
}

void
ServerLobbyThread::UserValid(unsigned playerId, const DBPlayerData &dbPlayerData)
{
	boost::shared_ptr<SessionData> tmpSession = m_sessionManager.GetSessionByUniquePlayerId(playerId, true);

	if (!tmpSession) {
		return;
	}

	std::string providedPassword = tmpSession->AuthGetPassword();
	if (!providedPassword.empty() && providedPassword == dbPlayerData.secret) {
		tmpSession->SetAuthenticationPending(false);
		tmpSession->GetPlayerData()->SetDBId(dbPlayerData.id);
		tmpSession->GetPlayerData()->SetCountry(dbPlayerData.country);
		// Set admin rights if the player is in the admin list.
		if (GetBanManager().IsAdminPlayer(dbPlayerData.id)) {
			tmpSession->GetPlayerData()->SetRights(PLAYER_RIGHTS_ADMIN);
		}
		RecordPasswordLoginSuccess(tmpSession->GetPlayerData()->GetName());
		// Blacklisted avatars are reset before the session is initialised.
		CheckAvatarBlacklist(tmpSession);
	} else {
		LOG_MSG("Authentication failed for player " << playerId << " (" << tmpSession->GetClientAddr() << ")");
		RecordPasswordLoginFailure(tmpSession->GetClientAddr(), tmpSession->GetPlayerData()->GetName());
		SessionError(tmpSession, ERR_NET_INVALID_PASSWORD);
	}
}

void
ServerLobbyThread::UserInvalid(unsigned playerId)
{
	// The account does not exist: counts for the address, not for an account.
	boost::shared_ptr<SessionData> tmpSession = m_sessionManager.GetSessionByUniquePlayerId(playerId, true);
	if (tmpSession)
		RecordPasswordLoginFailure(tmpSession->GetClientAddr(), std::string());
	SessionError(tmpSession, ERR_NET_INVALID_PASSWORD);
}

void
ServerLobbyThread::SendReportAvatarResult(unsigned byPlayerId, unsigned reportedPlayerId, bool success)
{
	boost::shared_ptr<SessionData> session = m_sessionManager.GetSessionByUniquePlayerId(byPlayerId);
	if (!session)
		session = m_gameSessionManager.GetSessionByUniquePlayerId(byPlayerId);
	if (session) {
		boost::shared_ptr<NetPacket> packet(new NetPacket);
		packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ReportAvatarAckMessage);
		ReportAvatarAckMessage *netReportAck = packet->GetMsg()->mutable_reportavatarackmessage();
		netReportAck->set_reportedplayerid(reportedPlayerId);
		netReportAck->set_reportavatarresult(success ? ReportAvatarAckMessage::avatarReportAccepted : ReportAvatarAckMessage::avatarReportInvalid);
		GetSender().Send(session, packet);
	}
}

void
ServerLobbyThread::SendReportGameResult(unsigned byPlayerId, unsigned reportedGameId, bool success)
{
	boost::shared_ptr<SessionData> session = m_sessionManager.GetSessionByUniquePlayerId(byPlayerId);
	if (!session)
		session = m_gameSessionManager.GetSessionByUniquePlayerId(byPlayerId);
	if (session) {
		boost::shared_ptr<NetPacket> packet(new NetPacket);
		packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ReportGameAckMessage);
		ReportGameAckMessage *netReportAck = packet->GetMsg()->mutable_reportgameackmessage();
		netReportAck->set_reportedgameid(reportedGameId);
		netReportAck->set_reportgameresult(success ? ReportGameAckMessage::gameReportAccepted : ReportGameAckMessage::gameReportInvalid);
		GetSender().Send(session, packet);
	}
}

void
ServerLobbyThread::SendAdminBanPlayerResult(unsigned byPlayerId, unsigned reportedPlayerId, bool success)
{
	boost::shared_ptr<SessionData> session = m_sessionManager.GetSessionByUniquePlayerId(byPlayerId);
	if (!session)
		session = m_gameSessionManager.GetSessionByUniquePlayerId(byPlayerId);
	if (session) {
		boost::shared_ptr<NetPacket> packet(new NetPacket);
		packet->GetMsg()->set_messagetype(PokerTHMessage::Type_AdminBanPlayerAckMessage);
		AdminBanPlayerAckMessage *netBanAck = packet->GetMsg()->mutable_adminbanplayerackmessage();
		netBanAck->set_banplayerid(reportedPlayerId);
		netBanAck->set_banplayerresult(success ? AdminBanPlayerAckMessage::banPlayerAccepted : AdminBanPlayerAckMessage::banPlayerDBError);
		GetSender().Send(session, packet);
	}
}

void
ServerLobbyThread::UserBlocked(unsigned playerId)
{
	SessionError(m_sessionManager.GetSessionByUniquePlayerId(playerId, true), ERR_NET_PLAYER_BLOCKED);
}

void
ServerLobbyThread::RequestPlayerAvatar(boost::shared_ptr<SessionData> session)
{
	if (!session->GetPlayerData())
		throw ServerException(__FILE__, __LINE__, ERR_NET_INVALID_SESSION, 0);
	// Ask the client to send its avatar.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_AvatarRequestMessage);
	AvatarRequestMessage *netAvatarRequest = packet->GetMsg()->mutable_avatarrequestmessage();
	netAvatarRequest->set_requestid(session->GetPlayerData()->GetUniqueId());
	netAvatarRequest->set_avatarhash(session->GetPlayerData()->GetAvatarMD5().GetData(), MD5_DATA_SIZE);

	GetSender().Send(session, packet);
}

void
ServerLobbyThread::TimerRemoveGame(const boost::system::error_code &ec)
{
	if (!ec) {
		// Synchronously remove games which have been closed.
		GameMap::iterator i = m_gameMap.begin();
		GameMap::iterator end = m_gameMap.end();
		while (i != end) {
			GameMap::iterator next = i;
			++next;
			boost::shared_ptr<ServerGame> tmpGame = i->second;
			if (!tmpGame->GetSessionManager().HasSessionWithState(SessionData::Game)) {
				tmpGame->MoveSpectatorsToLobby();
				InternalRemoveGame(tmpGame); // This will delete the game.
			}
			i = next;
		}
		// Restart timer
		m_removeGameTimer.expires_after(milliseconds(SERVER_REMOVE_GAME_INTERVAL_MSEC));
		m_removeGameTimer.async_wait(
			boost::bind(
				&ServerLobbyThread::TimerRemoveGame, shared_from_this(), boost::asio::placeholders::error));
	}
}

void
ServerLobbyThread::TimerUpdateClientLoginLock(const boost::system::error_code &ec)
{
	if (!ec) {
		boost::mutex::scoped_lock lock(m_clientRateLimitMutex);

		TimerClientAddressMap::iterator i = m_timerClientAddressMap.begin();
		TimerClientAddressMap::iterator end = m_timerClientAddressMap.end();

		const unsigned lockSec = SERVER_INIT_LOGIN_CLIENT_LOCK_SEC;
		while (i != end) {
			TimerClientAddressMap::iterator next = i;
			++next;
			// Drop entries whose bucket has refilled completely - they carry
			// no state any more.
			unsigned refilled = lockSec
								? i->second.tokens + (unsigned)(i->second.lastRefill.elapsed().total_seconds() / lockSec)
								: SERVER_INIT_LOGIN_CLIENT_BURST;
			if (refilled >= SERVER_INIT_LOGIN_CLIENT_BURST)
				m_timerClientAddressMap.erase(i);
			i = next;
		}

		CleanupAuthFailures();

		// Drop game-create buckets once they are full again as well.
		GameCreateRateLimitMap::iterator game_i = m_gameCreateRateLimitMap.begin();
		GameCreateRateLimitMap::iterator game_end = m_gameCreateRateLimitMap.end();
		const std::chrono::steady_clock::time_point now = std::chrono::steady_clock::now();
		while (game_i != game_end) {
			GameCreateRateLimitMap::iterator next = game_i;
			++next;
			const long long elapsedSec = std::chrono::duration_cast<std::chrono::seconds>(
					now - game_i->second.lastRefill).count();
			const unsigned refill = static_cast<unsigned>(elapsedSec / SERVER_GAME_CREATE_REFILL_SEC);
			if (game_i->second.tokens + refill >= SERVER_GAME_CREATE_BURST)
				m_gameCreateRateLimitMap.erase(game_i);
			game_i = next;
		}
		// Restart timer
		m_loginLockTimer.expires_after(milliseconds(SERVER_UPDATE_LOGIN_LOCK_INTERVAL_MSEC));
		m_loginLockTimer.async_wait(
			boost::bind(
				&ServerLobbyThread::TimerUpdateClientLoginLock, shared_from_this(), boost::asio::placeholders::error));
	}
}

void
ServerLobbyThread::TimerCleanupAvatarCache(const boost::system::error_code &ec)
{
	if (!ec) {
		m_avatarManager.RemoveOldAvatarCacheEntries();
		m_database->DeleteExpiredPendingPrivateMessages();
		m_avatarCleanupTimer.expires_after(seconds(SERVER_AVATAR_CACHE_CLEANUP_INTERVAL_SEC));
		m_avatarCleanupTimer.async_wait(
			boost::bind(
				&ServerLobbyThread::TimerCleanupAvatarCache, shared_from_this(), boost::asio::placeholders::error));
	}
}

void
ServerLobbyThread::TimerRefreshShadowMute(const boost::system::error_code &ec)
{
	if (!ec) {
		// Polled rather than read at login: a mute set by the web backend must
		// apply to a player who is online right now, and must also end on time.
		m_database->AsyncQueryShadowMutedPlayers(0);
		m_shadowMuteTimer.expires_after(seconds(SERVER_SHADOW_MUTE_REFRESH_INTERVAL_SEC));
		m_shadowMuteTimer.async_wait(
			boost::bind(
				&ServerLobbyThread::TimerRefreshShadowMute, shared_from_this(), boost::asio::placeholders::error));
	}
}

bool
ServerLobbyThread::AcquireLoginToken(const std::string &clientAddr)
{
	boost::mutex::scoped_lock lock(m_clientRateLimitMutex);

	TimerClientAddressMap::iterator pos = m_timerClientAddressMap.find(clientAddr);
	if (pos == m_timerClientAddressMap.end()) {
		LoginRateLimit &fresh = m_timerClientAddressMap[clientAddr];
		fresh.tokens = SERVER_INIT_LOGIN_CLIENT_BURST - 1;
		fresh.lastRefill = boost::timers::portable::microsec_timer();
		fresh.refusalLogged = false;
		return true;
	}

	LoginRateLimit &entry = pos->second;
	// Hand out one token per lock interval, up to the burst size. The
	// remainder of the elapsed time is dropped when refilling, which makes
	// the effective rate slightly stricter than nominal - deliberate, since
	// erring towards the safe side here only costs a few seconds of waiting.
	const unsigned lockSec = SERVER_INIT_LOGIN_CLIENT_LOCK_SEC;
	if (lockSec) {
		unsigned refill = (unsigned)(entry.lastRefill.elapsed().total_seconds() / lockSec);
		if (refill) {
			entry.tokens += refill;
			if (entry.tokens > SERVER_INIT_LOGIN_CLIENT_BURST)
				entry.tokens = SERVER_INIT_LOGIN_CLIENT_BURST;
			entry.lastRefill = boost::timers::portable::microsec_timer();
			entry.refusalLogged = false;
		}
	}

	if (!entry.tokens) {
		// One line per address and lockout, not per attempt - otherwise a
		// login flood would also be a log flood.
		if (!entry.refusalLogged) {
			entry.refusalLogged = true;
			LOG_MSG("Login rate limit reached by " << clientAddr << " - further inits blocked for now.");
		}
		return false;
	}
	entry.tokens--;
	return true;
}

bool
ServerLobbyThread::AcquireGameCreateToken(boost::shared_ptr<SessionData> session)
{
	if (!session)
		return false;
	boost::shared_ptr<PlayerData> player = session->GetPlayerData();
	if (!player)
		return false;

	std::string key;
	const DB_id dbId = player->GetDBId();
	if (dbId != DB_ID_INVALID)
		key = "account:" + boost::lexical_cast<std::string>(dbId);
	else
		key = "address:" + session->GetClientAddr();

	boost::mutex::scoped_lock lock(m_clientRateLimitMutex);
	const std::chrono::steady_clock::time_point now = std::chrono::steady_clock::now();
	GameCreateRateLimitMap::iterator pos = m_gameCreateRateLimitMap.find(key);
	if (pos == m_gameCreateRateLimitMap.end()) {
		GameCreateRateLimit fresh;
		fresh.tokens = SERVER_GAME_CREATE_BURST - 1;
		fresh.lastRefill = now;
		m_gameCreateRateLimitMap.insert(GameCreateRateLimitMap::value_type(key, fresh));
		return true;
	}

	GameCreateRateLimit &entry = pos->second;
	const long long elapsedSec = std::chrono::duration_cast<std::chrono::seconds>(now - entry.lastRefill).count();
	if (elapsedSec >= SERVER_GAME_CREATE_REFILL_SEC) {
		const unsigned refill = static_cast<unsigned>(elapsedSec / SERVER_GAME_CREATE_REFILL_SEC);
		if (refill >= SERVER_GAME_CREATE_BURST - entry.tokens)
			entry.tokens = SERVER_GAME_CREATE_BURST;
		else
			entry.tokens += refill;
		entry.lastRefill += std::chrono::seconds(refill * SERVER_GAME_CREATE_REFILL_SEC);
	}

	if (!entry.tokens)
		return false;

	--entry.tokens;
	return true;
}

namespace
{
// Match an address against a comma separated list of plain addresses. The
// address is compared as it is as well as in its IPv4-mapped IPv6 form,
// because a dual stack listener reports IPv4 peers as "::ffff:a.b.c.d".
bool
IsAddressInList(const string &addrList, const string &addr)
{
	if (addrList.empty() || addr.empty())
		return false;

	const string mappedAddr("::ffff:" + addr);
	size_t start = 0;
	while (start <= addrList.size()) {
		size_t sep = addrList.find(',', start);
		if (sep == string::npos)
			sep = addrList.size();
		string entry(addrList, start, sep - start);
		// Trim surrounding whitespace.
		size_t first = entry.find_first_not_of(" \t");
		if (first != string::npos) {
			size_t last = entry.find_last_not_of(" \t");
			entry = entry.substr(first, last - first + 1);
			if (!entry.empty()
					&& (entry == addr || entry == mappedAddr || ("::ffff:" + entry) == addr))
				return true;
		}
		start = sep + 1;
	}
	return false;
}
}

bool
ServerLobbyThread::IsLoginRateLimitExempt(const std::string &clientAddr) const
{
	return IsAddressInList(m_serverConfig.readConfigString("ServerBruteForceProtectionExempt"), clientAddr);
}

namespace
{
// "::ffff:1.2.3.4" and "1.2.3.4" are the same client, depending only on the
// listener it used - count them together.
std::string AuthFailureAddressKey(const std::string &clientAddr)
{
	static const std::string mappedPrefix("::ffff:");
	return boost::istarts_with(clientAddr, mappedPrefix) ? clientAddr.substr(mappedPrefix.size()) : clientAddr;
}
}

bool
ServerLobbyThread::IsPasswordLoginBlocked(const std::string &clientAddr, const std::string &accountName)
{
	const std::chrono::steady_clock::time_point now = std::chrono::steady_clock::now();
	boost::mutex::scoped_lock lock(m_clientRateLimitMutex);

	if (!IsLoginRateLimitExempt(clientAddr)) {
		AuthFailureMap::const_iterator pos = m_authFailuresByAddress.find(AuthFailureAddressKey(clientAddr));
		if (pos != m_authFailuresByAddress.end() && pos->second.blockedUntil > now)
			return true;
	}
	AuthFailureMap::const_iterator pos = m_authFailuresByAccount.find(accountName);
	return pos != m_authFailuresByAccount.end() && pos->second.blockedUntil > now;
}

void
ServerLobbyThread::RecordPasswordLoginFailure(const std::string &clientAddr, const std::string &accountName)
{
	const std::chrono::steady_clock::time_point now = std::chrono::steady_clock::now();
	const std::chrono::seconds window(SERVER_AUTH_FAIL_WINDOW_SEC);
	boost::mutex::scoped_lock lock(m_clientRateLimitMutex);

	// Count one failure; returns true when this failure starts a block.
	auto count = [&](AuthFailureState &state, unsigned limit, unsigned blockSec) {
		if (state.failures == 0 || now - state.windowStart > window) {
			state.failures = 0;
			state.windowStart = now;
		}
		if (++state.failures < limit)
			return false;
		// Every further failure once the limit is reached extends the block,
		// so a client that just waits for it to expire and goes on is held off
		// again after its first new attempt.
		const bool newBlock = state.blockedUntil <= now;
		state.blockedUntil = now + std::chrono::seconds(blockSec);
		return newBlock;
	};

	// Addresses shared by many players (the web client proxy) are not blocked
	// as a whole - the account limit below still applies to them.
	if (!IsLoginRateLimitExempt(clientAddr)) {
		const std::string key(AuthFailureAddressKey(clientAddr));
		AuthFailureState &state = m_authFailuresByAddress[key];
		if (count(state, SERVER_AUTH_FAIL_ADDRESS_LIMIT, SERVER_AUTH_FAIL_ADDRESS_BLOCK_SEC)) {
			LOG_MSG("Password logins from " << key << " blocked for " << SERVER_AUTH_FAIL_ADDRESS_BLOCK_SEC / 60
					<< " min after " << state.failures << " failed logins.");
		}
	}
	if (!accountName.empty()) {
		AuthFailureState &state = m_authFailuresByAccount[accountName];
		if (count(state, SERVER_AUTH_FAIL_ACCOUNT_LIMIT, SERVER_AUTH_FAIL_ACCOUNT_BLOCK_SEC)) {
			LOG_MSG("Password logins for account \"" << accountName << "\" blocked for " << SERVER_AUTH_FAIL_ACCOUNT_BLOCK_SEC / 60
					<< " min after " << state.failures << " failed logins.");
		}
	}
}

void
ServerLobbyThread::RecordPasswordLoginSuccess(const std::string &accountName)
{
	// Only the account is reset: resetting the address as well would let an
	// attacker clear his own counter by logging into an account of his own
	// between the guesses.
	boost::mutex::scoped_lock lock(m_clientRateLimitMutex);
	m_authFailuresByAccount.erase(accountName);
}

void
ServerLobbyThread::CleanupAuthFailures()
{
	// Called with m_clientRateLimitMutex held. Drop entries that neither
	// block nor count any more.
	const std::chrono::steady_clock::time_point now = std::chrono::steady_clock::now();
	const std::chrono::seconds window(SERVER_AUTH_FAIL_WINDOW_SEC);
	for (AuthFailureMap *map : {&m_authFailuresByAddress, &m_authFailuresByAccount}) {
		for (AuthFailureMap::iterator i = map->begin(); i != map->end();) {
			if (i->second.blockedUntil <= now && now - i->second.windowStart > window)
				i = map->erase(i);
			else
				++i;
		}
	}
}

bool
ServerLobbyThread::IsProxyProtocolTrusted(const std::string &peerAddr) const
{
	return IsAddressInList(m_serverConfig.readConfigString("ServerProxyProtocolTrustedIPs"), peerAddr);
}

bool
ServerLobbyThread::IsGameNameInUse(const std::string &gameName) const
{
	bool found = false;
	GameMap::const_iterator i = m_gameMap.begin();
	GameMap::const_iterator end = m_gameMap.end();

	while (i != end) {
		if ((*i).second->GetName() == gameName) {
			found = true;
			break;
		}
		++i;
	}
	return found;
}

boost::shared_ptr<ServerGame>
ServerLobbyThread::InternalGetGameFromId(unsigned gameId)
{
	boost::shared_ptr<ServerGame> game;
	if (gameId) {
		GameMap::iterator pos = m_gameMap.find(gameId);

		if (pos != m_gameMap.end())
			game = pos->second;
	}
	return game;
}

void
ServerLobbyThread::InternalAddGame(boost::shared_ptr<ServerGame> game)
{
	// Add game to list.
	m_gameMap.insert(GameMap::value_type(game->GetId(), game));
	// Notify all players.
	m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), CreateNetPacketGameListNew(*game), SessionData::Established);
	m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), CreateNetPacketGameListNew(*game), SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);

	{
		boost::mutex::scoped_lock lock(m_statMutex);
		++m_statData.totalGamesEverCreated;
		++m_statData.numberOfGamesOpen;
		unsigned numGames = static_cast<unsigned>(m_gameMap.size());
		if (numGames > m_statData.maxGamesOpen)
			m_statData.maxGamesOpen = numGames;
		m_statDataChanged = true;
	}
}

void
ServerLobbyThread::InternalRemoveGame(boost::shared_ptr<ServerGame> game)
{
	{
		boost::mutex::scoped_lock lock(m_statMutex);
		if (m_statData.numberOfGamesOpen) {
			--m_statData.numberOfGamesOpen;
			m_statDataChanged = true;
		}
	}
	// The game is going away: leave its state first, so that removing the
	// sessions and computer players below triggers no game logic (e.g. the
	// start handshake trying to start the game with whoever is left).
	game->SetState(ServerGameStateFinal::Instance());
	// Return any players/spectators still in the game to the lobby with full
	// bookkeeping (removal from the game session manager + GamePlayerLeft
	// notifications). Must happen before RemoveAllSessions(), which would
	// disconnect them instead.
	game->MoveAllSessionsToLobby();
	// Remove game from list.
	m_gameMap.erase(game->GetId());
	// Remove all sessions left in the game.
	game->ResetComputerPlayerList();
	game->RemoveAllSessions();
	game->Exit();
	// Notify all players.
	boost::shared_ptr<NetPacket> packet = CreateNetPacketGameListUpdate(game->GetId(), GAME_MODE_CLOSED);
	m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Established);
	m_gameSessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
}

void
ServerLobbyThread::InternalRemovePlayer(unsigned playerId, unsigned errorCode)
{
	boost::shared_ptr<SessionData> session = m_sessionManager.GetSessionByUniquePlayerId(playerId, true);
	if (session)
		SessionError(session, errorCode);
	else {
		// Remove player from game.
		boost::shared_ptr<SessionData> session = m_gameSessionManager.GetSessionByUniquePlayerId(playerId);
		if (session) {
			boost::shared_ptr<ServerGame> tmpGame = session->GetGame();
			if (tmpGame) {
				tmpGame->RemovePlayer(playerId, errorCode);
			}
		}
	}
}

void
ServerLobbyThread::InternalMutePlayerInGame(unsigned playerId)
{
	boost::shared_ptr<SessionData> session = m_gameSessionManager.GetSessionByUniquePlayerId(playerId);
	if (session) {
		boost::shared_ptr<ServerGame> tmpGame = session->GetGame();
		if (tmpGame) {
			tmpGame->MutePlayer(playerId, true);
		}
	}
}

void
ServerLobbyThread::InternalResubscribeMsg(boost::shared_ptr<SessionData> session)
{
	if (!session->WantsLobbyMsg()) {
		session->SetWantsLobbyMsg();
		SendPlayerList(session);
		SendGameList(session);
		// Send new statistics information.
		/*		boost::shared_ptr<NetPacket> packet(new NetPacket(NetPacket::Alloc));
				packet->GetMsg()->present = PokerTHMessage_PR_statisticsMessage;
				StatisticsMessage_t *netStatistics = &packet->GetMsg()->choice.statisticsMessage;

				StatisticsData_t *data = (StatisticsData_t *)calloc(1, sizeof(struct StatisticsData));
				data->statisticsType = statisticsType_statNumberOfPlayers;
				data->statisticsValue = m_sessionManager.GetRawSessionCount() + m_gameSessionManager.GetRawSessionCount();
				ASN_SEQUENCE_ADD(&netStatistics->statisticsData.list, data);

				GetSender().Send(session, packet);*/
	}
}

void
ServerLobbyThread::HandleReAddedSession(boost::shared_ptr<SessionData> session)
{
	// Remove session from game session list.
	m_gameSessionManager.RemoveSession(session->GetId());

	if (m_sessionManager.GetRawSessionCount() <= SERVER_MAX_NUM_LOBBY_SESSIONS) {
		// Set state (back) to established.
		session->SetState(SessionData::Established);
		session->SetGame(boost::shared_ptr<ServerGame>());
		// Reset timers when returning to lobby - prevents stale timeouts from
		// the original connection time killing long-lived sessions.
		// Explicitly set the lobby timeout (20 min) because the session may
		// still carry the shorter in-game timeout.
		session->StartTimerActivityTimeout(SERVER_SESSION_ACTIVITY_TIMEOUT_SEC, SERVER_TIMEOUT_WARNING_REMAINING_SEC);
		session->ResetGlobalTimeout();
		// Add session to lobby list.
		m_sessionManager.AddSession(session);
		DeliverPendingPrivateMessages(session);
	} else {
		// Gracefully close this session.
		SessionError(session, ERR_NET_SERVER_FULL);
	}
}

ServerLobbyThread::PendingPmResult
ServerLobbyThread::QueuePendingPrivateMessage(boost::shared_ptr<PlayerData> sender, DB_id targetDBId, const std::string &text)
{
	// Guests and servers without a database have no db id.
	const DB_id senderDBId = sender->GetDBId();
	if (!m_pendingPmLoaded || senderDBId == DB_ID_INVALID || targetDBId == DB_ID_INVALID)
		return PendingPmUnavailable;

	RemoveExpiredPendingPrivateMessages();

	// Counted by db id, so that logging in again does not reset the limits.
	unsigned toTarget = 0, fromSender = 0, fromSenderToTarget = 0;
	for (const PendingPrivateMessageMap::value_type &entry : m_pendingPrivateMessages) {
		if (entry.first == targetDBId)
			toTarget = static_cast<unsigned>(entry.second.size());
		for (const PendingPrivateMessage &msg : entry.second) {
			if (msg.sender->GetDBId() == senderDBId) {
				++fromSender;
				if (entry.first == targetDBId)
					++fromSenderToTarget;
			}
		}
	}
	if (fromSenderToTarget >= SERVER_MAX_PENDING_PM_PER_SENDER || toTarget >= SERVER_MAX_PENDING_PM_PER_TARGET
			|| fromSender >= SERVER_MAX_PENDING_PM_FROM_SENDER)
		return PendingPmLimit;

	PendingPrivateMessage msg;
	msg.id = m_nextPendingPmId++;
	msg.sender = sender;
	msg.text = text;
	msg.queuedAt = std::chrono::steady_clock::now();
	m_pendingPrivateMessages[targetDBId].push_back(msg);
	m_database->StorePendingPrivateMessage(msg.id, targetDBId, senderDBId, text);
	return PendingPmQueued;
}

bool
ServerLobbyThread::RequestOfflinePrivateMessage(boost::shared_ptr<SessionData> sender, const std::string &targetName, const std::string &text)
{
	if (!m_pendingPmLoaded || sender->GetPlayerData()->GetDBId() == DB_ID_INVALID)
		return false;
	PendingPmNameLookup lookup;
	lookup.sender = sender;
	lookup.targetName = targetName;
	lookup.text = text;
	const unsigned requestId = ++m_curPendingPmLookupId;
	m_pendingPmLookups[requestId] = lookup;
	m_database->AsyncQueryPlayerIdByName(requestId, targetName);
	return true;
}

void
ServerLobbyThread::HandlePlayerIdByName(unsigned requestId, DB_id playerId)
{
	std::map<unsigned, PendingPmNameLookup>::iterator pos = m_pendingPmLookups.find(requestId);
	if (pos == m_pendingPmLookups.end())
		return;
	const PendingPmNameLookup lookup = pos->second;
	m_pendingPmLookups.erase(pos);
	boost::shared_ptr<SessionData> sender = lookup.sender.lock();
	if (!sender || !sender->GetPlayerData() || sender->GetState() == SessionData::Closed)
		return;

	PendingPmResult result = PendingPmUnavailable;
	if (playerId != DB_ID_INVALID && playerId != sender->GetPlayerData()->GetDBId())
		result = QueuePendingPrivateMessage(sender->GetPlayerData(), playerId, lookup.text);

	if (result == PendingPmQueued) {
		// The player may have logged in while the name was looked up.
		boost::shared_ptr<SessionData> target = GetSessionByDBId(playerId);
		if (target && (target->GetState() & (SessionData::Established | SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting))
				&& IsOutsideRunningGame(target))
			DeliverPendingPrivateMessages(target);
	} else if (result == PendingPmLimit) {
		SendPrivateChatLimitReject(sender, lookup.text, 0, lookup.targetName);
	} else {
		// No such account (or a guest name).
		boost::shared_ptr<NetPacket> packet(new NetPacket);
		packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatRejectMessage);
		ChatRejectMessage *netReject = packet->GetMsg()->mutable_chatrejectmessage();
		netReject->set_chattext(lookup.text);
		GetSender().Send(sender, packet);
	}
}

void
ServerLobbyThread::SendPrivateChatLimitReject(boost::shared_ptr<SessionData> sender, const std::string &text, unsigned targetPlayerId, const std::string &targetName)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatRejectMessage);
	ChatRejectMessage *netReject = packet->GetMsg()->mutable_chatrejectmessage();
	netReject->set_chattext(text);
	netReject->set_rejectreason(ChatRejectMessage::rejectReasonPendingLimit);
	netReject->set_targetplayerid(targetPlayerId);
	netReject->set_targetplayername(targetName);
	GetSender().Send(sender, packet);
}

void
ServerLobbyThread::HandlePendingPrivateMessagesLoaded(const std::list<DBPendingPrivateMessage> &messages)
{
	if (m_pendingPmLoaded)
		return;

	// One player data per sender. The sender is offline right now as far as
	// the lobby knows - the delivery uses the session data instead once the
	// sender is online.
	std::map<DB_id, boost::shared_ptr<PlayerData> > senders;
	const std::chrono::steady_clock::time_point now = std::chrono::steady_clock::now();
	unsigned count = 0;
	for (const DBPendingPrivateMessage &stored : messages) {
		// Continue after the highest id, even of the rows dropped below.
		m_nextPendingPmId = std::max(m_nextPendingPmId, stored.id + 1);
		// The sender account is gone, or the message expired.
		if (stored.senderName.empty() || stored.ageSec >= SERVER_PENDING_PM_MAX_AGE_SEC)
			continue;
		boost::shared_ptr<PlayerData> &sender = senders[stored.senderId];
		if (!sender) {
			sender.reset(new PlayerData(GetNextUniquePlayerId(), 0, PLAYER_TYPE_HUMAN, PLAYER_RIGHTS_NORMAL, false));
			sender->SetName(stored.senderName);
			sender->SetDBId(stored.senderId);
			sender->SetCountry(stored.senderCountry);
		}
		PendingPrivateMessage msg;
		msg.id = stored.id;
		msg.sender = sender;
		msg.text = stored.text;
		msg.queuedAt = now - std::chrono::seconds(stored.ageSec);
		m_pendingPrivateMessages[stored.recipientId].push_back(msg);
		++count;
	}
	m_pendingPmLoaded = true;
	LOG_MSG("Held back private messages enabled, " << count << " waiting.");

	// Whoever is online already gets theirs now.
	for (SessionManager *manager : {&m_sessionManager, &m_gameSessionManager}) {
		for (const boost::shared_ptr<SessionData> &session : manager->GetAllSessions()) {
			if ((session->GetState() & (SessionData::Established | SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting))
					&& IsOutsideRunningGame(session))
				DeliverPendingPrivateMessages(session);
		}
	}
}

bool
ServerLobbyThread::IsOutsideRunningGame(boost::shared_ptr<SessionData> session)
{
	boost::shared_ptr<ServerGame> tmpGame = session->GetGame();
	return !tmpGame || !tmpGame->IsRunning();
}

void
ServerLobbyThread::DeliverPendingPrivateMessages(boost::shared_ptr<SessionData> target)
{
	if (!target->GetPlayerData() || target->GetPlayerData()->GetDBId() == 0)
		return;
	PendingPrivateMessageMap::iterator pos = m_pendingPrivateMessages.find(target->GetPlayerData()->GetDBId());
	if (pos == m_pendingPrivateMessages.end())
		return;
	std::deque<PendingPrivateMessage> pending;
	pending.swap(pos->second);
	m_pendingPrivateMessages.erase(pos);

	// Right after the login the client does not know its own name yet, and the
	// QML client only opens the inbox of the account with it - a message
	// arriving earlier would be dropped from the inbox again.
	GetSender().Send(target, CreateNetPacketPlayerInfoReply(target->GetPlayerData()->GetUniqueId(), target->GetPlayerData()));

	const std::chrono::steady_clock::time_point now = std::chrono::steady_clock::now();
	unsigned long long lastId = 0;
	for (const PendingPrivateMessage &msg : pending) {
		lastId = std::max(lastId, msg.id);
		if (now - msg.queuedAt >= std::chrono::seconds(SERVER_PENDING_PM_MAX_AGE_SEC))
			continue;
		// The sender may have logged in again since (new player id) or left.
		boost::shared_ptr<PlayerData> sender = msg.sender;
		boost::shared_ptr<SessionData> senderSession = GetSessionByDBId(sender->GetDBId());
		if (senderSession && senderSession->GetPlayerData())
			sender = senderSession->GetPlayerData();

		// The receiver may not know the sender: joined while the receiver was
		// at the table, or already gone. Send the name along first, otherwise
		// the client drops the message.
		GetSender().Send(target, CreateNetPacketPlayerInfoReply(sender->GetUniqueId(), sender));

		boost::shared_ptr<NetPacket> packet(new NetPacket);
		packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatMessage);
		ChatMessage *netChat = packet->GetMsg()->mutable_chatmessage();
		netChat->set_chattype(ChatMessage::chatTypePrivate);
		netChat->set_playerid(sender->GetUniqueId());
		netChat->set_chattext(msg.text);
		GetSender().Send(target, packet);
	}
	m_database->DeletePendingPrivateMessages(target->GetPlayerData()->GetDBId(), lastId);
}

void
ServerLobbyThread::RemoveExpiredPendingPrivateMessages()
{
	// Messages are queued in order, so the expired ones are at the front.
	const std::chrono::steady_clock::time_point now = std::chrono::steady_clock::now();
	PendingPrivateMessageMap::iterator i = m_pendingPrivateMessages.begin();
	while (i != m_pendingPrivateMessages.end()) {
		while (!i->second.empty() && now - i->second.front().queuedAt >= std::chrono::seconds(SERVER_PENDING_PM_MAX_AGE_SEC))
			i->second.pop_front();
		if (i->second.empty())
			i = m_pendingPrivateMessages.erase(i);
		else
			++i;
	}
}

boost::shared_ptr<SessionData>
ServerLobbyThread::GetSessionByDBId(DB_id dbId) const
{
	for (const SessionManager *manager : {&m_sessionManager, &m_gameSessionManager}) {
		for (const boost::shared_ptr<SessionData> &session : manager->GetAllSessions()) {
			if (session->GetPlayerData() && session->GetPlayerData()->GetDBId() == dbId
					&& session->GetState() != SessionData::Closed)
				return session;
		}
	}
	return boost::shared_ptr<SessionData>();
}

void
ServerLobbyThread::SessionTimeoutWarning(boost::shared_ptr<SessionData> session, unsigned remainingSec)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_TimeoutWarningMessage);
	TimeoutWarningMessage *netWarning = packet->GetMsg()->mutable_timeoutwarningmessage();
	netWarning->set_timeoutreason(TimeoutWarningMessage::timeoutNoDataReceived);
	netWarning->set_remainingseconds(remainingSec);
	GetSender().Send(session, packet);

	// Do NOT mark the player as inactive here. This is just a WARNING -
	// the player still has remainingSec seconds to respond. Marking them
	// inactive immediately causes the "ghost player" bug where a player
	// who is still connected but idle (e.g., waiting between hands) gets
	// treated as disconnected. The actual deactivation happens in
	// SessionError/TimerSessionTimeout if the player truly times out,
	// and RemoveDisconnectedPlayers() handles cleanup between hands.
}

void
ServerLobbyThread::SessionError(boost::shared_ptr<SessionData> session, int errorCode)
{
	if (session) {
		// For in-game session timeouts, kick the player from the game and
		// move them back to the lobby instead of fully disconnecting them.
		// Using KickPlayer ensures:
		//   - MarkPlayerAsKicked → setIsKicked(true) + setMyGuid("") → no rejoin
		//   - MoveSessionToLobby with NTF_NET_REMOVED_KICKED → other clients
		//     receive GamePlayerLeftMessage with leftKicked
		//   - RemovedFromGameMessage with kickedFromGame sent to the player
		//   - RemoveDisconnectedPlayers will zero cash (isKicked is true)
		if (errorCode == ERR_NET_SESSION_TIMED_OUT) {
			boost::shared_ptr<ServerGame> game = session->GetGame();
			if (game && session->GetPlayerData()) {
				LOG_MSG("Player \"" << session->GetPlayerData()->GetName() << "\" session #" << session->GetId()
						<< " inactive for " << SERVER_INGAME_ACTIVITY_TIMEOUT_SEC << "s in game " << game->GetId() << " - kicking.");
				game->KickPlayer(session->GetPlayerData()->GetUniqueId());
				return;
			}
		}

		if (errorCode == ERR_NET_PLAYER_KICKED || errorCode == ERR_NET_SESSION_TIMED_OUT) {
			if (session->GetGame() && session->GetPlayerData()) {
				session->GetGame()->MarkPlayerAsKicked(session->GetPlayerData()->GetUniqueId());
			}
		}

		SendError(session, errorCode);
		CloseSession(session);
	}
}

void
ServerLobbyThread::SendError(boost::shared_ptr<SessionData> s, int errorCode)
{
	LOG_VERBOSE("Sending error code " << errorCode << " to session #" << s->GetId() << ".");
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ErrorMessage);
	ErrorMessage *netError = packet->GetMsg()->mutable_errormessage();
	netError->set_errorreason(NetPacket::GameErrorToNetError(errorCode));
	GetSender().Send(s, packet);
}

void
ServerLobbyThread::SendJoinGameFailed(boost::shared_ptr<SessionData> s, unsigned gameId, int reason)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_JoinGameFailedMessage);
	JoinGameFailedMessage *netJoinFailed = packet->GetMsg()->mutable_joingamefailedmessage();
	netJoinFailed->set_gameid(gameId);

	switch (reason) {
	case NTF_NET_JOIN_GAME_FULL :
		netJoinFailed->set_joingamefailurereason(JoinGameFailedMessage::gameIsFull);
		break;
	case NTF_NET_JOIN_ALREADY_RUNNING :
		netJoinFailed->set_joingamefailurereason(JoinGameFailedMessage::gameIsRunning);
		break;
	case NTF_NET_JOIN_INVALID_PASSWORD :
		netJoinFailed->set_joingamefailurereason(JoinGameFailedMessage::invalidPassword);
		break;
	case NTF_NET_JOIN_GUEST_FORBIDDEN :
		netJoinFailed->set_joingamefailurereason(JoinGameFailedMessage::notAllowedAsGuest);
		break;
	case NTF_NET_JOIN_NOT_INVITED :
		netJoinFailed->set_joingamefailurereason(JoinGameFailedMessage::notInvited);
		break;
	case NTF_NET_JOIN_GAME_NAME_IN_USE :
		netJoinFailed->set_joingamefailurereason(JoinGameFailedMessage::gameNameInUse);
		break;
	case NTF_NET_JOIN_GAME_BAD_NAME :
		netJoinFailed->set_joingamefailurereason(JoinGameFailedMessage::badGameName);
		break;
	case NTF_NET_JOIN_INVALID_SETTINGS :
		netJoinFailed->set_joingamefailurereason(JoinGameFailedMessage::invalidSettings);
		break;
	case NTF_NET_JOIN_IP_BLOCKED :
		netJoinFailed->set_joingamefailurereason(JoinGameFailedMessage::ipAddressBlocked);
		break;
	case NTF_NET_JOIN_REJOIN_FAILED :
		netJoinFailed->set_joingamefailurereason(JoinGameFailedMessage::rejoinFailed);
		break;
	case NTF_NET_JOIN_NO_SPECTATORS :
		netJoinFailed->set_joingamefailurereason(JoinGameFailedMessage::noSpectatorsAllowed);
		break;
	default :
		netJoinFailed->set_joingamefailurereason(JoinGameFailedMessage::invalidGame);
		break;
	}
	GetSender().Send(s, packet);
}

void
ServerLobbyThread::SendPlayerList(boost::shared_ptr<SessionData> s)
{
	// Retrieve all player ids.
	PlayerIdList idList(m_sessionManager.GetPlayerIdList(SessionData::Established));
	PlayerIdList gameIdList(m_gameSessionManager.GetPlayerIdList(SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting));
	idList.splice(idList.begin(), gameIdList);
	// Leave out the hidden service accounts.
	for (const char *hidden : HIDDEN_LOBBY_ACCOUNTS) {
		boost::shared_ptr<SessionData> hiddenSession(m_sessionManager.GetSessionByPlayerName(hidden));
		if (!hiddenSession)
			hiddenSession = m_gameSessionManager.GetSessionByPlayerName(hidden);
		if (hiddenSession && hiddenSession->GetPlayerData())
			idList.remove(hiddenSession->GetPlayerData()->GetUniqueId());
	}
	// Send all player ids to client.
	PlayerIdList::const_iterator i = idList.begin();
	PlayerIdList::const_iterator end = idList.end();
	while (i != end) {
		GetSender().Send(s, CreateNetPacketPlayerListNew(*i));
		++i;
	}
}

void
ServerLobbyThread::SendGameList(boost::shared_ptr<SessionData> s)
{
	GameMap::const_iterator game_i = m_gameMap.begin();
	GameMap::const_iterator game_end = m_gameMap.end();
	while (game_i != game_end) {
		const ServerGame &game = *game_i->second;
		GetSender().Send(s, CreateNetPacketGameListNew(game));

		// A native protocol packet is limited to MAX_PACKET_SIZE. Send existing
		// spectators individually instead of growing GameListNew past that
		// limit. This also keeps PlayerInfoRequestMessage batches small.
		PlayerIdList spectatorIds = game.GetSpectatorIdList();
		for (PlayerIdList::const_iterator id = spectatorIds.begin(); id != spectatorIds.end(); ++id) {
			boost::shared_ptr<NetPacket> packet(new NetPacket);
			packet->GetMsg()->set_messagetype(PokerTHMessage::Type_GameListSpectatorJoinedMessage);
			GameListSpectatorJoinedMessage *message = packet->GetMsg()->mutable_gamelistspectatorjoinedmessage();
			message->set_gameid(game.GetId());
			message->set_playerid(*id);
			GetSender().Send(s, packet);
		}
		++game_i;
	}
}

void
ServerLobbyThread::UpdateStatisticsNumberOfPlayers()
{
	ServerStats stats;
	// Get all logged-in sessions and all sessions within a game.
	unsigned hiddenInLobby, hiddenInGame;
	CountHiddenLobbyAccounts(hiddenInLobby, hiddenInGame);
	unsigned curNumberOfPlayersOnServer = m_sessionManager.GetSessionCountWithState(SessionData::Established) + m_gameSessionManager.GetRawSessionCount()
										  - hiddenInLobby - hiddenInGame;
	{
		boost::mutex::scoped_lock lock(m_statMutex);
		if (curNumberOfPlayersOnServer != m_statData.numberOfPlayersOnServer) {
			m_statData.numberOfPlayersOnServer = stats.numberOfPlayersOnServer = curNumberOfPlayersOnServer;
			if (curNumberOfPlayersOnServer > m_statData.maxPlayersLoggedIn)
				m_statData.maxPlayersLoggedIn = curNumberOfPlayersOnServer;
			m_statDataChanged = true;
		}
	}
	// Do not send other stats than number of players for now.
	//BroadcastStatisticsUpdate(stats);
}

void
ServerLobbyThread::CountHiddenLobbyAccounts(unsigned &inLobby, unsigned &inGame) const
{
	inLobby = inGame = 0;
	for (const char *hidden : HIDDEN_LOBBY_ACCOUNTS) {
		// Only count what the totals count as well, so that subtracting
		// cannot go below zero: established lobby sessions, any game session.
		boost::shared_ptr<SessionData> lobbySession(m_sessionManager.GetSessionByPlayerName(hidden));
		if (lobbySession && lobbySession->GetState() == SessionData::Established)
			++inLobby;
		else if (m_gameSessionManager.GetSessionByPlayerName(hidden))
			++inGame;
	}
}

void
ServerLobbyThread::UpdateLiveStats()
{
	// Same two counters the "players on server" figure is built from, see
	// UpdateStatisticsNumberOfPlayers(): sessions waiting in the lobby plus
	// those which moved on into a game. Counted here rather than read from
	// m_statData so that the waiting count and the total cannot disagree -
	// they come from the same look at the session managers.
	unsigned hiddenInLobby, hiddenInGame;
	CountHiddenLobbyAccounts(hiddenInLobby, hiddenInGame);
	unsigned playersWaiting = m_sessionManager.GetSessionCountWithState(SessionData::Established) - hiddenInLobby;
	unsigned playersOnline = playersWaiting + m_gameSessionManager.GetRawSessionCount() - hiddenInGame;
	unsigned tablesRunning;
	{
		boost::mutex::scoped_lock lock(m_statMutex);
		// All open games, which is what the lobby game list shows - a table
		// which is still filling up is a table too.
		tablesRunning = m_statData.numberOfGamesOpen;
	}
	m_database->UpdateLiveStats(playersOnline, tablesRunning, playersWaiting);
}

void
ServerLobbyThread::BroadcastStatisticsUpdate(const ServerStats &stats)
{
	if (stats.numberOfPlayersOnServer) {
		boost::shared_ptr<NetPacket> packet(new NetPacket);
		packet->GetMsg()->set_messagetype(PokerTHMessage::Type_StatisticsMessage);
		StatisticsMessage *netStatistics = packet->GetMsg()->mutable_statisticsmessage();

		StatisticsMessage::StatisticsData *data = netStatistics->add_statisticsdata();
		data->set_statisticstype(StatisticsMessage::StatisticsData::statNumberOfPlayers);
		unsigned hiddenInLobby, hiddenInGame;
		CountHiddenLobbyAccounts(hiddenInLobby, hiddenInGame);
		data->set_statisticsvalue(m_sessionManager.GetRawSessionCount() + m_gameSessionManager.GetRawSessionCount()
								  - hiddenInLobby - hiddenInGame);

		m_sessionManager.SendLobbyMsgToAllSessions(GetSender(), packet, SessionData::Established);
		// Use SendToAllSessions for game sessions to bypass WantsLobbyMsg check.
		// Players in-game unsubscribe from lobby messages, but still need the
		// heartbeat stats for connection monitoring.
		m_gameSessionManager.SendToAllSessions(GetSender(), packet, SessionData::Game | SessionData::Spectating | SessionData::SpectatorWaiting);
	}
}

void
ServerLobbyThread::ReadStatisticsFile()
{
	ifstream i(m_statisticsFileName.c_str(), ios_base::in);

	if (!i.fail() && !i.eof()) {
		boost::mutex::scoped_lock lock(m_statMutex);
		do {
			string statisticsType;
			unsigned statisticsValue;
			i >> statisticsType;
			i >> statisticsValue;
			if (statisticsType == SERVER_STATISTICS_STR_TOTAL_PLAYERS)
				m_statData.totalPlayersEverLoggedIn = statisticsValue;
			else if (statisticsType == SERVER_STATISTICS_STR_TOTAL_GAMES)
				m_statData.totalGamesEverCreated = statisticsValue;
			else if (statisticsType == SERVER_STATISTICS_STR_MAX_PLAYERS)
				m_statData.maxPlayersLoggedIn = statisticsValue;
			else if (statisticsType == SERVER_STATISTICS_STR_MAX_GAMES)
				m_statData.maxGamesOpen = statisticsValue;
			// Other statistics are non-persistent and are not read.
		} while (!i.fail() && !i.eof());
		m_statDataChanged = false;
	}
}

void
ServerLobbyThread::TimerSaveStatisticsFile(const boost::system::error_code &ec)
{
	if (!ec) {
		LOG_VERBOSE("Saving statistics.");
		boost::mutex::scoped_lock lock(m_statMutex);
		if (m_statDataChanged) {
			ofstream o(m_statisticsFileName.c_str(), ios_base::out | ios_base::trunc);
			if (!o.fail()) {
				o << SERVER_STATISTICS_STR_TOTAL_PLAYERS " " << m_statData.totalPlayersEverLoggedIn << endl;
				o << SERVER_STATISTICS_STR_TOTAL_GAMES " " << m_statData.totalGamesEverCreated << endl;
				o << SERVER_STATISTICS_STR_MAX_PLAYERS " " << m_statData.maxPlayersLoggedIn << endl;
				o << SERVER_STATISTICS_STR_MAX_GAMES " " << m_statData.maxGamesOpen << endl;
				o << SERVER_STATISTICS_STR_CUR_PLAYERS " " << m_statData.numberOfPlayersOnServer << endl;
				o << SERVER_STATISTICS_STR_CUR_GAMES " " << m_statData.numberOfGamesOpen << endl;
				m_statDataChanged = false;
			}
		}
		// Broadcast current stats to all clients as heartbeat
		ServerStats heartbeatStats;
		heartbeatStats.numberOfPlayersOnServer = m_statData.numberOfPlayersOnServer;
		lock.unlock();
		BroadcastStatisticsUpdate(heartbeatStats);

		// Refresh the live snapshot the website reads. Written on every tick
		// and not throttled to a full minute: the reader treats the row as
		// stale after a couple of minutes, and at this interval an extra
		// condition would only push the writes to 90 s apart.
		UpdateLiveStats();

		// Restart timer
		m_saveStatisticsTimer.expires_after(seconds(SERVER_SAVE_STATISTICS_INTERVAL_SEC));
		m_saveStatisticsTimer.async_wait(
			boost::bind(
				&ServerLobbyThread::TimerSaveStatisticsFile, shared_from_this(), boost::asio::placeholders::error));
	}
}

ServerCallback &
ServerLobbyThread::GetCallback()
{
	return m_gui;
}

InternalServerCallback &
ServerLobbyThread::GetSenderCallback()
{
	assert(m_internalServerCallback.get());
	return *m_internalServerCallback;
}

GuiInterface &
ServerLobbyThread::GetGui()
{
	return m_gui;
}

unsigned
ServerLobbyThread::GetPlayerId(const string &name) const
{
	unsigned playerId = 0;

	boost::shared_ptr<SessionData> tmpSession(m_sessionManager.GetSessionByPlayerName(name));

	if (!tmpSession)
		tmpSession = m_gameSessionManager.GetSessionByPlayerName(name);

	if (tmpSession && tmpSession->GetPlayerData())
		playerId = tmpSession->GetPlayerData()->GetUniqueId();

	return playerId;
}

boost::shared_ptr<NetPacket>
ServerLobbyThread::CreateNetPacketPlayerListNew(unsigned playerId)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_PlayerListMessage);
	PlayerListMessage *netPlayerList = packet->GetMsg()->mutable_playerlistmessage();
	netPlayerList->set_playerid(playerId);
	netPlayerList->set_playerlistnotification(PlayerListMessage::playerListNew);
	return packet;
}

boost::shared_ptr<NetPacket>
ServerLobbyThread::CreateNetPacketPlayerInfoReply(unsigned playerId, boost::shared_ptr<PlayerData> tmpPlayer)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_PlayerInfoReplyMessage);
	PlayerInfoReplyMessage *netPlayerInfoReply = packet->GetMsg()->mutable_playerinforeplymessage();
	netPlayerInfoReply->set_playerid(playerId);

	if (tmpPlayer) {
		// Send player info to client.
		PlayerInfoReplyMessage::PlayerInfoData *data = netPlayerInfoReply->mutable_playerinfodata();

		data->set_playername(tmpPlayer->GetName());
		data->set_ishuman(tmpPlayer->GetType() == PLAYER_TYPE_HUMAN);
		data->set_playerrights(static_cast<NetPlayerInfoRights>(tmpPlayer->GetRights()));
		if (!tmpPlayer->GetCountry().empty()) {
			data->set_countrycode(tmpPlayer->GetCountry());
		}
		// The avatar type follows from the file name. If no file is
		// known it would be AVATAR_FILE_TYPE_UNKNOWN - and a value
		// outside NetAvatarType makes the required field fail at the
		// receiver, which renders the *entire* reply unreadable and
		// makes it be discarded without comment: the player would
		// stay as "#<id>" permanently in every client. So without a
		// valid type better to reply without an avatar - the clients
		// fetch avatars separately anyway. AvatarManager::AvatarFileToNetPackets
		// already has the same protection.
		if (!tmpPlayer->GetAvatarMD5().IsZero()) {
			const AvatarFileType avatarFileType =
				AvatarManager::GetAvatarFileType(tmpPlayer->GetAvatarFile());
			if (avatarFileType == AVATAR_FILE_TYPE_UNKNOWN) {
				LOG_ERROR("Player id " << playerId << " has an avatar hash but no usable avatar file (\""
						  << tmpPlayer->GetAvatarFile() << "\") - sending player info without avatar.");
			} else {
				PlayerInfoReplyMessage::PlayerInfoData::AvatarData *avatarData = data->mutable_avatardata();
				avatarData->set_avatartype(static_cast<NetAvatarType>(avatarFileType));
				avatarData->set_avatarhash(tmpPlayer->GetAvatarMD5().GetData(), MD5_DATA_SIZE);
			}
		}
	}
	// Unknown player id - do not set any data.
	return packet;
}

boost::shared_ptr<NetPacket>
ServerLobbyThread::CreateNetPacketPlayerListLeft(unsigned playerId)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_PlayerListMessage);
	PlayerListMessage *netPlayerList = packet->GetMsg()->mutable_playerlistmessage();
	netPlayerList->set_playerid(playerId);
	netPlayerList->set_playerlistnotification(PlayerListMessage::playerListLeft);
	return packet;
}

boost::shared_ptr<NetPacket>
ServerLobbyThread::CreateNetPacketGameListNew(const ServerGame &game)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_GameListNewMessage);
	GameListNewMessage *netGameList = packet->GetMsg()->mutable_gamelistnewmessage();
	netGameList->set_gameid(game.GetId());
	netGameList->set_adminplayerid(game.GetAdminPlayerId());
	netGameList->set_gamemode(game.IsRunning() ? netGameStarted : netGameCreated);
	NetPacket::SetGameData(game.GetGameData(), *netGameList->mutable_gameinfo());
	netGameList->mutable_gameinfo()->set_gamename(game.GetName());
	netGameList->set_isprivate(game.IsPasswordProtected());

	PlayerIdList tmpList = game.GetPlayerIdList();
	PlayerIdList::const_iterator i = tmpList.begin();
	PlayerIdList::const_iterator end = tmpList.end();
	while (i != end) {
		netGameList->add_playerids(*i);
		++i;
	}

	return packet;
}

boost::shared_ptr<NetPacket>
ServerLobbyThread::CreateNetPacketGameListUpdate(unsigned gameId, GameMode mode)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_GameListUpdateMessage);
	GameListUpdateMessage *netGameList = packet->GetMsg()->mutable_gamelistupdatemessage();
	netGameList->set_gameid(gameId);
	netGameList->set_gamemode(static_cast<NetGameMode>(mode));
	return packet;
}

u_int32_t
ServerLobbyThread::GetRejoinGameIdForPlayer(const std::string &playerName, const std::string &guid, unsigned &outPlayerUniqueId)
{
	u_int32_t retGameId = 0;
	if (!guid.empty()) {
		GameMap::iterator i = m_gameMap.begin();
		GameMap::iterator end = m_gameMap.end();
		while (i != end) {
			boost::shared_ptr<ServerGame> tmpGame = i->second;
			boost::shared_ptr<PlayerInterface> tmpPlayer = tmpGame->GetPlayerInterfaceFromGame(playerName);
			if (tmpPlayer && tmpPlayer->getMyGuid() == guid && tmpPlayer->getMyCash() > 0) {
				retGameId = tmpGame->GetId();
				outPlayerUniqueId = tmpPlayer->getMyUniqueID();
				break;
			}
			++i;
		}
	}
	return retGameId;
}

void
ServerLobbyThread::LogMissingRejoinOffer(boost::shared_ptr<SessionData> session)
{
	// Explain why a player who still has a seat in a running game is not
	// offered a rejoin - otherwise this is not visible in the log at all.
	const std::string &playerName = session->GetPlayerData()->GetName();
	const std::string &oldGuid = session->GetPlayerData()->GetOldGuid();
	GameMap::iterator i = m_gameMap.begin();
	GameMap::iterator end = m_gameMap.end();
	while (i != end) {
		boost::shared_ptr<ServerGame> tmpGame = i->second;
		if (tmpGame->IsRunning()) {
			boost::shared_ptr<PlayerInterface> tmpPlayer = tmpGame->GetPlayerInterfaceFromGame(playerName);
			if (tmpPlayer) {
				const char *reason;
				if (tmpPlayer->getMyCash() <= 0)
					reason = "no cash left";
				else if (tmpPlayer->getMyGuid().empty())
					reason = "seat released";
				else if (oldGuid.empty())
					reason = "client sent no previous session id";
				else
					reason = "previous session id does not match";
				LOG_MSG("No rejoin offer for player \"" << playerName << "\" session #" << session->GetId()
						<< " in game " << tmpGame->GetId() << ": " << reason << ".");
			}
		}
		++i;
	}
}
