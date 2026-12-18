// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// ===========================================================================
// CS:GO 5v5 Mix / PUG Queue
//   /mix        - prijavi se u queue (max 10)
//   /mixready   - potvrdi spremnost kad je 10/10
//   /leave      - izadji iz queue-a
//   /mixstatus  - status queue-a
//   amx_mix_start / amx_mix_cancel (admin)
//   - automatski ELO balans (snake draft), botovi popunjavaju do 10
// ===========================================================================

#include <amxmodx>
#include <amxmisc>
#include <cstrike>
#include <hamsandwich>
#include <nvault>
#include <sqlx>
#include <csgo_db>
#include <csgomod>

#define PLUGIN  "CS:GO Mix 5v5"
#undef VERSION
#define VERSION "1.1"
#define AUTHOR  "Gligorije (custom)"

#define MAX_QUEUE 10
#define READY_TIMEOUT 20.0

#define TASK_MIX_FILL 8540
#define TASK_MIX_ASSIGN 8541
#define TASK_MIX_RESTART 8542
#define TASK_MIX_READY_TIMEOUT 8543
#define TASK_MIX_BALANCE 8544
#define TASK_MIX_RECONNECT 8650
#define TASK_MIX_RECONNECT_RESPAWN 8700
#define TASK_MIX_LEAVE 8900

#define MAX_RESERVED 10
#define RECONNECT_WINDOW 120
#define MAX_ROSTER 10
#define MAX_LEAVERS 10

new g_pEnabled;
new g_pMixMoney;
new g_pMixRounds;
new g_pLeavePenalty;
new g_pLeaveCooldown;

// Roster aktivnog mix meca (po SteamID-u, prezivi reconnect u drugi slot) +
// snapshot ELO-a pre meca za ponistavanje bez ELO promene.
new g_szPartAuth[MAX_ROSTER][35];
new g_szPartName[MAX_ROSTER][64];
new g_iPartTeam[MAX_ROSTER];
new Float:g_fPartEloBefore[MAX_ROSTER];
new bool:g_bPartUsed[MAX_ROSTER];

// Igrac je izasao iz aktivnog mix meca i ceka reconnect prozor.
new g_szLeaveAuth[MAX_LEAVERS][35];
new g_szLeaveName[MAX_LEAVERS][64];
new g_iLeaveTeam[MAX_LEAVERS];
new g_iLeaveUntil[MAX_LEAVERS];
new g_iLeavePart[MAX_LEAVERS];
new bool:g_bLeaveUsed[MAX_LEAVERS];

// Napustio mec posle isteka reconnect prozora - blokiran do kraja meca.
new g_szAbandoned[MAX_ROSTER][35];
new bool:g_bAbandonedUsed[MAX_ROSTER];

new g_vaultCooldown;

new g_iQueue[MAX_QUEUE];
new g_iQueueCount;
new bool:g_bInQueue[MAX_PLAYERS + 1];
new bool:g_bMixReady[MAX_PLAYERS + 1];
new bool:g_bReadyPhase;
new bool:g_bMixActive;
new bool:g_bMixStarting;

new g_iTeamT[5];
new g_iTeamCT[5];

// Reconnect protection (slot/tim se cuva 120s)
new bool:g_bMixParticipant[MAX_PLAYERS + 1];
new g_iMixTeam[MAX_PLAYERS + 1];
new g_szResSteam[MAX_RESERVED][35];
new g_szResName[MAX_RESERVED][32];
new g_iResTeam[MAX_RESERVED];
new g_iResUntil[MAX_RESERVED];
new bool:g_bResActive[MAX_RESERVED];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled       = register_cvar("csgo_mix_enabled", "1");
    g_pMixMoney      = register_cvar("csgo_mix_startmoney", "800");
    g_pMixRounds     = register_cvar("csgo_mix_maxrounds", "30");
    g_pLeavePenalty  = register_cvar("csgo_mix_leave_penalty", "15.0");
    g_pLeaveCooldown = register_cvar("csgo_mix_leave_cooldown", "15");

    g_vaultCooldown = nvault_open("csgo_mix_cooldown");

    register_clcmd("say /mix", "CmdMix");
    register_clcmd("say_team /mix", "CmdMix");
    register_clcmd("say /queue", "CmdMix");
    register_clcmd("say_team /queue", "CmdMix");
    register_clcmd("say /leave", "CmdLeave");
    register_clcmd("say_team /leave", "CmdLeave");
    register_clcmd("say /mixleave", "CmdLeave");
    register_clcmd("say /mixready", "CmdMixReady");
    register_clcmd("say_team /mixready", "CmdMixReady");
    register_clcmd("say /mixstatus", "CmdMixStatus");
    register_clcmd("say_team /mixstatus", "CmdMixStatus");

    register_concmd("amx_mix_start", "CmdAdminMixStart", ADMIN_VOTE, "- pokreni 5v5 mix odmah");
    register_concmd("amx_mix_cancel", "CmdAdminMixCancel", ADMIN_VOTE, "- otkazi mix queue/ready");

    set_cvar_num("csgo_mix_readyphase", 0);

    server_print("[CS:GO Mix] v%s inicijalizovan", VERSION);
}

public plugin_end()
{
    remove_task(TASK_MIX_FILL);
    remove_task(TASK_MIX_ASSIGN);
    remove_task(TASK_MIX_RESTART);
    remove_task(TASK_MIX_READY_TIMEOUT);
    remove_task(TASK_MIX_BALANCE);

    for (new i = 0; i < MAX_LEAVERS; i++)
        remove_task(TASK_MIX_LEAVE + i);

    if (g_vaultCooldown != INVALID_HANDLE)
        nvault_close(g_vaultCooldown);
}

public plugin_cfg()
{
    remove_task(TASK_MIX_FILL);
    remove_task(TASK_MIX_ASSIGN);
    remove_task(TASK_MIX_RESTART);
    remove_task(TASK_MIX_READY_TIMEOUT);
    remove_task(TASK_MIX_BALANCE);

    ResetRoster();
    ResetLeavers();
    ResetAbandoned();

    g_iQueueCount = 0;
    g_bReadyPhase = false;
    g_bMixActive = false;
    g_bMixStarting = false;
    set_cvar_num("csgo_mix_readyphase", 0);

    for (new i = 0; i < MAX_QUEUE; i++)
        g_iQueue[i] = 0;

    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        g_bInQueue[i] = false;
        g_bMixReady[i] = false;
        g_bMixParticipant[i] = false;
        g_iMixTeam[i] = 0;
    }

    for (new i = 0; i < MAX_RESERVED; i++)
    {
        g_bResActive[i] = false;
        g_szResSteam[i][0] = EOS;
        g_szResName[i][0] = EOS;
        g_iResTeam[i] = 0;
        g_iResUntil[i] = 0;
    }

    // Vrati YaPB na default public quota (6v6 = 12 botova; mix koristi fill 10 dok traje)
    server_cmd("yb_quota_mode normal");
    server_cmd("yb_quota 12");
    server_cmd("yb_autovacate 1");
}

stock ResetRoster()
{
    for (new i = 0; i < MAX_ROSTER; i++)
    {
        g_bPartUsed[i] = false;
        g_szPartAuth[i][0] = EOS;
        g_szPartName[i][0] = EOS;
        g_iPartTeam[i] = 0;
        g_fPartEloBefore[i] = 0.0;
    }
}

stock ResetLeavers()
{
    for (new i = 0; i < MAX_LEAVERS; i++)
    {
        remove_task(TASK_MIX_LEAVE + i);
        g_bLeaveUsed[i] = false;
        g_szLeaveAuth[i][0] = EOS;
        g_szLeaveName[i][0] = EOS;
        g_iLeaveTeam[i] = 0;
        g_iLeaveUntil[i] = 0;
        g_iLeavePart[i] = -1;
    }
}

stock ResetAbandoned()
{
    for (new i = 0; i < MAX_ROSTER; i++)
    {
        g_bAbandonedUsed[i] = false;
        g_szAbandoned[i][0] = EOS;
    }
}

stock FindRosterByAuth(const auth[])
{
    if (!auth[0] || equal(auth, "STEAM_ID_PENDING"))
        return -1;

    for (new i = 0; i < MAX_ROSTER; i++)
    {
        if (g_bPartUsed[i] && equal(g_szPartAuth[i], auth))
            return i;
    }

    return -1;
}

stock AddRosterParticipant(id, team, const auth[])
{
    if (!auth[0] || equal(auth, "STEAM_ID_PENDING"))
        return -1;

    new idx = FindRosterByAuth(auth);

    if (idx >= 0)
    {
        g_iPartTeam[idx] = team;
        return idx;
    }

    for (new i = 0; i < MAX_ROSTER; i++)
    {
        if (g_bPartUsed[i])
            continue;

        g_bPartUsed[i] = true;
        copy(g_szPartAuth[i], charsmax(g_szPartAuth[]), auth);
        get_user_name(id, g_szPartName[i], charsmax(g_szPartName[]));
        g_iPartTeam[i] = team;
        g_fPartEloBefore[i] = csgo_get_elo(id);
        return i;
    }

    return -1;
}

stock FindPlayerByAuth(const auth[])
{
    if (!auth[0] || equal(auth, "STEAM_ID_PENDING"))
        return 0;

    new pidAuth[35];

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        get_user_authid(i, pidAuth, charsmax(pidAuth));

        if (equal(pidAuth, auth))
            return i;
    }

    return 0;
}

stock CountConnectedParticipants(team)
{
    new count = 0;

    for (new i = 0; i < MAX_ROSTER; i++)
    {
        if (!g_bPartUsed[i])
            continue;

        if (team != 0 && g_iPartTeam[i] != team)
            continue;

        if (FindPlayerByAuth(g_szPartAuth[i]))
            count++;
    }

    return count;
}

stock CancelLeaverByAuth(const auth[])
{
    for (new i = 0; i < MAX_LEAVERS; i++)
    {
        if (!g_bLeaveUsed[i] || !equal(g_szLeaveAuth[i], auth))
            continue;

        remove_task(TASK_MIX_LEAVE + i);
        g_bLeaveUsed[i] = false;
        return true;
    }

    return false;
}

stock IsAbandonedAuth(const auth[])
{
    for (new i = 0; i < MAX_ROSTER; i++)
    {
        if (g_bAbandonedUsed[i] && equal(g_szAbandoned[i], auth))
            return true;
    }

    return false;
}

stock AddAbandonedAuth(const auth[])
{
    if (IsAbandonedAuth(auth))
        return;

    for (new i = 0; i < MAX_ROSTER; i++)
    {
        if (g_bAbandonedUsed[i])
            continue;

        g_bAbandonedUsed[i] = true;
        copy(g_szAbandoned[i], charsmax(g_szAbandoned[]), auth);
        return;
    }
}

stock GetCooldownUntil(id)
{
    if (g_vaultCooldown == INVALID_HANDLE)
        return 0;

    new auth[35];

    get_user_authid(id, auth, charsmax(auth));

    if (!auth[0] || equal(auth, "STEAM_ID_PENDING"))
        return 0;

    new key[48], value[24];

    formatex(key, charsmax(key), "cd_%s", auth);

    if (nvault_get(g_vaultCooldown, key, value, charsmax(value)))
        return str_to_num(value);

    return 0;
}

stock SetCooldownForAuth(const auth[], until)
{
    if (g_vaultCooldown == INVALID_HANDLE || !auth[0])
        return;

    new key[48], value[24];

    formatex(key, charsmax(key), "cd_%s", auth);
    num_to_str(until, value, charsmax(value));
    nvault_set(g_vaultCooldown, key, value);
}

stock CreateLeaverRecord(id, const auth[], const name[])
{
    for (new li = 0; li < MAX_LEAVERS; li++)
    {
        if (g_bLeaveUsed[li])
            continue;

        g_bLeaveUsed[li] = true;
        copy(g_szLeaveAuth[li], charsmax(g_szLeaveAuth[]), auth);
        copy(g_szLeaveName[li], charsmax(g_szLeaveName[]), name);

        new idx = FindRosterByAuth(auth);
        g_iLeavePart[li] = idx;
        g_iLeaveTeam[li] = (idx >= 0) ? g_iPartTeam[idx] : _:cs_get_user_team(id);
        g_iLeaveUntil[li] = get_systime() + RECONNECT_WINDOW;

        remove_task(TASK_MIX_LEAVE + li);
        set_task(float(RECONNECT_WINDOW), "TaskMixLeaveTimeout", TASK_MIX_LEAVE + li);
        return li;
    }

    return -1;
}

stock bool:MixDbExec(const sql[])
{
    new Handle:conn = csgo_db_connection();

    if (conn == Empty_Handle)
        return false;

    new Handle:q = SQL_PrepareQuery(conn, sql);

    if (q == Empty_Handle)
        return false;

    new bool:ok = bool:SQL_Execute(q);

    if (!ok)
    {
        new err[128];
        SQL_QueryError(q, err, charsmax(err));
        log_to_file("csgo-error.log", "[Mix] SQL error: %s", err);
    }

    SQL_FreeHandle(q);
    return ok;
}

stock RestoreMixCvars()
{
    set_cvar_num("mp_freezetime", 6);
    set_cvar_num("mp_buytime", 1);
    set_cvar_float("mp_roundtime", 1.92);
    set_cvar_num("mp_c4timer", 35);
    set_cvar_num("mp_startmoney", 800);
    set_cvar_num("mp_timelimit", 0);
    set_cvar_num("mp_round_infinite", 0);
    set_cvar_num("csgo_regular_rounds", 30);
    set_cvar_num("mp_autoteambalance", 1);
    set_cvar_num("mp_limitteams", 2);
    server_cmd("yb_quota_mode normal");
    server_cmd("yb_quota 12");
    server_cmd("yb_autovacate 1");
}

stock AbortMixMatch(const reason[])
{
    if (!g_bMixActive && !g_bMixStarting)
        return;

    if (g_bMixActive)
    {
        new Handle:conn = csgo_db_connection();

        for (new i = 0; i < MAX_ROSTER; i++)
        {
            if (!g_bPartUsed[i])
                continue;

            new pid = FindPlayerByAuth(g_szPartAuth[i]);

            if (pid && csgo_set_elo(pid, g_fPartEloBefore[i]))
                continue;

            if (conn != Empty_Handle)
            {
                new safeAuth[64], query[256];
                mysql_escape_string(g_szPartAuth[i], safeAuth, charsmax(safeAuth));
                formatex(query, charsmax(query), "UPDATE `csgo_ranks` SET `elorank` = %.2f WHERE `steamid` = ^"%s^";", g_fPartEloBefore[i], safeAuth);
                MixDbExec(query);
            }
        }
    }

    remove_task(TASK_MIX_FILL);
    remove_task(TASK_MIX_ASSIGN);
    remove_task(TASK_MIX_RESTART);
    remove_task(TASK_MIX_READY_TIMEOUT);
    remove_task(TASK_MIX_BALANCE);
    remove_task(TASK_MIX_RECONNECT);
    remove_task(TASK_MIX_RECONNECT_RESPAWN);

    g_bMixStarting = false;
    g_bMixActive = false;
    set_cvar_num("csgo_mix_readyphase", 0);

    for (new i = 0; i < MAX_RESERVED; i++)
        g_bResActive[i] = false;

    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        g_bMixParticipant[i] = false;
        g_iMixTeam[i] = 0;
        g_bMixReady[i] = false;
    }

    ClearQueue();
    ResetRoster();
    ResetLeavers();
    ResetAbandoned();
    RestoreMixCvars();

    client_print_color(0, print_chat, "^4[CS:GO]^1 Mix mec je ponisten (%s) - ELO je vracen na stanje pre meca.", reason);
    remove_task(TASK_MIX_RESTART);
    set_task(0.8, "TaskMixRestart", TASK_MIX_RESTART);
}

public TaskMixLeaveTimeout(taskid)
{
    new li = taskid - TASK_MIX_LEAVE;

    if (li < 0 || li >= MAX_LEAVERS || !g_bLeaveUsed[li])
        return;

    if (!g_bMixActive)
    {
        g_bLeaveUsed[li] = false;
        return;
    }

    new auth[35], name[64];
    copy(auth, charsmax(auth), g_szLeaveAuth[li]);
    copy(name, charsmax(name), g_szLeaveName[li]);

    new pid = FindPlayerByAuth(auth);

    if (pid)
    {
        if (g_bMixParticipant[pid])
        {
            g_bLeaveUsed[li] = false;
            return;
        }

        // Igrac se upravo vratio; sacekaj TaskCheckMixReconnect (2.5s) pre kazne.
        if (!IsAbandonedAuth(auth) && get_systime() <= g_iLeaveUntil[li] + 6)
        {
            set_task(3.0, "TaskMixLeaveTimeout", taskid);
            return;
        }
    }

    g_bLeaveUsed[li] = false;

    if (CountConnectedParticipants(1) < 1 || CountConnectedParticipants(2) < 1 || CountConnectedParticipants(0) < 2)
    {
        AbortMixMatch("tim je ostao bez dovoljno ljudi");
        return;
    }

    new Float:penalty = get_pcvar_float(g_pLeavePenalty);
    new minutes = get_pcvar_num(g_pLeaveCooldown);

    if (penalty > 0.0)
    {
        if (!pid || !csgo_adjust_elo(pid, -penalty))
        {
            new safeAuth[64], query[256];
            mysql_escape_string(auth, safeAuth, charsmax(safeAuth));
            formatex(query, charsmax(query), "UPDATE `csgo_ranks` SET `elorank` = GREATEST(1.0, `elorank` - %.2f) WHERE `steamid` = ^"%s^";", penalty, safeAuth);
            MixDbExec(query);
        }
    }

    if (minutes > 0)
        SetCooldownForAuth(auth, get_systime() + minutes * 60);

    AddAbandonedAuth(auth);

    if (pid)
        cs_set_user_team(pid, CS_TEAM_SPECTATOR, CS_DONTCHANGE);

    client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 se nije vratio u mix mec - ^3-%.0f ELO^1 i cooldown ^3%d min^1.", name, penalty, minutes);
}

public client_putinserver(id)
{
    g_bInQueue[id] = false;
    g_bMixReady[id] = false;
    g_bMixParticipant[id] = false;
    g_iMixTeam[id] = 0;

    if (g_bMixActive && !is_user_bot(id) && !is_user_hltv(id))
    {
        remove_task(id + TASK_MIX_RECONNECT);
        set_task(2.5, "TaskCheckMixReconnect", id + TASK_MIX_RECONNECT);
    }
}

public client_disconnected(id)
{
    if (g_bInQueue[id])
    {
        RemoveFromQueue(id);
        client_print_color(0, print_chat, "^4[CS:GO]^1 Igrac je napustio mix queue (%d/%d).", g_iQueueCount, MAX_QUEUE);
    }

    g_bInQueue[id] = false;
    g_bMixReady[id] = false;

    if (g_bReadyPhase && g_iQueueCount < MAX_QUEUE)
        CancelReadyPhase(true);

    remove_task(id + TASK_MIX_RECONNECT);
    remove_task(id + TASK_MIX_RECONNECT_RESPAWN);

    // Reconnect protection: ako je bio u aktivnom mix mecu, sacuvaj mesto 120s
    if (g_bMixActive && g_bMixParticipant[id] && !is_user_bot(id) && !is_user_hltv(id))
    {
        new auth[35], name[32];
        get_user_authid(id, auth, charsmax(auth));
        get_user_name(id, name, charsmax(name));

        if (auth[0] && !equal(auth, "STEAM_ID_PENDING"))
        {
            CreateLeaverRecord(id, auth, name);

            for (new i = 0; i < MAX_RESERVED; i++)
            {
                if (g_bResActive[i] && get_systime() >= g_iResUntil[i])
                    g_bResActive[i] = false;

                if (!g_bResActive[i])
                {
                    copy(g_szResSteam[i], charsmax(g_szResSteam[]), auth);
                    copy(g_szResName[i], charsmax(g_szResName[]), name);
                    g_iResTeam[i] = g_iMixTeam[id];
                    g_iResUntil[i] = get_systime() + RECONNECT_WINDOW;
                    g_bResActive[i] = true;
                    break;
                }
            }
        }

        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 je izasao iz mix-a - ima %d s da se vrati u svoj tim.", name, RECONNECT_WINDOW);
    }

    g_bMixParticipant[id] = false;
    g_iMixTeam[id] = 0;
}

public TaskCheckMixReconnect(taskid)
{
    new id = taskid - TASK_MIX_RECONNECT;

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id) || !g_bMixActive)
        return;

    new auth[35], name[32];
    get_user_authid(id, auth, charsmax(auth));
    get_user_name(id, name, charsmax(name));

    if (!auth[0] || equal(auth, "STEAM_ID_PENDING"))
    {
        set_task(1.0, "TaskCheckMixReconnect", taskid);
        return;
    }

    for (new i = 0; i < MAX_RESERVED; i++)
    {
        if (!g_bResActive[i])
            continue;

        if (get_systime() >= g_iResUntil[i])
        {
            g_bResActive[i] = false;
            continue;
        }

        if (equal(g_szResSteam[i], auth))
        {
            new team = g_iResTeam[i];
            g_bResActive[i] = false;
            CancelLeaverByAuth(auth);

            if (team == 1 || team == 2)
            {
                cs_set_user_team(id, team == 1 ? CS_TEAM_T : CS_TEAM_CT, CS_DONTCHANGE);
                g_bMixParticipant[id] = true;
                g_iMixTeam[id] = team;

                client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 se vratio u mix - vracen u tim ^3%s^1!", name, team == 1 ? "T" : "CT");

                set_task(0.6, "TaskMixReconnectRespawn", id + TASK_MIX_RECONNECT_RESPAWN);
            }
            return;
        }
    }

    if (IsAbandonedAuth(auth))
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Napustio si aktivni mix mec - ne mozes se vratiti do njegovog kraja.");
        cs_set_user_team(id, CS_TEAM_SPECTATOR, CS_DONTCHANGE);
    }
}

public TaskMixReconnectRespawn(taskid)
{
    new id = taskid - TASK_MIX_RECONNECT_RESPAWN;

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id) || !g_bMixActive)
        return;

    if (!is_user_alive(id))
        ExecuteHamB(Ham_CS_RoundRespawn, id);
}

AddToQueue(id)
{
    if (g_iQueueCount >= MAX_QUEUE)
        return false;

    g_iQueue[g_iQueueCount++] = id;
    g_bInQueue[id] = true;
    return true;
}

RemoveFromQueue(id)
{
    for (new i = 0; i < g_iQueueCount; i++)
    {
        if (g_iQueue[i] == id)
        {
            for (new j = i; j < g_iQueueCount - 1; j++)
                g_iQueue[j] = g_iQueue[j + 1];

            g_iQueueCount--;
            g_bInQueue[id] = false;
            g_bMixReady[id] = false;
            return true;
        }
    }

    g_bInQueue[id] = false;
    g_bMixReady[id] = false;
    return false;
}

ClearQueue()
{
    for (new i = 0; i < MAX_QUEUE; i++)
        g_iQueue[i] = 0;

    g_iQueueCount = 0;
    g_bReadyPhase = false;
    set_cvar_num("csgo_mix_readyphase", 0);
    remove_task(TASK_MIX_READY_TIMEOUT);

    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        g_bInQueue[i] = false;
        g_bMixReady[i] = false;
    }
}

public CmdMix(id)
{
    if (!get_pcvar_num(g_pEnabled))
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Mix je iskljucen.");
        return PLUGIN_HANDLED;
    }

    if (is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_HANDLED;

    new cooldownUntil = GetCooldownUntil(id);

    if (cooldownUntil > get_systime())
    {
        new left = cooldownUntil - get_systime();
        client_print_color(id, print_chat, "^4[CS:GO]^1 Mix cooldown: jos ^3%d min %d s^1 zbog napustanja meca.", left / 60, left % 60);
        return PLUGIN_HANDLED;
    }

    if (g_bMixActive)
    {
        new auth[35];
        get_user_authid(id, auth, charsmax(auth));

        if (IsAbandonedAuth(auth))
            client_print_color(id, print_chat, "^4[CS:GO]^1 Napustio si aktivni mix mec - ne mozes ucestvovati do njegovog kraja.");
        else
            client_print_color(id, print_chat, "^4[CS:GO]^1 Mix 5v5 je vec u toku na ovoj mapi.");

        return PLUGIN_HANDLED;
    }

    if (g_bMixStarting)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Mix se upravo pokrece...");
        return PLUGIN_HANDLED;
    }

    if (g_bInQueue[id])
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Vec si u mix queue-u (%d/%d).", g_iQueueCount, MAX_QUEUE);
        return PLUGIN_HANDLED;
    }

    if (!AddToQueue(id))
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Mix queue je pun (%d/%d).", g_iQueueCount, MAX_QUEUE);
        return PLUGIN_HANDLED;
    }

    new name[32];
    get_user_name(id, name, charsmax(name));

    client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 se prijavio za MIX 5v5! (%d/%d) - /mix za prijavu, /leave za izlaz.",
        name, g_iQueueCount, MAX_QUEUE);

    if (g_iQueueCount >= MAX_QUEUE && !g_bReadyPhase)
        StartReadyPhase();

    return PLUGIN_HANDLED;
}

public CmdLeave(id)
{
    if (!g_bInQueue[id])
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Nisi u mix queue-u.");
        return PLUGIN_HANDLED;
    }

    RemoveFromQueue(id);

    new name[32];
    get_user_name(id, name, charsmax(name));

    client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 je napustio mix queue (%d/%d).", name, g_iQueueCount, MAX_QUEUE);

    if (g_bReadyPhase)
        CancelReadyPhase(true);

    return PLUGIN_HANDLED;
}

public CmdMixReady(id)
{
    // /ready koristi i warmup; ako warmup nije aktivan i nije mix ready faza, ignorisi tiho
    if (!g_bReadyPhase)
    {
        if (g_bInQueue[id] && !g_bMixActive && !g_bMixStarting)
            client_print_color(id, print_chat, "^4[CS:GO]^1 Cekamo da se skupi 10 igraca (%d/%d).", g_iQueueCount, MAX_QUEUE);

        return PLUGIN_CONTINUE;
    }

    if (!g_bInQueue[id] || is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_HANDLED;

    if (g_bMixReady[id])
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Vec si spreman.");
        return PLUGIN_HANDLED;
    }

    g_bMixReady[id] = true;

    new ready = CountReady();
    new name[32];
    get_user_name(id, name, charsmax(name));

    client_print_color(0, print_chat, "^4[CS:GO]^1 ^3%s^1 je spreman! (%d/%d)", name, ready, g_iQueueCount);

    if (ready >= g_iQueueCount)
    {
        remove_task(TASK_MIX_READY_TIMEOUT);
        g_bReadyPhase = false;
        set_cvar_num("csgo_mix_readyphase", 0);
        client_print_color(0, print_chat, "^4[CS:GO]^1 Svi spremni - MIX 5v5 pocinje!");
        StartMixMatch();
    }

    return PLUGIN_HANDLED;
}

public CmdMixStatus(id)
{
    client_print_color(id, print_chat, "^4[CS:GO]^1 Mix queue: ^3%d/10^1 | Spreman: ^3%d | Status: ^3%s",
        g_iQueueCount, CountReady(), g_bMixActive ? "MIX U TOKU" : (g_bReadyPhase ? "READY CHECK" : (g_bMixStarting ? "STARTING" : "CEKANJE")));
    return PLUGIN_HANDLED;
}

CountReady()
{
    new count = 0;

    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        if (g_bInQueue[i] && g_bMixReady[i])
            count++;
    }

    return count;
}

StartReadyPhase()
{
    g_bReadyPhase = true;
    set_cvar_num("csgo_mix_readyphase", 1);

    for (new i = 1; i <= MAX_PLAYERS; i++)
        g_bMixReady[i] = false;

    client_print_color(0, print_chat, "^4[CS:GO]^1 ^3MIX 10/10!^1 Svi igraci imaju %d sekundi da ukucaju ^3/mixready^1 (ili /ready).", floatround(READY_TIMEOUT));

    remove_task(TASK_MIX_READY_TIMEOUT);
    set_task(READY_TIMEOUT, "TaskMixReadyTimeout", TASK_MIX_READY_TIMEOUT);
}

public TaskMixReadyTimeout()
{
    if (!g_bReadyPhase)
        return;

    // Ukloni sve koji nisu spremni
    for (new i = g_iQueueCount - 1; i >= 0; i--)
    {
        new id = g_iQueue[i];

        if (!g_bMixReady[id])
        {
            g_bInQueue[id] = false;
            // shift
            for (new j = i; j < g_iQueueCount - 1; j++)
                g_iQueue[j] = g_iQueue[j + 1];
            g_iQueueCount--;
        }
    }

    g_bReadyPhase = false;
    set_cvar_num("csgo_mix_readyphase", 0);

    for (new i = 1; i <= MAX_PLAYERS; i++)
        g_bMixReady[i] = false;

    client_print_color(0, print_chat, "^4[CS:GO]^1 Ready check istekao - queue je sada ^3%d/10^1. Ukucajte /mix ponovo.", g_iQueueCount);
}

CancelReadyPhase(bool:announce)
{
    if (!g_bReadyPhase)
        return;

    g_bReadyPhase = false;
    set_cvar_num("csgo_mix_readyphase", 0);
    remove_task(TASK_MIX_READY_TIMEOUT);

    for (new i = 1; i <= MAX_PLAYERS; i++)
        g_bMixReady[i] = false;

    if (announce)
        client_print_color(0, print_chat, "^4[CS:GO]^1 Ready check otkazan - queue: %d/10. Ukucajte /mix ponovo.", g_iQueueCount);
}

public CmdAdminMixStart(id, level, cid)
{
    if (!cmd_access(id, level, cid, 1))
        return PLUGIN_HANDLED;

    if (g_bMixActive || g_bMixStarting)
    {
        console_print(id, "* Mix je vec pokrenut ili se pokrece.");
        return PLUGIN_HANDLED;
    }

    if (g_bReadyPhase)
    {
        remove_task(TASK_MIX_READY_TIMEOUT);
        g_bReadyPhase = false;
        set_cvar_num("csgo_mix_readyphase", 0);
    }

    // Ako queue nema dovoljno igraca, ubaci sve prisutne ljude
    if (g_iQueueCount < 2)
    {
        for (new i = 1; i <= get_maxplayers(); i++)
        {
            if (is_user_connected(i) && !is_user_bot(i) && !is_user_hltv(i) && !g_bInQueue[i])
                AddToQueue(i);
        }
    }

    if (g_iQueueCount < 2)
    {
        console_print(id, "* Potrebno je najmanje 2 igraca za mix (trenutno %d).", g_iQueueCount);
        return PLUGIN_HANDLED;
    }

    client_print_color(0, print_chat, "^4[CS:GO]^1 Admin je pokrenuo MIX 5v5 (%d igraca u queue-u, ostalo popunjavaju botovi)!", g_iQueueCount);
    StartMixMatch();

    return PLUGIN_HANDLED;
}

public CmdAdminMixCancel(id, level, cid)
{
    if (!cmd_access(id, level, cid, 1))
        return PLUGIN_HANDLED;

    if (g_bMixActive)
    {
        AbortMixMatch("admin je otkazao mec");
        console_print(id, "* Mix mec je ponisten (ELO vracen), server je vracen u klasicni rezim.");
        return PLUGIN_HANDLED;
    }

    remove_task(TASK_MIX_FILL);
    remove_task(TASK_MIX_ASSIGN);
    remove_task(TASK_MIX_RESTART);
    g_bMixStarting = false;
    g_bReadyPhase = false;
    g_bMixActive = false;
    set_cvar_num("csgo_mix_readyphase", 0);
    remove_task(TASK_MIX_READY_TIMEOUT);

    for (new i = 1; i <= MAX_PLAYERS; i++)
        g_bMixReady[i] = false;

    ClearQueue();
    client_print_color(0, print_chat, "^4[CS:GO]^1 Admin je otkazao mix queue.");
    console_print(id, "* Mix queue otkazan.");

    return PLUGIN_HANDLED;
}

ApplyMixCvars()
{
    set_cvar_num("csgo_mode", 0);
    set_cvar_num("mp_freezetime", 6);
    set_cvar_num("mp_buytime", 1);
    set_cvar_float("mp_roundtime", 1.92);
    set_cvar_num("mp_c4timer", 35);
    set_cvar_num("mp_startmoney", get_pcvar_num(g_pMixMoney));
    set_cvar_num("mp_timelimit", 0);
    set_cvar_num("mp_round_infinite", 0);
    set_cvar_num("csgo_regular_rounds", get_pcvar_num(g_pMixRounds));
    set_cvar_num("mp_autoteambalance", 0);
    set_cvar_num("mp_limitteams", 0);
}

StartMixMatch()
{
    if (g_bMixActive || g_bMixStarting)
        return;

    g_bMixStarting = true;

    ResetRoster();
    ResetLeavers();
    ResetAbandoned();

    // Ako je warmup aktivan, prekini ga pre mix-a
    if (get_cvar_num("csgo_match_warmup_active"))
        server_cmd("csgo_warmup_cancel");

    ApplyMixCvars();

    // Očisti postojeće botove i podesi fill quota na 10 ukupno
    server_cmd("yb_quota 0");
    server_cmd("yb kick all");

    client_print_color(0, print_chat, "^4[CS:GO]^1 Priprema MIX 5v5 meca...");

    remove_task(TASK_MIX_FILL);
    set_task(1.2, "TaskMixFillBots", TASK_MIX_FILL);
}

public TaskMixFillBots()
{
    // Ukloni iz queue-a one koji su u medjuvremenu izasli
    for (new i = g_iQueueCount - 1; i >= 0; i--)
    {
        new id = g_iQueue[i];

        if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        {
            for (new j = i; j < g_iQueueCount - 1; j++)
                g_iQueue[j] = g_iQueue[j + 1];
            g_iQueueCount--;
        }
    }

    // YaPB fill quota: ukupno 10 igraca (ljudi + botovi)
    server_cmd("yb_quota_mode fill");
    server_cmd("yb_quota 10");
    server_cmd("yb_autovacate 1");

    remove_task(TASK_MIX_ASSIGN);
    set_task(2.2, "TaskMixAssign", TASK_MIX_ASSIGN);
}

public TaskMixAssign()
{
    AssignTeams();
}

AssignTeams()
{
    new humans[10], hCount = 0;
    new Float:elo[10];

    // 1) Prvo igraci iz queue-a (sortirani po ELO kasnije)
    for (new i = 0; i < g_iQueueCount && hCount < 10; i++)
    {
        new id = g_iQueue[i];

        if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
            continue;

        humans[hCount] = id;
        elo[hCount] = csgo_get_elo(id);
        hCount++;
    }

    // 2) Ako je admin startovao sa manje od 10, dopuni ostalim prisutnim ljudima
    if (hCount < 10)
    {
        for (new id = 1; id <= get_maxplayers() && hCount < 10; id++)
        {
            if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
                continue;

            new bool:already = false;
            for (new k = 0; k < hCount; k++)
            {
                if (humans[k] == id) { already = true; break; }
            }

            if (already)
                continue;

            humans[hCount] = id;
            elo[hCount] = csgo_get_elo(id);
            hCount++;
        }
    }

    // Sortiraj ljude po ELO opadajuce (bubble sort)
    for (new i = 0; i < hCount - 1; i++)
    {
        for (new j = 0; j < hCount - 1 - i; j++)
        {
            if (elo[j] < elo[j + 1])
            {
                new Float:tmp = elo[j];
                elo[j] = elo[j + 1];
                elo[j + 1] = tmp;

                new tmpId = humans[j];
                humans[j] = humans[j + 1];
                humans[j + 1] = tmpId;
            }
        }
    }

    // Formiraj timove (snake draft)
    new tList[10], ctList[10], tCount = 0, ctCount = 0;
    new Float:tElo = 0.0, Float:ctElo = 0.0;

    for (new k = 0; k < hCount; k++)
    {
        if (IsSnakeT(k))
        {
            tList[tCount++] = humans[k];
            tElo += elo[k];
        }
        else
        {
            ctList[ctCount++] = humans[k];
            ctElo += elo[k];
        }
    }

    // Popuni preostale slotove botovima (do 5v5)
    for (new id = 1; id <= get_maxplayers(); id++)
    {
        if (!is_user_connected(id) || !is_user_bot(id) || is_user_hltv(id))
            continue;

        if (tCount < 5 && (tCount <= ctCount))
            tList[tCount++] = id;
        else if (ctCount < 5)
            ctList[ctCount++] = id;
        else if (tCount < 5)
            tList[tCount++] = id;
    }

    // Primeni timove; svi ostali ljudi -> spectatori, visak botova -> spectator
    for (new id = 1; id <= get_maxplayers(); id++)
    {
        if (!is_user_connected(id) || is_user_hltv(id))
            continue;

        new target = 0; // 0 = spectator

        for (new k = 0; k < tCount; k++)
            if (tList[k] == id) { target = 1; break; }

        if (!target)
        {
            for (new k = 0; k < ctCount; k++)
                if (ctList[k] == id) { target = 2; break; }
        }

        if (target == 1)
            cs_set_user_team(id, CS_TEAM_T, CS_DONTCHANGE);
        else if (target == 2)
            cs_set_user_team(id, CS_TEAM_CT, CS_DONTCHANGE);
        else if (!is_user_bot(id))
            cs_set_user_team(id, CS_TEAM_SPECTATOR, CS_DONTCHANGE);

        new bool:isHumanParticipant = (target != 0 && !is_user_bot(id) && !is_user_hltv(id));
        g_bMixParticipant[id] = isHumanParticipant;
        g_iMixTeam[id] = target;

        if (isHumanParticipant)
        {
            new auth[35];
            get_user_authid(id, auth, charsmax(auth));
            AddRosterParticipant(id, target, auth);
        }
    }

    for (new k = 0; k < 5; k++)
    {
        g_iTeamT[k] = (k < tCount) ? tList[k] : 0;
        g_iTeamCT[k] = (k < ctCount) ? ctList[k] : 0;
    }

    // Najava timova
    new tBuf[192], ctBuf[192], name[32];
    tBuf[0] = EOS;
    ctBuf[0] = EOS;

    for (new k = 0; k < tCount; k++)
    {
        get_user_name(tList[k], name, charsmax(name));
        if (k > 0) add(tBuf, charsmax(tBuf), ", ");
        add(tBuf, charsmax(tBuf), name);
    }

    for (new k = 0; k < ctCount; k++)
    {
        get_user_name(ctList[k], name, charsmax(name));
        if (k > 0) add(ctBuf, charsmax(ctBuf), ", ");
        add(ctBuf, charsmax(ctBuf), name);
    }

    new tHumans = 0, ctHumans = 0;
    for (new k = 0; k < tCount; k++)
        if (!is_user_bot(tList[k])) tHumans++;
    for (new k = 0; k < ctCount; k++)
        if (!is_user_bot(ctList[k])) ctHumans++;

    if (tHumans > 0)
        client_print_color(0, print_chat, "^4[CS:GO]^1 MIX 5v5 spreman! ^3T ^1(avg ELO %.0f): %s", tElo / float(tHumans), tBuf);
    else
        client_print_color(0, print_chat, "^4[CS:GO]^1 MIX 5v5 spreman! ^3T^1: %s", tBuf);

    if (ctHumans > 0)
        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3CT ^1(avg ELO %.0f): %s", ctElo / float(ctHumans), ctBuf);
    else
        client_print_color(0, print_chat, "^4[CS:GO]^1 ^3CT^1: %s", ctBuf);

    ClearQueue();
    g_bMixStarting = false;
    g_bMixActive = true;

    remove_task(TASK_MIX_RESTART);
    set_task(0.8, "TaskMixRestart", TASK_MIX_RESTART);
}

bool:IsSnakeT(k)
{
    // ELO snake draft: T dobija indekse 0,3,4,7,8; CT 1,2,5,6,9
    switch (k)
    {
        case 0, 3, 4, 7, 8: return true;
    }

    return false;
}

public TaskMixRestart()
{
    server_cmd("sv_restart 1");

    remove_task(TASK_MIX_BALANCE);
    set_task(1.5, "TaskMixRestoreBalance", TASK_MIX_BALANCE);
}

public TaskMixRestoreBalance()
{
    set_cvar_num("mp_autoteambalance", 1);
    set_cvar_num("mp_limitteams", 2);
}
