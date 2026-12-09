#include <pp-hooks>

#include <interpolate_weather>

#include <winteredition>

#define WEATHER_CHANGE_INTERVAL (30 * 60 * 1000) // 30 minutes in milliseconds

// Weather type enum
enum E_WEATHER_TYPE {
    WEATHER_TYPE_BLUE_SKY,
    WEATHER_TYPE_STORMY,
    WEATHER_TYPE_CLOUDY_FOGGY,
    WEATHER_TYPE_HEAT_WAVES,
    WEATHER_TYPE_DULL,
    WEATHER_TYPE_SANDSTORM,
    WEATHER_TYPE_VERY_DARK,
    WEATHER_TYPE_WINTER,
    WEATHER_TYPE_SNOWSTORM
}

// Weather ID to type mapping
new const WeatherTypeMap[24] = {
    WEATHER_TYPE_BLUE_SKY,      // 0 - EXTRASUNNY_LA
    WEATHER_TYPE_BLUE_SKY,      // 1 - SUNNY_LA
    WEATHER_TYPE_BLUE_SKY,      // 2 - EXTRASUNNY_SMOG_LA
    WEATHER_TYPE_BLUE_SKY,      // 3 - SUNNY_SMOG_LA
    WEATHER_TYPE_CLOUDY_FOGGY,  // 4 - CLOUDY_LA
    WEATHER_TYPE_STORMY,        // 5 - RAINY_SF
    WEATHER_TYPE_STORMY,        // 6 - FOGGY_SF
    WEATHER_TYPE_CLOUDY_FOGGY,  // 7 - SUNNY_SF
    WEATHER_TYPE_STORMY,        // 8 - EXTRASUNNY_SF
    WEATHER_TYPE_CLOUDY_FOGGY,  // 9 - CLOUDY_SF
    WEATHER_TYPE_HEAT_WAVES,    // 10 - EXTRASUNNY_VEGAS
    WEATHER_TYPE_BLUE_SKY,      // 11 - SUNNY_VEGAS
    WEATHER_TYPE_DULL,          // 12 - CLOUDY_VEGAS
    WEATHER_TYPE_DULL,          // 13 - EXTRASUNNY_COUNTRYSIDE
    WEATHER_TYPE_DULL,          // 14 - SUNNY_COUNTRYSIDE
    WEATHER_TYPE_DULL,          // 15 - CLOUDY_COUNTRYSIDE
    WEATHER_TYPE_STORMY,        // 16 - RAINY_COUNTRYSIDE
    WEATHER_TYPE_HEAT_WAVES,    // 17 - EXTRASUNNY_DESERT
    WEATHER_TYPE_HEAT_WAVES,    // 18 - SUNNY_DESERT
    WEATHER_TYPE_SANDSTORM,     // 19 - SANDSTORM_DESERT
    WEATHER_TYPE_CLOUDY_FOGGY,  // 20 - UNDERWATER
    WEATHER_TYPE_VERY_DARK,     // 21 - EXTRACOLOURS_1
    WEATHER_TYPE_VERY_DARK,     // 22 - EXTRACOLOURS_2
    WEATHER_TYPE_VERY_DARK      // 23 - (changed from SPECIAL to avoid bugs)
};

// Cloudy/cold weather IDs suitable for winter (no rain, no special effects)
// These will be used as base visual weather for winter and snowstorm
// Excludes 21/22 (EXTRACOLOURS) — buggy night lighting.
new const WinterBaseWeathers[] = {
    4,  // CLOUDY_LA - cloudy, cold looking
    6,  // FOGGY_SF - foggy, cold
    7,  // SUNNY_SF - slightly cloudy
    9,  // CLOUDY_SF - cloudy
    12, // CLOUDY_VEGAS - cloudy, dull
    13, // EXTRASUNNY_COUNTRYSIDE - dull
    14, // SUNNY_COUNTRYSIDE - dull
    15  // CLOUDY_COUNTRYSIDE - cloudy, dull
};

// Weather pool: 0-20 (excluding buggy 21/22/23) + virtual 24 (WINTER) / 25 (SNOWSTORM)
new const Weathers[] = {
    0,  // EXTRASUNNY_LA
    1,  // SUNNY_LA
    2,  // EXTRASUNNY_SMOG_LA
    3,  // SUNNY_SMOG_LA
    4,  // CLOUDY_LA
    5,  // RAINY_SF
    6,  // FOGGY_SF
    7,  // SUNNY_SF
    8,  // EXTRASUNNY_SF
    9,  // CLOUDY_SF
    10, // EXTRASUNNY_VEGAS
    11, // SUNNY_VEGAS
    12, // CLOUDY_VEGAS
    13, // EXTRASUNNY_COUNTRYSIDE
    14, // SUNNY_COUNTRYSIDE
    15, // CLOUDY_COUNTRYSIDE
    16, // RAINY_COUNTRYSIDE
    17, // EXTRASUNNY_DESERT
    18, // SUNNY_DESERT
    19, // SANDSTORM_DESERT
    20, // UNDERWATER
    24, // WINTER (cold breath) - virtual, uses random cloudy weather
    25  // SNOWSTORM (snowflakes) - virtual, uses random cloudy weather
};

// 15 different hours (0-23)
new const Hours[15] = {
    0,   // Midnight
    2,   // 2 AM
    4,   // 4 AM
    6,   // 6 AM (Dawn)
    8,   // 8 AM
    10,  // 10 AM
    12,  // Noon
    14,  // 2 PM
    16,  // 4 PM
    18,  // 6 PM (Dusk)
    20,  // 8 PM
    21,  // 9 PM
    22,  // 10 PM
    23,  // 11 PM
    1    // 1 AM
};

new WeatherChangeTimer;
new LastWeatherChange = 0;
new E_WEATHER_TYPE:CurrentWeatherType = WEATHER_TYPE_BLUE_SKY;
new gAppliedWeather = 1;
new gAppliedHour = 12;
new gSavedWeather = 1;
new gSavedHour = 12;
new bool:gWeatherLocked = false;
#define MIN_WEATHER_CHANGE_INTERVAL 5000 // Minimum 5 seconds between manual changes

// Helper functions to activate/deactivate winter effects
stock ActivateWinterEffects(playerid, E_WEATHER_TYPE:weatherType)
{
    // Deactivate all winter effects first
    if(Winter_GetColdBreathStatus(playerid))
        Winter_SetColdBreathStatus(playerid);
    if(Winter_GetSnowflakeStatus(playerid))
        Winter_SetSnowflakeStatus(playerid);
    if(Winter_GetSnowObjStatus(playerid))
        Winter_ShowSnowObjects(playerid); // Toggle off if active
    
    // Activate based on weather type
    switch(weatherType)
    {
        case WEATHER_TYPE_WINTER:
        {
            // Activate cold breath (humo) + snow objects (NO copos)
            if(!Winter_GetColdBreathStatus(playerid))
                Winter_SetColdBreathStatus(playerid);
            if(!Winter_GetSnowObjStatus(playerid))
                Winter_ShowSnowObjects(playerid); // Toggle on
        }
        case WEATHER_TYPE_SNOWSTORM:
        {
            // Activate cold breath (humo) + snowflakes (copos) + snow objects
            if(!Winter_GetColdBreathStatus(playerid))
                Winter_SetColdBreathStatus(playerid);
            if(!Winter_GetSnowflakeStatus(playerid))
                Winter_SetSnowflakeStatus(playerid);
            if(!Winter_GetSnowObjStatus(playerid))
                Winter_ShowSnowObjects(playerid); // Toggle on
        }
    }
}

stock DeactivateWinterEffects(playerid)
{
    // Force deactivate all winter effects
    // For cold breath and snowflakes, toggle only if active
    if(Winter_GetColdBreathStatus(playerid))
        Winter_SetColdBreathStatus(playerid);
    if(Winter_GetSnowflakeStatus(playerid))
        Winter_SetSnowflakeStatus(playerid);
    
    // For snow objects, we need to ensure they're off
    // Since Winter_ShowSnowObjects is a toggle, we check status first
    // If active, toggle to turn off. If already off, do nothing.
    if(Winter_GetSnowObjStatus(playerid))
    {
        Winter_ShowSnowObjects(playerid); // Toggle off
        // Double-check to ensure it's off (in case of sync issues)
        if(Winter_GetSnowObjStatus(playerid))
            Winter_ShowSnowObjects(playerid); // Toggle again if still on
    }
}

// Time of day segments
enum E_TIME_SEGMENT {
    TIME_DAWN,       // 0-5
    TIME_MORNING,    // 6-11
    TIME_AFTERNOON,  // 12-17
    TIME_NIGHT       // 18-23
}

stock E_TIME_SEGMENT:GetTimeSegment(hour)
{
    if(hour >= 0 && hour < 6) return TIME_DAWN;
    else if(hour >= 6 && hour < 12) return TIME_MORNING;
    else if(hour >= 12 && hour < 18) return TIME_AFTERNOON;
    else return TIME_NIGHT;
}

stock GetWeatherMessage(weatherid, hour, message[], maxlen)
{
    new E_WEATHER_TYPE:weatherType;
    new E_TIME_SEGMENT:timeSegment = GetTimeSegment(hour);
    
    // Get weather type (handle virtual weather IDs 24 and 25)
    if(weatherid == 24)
        weatherType = WEATHER_TYPE_WINTER;
    else if(weatherid == 25)
        weatherType = WEATHER_TYPE_SNOWSTORM;
    else if(weatherid >= 0 && weatherid < sizeof(WeatherTypeMap))
        weatherType = E_WEATHER_TYPE:WeatherTypeMap[weatherid];
    else
        weatherType = WEATHER_TYPE_BLUE_SKY;
    
    // Generate message based on weather type and time
    switch(weatherType)
    {
        case WEATHER_TYPE_BLUE_SKY:
        {
            switch(timeSegment)
            {
                case TIME_DAWN: format(message, maxlen, "[CLIMA] Entraremos a un clima despejado para esta madrugada");
                case TIME_MORNING: format(message, maxlen, "[CLIMA] Entraremos a un clima despejado para esta manana");
                case TIME_AFTERNOON: format(message, maxlen, "[CLIMA] Entraremos a un clima despejado para esta tarde");
                case TIME_NIGHT: format(message, maxlen, "[CLIMA] Entraremos a un clima despejado para esta noche");
            }
        }
        case WEATHER_TYPE_STORMY:
        {
            switch(timeSegment)
            {
                case TIME_DAWN: format(message, maxlen, "[CLIMA] Se pronostican tormentas para esta madrugada");
                case TIME_MORNING: format(message, maxlen, "[CLIMA] Se pronostican tormentas para esta manana");
                case TIME_AFTERNOON: format(message, maxlen, "[CLIMA] Se pronostican tormentas para esta tarde");
                case TIME_NIGHT: format(message, maxlen, "[CLIMA] Se pronostican tormentas para esta noche");
            }
        }
        case WEATHER_TYPE_CLOUDY_FOGGY:
        {
            switch(timeSegment)
            {
                case TIME_DAWN: format(message, maxlen, "[CLIMA] Condiciones nubladas y con niebla para esta madrugada");
                case TIME_MORNING: format(message, maxlen, "[CLIMA] Condiciones nubladas y con niebla para esta manana");
                case TIME_AFTERNOON: format(message, maxlen, "[CLIMA] Condiciones nubladas y con niebla para esta tarde");
                case TIME_NIGHT: format(message, maxlen, "[CLIMA] Condiciones nubladas y con niebla para esta noche");
            }
        }
        case WEATHER_TYPE_HEAT_WAVES:
        {
            switch(timeSegment)
            {
                case TIME_DAWN: format(message, maxlen, "[CLIMA] Olas de calor extremas se esperan para esta madrugada");
                case TIME_MORNING: format(message, maxlen, "[CLIMA] Olas de calor extremas se esperan para esta manana");
                case TIME_AFTERNOON: format(message, maxlen, "[CLIMA] Olas de calor extremas se esperan para esta tarde");
                case TIME_NIGHT: format(message, maxlen, "[CLIMA] Olas de calor extremas se esperan para esta noche");
            }
        }
        case WEATHER_TYPE_DULL:
        {
            switch(timeSegment)
            {
                case TIME_DAWN: format(message, maxlen, "[CLIMA] Cielo opaco y sin color para esta madrugada");
                case TIME_MORNING: format(message, maxlen, "[CLIMA] Cielo opaco y sin color para esta manana");
                case TIME_AFTERNOON: format(message, maxlen, "[CLIMA] Cielo opaco y sin color para esta tarde");
                case TIME_NIGHT: format(message, maxlen, "[CLIMA] Cielo opaco y sin color para esta noche");
            }
        }
        case WEATHER_TYPE_SANDSTORM:
        {
            switch(timeSegment)
            {
                case TIME_DAWN: format(message, maxlen, "[CLIMA] Tormenta de arena inminente para esta madrugada");
                case TIME_MORNING: format(message, maxlen, "[CLIMA] Tormenta de arena inminente para esta manana");
                case TIME_AFTERNOON: format(message, maxlen, "[CLIMA] Tormenta de arena inminente para esta tarde");
                case TIME_NIGHT: format(message, maxlen, "[CLIMA] Tormenta de arena inminente para esta noche");
            }
        }
        case WEATHER_TYPE_VERY_DARK:
        {
            switch(timeSegment)
            {
                case TIME_DAWN: format(message, maxlen, "[CLIMA] Condiciones muy oscuras con cielo degradado para esta madrugada");
                case TIME_MORNING: format(message, maxlen, "[CLIMA] Condiciones muy oscuras con cielo degradado para esta manana");
                case TIME_AFTERNOON: format(message, maxlen, "[CLIMA] Condiciones muy oscuras con cielo degradado para esta tarde");
                case TIME_NIGHT: format(message, maxlen, "[CLIMA] Condiciones muy oscuras con cielo degradado para esta noche");
            }
        }
        case WEATHER_TYPE_WINTER:
        {
            switch(timeSegment)
            {
                case TIME_DAWN: format(message, maxlen, "[CLIMA] Va a bajar mucho la temperatura para esta madrugada");
                case TIME_MORNING: format(message, maxlen, "[CLIMA] Va a bajar mucho la temperatura para esta manana");
                case TIME_AFTERNOON: format(message, maxlen, "[CLIMA] Va a bajar mucho la temperatura para esta tarde");
                case TIME_NIGHT: format(message, maxlen, "[CLIMA] Va a bajar mucho la temperatura para esta noche");
            }
        }
        case WEATHER_TYPE_SNOWSTORM:
        {
            switch(timeSegment)
            {
                case TIME_DAWN: format(message, maxlen, "[CLIMA] Tormenta de nieve inminente para esta madrugada");
                case TIME_MORNING: format(message, maxlen, "[CLIMA] Tormenta de nieve inminente para esta manana");
                case TIME_AFTERNOON: format(message, maxlen, "[CLIMA] Tormenta de nieve inminente para esta tarde");
                case TIME_NIGHT: format(message, maxlen, "[CLIMA] Tormenta de nieve inminente para esta noche");
            }
        }
    }

    // append weather ID and hour for debugging
    new suffix[32];
    format(suffix, sizeof suffix, " (ID: %d | %02d:00)", weatherid, hour);
    strcat(message, suffix, maxlen);

    return 1;
}

hook OnGameModeInit()
{
    // Initialize current weather type
    CurrentWeatherType = WEATHER_TYPE_BLUE_SKY;
    
    // Set initial random weather and time
    ChangeWeatherAndTime();
    
    // Start timer for automatic weather/time changes every 30 minutes
    WeatherChangeTimer = SetTimer("OnWeatherChangeTimer", WEATHER_CHANGE_INTERVAL, true);
    
    return 1;
}

hook OnGameModeExit()
{
    // Kill the timer when gamemode exits
    if(WeatherChangeTimer != 0)
    {
        KillTimer(WeatherChangeTimer);
        WeatherChangeTimer = 0;
    }
    return 1;
}

forward OnWeatherChangeTimer();
public OnWeatherChangeTimer()
{
    if (gWeatherLocked)
        return 1;
    ChangeWeatherAndTime();
    return 1;
}

stock ChangeWeatherAndTime()
{
    if (gWeatherLocked)
        return 0;

    // Select random weather and hour
    new randomWeather = random(sizeof(Weathers));
    new randomHour = random(sizeof(Hours));
    
    new selectedWeather = Weathers[randomWeather];
    new selectedHour = Hours[randomHour];
    
    // Get weather type for winter effects (handle virtual weather IDs 24 and 25)
    new E_WEATHER_TYPE:newWeatherType;
    new visualWeatherID = selectedWeather;
    
    if(selectedWeather == 24)
    {
        newWeatherType = WEATHER_TYPE_WINTER;
        // Select random cloudy/cold weather for visual
        visualWeatherID = WinterBaseWeathers[random(sizeof(WinterBaseWeathers))];
    }
    else if(selectedWeather == 25)
    {
        newWeatherType = WEATHER_TYPE_SNOWSTORM;
        // Select random cloudy/cold weather for visual
        visualWeatherID = WinterBaseWeathers[random(sizeof(WinterBaseWeathers))];
    }
    else if(selectedWeather >= 0 && selectedWeather < sizeof(WeatherTypeMap))
    {
        newWeatherType = E_WEATHER_TYPE:WeatherTypeMap[selectedWeather];
    }
    else
    {
        newWeatherType = WEATHER_TYPE_BLUE_SKY;
    }
    
    // Always deactivate winter effects first if changing to non-winter weather
    // This ensures effects are removed even if state was out of sync
    if(newWeatherType != WEATHER_TYPE_WINTER && newWeatherType != WEATHER_TYPE_SNOWSTORM)
    {
        foreach(new i : Player)
        {
            DeactivateWinterEffects(i);
        }
    }
    
    // Change time first (to minute 0, as required by interpolation system)
    SetMyWorldTime(selectedHour, 0);
    
    // Change weather with interpolation (this will also set time to minute 0)
    // InterpolateWeather now has its own player check
    InterpolateWeather(visualWeatherID);
    
    // Activate winter effects for all players if new weather is winter type
    if(newWeatherType == WEATHER_TYPE_WINTER || newWeatherType == WEATHER_TYPE_SNOWSTORM)
    {
        foreach(new i : Player)
        {
            ActivateWinterEffects(i, newWeatherType);
        }
    }
    
    // Update current weather type
    CurrentWeatherType = newWeatherType;
    gAppliedWeather = visualWeatherID;
    gAppliedHour = selectedHour;
    
    // Generate and send weather message to all players
    // Use selectedWeather (24 or 25) for message generation, not visualWeatherID
    GetWeatherMessage(selectedWeather, selectedHour, szString, sizeof(szString));
    SendClientMessageToAll(0x87CEEBFF, szString); // Sky blue color
    
    // Log the change (optional, for debugging)
    printf("[WEATHER] Changed to weather type %d (visual: %d) at hour %d:00", selectedWeather, visualWeatherID, selectedHour);
    
    return 1;
}

// Function to manually trigger weather/time change (optional, for admin commands)
stock ForceWeatherChange()
{
    ChangeWeatherAndTime();
    return 1;
}

// Sync winter effects for a player (call this when needed)
stock SyncPlayerWinterEffects(playerid)
{
    if(!IsPlayerConnected(playerid)) return 0;
    
    // Sync winter effects based on current weather
    if(CurrentWeatherType == WEATHER_TYPE_WINTER || CurrentWeatherType == WEATHER_TYPE_SNOWSTORM)
    {
        ActivateWinterEffects(playerid, CurrentWeatherType);
    }
    else
    {
        DeactivateWinterEffects(playerid);
    }
    
    return 1;
}

// Sync winter effects for all connected players (called periodically)
forward SyncAllPlayersWinterEffects();
public SyncAllPlayersWinterEffects()
{
    foreach(new i : Player)
    {
        SyncPlayerWinterEffects(i);
    }
    return 1;
}

// Function to force winter weather
stock ForceWinterWeather()
{
    if (gWeatherLocked)
        return 0;
    // Select random hour
    new randomHour = random(sizeof(Hours));
    new selectedHour = Hours[randomHour];
    
    // Select random cloudy/cold weather for visual
    new visualWeatherID = WinterBaseWeathers[random(sizeof(WinterBaseWeathers))];
    
    // Deactivate winter effects if changing from another winter weather
    if(CurrentWeatherType == WEATHER_TYPE_SNOWSTORM)
    {
        foreach(new i : Player)
        {
            DeactivateWinterEffects(i);
        }
    }
    
    // Change time first
    SetMyWorldTime(selectedHour, 0);
    
    // Change weather with interpolation
    InterpolateWeather(visualWeatherID);
    
    // Activate winter effects (cold breath only)
    foreach(new i : Player)
    {
        ActivateWinterEffects(i, WEATHER_TYPE_WINTER);
    }
    
    // Update current weather type
    CurrentWeatherType = WEATHER_TYPE_WINTER;
    gAppliedWeather = visualWeatherID;
    gAppliedHour = selectedHour;
    
    // Generate and send weather message
    GetWeatherMessage(24, selectedHour, szString, sizeof(szString)); // 24 = WINTER
    SendClientMessageToAll(0x87CEEBFF, szString);
    
    printf("[WEATHER] Forced winter weather (visual: %d) at hour %d:00", visualWeatherID, selectedHour);
    
    return 1;
}

// Function to force snowstorm weather
stock ForceSnowstormWeather()
{
    if (gWeatherLocked)
        return 0;
    // Select random hour
    new randomHour = random(sizeof(Hours));
    new selectedHour = Hours[randomHour];
    
    // Select random cloudy/cold weather for visual
    new visualWeatherID = WinterBaseWeathers[random(sizeof(WinterBaseWeathers))];
    
    // Deactivate winter effects if changing from another winter weather
    if(CurrentWeatherType == WEATHER_TYPE_WINTER)
    {
        foreach(new i : Player)
        {
            DeactivateWinterEffects(i);
        }
    }
    
    // Change time first
    SetMyWorldTime(selectedHour, 0);
    
    // Change weather with interpolation
    InterpolateWeather(visualWeatherID);
    
    // Activate winter effects (snowflakes only)
    foreach(new i : Player)
    {
        ActivateWinterEffects(i, WEATHER_TYPE_SNOWSTORM);
    }
    
    // Update current weather type
    CurrentWeatherType = WEATHER_TYPE_SNOWSTORM;
    gAppliedWeather = visualWeatherID;
    gAppliedHour = selectedHour;
    
    // Generate and send weather message
    GetWeatherMessage(25, selectedHour, szString, sizeof(szString)); // 25 = SNOWSTORM
    SendClientMessageToAll(0x87CEEBFF, szString);
    
    printf("[WEATHER] Forced snowstorm weather (visual: %d) at hour %d:00", visualWeatherID, selectedHour);
    
    return 1;
}

CMD:cambiarclima(playerid, params[])
{
    if (gWeatherLocked)
        return SendClientMessage(playerid, COLOR_CRIMSON, "El clima esta fijo mientras corre un evento.");
    // Admin level 3 check
    if(Player[playerid][AdminLevel] < 3)
        return SendClientMessage(playerid, COLOR_CRIMSON, "No tienes permiso para usar este comando.");
    
    // Prevent rapid successive calls (anti-spam protection)
    new currentTime = GetTickCount();
    if(currentTime - LastWeatherChange < MIN_WEATHER_CHANGE_INTERVAL)
    {
        new remaining = (MIN_WEATHER_CHANGE_INTERVAL - (currentTime - LastWeatherChange)) / 1000;
        format(szString, sizeof(szString), "Espera %d segundos antes de cambiar el clima nuevamente.", remaining);
        SendClientMessage(playerid, COLOR_CRIMSON, szString);
        return 1;
    }
    
    LastWeatherChange = currentTime;
    
    // Force weather and time change
    ChangeWeatherAndTime();
    
    GetPlayerName(playerid, szName, sizeof(szName));
    format(szString, sizeof(szString), "[CLIMA] %s ha cambiado el clima y el horario.", szName);
    SendClientMessageToAll(COLOR_GREEN, szString);
    
    return 1;
}

CMD:invierno(playerid, params[])
{
    if (gWeatherLocked)
        return SendClientMessage(playerid, COLOR_CRIMSON, "El clima esta fijo mientras corre un evento.");
    // Admin level 3 check
    if(Player[playerid][AdminLevel] < 3)
        return SendClientMessage(playerid, COLOR_CRIMSON, "No tienes permiso para usar este comando.");
    
    // Prevent rapid successive calls
    new currentTime = GetTickCount();
    if(currentTime - LastWeatherChange < MIN_WEATHER_CHANGE_INTERVAL)
    {
        new remaining = (MIN_WEATHER_CHANGE_INTERVAL - (currentTime - LastWeatherChange)) / 1000;
        format(szString, sizeof(szString), "Espera %d segundos antes de cambiar el clima nuevamente.", remaining);
        SendClientMessage(playerid, COLOR_CRIMSON, szString);
        return 1;
    }
    
    LastWeatherChange = currentTime;
    
    // Force winter weather
    ForceWinterWeather();
    
    GetPlayerName(playerid, szName, sizeof(szName));
    format(szString, sizeof(szString), "[CLIMA] %s ha activado el clima de invierno (humo).", szName);
    SendClientMessageToAll(COLOR_GREEN, szString);
    
    return 1;
}

CMD:tormentanieve(playerid, params[])
{
    if (gWeatherLocked)
        return SendClientMessage(playerid, COLOR_CRIMSON, "El clima esta fijo mientras corre un evento.");
    // Admin level 3 check
    if(Player[playerid][AdminLevel] < 3)
        return SendClientMessage(playerid, COLOR_CRIMSON, "No tienes permiso para usar este comando.");
    
    // Prevent rapid successive calls
    new currentTime = GetTickCount();
    if(currentTime - LastWeatherChange < MIN_WEATHER_CHANGE_INTERVAL)
    {
        new remaining = (MIN_WEATHER_CHANGE_INTERVAL - (currentTime - LastWeatherChange)) / 1000;
        format(szString, sizeof(szString), "Espera %d segundos antes de cambiar el clima nuevamente.", remaining);
        SendClientMessage(playerid, COLOR_CRIMSON, szString);
        return 1;
    }
    
    LastWeatherChange = currentTime;
    
    // Force snowstorm weather
    ForceSnowstormWeather();
    
    GetPlayerName(playerid, szName, sizeof(szName));
    format(szString, sizeof(szString), "[CLIMA] %s ha activado la tormenta de nieve (copos).", szName);
    SendClientMessageToAll(COLOR_GREEN, szString);
    
    return 1;
}

// Story fights freeze the world weather and the clock, then put the previous pair back.
stock Weather_Apply(weatherid, hour)
{
    if (weatherid < 0)
        weatherid = 1;
    if (hour < 0 || hour > 23)
        hour = 12;

    foreach (new i : Player)
    {
        if (!IsPlayerConnected(i))
            continue;
        DeactivateWinterEffects(i);
        SetPlayerWeather(i, weatherid);
    }
    SetMyWorldTime(hour, 0);
    InterpolateWeather(weatherid);

    if (weatherid >= 0 && weatherid < sizeof(WeatherTypeMap))
        CurrentWeatherType = E_WEATHER_TYPE:WeatherTypeMap[weatherid];
    else
        CurrentWeatherType = WEATHER_TYPE_BLUE_SKY;

    gAppliedWeather = weatherid;
    gAppliedHour = hour;
    printf("[weather] applied %d at hour %d", weatherid, hour);
    return 1;
}

stock Weather_ApplyToPlayer(playerid)
{
    if (!IsPlayerConnected(playerid))
        return 0;
    SetPlayerWeather(playerid, gAppliedWeather);
    SetPlayerTime(playerid, gAppliedHour, 0);
    SyncPlayerWinterEffects(playerid);
    return 1;
}

stock Weather_Lock(weatherid)
{
    if (!gWeatherLocked)
    {
        gSavedWeather = gAppliedWeather;
        gSavedHour = gAppliedHour;
        gWeatherLocked = true;
    }
    return Weather_Apply(weatherid, gSavedHour);
}

stock Weather_Unlock()
{
    if (!gWeatherLocked)
        return 0;
    gWeatherLocked = false;
    return Weather_Apply(gSavedWeather, gSavedHour);
}
