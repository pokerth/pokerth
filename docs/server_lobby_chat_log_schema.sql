--
-- PokerTH lobby chat log
--
-- Every lobby chat line, stored for moderation. Replaces the JSON lines file
-- <CacheDir>/chatlog/lobby-chat.log of 2.1.11/2.1.12.
--
-- Written only if the server config says so:
--
--   <ServerLobbyChatLogDb value="1"/>
--
-- Apply to the same schema as docs/server_activity_schema.sql:
--
--   mysql -u root pokerth < docs/server_lobby_chat_log_schema.sql
--
-- If the table is missing the server logs that the lobby chat log is off and
-- carries on - chat works as before, it is just not recorded. Only the official
-- server writes it.
--

--
-- One row per lobby chat line, in the order the lines were sent. Guests cannot
-- use the lobby chat, so every row has a `player_id`. Lines a shadow-muted
-- player sent are stored with `shadow_muted` = 1: only the sender saw them.
--
-- `sent_at` is server-local wall clock, the same convention as
-- `server_log.logged_at` and `server_session.connected_at`. `run_id` together
-- with `session_no` is the key of `server_session`, which holds the IP address,
-- country and client of the connection; `run_id` is NULL only if the server_run
-- row could not be written.
--
-- `player_name` is the name at the time of writing; `message` is the chat text
-- as sent (at most 128 bytes), bytes which are not valid UTF-8 are replaced by
-- U+FFFD.
--
CREATE TABLE IF NOT EXISTS `lobby_chat_log` (
  `chat_id`      bigint unsigned NOT NULL AUTO_INCREMENT,
  `run_id`       int unsigned    DEFAULT NULL COMMENT 'server_run.run_id of the writing process',
  `session_no`   int unsigned    DEFAULT NULL COMMENT 'server_session.session_no within run_id',
  `sent_at`      datetime        NOT NULL COMMENT 'server-local wall clock, same convention as server_log.logged_at',
  `player_id`    int(11)         NOT NULL COMMENT 'player.player_id of the sender (guests cannot use the lobby chat)',
  `player_name`  varchar(64)     NOT NULL COMMENT 'name at the time of writing',
  `message`      varchar(128)    NOT NULL COMMENT 'at most 128 bytes UTF-8, the chat limit',
  `shadow_muted` tinyint(1)      NOT NULL DEFAULT 0 COMMENT '1 = sender was shadow-muted, nobody else saw it',
  PRIMARY KEY (`chat_id`),
  KEY `sent_at` (`sent_at`),
  KEY `player_sent` (`player_id`,`sent_at`),
  KEY `player_name_sent` (`player_name`,`sent_at`),
  KEY `run_session` (`run_id`,`session_no`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

--
-- Reference queries.
--
-- The last 200 lines, newest first:
--
--   SELECT sent_at, player_name, message, shadow_muted FROM lobby_chat_log
--    ORDER BY chat_id DESC LIMIT 200;
--
-- Everything one account wrote:
--
--   SELECT sent_at, player_name, message FROM lobby_chat_log
--    WHERE player_id = 33851 ORDER BY chat_id DESC LIMIT 500;
--
-- The lines around a reported moment:
--
--   SELECT sent_at, player_name, message, shadow_muted FROM lobby_chat_log
--    WHERE sent_at BETWEEN '2026-12-13 20:00:00' AND '2026-12-13 20:30:00'
--    ORDER BY chat_id;
--
-- Lines with the address of the connection they came from:
--
--   SELECT c.sent_at, c.player_name, INET6_NTOA(s.ip) AS ip, c.message
--     FROM lobby_chat_log c
--     LEFT JOIN server_session s ON s.run_id = c.run_id AND s.session_no = c.session_no
--    ORDER BY c.chat_id DESC LIMIT 200;
--
-- Retention: the server never deletes rows. Drop old ones from a cron, e.g.:
--
--   DELETE FROM lobby_chat_log WHERE sent_at < CURDATE() - INTERVAL 90 DAY;
--
