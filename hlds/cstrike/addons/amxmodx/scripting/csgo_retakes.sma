// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================
// CS:GO Retakes Mode v2:
//   - auto-planted C4 na random bombsite-u (T je brani, CT retake)
//   - CS:GO loadout (bez buy menija), armor/defuse/granate
//   - /retake meni za izbor omiljenog primarnog oruzja (pamti se po igracu)
//   - dinamican odnos timova (CT vecina: npr. 4 CT : 2-3 T)
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <cstrike>
#include <fun>
#include <engine>
#include <vector>
#include <hamsandwich>
#include <nvault>
#include <csgomod>

#define PLUGIN "CS:GO Retakes Mode"
#undef VERSION
#define VERSION "3.0"
#define AUTHOR "Gligorije (custom)"

#define MAX_SITES 8
#define TASK_AUTO_PLANT_START 8601
#define TASK_AUTO_PLANT_FINISH 8602
#define TASK_UNFREEZE 8603

new Float:g_zeroVec[3] = { 0.0, 0.0, 0.0 };

new g_pRadius, g_pArmor, g_pDefuser, g_pMoney, g_pStartHp;
new g_pAutoPlant, g_pBalance, g_pPrefEnabled;

new const g_szSiteNames[MAX_SITES][] =
{
    "bombsite A",
    "bombsite B",
    "bombsite C",
    "bombsite D",
    "bombsite E",
    "bombsite F",
    "bombsite G",
    "bombsite H"
};

// CT primarna oruzja (index 0 = Random)
new const g_szCtPrimaryNames[][] =
{
    "Random (M4A1 / AWP / Scout / Famas)",
    "M4A1",
    "AWP",
    "Scout",
    "Famas",
    "MP5 Navy"
};

new const g_szCtPrimaries[][] =
{
    "",
    "weapon_m4a1",
    "weapon_awp",
    "weapon_scout",
    "weapon_famas",
    "weapon_mp5navy"
};

// T primarna oruzja (index 0 = Random)
new const g_szTPrimaryNames[][] =
{
    "Random (AK-47 / AWP / Scout / Galil)",
    "AK-47",
    "AWP",
    "Scout",
    "Galil",
    "MP5 Navy"
};

new const g_szTPrimaries[][] =
{
    "",
    "weapon_ak47",
    "weapon_awp",
    "weapon_scout",
    "weapon_galil",
    "weapon_mp5navy"
};

new const g_szCtRandomPrimaries[][] = { "weapon_m4a1", "weapon_m4a1", "weapon_awp", "weapon_famas" };
new const g_szTRandomPrimaries[][] = { "weapon_ak47", "weapon_ak47", "weapon_awp", "weapon_galil" };

// CT pistolji (index 0 = Random -> USP)
new const g_szCtSecNames[][] =
{
    "Random (USP)",
    "USP",
    "Deagle",
    "Five-SeveN",
    "P228"
};

new const g_szCtSecondaries[][] =
{
    "",
    "weapon_usp",
    "weapon_deagle",
    "weapon_fiveseven",
    "weapon_p228"
};

// T pistolji (index 0 = Random -> Glock-18)
new const g_szTSecNames[][] =
{
    "Random (Glock-18)",
    "Glock-18",
    "Deagle",
    "Dual Elites",
    "P228"
};

new const g_szTSSecondaries[][] =
{
    "",
    "weapon_glock18",
    "weapon_deagle",
    "weapon_elite",
    "weapon_p228"
};

new g_iPrefCtPrim[MAX_PLAYERS + 1];
new g_iPrefTPrim[MAX_PLAYERS + 1];
new g_iPrefCtSec[MAX_PLAYERS + 1];
new g_iPrefTSec[MAX_PLAYERS + 1];
new g_vault;
new g_iAutoPlanter;
new g_iUnfreezePlanter;
new bool:g_bAutoPlanting;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);
    server_print("[CS:GO] %s v%s initialized.", PLUGIN, VERSION);

    g_pRadius = register_cvar("csgo_retakes_radius", "600");
    g_pArmor = register_cvar("csgo_retakes_armor", "1");
    g_pDefuser = register_cvar("csgo_retakes_defuser", "1");
    g_pMoney = register_cvar("csgo_retakes_money", "16000");
    g_pStartHp = register_cvar("csgo_retakes_start_hp", "100");
    g_pAutoPlant = register_cvar("csgo_retakes_autoplant", "1");
    g_pBalance = register_cvar("csgo_retakes_balance", "1");
    g_pPrefEnabled = register_cvar("csgo_retakes_pref", "1");

    g_vault = nvault_open("csgo_retakes_pref");

    register_clcmd("say /retake", "CmdPrefMenu", 0, "- izaberi retake oruzje");
    register_clcmd("say_team /retake", "CmdPrefMenu");
    register_clcmd("say /retakegun", "CmdPrefMenu");
    register_clcmd("say_team /retakegun", "CmdPrefMenu");

    register_logevent("EvRoundStart", 2, "0=World triggered", "1=Round_Start");
}

public plugin_cfg()
{
    remove_task(TASK_AUTO_PLANT_START);
    remove_task(TASK_AUTO_PLANT_FINISH);
    remove_task(TASK_UNFREEZE);
    g_bAutoPlanting = false;
    g_iAutoPlanter = 0;
    g_iUnfreezePlanter = 0;
    set_cvar_num("mp_plant_c4_anywhere", 0);
}

public plugin_end()
{
    if (g_vault != INVALID_HANDLE)
        nvault_close(g_vault);
}

public client_putinserver(id)
{
    g_iPrefCtPrim[id] = 0;
    g_iPrefTPrim[id] = 0;
    g_iPrefCtSec[id] = 0;
    g_iPrefTSec[id] = 0;

    if (is_user_bot(id) || is_user_hltv(id))
        return;

    LoadPref(id);
}

public client_authorized(id)
{
    if (!is_user_bot(id) && !is_user_hltv(id))
        LoadPref(id);
}

GetPrefKey(id, key[], len)
{
    new auth[35];
    get_user_authid(id, auth, charsmax(auth));

    if (!auth[0])
        formatex(key, len, "n_%s", "unknown");
    else
        formatex(key, len, "a_%s", auth);
}

LoadPref(id)
{
    if (g_vault == INVALID_HANDLE)
        return;

    new key[48], val[64];

    GetPrefKey(id, key, charsmax(key));

    if (!nvault_get(g_vault, key, val, charsmax(val)))
        return;

    // Novi format: "v3 <ct_prim> <t_prim> <ct_sec> <t_sec>"
    if (val[0] == 'v' && val[1] == '3')
    {
        new p[5][8];
        parse(val, p[0], charsmax(p[]), p[1], charsmax(p[]), p[2], charsmax(p[]), p[3], charsmax(p[]), p[4], charsmax(p[]));

        g_iPrefCtPrim[id] = clamp(str_to_num(p[1]), 0, sizeof g_szCtPrimaryNames - 1);
        g_iPrefTPrim[id] = clamp(str_to_num(p[2]), 0, sizeof g_szTPrimaryNames - 1);
        g_iPrefCtSec[id] = clamp(str_to_num(p[3]), 0, sizeof g_szCtSecNames - 1);
        g_iPrefTSec[id] = clamp(str_to_num(p[4]), 0, sizeof g_szTSecNames - 1);
        return;
    }

    // Migracija starog formata (jedan broj 0-5 = primarno za oba tima)
    new oldPref = clamp(str_to_num(val), 0, sizeof g_szCtPrimaryNames - 1);

    if (oldPref >= 1)
    {
        g_iPrefCtPrim[id] = oldPref;
        g_iPrefTPrim[id] = clamp(oldPref, 0, sizeof g_szTPrimaryNames - 1);
    }
}

SavePref(id)
{
    if (g_vault == INVALID_HANDLE || is_user_bot(id) || is_user_hltv(id))
        return;

    new key[48], val[64];

    GetPrefKey(id, key, charsmax(key));
    formatex(val, charsmax(val), "v3 %d %d %d %d",
        g_iPrefCtPrim[id], g_iPrefTPrim[id], g_iPrefCtSec[id], g_iPrefTSec[id]);
    nvault_set(g_vault, key, val);
}

GetPrefLabel(id, listType, output[], len)
{
    switch (listType)
    {
        case 0:
        {
            new idx = g_iPrefCtPrim[id];
            copy(output, len, (idx > 0 && idx < sizeof g_szCtPrimaryNames) ? g_szCtPrimaryNames[idx] : "Random");
            return;
        }
        case 1:
        {
            new idx = g_iPrefTPrim[id];
            copy(output, len, (idx > 0 && idx < sizeof g_szTPrimaryNames) ? g_szTPrimaryNames[idx] : "Random");
            return;
        }
        case 2:
        {
            new idx = g_iPrefCtSec[id];
            copy(output, len, (idx > 0 && idx < sizeof g_szCtSecNames) ? g_szCtSecNames[idx] : "Random (USP)");
            return;
        }
    }

    new idx = g_iPrefTSec[id];
    copy(output, len, (idx > 0 && idx < sizeof g_szTSecNames) ? g_szTSecNames[idx] : "Random (Glock-18)");
}

PrintPrefSummary(id)
{
    new ctP[32], tP[32], ctS[32], tS[32];

    GetPrefLabel(id, 0, ctP, charsmax(ctP));
    GetPrefLabel(id, 1, tP, charsmax(tP));
    GetPrefLabel(id, 2, ctS, charsmax(ctS));
    GetPrefLabel(id, 3, tS, charsmax(tS));

    client_print_color(id, print_chat, "^4[CS:GO]^1 Retake loadout - ^3CT^1: %s + %s | ^3T^1: %s + %s", ctP, ctS, tP, tS);
}

public CmdPrefMenu(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_HANDLED;

    if (!get_pcvar_num(g_pPrefEnabled))
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Izbor retake oruzja je iskljucen.");
        return PLUGIN_HANDLED;
    }

    new args[64], cmd[24], arg1[24];
    read_args(args, charsmax(args));
    remove_quotes(args);
    trim(args);
    parse(args, cmd, charsmax(cmd), arg1, charsmax(arg1));
    trim(arg1);

    if (!arg1[0] || equal(arg1, "/retake") || equal(arg1, "/retakegun"))
    {
        ShowPrefMain(id);
        return PLUGIN_HANDLED;
    }

    QuickSetPref(id, arg1);
    return PLUGIN_HANDLED;
}

QuickSetPref(id, const arg[])
{
    new bool:changed = true;

    if (equali(arg, "random") || equali(arg, "reset") || equali(arg, "sve"))
    {
        g_iPrefCtPrim[id] = 0;
        g_iPrefTPrim[id] = 0;
        g_iPrefCtSec[id] = 0;
        g_iPrefTSec[id] = 0;
    }
    else if (equali(arg, "m4") || equali(arg, "m4a1"))
        g_iPrefCtPrim[id] = 1;
    else if (equali(arg, "ak") || equali(arg, "ak47"))
        g_iPrefTPrim[id] = 1;
    else if (equali(arg, "awp"))
    {
        g_iPrefCtPrim[id] = 2;
        g_iPrefTPrim[id] = 2;
    }
    else if (equali(arg, "scout"))
    {
        g_iPrefCtPrim[id] = 3;
        g_iPrefTPrim[id] = 3;
    }
    else if (equali(arg, "famas"))
        g_iPrefCtPrim[id] = 4;
    else if (equali(arg, "galil"))
        g_iPrefTPrim[id] = 4;
    else if (equali(arg, "mp5") || equali(arg, "smg"))
    {
        g_iPrefCtPrim[id] = 5;
        g_iPrefTPrim[id] = 5;
    }
    else if (equali(arg, "usp"))
        g_iPrefCtSec[id] = 1;
    else if (equali(arg, "glock") || equali(arg, "glock18"))
        g_iPrefTSec[id] = 1;
    else if (equali(arg, "deagle"))
    {
        g_iPrefCtSec[id] = 2;
        g_iPrefTSec[id] = 2;
    }
    else if (equali(arg, "fiveseven") || equali(arg, "fn57"))
        g_iPrefCtSec[id] = 3;
    else if (equali(arg, "elite") || equali(arg, "dual"))
        g_iPrefTSec[id] = 3;
    else if (equali(arg, "p228"))
    {
        g_iPrefCtSec[id] = 4;
        g_iPrefTSec[id] = 4;
    }
    else
        changed = false;

    if (!changed)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Nepoznato oruzje. Primeri: ^3/retake awp^1, ^3/retake m4^1, ^3/retake ak^1, ^3/retake deagle^1, ^3/retake random^1");
        return;
    }

    SavePref(id);
    PrintPrefSummary(id);
}

ShowPrefMain(id)
{
    new menu = menu_create("\yRetake loadout \d(CT / T)", "PrefMainHandler");
    new text[128], label[40];

    GetPrefLabel(id, 0, label, charsmax(label));
    formatex(text, charsmax(text), "\wCT primarno: \y%s", label);
    menu_additem(menu, text, "0");
    GetPrefLabel(id, 1, label, charsmax(label));
    formatex(text, charsmax(text), "\wT primarno: \y%s", label);
    menu_additem(menu, text, "1");
    GetPrefLabel(id, 2, label, charsmax(label));
    formatex(text, charsmax(text), "\wCT pistolj: \y%s", label);
    menu_additem(menu, text, "2");
    GetPrefLabel(id, 3, label, charsmax(label));
    formatex(text, charsmax(text), "\wT pistolj: \y%s", label);
    menu_additem(menu, text, "3");
    menu_additem(menu, "\wReset na Random \d(sve)", "4");
    menu_addtext(menu, "\dBrzi unos: /retake awp | m4 | ak | deagle", 0);

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Zatvori");
    menu_display(id, menu);
}

public PrefMainHandler(id, menu, item)
{
    if (!is_user_connected(id))
    {
        menu_destroy(menu);
        return PLUGIN_HANDLED;
    }

    if (item == MENU_EXIT)
    {
        menu_destroy(menu);
        return PLUGIN_HANDLED;
    }

    new data[8], name[64], access, callback;
    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    new choice = str_to_num(data);

    if (choice == 4)
    {
        g_iPrefCtPrim[id] = 0;
        g_iPrefTPrim[id] = 0;
        g_iPrefCtSec[id] = 0;
        g_iPrefTSec[id] = 0;
        SavePref(id);
        PrintPrefSummary(id);
        ShowPrefMain(id);
        return PLUGIN_HANDLED;
    }

    ShowPrefList(id, choice);
    return PLUGIN_HANDLED;
}

ShowPrefList(id, listType)
{
    new title[64], text[128], data[12];

    switch (listType)
    {
        case 0: copy(title, charsmax(title), "\yRetake \w- \yCT primarno oruzje");
        case 1: copy(title, charsmax(title), "\yRetake \w- \yT primarno oruzje");
        case 2: copy(title, charsmax(title), "\yRetake \w- \yCT pistolj");
        default: copy(title, charsmax(title), "\yRetake \w- \yT pistolj");
    }

    new menu = menu_create(title, "PrefListHandler");
    new count, current;

    switch (listType)
    {
        case 0: { count = sizeof g_szCtPrimaryNames; current = g_iPrefCtPrim[id]; }
        case 1: { count = sizeof g_szTPrimaryNames; current = g_iPrefTPrim[id]; }
        case 2: { count = sizeof g_szCtSecNames; current = g_iPrefCtSec[id]; }
        default: { count = sizeof g_szTSecNames; current = g_iPrefTSec[id]; }
    }

    for (new i = 0; i < count; i++)
    {
        switch (listType)
        {
            case 0: formatex(text, charsmax(text), "%s%s", (current == i) ? "\y> " : "\w", g_szCtPrimaryNames[i]);
            case 1: formatex(text, charsmax(text), "%s%s", (current == i) ? "\y> " : "\w", g_szTPrimaryNames[i]);
            case 2: formatex(text, charsmax(text), "%s%s", (current == i) ? "\y> " : "\w", g_szCtSecNames[i]);
            default: formatex(text, charsmax(text), "%s%s", (current == i) ? "\y> " : "\w", g_szTSecNames[i]);
        }

        formatex(data, charsmax(data), "%d:%d", listType, i);
        menu_additem(menu, text, data);
    }

    menu_additem(menu, "\w< Nazad", "back");
    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Zatvori");
    menu_display(id, menu);
}

public PrefListHandler(id, menu, item)
{
    if (!is_user_connected(id))
    {
        menu_destroy(menu);
        return PLUGIN_HANDLED;
    }

    if (item == MENU_EXIT)
    {
        menu_destroy(menu);
        return PLUGIN_HANDLED;
    }

    new data[12], name[64], access, callback;
    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    if (equal(data, "back"))
    {
        ShowPrefMain(id);
        return PLUGIN_HANDLED;
    }

    new typeStr[4], idxStr[4];
    strtok(data, typeStr, charsmax(typeStr), idxStr, charsmax(idxStr), ':', 1);

    new listType = str_to_num(typeStr);
    new idx = clamp(str_to_num(idxStr), 0, 5);

    switch (listType)
    {
        case 0: g_iPrefCtPrim[id] = clamp(idx, 0, sizeof g_szCtPrimaryNames - 1);
        case 1: g_iPrefTPrim[id] = clamp(idx, 0, sizeof g_szTPrimaryNames - 1);
        case 2: g_iPrefCtSec[id] = clamp(idx, 0, sizeof g_szCtSecNames - 1);
        default: g_iPrefTSec[id] = clamp(idx, 0, sizeof g_szTSecNames - 1);
    }

    SavePref(id);
    PrintPrefSummary(id);
    ShowPrefMain(id);

    return PLUGIN_HANDLED;
}

public EvRoundStart()
{
    if (get_cvar_num("csgo_mode") != 2)
        return;

    if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
        return;

    remove_task(TASK_AUTO_PLANT_START);
    remove_task(TASK_AUTO_PLANT_FINISH);
    remove_task(TASK_UNFREEZE);
    g_bAutoPlanting = false;
    g_iAutoPlanter = 0;

    // cekamo respawn igraca pa tek onda rasporedjujemo postave
    set_task(0.4, "TaskSetupRetakes");
}

public TaskSetupRetakes()
{
    if (get_cvar_num("csgo_mode") != 2 || get_cvar_num("csgo_match_warmup_active"))
        return;

    new Float:sites[MAX_SITES][3];
    new count = 0;
    new ent = -1;

    while ((ent = find_ent_by_class(ent, "func_bomb_target")) && count < MAX_SITES)
    {
        new Float:org[3], Float:mn[3], Float:mx[3];
        pev(ent, pev_origin, org);
        pev(ent, pev_absmin, mn);
        pev(ent, pev_absmax, mx);

        if (mx[0] > mn[0] && mx[1] > mn[1] && mx[2] > mn[2])
        {
            sites[count][0] = (mn[0] + mx[0]) * 0.5;
            sites[count][1] = (mn[1] + mx[1]) * 0.5;
            sites[count][2] = (mn[2] + mx[2]) * 0.5;
        }
        else
        {
            sites[count] = org;
        }

        count++;
    }

    if (!count)
        return;

    new idx = random(count);
    new Float:site[3];
    site = sites[idx];

    new Float:radius = get_pcvar_float(g_pRadius);
    new iMoney = get_pcvar_num(g_pMoney);
    new iHp = get_pcvar_num(g_pStartHp);
    new bool:bArmor = bool:get_pcvar_num(g_pArmor);
    new bool:bDefuser = bool:get_pcvar_num(g_pDefuser);

    // Dinamican odnos timova (CT vecina) - samo ako je dovoljno igraca
    if (get_pcvar_num(g_pBalance))
        BalanceRetakeTeams();

    // Nadji originalnog engine bomber-a (vec ima C4 i m_bHasC4 = true)
    new bool:useAuto = (get_pcvar_num(g_pAutoPlant) != 0);
    new bomber = 0;

    if (useAuto)
    {
        for (new i = 1; i <= get_maxplayers(); i++)
        {
            if (is_user_alive(i) && cs_get_user_team(i) == CS_TEAM_T && user_has_weapon(i, CSW_C4))
            {
                bomber = i;
                break;
            }
        }
    }

    new players[32], num, player;
    new tPlayers[32], tCount = 0;

    get_players(players, num, "a");

    for (new i = 0; i < num; i++)
    {
        player = players[i];

        if (!is_user_alive(player))
            continue;

        new CsTeams:iTeam = cs_get_user_team(player);

        if (iTeam != CS_TEAM_T && iTeam != CS_TEAM_CT)
            continue;

        new Float:angle = random_float(0.0, 360.0);
        new Float:dist = random_float(280.0, radius);
        new Float:origin[3];
        new Float:traceEnd[3];
        new Float:ground[3];
        new Float:angles[3];

        origin[0] = site[0] + floatsin(angle, degrees) * dist;
        origin[1] = site[1] + floatcos(angle, degrees) * dist;
        origin[2] = site[2] + 64.0;

        traceEnd[0] = origin[0];
        traceEnd[1] = origin[1];
        traceEnd[2] = site[2] - 800.0;

        trace_line(0, origin, traceEnd, ground);

        if (ground[2] > site[2] - 800.0)
            origin[2] = ground[2] + 36.0;

        set_pev(player, pev_origin, origin);
        set_pev(player, pev_velocity, g_zeroVec);

        angles[0] = 0.0;
        angles[1] = get_angle_to_point(player, site);
        angles[2] = 0.0;

        set_pev(player, pev_angles, angles);
        set_pev(player, pev_v_angle, angles);
        set_pev(player, pev_fixangle, 1);

        set_pev(player, pev_health, float(iHp));

        // Originalni bomber zadrzava C4 do auto-planta (m_bHasC4 signal)
        if (useAuto && bomber && player == bomber)
        {
            if (bArmor)
                give_item(player, "item_assaultsuit");

            cs_set_user_money(player, iMoney, 1);
            tPlayers[tCount++] = player;
            continue;
        }

        // CS:GO retakes loadout (bez buy menija)
        strip_user_weapons(player);

        if (!user_has_weapon(player, CSW_KNIFE))
            give_item(player, "weapon_knife");

        if (iTeam == CS_TEAM_T)
        {
            GivePrefPrimary(player, CS_TEAM_T);
            GivePrefSecondary(player, CS_TEAM_T);
            give_item(player, "weapon_hegrenade");
            give_item(player, "weapon_flashbang");
            give_item(player, "weapon_smokegrenade");
            tPlayers[tCount++] = player;
        }
        else
        {
            GivePrefPrimary(player, CS_TEAM_CT);
            GivePrefSecondary(player, CS_TEAM_CT);
            give_item(player, "weapon_hegrenade");
            give_item(player, "weapon_flashbang");
            give_item(player, "weapon_smokegrenade");
        }

        if (bArmor)
            give_item(player, "item_assaultsuit");

        if (iTeam == CS_TEAM_CT && bDefuser)
            give_item(player, "item_thighpack");

        cs_set_user_money(player, iMoney, 1);
    }

    new szMap[32];
    get_mapname(szMap, charsmax(szMap));

    if (idx < sizeof(g_szSiteNames))
        client_print_color(0, print_chat, "^4[CS:GO]^1 Retake na ^3%s^1 (%s). CT napadaju, T brane!", g_szSiteNames[idx], szMap);
    else
        client_print_color(0, print_chat, "^4[CS:GO]^1 Retake je zapoceo (%s). Srecno!", szMap);


    // Auto-plant bombe (umesto da T nosi i plantuje)
    if (useAuto && bomber && is_user_alive(bomber))
    {
        new planter = bomber;

        // Postavi plantera na centar bombsite-a (na zemlju)
        new Float:origin[3], Float:traceEnd[3], Float:ground[3];
        origin[0] = site[0];
        origin[1] = site[1];
        origin[2] = site[2] + 64.0;
        traceEnd[0] = origin[0];
        traceEnd[1] = origin[1];
        traceEnd[2] = site[2] - 800.0;
        trace_line(0, origin, traceEnd, ground);

        if (ground[2] > site[2] - 800.0)
            origin[2] = ground[2] + 36.0;

        set_pev(planter, pev_origin, origin);
        set_pev(planter, pev_velocity, g_zeroVec);
        engfunc(EngFunc_SetOrigin, planter, origin);

        // Privremeno dozvoli plant van bombsite-a (ReGameDLL SALI SIGNAL_BOMB)
        set_cvar_num("mp_plant_c4_anywhere", 1);

        // Zamrzni sve osim plantera dok se bomba ne postavi (planter mora
        // ostati budan 0.25s da bi engine azurirao SIGNAL_BOMB za bombsite)
        FreezePlayers(true, planter);

        g_iAutoPlanter = planter;
        g_bAutoPlanting = true;

        remove_task(TASK_AUTO_PLANT_START);
        set_task(0.25, "TaskAutoPlantStart", TASK_AUTO_PLANT_START);
    }
    else if (!useAuto && tCount > 0)
    {
        // Fallback bez auto-planta: C4 slucajnom T (kao stari retake)
        new planter = tPlayers[random(tCount)];
        give_item(planter, "weapon_c4");
    }
}

GivePrefPrimary(player, CsTeams:team)
{
    if (team == CS_TEAM_CT)
    {
        new pref = g_iPrefCtPrim[player];

        if (pref > 0 && pref < sizeof g_szCtPrimaries)
            give_item(player, g_szCtPrimaries[pref]);
        else
            give_item(player, g_szCtRandomPrimaries[random(sizeof g_szCtRandomPrimaries)]);
    }
    else
    {
        new pref = g_iPrefTPrim[player];

        if (pref > 0 && pref < sizeof g_szTPrimaries)
            give_item(player, g_szTPrimaries[pref]);
        else
            give_item(player, g_szTRandomPrimaries[random(sizeof g_szTRandomPrimaries)]);
    }
}

GivePrefSecondary(player, CsTeams:team)
{
    if (team == CS_TEAM_CT)
    {
        new pref = g_iPrefCtSec[player];

        if (pref > 0 && pref < sizeof g_szCtSecondaries)
            give_item(player, g_szCtSecondaries[pref]);
        else
            give_item(player, "weapon_usp");
    }
    else
    {
        new pref = g_iPrefTSec[player];

        if (pref > 0 && pref < sizeof g_szTSSecondaries)
            give_item(player, g_szTSSecondaries[pref]);
        else
            give_item(player, "weapon_glock18");
    }
}

BalanceRetakeTeams()
{
    new tList[MAX_PLAYERS], tCount = 0;
    new ctList[MAX_PLAYERS], ctCount = 0;
    new players[32], num;

    get_players(players, num, "a");

    for (new i = 0; i < num; i++)
    {
        new p = players[i];

        if (!is_user_alive(p))
            continue;

        new CsTeams:team = cs_get_user_team(p);

        if (team == CS_TEAM_T)
            tList[tCount++] = p;
        else if (team == CS_TEAM_CT)
            ctList[ctCount++] = p;
    }

    new total = tCount + ctCount;

    if (total < 3)
        return;

    new targetT = total / 3;

    if (targetT < 1) targetT = 1;
    if (targetT > 3) targetT = 3;

    // Ako nema dovoljno CT igraca za ciljni odnos, smanji targetT
    while (targetT > 0 && total - targetT < 1)
        targetT--;

    while (tCount > targetT)
    {
        new p = tList[--tCount];

        // Ne pomeraj teroristu koji nosi bombu (m_bHasC4 bi se izgubio)
        if (user_has_weapon(p, CSW_C4))
        {
            tList[tCount++] = p;
            // probaj drugog T umesto njega
            new swapped = 0;
            for (new k = 0; k < tCount - 1; k++)
            {
                if (!user_has_weapon(tList[k], CSW_C4))
                {
                    p = tList[k];
                    tList[k] = tList[tCount - 1];
                    tCount--;
                    swapped = 1;
                    break;
                }
            }
            if (!swapped)
                break;
        }

        cs_set_user_team(p, CS_TEAM_CT, CS_DONTCHANGE);
        ExecuteHamB(Ham_CS_RoundRespawn, p);
        ctList[ctCount++] = p;
    }

    while (tCount < targetT && ctCount > 1)
    {
        new p = ctList[--ctCount];
        cs_set_user_team(p, CS_TEAM_T, CS_DONTCHANGE);
        ExecuteHamB(Ham_CS_RoundRespawn, p);
        tList[tCount++] = p;
    }
}

FreezePlayers(bool:freeze, skipId = 0)
{
    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || !is_user_alive(i) || i == skipId)
            continue;

        new CsTeams:team = cs_get_user_team(i);

        if (team != CS_TEAM_T && team != CS_TEAM_CT)
            continue;

        new flags = entity_get_int(i, EV_INT_flags);

        if (freeze)
            flags |= FL_FROZEN;
        else
            flags &= ~FL_FROZEN;

        entity_set_int(i, EV_INT_flags, flags);
    }
}

FindPlanterC4(planter)
{
    return find_ent_by_owner(-1, "weapon_c4", planter);
}

public TaskAutoPlantStart()
{
    if (!g_bAutoPlanting)
        return;

    new planter = g_iAutoPlanter;

    if (!planter || !is_user_connected(planter) || !is_user_alive(planter))
    {
        AbortAutoPlant();
        return;
    }

    new c4 = FindPlanterC4(planter);

    if (!pev_valid(c4))
    {
        AbortAutoPlant();
        return;
    }

    // Zapocni arming (C4::PrimaryAttack)
    ExecuteHamB(Ham_Weapon_PrimaryAttack, c4);

    // Sada zamrzni i plantera dok traje arming (3s)
    FreezePlayers(true);

    remove_task(TASK_AUTO_PLANT_FINISH);
    set_task(3.2, "TaskAutoPlantFinish", TASK_AUTO_PLANT_FINISH);
}

public TaskAutoPlantFinish()
{
    if (!g_bAutoPlanting)
        return;

    new planter = g_iAutoPlanter;

    if (planter && is_user_connected(planter) && is_user_alive(planter))
    {
        new c4 = FindPlanterC4(planter);

        if (pev_valid(c4))
        {
            // Dovrsi plant (m_fArmedTime je istekao -> ShootSatchelCharge)
            ExecuteHamB(Ham_Weapon_PrimaryAttack, c4);
        }
    }

    g_bAutoPlanting = false;
    g_iUnfreezePlanter = g_iAutoPlanter;
    g_iAutoPlanter = 0;
    set_cvar_num("mp_plant_c4_anywhere", 0);

    remove_task(TASK_UNFREEZE);
    set_task(0.15, "TaskUnfreezeRetakes", TASK_UNFREEZE);
}

AbortAutoPlant()
{
    g_bAutoPlanting = false;
    g_iAutoPlanter = 0;
    set_cvar_num("mp_plant_c4_anywhere", 0);
    FreezePlayers(false);
}

public TaskUnfreezeRetakes()
{
    FreezePlayers(false);

    // Posle plant-a daj planteru normalan retake loadout (C4 je retired)
    new planter = g_iUnfreezePlanter;
    g_iUnfreezePlanter = 0;

    if (planter && is_user_connected(planter) && is_user_alive(planter))
    {
        strip_user_weapons(planter);

        if (!user_has_weapon(planter, CSW_KNIFE))
            give_item(planter, "weapon_knife");

        GivePrefPrimary(planter, CS_TEAM_T);
        GivePrefSecondary(planter, CS_TEAM_T);
        give_item(planter, "weapon_hegrenade");
        give_item(planter, "weapon_flashbang");
        give_item(planter, "weapon_smokegrenade");

        if (get_pcvar_num(g_pArmor))
            give_item(planter, "item_assaultsuit");
    }

    client_print_color(0, print_chat, "^4[CS:GO]^1 Bomba je postavljena! ^3CT retake^1, ^3T defend^1!");
}

Float:get_angle_to_point(id, const Float:target[3])
{
    new Float:origin[3], Float:dir[3], Float:angles[3];
    pev(id, pev_origin, origin);

    dir[0] = target[0] - origin[0];
    dir[1] = target[1] - origin[1];
    dir[2] = target[2] - origin[2];

    vector_to_angle(dir, angles);

    if (angles[1] < 0.0)
        angles[1] += 360.0;

    return angles[1];
}
