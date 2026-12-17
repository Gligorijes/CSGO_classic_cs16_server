// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// ===========================================================================
// CS:GO Daily / Weekly Missions
//   /misije  - prikaz progresа današnjih i nedeljnih misija
//   Progress se cuva u nVault-u po igracu, resetuje dnevno/nedeljno.
//   Nagrade: scrap + XP (+ case za nedeljne kill misije).
// ===========================================================================

#include <amxmodx>
#include <cstrike>
#include <nvault>
#include <csgomod>
#include <csx>

#define PLUGIN  "CS:GO Missions"
#undef VERSION
#define VERSION "1.0"
#define AUTHOR  "Gligorije (custom)"

#define TASK_LOAD_MISSIONS 8630

// Targets
#define DAILY_KILLS_TARGET 25
#define DAILY_HS_TARGET    8
#define DAILY_BOMB_TARGET  3
#define WEEKLY_KILLS_TARGET 150
#define WEEKLY_HS_TARGET    40

// Reward bits
enum
{
    CLAIM_DKILLS = 0,
    CLAIM_DHS,
    CLAIM_DBOMB,
    CLAIM_WKILLS,
    CLAIM_WHS
};

new g_pEnabled;
new g_vault;

new bool:g_bLoaded[MAX_PLAYERS + 1];
new g_iDayStamp[MAX_PLAYERS + 1];
new g_iWeekStamp[MAX_PLAYERS + 1];
new g_iDKills[MAX_PLAYERS + 1];
new g_iDHS[MAX_PLAYERS + 1];
new g_iDBomb[MAX_PLAYERS + 1];
new g_iWKills[MAX_PLAYERS + 1];
new g_iWHS[MAX_PLAYERS + 1];
new g_iClaimMask[MAX_PLAYERS + 1];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_missions_enabled", "1");

    g_vault = nvault_open("csgo_missions");

    register_clcmd("say /misije", "CmdMissions", 0, "- dnevne i nedeljne misije");
    register_clcmd("say_team /misije", "CmdMissions");
    register_clcmd("say /missions", "CmdMissions");
    register_clcmd("say_team /missions", "CmdMissions");
    register_clcmd("say /zadaci", "CmdMissions");
    register_clcmd("say_team /zadaci", "CmdMissions");

    register_event("DeathMsg", "EvDeathMsg", "ae", "2>0");

    server_print("[CS:GO Missions] v%s inicijalizovan", VERSION);
}

public plugin_end()
{
    if (g_vault != INVALID_HANDLE)
        nvault_close(g_vault);
}

public client_putinserver(id)
{
    ResetMissionState(id);

    if (!is_user_bot(id) && !is_user_hltv(id))
    {
        remove_task(id + TASK_LOAD_MISSIONS);
        set_task(0.5, "TaskLoadMissions", id + TASK_LOAD_MISSIONS);
    }
}

public client_authorized(id)
{
    if (!is_user_bot(id) && !is_user_hltv(id) && !g_bLoaded[id])
        LoadMissions(id);
}

public TaskLoadMissions(taskid)
{
    new id = taskid - TASK_LOAD_MISSIONS;

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id) || g_bLoaded[id])
        return;

    LoadMissions(id);

    if (!g_bLoaded[id])
        set_task(1.0, "TaskLoadMissions", taskid);
}

public client_disconnected(id)
{
    SaveMissions(id);
    remove_task(id + TASK_LOAD_MISSIONS);
    ResetMissionState(id);
}

ResetMissionState(id)
{
    g_bLoaded[id] = false;
    g_iDayStamp[id] = 0;
    g_iWeekStamp[id] = 0;
    g_iDKills[id] = 0;
    g_iDHS[id] = 0;
    g_iDBomb[id] = 0;
    g_iWKills[id] = 0;
    g_iWHS[id] = 0;
    g_iClaimMask[id] = 0;
}

GetMissionKey(id, key[], len)
{
    new auth[35];
    get_user_authid(id, auth, charsmax(auth));

    if (!auth[0] || equal(auth, "STEAM_ID_PENDING"))
    {
        key[0] = EOS;
        return;
    }

    formatex(key, len, "a_%s", auth);
}

LoadMissions(id)
{
    if (g_vault == INVALID_HANDLE)
        return;

    new key[48], val[128];

    GetMissionKey(id, key, charsmax(key));

    if (!key[0])
        return;

    g_iDayStamp[id] = get_systime() / 86400;
    g_iWeekStamp[id] = get_systime() / 604800;

    if (nvault_get(g_vault, key, val, charsmax(val)))
    {
        new p[10][16];

        parse(val, p[0], charsmax(p[]), p[1], charsmax(p[]), p[2], charsmax(p[]), p[3], charsmax(p[]),
              p[4], charsmax(p[]), p[5], charsmax(p[]), p[6], charsmax(p[]), p[7], charsmax(p[]),
              p[8], charsmax(p[]), p[9], charsmax(p[]));

        new savedDay = str_to_num(p[0]);
        new savedWeek = str_to_num(p[1]);

        g_iDKills[id] = str_to_num(p[2]);
        g_iDHS[id] = str_to_num(p[3]);
        g_iDBomb[id] = str_to_num(p[4]);
        g_iWKills[id] = str_to_num(p[5]);
        g_iWHS[id] = str_to_num(p[6]);
        g_iClaimMask[id] = str_to_num(p[7]);

        if (savedDay != g_iDayStamp[id])
        {
            g_iDKills[id] = 0;
            g_iDHS[id] = 0;
            g_iDBomb[id] = 0;
            g_iClaimMask[id] &= ~((1 << CLAIM_DKILLS) | (1 << CLAIM_DHS) | (1 << CLAIM_DBOMB));
        }

        if (savedWeek != g_iWeekStamp[id])
        {
            g_iWKills[id] = 0;
            g_iWHS[id] = 0;
            g_iClaimMask[id] &= ~((1 << CLAIM_WKILLS) | (1 << CLAIM_WHS));
        }

        g_bLoaded[id] = true;
        SaveMissions(id);
        return;
    }

    g_bLoaded[id] = true;
    SaveMissions(id);
}

SaveMissions(id)
{
    if (g_vault == INVALID_HANDLE || !g_bLoaded[id] || is_user_bot(id) || is_user_hltv(id))
        return;

    new key[48], val[128];

    GetMissionKey(id, key, charsmax(key));

    if (!key[0])
        return;

    formatex(val, charsmax(val), "%d %d %d %d %d %d %d %d 0 0",
        g_iDayStamp[id], g_iWeekStamp[id],
        g_iDKills[id], g_iDHS[id], g_iDBomb[id],
        g_iWKills[id], g_iWHS[id], g_iClaimMask[id]);

    nvault_set(g_vault, key, val);
}

IsCountedMode()
{
    if (!get_pcvar_num(g_pEnabled))
        return false;

    new mode = get_cvar_num("csgo_mode");

    if (mode != 0 && mode != 2)
        return false;

    if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
        return false;

    return true;
}

EnsureDayRollover(id)
{
    if (!g_bLoaded[id])
        return;

    new day = get_systime() / 86400;
    new week = get_systime() / 604800;

    if (g_iDayStamp[id] != day)
    {
        g_iDayStamp[id] = day;
        g_iDKills[id] = 0;
        g_iDHS[id] = 0;
        g_iDBomb[id] = 0;
        g_iClaimMask[id] &= ~((1 << CLAIM_DKILLS) | (1 << CLAIM_DHS) | (1 << CLAIM_DBOMB));
    }

    if (g_iWeekStamp[id] != week)
    {
        g_iWeekStamp[id] = week;
        g_iWKills[id] = 0;
        g_iWHS[id] = 0;
        g_iClaimMask[id] &= ~((1 << CLAIM_WKILLS) | (1 << CLAIM_WHS));
    }
}

public EvDeathMsg()
{
    if (!get_pcvar_num(g_pEnabled))
        return PLUGIN_CONTINUE;

    new killer = read_data(1);
    new victim = read_data(2);
    new hs = read_data(3);

    if (killer < 1 || killer > MAX_PLAYERS || killer == victim)
        return PLUGIN_CONTINUE;

    if (!is_user_connected(killer) || is_user_bot(killer) || is_user_hltv(killer))
        return PLUGIN_CONTINUE;

    if (victim >= 1 && victim <= MAX_PLAYERS && is_user_connected(victim) && get_user_team(killer) == get_user_team(victim))
        return PLUGIN_CONTINUE;

    if (!g_bLoaded[killer] || !IsCountedMode())
        return PLUGIN_CONTINUE;

    EnsureDayRollover(killer);

    g_iDKills[killer]++;
    g_iWKills[killer]++;

    if (hs)
    {
        g_iDHS[killer]++;
        g_iWHS[killer]++;
    }

    CheckMissions(killer);
    SaveMissions(killer);

    return PLUGIN_CONTINUE;
}

public bomb_planted(planter)
{
    AddBombMission(planter);
}

public bomb_defused(defuser)
{
    AddBombMission(defuser);
}

AddBombMission(id)
{
    if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    if (!g_bLoaded[id] || !IsCountedMode())
        return;

    EnsureDayRollover(id);

    g_iDBomb[id]++;

    CheckMissions(id);
    SaveMissions(id);
}

GrantReward(id, scrap, xp, cases, const missionName[])
{
    if (scrap > 0)
        csgo_add_scrap(id, scrap);

    if (xp > 0)
        csgo_add_xp(id, xp);

    if (cases > 0)
        csgo_give_case(id, 0, cases);

    client_print_color(id, print_chat, "^4[CS:GO]^1 Misija zavrsena: ^3%s^1 | Nagrada: ^3%d scrap^1, ^3%d XP^1%s", missionName, scrap, xp, cases > 0 ? " + kutija" : "");
}

CheckMissions(id)
{
    // Daily kills
    if (g_iDKills[id] >= DAILY_KILLS_TARGET && !(g_iClaimMask[id] & (1 << CLAIM_DKILLS)))
    {
        g_iClaimMask[id] |= (1 << CLAIM_DKILLS);
        GrantReward(id, 15, 25, 0, "Dnevni: 25 killova");
    }

    // Daily headshots
    if (g_iDHS[id] >= DAILY_HS_TARGET && !(g_iClaimMask[id] & (1 << CLAIM_DHS)))
    {
        g_iClaimMask[id] |= (1 << CLAIM_DHS);
        GrantReward(id, 10, 20, 0, "Dnevni: 8 headshotova");
    }

    // Daily bomb actions
    if (g_iDBomb[id] >= DAILY_BOMB_TARGET && !(g_iClaimMask[id] & (1 << CLAIM_DBOMB)))
    {
        g_iClaimMask[id] |= (1 << CLAIM_DBOMB);
        GrantReward(id, 10, 20, 0, "Dnevni: 3 bomb akcije");
    }

    // Weekly kills
    if (g_iWKills[id] >= WEEKLY_KILLS_TARGET && !(g_iClaimMask[id] & (1 << CLAIM_WKILLS)))
    {
        g_iClaimMask[id] |= (1 << CLAIM_WKILLS);
        GrantReward(id, 75, 100, 1, "Nedeljni: 150 killova");
    }

    // Weekly headshots
    if (g_iWHS[id] >= WEEKLY_HS_TARGET && !(g_iClaimMask[id] & (1 << CLAIM_WHS)))
    {
        g_iClaimMask[id] |= (1 << CLAIM_WHS);
        GrantReward(id, 50, 75, 0, "Nedeljni: 40 headshotova");
    }
}

public CmdMissions(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_HANDLED;

    if (!g_bLoaded[id])
        LoadMissions(id);

    EnsureDayRollover(id);

    client_print_color(id, print_chat, "^4[CS:GO]^1 ^3DNEVNE MISIJE^1 (reset u ponoc):");
    client_print_color(id, print_chat, "^4[CS:GO]^1 %s25 killova: ^3%d/%d^1", (g_iClaimMask[id] & (1 << CLAIM_DKILLS)) ? "[ZAVRSENO] " : "", g_iDKills[id], DAILY_KILLS_TARGET);
    client_print_color(id, print_chat, "^4[CS:GO]^1 %s8 headshotova: ^3%d/%d^1", (g_iClaimMask[id] & (1 << CLAIM_DHS)) ? "[ZAVRSENO] " : "", g_iDHS[id], DAILY_HS_TARGET);
    client_print_color(id, print_chat, "^4[CS:GO]^1 %s3 bomb akcije: ^3%d/%d^1", (g_iClaimMask[id] & (1 << CLAIM_DBOMB)) ? "[ZAVRSENO] " : "", g_iDBomb[id], DAILY_BOMB_TARGET);

    client_print_color(id, print_chat, "^4[CS:GO]^1 ^3NEDELJNE MISIJE^1 (reset u ponedeljak):");
    client_print_color(id, print_chat, "^4[CS:GO]^1 %s150 killova: ^3%d/%d^1", (g_iClaimMask[id] & (1 << CLAIM_WKILLS)) ? "[ZAVRSENO] " : "", g_iWKills[id], WEEKLY_KILLS_TARGET);
    client_print_color(id, print_chat, "^4[CS:GO]^1 %s40 headshotova: ^3%d/%d^1", (g_iClaimMask[id] & (1 << CLAIM_WHS)) ? "[ZAVRSENO] " : "", g_iWHS[id], WEEKLY_HS_TARGET);

    return PLUGIN_HANDLED;
}
