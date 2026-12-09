#include <pp-hooks>

// Build for the EC2 with `pawncc gm.pwn ... WZ_PROD=1` (see server/scripts/deploy).
// Production credentials live in modules/db_credentials.inc, which is not in git
// (copy modules/db_credentials.example.inc and ask the owner for the values).
#if defined WZ_PROD
    #tryinclude "modules/db_credentials.inc"
    #if !defined SQL_PASS
        #error "WZ_PROD build needs server/gamemodes/modules/db_credentials.inc (see db_credentials.example.inc)"
    #endif
#else
    // DEV (docker-compose in the repo root)
    #define SQL_HOST "127.0.0.1"
    #define SQL_USER "root"
    #define SQL_PASS "admin"
    #define SQL_DB   "wz_db"
#endif

new TimerConnection[MAX_PLAYERS];
new MySQL:Connection;

forward bool:EnsureUsersColumn(const column[], const alterSql[]);
forward WZ_SetupDatabase();

hook OnGameModeInit()
{
    print("[DB] Conectando con la base de datos...");
    Connection = mysql_connect(SQL_HOST, SQL_USER, SQL_PASS, SQL_DB);

    if (Connection == MYSQL_INVALID_HANDLE || mysql_errno(Connection))
    {
        new err[128];
        mysql_error(err, sizeof err, Connection);
        printf("[DB ERROR] No se pudo conectar: %s", err);
        return 1;
    }

    print("[DB] Conexion exitosa.");

    // Do not yield here. pp-hooks aborts remaining OnGameModeInit hooks
    // (CEF_AddResource, CEF_RegisterEvent, zones, ...) if this callback yields.
    SetTimer("WZ_SetupDatabase", 0, false);
    return 1;
}

public WZ_SetupDatabase()
{
    CreateTablesIfNotExists();
    return 1;
}

stock CreateTablesIfNotExists()
{
    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `users` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `name` VARCHAR(24) NOT NULL UNIQUE,\
        `password` VARCHAR(100) NOT NULL,\
        `skin` INT DEFAULT 0,\
        `score` INT DEFAULT 0,\
        `money` INT DEFAULT 0,\
        `admin_level` INT DEFAULT 0,\
        `last_login` DATETIME,\
        `clan_id` INT DEFAULT NULL,\
        `clan_rank` INT DEFAULT NULL,\
        `clan_nickname` VARCHAR(24) DEFAULT NULL,\
        `clan_leader` TINYINT DEFAULT NULL,\
        `subdivision_id` INT DEFAULT NULL,\
        `vip_level` TINYINT NOT NULL DEFAULT 0,\
        `kills` INT NOT NULL DEFAULT 0,\
        `deaths` INT NOT NULL DEFAULT 0,\
        `captures` INT NOT NULL DEFAULT 0,\
        `playtime` INT NOT NULL DEFAULT 0,\
        `discord_id` VARCHAR(20) DEFAULT NULL UNIQUE,\
        `discord_name` VARCHAR(32) DEFAULT NULL UNIQUE,\
        INDEX `idx_users_kills` (`kills`),\
        INDEX `idx_users_captures` (`captures`),\
        INDEX `idx_users_score` (`score`),\
        INDEX `idx_users_money` (`money`),\
        INDEX `idx_users_playtime` (`playtime`))", "", "");

    yield 1;
    EnsureUsersColumn("vip_level",
        "ALTER TABLE `users` ADD COLUMN `vip_level` TINYINT NOT NULL DEFAULT 0 AFTER `subdivision_id`");
    EnsureUsersColumn("kills",
        "ALTER TABLE `users` \
         ADD COLUMN `kills` INT NOT NULL DEFAULT 0 AFTER `vip_level`, \
         ADD COLUMN `deaths` INT NOT NULL DEFAULT 0 AFTER `kills`, \
         ADD COLUMN `captures` INT NOT NULL DEFAULT 0 AFTER `deaths`, \
         ADD INDEX `idx_users_kills` (`kills`), \
         ADD INDEX `idx_users_captures` (`captures`)");
    if (!EnsureUsersColumn("playtime",
        "ALTER TABLE `users` \
         ADD COLUMN `playtime` INT NOT NULL DEFAULT 0 AFTER `captures`, \
         ADD INDEX `idx_users_playtime` (`playtime`)"))
    {
        SetTimer("LoadTopsFromDB", 500, false);
    }
    else
    {
        SetTimer("LoadTopsFromDB", 1500, false);
    }
    if (!EnsureUsersColumn("equipped_banner",
        "ALTER TABLE `users` \
         ADD COLUMN `equipped_banner` VARCHAR(32) NOT NULL DEFAULT 'warzone' AFTER `playtime`"))
    {
        SetTimer("CallingCards_LoadDefs", 500, false);
    }
    else
    {
        SetTimer("CallingCards_LoadDefs", 800, false);
    }
    EnsureUsersColumn("heals_given",
        "ALTER TABLE `users` \
         ADD COLUMN `heals_given` INT NOT NULL DEFAULT 0 AFTER `equipped_banner`, \
         ADD COLUMN `ammo_given` INT NOT NULL DEFAULT 0 AFTER `heals_given`, \
         ADD COLUMN `best_killstreak` INT NOT NULL DEFAULT 0 AFTER `ammo_given`");

    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `calling_card_defs` (\
        `key` VARCHAR(32) NOT NULL PRIMARY KEY,\
        `name` VARCHAR(48) NOT NULL,\
        `rarity` TINYINT NOT NULL DEFAULT 0,\
        `unlock_type` TINYINT NOT NULL DEFAULT 0,\
        `unlock_amount` INT NOT NULL DEFAULT 0,\
        `unlock_param` INT NOT NULL DEFAULT 0,\
        `sort_order` INT NOT NULL DEFAULT 0)", "", "");

    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `user_banner_unlocks` (\
        `user_id` INT NOT NULL,\
        `banner_key` VARCHAR(32) NOT NULL,\
        `unlocked_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        PRIMARY KEY (`user_id`, `banner_key`),\
        INDEX `idx_user_banner_unlocks_user` (`user_id`))", "", "");

    // Seed catalog (IGNORE keeps custom rows intact on restart). Split for PAWN string limits.
    // unlock_type: 0 DEFAULT 1 KILLS 2 CAPTURES 3 SCORE 4 WEAPON 5 VIP 6 PLAYTIME 7 KSTREAK 8 MONEY 9 DEATHS 10 HEALS 11 AMMO 12 ADMIN
    mysql_tquery(Connection,
                 "INSERT IGNORE INTO `calling_card_defs` \
                  (`key`, `name`, `rarity`, `unlock_type`, `unlock_amount`, `unlock_param`, `sort_order`) VALUES \
                  ('warzone', 'Warzone', 0, 0, 0, 0, 0), \
                  ('blood', 'Blood', 1, 1, 100, 0, 10), \
                  ('captor', 'Captor', 1, 2, 25, 0, 20), \
                  ('elite', 'Elite', 2, 3, 500, 0, 30), \
                  ('bitsplosion', 'Bitsplosion', 0, 0, 0, 0, 100), \
                  ('breakneck', 'Breakneck', 0, 0, 0, 0, 101), \
                  ('dead-eye', 'Dead Eye', 0, 0, 0, 0, 102), \
                  ('dialed-in', 'Dialed In', 0, 0, 0, 0, 103), \
                  ('gaze', 'Gaze', 0, 0, 0, 0, 104), \
                  ('see-you', 'See You', 0, 0, 0, 0, 105), \
                  ('soldier', 'Soldier', 0, 0, 0, 0, 106), \
                  ('target-dead', 'Target Dead', 0, 0, 0, 0, 107), \
                  ('trigger-finger', 'Trigger Finger', 0, 0, 0, 0, 108)", "", "");

    mysql_tquery(Connection,
                 "INSERT IGNORE INTO `calling_card_defs` \
                  (`key`, `name`, `rarity`, `unlock_type`, `unlock_amount`, `unlock_param`, `sort_order`) VALUES \
                  ('blind-lead', 'Blind Lead', 1, 4, 50, 34, 110), \
                  ('cowboy', 'Cowboy', 1, 4, 50, 29, 111), \
                  ('lay-waste', 'Lay Waste', 1, 4, 50, 31, 112), \
                  ('ocular-revenge', 'Ocular Revenge', 1, 4, 50, 25, 113), \
                  ('clear', 'Clear', 1, 6, 36000, 0, 114), \
                  ('piss-off', 'Piss Off', 1, 9, 100, 0, 115), \
                  ('capture-master', 'Capture Master', 2, 2, 50, 0, 120), \
                  ('chroma-flux', 'Chroma Flux', 2, 4, 100, 30, 121), \
                  ('mesmerizing-midori', 'Mesmerizing Midori', 2, 4, 100, 30, 122), \
                  ('eyes-on-fire', 'Eyes On Fire', 2, 4, 75, 34, 123), \
                  ('lounging', 'Lounging', 2, 4, 75, 31, 124), \
                  ('no-escape', 'No Escape', 2, 7, 10, 0, 125)", "", "");

    mysql_tquery(Connection,
                 "INSERT IGNORE INTO `calling_card_defs` \
                  (`key`, `name`, `rarity`, `unlock_type`, `unlock_amount`, `unlock_param`, `sort_order`) VALUES \
                  ('neon-tiger', 'Neon Tiger', 2, 10, 50, 0, 126), \
                  ('overdrive', 'Overdrive', 2, 11, 50, 0, 127), \
                  ('floating-forever', 'Floating Forever', 2, 6, 180000, 0, 128), \
                  ('keep-it-100', 'Keep It 100', 2, 8, 100000, 0, 129), \
                  ('you-bots', 'You Bots', 2, 1, 500, 0, 130), \
                  ('skkkrt', 'Skkkrt', 2, 3, 500, 0, 131), \
                  ('easy-money', 'Easy Money', 3, 7, 15, 0, 140), \
                  ('optics', 'Optics', 3, 4, 100, 34, 141), \
                  ('unfathomable-power', 'Unfathomable Power', 3, 4, 150, 30, 142), \
                  ('we-had-a-problem', 'We Had A Problem', 3, 6, 360000, 0, 143), \
                  ('worthy-to-rule', 'Worthy To Rule', 3, 12, 3, 0, 144)", "", "");

    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `clans` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `name` VARCHAR(32),\
        `tag` VARCHAR(10),\
        `color` VARCHAR(10),\
        `skin` INT,\
        `spawn_x` FLOAT,\
        `spawn_y` FLOAT,\
        `spawn_z` FLOAT,\
        `spawn_angle` FLOAT)", "", "");

    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `clan_ranks` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `clan_id` INT,\
        `name` VARCHAR(32),\
        `acronym` VARCHAR(10),\
        `level` INT)", "", "");

    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `clan_subdivisions` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `clan_id` INT,\
        `name` VARCHAR(32),\
        `acronym` VARCHAR(10),\
        `type` INT)", "", "");

    // skin_id is 20000+ (open.mp custom model range); NULL rows get 19999 + id at boot.
    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `skins_clan` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `clan_id` INT NOT NULL,\
        `name` VARCHAR(32) NOT NULL,\
        `skin_id` INT DEFAULT NULL UNIQUE,\
        `base_skin` INT NOT NULL DEFAULT 0,\
        `skin_nickname` VARCHAR(32) NOT NULL,\
        `requisite` ENUM('none','rank','subdivision') NOT NULL DEFAULT 'none',\
        `requisite_id` INT DEFAULT NULL,\
        INDEX `idx_skins_clan_clan` (`clan_id`))", "", "");

    // Custom weapon models per clan (custom_weapons.pwn). model_id is -2000 - id
    // (open.mp custom object range); offsets are tuned in game with /cwedit.
    // A clan may have several variants per base weapon; the lowest id is its default.
    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `clan_weapons` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `clan_id` INT NOT NULL,\
        `name` VARCHAR(32) NOT NULL,\
        `nickname` VARCHAR(32) NOT NULL,\
        `base_weapon` INT NOT NULL,\
        `model_id` INT DEFAULT NULL UNIQUE,\
        `off_x` FLOAT NOT NULL DEFAULT 0, `off_y` FLOAT NOT NULL DEFAULT 0, `off_z` FLOAT NOT NULL DEFAULT 0,\
        `rot_x` FLOAT NOT NULL DEFAULT 0, `rot_y` FLOAT NOT NULL DEFAULT 0, `rot_z` FLOAT NOT NULL DEFAULT 0,\
        `scale` FLOAT NOT NULL DEFAULT 1,\
        `damage_mult` FLOAT NOT NULL DEFAULT 1,\
        `clip_size` SMALLINT NOT NULL DEFAULT 0,\
        `fire_rate` FLOAT NOT NULL DEFAULT 1, `accuracy` FLOAT NOT NULL DEFAULT 1,\
        `bloom_shot` FLOAT NOT NULL DEFAULT 0, `bloom_move` FLOAT NOT NULL DEFAULT 0,\
        `bloom_max` FLOAT NOT NULL DEFAULT 0, `bloom_recover` FLOAT NOT NULL DEFAULT 0,\
        INDEX `idx_clan_weapons_clan` (`clan_id`, `base_weapon`))", "", "");
    // Custom parachutes per clan (custom_parachutes.pwn): backpack and canopy models
    // (-6000 - id / -6100 - id); offsets are tuned in game with /paraedit.
    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `clan_parachutes` (        `id` INT AUTO_INCREMENT PRIMARY KEY,        `clan_id` INT NOT NULL UNIQUE,        `pack_name` VARCHAR(32) NOT NULL,        `canopy_name` VARCHAR(32) NOT NULL,        `pk_x` FLOAT NOT NULL DEFAULT 0, `pk_y` FLOAT NOT NULL DEFAULT -0.1, `pk_z` FLOAT NOT NULL DEFAULT 0,        `pk_rx` FLOAT NOT NULL DEFAULT 0, `pk_ry` FLOAT NOT NULL DEFAULT 90, `pk_rz` FLOAT NOT NULL DEFAULT 0,        `pk_s` FLOAT NOT NULL DEFAULT 1,        `cn_x` FLOAT NOT NULL DEFAULT 0, `cn_y` FLOAT NOT NULL DEFAULT 0, `cn_z` FLOAT NOT NULL DEFAULT 2.5,        `cn_rx` FLOAT NOT NULL DEFAULT 0, `cn_ry` FLOAT NOT NULL DEFAULT 0, `cn_rz` FLOAT NOT NULL DEFAULT 0,        `cn_s` FLOAT NOT NULL DEFAULT 1)", "", "");
    // CRC32 of the variant's .txd ("0x3C344908", printed by prepare_weapon.py): warzone.asi
    // finds it in the 0.3.DL cache and draws its "wzicon" texture as the HUD weapon icon.
    await mysql_aquery(Connection,
        "SELECT COUNT(*) AS col_exists FROM INFORMATION_SCHEMA.COLUMNS \
         WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'clan_weapons' AND COLUMN_NAME = 'txd_crc'");
    new cwCrcColumn = 0;
    if (cache_num_rows())
        cache_get_value_name_int(0, "col_exists", cwCrcColumn);
    if (cwCrcColumn == 0)
    {
        mysql_tquery(Connection,
            "ALTER TABLE `clan_weapons` ADD COLUMN `txd_crc` VARCHAR(10) DEFAULT NULL", "", "");
        print("[DB] adding clan_weapons.txd_crc");
    }

    // Custom vehicles with their own model ids (custom_vehicles.pwn). Model id is
    // 15065 + id - 1; files server/models/<name>.dff/.txd, downloaded by 0.3.DL.
    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `custom_vehicles` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `name` VARCHAR(19) NOT NULL UNIQUE,\
        `nickname` VARCHAR(32) NOT NULL,\
        `parent_model` INT NOT NULL,\
        `handling` VARCHAR(255) DEFAULT NULL,\
        `colors` VARCHAR(96) DEFAULT NULL)", "", "");
    // CRC32 of the files ("0x3C344908", as 0.3.DL names them in its cache);
    // vehicle_files.py --check prints them.
    await mysql_aquery(Connection,
        "SELECT COUNT(*) AS col_exists FROM INFORMATION_SCHEMA.COLUMNS \
         WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'custom_vehicles' AND COLUMN_NAME = 'dff_crc'");
    new cvCrcColumns = 0;
    if (cache_num_rows())
        cache_get_value_name_int(0, "col_exists", cvCrcColumns);
    if (cvCrcColumns == 0)
    {
        mysql_tquery(Connection,
            "ALTER TABLE `custom_vehicles` ADD COLUMN `dff_crc` VARCHAR(10) DEFAULT NULL, \
             ADD COLUMN `txd_crc` VARCHAR(10) DEFAULT NULL", "", "");
        print("[DB] adding custom_vehicles.dff_crc / txd_crc");
    }
    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `zones` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `name` VARCHAR(32) NOT NULL,\
        `type` INT NOT NULL, \
        `min_x` FLOAT NOT NULL,\
        `min_y` FLOAT NOT NULL,\
        `max_x` FLOAT NOT NULL,\
        `max_y` FLOAT NOT NULL,\
        `clan_id` INT DEFAULT NULL,\
        `boundary_id` TINYINT NOT NULL DEFAULT 0,\
        `capture_time` INT NOT NULL DEFAULT 120000)", "", "");

    // One row per participant per successful zone conquest (denormalized history).
    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `zone_captures` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `user_id` INT NOT NULL,\
        `zone_id` INT NOT NULL,\
        `zone_name` VARCHAR(32) NOT NULL,\
        `clan_id` INT NOT NULL,\
        `previous_clan_id` INT DEFAULT NULL,\
        `captured_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        INDEX `idx_zone_captures_user` (`user_id`, `captured_at`),\
        INDEX `idx_zone_captures_clan` (`clan_id`, `captured_at`),\
        INDEX `idx_zone_captures_zone` (`zone_id`, `captured_at`))", "", "");

    // One row per counted combat kill (lifetime counter remains users.kills).
    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `kills` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `killer_id` INT NOT NULL,\
        `victim_id` INT NOT NULL,\
        `weapon` INT NOT NULL,\
        `killer_clan_id` INT DEFAULT NULL,\
        `victim_clan_id` INT DEFAULT NULL,\
        `killed_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,\
        INDEX `idx_kills_killer` (`killer_id`, `killed_at`),\
        INDEX `idx_kills_victim` (`victim_id`, `killed_at`))", "", "");

    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `pickups` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `clan_id` INT DEFAULT NULL,\
        `object_id` INT NOT NULL,\
        `type` INT NOT NULL,\
        `x` FLOAT NOT NULL,\
        `y` FLOAT NOT NULL,\
        `z` FLOAT NOT NULL,\
        `boundary_id` TINYINT NOT NULL DEFAULT 0)", "", "");

    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `clan_spawns` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `clan_id` INT NOT NULL,\
        `boundary_id` TINYINT NOT NULL DEFAULT 0,\
        `x` FLOAT NOT NULL,\
        `y` FLOAT NOT NULL,\
        `z` FLOAT NOT NULL,\
        `angle` FLOAT NOT NULL,\
        UNIQUE KEY `clan_boundary` (`clan_id`, `boundary_id`))", "", "");

    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `raids` (\
        `id` INT AUTO_INCREMENT PRIMARY KEY,\
        `status` VARCHAR(32))", "", "");

    mysql_tquery(Connection,
                 "CREATE TABLE IF NOT EXISTS `server_state` (\
        `id` TINYINT PRIMARY KEY DEFAULT 1,\
        `active_boundary_id` TINYINT NOT NULL DEFAULT 0,\
        `boundary_started_at` DATETIME NOT NULL)", "", "");

    // default row: Los Santos, rotation clock starts now (first install)
    mysql_tquery(Connection,
                 "INSERT IGNORE INTO server_state (id, active_boundary_id, boundary_started_at) \
                  VALUES (1, 0, NOW())", "", "");

    Season_CreateTables();
    Perks_CreateTables();
    ClanSkins_RegisterModels();
    CustomWeapons_RegisterModels();
    CustomParachutes_RegisterModels();
    CustomVehicles_Load();

    print("[DB] Tablas verificadas/creadas.");
}

// Returns true if the column already existed. ALTER is fire-and-forget.
stock bool:EnsureUsersColumn(const column[], const alterSql[])
{
    new query[256];
    mysql_format(Connection, query, sizeof query,
        "SELECT COUNT(*) AS col_exists FROM INFORMATION_SCHEMA.COLUMNS \
         WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'users' AND COLUMN_NAME = '%e'",
        column);
    await mysql_aquery(Connection, query);
    new count = 0;
    if (cache_num_rows())
        cache_get_value_name_int(0, "col_exists", count);
    if (count == 0)
    {
        mysql_tquery(Connection, alterSql, "", "");
        printf("[DB] adding users.%s", column);
        return false;
    }
    return true;
}
