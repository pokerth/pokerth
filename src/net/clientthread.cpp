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

#include <boost/asio.hpp>
#include <boost/asio/ssl.hpp>
#include <net/socket_helper.h>
#include <net/clientthread.h>
#include <net/clientstate.h>
#include <net/clientcontext.h>
#include <net/senderhelper.h>
#include <net/downloaderthread.h>
#include <net/clientexception.h>
#include <net/socket_msg.h>
#include <net/net_helper.h>
#include <net/asioreceivebuffer.h>
#include <net/tlspinning.h>
#include <core/avatarmanager.h>
#include <core/loghelper.h>
#include <algorithm>
#include <vector>
#include <clientenginefactory.h>
#include <game.h>
#include <log.h>
#include <qttoolsinterface.h>

#include <boost/lambda/lambda.hpp>
#include <boost/foreach.hpp>
#include <boost/filesystem.hpp>
#include <QDebug>
#include <sstream>
#include <fstream>
#include <memory>
#include <cassert>
#include <typeinfo>
#include <openssl/ssl.h>

#define TEMP_AVATAR_FILENAME	"avatar.tmp"
#define TEMP_GUID_FILENAME		"guid.tmp"
#define CLIENT_GUID_SIZE		16
#define CLIENT_AVATAR_LOOP_MSEC	100
// Together with MAX_AVATAR_FILE_SIZE, this bounds transfer data to 1920 KiB.
#define CLIENT_MAX_PENDING_AVATARS	64
#define CLIENT_AVATAR_TIMEOUT_SEC	60
#define CLIENT_SEND_LOOP_MSEC	50
// Connection watchdog: without a packet from the server for PROBE seconds
// a probe is sent, after STALLED seconds the GUI shows a notice, after DEAD
// seconds the connection is dropped. A gap of more than RESUME_GAP seconds
// between two watchdog ticks means the process was suspended.
#define CLIENT_WATCHDOG_LOOP_MSEC		1000
#define CLIENT_WATCHDOG_PROBE_SEC		5
#define CLIENT_WATCHDOG_STALLED_SEC		10
#define CLIENT_WATCHDOG_DEAD_SEC		30
#define CLIENT_WATCHDOG_RESUME_GAP_SEC	5

using namespace std;
using namespace boost::filesystem;
using boost::asio::ip::tcp;

#ifdef BOOST_ASIO_HAS_STD_CHRONO
using namespace std::chrono;
#else
using namespace boost::chrono;
#endif

ClientThread::ClientThread(GuiInterface &gui, AvatarManager &avatarManager, boost::shared_ptr<Log> myLog)
	: m_ioService(new boost::asio::io_context), m_clientLog(myLog), m_curState(NULL), m_gui(gui),
	  m_avatarManager(avatarManager), m_isServerSelected(false),
	  m_curGameId(0), m_curGameNum(1), m_guiPlayerId(0), m_spectating(false),
	  m_sessionEstablished(false), m_rejoinOfferedGameId(0),
	  m_stateTimer(*m_ioService), m_avatarTimer(*m_ioService),
	  m_watchdogTimer(*m_ioService), m_connectionStalled(false)
{
	m_context.reset(new ClientContext);
	myQtToolsInterface.reset(CreateQtToolsWrapper());
	m_senderHelper.reset(new SenderHelper(m_ioService));
}

ClientThread::~ClientThread()
{
}

void
ClientThread::Init(
	const string &serverAddress, const string &serverListUrl,
	const string &serverPassword,
	bool useServerList, unsigned serverPort,
	bool ipv6, bool sctp, bool tls,
	const string &avatarServerAddress, const string &playerName,
	const string &avatarFile, const string &cacheDir)
{
	if (IsRunning()) {
		assert(false);
		return;
	}

	ClientContext &context = GetContext();

	context.SetSctp(sctp);
	context.SetTls(tls);
	context.SetAddrFamily(ipv6 ? AF_INET6 : AF_INET);
	context.SetServerAddr(serverAddress);
	context.SetServerListUrl(serverListUrl);
	context.SetServerPassword(serverPassword);
	context.SetUseServerList(useServerList);
	context.SetServerPort(serverPort);
	context.SetAvatarServerAddr(avatarServerAddress);
	context.SetPlayerName(playerName);
	context.SetAvatarFile(avatarFile);
	context.SetCacheDir(cacheDir);

	ReadSessionGuidFromFile();
}

void
ClientThread::SetClientType(unsigned clientType)
{
	GetContext().SetClientType(clientType);
}

void
ClientThread::SignalTermination()
{
	Thread::SignalTermination();
	m_ioService->stop();
}

void
ClientThread::CloseSocket()
{
	try {
		if (m_context && m_context->GetSessionData()) {
			m_context->GetSessionData()->CloseSocketHandle();
		}
	} catch (...) {
		// Ignore errors during cleanup.
	}
}

void
ClientThread::SendKickPlayer(unsigned playerId)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_KickPlayerRequestMessage);
	KickPlayerRequestMessage *netKick = packet->GetMsg()->mutable_kickplayerrequestmessage();
	netKick->set_gameid(GetGameId());
	netKick->set_playerid(playerId);
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendLeaveCurrentGame()
{
	// NOTE: This runs in the GUI thread. Flushing the SQLite log synchronously
	// here can block the GUI on the SQLite file lock if the network thread is
	// flushing the same log at the same moment (e.g. an end-of-hand flush at
	// round end) -> the whole GUI freezes. So we POST the flush onto the
	// io_service instead: it then runs on the network/client thread, the same
	// thread that performs all regular logging, and the GUI thread never blocks.
	// The leave packet is posted afterwards; since the io_service is processed
	// in order on a single thread, the flush still completes before we leave.
	LOG_MSG("SendLeaveCurrentGame: ENTER gameId=" << GetGameId()
			<< " - posting log flush + leave to io_service");
	// Flush log before leaving game to ensure all data is written to SQLite.
	// Bind the shared_ptr so the Log stays alive until the handler runs.
	if (m_clientLog) {
		boost::asio::post(*m_ioService, boost::bind(&Log::flushLog, m_clientLog));
	}
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_LeaveGameRequestMessage);
	LeaveGameRequestMessage *netLeave = packet->GetMsg()->mutable_leavegamerequestmessage();
	netLeave->set_gameid(GetGameId());
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
	LOG_MSG("SendLeaveCurrentGame: flush + leave packet posted, returning to GUI");
}

void
ClientThread::SendStartEvent(bool fillUpWithCpuPlayers)
{
	// Warning: This function is called in the context of the GUI thread.
	// Create a network packet for the server start event.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_StartEventMessage);
	StartEventMessage *netStartEvent = packet->GetMsg()->mutable_starteventmessage();
	netStartEvent->set_starteventtype(StartEventMessage::startEvent);
	netStartEvent->set_gameid(GetGameId());
	netStartEvent->set_fillwithcomputerplayers(fillUpWithCpuPlayers);
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendPlayerAction()
{
	// Called on the GUI thread. Reading GetGame()->getCurrentHand() *here* races
	// with the network thread, which mutates the engine Hand in clientstate (hand
	// transitions). A transient null read used to make us silently drop the action
	// -> the packet was never sent and the game froze (server kept waiting for an
	// action the client thought it had made). Fix: only POST to the io_service;
	// the actual read+build+send happens in DoSendPlayerAction() on that thread,
	// i.e. the SAME thread that mutates the Hand -> a consistent, race-free view.
	// The local player's action was already set on the engine (setMyAction) before
	// this call, and asio::post establishes the happens-before so the io thread
	// sees it.
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::DoSendPlayerAction, shared_from_this()));
}

void
ClientThread::DoSendPlayerAction()
{
	// Runs on the io_service (network) thread.
	boost::shared_ptr<Game> curGame = GetGame();
	if (!curGame || !curGame->getCurrentHand()) {
		// Reached only if the hand/game is genuinely gone on the network thread
		// (the game really ended/we left). Dropping is correct here; this is no
		// longer the transient GUI-thread race that caused the freeze.
		LOG_ERROR("[SENDACTDROP] DoSendPlayerAction DROPPED - "
				  << (curGame ? "currentHand==null" : "game==null")
				  << " gameId=" << GetGameId()
				  << " -> game ended/transitioned, action not sent");
		return;
	}
	// Create a network packet containing the current player action.
	{
		boost::mutex::scoped_lock lock(m_pingDataMutex);
		m_pingData.StartPing();
	}
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_MyActionRequestMessage);
	MyActionRequestMessage *netMyAction = packet->GetMsg()->mutable_myactionrequestmessage();
	netMyAction->set_gameid(GetGameId());
	boost::shared_ptr<PlayerInterface> myPlayer = curGame->getSeatsList()->front();
	netMyAction->set_handnum(curGame->getCurrentHandID());
	netMyAction->set_gamestate(static_cast<NetGameState>(curGame->getCurrentHand()->getCurrentRound()));
	netMyAction->set_myaction(static_cast<NetPlayerAction>(myPlayer->getMyAction()));
	// Only send last bet if not fold/checked.
	if (myPlayer->getMyAction() != PLAYER_ACTION_FOLD && myPlayer->getMyAction() != PLAYER_ACTION_CHECK)
		netMyAction->set_myrelativebet(myPlayer->getMyLastRelativeSet());
	else
		netMyAction->set_myrelativebet(0);
	qDebug() << "[SENDACT] MyActionRequest -> server"
			 << "handnum=" << netMyAction->handnum()
			 << "gamestate=" << (int)netMyAction->gamestate()
			 << "(0=Pre,1=F,2=T,3=R)"
			 << "myaction=" << (int)netMyAction->myaction()
			 << "(1=FOLD,2=CHK,3=CALL,4=BET,5=RAISE,6=ALLIN)"
			 << "myrelativebet=" << (int)netMyAction->myrelativebet()
			 << "| local mySet=" << myPlayer->getMySet()
			 << "myCash=" << myPlayer->getMyCash()
			 << "myButton=" << myPlayer->getMyButton();
	// Already on the io_service thread -> send directly.
	SendSessionPacket(packet);
}

void
ClientThread::SendGameChatMessage(const std::string &msg)
{
	// Warning: This function is called in the context of the GUI thread.
	// Create a network packet containing the chat message.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatRequestMessage);
	ChatRequestMessage *netChat = packet->GetMsg()->mutable_chatrequestmessage();
	netChat->set_targetgameid(GetGameId());
	netChat->set_chattext(msg);

	// Just dump the packet.
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendLobbyChatMessage(const std::string &msg)
{
	// Warning: This function is called in the context of the GUI thread.
	// Create a network packet containing the chat message.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatRequestMessage);
	ChatRequestMessage *netChat = packet->GetMsg()->mutable_chatrequestmessage();
	netChat->set_chattext(msg);

	// Just dump the packet.
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendPrivateChatMessage(unsigned targetPlayerId, const std::string &msg)
{
	// Warning: This function is called in the context of the GUI thread.
	// Create a network packet containing the chat message.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatRequestMessage);
	ChatRequestMessage *netChat = packet->GetMsg()->mutable_chatrequestmessage();
	netChat->set_targetplayerid(targetPlayerId);
	netChat->set_chattext(msg);

	// Just dump the packet.
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendPrivateChatMessageToName(const std::string &targetPlayerName, const std::string &msg)
{
	// Warning: This function is called in the context of the GUI thread.
	// The player id 0 makes an older server reject the message instead of
	// taking it for lobby chat.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ChatRequestMessage);
	ChatRequestMessage *netChat = packet->GetMsg()->mutable_chatrequestmessage();
	netChat->set_targetplayerid(0);
	netChat->set_targetplayername(targetPlayerName);
	netChat->set_chattext(msg);

	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendJoinFirstGame(const std::string &password, bool autoLeave)
{
	// Warning: This function is called in the context of the GUI thread.
	// Create a network packet to request joining a game.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_JoinExistingGameMessage);
	JoinExistingGameMessage *netJoinGame = packet->GetMsg()->mutable_joinexistinggamemessage();
	netJoinGame->set_gameid(1);
	netJoinGame->set_autoleave(autoLeave);

	if (!password.empty()) {
		netJoinGame->set_password(password);
	}
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendJoinGame(unsigned gameId, const std::string &password, bool autoLeave, bool spectateOnly)
{
	// Warning: This function is called in the context of the GUI thread.
	// Create a network packet to request joining a game.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_JoinExistingGameMessage);
	JoinExistingGameMessage *netJoinGame = packet->GetMsg()->mutable_joinexistinggamemessage();
	netJoinGame->set_gameid(gameId);
	netJoinGame->set_autoleave(autoLeave);
	if (spectateOnly) {
		netJoinGame->set_spectateonly(true);
	}

	if (!password.empty()) {
		netJoinGame->set_password(password);
	}
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendRejoinGame(unsigned gameId, bool autoLeave)
{
	// Warning: This function is called in the context of the GUI thread.
	// Create a network packet to request rejoining a running game.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_RejoinExistingGameMessage);
	RejoinExistingGameMessage *netJoinGame = packet->GetMsg()->mutable_rejoinexistinggamemessage();
	netJoinGame->set_gameid(gameId);
	netJoinGame->set_autoleave(autoLeave);

	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendCreateGame(const GameData &gameData, const std::string &name, const std::string &password, bool autoLeave)
{
	// Warning: This function is called in the context of the GUI thread.
	// Create a network packet to request creating a new game.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_JoinNewGameMessage);
	JoinNewGameMessage *netJoinGame = packet->GetMsg()->mutable_joinnewgamemessage();
	netJoinGame->set_autoleave(autoLeave);
	NetGameInfo *gameInfo = netJoinGame->mutable_gameinfo();
	NetPacket::SetGameData(gameData, *gameInfo);
	gameInfo->set_gamename(name);

	if (!password.empty()) {
		netJoinGame->set_password(password);
	}
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendResetTimeout()
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ResetTimeoutMessage);
	packet->GetMsg()->mutable_resettimeoutmessage();
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendShowMyCards()
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ShowMyCardsRequestMessage);
	packet->GetMsg()->mutable_showmycardsrequestmessage();
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendInvitePlayerToCurrentGame(unsigned playerId)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_InvitePlayerToGameMessage);
	InvitePlayerToGameMessage *netInvite = packet->GetMsg()->mutable_inviteplayertogamemessage();
	netInvite->set_gameid(GetGameId());
	netInvite->set_playerid(playerId);
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendRejectGameInvitation(unsigned gameId, DenyGameInvitationReason reason)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_RejectGameInvitationMessage);
	RejectGameInvitationMessage *netReject = packet->GetMsg()->mutable_rejectgameinvitationmessage();
	netReject->set_gameid(gameId);
	netReject->set_myrejectreason(static_cast<RejectGameInvitationMessage::RejectGameInvReason>(reason));
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendReportAvatar(unsigned reportedPlayerId, const std::string &avatarHash)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ReportAvatarMessage);
	ReportAvatarMessage *netReport = packet->GetMsg()->mutable_reportavatarmessage();
	netReport->set_reportedplayerid(reportedPlayerId);
	MD5Buf tmpMD5;
	if (tmpMD5.FromString(avatarHash) && !tmpMD5.IsZero()) {
		netReport->set_reportedavatarhash(tmpMD5.GetData(), MD5_DATA_SIZE);

		boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
	}
}

void
ClientThread::SendReportGameName(unsigned reportedGameId)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_ReportGameMessage);
	ReportGameMessage *netReport = packet->GetMsg()->mutable_reportgamemessage();
	netReport->set_reportedgameid(reportedGameId);
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendAdminRemoveGame(unsigned removeGameId)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_AdminRemoveGameMessage);
	AdminRemoveGameMessage *netRemove = packet->GetMsg()->mutable_adminremovegamemessage();
	netRemove->set_removegameid(removeGameId);
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendAdminBanPlayer(unsigned playerId)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_AdminBanPlayerMessage);
	AdminBanPlayerMessage *netBan = packet->GetMsg()->mutable_adminbanplayermessage();
	netBan->set_banplayerid(playerId);
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::SendAdminGlobalNotice(const std::string &noticeText)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_AdminGlobalNoticeMessage);
	AdminGlobalNoticeMessage *netNotice = packet->GetMsg()->mutable_adminglobalnoticemessage();
	netNotice->set_noticetext(noticeText);
	boost::asio::post(*m_ioService, boost::bind(&ClientThread::SendSessionPacket, shared_from_this(), packet));
}

void
ClientThread::StartAsyncRead()
{
	GetContext().GetSessionData()->GetReceiveBuffer().StartAsyncRead(GetContext().GetSessionData());
}

void
ClientThread::CloseSession(boost::shared_ptr<SessionData> /*session*/)
{
	throw NetException(__FILE__, __LINE__, ERR_SOCK_CONN_RESET, 0);
}

void
ClientThread::HandlePacket(boost::shared_ptr<SessionData> /*session*/, boost::shared_ptr<NetPacket> packet)
{
	// Every packet proves that the connection is alive (see TimerConnectionWatchdog).
	m_lastReceiveTime = boost::asio::steady_timer::clock_type::now();
	if (m_connectionStalled) {
		m_connectionStalled = false;
		LOG_MSG("[WATCHDOG] Server responds again");
		GetCallback().SignalNetClientConnectionStalled(false);
	}
	GetState().HandlePacket(shared_from_this(), packet);
}

void
ClientThread::SelectServer(unsigned serverId)
{
	boost::mutex::scoped_lock lock(m_selectServerMutex);
	m_isServerSelected = true;
	m_selectedServerId = serverId;
}

void
ClientThread::SetLogin(const std::string &userName, const std::string &password, bool isGuest)
{
	boost::mutex::scoped_lock lock(m_loginDataMutex);
	m_loginData.userName = userName;
	m_loginData.password = password;
	m_loginData.isGuest = isGuest;
}

ServerInfo
ClientThread::GetServerInfo(unsigned serverId) const
{
	ServerInfo tmpInfo;
	boost::mutex::scoped_lock lock(m_serverInfoMapMutex);
	ServerInfoMap::const_iterator pos = m_serverInfoMap.find(serverId);
	if (pos != m_serverInfoMap.end()) {
		tmpInfo = pos->second;
	}
	return tmpInfo;
}

GameInfo
ClientThread::GetGameInfo(unsigned gameId) const
{
	GameInfo tmpInfo;
	boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
	GameInfoMap::const_iterator pos = m_gameInfoMap.find(gameId);
	if (pos != m_gameInfoMap.end()) {
		tmpInfo = pos->second;
	}
	return tmpInfo;
}

PlayerInfo
ClientThread::GetPlayerInfo(unsigned playerId) const
{
	PlayerInfo info;
	if (!GetCachedPlayerInfo(playerId, info)) {
		ostringstream name;
		name << "#" << playerId;

		info.playerName = name.str();
	}
	return info;
}

bool
ClientThread::GetPlayerIdFromName(const string &playerName, unsigned &playerId) const
{
	bool retVal = false;

	boost::mutex::scoped_lock lock(m_playerInfoMapMutex);
	PlayerInfoMap::const_reverse_iterator i = m_playerInfoMap.rbegin();
	PlayerInfoMap::const_reverse_iterator end = m_playerInfoMap.rend();

	while (i != end) {
		if (i->second.playerName == playerName) {
			playerId = i->first;
			retVal = true;
			break;
		}
		++i;
	}
	return retVal;
}

unsigned
ClientThread::GetGameIdOfPlayer(unsigned playerId) const
{
	unsigned gameId = 0; // Default: no game (invalid id).

	// Iterate through all games to find the player.
	boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
	GameInfoMap::const_iterator i = m_gameInfoMap.begin();
	GameInfoMap::const_iterator i_end = m_gameInfoMap.end();
	while (i != i_end) {
		PlayerIdList::const_iterator j = (*i).second.players.begin();
		PlayerIdList::const_iterator j_end = (*i).second.players.end();
		while (j != j_end) {
			if (playerId == *j) {
				gameId = (*i).first;
				break;
			}
			++j;
		}
		if (gameId)
			break;
		++i;
	}
	return gameId;
}

ClientCallback &
ClientThread::GetCallback()
{
	return m_gui;
}

GuiInterface &
ClientThread::GetGui()
{
	return m_gui;
}

boost::shared_ptr<Log>
ClientThread::GetClientLog()
{
	return m_clientLog;
}

AvatarManager &
ClientThread::GetAvatarManager()
{
	return m_avatarManager;
}

void
ClientThread::Main()
{
	// Main loop.
	try {
		InitAuthContext();
		// Start sub-threads.
		m_avatarDownloader.reset(new DownloaderThread);
		m_avatarDownloader->Run();
		SetState(CLIENT_INITIAL_STATE::Instance());
		RegisterTimers();

		m_ioService->run(); // Will only be aborted asynchronously.

	} catch (const PokerTHException &e) {
		// Flush any pending log data before handling the error
		// This ensures the current hand's data is written to SQLite
		// even during unexpected disconnects
		if (m_clientLog) {
			m_clientLog->flushLog();
		}

		// Close the session completely before handling the error
		if (GetContext().GetSessionData()) {
			try {
				GetContext().GetSessionData()->Close();
			} catch (...) {
				// Ignore any errors during cleanup
			}
		}

		// Delete the cached server list, as it may be outdated.
		path tmpServerListPath(GetCacheServerListFileName());
		if (exists(tmpServerListPath)) {
			remove(tmpServerListPath);
		}
		GetCallback().SignalNetClientError(e.GetErrorId(), e.GetOsErrorCode());
	}

	// Immediately close the socket so the server detects the disconnect
	// via its pending async_read (TCP FIN / RST).  Without this, the
	// socket would only be closed when the ClientThread shared_ptrs are
	// finally released, which may be delayed or may never happen if
	// Join() times out in terminateNetworkClient().
	CloseSocket();

	// The notice about a stalled connection is void with the connection -
	// on an error as well as on a regular termination.
	if (m_connectionStalled) {
		m_connectionStalled = false;
		GetCallback().SignalNetClientConnectionStalled(false);
	}

	// Set a state which does not do anything.
	SetState(CLIENT_FINAL_STATE::Instance());
	// Cancel timers.
	GetStateTimer().cancel();
	CancelTimers();
	m_tempAvatarMap.clear();
	m_pendingAvatarRequests.clear();
	// Terminate sub-threads.
	m_avatarDownloader->SignalTermination();
	m_avatarDownloader->Join(DOWNLOADER_THREAD_TERMINATE_TIMEOUT);

	ClearAuthContext();
}

void
ClientThread::RegisterTimers()
{
	m_avatarTimer.expires_after(milliseconds(CLIENT_AVATAR_LOOP_MSEC));
	m_avatarTimer.async_wait(
		boost::bind(
			&ClientThread::TimerCheckAvatarDownloads, shared_from_this(), boost::asio::placeholders::error));

	m_lastReceiveTime = m_lastWatchdogTick = boost::asio::steady_timer::clock_type::now();
	m_watchdogTimer.expires_after(milliseconds(CLIENT_WATCHDOG_LOOP_MSEC));
	m_watchdogTimer.async_wait(
		boost::bind(
			&ClientThread::TimerConnectionWatchdog, shared_from_this(), boost::asio::placeholders::error));
}

void
ClientThread::CancelTimers()
{
	m_avatarTimer.cancel();
	m_watchdogTimer.cancel();
}

void
ClientThread::InitAuthContext()
{
	m_authContext = NULL;
}

void
ClientThread::ClearAuthContext()
{
	// GSASL removed: nothing to clean up.
	m_authContext = NULL;
}

void
ClientThread::InitGame(bool rejoin, const PlayerIdList &seatIds)
{
	// Store current session guid, in case we need to rejoin the game.
	WriteSessionGuidToFile();

	// EngineFactory erstellen
	boost::shared_ptr<EngineFactory> factory(new ClientEngineFactory); // LocalEngine erstellen

	MapPlayerDataList();
	// Only players with a seat take part in the game. The list may contain more
	// players, e.g. somebody who is rejoining and still has the old id at the table.
	PlayerDataList seatedPlayers;
	BOOST_FOREACH(const boost::shared_ptr<PlayerData> &player, GetPlayerDataList()) {
		if (find(seatIds.begin(), seatIds.end(), player->GetUniqueId()) != seatIds.end())
			seatedPlayers.push_back(player);
	}
	if (seatedPlayers.size() != (unsigned)GetStartData().numberOfPlayers)
		throw ClientException(__FILE__, __LINE__, ERR_NET_INVALID_PLAYER_COUNT, 0);
	// Back in a game after a lost connection: the log continues its entry, and
	// the game keeps its number (this client thread counts from 1 again).
	int resumedGameNum = 0;
	if (m_clientLog) {
		vector<string> seatNames;
		BOOST_FOREACH(const boost::shared_ptr<PlayerData> &player, seatedPlayers) {
			// "#<id>": name not known yet, see CreatePlayerData().
			ostringstream unknownName;
			unknownName << "#" << player->GetUniqueId();
			seatNames.push_back(player->GetName() == unknownName.str() ? string() : player->GetName());
		}
		// Spectators record nothing, and they get the rejoin message as well.
		resumedGameNum = m_clientLog->prepareNetworkGame(IsSpectating() ? 0 : GetGameId(), rejoin, seatNames);
		if (resumedGameNum > 0) {
			// Players who are gone meanwhile are known from the old entry.
			vector<string>::const_iterator name = seatNames.begin();
			BOOST_FOREACH(const boost::shared_ptr<PlayerData> &player, seatedPlayers) {
				if (!name->empty())
					player->SetName(*name);
				++name;
			}
		}
	}
	if (resumedGameNum > 0)
		m_curGameNum = resumedGameNum;
	m_game.reset(new Game(&m_gui, factory, seatedPlayers, GetGameData(), GetStartData(), m_curGameNum++, m_clientLog.get()));
	m_game->setResumed(resumedGameNum > 0);
	// Initialize Minimum GUI speed.
	int minimumGuiSpeed = 1;
	if(GetGameData().delayBetweenHandsSec < 11) {
		minimumGuiSpeed = 12-GetGameData().delayBetweenHandsSec;
	}
	GetGui().initGui(minimumGuiSpeed);
	// Signal start of game to GUI.
	GetCallback().SignalNetClientGameStart(m_game);
}

void
ClientThread::SendSessionPacket(boost::shared_ptr<NetPacket> packet)
{
	// Put packets in a buffer until the session is established.
	if (IsSessionEstablished())
		GetSender().Send(GetContext().GetSessionData(), packet);
	else
		m_outPacketList.push_back(packet);
}

void
ClientThread::SendQueuedPackets()
{
	if (!m_outPacketList.empty()) {
		NetPacketList::iterator i = m_outPacketList.begin();
		NetPacketList::iterator end = m_outPacketList.end();

		while (i != end) {
			GetSender().Send(GetContext().GetSessionData(), *i);
			++i;
		}
		m_outPacketList.clear();
	}
}

void
ClientThread::RemoveCachedPlayerInfo(unsigned id)
{
	boost::mutex::scoped_lock lock(m_playerInfoMapMutex);
	m_playerInfoMap.erase(id);
}

bool
ClientThread::GetCachedPlayerInfo(unsigned id, PlayerInfo &info) const
{
	bool retVal = false;

	boost::mutex::scoped_lock lock(m_playerInfoMapMutex);
	PlayerInfoMap::const_iterator pos = m_playerInfoMap.find(id);
	if (pos != m_playerInfoMap.end()) {
		info = pos->second;
		retVal = true;
	}
	return retVal;
}

void
ClientThread::RequestPlayerInfo(unsigned id, bool requestAvatar)
{
	list<unsigned> idList;
	idList.push_back(id);
	RequestPlayerInfo(idList, requestAvatar);
}

void
ClientThread::RequestPlayerInfo(const list<unsigned> &idList, bool requestAvatar)
{
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_PlayerInfoRequestMessage);
	PlayerInfoRequestMessage *netPlayerInfo = packet->GetMsg()->mutable_playerinforequestmessage();
	BOOST_FOREACH(unsigned playerId, idList) {
		if (find(m_playerInfoRequestList.begin(), m_playerInfoRequestList.end(), playerId) == m_playerInfoRequestList.end()) {
			netPlayerInfo->add_playerid(playerId);
			m_playerInfoRequestList.push_back(playerId);
		}
		// Remember that we have to request an avatar.
		if (requestAvatar) {
			m_avatarShouldRequestList.push_back(playerId);
		}
	}
	if (netPlayerInfo->playerid_size() > 0) {
		GetSender().Send(GetContext().GetSessionData(), packet);
	}
}

void
ClientThread::SetPlayerInfo(unsigned id, const PlayerInfo &info)
{
	{
		boost::mutex::scoped_lock lock(m_playerInfoMapMutex);
		// Remove previous player entry with different id
		// for the same player name if it exists.
		// This can only be one entry, since every time a duplicate
		// name is added one is removed.
		// Only erase non computer player entries.
		if (info.playerName.substr(0, sizeof(SERVER_COMPUTER_PLAYER_NAME) - 1) != SERVER_COMPUTER_PLAYER_NAME) {
			PlayerInfoMap::iterator i = m_playerInfoMap.begin();
			PlayerInfoMap::iterator end = m_playerInfoMap.end();
			while (i != end) {
				if (i->first != id && i->second.playerName == info.playerName) {
					m_playerInfoMap.erase(i);
					break;
				}
				++i;
			}
		}
		m_playerInfoMap[id] = info;
	}

	// Update player data for current game.
	boost::shared_ptr<PlayerData> playerData(GetPlayerDataByUniqueId(id));
	if (playerData) {
		playerData->SetName(info.playerName);
		playerData->SetType(info.ptype);
		if (info.hasAvatar) {
			string avatarFile;
			if (GetAvatarManager().GetAvatarFileName(info.avatar, avatarFile)) {
				string utf8 = GetQtToolsInterface().stringToUtf8(avatarFile);
				playerData->SetAvatarFile(utf8);
			} else {
			}
		}
	}
	if (GetGame()) {
		boost::shared_ptr<PlayerInterface> clientPlayer(GetGame()->getPlayerByUniqueId(id));
		if (clientPlayer) {
			clientPlayer->setMyName(info.playerName);
			if (info.hasAvatar) {
				string avatarFile;
				if (GetAvatarManager().GetAvatarFileName(info.avatar, avatarFile)) {
					string utf8File = GetQtToolsInterface().stringToUtf8(avatarFile);
					clientPlayer->setMyAvatar(utf8File);
					GetGui().setPlayerAvatar(id, utf8File);
				} else {
				}
			}
		}
	}

	if (find(m_avatarShouldRequestList.begin(), m_avatarShouldRequestList.end(), id) != m_avatarShouldRequestList.end()) {
		m_avatarShouldRequestList.remove(id);
		// Retrieve avatar if needed.
		RetrieveAvatarIfNeeded(id, info);
	}

	// Remove it from the request list.
	m_playerInfoRequestList.remove(id);

	// Notify GUI
	GetCallback().SignalNetClientPlayerChanged(id, info.playerName);

}

void
ClientThread::SetUnknownPlayer(unsigned id)
{
	// Just remove it from the request list.
	m_playerInfoRequestList.remove(id);
	m_avatarShouldRequestList.remove(id);
	LOG_ERROR("Server reported unknown player id: " << id);
}

void
ClientThread::SetNewGameAdmin(unsigned id)
{
	// Update player data for current game.
	boost::shared_ptr<PlayerData> playerData = GetPlayerDataByUniqueId(id);
	if (playerData.get()) {
		playerData->SetGameAdmin(true);
		GetCallback().SignalNetClientNewGameAdmin(id, playerData->GetName());
		if(m_game) {
			m_clientLog->logPlayerAction(playerData->GetName(),LOG_ACTION_ADMIN);
		}
	}
}

void
ClientThread::RetrieveAvatarIfNeeded(unsigned id, const PlayerInfo &info)
{
	if (find(m_avatarHasRequestedList.begin(), m_avatarHasRequestedList.end(), id) == m_avatarHasRequestedList.end()) {
		if (info.hasAvatar && !info.avatar.IsZero() && !GetAvatarManager().HasAvatar(info.avatar)) {
			// Download from avatar server if applicable.
			string avatarServerAddress(GetContext().GetAvatarServerAddr());
			const bool useAvatarServer = !avatarServerAddress.empty() && m_avatarDownloader;
			if (!useAvatarServer && m_pendingAvatarRequests.size() >= CLIENT_MAX_PENDING_AVATARS)
				return;
			m_avatarHasRequestedList.push_back(id); // Never remove from this list. Only request once.
			if (useAvatarServer) {
				string serverFileName(info.avatar.ToString() + AvatarManager::GetAvatarFileExtension(info.avatarType));
				m_avatarDownloader->QueueDownload(
					id, avatarServerAddress + serverFileName, GetContext().GetCacheDir() + TEMP_AVATAR_FILENAME);
			} else {
				boost::shared_ptr<NetPacket> packet(new NetPacket);
				packet->GetMsg()->set_messagetype(PokerTHMessage::Type_AvatarRequestMessage);
				AvatarRequestMessage *netAvatar = packet->GetMsg()->mutable_avatarrequestmessage();
				netAvatar->set_requestid(id);
				netAvatar->set_avatarhash(info.avatar.GetData(), MD5_DATA_SIZE);
				m_pendingAvatarRequests[id] = boost::asio::steady_timer::clock_type::now();
				GetSender().Send(GetContext().GetSessionData(), packet);
			}
		}
	}
}

std::string
ClientThread::GetPlayerName(unsigned id)
{
	PlayerInfo info;
	if (!GetCachedPlayerInfo(id, info)) {
		// Request player info.
		ostringstream name;
		name << "#" << id;
		info.playerName = name.str();
		RequestPlayerInfo(id);
	}
	return info.playerName;
}

void
ClientThread::AddTempAvatarFile(unsigned playerId, unsigned avatarSize, AvatarFileType type)
{
	// Ignore unsolicited, expired, and duplicate headers before allocating.
	if (m_pendingAvatarRequests.find(playerId) == m_pendingAvatarRequests.end()
			|| m_tempAvatarMap.find(playerId) != m_tempAvatarMap.end())
		return;
	if (avatarSize < MIN_AVATAR_FILE_SIZE || avatarSize > MAX_AVATAR_FILE_SIZE)
		throw ClientException(__FILE__, __LINE__, ERR_NET_WRONG_AVATAR_SIZE, 0);
	boost::shared_ptr<AvatarFile> tmpAvatar(new AvatarFile);
	tmpAvatar->fileData.reserve(avatarSize);
	tmpAvatar->fileType = type;
	tmpAvatar->reportedSize = avatarSize;

	m_tempAvatarMap[playerId] = tmpAvatar;
}

void
ClientThread::StoreInTempAvatarFile(unsigned playerId, const vector<unsigned char> &data)
{
	AvatarFileMap::iterator pos = m_tempAvatarMap.find(playerId);
	if (pos == m_tempAvatarMap.end())
		return; // A response may arrive after its request expired.
	AvatarFile &avatarFile = *pos->second;
	if (avatarFile.fileData.size() > avatarFile.reportedSize
			|| data.size() > avatarFile.reportedSize - avatarFile.fileData.size()) {
		// Drop the partial transfer before rejecting the peer so an invalid
		// stream cannot retain any accumulated data.
		m_tempAvatarMap.erase(pos);
		m_pendingAvatarRequests.erase(playerId);
		throw ClientException(__FILE__, __LINE__, ERR_NET_WRONG_AVATAR_SIZE, 0);
	}
	std::copy(data.begin(), data.end(), back_inserter(avatarFile.fileData));
}

void
ClientThread::CompleteTempAvatarFile(unsigned playerId)
{
	m_pendingAvatarRequests.erase(playerId);
	AvatarFileMap::iterator pos = m_tempAvatarMap.find(playerId);
	if (pos == m_tempAvatarMap.end())
		return; // A response may arrive after its request expired.
	boost::shared_ptr<AvatarFile> tmpAvatar = pos->second;
	unsigned avatarSize = (unsigned)tmpAvatar->fileData.size();
	if (avatarSize != tmpAvatar->reportedSize)
		LOG_ERROR("Client received invalid avatar file size!");
	else
		PassAvatarFileToManager(playerId, tmpAvatar);

	// Free memory.
	m_tempAvatarMap.erase(pos);
}

void
ClientThread::PassAvatarFileToManager(unsigned playerId, boost::shared_ptr<AvatarFile> AvatarFile)
{
	PlayerInfo tmpPlayerInfo;
	if (!GetCachedPlayerInfo(playerId, tmpPlayerInfo))
		LOG_ERROR("Client received invalid player id!");
	else {
		if (AvatarFile->fileType == AVATAR_FILE_TYPE_UNKNOWN)
			AvatarFile->fileType = tmpPlayerInfo.avatarType;
		if (!GetAvatarManager().StoreAvatarInCache(tmpPlayerInfo.avatar, AvatarFile->fileType, &AvatarFile->fileData[0], AvatarFile->reportedSize, false))
			LOG_ERROR("Failed to store avatar in cache directory.");

		// Update player info, but never re-request avatar.
		SetPlayerInfo(playerId, tmpPlayerInfo);

		string fileName;
		if (GetAvatarManager().GetAvatarFileName(tmpPlayerInfo.avatar, fileName)) {
			// Dynamically update avatar in GUI.
			GetGui().setPlayerAvatar(playerId, GetQtToolsInterface().stringToUtf8(fileName));
		}
	}
}

void
ClientThread::SetUnknownAvatar(unsigned playerId)
{
	m_pendingAvatarRequests.erase(playerId);
	m_tempAvatarMap.erase(playerId);
	LOG_ERROR("Server reported unknown avatar for player: " << playerId);
}

void
ClientThread::TimerCheckAvatarDownloads(const boost::system::error_code& ec)
{
	if (!ec) {
		const auto now = boost::asio::steady_timer::clock_type::now();
		for (auto i = m_pendingAvatarRequests.begin(); i != m_pendingAvatarRequests.end();) {
			if (now - i->second >= seconds(CLIENT_AVATAR_TIMEOUT_SEC)) {
				m_tempAvatarMap.erase(i->first);
				i = m_pendingAvatarRequests.erase(i);
			} else {
				++i;
			}
		}
		if (m_avatarDownloader && m_avatarDownloader->HasDownloadResult()) {
			unsigned playerId;
			boost::shared_ptr<AvatarFile> tmpAvatar(new AvatarFile);
			m_avatarDownloader->GetDownloadResult(playerId, tmpAvatar->fileData);
			tmpAvatar->reportedSize = tmpAvatar->fileData.size();
			PassAvatarFileToManager(playerId, tmpAvatar);
		}
		m_avatarTimer.expires_after(milliseconds(CLIENT_AVATAR_LOOP_MSEC));
		m_avatarTimer.async_wait(
			boost::bind(
				&ClientThread::TimerCheckAvatarDownloads, shared_from_this(), boost::asio::placeholders::error));
	}
}

void
ClientThread::TimerConnectionWatchdog(const boost::system::error_code& ec)
{
	// A dead connection (WLAN gone, NAT entry dropped, mobile network switch)
	// is otherwise only noticed by TCP after 90s and more - on macOS/iOS with
	// unacknowledged data even later. Until then the table simply stands still
	// and the client looks frozen. The protocol has no ping, therefore the
	// watchdog measures the silence of the server itself and, while it is
	// quiet, provokes a reply with a player info request for a non-existing id.
	// Every server answers that, and it does not count as player activity
	// (NetPacket::IsClientActivity), so the AFK timeout stays unaffected.
	if (ec)
		return;

	typedef boost::asio::steady_timer::clock_type clock;
	const clock::time_point now = clock::now();

	if (!IsSessionEstablished()) {
		// Login still running: the server only answers player info requests
		// after the InitAck, until then the connect timeouts apply.
		m_lastReceiveTime = now;
	} else {
		if (now - m_lastWatchdogTick > seconds(CLIENT_WATCHDOG_RESUME_GAP_SEC)) {
			// The tick came far too late: the process was suspended (app in the
			// background, standby). The silence across that gap says nothing about
			// the connection - probe right away instead of dropping it.
			LOG_MSG("[WATCHDOG] Resumed after suspension, probing connection");
			m_lastReceiveTime = std::max(m_lastReceiveTime, now - seconds(CLIENT_WATCHDOG_PROBE_SEC));
			m_lastProbeTime = clock::time_point();
		}

		const clock::duration silence = now - m_lastReceiveTime;
		if (silence >= seconds(CLIENT_WATCHDOG_DEAD_SEC)) {
			LOG_ERROR("[WATCHDOG] No data from server for "
					  << duration_cast<seconds>(silence).count() << "s - dropping connection");
			// Leaves io_service::run() and ends up in Main() -> SignalNetClientError.
			throw ClientException(__FILE__, __LINE__, ERR_SOCK_CONN_RESET, 0);
		}
		if (silence >= seconds(CLIENT_WATCHDOG_STALLED_SEC) && !m_connectionStalled) {
			m_connectionStalled = true;
			LOG_MSG("[WATCHDOG] No data from server for "
					<< duration_cast<seconds>(silence).count() << "s - connection stalled");
			GetCallback().SignalNetClientConnectionStalled(true);
		}
		if (silence >= seconds(CLIENT_WATCHDOG_PROBE_SEC)
				&& now - m_lastProbeTime >= seconds(CLIENT_WATCHDOG_PROBE_SEC)) {
			SendConnectionProbe();
			m_lastProbeTime = now;
		}
	}

	m_lastWatchdogTick = now;
	m_watchdogTimer.expires_after(milliseconds(CLIENT_WATCHDOG_LOOP_MSEC));
	m_watchdogTimer.async_wait(
		boost::bind(
			&ClientThread::TimerConnectionWatchdog, shared_from_this(), boost::asio::placeholders::error));
}

void
ClientThread::SendConnectionProbe()
{
	// The reply is filtered in AbstractClientStateReceiving::HandlePacket.
	boost::shared_ptr<NetPacket> packet(new NetPacket);
	packet->GetMsg()->set_messagetype(PokerTHMessage::Type_PlayerInfoRequestMessage);
	PlayerInfoRequestMessage *netPlayerInfo = packet->GetMsg()->mutable_playerinforequestmessage();
	netPlayerInfo->add_playerid(CONNECTION_PROBE_PLAYER_ID);
	GetSender().Send(GetContext().GetSessionData(), packet);
}

void
ClientThread::UnsubscribeLobbyMsg()
{
	if (GetContext().GetSubscribeLobbyMsg()) {
		// Send unsubscribe request.
		boost::shared_ptr<NetPacket> packet(new NetPacket);
		packet->GetMsg()->set_messagetype(PokerTHMessage::Type_SubscriptionRequestMessage);
		SubscriptionRequestMessage *netRequest = packet->GetMsg()->mutable_subscriptionrequestmessage();
		netRequest->set_subscriptionaction(SubscriptionRequestMessage::unsubscribeGameList);
		GetSender().Send(GetContext().GetSessionData(), packet);
		GetContext().SetSubscribeLobbyMsg(false);
	}
}

void
ClientThread::ResubscribeLobbyMsg()
{
	if (!GetContext().GetSubscribeLobbyMsg()) {
		// Clear game info map as it is outdated.
		ClearGameInfoMap();
		// Send resubscribe request.
		boost::shared_ptr<NetPacket> packet(new NetPacket);
		packet->GetMsg()->set_messagetype(PokerTHMessage::Type_SubscriptionRequestMessage);
		SubscriptionRequestMessage *netRequest = packet->GetMsg()->mutable_subscriptionrequestmessage();
		netRequest->set_subscriptionaction(SubscriptionRequestMessage::resubscribeGameList);
		GetSender().Send(GetContext().GetSessionData(), packet);
		GetContext().SetSubscribeLobbyMsg(true);
	}
}

const ClientContext &
ClientThread::GetContext() const
{
	assert(m_context.get());
	return *m_context;
}

ClientContext &
ClientThread::GetContext()
{
	assert(m_context.get());
	return *m_context;
}

string
ClientThread::GetCacheServerListFileName()
{
	string fileName;
	path tmpServerListPath(GetContext().GetCacheDir());
	string serverListUrl(GetContext().GetServerListUrl());
	// Retrieve the file name from the URL.
	size_t pos = serverListUrl.find_last_of('/');
	if (!GetContext().GetCacheDir().empty() && !serverListUrl.empty() && pos != string::npos && ++pos < serverListUrl.length()) {
		tmpServerListPath /= serverListUrl.substr(pos);
		fileName = tmpServerListPath.string();
	}
	return fileName;
}

// Implementation of the static SslInfoCallback method
void
ClientThread::SslInfoCallback(const SSL *ssl, int where, int ret)
{
	const char *state = SSL_state_string_long((SSL*)ssl);

	if (where & SSL_CB_LOOP) {
	} else if (where & SSL_CB_ALERT) {
		const char *alert_type = (where & SSL_CB_READ) ? "read" : "write";
	} else if (where & SSL_CB_EXIT) {
		if (ret == 0) {
		} else if (ret < 0) {
		}
	} else if (where & SSL_CB_HANDSHAKE_START) {
	} else if (where & SSL_CB_HANDSHAKE_DONE) {
	}
}

void
ClientThread::CreateContextSession()
{
	ClientContext &context = GetContext();


	boost::shared_ptr<boost::asio::ip::tcp::resolver> resolver(new boost::asio::ip::tcp::resolver(*m_ioService));
	context.SetResolver(resolver);

	if (context.GetTls()) {
		boost::shared_ptr<boost::asio::ssl::context> sslCtx(
			new boost::asio::ssl::context(boost::asio::ssl::context::sslv23_client));

		// Trust for the lobby connection comes from the pinned server key: the
		// pins compiled into the client for known servers plus the pins the
		// server list announces. Without any pin the connection stays encrypted
		// but unauthenticated - a man in the middle could read the login data,
		// which is why this is only acceptable for servers we know nothing about
		// (LAN games, third party servers).
		vector<string> pins(TlsPinning::GetBuiltinPins(context.GetServerAddr()));
		for (const string &listPin : context.GetTlsPins()) {
			if (find(pins.begin(), pins.end(), listPin) == pins.end())
				pins.push_back(listPin);
		}

		sslCtx->set_verify_mode(boost::asio::ssl::verify_none);

		SSL_CTX_set_info_callback(sslCtx->native_handle(), &ClientThread::SslInfoCallback);

		boost::shared_ptr<boost::asio::ssl::stream<boost::asio::ip::tcp::socket>> sslStream(
					new boost::asio::ssl::stream<boost::asio::ip::tcp::socket>(*m_ioService, *sslCtx));

		SSL_set_info_callback(sslStream->native_handle(), &ClientThread::SslInfoCallback);

		// The pins have to go on the stream, never on the context above: sslCtx
		// is local and is destroyed when this function returns, while the stream
		// outlives it. asio's context destructor deletes the verify callback and
		// clears SSL_CTX app data; its trampoline then rejects every certificate
		// without ever calling us - a handshake failing with "certificate verify
		// failed" and no pinning message of our own. The stream owns its SSL
		// object, so the callback lives exactly as long as the connection.
		const TlsPinning::ReportFunc reportMismatch = [](const string &msg) {
			LOG_ERROR(msg);
		};
		if (TlsPinning::ApplyPins(*sslStream, pins, reportMismatch)) {
			LOG_MSG("TLS: connection to " << context.GetServerAddr()
					<< " is pinned to " << pins.size() << " server key(s).");
		} else {
			LOG_MSG("TLS: no pinned key for " << context.GetServerAddr()
					<< " - connection is encrypted, but the server is not authenticated.");
		}

		boost::shared_ptr<SessionData> session(new SessionData(sslStream, SESSION_ID_GENERIC, *this, *m_ioService, 0));
		context.SetSessionData(session);
	} else {
		boost::shared_ptr<boost::asio::ip::tcp::socket> sock(new boost::asio::ip::tcp::socket(*m_ioService));
		boost::shared_ptr<SessionData> session(new SessionData(sock, SESSION_ID_GENERIC, *this, *m_ioService));
		context.SetSessionData(session);
	}

}

ClientState &
ClientThread::GetState()
{
	assert(m_curState);
	return *m_curState;
}

void
ClientThread::SetState(ClientState &newState)
{
	if (m_curState) {
		m_curState->Exit(shared_from_this());
	}
	m_curState = &newState;
	m_curState->Enter(shared_from_this());
}

boost::asio::steady_timer &
ClientThread::GetStateTimer()
{
	return m_stateTimer;
}

SenderHelper &
ClientThread::GetSender()
{
	assert(m_senderHelper);
	return *m_senderHelper;
}

unsigned
ClientThread::GetGameId() const
{
	boost::mutex::scoped_lock lock(m_curGameIdMutex);
	return m_curGameId;
}

void
ClientThread::SetGameId(unsigned id)
{
	boost::mutex::scoped_lock lock(m_curGameIdMutex);
	m_curGameId = id;
}

Gsasl *
ClientThread::GetAuthContext()
{
	assert(m_authContext);
	return m_authContext;
}

const GameData &
ClientThread::GetGameData() const
{
	return m_gameData;
}

void
ClientThread::SetGameData(const GameData &gameData)
{
	m_gameData = gameData;
}

const StartData &
ClientThread::GetStartData() const
{
	return m_startData;
}

void
ClientThread::SetStartData(const StartData &startData)
{
	m_startData = startData;
}

unsigned
ClientThread::GetGuiPlayerId() const
{
	boost::mutex::scoped_lock lock(m_guiPlayerIdMutex);
	return m_guiPlayerId;
}

int
ClientThread::GetOrigGuiPlayerNum() const
{
	return m_origGuiPlayerNum;
}

bool
ClientThread::IsSpectating() const
{
	return m_spectating;
}

void
ClientThread::SetSpectating(bool spectating)
{
	m_spectating = spectating;
	// A spectator does not play along -> no log file is written either.
	if (m_clientLog) {
		m_clientLog->setRecordingSuspended(spectating);
	}
}

void
ClientThread::SetGuiPlayerId(unsigned guiPlayerId)
{
	boost::mutex::scoped_lock lock(m_guiPlayerIdMutex);
	m_guiPlayerId = guiPlayerId;
}

boost::shared_ptr<Game>
ClientThread::GetGame()
{
	return m_game;
}

QtToolsInterface &
ClientThread::GetQtToolsInterface()
{
	assert(myQtToolsInterface.get());
	return *myQtToolsInterface;
}

boost::shared_ptr<PlayerData>
ClientThread::CreatePlayerData(unsigned playerId, bool isGameAdmin)
{
	boost::shared_ptr<PlayerData> playerData;
	PlayerInfo info;
	if (GetCachedPlayerInfo(playerId, info)) {
		playerData.reset(
			new PlayerData(playerId, 0, info.ptype,
						   info.isGuest ? PLAYER_RIGHTS_GUEST : PLAYER_RIGHTS_NORMAL, isGameAdmin));
		playerData->SetName(info.playerName);
		if (info.hasAvatar) {
			string avatarFile;
			if (GetAvatarManager().GetAvatarFileName(info.avatar, avatarFile))
				playerData->SetAvatarFile(GetQtToolsInterface().stringToUtf8(avatarFile));
			else
				RetrieveAvatarIfNeeded(playerId, info);
		}
	} else {
		ostringstream name;
		name << "#" << playerId;

		// Request player info.
		RequestPlayerInfo(playerId, true);
		// Use temporary data until the PlayerInfo request is completed.
		playerData.reset(
			new PlayerData(playerId, 0, PLAYER_TYPE_HUMAN, PLAYER_RIGHTS_NORMAL, isGameAdmin));
		playerData->SetName(name.str());
	}
	return playerData;
}

void
ClientThread::AddPlayerData(boost::shared_ptr<PlayerData> playerData)
{
	if (playerData.get() && !playerData->GetName().empty()) {
		m_playerDataList.push_back(playerData);
		if (playerData->GetUniqueId() == GetGuiPlayerId())
			GetCallback().SignalNetClientSelfJoined(playerData->GetUniqueId(), playerData->GetName(), playerData->IsGameAdmin());
		else {
			GetCallback().SignalNetClientPlayerJoined(playerData->GetUniqueId(), playerData->GetName(), playerData->IsGameAdmin());
//			if(m_game) {
//				m_clientLog->logPlayerAction(playerData->GetName(),LOG_ACTION_JOIN);
//			}
		}
	}
}

void
ClientThread::RemovePlayerData(unsigned playerId, int removeReason)
{
	boost::shared_ptr<PlayerData> tmpData;

	PlayerDataList::iterator i = m_playerDataList.begin();
	PlayerDataList::iterator end = m_playerDataList.end();
	while (i != end) {
		if ((*i)->GetUniqueId() == playerId) {
			tmpData = *i;
			m_playerDataList.erase(i);
			break;
		}
		++i;
	}

	if (tmpData.get()) {
		// Remove player from gui.
		if (GetGame()) {
			boost::shared_ptr<PlayerInterface> tmpPlayer(GetGame()->getPlayerByUniqueId(tmpData->GetUniqueId()));
			if (tmpPlayer) {
				tmpPlayer->setMyStayOnTableStatus(false);
			}
		}
		GetCallback().SignalNetClientPlayerLeft(tmpData->GetUniqueId(), tmpData->GetName(), removeReason);

		if(m_game && removeReason != NTF_NET_PLAYER_ALREADY_GONE) {
			if(removeReason == NTF_NET_REMOVED_KICKED) {
				m_clientLog->logPlayerAction(tmpData->GetName(),LOG_ACTION_KICKED);
			} else {
				m_clientLog->logPlayerAction(tmpData->GetName(),LOG_ACTION_LEFT);
			}
		}

	}
}

void
ClientThread::ClearPlayerDataList()
{
	m_playerDataList.clear();
}

void
ClientThread::MapPlayerDataList()
{
	// A spectator has no seat of his own, so there is nothing to rotate: keep
	// the server's seat numbering. m_origGuiPlayerNum = 0 makes every
	// (number + numberOfPlayers) % numberOfPlayers mapping in the GUI an
	// identity, so seat N of the server stays seat N on the table.
	if (IsSpectating()) {
		m_origGuiPlayerNum = 0;
		m_playerDataList.sort(*boost::lambda::_1 < *boost::lambda::_2);
		return;
	}

	// Retrieve the GUI player.
	boost::shared_ptr<PlayerData> guiPlayer = GetPlayerDataByUniqueId(GetGuiPlayerId());
	assert(guiPlayer.get());
	m_origGuiPlayerNum = guiPlayer->GetNumber();

	// Create a copy of the player list so that the GUI player
	// is player 0. This is mapped because the GUI depends on it.
	PlayerDataList mappedList;

	PlayerDataList::const_iterator i = m_playerDataList.begin();
	PlayerDataList::const_iterator end = m_playerDataList.end();
	int numPlayers = GetStartData().numberOfPlayers;

	while (i != end) {
		boost::shared_ptr<PlayerData> tmpData(new PlayerData(*(*i)));
		int numberDiff = numPlayers - m_origGuiPlayerNum;
		tmpData->SetNumber((tmpData->GetNumber() + numberDiff) % numPlayers);
		mappedList.push_back(tmpData);
		++i;
	}

	// Sort the list by player number.
	mappedList.sort(*boost::lambda::_1 < *boost::lambda::_2);

	m_playerDataList = mappedList;
}

const PlayerDataList &
ClientThread::GetPlayerDataList() const
{
	return m_playerDataList;
}

boost::shared_ptr<PlayerData>
ClientThread::GetPlayerDataByUniqueId(unsigned id)
{
	boost::shared_ptr<PlayerData> tmpPlayer;

	PlayerDataList::const_iterator i = m_playerDataList.begin();
	PlayerDataList::const_iterator end = m_playerDataList.end();

	while (i != end) {
		if ((*i)->GetUniqueId() == id) {
			tmpPlayer = *i;
			break;
		}
		++i;
	}
	return tmpPlayer;
}

boost::shared_ptr<PlayerData>
ClientThread::GetPlayerDataByName(const std::string &name)
{
	boost::shared_ptr<PlayerData> tmpPlayer;

	if (!name.empty()) {
		PlayerDataList::const_iterator i = m_playerDataList.begin();
		PlayerDataList::const_iterator end = m_playerDataList.end();

		while (i != end) {
			if ((*i)->GetName() == name) {
				tmpPlayer = *i;
				break;
			}
			++i;
		}
	}
	return tmpPlayer;
}

void
ClientThread::AddServerInfo(unsigned serverId, const ServerInfo &info)
{
	{
		boost::mutex::scoped_lock lock(m_serverInfoMapMutex);
		m_serverInfoMap.insert(ServerInfoMap::value_type(serverId, info));
	}
	GetCallback().SignalNetClientServerListAdd(serverId);
}

void
ClientThread::ClearServerInfoMap()
{
	{
		boost::mutex::scoped_lock lock(m_serverInfoMapMutex);
		m_serverInfoMap.clear();
	}
	GetCallback().SignalNetClientServerListClear();
}

bool
ClientThread::GetSelectedServer(unsigned &serverId) const
{
	bool retVal = false;
	boost::mutex::scoped_lock lock(m_selectServerMutex);
	if (m_isServerSelected) {
		retVal = true;
		serverId = m_selectedServerId;
	}
	return retVal;
}

void
ClientThread::UseServer(unsigned serverId)
{
	ClientContext &context = GetContext();
	ServerInfo useInfo(GetServerInfo(serverId));

	if (context.GetAddrFamily() == AF_INET6)
		context.SetServerAddr(useInfo.ipv6addr);
	else
		context.SetServerAddr(useInfo.ipv4addr);

	context.SetServerPort((unsigned)useInfo.port);
	context.SetAvatarServerAddr(useInfo.avatarServerAddr);
	context.SetTls(useInfo.useTLS);  // Use TLS setting from serverlist
	context.SetTlsPins(useInfo.tlsPins);
}

bool
ClientThread::GetLoginData(LoginData &loginData) const
{
	bool retVal = false;
	boost::mutex::scoped_lock lock(m_loginDataMutex);
	if (!m_loginData.userName.empty()) {
		loginData = m_loginData;
		retVal = true;
	}
	return retVal;
}

void
ClientThread::AddGameInfo(unsigned gameId, const GameInfo &info)
{
	{
		boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
		m_gameInfoMap.insert(GameInfoMap::value_type(gameId, info));
	}
	GetCallback().SignalNetClientGameListNew(gameId);
}

void
ClientThread::UpdateGameInfoMode(unsigned gameId, GameMode mode)
{
	bool found = false;
	{
		boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
		GameInfoMap::iterator pos = m_gameInfoMap.find(gameId);
		if (pos != m_gameInfoMap.end()) {
			found = true;
			(*pos).second.mode = mode;
		}
	}
	if (found)
		GetCallback().SignalNetClientGameListUpdateMode(gameId, mode);
}

void
ClientThread::UpdateGameInfoAdmin(unsigned gameId, unsigned adminPlayerId)
{
	bool found = false;
	{
		boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
		GameInfoMap::iterator pos = m_gameInfoMap.find(gameId);
		if (pos != m_gameInfoMap.end()) {
			found = true;
			(*pos).second.adminPlayerId = adminPlayerId;
		}
	}
	if (found)
		GetCallback().SignalNetClientGameListUpdateAdmin(gameId, adminPlayerId);
}

void
ClientThread::RemoveGameInfo(unsigned gameId)
{
	bool found = false;
	{
		boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
		GameInfoMap::iterator pos = m_gameInfoMap.find(gameId);
		if (pos != m_gameInfoMap.end()) {
			found = true;
			m_gameInfoMap.erase(pos);
		}
	}
	if (found)
		GetCallback().SignalNetClientGameListRemove(gameId);
}

void
ClientThread::ModifyGameInfoAddPlayer(unsigned gameId, unsigned playerId)
{
	bool playerAdded = false;
	{
		boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
		GameInfoMap::iterator pos = m_gameInfoMap.find(gameId);
		if (pos != m_gameInfoMap.end()) {
			pos->second.players.push_back(playerId);
			playerAdded = true;
		}
	}
	if (playerAdded)
		GetCallback().SignalNetClientGameListPlayerJoined(gameId, playerId);
}

void
ClientThread::ModifyGameInfoRemovePlayer(unsigned gameId, unsigned playerId)
{
	bool playerRemoved = false;
	{
		boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
		GameInfoMap::iterator pos = m_gameInfoMap.find(gameId);
		if (pos != m_gameInfoMap.end()) {
			pos->second.players.remove(playerId);
			playerRemoved = true;
		}
	}
	if (playerRemoved)
		GetCallback().SignalNetClientGameListPlayerLeft(gameId, playerId);
}

void
ClientThread::ModifyGameInfoAddSpectator(unsigned gameId, unsigned playerId)
{
	bool playerAdded = false;
	{
		boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
		GameInfoMap::iterator pos = m_gameInfoMap.find(gameId);
		if (pos != m_gameInfoMap.end()) {
			pos->second.spectators.push_back(playerId);
			playerAdded = true;
		}
	}
	if (playerAdded)
		GetCallback().SignalNetClientGameListSpectatorJoined(gameId, playerId);
}

void
ClientThread::ModifyGameInfoRemoveSpectator(unsigned gameId, unsigned playerId)
{
	bool playerRemoved = false;
	{
		boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
		GameInfoMap::iterator pos = m_gameInfoMap.find(gameId);
		if (pos != m_gameInfoMap.end()) {
			pos->second.spectators.remove(playerId);
			playerRemoved = true;
		}
	}
	if (playerRemoved)
		GetCallback().SignalNetClientGameListSpectatorLeft(gameId, playerId);
}

void
ClientThread::ModifyGameInfoClearSpectatorsDuringGame()
{
	boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
	GameInfoMap::iterator pos = m_gameInfoMap.find(GetGameId());
	if (pos != m_gameInfoMap.end()) {
		pos->second.spectatorsDuringGame.clear();
	}
}

void
ClientThread::ModifyGameInfoAddSpectatorDuringGame(unsigned playerId)
{
	bool spectatorAdded = false;
	{
		boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
		GameInfoMap::iterator pos = m_gameInfoMap.find(GetGameId());
		if (pos != m_gameInfoMap.end()) {
			pos->second.spectatorsDuringGame.push_back(playerId);
			spectatorAdded = true;
		}
	}
	if (spectatorAdded)
		GetCallback().SignalNetClientSpectatorJoined(playerId, GetPlayerName(playerId));
}

void
ClientThread::ModifyGameInfoRemoveSpectatorDuringGame(unsigned playerId, int removeReason)
{
	bool spectatorRemoved = false;
	{
		boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
		GameInfoMap::iterator pos = m_gameInfoMap.find(GetGameId());
		if (pos != m_gameInfoMap.end()) {
			pos->second.spectatorsDuringGame.remove(playerId);
			spectatorRemoved = true;
		}
	}
	if (spectatorRemoved)
		GetCallback().SignalNetClientSpectatorLeft(playerId, GetPlayerName(playerId), removeReason);
}

void
ClientThread::ClearGameInfoMap()
{
	std::vector<unsigned> removedGameIds;
	{
		boost::mutex::scoped_lock lock(m_gameInfoMapMutex);
		removedGameIds.reserve(m_gameInfoMap.size());
		for (GameInfoMap::const_iterator it = m_gameInfoMap.begin(); it != m_gameInfoMap.end(); ++it) {
			removedGameIds.push_back(it->first);
		}
		m_gameInfoMap.clear();
	}

	for (size_t i = 0; i < removedGameIds.size(); ++i) {
		GetCallback().SignalNetClientGameListRemove(removedGameIds[i]);
	}
}

void
ClientThread::UpdateStatData(const ServerStats &stats)
{
	boost::mutex::scoped_lock lock(m_curStatsMutex);
	if (stats.numberOfPlayersOnServer)
		m_curStats.numberOfPlayersOnServer = stats.numberOfPlayersOnServer;

	if (stats.totalPlayersEverLoggedIn)
		m_curStats.totalPlayersEverLoggedIn = stats.totalPlayersEverLoggedIn;

	if (stats.totalGamesEverCreated)
		m_curStats.totalGamesEverCreated = stats.totalGamesEverCreated;

	GetCallback().SignalNetClientStatsUpdate(m_curStats);
}

void
ClientThread::EndPing()
{
	boost::mutex::scoped_lock lock(m_pingDataMutex);
	if (m_pingData.EndPing()) {
		GetCallback().SignalNetClientPingUpdate(m_pingData.MinPing(), m_pingData.AveragePing(), m_pingData.MaxPing());
	}
}

ServerStats
ClientThread::GetStatData() const
{
	boost::mutex::scoped_lock lock(m_curStatsMutex);
	return m_curStats;
}

bool
ClientThread::IsSessionEstablished() const
{
	return m_sessionEstablished;
}

unsigned
ClientThread::GetRejoinOfferedGameId() const
{
	return m_rejoinOfferedGameId;
}

void
ClientThread::SetRejoinOfferedGameId(unsigned gameId)
{
	m_rejoinOfferedGameId = gameId;
}

void
ClientThread::SetSessionEstablished(bool flag)
{
	if (m_sessionEstablished != flag) {
		m_sessionEstablished = flag;
		if (flag)
			SendQueuedPackets();
	}
}

bool
ClientThread::IsSynchronized() const
{
	return m_playerInfoRequestList.empty();
}

void
ClientThread::ReadSessionGuidFromFile()
{
	string guidFileName(GetContext().GetCacheDir() + TEMP_GUID_FILENAME);
	std::ifstream guidStream(guidFileName.c_str(), ios::in | ios::binary);
	if (guidStream.good()) {
		std::vector<char> tmpGuid(CLIENT_GUID_SIZE);
		guidStream.read(&tmpGuid[0], CLIENT_GUID_SIZE);
		GetContext().SetSessionGuid(string(tmpGuid.begin(), tmpGuid.end()));
		// Rejoin diagnostics: only with the GUID read here can the client request a
		// rejoin after a restart (Android kills the app in the background).
		// anfragen.
		LOG_MSG("[REJOIN] read guid.tmp (" << guidFileName << "), size="
				<< GetContext().GetSessionGuid().size());
	} else {
		LOG_MSG("[REJOIN] no guid.tmp to read at " << guidFileName
				<< " - rejoin after restart not possible");
	}
}

void
ClientThread::WriteSessionGuidToFile() const
{
	string guidFileName(GetContext().GetCacheDir() + TEMP_GUID_FILENAME);
	std::ofstream guidStream(guidFileName.c_str(), ios::out | ios::trunc | ios::binary);
	if (guidStream.good()) {
		guidStream.write(GetContext().GetSessionGuid().c_str(), GetContext().GetSessionGuid().size());
		// Rejoin diagnostics: if this write fails (path not writable), there is no
		// GUID for the rejoin after an app restart.
		LOG_MSG("[REJOIN] wrote guid.tmp (" << guidFileName << "), size="
				<< GetContext().GetSessionGuid().size());
	} else {
		LOG_ERROR("[REJOIN] could not write guid.tmp at " << guidFileName);
	}
}
