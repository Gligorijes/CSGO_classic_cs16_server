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
#define VERSION "2.0"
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

new const g_szCtPrimary[][] = { "weapon_m4a1", "weapon_m4a1", "weapon_awp", "weapon_famas" };
new const g_szTPrimary[][] = { "weapon_ak47", "weapon_ak47", "weapon_awp", "weapon_galil" };

new const g_szPrefNames[][] =
{
    "Random (default)",
    "Rifle (AK-47 / M4A1)",
    "AWP",
    "Scout",
    "Famas / Galil",
    "SMG (MP5)"
};

new const g_szPrefCt[][] =
{
    "",
    "weapon_m4a1",
    "weapon_awp",
    "weapon_scout",
    "weapon_famas",
    "weapon_mp5navy"
};

new const g_szPrefT[][] =
{
    "",
    "weapon_ak47",
    "weapon_awp",
    "weapon_scout",
    "weapon_galil",
    "weapon_mp5navy"
};

new g_iPref[MAX_PLAYERS + 1];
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
    g_iPref[id] = 0;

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

    new key[48], val[8];

    GetPrefKey(id, key, charsmax(key));

    if (nvault_get(g_vault, key, val, charsmax(val)))
        g_iPref[id] = clamp(str_to_num(val), 0, sizeof g_szPrefNames - 1);
}

SavePref(id)
{
    if (g_vault == INVALID_HANDLE || is_user_bot(id) || is_user_hltv(id))
        return;

    new key[48], val[8];

    GetPrefKey(id, key, charsmax(key));
    num_to_str(g_iPref[id], val, charsmax(val));
    nvault_set(g_vault, key, val);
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

    new menu = menu_create("\yRetake oruzje \d(primarno)", "PrefMenuHandler");
    new text[96], num[4];

    for (new i = 0; i < sizeof g_szPrefNames; i++)
    {
        formatex(text, charsmax(text), "%s%s", (g_iPref[id] == i) ? "\y> " : "\w", g_szPrefNames[i]);
        num_to_str(i, num, charsmax(num));
        menu_additem(menu, text, num);
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Zatvori");
    menu_display(id, menu);

    return PLUGIN_HANDLED;
}

public PrefMenuHandler(id, menu, item)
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

    new pref = str_to_num(data);

    if (pref < 0 || pref >= sizeof g_szPrefNames)
        pref = 0;

    g_iPref[id] = pref;
    SavePref(id);

    client_print_color(id, print_chat, "^4[CS:GO]^1 Retake oruzje: ^3%s", g_szPrefNames[pref]);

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
            give_item(player, "weapon_glock18");
            give_item(player, "weapon_hegrenade");
            give_item(player, "weapon_flashbang");
            give_item(player, "weapon_smokegrenade");
            tPlayers[tCount++] = player;
        }
        else
        {
            GivePrefPrimary(player, CS_TEAM_CT);
            give_item(player, "weapon_usp");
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
    new pref = g_iPref[player];

    if (pref > 0 && pref < sizeof g_szPrefNames)
    {
        if (team == CS_TEAM_CT)
            give_item(player, g_szPrefCt[pref]);
        else
            give_item(player, g_szPrefT[pref]);

        return;
    }

    // Random default
    if (team == CS_TEAM_CT)
        give_item(player, g_szCtPrimary[random(sizeof g_szCtPrimary)]);
    else
        give_item(player, g_szTPrimary[random(sizeof g_szTPrimary)]);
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
        give_item(planter, "weapon_glock18");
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
