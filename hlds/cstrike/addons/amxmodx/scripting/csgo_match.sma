// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <cstrike>
#include <hamsandwich>
#include <csgomod>

#define PLUGIN "CS:GO Match Flow"
#undef VERSION
#define VERSION "1.2"
#define AUTHOR "Gligorije (custom)"

// Warmup: besmrtnost, infinite ammo, buy zabranjen, /ready za start
#define WARMUP_TIME 45.0
#define TASK_HUD_ID 4555

new g_pWarmup;
new g_pMatchPoint;
new g_pTopScreen;

new bool:g_warmupActive;
new bool:g_bWarmupReady[MAX_PLAYERS + 1];
new Float:g_warmupTask;
new g_syncHud;
new g_teamT, g_teamCT;

// Original cvar values to restore after warmup
new g_iOrigFreezeTime, g_iOrigBuyTime, g_iOrigInfiniteAmmo;
new Float:g_fOrigRoundTime;

// Per-map match statistics (K/D/ADR/HS%)
new g_iMapKills[MAX_PLAYERS + 1];
new g_iMapDeaths[MAX_PLAYERS + 1];
new g_iMapDamage[MAX_PLAYERS + 1];
new g_iMapHS[MAX_PLAYERS + 1];
new g_iMapRounds;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pWarmup     = register_cvar("csgo_match_warmup", "1");
    g_pMatchPoint = register_cvar("csgo_match_matchpoint", "1");
    g_pTopScreen  = register_cvar("csgo_match_topscreen", "1");

    register_event("HLTV", "new_round", "a", "1=0", "2=0");
    register_event("SendAudio", "team_win", "a", "2&%!MRAD_terwin");
    register_event("SendAudio", "team_win_ct", "a", "2=%!MRAD_ctwin");
    register_event("TextMsg", "round_draw", "a", "2&#Round_Draw");
    register_event("TeamScore", "EvTeamScore", "a");
    register_event("DeathMsg", "EvDeathMsgStats", "ae", "2>0");
    register_event("30", "map_end", "be");

    register_logevent("EvRoundEndMatch", 2, "0=World triggered", "1=Round_End");

    register_clcmd("say /ready", "CmdReady");
    register_clcmd("say_team /ready", "CmdReady");
    register_concmd("csgo_warmup_cancel", "CmdWarmupCancel", ADMIN_CVAR);

    RegisterHam(Ham_Spawn, "player", "FwdSpawnWarmup", 1);
    RegisterHam(Ham_TakeDamage, "player", "FwdTakeDamageStats", 0);

    g_syncHud = CreateHudSyncObj();

    server_print("[CS:GO Match] v%s inicijalizovan", VERSION);
}

public plugin_cfg()
{
    g_teamT = 0;
    g_teamCT = 0;
    g_warmupActive = false;
    g_warmupTask = 0.0;
    g_iMapRounds = 0;
    set_cvar_num("csgo_match_warmup_active", 0);

    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        g_bWarmupReady[i] = false;
        g_iMapKills[i] = 0;
        g_iMapDeaths[i] = 0;
        g_iMapDamage[i] = 0;
        g_iMapHS[i] = 0;
    }

    remove_task(TASK_HUD_ID);

    // Warmup tek posle server.cfg/csgo_mode (cvarovi stizu kasnije)
    set_task(6.0, "TaskStartWarmup");
}

public client_putinserver(id)
{
    g_bWarmupReady[id] = false;
    g_iMapKills[id] = 0;
    g_iMapDeaths[id] = 0;
    g_iMapDamage[id] = 0;
    g_iMapHS[id] = 0;
}

public client_disconnected(id)
{
    g_bWarmupReady[id] = false;
}

public TaskStartWarmup()
{
    // Warmup samo u klasici (ne u DM/Retakes)
    if (!get_pcvar_num(g_pWarmup) || get_cvar_num("csgo_mode") != 0)
    {
        set_cvar_num("csgo_match_warmup_active", 0);
        return;
    }

    g_iOrigFreezeTime = get_cvar_num("mp_freezetime");
    g_iOrigBuyTime = get_cvar_num("mp_buytime");
    g_fOrigRoundTime = get_cvar_float("mp_roundtime");
    g_iOrigInfiniteAmmo = get_cvar_num("mp_infinite_ammo");

    StartWarmup();
}

StartWarmup()
{
    g_warmupActive = true;
    g_warmupTask = WARMUP_TIME;

    for (new i = 1; i <= MAX_PLAYERS; i++)
        g_bWarmupReady[i] = false;

    set_cvar_num("csgo_match_warmup_active", 1);

    set_cvar_num("mp_freezetime", 0);
    set_cvar_num("mp_buytime", 0);
    set_cvar_float("mp_roundtime", 3.0);
    set_cvar_num("mp_infinite_ammo", 1);

    ApplyWarmupProtection();
    set_task(1.0, "TaskWarmupHud", TASK_HUD_ID, .flags = "b");

    client_print_color(0, print_chat, "^4[CS:GO]^1 WARMUP - ukucajte ^3/ready^1 kad ste spremni (ili sacekajte %d s).", floatround(WARMUP_TIME));
}

ApplyWarmupProtection()
{
    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || !is_user_alive(i))
            continue;

        set_pev(i, pev_takedamage, DAMAGE_NO);
        set_pev(i, pev_health, 100.0);
    }
}

public FwdSpawnWarmup(id)
{
    if (g_warmupActive && is_user_alive(id))
    {
        set_pev(id, pev_takedamage, DAMAGE_NO);
        set_pev(id, pev_health, 100.0);
    }

    return HAM_IGNORED;
}

CountWarmupPlayers(&ready)
{
    new total = 0;
    ready = 0;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        total++;

        if (g_bWarmupReady[i])
            ready++;
    }

    return total;
}

public CmdWarmupCancel()
{
    if (g_warmupActive)
        FinishWarmup();

    return PLUGIN_HANDLED;
}

public CmdReady(id)
{
    if (!g_warmupActive)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Warmup nije aktivan.");
        return PLUGIN_HANDLED;
    }

    if (is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_HANDLED;

    if (g_bWarmupReady[id])
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Vec si spreman - cekamo ostale.");
        return PLUGIN_HANDLED;
    }

    g_bWarmupReady[id] = true;

    new ready, total = CountWarmupPlayers(ready);
    new name[32];
    get_user_name(id, name, charsmax(name));

    client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 je spreman! (%d/%d)", name, ready, total);

    if (total > 0 && ready >= total)
    {
        client_print_color(0, print_chat, "^4[CS:GO]^1 Svi igraci su spremni - warmup se zavrsava!");
        FinishWarmup();
    }

    return PLUGIN_HANDLED;
}

public TaskWarmupHud(taskid)
{
    if (!g_warmupActive)
    {
        remove_task(TASK_HUD_ID);
        return;
    }

    new ready, total = CountWarmupPlayers(ready);
    new remain = floatround(g_warmupTask);

    set_hudmessage(255, 200, 60, -1.0, 0.25, 4, 0.0, 1.0, 0.0, 0.0, -1);
    ShowSyncHudMsg(0, g_syncHud, "WARMUP^n/ready za start | Spremni: %d/%d | %d s", ready, total, remain);

    g_warmupTask -= 1.0;

    if (g_warmupTask <= 0.0)
        FinishWarmup();
}

FinishWarmup()
{
    if (!g_warmupActive)
        return;

    g_warmupActive = false;
    remove_task(TASK_HUD_ID);

    set_cvar_num("csgo_match_warmup_active", 0);
    set_cvar_num("mp_infinite_ammo", g_iOrigInfiniteAmmo);

    // Ako je admin u toku warmupa promenio rezim, vrati cvareve za taj rezim
    if (get_cvar_num("csgo_mode") == 2)
    {
        set_cvar_num("mp_freezetime", 0);
        set_cvar_num("mp_buytime", 10);
        set_cvar_float("mp_roundtime", 1.0);
        set_cvar_num("mp_c4timer", 40);
        set_cvar_num("mp_startmoney", 16000);
        set_cvar_num("mp_timelimit", 20);
        set_cvar_num("mp_round_infinite", 0);
    }
    else
    {
        set_cvar_num("mp_freezetime", g_iOrigFreezeTime);
        set_cvar_num("mp_buytime", g_iOrigBuyTime);
        set_cvar_float("mp_roundtime", g_fOrigRoundTime);
    }

    server_cmd("sv_restart 1");

    if (get_cvar_num("csgo_mode") == 2)
        client_print_color(0, print_chat, "^4[CS:GO]^1 Warmup gotov - Retakes pocinje!");
    else
        client_print_color(0, print_chat, "^4[CS:GO]^1 Warmup gotov - partija pocinje! Sledi nozeva runda.");
}

public new_round()
{
    if (!g_warmupActive)
        return;

    ApplyWarmupProtection();
}

// ---------- Match point najava ----------
public team_win()
{
    if (get_pcvar_num(g_pMatchPoint))
        CheckMatchPoint();
}

public team_win_ct()
{
    if (get_pcvar_num(g_pMatchPoint))
        CheckMatchPoint();
}

public round_draw()
{
    if (get_pcvar_num(g_pMatchPoint))
        CheckMatchPoint();
}

CheckMatchPoint()
{
    new maxRounds = get_cvar_num("csgo_regular_rounds");

    if (maxRounds <= 0)
        maxRounds = get_cvar_num("mp_maxrounds");

    if (!maxRounds)
        return;

    new winsNeeded = maxRounds / 2;
    new tWins = g_teamT, ctWins = g_teamCT;

    if (tWins == winsNeeded || ctWins == winsNeeded)
    {
        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3MATCH POINT^1 - sledeca runda nosi pobedu!");

        set_hudmessage(255, 70, 70, -1.0, 0.35, 0, 0.3, 3.0, 0.5, 0.5, -1);
        ShowSyncHudMsg(0, g_syncHud, "MATCH POINT^nSledeca runda odlucuje pobednika!");
    }
}

public EvTeamScore()
{
    new team[8], scoreStr[8];

    read_data(1, team, charsmax(team));
    read_data(2, scoreStr, charsmax(scoreStr));

    new score = str_to_num(scoreStr);

    if (equal(team, "CT"))
        g_teamCT = score;
    else if (equal(team, "T"))
        g_teamT = score;

    return PLUGIN_CONTINUE;
}

// ---------- Match statistika (K/D/ADR/HS%) ----------
public EvRoundEndMatch()
{
    if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
        return;

    g_iMapRounds++;
}

public EvDeathMsgStats()
{
    if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
        return PLUGIN_CONTINUE;

    new killer = read_data(1);
    new victim = read_data(2);
    new headshot = read_data(3);

    if (victim >= 1 && victim <= MAX_PLAYERS)
        g_iMapDeaths[victim]++;

    if (killer >= 1 && killer <= MAX_PLAYERS && killer != victim)
    {
        g_iMapKills[killer]++;

        if (headshot)
            g_iMapHS[killer]++;
    }

    return PLUGIN_CONTINUE;
}

public FwdTakeDamageStats(victim, inflictor, attacker, Float:damage, damagebits)
{
    if (damage <= 0.0)
        return HAM_IGNORED;

    if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
        return HAM_IGNORED;

    if (attacker < 1 || attacker > MAX_PLAYERS || victim < 1 || victim > MAX_PLAYERS || attacker == victim)
        return HAM_IGNORED;

    if (!is_user_connected(attacker) || !is_user_connected(victim))
        return HAM_IGNORED;

    if (cs_get_user_team(attacker) == cs_get_user_team(victim))
        return HAM_IGNORED;

    g_iMapDamage[attacker] += floatround(damage);

    return HAM_IGNORED;
}

FormatPlayerStats(id, buf[], len)
{
    new name[32];
    get_user_name(id, name, charsmax(name));

    new rounds = max(g_iMapRounds, 1);
    new adr = g_iMapDamage[id] / rounds;
    new hsPct = g_iMapKills[id] > 0 ? (g_iMapHS[id] * 100 / g_iMapKills[id]) : 0;

    formatex(buf, len, "%s - %d K / %d D | ADR %d | HS %d%%", name, g_iMapKills[id], g_iMapDeaths[id], adr, hsPct);
}

// ---------- Top-3 + match summary na kraju mape ----------
public map_end()
{
    set_cvar_num("csgo_match_warmup_active", 0);

    g_warmupActive = false;
    remove_task(TASK_HUD_ID);

    // Match summary u chat-u za svakog prisutnog igraca
    new rounds = max(g_iMapRounds, 1);

    for (new id = 1; id <= get_maxplayers(); id++)
    {
        if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
            continue;

        new adr = g_iMapDamage[id] / rounds;
        new hsPct = g_iMapKills[id] > 0 ? (g_iMapHS[id] * 100 / g_iMapKills[id]) : 0;

        client_print_color(id, print_chat, "^4[CS:GO]^1 Mapa gotova: ^3T %d : %d CT^1 | Tvoje stats: ^3%d K / %d D^1 | ADR ^3%d^1 | HS ^3%d%%^1 | Rundi ^3%d",
            g_teamT, g_teamCT, g_iMapKills[id], g_iMapDeaths[id], adr, hsPct, g_iMapRounds);
    }

    if (!get_pcvar_num(g_pTopScreen))
        return PLUGIN_CONTINUE;

    // Najbolja tri po fragovima (K/D tie-break)
    new first = 0, second = 0, third = 0;

    for (new id = 1; id <= get_maxplayers(); id++)
    {
        if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
            continue;

        if (g_iMapKills[id] <= 0)
            continue;

        if (!first || g_iMapKills[id] > g_iMapKills[first] || (g_iMapKills[id] == g_iMapKills[first] && g_iMapDeaths[id] < g_iMapDeaths[first]))
        {
            third = second;
            second = first;
            first = id;
        }
        else if (!second || g_iMapKills[id] > g_iMapKills[second] || (g_iMapKills[id] == g_iMapKills[second] && g_iMapDeaths[id] < g_iMapDeaths[second]))
        {
            third = second;
            second = id;
        }
        else if (!third || g_iMapKills[id] > g_iMapKills[third])
        {
            third = id;
        }
    }

    if (!first)
        return PLUGIN_CONTINUE;

    new line1[96], line2[96], line3[96], line[96];

    FormatPlayerStats(first, line1, charsmax(line1));

    if (second)
        FormatPlayerStats(second, line2, charsmax(line2));
    else
        copy(line2, charsmax(line2), "-");

    if (third)
        FormatPlayerStats(third, line3, charsmax(line3));
    else
        copy(line3, charsmax(line3), "-");

    formatex(line, charsmax(line), "1. %s", line1);
    set_hudmessage(255, 215, 0, -1.0, 0.18, 0, 5.0, 8.0, 0.5, 0.5, -1);
    ShowSyncHudMsg(0, g_syncHud, "MATCH SUMMARY - T %d : %d CT^n%s^n2. %s^n3. %s",
        g_teamT, g_teamCT, line, line2, line3);

    return PLUGIN_CONTINUE;
}
