#include <pp-hooks>

// Speed thresholds (km/h)
// Trotar (con o sin arma): max normal 22.5, threshold 24.0
#define MAX_SPEED_WALKING 24.0        // trotar (con o sin arma pesada)
#define SPEED_WALKING_KICK_THRESHOLD 24.0   // trotar por encima = penalizar (animaciones custom suelen pasar)
#define SPEED_WALKING_COUNT_TO_KICK 3
#define SPEED_WALKING_COOLDOWN_MS 1000
// Con arma pesada en mano: max 24; si pasa y NO apunta = penalizar (bug permite velocidad alta apuntando)
#define SPEED_HEAVY_WEAPON_KICK_THRESHOLD 24.0
#define SPEED_HEAVY_COUNT_TO_KICK 3
#define SPEED_HEAVY_COOLDOWN_MS 1000        // 1 seg entre cada cuenta
// Correr sin arma: normal ~43.5, SHIFT 48-51; 50+ = kick. Correr con arma pesada: max ~22, lo cubre la regla 24+ sin apuntar
#define SPEED_RUNNING_KICK_THRESHOLD 50.0   // solo correr SIN arma pesada y >= 50 = kick
#define SPEED_OVER50_COUNT_TO_KICK 3
#define SPEED_OVER50_COOLDOWN_MS 1000
#define MAX_VELOCITY_Z -0.3          // max Z velocity to consider own movement
#define CHECK_INTERVAL 200           // cada 200ms (subir = menos sensible a picos al cambiar arma/correr/disparar)
#define SPEED_DISPLAY_INTERVAL 1000  // mostrar velocidad cada 1 segundo
#define WEAPON_CHANGE_GRACE_MS 2000  // tras cambiar de arma no contar violacion (evita kick al cambiar+correr+disparar)

// Global variables
new LastSpeedCheck[MAX_PLAYERS];
new bool:ShowSpeed[MAX_PLAYERS];
new LastSpeedDisplayTime[MAX_PLAYERS];
new SpeedOver50Count[MAX_PLAYERS];
new LastSpeedOver50CountTime[MAX_PLAYERS];
new SpeedOver24HeavyCount[MAX_PLAYERS];
new LastSpeedOver24HeavyCountTime[MAX_PLAYERS];
new SpeedOver24WalkingCount[MAX_PLAYERS];
new LastSpeedOver24WalkingCountTime[MAX_PLAYERS];
new LastWeapon[MAX_PLAYERS];
new LastWeaponChangeTime[MAX_PLAYERS];

// Helper function: Get horizontal speed (km/h) - only X and Y, ignore Z
Float:GetPlayerHorizontalSpeed(playerid)
{
    new Float:vx, Float:vy, Float:vz;
    GetPlayerVelocity(playerid, vx, vy, vz);
    // Calculate speed using only X and Y components (horizontal)
    return floatsqroot(floatpower(vx, 2.0) + floatpower(vy, 2.0)) * 180.0;
}

// Check if player is running (KEY_SPRINT pressed)
stock IsPlayerRunning(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    if (IsPlayerInAnyVehicle(playerid)) return 0;
    
    new KEY:keys, KEY:updown, KEY:leftright;
    GetPlayerKeys(playerid, keys, updown, leftright);
    
    if (keys & KEY_SPRINT) return 1;
    return 0;
}

// Check if player has movement keys pressed (own movement)
stock IsPlayerMoving(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    if (IsPlayerInAnyVehicle(playerid)) return 0;
    
    new KEY:keys, KEY:updown, KEY:leftright;
    GetPlayerKeys(playerid, keys, updown, leftright);
    
    // Check if any movement key is pressed
    // updown: -128 (UP), 128 (DOWN), 0 (none)
    // leftright: -128 (LEFT), 128 (RIGHT), 0 (none)
    if (updown != 0 || leftright != 0)
        return 1;
    
    return 0;
}

// Check if player is holding a heavy weapon (M4, AK47, Sniper, Rifle)
stock IsPlayerHoldingHeavyWeapon(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    
    new weaponid = GetPlayerWeapon(playerid);
    
    if (weaponid == WEAPON_M4 || weaponid == WEAPON_AK47 || 
        weaponid == WEAPON_SNIPER || weaponid == WEAPON_RIFLE)
        return 1;
    
    return 0;
}

// Check if player is jumping (jump animation)
stock IsPlayerJumping(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    
    new anim = GetPlayerAnimationIndex(playerid);
    
    // Jump animations: 1195-1198
    if (1195 <= anim <= 1198) return 1;
    
    return 0;
}

// Check if player is falling (high negative Z velocity)
stock IsPlayerFalling(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    
    new Float:vx, Float:vy, Float:vz;
    GetPlayerVelocity(playerid, vx, vy, vz);
    
    // If Z velocity is too negative, player is falling
    if (vz < MAX_VELOCITY_Z) return 1;
    
    // Also check if Z velocity is too positive (being launched)
    if (vz > 0.3) return 1;
    
    return 0;
}

// Check if player is being pushed by vehicle/object
stock IsPlayerBeingPushed(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    
    // Check if player is surfing on a vehicle
    if (GetPlayerSurfingVehicleID(playerid) != INVALID_VEHICLE_ID) return 1;
    
    // Check if player is surfing on an object
    if (GetPlayerSurfingObjectID(playerid) != INVALID_OBJECT_ID) return 1;
    
    return 0;
}

// Check if player is in invalid animation (falling, hit, etc.)
stock IsPlayerInInvalidAnimation(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    
    new anim = GetPlayerAnimationIndex(playerid);
    
    // Falling animations: 1128-1134, 1208, 1130
    if ((1128 <= anim <= 1134) || anim == 1208 || anim == 1130) return 1;
    
    // Jump animations: 1195-1198
    if (1195 <= anim <= 1198) return 1;
    
    // Death/knockout animations (common ranges)
    if (1250 <= anim <= 1251) return 1; // drowning
    if (1538 <= anim <= 1544) return 1; // in water
    
    return 0;
}

// Detecta slide bug: crouch + sprint + down mientras apunta con arma 22-38 (logica basada en AntiSBA)
// No lo prevenimos; sirve para detectar y mostrarlo (o excluirlo de otras reglas si quisieras)
stock IsPlayerSlideBugging(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    if (GetPlayerState(playerid) != PLAYER_STATE_ONFOOT) return 0;
    if (GetPlayerSurfingVehicleID(playerid) != INVALID_VEHICLE_ID) return 0;
    
    new weaponid = GetPlayerWeapon(playerid);
    if (weaponid < 22 || weaponid > 38) return 0; // armas que permiten slide (rifles, etc.)
    
    if (!IsPlayerAiming(playerid)) return 0;
    
    new KEY:keys, KEY:updown, KEY:leftright;
    GetPlayerKeys(playerid, keys, updown, leftright);
    // AntiSBA: newkeys & 128 (DOWN) && newkeys & 8 (SPRINT) && newkeys & 2 (CROUCH)
    if (!(keys & KEY_CROUCH) || !(keys & KEY_SPRINT)) return 0;
    if (updown != KEY_DOWN) return 0; // 128 = hacia atras
    
    new Float:speed = GetPlayerHorizontalSpeed(playerid);
    if (speed < 5.0) return 0; // tiene que estar moviendose
    return 1;
}

// Obtener velocidad actual (para uso externo o comando)
stock Float:GetPlayerSpeed(playerid)
{
    return GetPlayerHorizontalSpeed(playerid);
}

// Mostrar velocidad al jugador una vez (estado claro: saltando/cayendo para no confundir)
stock ShowPlayerSpeedOnce(playerid)
{
    if (!IsPlayerConnected(playerid)) return;
    
    new Float:speed = GetPlayerHorizontalSpeed(playerid);
    
    if (GetPlayerState(playerid) != PLAYER_STATE_ONFOOT)
    {
        format(szString, sizeof(szString), "~ Velocidad: %.2f km/h (estado: vehiculo/otro)", speed);
    }
    else if (IsPlayerInInvalidAnimation(playerid) || IsPlayerJumping(playerid))
    {
        format(szString, sizeof(szString), "~ Velocidad: %.2f km/h | saltando/cayendo (la velocidad alta aqui es normal)", speed);
    }
    else if (IsPlayerFalling(playerid))
    {
        format(szString, sizeof(szString), "~ Velocidad: %.2f km/h | cayendo (la velocidad alta aqui es normal)", speed);
    }
    else if (IsPlayerSlideBugging(playerid))
    {
        format(szString, sizeof(szString), "~ Velocidad: %.2f km/h | slide bug (crouch+sprint+down apuntando)", speed);
    }
    else
    {
        if (IsPlayerRunning(playerid))
        {
            if (IsPlayerHoldingHeavyWeapon(playerid))
                format(szString, sizeof(szString), "~ Velocidad: %.2f km/h | corriendo | arma pesada", speed);
            else
                format(szString, sizeof(szString), "~ Velocidad: %.2f km/h | corriendo | sin arma pesada", speed);
        }
        else
        {
            if (IsPlayerHoldingHeavyWeapon(playerid))
                format(szString, sizeof(szString), "~ Velocidad: %.2f km/h | trotando | arma pesada", speed);
            else
                format(szString, sizeof(szString), "~ Velocidad: %.2f km/h | trotando | sin arma pesada", speed);
        }
    }
    SendClientMessage(playerid, 0xE0E0E0AA, szString);
}

// Comando: ver velocidad actual o activar/desactivar mostrar velocidad siempre
CMD:velocidad(playerid, params[])
{
    if (!IsPlayerConnected(playerid)) return 0;
    
    new opt[8];
    if (sscanf(params, "s[8]", opt) == 0)
    {
        if (strcmp(opt, "on", true) == 0)
        {
            ShowSpeed[playerid] = true;
            SendClientMessage(playerid, 0x90EE90AA, "Mostrar velocidad: ACTIVADO. Veras tu velocidad cada segundo.");
            return 1;
        }
        if (strcmp(opt, "off", true) == 0)
        {
            ShowSpeed[playerid] = false;
            SendClientMessage(playerid, 0xFFB6C1AA, "Mostrar velocidad: DESACTIVADO.");
            return 1;
        }
    }
    
    // Sin parametro: mostrar una vez
    ShowPlayerSpeedOnce(playerid);
    SendClientMessage(playerid, 0xB0B0B0AA, "Usa /velocidad on para ver la velocidad cada segundo, /velocidad off para parar.");
    return 1;
}

// Main hook: mostrar velocidad; kickear solo si 5 veces +50 km/h corriendo sin arma pesada
hook OnPlayerUpdate(playerid)
{
    new currentTime = GetTickCount();
    
    if (ShowSpeed[playerid] && (currentTime - LastSpeedDisplayTime[playerid] >= SPEED_DISPLAY_INTERVAL))
    {
        LastSpeedDisplayTime[playerid] = currentTime;
        ShowPlayerSpeedOnce(playerid);
    }
    
    if (currentTime - LastSpeedCheck[playerid] < CHECK_INTERVAL)
        return 1;
    
    LastSpeedCheck[playerid] = currentTime;
    
    // Solo considerar kick si: a pie, moviendose, no cayendo, no empujado, no saltando/anim invalida
    if (GetPlayerState(playerid) != PLAYER_STATE_ONFOOT) return 1;
    if (!IsPlayerMoving(playerid)) return 1;
    if (IsPlayerFalling(playerid)) return 1;
    if (IsPlayerBeingPushed(playerid)) return 1;
    if (IsPlayerInInvalidAnimation(playerid)) return 1;
    
    new Float:speed = GetPlayerHorizontalSpeed(playerid);
    
    // Detectar cambio de arma: no contar violaciones justo despues (cambiar arma + correr + disparar da picos)
    new currentWeapon = GetPlayerWeapon(playerid);
    if (currentWeapon != LastWeapon[playerid])
    {
        LastWeapon[playerid] = currentWeapon;
        LastWeaponChangeTime[playerid] = currentTime;
    }
    if (currentTime - LastWeaponChangeTime[playerid] < WEAPON_CHANGE_GRACE_MS)
        return 1;
    
    // Penalizar: trotando (sin correr) + velocidad > 24 (sin arma pesada; con arma pesada va en el bloque siguiente)
    if (!IsPlayerRunning(playerid) && !IsPlayerHoldingHeavyWeapon(playerid) && speed > SPEED_WALKING_KICK_THRESHOLD)
    {
        if (currentTime - LastSpeedOver24WalkingCountTime[playerid] >= SPEED_WALKING_COOLDOWN_MS)
        {
            LastSpeedOver24WalkingCountTime[playerid] = currentTime;
            SpeedOver24WalkingCount[playerid]++;
            if (SpeedOver24WalkingCount[playerid] >= SPEED_WALKING_COUNT_TO_KICK)
            {
                GetPlayerName(playerid, szName, sizeof(szName));
                printf("[ANTI-CHEAT] Kicked %s (ID: %d) - speed trotando sin arma pesada: %.2f km/h (>= 24 x%d veces)", szName, playerid, speed, SpeedOver24WalkingCount[playerid]);
                SendClientMessage(playerid, 0xFF0000AA, "Has sido expulsado: velocidad anormal al trotar (animaciones no permitidas).");
                SetTimerEx("KickPlayer", 1500, false, "d", playerid);
                SpeedOver24WalkingCount[playerid] = 0;
                return 1;
            }
        }
    }
    
    // Penalizar: arma pesada en mano + velocidad > 24 + NO apuntando (bug permite velocidad alta al apuntar, no penalizamos eso)
    if (IsPlayerHoldingHeavyWeapon(playerid) && speed > SPEED_HEAVY_WEAPON_KICK_THRESHOLD && !IsPlayerAiming(playerid))
    {
        if (currentTime - LastSpeedOver24HeavyCountTime[playerid] >= SPEED_HEAVY_COOLDOWN_MS)
        {
            LastSpeedOver24HeavyCountTime[playerid] = currentTime;
            SpeedOver24HeavyCount[playerid]++;
            if (SpeedOver24HeavyCount[playerid] >= SPEED_HEAVY_COUNT_TO_KICK)
            {
                GetPlayerName(playerid, szName, sizeof(szName));
                printf("[ANTI-CHEAT] Kicked %s (ID: %d) - speed con arma pesada sin apuntar: %.2f km/h (>= 24 x%d veces)", szName, playerid, speed, SpeedOver24HeavyCount[playerid]);
                SendClientMessage(playerid, 0xFF0000AA, "Has sido expulsado: velocidad anormal con arma pesada (animaciones no permitidas).");
                SetTimerEx("KickPlayer", 1500, false, "d", playerid);
                SpeedOver24HeavyCount[playerid] = 0;
                return 1;
            }
        }
    }
    
    // Penalizar solo si: corriendo + SIN arma pesada + >= 50 km/h (correr con arma pesada max ~22, va en regla 24+ sin apuntar)
    if (IsPlayerRunning(playerid) && !IsPlayerHoldingHeavyWeapon(playerid) && speed >= SPEED_RUNNING_KICK_THRESHOLD)
    {
        // Cooldown: contar como "una vez" como maximo cada 2 segundos (evita 5 frames seguidos = 1 evento)
        if (currentTime - LastSpeedOver50CountTime[playerid] >= SPEED_OVER50_COOLDOWN_MS)
        {
            LastSpeedOver50CountTime[playerid] = currentTime;
            SpeedOver50Count[playerid]++;
            
            if (SpeedOver50Count[playerid] >= SPEED_OVER50_COUNT_TO_KICK)
            {
                GetPlayerName(playerid, szName, sizeof(szName));
                printf("[ANTI-CHEAT] Kicked %s (ID: %d) - speed corriendo sin arma pesada: %.2f km/h (>= 50 x%d veces)", szName, playerid, speed, SpeedOver50Count[playerid]);
                SendClientMessage(playerid, 0xFF0000AA, "Has sido expulsado: velocidad anormal al correr (animaciones no permitidas).");
                SetTimerEx("KickPlayer", 1500, false, "d", playerid);
                SpeedOver50Count[playerid] = 0;
                return 1;
            }
        }
    }
    else
    {
        // Si no supera 50 o no esta en condicion de cuenta, no resetear el contador aqui (solo en spawn/disconnect)
        // asi 5 "rachas" separadas en el tiempo siguen sumando
    }
    
    return 1;
}

hook OnPlayerSpawn(playerid)
{
    LastSpeedCheck[playerid] = 0;
    SpeedOver50Count[playerid] = 0;
    LastSpeedOver50CountTime[playerid] = 0;
    SpeedOver24HeavyCount[playerid] = 0;
    LastSpeedOver24HeavyCountTime[playerid] = 0;
    SpeedOver24WalkingCount[playerid] = 0;
    LastSpeedOver24WalkingCountTime[playerid] = 0;
    LastWeapon[playerid] = GetPlayerWeapon(playerid);
    LastWeaponChangeTime[playerid] = 0;
    return 1;
}

hook OnPlayerDisconnect(playerid, reason)
{
    LastSpeedCheck[playerid] = 0;
    ShowSpeed[playerid] = false;
    SpeedOver50Count[playerid] = 0;
    LastSpeedOver50CountTime[playerid] = 0;
    SpeedOver24HeavyCount[playerid] = 0;
    LastSpeedOver24HeavyCountTime[playerid] = 0;
    SpeedOver24WalkingCount[playerid] = 0;
    LastSpeedOver24WalkingCountTime[playerid] = 0;
    return 1;
}
