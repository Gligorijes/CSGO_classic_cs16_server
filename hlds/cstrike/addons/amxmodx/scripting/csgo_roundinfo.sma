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
new Float:g_fHpBefore[33];
new bool:g_bKnifeRound, g_bBlockBuy;
new g_iRound;

// Knife round winner data
new g_knifeWinnerId, g_knifeWinnerTeam;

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

    RegisterHam(Ham_TakeDamage, "player", "FwdTakeDamagePre", 0);
    RegisterHam(Ham_TakeDamage, "player", "FwdTakeDamagePost", 1);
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

public FwdTakeDamagePre(victim, inflictor, attacker, Float:damage, damagebits)
{
    if (attacker < 1 || attacker > 32 || victim < 1 || victim > 32)
        return HAM_IGNORED;

    if (attacker == victim)
        return HAM_IGNORED;

    if (!is_user_alive(attacker) || !is_user_alive(victim))
        return HAM_IGNORED;

    // Zapamti HP pre stete
    g_fHpBefore[victim] = pev(victim, pev_health);

    return HAM_IGNORED;
}

public FwdTakeDamagePost(victim, inflictor, attacker, Float:damage, damagebits)
{
    if (attacker < 1 || attacker > 32 || victim < 1 || victim > 32)
        return HAM_IGNORED;

    if (attacker == victim)
        return HAM_IGNORED;

    // Napadac mora biti ziv; zrtva NE mora — killing hit se mora racunati.
    if (!is_user_alive(attacker))
        return HAM_IGNORED;

    // Ignorisi stetu od saigraca
    if (get_user_team(attacker) == get_user_team(victim))
        return HAM_IGNORED;

    // HP posle smrti moze biti <= 0 — klampuj na 0 da damage ne bude prevelik.
    new Float:fHpAfter = pev(victim, pev_health);

    if (fHpAfter < 0.0)
        fHpAfter = 0.0;

    new iDamage = floatround(g_fHpBefore[victim] - fHpAfter);

    if (iDamage <= 0)
        return HAM_IGNORED;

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
        set_cvar_num("csgo_round_knife_active", 0);
        return;
    }

    if (get_pcvar_num(g_pKnifeRound) && g_iRound == 1)
    {
        g_bKnifeRound = true;
        g_bBlockBuy = true;

        // Shared reward-gate flag: nema nagrada u nozevoj rundi
        set_cvar_num("csgo_round_knife_active", 1);

        set_task(0.3, "TaskSetupKnifeRound");

        client_print(0, print_chat, "[CS:GO] Nozeva runda! Pobednik bira stranu.");
    }
    else
    {
        g_bKnifeRound = false;
        g_bBlockBuy = false;
        set_cvar_num("csgo_round_knife_active", 0);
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
        // Find knife round winner (player with most kills in knife round)
        new bestId = 0, bestKills = 0;
        for (new i = 1; i <= get_maxplayers(); i++)
        {
            if (!is_user_connected(i) || is_user_bot(i))
                continue;

            if (g_iKills[i] > bestKills)
            {
                bestKills = g_iKills[i];
                bestId = i;
            }
        }

        if (bestId > 0)
        {
            g_knifeWinnerId = bestId;
            g_knifeWinnerTeam = cs_get_user_team(bestId);
            
            new szName[32];
            get_user_name(bestId, szName, charsmax(szName));
            
            client_print(0, print_chat, "[CS:GO] Nozeva runda gotova! Pobednik: %s (%s). Bira stranu...", szName, g_knifeWinnerTeam == CS_TEAM_T ? "T" : "CT");
            
            // Show side selection menu to winner
            ShowKnifeWinnerMenu(bestId);
        }
        else
        {
            client_print(0, print_chat, "[CS:GO] Nozeva runda gotova, nema pobednika. Sledi obicna runda.");
        }

        g_bKnifeRound = false;
        g_bBlockBuy = false;
    }

    // Knife runda je zavrsena — nagrade su opet dozvoljene
    set_cvar_num("csgo_round_knife_active", 0);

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

// Knife round winner side selection menu
ShowKnifeWinnerMenu(id)
{
    if (!is_user_connected(id) || !g_bKnifeRound)
        return;

    new menu = menu_create("\wNozeva runda - pobednik bira stranu", "KnifeWinnerMenuHandler");

    menu_additem(menu, "\wOstani na trenutnoj strani", "0");
    menu_additem(menu, "\wPromeni stranu (switch)", "1");

    menu_setprop(menu, MPROP_EXIT, MEXIT_NEVER);
    menu_display(id, menu);
}

public KnifeWinnerMenuHandler(id, menu, item)
{
    if (item == MENU_EXIT)
    {
        // Default to staying if they exit
        item = 0;
    }

    new szData[4], szName[64], iAccess, iCallback;
    menu_item_getinfo(menu, item, iAccess, szData, charsmax(szData), szName, charsmax(szName), iCallback);

    new choice = str_to_num(szData);

    if (choice == 1)
    {
        // Switch sides - ReGameDLL uses swapteams, not mp_switchteams (TF2 only)
        server_cmd("swapteams");
        server_cmd("sv_restart 1");
        
        client_print(0, print_chat, "[CS:GO] Pobednik je izabrao promenu strana. Restart runde...");
    }
    else
    {
        // Stay on same side
        server_cmd("sv_restart 1");
        
        client_print(0, print_chat, "[CS:GO] Pobednik ostaje na istoj strani. Restart runde...");
    }

    return PLUGIN_HANDLED;
}