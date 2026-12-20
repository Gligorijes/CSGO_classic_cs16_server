// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <cstrike>
#include <csx>
#include <hamsandwich>
#include <nvault>

#define PLUGIN "CS:GO Sounds"
#define VERSION "2.0"
#define AUTHOR "Gligorije (custom)"

// ---- Kategorije (bitovi u nvault po igracu) ----
enum { CAT_HIT = 0, CAT_HS, CAT_KILL, CAT_ROUND, CAT_BOMB, CAT_WIN, CAT_MAX }

new const g_szCatNames[CAT_MAX][] = { "Hitmarker", "Headshot ding", "Kill confirm", "Round start zvuk", "Bomb zvuk", "MVP muzika (pobednik runde)" };

// ---- CS:GO hit zvukovi (pravi CS:GO 44.1 kHz originali u csgohd2/hits/) ----
// Telo: CS:GO flesh_impact_bullet (tup udarac, NE zvoni kao headshot)
new const g_szBodyHits[3][] = {
    "csgohd2/hits/body1.wav",
    "csgohd2/hits/body2.wav",
    "csgohd2/hits/body3.wav"
};
// Helmet headshot: CS:GO bhit_helmet-1 "dink"
#define SOUND_HS_HELMET  "csgohd2/hits/helmet.wav"
// Headshot bez helma: CS:GO player/headshot1-2
new const g_szHeadshotHits[2][] = {
    "csgohd2/hits/headshot1.wav",
    "csgohd2/hits/headshot2.wav"
};
// Kill confirm (za body kill): CS:GO Arms Race kill UI blip (nije headshot zvuk)
#define SOUND_KILL   "csgohd2/hits/kill.wav"
#define SOUND_BOMB   "csgohd2/sfx/c4_initiate.wav"
#define SOUND_ROUND_COUNT 5
#define SOUND_WIN_COUNT 15
// bit 7 = stari marker (round/bomb), bit 6 = novi marker (round/bomb/win)
#define SAVE_VERSION_BIT  (1 << 6)
#define SAVE_OLD_MARKER   (1 << 7)

new const g_szRoundSounds[SOUND_ROUND_COUNT][] = {
    "covert/roundstart/roundstart_1.wav",
    "covert/roundstart/roundstart_2.wav",
    "covert/roundstart/roundstart_3.wav",
    "covert/roundstart/roundstart_4.wav",
    "covert/roundstart/roundstart_5.wav"
};

// CS hitgroup (nije u amx include-ima)
#define HITGROUP_HEAD 1

// ---- Cvars (server-side master prekidaci) ----
new g_pEnabled;
new g_pHit;
new g_pHs;
new g_pKill;
new g_pRound;
new g_pBomb;
new g_pWin;
new g_pVolume;
new g_pDebug;

// ---- Per-igraca stanje ----
new bool:g_catOn[MAX_PLAYERS + 1][CAT_MAX];
new Float:g_lastSound[MAX_PLAYERS + 1];
new g_vault;
new g_iMenuSounds[MAX_PLAYERS + 1];
new g_iRoundKills[MAX_PLAYERS + 1];

public plugin_precache()
{
    for (new i = 0; i < sizeof g_szBodyHits; i++)
        precache_sound(g_szBodyHits[i]);

    precache_sound(SOUND_HS_HELMET);

    for (new i = 0; i < sizeof g_szHeadshotHits; i++)
        precache_sound(g_szHeadshotHits[i]);

    precache_sound(SOUND_KILL);
    precache_sound(SOUND_BOMB);

    for (new i = 0; i < SOUND_ROUND_COUNT; i++)
        precache_sound(g_szRoundSounds[i]);

    new path[64];

    for (new i = 1; i <= SOUND_WIN_COUNT; i++)
    {
        formatex(path, charsmax(path), "covert/mode/kit_%d.wav", i);
        precache_sound(path);
    }
}

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_sounds_enabled", "1");
    g_pHit      = register_cvar("csgo_sounds_hit", "1");
    g_pHs       = register_cvar("csgo_sounds_hs", "1");
    g_pKill     = register_cvar("csgo_sounds_kill", "1");
    g_pRound    = register_cvar("csgo_sounds_round", "1");
    g_pBomb     = register_cvar("csgo_sounds_bomb", "1");
    g_pWin      = register_cvar("csgo_sounds_win", "1");
    g_pVolume   = register_cvar("csgo_sounds_volume", "0.7");
    g_pDebug    = register_cvar("csgo_sounds_debug", "0");

    register_clcmd("say /zvukovi", "CmdSoundsMenu", 0, "- ukljuci/iskljuci zvukove");
    register_clcmd("say_team /zvukovi", "CmdSoundsMenu");

    // TraceAttack POST hook moze da procita nevalidan tracehandle (ReGameDLL),
    // zato hvatamo PRE hook i tamo citamo TR_iHitgroup.
    RegisterHam(Ham_TraceAttack, "player", "FwdTraceAttack", 0);

    // DeathMsg â kill confirm + headshot kill (engine vec svira svoj hs zvuk)
    register_event("DeathMsg", "EvDeathMsg", "ae", "2>0");

    // CS:GO round start cue + bomb planted cue + round end / MVP music
    register_logevent("EvRoundStart", 2, "0=World triggered", "1=Round_Start");
    register_logevent("EvRoundEndMusic", 2, "0=World triggered", "1=Round_End");
    register_logevent("EvBombPlanted", 3, "2=Planted_The_Bomb");

    g_vault = nvault_open("csgo_sounds");

    server_print("[CS:GO Sounds] v%s inicijalizovan (CS:GO HQ hit: body/helmet/headshot/kill)", VERSION);
}

public plugin_end()
{
    if (g_vault != INVALID_HANDLE)
        nvault_close(g_vault);

    for (new i = 1; i <= MAX_PLAYERS; i++) {
        if (g_iMenuSounds[i]) {
            menu_destroy(g_iMenuSounds[i]);
            g_iMenuSounds[i] = 0;
        }
    }
}

stock BuildMenu(id)
{
    new menu = menu_create("CS:GO Zvukovi", "MenuSoundsHandler");

    // Master toggle kao prva stavka, pa kategorije
    new szBuffer[64], num[4];

    menu_additem(menu, "\wSvi zvukovi \y(MASTER)", "0");

    for (new i = 0; i < CAT_MAX; i++)
    {
        formatex(szBuffer, charsmax(szBuffer), "\w%s \y[%s]", g_szCatNames[i], g_catOn[id][i] ? "ON" : "OFF");
        num_to_str(i + 1, num, charsmax(num));
        menu_additem(menu, szBuffer, num);
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);

    return menu;
}

public client_putinserver(id)
{
    for (new i = 0; i < CAT_MAX; i++)
        g_catOn[id][i] = true;

    g_lastSound[id] = 0.0;

    // Ucitaj sacuvane postavke (maska kategorija kao string)
    new key[32];
    fmtKey(id, key, charsmax(key), "k");

    new value[8];

    if (nvault_get(g_vault, key, value, charsmax(value)))
    {
        new flags = str_to_num(value);

        // Migracija starih zapisa: bez bit6 markera -> upali nove kategorije
        if (!(flags & SAVE_VERSION_BIT))
        {
            if (!(flags & SAVE_OLD_MARKER))
                flags |= (1 << CAT_ROUND) | (1 << CAT_BOMB);
            flags |= (1 << CAT_WIN) | SAVE_VERSION_BIT;
        }

        for (new i = 0; i < CAT_MAX; i++)
            g_catOn[id][i] = bool:(flags & (1 << i));
    }
}

public client_disconnected(id)
{
    if (id >= 1 && id <= MAX_PLAYERS && g_iMenuSounds[id]) {
        menu_destroy(g_iMenuSounds[id]);
        g_iMenuSounds[id] = 0;
    }

    for (new i = 0; i < CAT_MAX; i++)
        g_catOn[id][i] = true;
}

// ---------- Hook: svaki pogodak prvog metka ----------
public FwdTraceAttack(victim, attacker, Float:damage, Float:direction[3], tracehandle, damagebits)
{
    if (!get_pcvar_num(g_pEnabled) || !is_user_connected(attacker) || !is_user_alive(attacker))
        return HAM_IGNORED;

    if (victim < 1 || victim > MAX_PLAYERS || !is_user_connected(victim) || !is_user_alive(victim) || attacker == victim)
        return HAM_IGNORED;

    // ne prikazuj hitmarker za pucanje u saigrace
    if (cs_get_user_team(attacker) == cs_get_user_team(victim))
        return HAM_IGNORED;

    // spam throttle: ne cujemo zvuk na svaki nadoÅ¡li odmah (min 0.04s)
    new Float:now = get_gametime();

    if (now - g_lastSound[attacker] < 0.04)
        return HAM_IGNORED;

    if (damage <= 0.0)
        return HAM_IGNORED;

    g_lastSound[attacker] = now;

    new hitgroup = get_tr2(tracehandle, TR_iHitgroup);
    new CsArmorType:armor;

    cs_get_user_armor(victim, armor);

    if (get_pcvar_num(g_pDebug))
        log_to_file("hitdebug.log", "TraceAttack attacker=%d victim=%d dmg=%.1f hitgroup=%d armor=%d hp=%d", attacker, victim, damage, hitgroup, _:armor, get_user_health(victim));

    if (hitgroup == HITGROUP_HEAD)
    {
        if (get_pcvar_num(g_pHs) && g_catOn[attacker][CAT_HS])
        {
            if (armor == CS_ARMOR_VESTHELM)
                PlaySound(attacker, SOUND_HS_HELMET, 100, 0.65);
            else
                PlaySound(attacker, g_szHeadshotHits[random_num(0, sizeof g_szHeadshotHits - 1)], 100, 0.80);
        }
    }
    else
    {
        if (get_pcvar_num(g_pHit) && g_catOn[attacker][CAT_HIT])
            PlaySound(attacker, g_szBodyHits[random_num(0, sizeof g_szBodyHits - 1)], random_num(98, 102), 1.0);
    }

    return HAM_IGNORED;
}

public EvDeathMsg()
{
    // arg1 = killer index (ue: auto-konverzija), arg2 = victim index, arg3 = headshot flag
    new killer = read_data(1);
    new victim = read_data(2);

    // Brojac fragova po rundi za MVP muziku (samo pravi igraci, bez TK)
    if (killer >= 1 && killer <= MAX_PLAYERS && killer != victim && is_user_connected(killer) && !is_user_bot(killer) && !is_user_hltv(killer))
    {
        if (victim < 1 || victim > MAX_PLAYERS || !is_user_connected(victim) || get_user_team(killer) != get_user_team(victim))
            g_iRoundKills[killer]++;
    }

    if (!get_pcvar_num(g_pEnabled))
        return PLUGIN_CONTINUE;

    if (!killer || killer == victim || !is_user_connected(killer))
        return PLUGIN_CONTINUE;

    if (get_user_team(killer) == get_user_team(victim))
        return PLUGIN_CONTINUE;

    // Headshot kill: vec je odsviran headshot zvuk na pogodak + engine headshot,
    // pa ne dodajemo kill confirm (da headshot ne bi zvucao kao obican kill).
    new headshot = read_data(3);

    if (!headshot && get_pcvar_num(g_pKill) && g_catOn[killer][CAT_KILL])
        PlaySound(killer, SOUND_KILL, 100, 0.55);

    return PLUGIN_CONTINUE;
}

// ---------- Pomocne ----------
PlaySound(id, const sound[], pitch, Float:volMul = 1.0)
{
    emit_sound(id, CHAN_ITEM, sound, get_pcvar_float(g_pVolume) * volMul, ATTN_NONE, 0, pitch);
}

PlayCue(id, const sound[], pitch)
{
    emit_sound(id, CHAN_AUTO, sound, get_pcvar_float(g_pVolume), ATTN_NONE, 0, pitch);
}

// ---------- CS:GO round / bomb cue zvukovi ----------
public EvRoundStart()
{
    for (new i = 0; i <= MAX_PLAYERS; i++)
        g_iRoundKills[i] = 0;

    if (!get_pcvar_num(g_pEnabled) || !get_pcvar_num(g_pRound))
        return;

    // Ne sviraj tokom warmupa (beskonacne runde)
    if (get_cvar_num("csgo_match_warmup_active"))
        return;

    new sound[64], idx = random_num(0, SOUND_ROUND_COUNT - 1);
    copy(sound, charsmax(sound), g_szRoundSounds[idx]);

    new pitch = random_num(98, 102);

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (is_user_connected(i) && !is_user_hltv(i) && g_catOn[i][CAT_ROUND])
            PlayCue(i, sound, pitch);
    }
}

public EvBombPlanted()
{
    if (!get_pcvar_num(g_pEnabled) || !get_pcvar_num(g_pBomb))
        return;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (is_user_connected(i) && !is_user_hltv(i) && g_catOn[i][CAT_BOMB])
            PlayCue(i, SOUND_BOMB, 100);
    }
}

public EvRoundEndMusic()
{
    if (!get_pcvar_num(g_pEnabled) || !get_pcvar_num(g_pWin))
        return;

    if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
        return;

    // MVP runde = pravi igrac sa najvise fragova u ovoj rundi; muzika ide samo njemu.
    new mvp = 0, mvpKills = 0;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        if (g_iRoundKills[i] > mvpKills)
        {
            mvpKills = g_iRoundKills[i];
            mvp = i;
        }
    }

    if (!mvp || mvpKills <= 0 || !g_catOn[mvp][CAT_WIN])
        return;

    new sound[64];
    formatex(sound, charsmax(sound), "covert/mode/kit_%d.wav", random_num(1, SOUND_WIN_COUNT));
    PlayCue(mvp, sound, 100);
}

fmtKey(id, buffer[], len, const suffix[])
{
    static szAuth[35];

    get_user_authid(id, szAuth, charsmax(szAuth));

    if (!szAuth[0])
        formatex(buffer, len, "%d_%s", get_user_userid(id), suffix);
    else
        formatex(buffer, len, "%s_%s", szAuth, suffix);
}

SaveSounds(id)
{
    new flags = 0, key[32];

    for (new i = 0; i < CAT_MAX; i++)
        if (g_catOn[id][i])
            flags |= (1 << i);

    flags |= SAVE_VERSION_BIT;

    new value[8];
    num_to_str(flags, value, charsmax(value));

    fmtKey(id, key, charsmax(key), "k");

    nvault_set(g_vault, key, value);
}

// ---------- Meni ----------
public CmdSoundsMenu(id)
{
    if (!is_user_connected(id))
        return PLUGIN_HANDLED;

    if (g_iMenuSounds[id])
        menu_destroy(g_iMenuSounds[id]);

    g_iMenuSounds[id] = BuildMenu(id);
    menu_display(id, g_iMenuSounds[id]);

    return PLUGIN_HANDLED;
}

public MenuSoundsHandler(id, menu, item)
{
    if (item == MENU_EXIT)
    {
        menu_destroy(menu);

        if (id >= 1 && id <= MAX_PLAYERS) g_iMenuSounds[id] = 0;

        return PLUGIN_HANDLED;
    }

    new data[8], name[64], access, callback;
    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);

    menu_destroy(menu);

    if (id >= 1 && id <= MAX_PLAYERS) g_iMenuSounds[id] = 0;

    new choice = str_to_num(data);

    if (choice == 0)
    {
        // master â ako je sve ON, ugasi sve; inace upali sve
        new allOn = true;

        for (new i = 0; i < CAT_MAX; i++)
            if (!g_catOn[id][i])
                allOn = false;

        for (new i = 0; i < CAT_MAX; i++)
            g_catOn[id][i] = !allOn;

        client_print_color(id, print_chat, "^4[CS:GO]^1 Zvukovi: ^3svi %s", allOn ? "OFF" : "ON");
    }
    else
    {
        new cat = choice - 1;

        g_catOn[id][cat] = !g_catOn[id][cat];

        client_print_color(id, print_chat, "^4[CS:GO]^1 %s: %s",
            g_szCatNames[cat], g_catOn[id][cat] ? "^3ON^1" : "^3OFF");
    }

    SaveSounds(id);

    return PLUGIN_HANDLED;
}