// Season and ODI schema. Called from CreateTablesIfNotExists (connection.pwn).
// Queries on the same connection run in order, so the boot load below sees every table.

stock Season_CreateTables()
{
    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `seasons` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `name` VARCHAR(64) NOT NULL,\
        `starts_at` DATETIME DEFAULT NULL,\
        `ends_at` DATETIME DEFAULT NULL,\
        `status` ENUM('draft','active','finished') NOT NULL DEFAULT 'draft',\
        `activated_at` DATETIME DEFAULT NULL,\
        `finished_at` DATETIME DEFAULT NULL,\
        INDEX `idx_seasons_status` (`status`))", "", "");

    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_chapters` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `season_id` INT NOT NULL,\
        `sort_order` INT NOT NULL DEFAULT 1,\
        `title` VARCHAR(64) NOT NULL,\
        `event_at` DATETIME DEFAULT NULL,\
        `status` ENUM('pending','active','resolved') NOT NULL DEFAULT 'pending',\
        `active_branch` VARCHAR(32) DEFAULT NULL,\
        `winner_clan_id` INT DEFAULT NULL,\
        `outcome` VARCHAR(32) DEFAULT NULL,\
        `resolved_at` DATETIME DEFAULT NULL,\
        UNIQUE KEY `uq_season_chapter_order` (`season_id`, `sort_order`))", "", "");

    // required_outcome NULL marks the default branch of the chapter.
    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_branches` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `chapter_id` INT NOT NULL,\
        `code` VARCHAR(32) NOT NULL,\
        `required_outcome` VARCHAR(32) DEFAULT NULL,\
        `boundary_id` TINYINT DEFAULT NULL,\
        `description` VARCHAR(255) DEFAULT NULL,\
        INDEX `idx_season_branches_chapter` (`chapter_id`))", "", "");

    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_player_stats` (\
        `season_id` INT NOT NULL,\
        `user_id` INT NOT NULL,\
        `clan_id` INT NOT NULL DEFAULT 0,\
        `influence` INT NOT NULL DEFAULT 0,\
        `passive_today` INT NOT NULL DEFAULT 0,\
        `passive_day` DATE DEFAULT NULL,\
        `presence_minutes` INT NOT NULL DEFAULT 0,\
        `last_seen` DATETIME DEFAULT NULL,\
        `lore_notified` TINYINT NOT NULL DEFAULT 0,\
        PRIMARY KEY (`season_id`, `user_id`),\
        INDEX `idx_season_player_stats_clan` (`season_id`, `clan_id`))", "", "");

    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_clan_stats` (\
        `chapter_id` INT NOT NULL,\
        `clan_id` INT NOT NULL,\
        `influence` INT NOT NULL DEFAULT 0,\
        `presence_minutes` INT NOT NULL DEFAULT 0,\
        `objective_score` INT NOT NULL DEFAULT 0,\
        `final_score` FLOAT NOT NULL DEFAULT 0,\
        PRIMARY KEY (`chapter_id`, `clan_id`))", "", "");

    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_activity_log` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `chapter_id` INT NOT NULL,\
        `user_id` INT NOT NULL,\
        `clan_id` INT NOT NULL DEFAULT 0,\
        `activity` VARCHAR(32) NOT NULL,\
        `influence` INT NOT NULL DEFAULT 0,\
        `detail` VARCHAR(128) DEFAULT NULL,\
        `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        INDEX `idx_season_activity_chapter` (`chapter_id`, `clan_id`),\
        INDEX `idx_season_activity_user` (`user_id`, `created_at`))", "", "");

    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_cinematics` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `season_id` INT NOT NULL,\
        `code` VARCHAR(48) NOT NULL,\
        `title` VARCHAR(96) DEFAULT NULL,\
        UNIQUE KEY `uq_season_cinematic_code` (`season_id`, `code`))", "", "");

    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_cinematic_steps` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `cinematic_id` INT NOT NULL,\
        `step_order` INT NOT NULL DEFAULT 1,\
        `from_x` FLOAT NOT NULL, `from_y` FLOAT NOT NULL, `from_z` FLOAT NOT NULL,\
        `to_x` FLOAT NOT NULL, `to_y` FLOAT NOT NULL, `to_z` FLOAT NOT NULL,\
        `look_from_x` FLOAT NOT NULL, `look_from_y` FLOAT NOT NULL, `look_from_z` FLOAT NOT NULL,\
        `look_to_x` FLOAT NOT NULL, `look_to_y` FLOAT NOT NULL, `look_to_z` FLOAT NOT NULL,\
        `duration_ms` INT NOT NULL DEFAULT 5000,\
        `subtitle` VARCHAR(255) DEFAULT NULL,\
        `audio_url` VARCHAR(255) DEFAULT NULL,\
        INDEX `idx_season_cinematic_steps` (`cinematic_id`, `step_order`))", "", "");

    // is_fake never leaves the server; clients only see reliability.
    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `odi_documents` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `season_id` INT NOT NULL,\
        `chapter_id` INT DEFAULT NULL,\
        `code` VARCHAR(32) NOT NULL,\
        `category` ENUM('lore','intel','transmission') NOT NULL DEFAULT 'intel',\
        `pool` TINYINT NOT NULL DEFAULT 0,\
        `title` VARCHAR(96) NOT NULL,\
        `classification` VARCHAR(24) NOT NULL DEFAULT 'RESTRINGIDO',\
        `body` TEXT,\
        `reliability` TINYINT NOT NULL DEFAULT 100,\
        `is_fake` TINYINT NOT NULL DEFAULT 0,\
        `public_at` DATETIME DEFAULT NULL,\
        `sort_order` INT NOT NULL DEFAULT 0,\
        `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        INDEX `idx_odi_documents_season` (`season_id`, `category`, `sort_order`))", "", "");

    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `odi_fragments` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `document_id` INT NOT NULL,\
        `sort_order` INT NOT NULL,\
        `title` VARCHAR(96) DEFAULT NULL,\
        `body` TEXT,\
        `image` VARCHAR(128) DEFAULT NULL,\
        UNIQUE KEY `uq_odi_fragment_order` (`document_id`, `sort_order`))", "", "");

    // fragment_order 0 grants the whole document.
    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `odi_access` (\
        `clan_id` INT NOT NULL,\
        `document_id` INT NOT NULL,\
        `fragment_order` INT NOT NULL DEFAULT 0,\
        `source` VARCHAR(16) NOT NULL DEFAULT 'staff',\
        `granted_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        PRIMARY KEY (`clan_id`, `document_id`, `fragment_order`),\
        INDEX `idx_odi_access_document` (`document_id`))", "", "");

    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `odi_views` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `user_id` INT NOT NULL,\
        `clan_id` INT NOT NULL DEFAULT 0,\
        `document_id` INT NOT NULL,\
        `ip` VARCHAR(45) DEFAULT NULL,\
        `viewed_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        INDEX `idx_odi_views_user` (`user_id`, `document_id`),\
        INDEX `idx_odi_views_document` (`document_id`, `viewed_at`))", "", "");

    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `odi_image_grants` (\
        `token` CHAR(32) NOT NULL PRIMARY KEY,\
        `user_id` INT NOT NULL,\
        `image` VARCHAR(128) NOT NULL,\
        `expires_at` DATETIME NOT NULL,\
        `used` TINYINT NOT NULL DEFAULT 0,\
        INDEX `idx_odi_image_grants_expiry` (`expires_at`))", "", "");

    // Spots are picked only from the active boundary; dest_* is only used by truck spots.
    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_event_spots` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `type` ENUM('signal','truck','hvt') NOT NULL,\
        `boundary_id` TINYINT NOT NULL DEFAULT 0,\
        `name` VARCHAR(48) NOT NULL,\
        `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL, `a` FLOAT NOT NULL DEFAULT 0,\
        `dest_x` FLOAT DEFAULT NULL, `dest_y` FLOAT DEFAULT NULL, `dest_z` FLOAT DEFAULT NULL,\
        `enabled` TINYINT NOT NULL DEFAULT 1,\
        INDEX `idx_season_event_spots_boundary` (`boundary_id`, `type`, `enabled`))", "", "");

    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_events` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `season_id` INT NOT NULL,\
        `chapter_id` INT NOT NULL DEFAULT 0,\
        `type` ENUM('signal','truck','hvt') NOT NULL,\
        `kind` ENUM('hourly','mini','canon') NOT NULL DEFAULT 'hourly',\
        `spot_id` INT NOT NULL,\
        `started_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        `ended_at` DATETIME DEFAULT NULL,\
        `status` ENUM('running','won','expired','cancelled') NOT NULL DEFAULT 'running',\
        `winner_clan` INT DEFAULT NULL,\
        `reward_doc` INT DEFAULT NULL,\
        `reward_frag` INT DEFAULT NULL,\
        `outcome_hint` VARCHAR(32) DEFAULT NULL,\
        INDEX `idx_season_events_season` (`season_id`, `started_at`))", "", "");

    // Fights left running by a crash are closed. A manual score window is closed too;
    // staff opens it again with /tregistro.
    mysql_tquery(Connection,
        "UPDATE `season_events` SET `status` = 'cancelled', `ended_at` = NOW() WHERE `status` = 'running'", "", "");

    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_manual_events` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `season_id` INT NOT NULL,\
        `chapter_id` INT NOT NULL DEFAULT 0,\
        `kind` ENUM('mini','canon') NOT NULL,\
        `name` VARCHAR(48) NOT NULL,\
        `status` ENUM('running','won','cancelled') NOT NULL DEFAULT 'running',\
        `winner_clan` INT DEFAULT NULL,\
        `outcome_hint` VARCHAR(32) DEFAULT NULL,\
        `started_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        `ended_at` DATETIME DEFAULT NULL,\
        INDEX `idx_season_manual_events` (`season_id`, `status`))", "", "");

    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_manual_scores` (\
        `event_id` INT NOT NULL,\
        `clan_id` INT NOT NULL,\
        `kills` INT NOT NULL DEFAULT 0,\
        `captures` INT NOT NULL DEFAULT 0,\
        `extra` INT NOT NULL DEFAULT 0,\
        PRIMARY KEY (`event_id`, `clan_id`))", "", "");

    mysql_tquery(Connection,
        "UPDATE `season_manual_events` SET `status` = 'cancelled', `ended_at` = NOW() WHERE `status` = 'running'", "", "");

    mysql_tquery(Connection, "DELETE FROM `odi_image_grants` WHERE `expires_at` < NOW() - INTERVAL 1 DAY", "", "");

    // Story fights are not tied to a county. salida rows belong to a clan id.
    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_story_points` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `code` VARCHAR(16) NOT NULL,\
        `kind` ENUM('salida','objeto','entrega') NOT NULL,\
        `clan_id` INT NOT NULL DEFAULT 0,\
        `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL, `a` FLOAT NOT NULL DEFAULT 0,\
        `interior` INT NOT NULL DEFAULT 0,\
        `world` INT NOT NULL DEFAULT 0,\
        UNIQUE KEY `uq_story_point` (`code`, `kind`, `clan_id`))", "", "");

    Preseason_CreateTable();

    // Frozen per-phase leaderboards for the web. kind 'preseason' + season_id N is taken right before
    // season N resets the counters (everything since the previous reset, so for N > 1 it also holds
    // season N-1). kind 'season' + season_id N is season N alone, taken when it closes.
    // playtime is lifetime (never reset), compare two snapshots for a per-phase value.
    mysql_tquery(Connection,
        "CREATE TABLE IF NOT EXISTS `season_stat_snapshots` (\
        `kind` ENUM('preseason','season') NOT NULL,\
        `season_id` INT NOT NULL,\
        `user_id` INT NOT NULL,\
        `name` VARCHAR(64) NOT NULL,\
        `clan_id` INT DEFAULT NULL,\
        `kills` INT NOT NULL DEFAULT 0,\
        `deaths` INT NOT NULL DEFAULT 0,\
        `score` INT NOT NULL DEFAULT 0,\
        `captures` INT NOT NULL DEFAULT 0,\
        `money` INT NOT NULL DEFAULT 0,\
        `playtime` INT NOT NULL DEFAULT 0,\
        `taken_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        PRIMARY KEY (`kind`, `season_id`, `user_id`),\
        INDEX `idx_season_stat_snapshots_kills` (`kind`, `season_id`, `kills`))", "", "");

    Season_LoadActive(SEASON_LOAD_BOOT, 0);
    Preseason_Load();
    return 1;
}
