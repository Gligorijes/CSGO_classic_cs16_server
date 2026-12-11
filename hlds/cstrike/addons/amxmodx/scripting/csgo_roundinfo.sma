#include <amxmodx>
#include <fakemeta>
#include <cstrike>
#include <fun>
#include <hamsandwich>

#define PLUGIN "CS:GO Round Info"
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

new g_pKnifeRound, g_pMvp, g_pDamageInfo;
new g_iKills[33], g_iDamage[33], g_iDamageTaken[33];
new bool:g_bKnifeRound, g_bBlockBuy;
new g_iRound;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);
    server_print("[CS:GO] %s v%s initialized.", PLUGIN, VERSION);

    g_pKnifeRound = register_cvar("csgo_round_knife", "1");
    g_pMvp = register_cvar("csgo_round_mvp", "1");
    g_pDamageInfo = register_cvar("csgo_round_dmginfo", "1");

    register_logevent("EvRoundStart", 2, "=World triggered ^"Round_Start^"");
    register_logevent("EvRoundEnd", 2, "=World triggered ^"Round_End^"");
    register_event("TextMsg", "evGameStarting", "a", "2=#Game_Commencing", "2=#Game_Reset");

    register_clcmd("buy", "BlockBuy");
    register_clcmd("buyequip", "BlockBuy");
    register_clcmd("buyammo", "BlockBuy");

    RegisterHam(Ham_TakeDamage, "player", "FwdTakeDamage", 0);
    RegisterHam(Ham_Killed, "player", "FwdKilled", 0);
}

public plugin_precache()
{
    for (new i = 1; i < 33; i++)
    {
        g_iKills[i] = 0;
        g_iDamage[i] = 0;
        g_iDamageTaken[i] = 0;
    }
}

public evGameStarting()
{
    g_iRound = 0;
    g_bKnifeRound = false;
}

public BlockBuy(id)
{
    if (!g_bBlockBuy)
        return PLUGIN_CONTINUE;

    client_print_color(id, print_chat, "^4[CS:GO]^1 Kupovina je iskljucena u nozevoj rundi!");
    return PLUGIN_HANDLED;
}

public FwdTakeDamage(victim, inflictor, attacker, Float:damage, damagebits)
{
    if (attacker < 1 || attacker > 32 || victim < 1 || victim > 32)
        return HAM_IGNORED;

    if (attacker == victim)
        return HAM_IGNORED;

    if (!is_user_alive(attacker) || !is_user_alive(victim))
        return HAM_IGNORED;

    new iDamage = floatround(damage);

    g_iDamage[attacker] += iDamage;
    g_iDamageTaken[victim] += iDamage;

    return HAM_IGNORED;
}

public FwdKilled(victim, attacker, shouldgib)
{
    if (attacker >= 1 && attacker <= 32 && attacker != victim)
        g_iKills[attacker]++;

    return HAM_IGNORED;
}

public EvRoundStart()
{
    g_iRound++;

    // nozeva runda samo uklasicnom rezimu, na pocetku mape
    if (get_cvar_num("csgo_mode") != 0)
    {
        g_bKnifeRound = false;
        g_bBlockBuy = false;
        return;
    }

    if (get_pcvar_num(g_pKnifeRound) && g_iRound == 1)
    {
        g_bKnifeRound = true;
        g_bBlockBuy = true;

        set_task(0.3, "TaskSetupKnifeRound");

        client_print(0, print_chat, "[CS:GO] Nozeva runda! Pobednik bira stranu.");
    }
    else
    {
        g_bKnifeRound = false;
        g_bBlockBuy = false;
    }
}

public TaskSetupKnifeRound()
{
    if (g_iRound != 1)
        return;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_alive(i))
            continue;

        if (cs_get_user_team(i) != CS_TEAM_T && cs_get_user_team(i) != CS_TEAM_CT)
            continue;

        strip_user_weapons(i);

        if (!user_has_weapon(i, CSW_KNIFE))
            give_item(i, "weapon_knife");

        cs_set_user_money(i, 0);
        set_pev(i, pev_health, 100.0);
    }
}

public EvRoundEnd()
{
    if (g_bKnifeRound)
    {
        g_bKnifeRound = false;
        g_bBlockBuy = false;

        client_print(0, print_chat, "[CS:GO] Nozeva runda gotova, sledi obicna runda.");
    }

    if (get_pcvar_num(g_pMvp))
        ReportMvp();

    if (get_pcvar_num(g_pDamageInfo))
        ReportDamage();

    for (new i = 1; i < 33; i++)
    {
        g_iKills[i] = 0;
        g_iDamage[i] = 0;
        g_iDamageTaken[i] = 0;
    }
}

ReportMvp()
{
    new bestId = 0;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i))
            continue;

        if (g_iKills[i] <= 0)
            continue;

        if (g_iKills[i] > g_iKills[bestId])
            bestId = i;
    }

    if (bestId == 0)
        return;

    new szName[32];
    get_user_name(bestId, szName, charsmax(szName));

    client_print_color(0, print_chat, "^4[CS:GO]^1 MVP: ^3%s^1 - %d fragova, %d stete.", szName, g_iKills[bestId], g_iDamage[bestId]);
}

ReportDamage()
{
    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i))
            continue;

        if (g_iDamage[i] == 0 && g_iDamageTaken[i] == 0)
            continue;

        client_print_color(i, print_chat, "^4[CS:GO]^1 Prosla runda: ^3%d^1 stete, ^3%d^1 primljene, ^3%d^1 fragova.",
            g_iDamage[i], g_iDamageTaken[i], g_iKills[i]);
    }
}