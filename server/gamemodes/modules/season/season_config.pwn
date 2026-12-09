// Tunable values for the season system. No magic numbers in season logic.

#define SEASON_PRESENCE_TICK_MS         (60000)
#define SEASON_INFLUENCE_PER_MINUTE     (1)
// Passive influence: full rate up to the soft cap (minutes per day), then one point every N minutes.
#define SEASON_PASSIVE_SOFT_CAP         (120)
#define SEASON_PASSIVE_SLOW_EVERY       (3)
#define SEASON_ACTIVE_MEMBER_DAYS       (7)
#define SEASON_MIN_MULT                 (0.1)
#define SEASON_MAX_MULT                 (5.0)
#define SEASON_LORE_NOTICE_DELAY_MS     (4000)
#define SEASON_RANKING_LIMIT            (15)

#define SEASON_LOAD_BOOT                (0)
#define SEASON_LOAD_ACTIVATED           (1)
#define SEASON_LOAD_RELOAD              (2)
#define SEASON_LOAD_CHAPTER             (3)

#define ODI_SHOW_DELAY_MS               (200)
#define ODI_REQUEST_COOLDOWN_MS         (300)
#define ODI_CHUNK_SIZE                  (800)
#define ODI_MAX_TEXT                    (4096)
#define ODI_MAX_LIST                    (60)
#define ODI_IMAGE_TOKEN_TTL_SECS        (60)
// Site that serves /api/odi/img/<token> (web/ on the EC2, web-app/ locally).
#if defined WZ_PROD
    #define ODI_IMAGE_BASE_URL          "http://54.21.18.16"
#else
    #define ODI_IMAGE_BASE_URL          "http://127.0.0.1:3000"
#endif

#define CINE_MAX_STEPS                  (24)
#define CINE_QUEUE_SIZE                 (4)
#define CINE_START_DELAY_MS             (600)
#define CINE_END_DELAY_MS               (400)

// Season events (antenna signal, truck, HVT).
#define EV_TYPE_NONE                    (0)
#define EV_TYPE_SIGNAL                  (1)
#define EV_TYPE_TRUCK                   (2)
#define EV_TYPE_HVT                     (3)

#define EV_KIND_HOURLY                  (0)
// Slot kept so EV_KIND_CANON stays aligned with the season_events.kind enum.
// Mini-canonical events are not a mode of signal/truck/hvt.
#define EV_KIND_MINI                    (1)
#define EV_KIND_CANON                   (2)

#define EV_SCHEDULER_MS                 (30000)
#define EV_TICK_MS                      (1000)
#define EV_DURATION_SECS                (900)
#define EV_ANNOUNCE_MINUTE              (58)
#define EV_MAX_CLANS                    (16)

#define EV_SIGNAL_RADIUS                (25.0)
#define EV_SIGNAL_HOLD_SECS             (180)
#define EV_SIGNAL_OBJECT_MODEL          (3763)

#define EV_HVT_RADIUS                   (8.0)
#define EV_HVT_HOLD_SECS                (60)
#define EV_HVT_SKIN                     (295)

#define EV_TRUCK_MODEL                  (428)
#define EV_TRUCK_HEALTH                 (2500.0)
#define EV_TRUCK_DEST_RADIUS            (8.0)
#define EV_TRUCK_ESCORT_RADIUS          (40.0)

#define EV_ZONE_HALF_SIZE               (45.0)
#define EV_ZONE_COLOR                   0x4DFF6A66

#define EV_CLAN_INFLUENCE               (150)
#define EV_PARTICIPANT_INFLUENCE        (20)
// Personal money for each participant of the winning clan.
#define EV_MONEY_HOURLY                 (3000)
#define EV_MONEY_MINI                   (3000)
#define EV_MONEY_CANON                  (6000)

#define SEASON_DENY_TEXT                "No tienes permisos para usar este comando."

#define COLOR_SEASON                    0xC8B560FF
#define COLOR_ODI                       0x9FD36BFF
