// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// /t, /ct, /spec — team switch, najvise jednom po rundi.
// Ako je igrac ziv, biva respawnovan u novom timu. Ako je mrtav, tim se
// menja za sledecu rundu. Spectator ne podleze team limitu.

#include <amxmodx>
#include <cstrike>
#include <fun>
#include <hamsandwich>

#define PLUGIN  "CS:GO Team Switch"
#define VERSION "1.0"
#define AUTHOR  "Gligorije (custom)"

new bool:g_bUsed[MAX_PLAYERS + 1];
new g_pEnabled;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_teamswitch_enabled", "1");

    register_clcmd("say /t", "CmdJoinT");
    register_clcmd("say_team /t", "CmdJoinT");
    register_clcmd("say /ct", "CmdJoinCT");
    register_clcmd("say_team /ct", "CmdJoinCT");
    register_clcmd("say /spec", "CmdJoinSpec");
    register_clcmd("say_team /spec", "CmdJoinSpec");
    register_clcmd("say /spectate", "CmdJoinSpec");
    register_clcmd("say_team /spectate", "CmdJoinSpec");

    register_logevent("EvRoundStart", 2, "0=World triggered", "1=Round_Start");
}

public client_putinserver(id)
{
    g_bUsed[id] = false;
}

public client_disconnected(id)
{
    g_bUsed[id] = false;
    remove_task(id);
}

public EvRoundStart()
{
    for (new i = 1; i <= MAX_PLAYERS; i++)
        g_bUsed[i] = false;
}

public CmdJoinT(id)
{
    TryTeamSwitch(id, CS_TEAM_T);
    return PLUGIN_HANDLED;
}

public CmdJoinCT(id)
{
    TryTeamSwitch(id, CS_TEAM_CT);
    return PLUGIN_HANDLED;
}

public CmdJoinSpec(id)
{
    TryTeamSwitch(id, CS_TEAM_SPECTATOR);
    return PLUGIN_HANDLED;
}

stock TryTeamSwitch(id, CsTeams:target)
{
    if (!get_pcvar_num(g_pEnabled))
        return;

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    if (g_bUsed[id])
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Tim si vec menjao ove runde.");
        return;
    }

    new CsTeams:current = cs_get_user_team(id);

    if (current == target)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Vec si u tom timu.");
        return;
    }

    if (target != CS_TEAM_SPECTATOR && !TeamHasRoom(id, target))
    {
        new limit = get_cvar_num("mp_limitteams");

        client_print_color(id, print_chat, "^4[CS:GO]^1 Tim je pun (limit razlike: %d).", limit);
        return;
    }

    new bool:wasAlive = !!is_user_alive(id);
    new deaths = cs_get_user_deaths(id);

    if (wasAlive)
        user_kill(id, 1);

    if (wasAlive)
        cs_set_user_deaths(id, deaths);

    cs_set_user_team(id, target);

    g_bUsed[id] = true;

    if (target == CS_TEAM_SPECTATOR)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Prebacen si u ^3Spectator^1.");
        return;
    }

    if (target == CS_TEAM_T)
        client_print_color(id, print_chat, "^4[CS:GO]^1 Prebacen si u ^3T^1 tim.");
    else
        client_print_color(id, print_chat, "^4[CS:GO]^1 Prebacen si u ^3CT^1 tim.");

    // Ako je bio ziv, vrati ga odmah u igru; ako je bio mrtav, sacekaj
    // sledecu rundu (standardno CS ponasanje).
    if (wasAlive || current == CS_TEAM_SPECTATOR)
        set_task(0.15, "TaskRespawn", id);
}

public TaskRespawn(id)
{
    if (!is_user_connected(id) || is_user_alive(id))
        return;

    new CsTeams:team = cs_get_user_team(id);

    if (team == CS_TEAM_T || team == CS_TEAM_CT)
        ExecuteHamB(Ham_CS_RoundRespawn, id);
}

stock bool:TeamHasRoom(id, CsTeams:target)
{
    new limit = get_cvar_num("mp_limitteams");

    if (limit <= 0)
        return true;

    new players[MAX_PLAYERS], num, tCount, ctCount;

    get_players(players, num, "h");

    for (new i = 0; i < num; i++)
    {
        switch (cs_get_user_team(players[i]))
        {
            case CS_TEAM_T: tCount++;
            case CS_TEAM_CT: ctCount++;
        }
    }

    new CsTeams:current = cs_get_user_team(id);

    // Projektovani brojevi posle prelaska (current team gubi igraca).
    if (target == CS_TEAM_T)
    {
        new projectedT = tCount + 1;
        new projectedCT = ctCount - (current == CS_TEAM_CT ? 1 : 0);

        return projectedT <= projectedCT + limit;
    }

    if (target == CS_TEAM_CT)
    {
        new projectedCT = ctCount + 1;
        new projectedT = tCount - (current == CS_TEAM_T ? 1 : 0);

        return projectedCT <= projectedT + limit;
    }

    return true;
}

