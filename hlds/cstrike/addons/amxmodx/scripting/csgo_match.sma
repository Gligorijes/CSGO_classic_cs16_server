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
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

// Warmup: besmrtnost, buy zabranjen, countdown HUD
#define WARMUP_TIME 30.0
#define TASK_HUD_ID 4555

new g_pWarmup;
new g_pMatchPoint;
new g_pTopScreen;

new bool:g_warmupActive;
new Float:g_warmupTask;
new g_syncHud;
new g_teamT, g_teamCT;

// Original cvar values to restore after warmup
new g_iOrigFreezeTime, g_iOrigBuyTime, g_iOrigRoundTime;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pWarmup     = register_cvar("csgo_match_warmup", "0");        // 0/1 — uključi warmup fazu na start mape
    g_pMatchPoint = register_cvar("csgo_match_matchpoint", "1");    // najave "match point"
    g_pTopScreen  = register_cvar("csgo_match_topscreen", "1");    // top-3 ekran na kraju mape

    register_event("HLTV", "new_round", "a", "1=0", "2=0");
    register_event("SendAudio", "team_win", "a", "2&%!MRAD_terwin");
    register_event("SendAudio", "team_win_ct", "a", "2=%!MRAD_ctwin");
    register_event("TextMsg", "round_draw", "a", "2&#Round_Draw");
    register_event("TeamScore", "EvTeamScore", "a");   // Custom (Gl): skorovi za match point

    register_event("30", "map_end", "be");   // intermission-ish za top-3 (koristi se TextMsg umesto)

    g_syncHud = CreateHudSyncObj();

    server_print("[CS:GO Match] v%s inicijalizovan", VERSION);
}

public plugin_cfg()
{
    // Custom (Gl): per-map reset.
    g_teamT = 0;
    g_teamCT = 0;
    g_warmupActive = false;
    g_warmupTask = 0.0;

    remove_task(TASK_HUD_ID);

    // Warmup tek posle server.cfg (cvarovi kasno stizu)
    set_task(6.0, "TaskStartWarmup");
}

public TaskStartWarmup()
{
    if (!get_pcvar_num(g_pWarmup))
    {
        // Shared reward-gate flag: warmup nije aktivan
        set_cvar_num("csgo_match_warmup_active", 0);

        return;
    }

    // Save original cvar values before warmup
    g_iOrigFreezeTime = get_cvar_num("mp_freezetime");
    g_iOrigBuyTime = get_cvar_num("mp_buytime");
    g_iOrigRoundTime = get_cvar_num("mp_roundtime");

    StartWarmup();
}

StartWarmup()
{
    g_warmupActive = true;

    // Shared reward-gate flag: blokiraj nagrade tokom warmupa
    set_cvar_num("csgo_match_warmup_active", 1);

    set_cvar_num("mp_freezetime", 0);
    set_cvar_num("mp_buytime", 0);
    set_cvar_num("mp_roundtime", 3);

    set_task(1.0, "TaskWarmupHud", TASK_HUD_ID, .flags = "b");

    client_print_color(0, print_chat, "^4[CS:GO]^1 WARMUP — beskonacna ruka, buy zabranjen. Glasanje za mapu uskoro.");

    g_warmupTask = WARMUP_TIME;
}

public TaskWarmupHud(taskid)
{
    if (!g_warmupActive)
    {
        remove_task(TASK_HUD_ID);
        return;
    }

    new remain = floatround(g_warmupTask);

    set_hudmessage(255, 200, 60, -1.0, 0.25, 0, 0.0, 1.0, 0.0, 0.0, -1);
    ShowSyncHudMsg(0, g_syncHud, "WARMUP — beskonacna ruka | buy zabranjen | do pocetka: %d s", remain);

    g_warmupTask -= 1.0;

    if (g_warmupTask <= 0.0)
    {
        g_warmupActive = false;

        // Shared reward-gate flag: warmup je zavrsen
        set_cvar_num("csgo_match_warmup_active", 0);

        // Restore original cvar values
        set_cvar_num("mp_freezetime", g_iOrigFreezeTime);
        set_cvar_num("mp_buytime", g_iOrigBuyTime);
        set_cvar_num("mp_roundtime", g_iOrigRoundTime);

        server_cmd("sv_restart 1");

        client_print_color(0, print_chat, "^4[CS:GO]^1 Warmup gotov — partija pocinje!");

        // beskonacna ruka iskljucena
        set_cvar_num("mp_infinite_ammo", 0);
    }
}

public new_round()
{
    if (!g_warmupActive)
        return;

    // besmrtnost u warmupu
    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_alive(i))
            continue;

        set_pev(i, pev_takedamage, DAMAGE_NO);
        set_pev(i, pev_health, 100.0);
    }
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
    // "Match point" kad je neki tim na 1 od pobede (mp_maxrounds / 2 + 1 za MR15)
    new maxRounds = get_cvar_num("mp_maxrounds");

    if (!maxRounds)
        return;

    // Pobeda je na maxRounds / 2 + 1 (npr. 16 za MR15)
    // Match point je kada tim ima maxRounds / 2 rundi
    new winsNeeded = maxRounds / 2;

    new tWins = g_teamT, ctWins = g_teamCT;

    if (tWins == winsNeeded || ctWins == winsNeeded)
    {
        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3MATCH POINT^1 — sledeca runda nosi pobedu!");

        set_hudmessage(255, 70, 70, -1.0, 0.35, 0, 0.3, 3.0, 0.5, 0.5, -1);
        ShowSyncHudMsg(0, g_syncHud, "MATCH POINT^nSledeca runda odlucuje pobednika!");
    }
}

// Skorovi se pune preko TeamScore eventa (isti izvor kao csgo_hud)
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

// ---------- Top-3 ekran na kraju mape ----------
public map_end()
{
    // Nema nagrada posle kraja mape
    set_cvar_num("csgo_match_warmup_active", 0);

    g_warmupActive = false;
    remove_task(TASK_HUD_ID);

    if (!get_pcvar_num(g_pTopScreen))
        return PLUGIN_CONTINUE;

    // Najbolja tri po fragovima (isti algoritam kao csgo_ranks intermission)
    new first = 0, second = 0, third = 0;
    new firstFrags = 0, secondFrags = 0, thirdFrags = 0;

    for (new id = 1; id <= get_maxplayers(); id++)
    {
        if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
            continue;

        new frags = get_user_frags(id);

        if (frags > firstFrags)
        {
            thirdFrags = secondFrags;
            third = second;
            secondFrags = firstFrags;
            second = first;
            firstFrags = frags;
            first = id;
        }
        else if (frags > secondFrags)
        {
            thirdFrags = secondFrags;
            third = second;
            secondFrags = frags;
            second = id;
        }
        else if (frags > thirdFrags)
        {
            thirdFrags = frags;
            third = id;
        }
    }

    if (!first)
        return PLUGIN_CONTINUE;

    new name1[32], name2[32], name3[32];

    get_user_name(first, name1, charsmax(name1));

    if (second)
        get_user_name(second, name2, charsmax(name2));
    else
        formatex(name2, charsmax(name2), "-");

    if (third)
        get_user_name(third, name3, charsmax(name3));
    else
        formatex(name3, charsmax(name3), "-");

    set_hudmessage(255, 215, 0, -1.0, 0.2, 0, 5.0, 8.0, 0.5, 0.5, -1);
    ShowSyncHudMsg(0, g_syncHud, "NAJBOLJI NA MAPI^n1. %s (%d)^n2. %s (%d)^n3. %s (%d)",
        name1, firstFrags, name2, second ? secondFrags : 0, name3, third ? thirdFrags : 0);

    return PLUGIN_CONTINUE;
}