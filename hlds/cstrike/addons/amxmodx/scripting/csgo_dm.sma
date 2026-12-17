// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <cstrike>
#include <engine>
#include <fun>
#include <hamsandwich>

#define PLUGIN "CS:GO DeathMatch Mode"
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

#define MAX_POINTS 96
#define TASK_LOADOUT_CHANGE 1000

// Kes spawn tacaka po mapi (bez ponovnog find_ent scan-a na svaki respawn)
new Float:g_spawnPoints[MAX_POINTS][3];
new g_spawnCount;

new const g_szPrimaries[][] =
{
    "weapon_ak47",
    "weapon_m4a1",
    "weapon_awp",
    "weapon_famas",
    "weapon_galil",
    "weapon_mp5navy",
    "weapon_sg552",
    "weapon_aug",
    "weapon_scout"
};

new const g_szPrimaryNames[][] =
{
    "AK-47",
    "M4A1",
    "AWP",
    "FAMAS",
    "Galil",
    "MP5 Navy",
    "SG 552",
    "Aug",
    "Scout"
};

new const g_szSecondaries[][] =
{
    "weapon_deagle",
    "weapon_usp",
    "weapon_glock18",
    "weapon_fiveseven",
    "weapon_p228",
    "weapon_elite"
};

new const g_szSecondaryNames[][] =
{
    "Deagle",
    "USP",
    "Glock",
    "Five-SeveN",
    "P228",
    "Elite"
};

new g_pRespawn, g_pArmor, g_pProtect, g_pGrenades;
new g_iMenuPrimary, g_iMenuSecondary;
new g_iPrimary[33], g_iSecondary[33];
new bool:g_bMenuShown[33];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);
    server_print("[CS:GO] %s v%s initialized.", PLUGIN, VERSION);

    g_pRespawn = register_cvar("csgo_dm_respawn_time", "0.5");
    g_pArmor = register_cvar("csgo_dm_armor", "1");
    g_pProtect = register_cvar("csgo_dm_spawn_protect", "1");
    g_pGrenades = register_cvar("csgo_dm_grenades", "1");

    register_clcmd("say /dm", "CmdOpenLoadout");
    register_clcmd("say_team /dm", "CmdOpenLoadout");

    g_iMenuPrimary = menu_create("\yDeathMatch \w- \yPrimarno oruzje^n\dIzaberi oruzje:", "MenuPrimaryHandler");
    g_iMenuSecondary = menu_create("\yDeathMatch \w- \yPistolj^n\dIzaberi sekundarno oruzje:", "MenuSecondaryHandler");

    new szBuffer[128], szNumber[12];
    for (new i = 0; i < sizeof(g_szPrimaries); i++)
    {
        formatex(szBuffer, charsmax(szBuffer), "\w%s", g_szPrimaryNames[i]);
        formatex(szNumber, charsmax(szNumber), "%d", i);
        menu_additem(g_iMenuPrimary, szBuffer, szNumber);
    }

    for (new i = 0; i < sizeof(g_szSecondaries); i++)
    {
        formatex(szBuffer, charsmax(szBuffer), "\w%s", g_szSecondaryNames[i]);
        formatex(szNumber, charsmax(szNumber), "%d", i);
        menu_additem(g_iMenuSecondary, szBuffer, szNumber);
    }

    menu_setprop(g_iMenuPrimary, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(g_iMenuSecondary, MPROP_EXIT, MEXIT_ALL);

    RegisterHam(Ham_Spawn, "player", "FwdPlayerSpawn", 1);
    RegisterHam(Ham_Killed, "player", "FwdPlayerKilled", 0);
}

public plugin_precache()
{
    for (new i = 1; i < 33; i++)
    {
        g_iPrimary[i] = -1;
        g_iSecondary[i] = -1;
    }
}

public plugin_cfg()
{
    // Kes spawn tacaka se puni lazily, invalidacija pri svakoj mapi
    g_spawnCount = 0;
}

public CmdOpenLoadout(id)
{
    if (!is_user_connected(id))
        return PLUGIN_HANDLED;

    if (get_cvar_num("csgo_mode") != 1)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 DeathMatch rezim nije aktivan.");
        return PLUGIN_HANDLED;
    }

    menu_display(id, g_iMenuPrimary);
    return PLUGIN_HANDLED;
}

public client_putinserver(id)
{
    // Custom (Gl): novi igrac u istom slotu ne nasledjuje stari loadout/meni.
    g_bMenuShown[id] = false;
    g_iPrimary[id] = -1;
    g_iSecondary[id] = -1;

    remove_task(id);
    remove_task(id + TASK_LOADOUT_CHANGE);
}

public client_disconnected(id)
{
    remove_task(id);
    remove_task(id + TASK_LOADOUT_CHANGE);
}

public plugin_natives()
{
    register_native("csgo_dm_open_loadout", "_csgo_dm_open_loadout", 1);
}

public _csgo_dm_open_loadout(plugin, params)
{
    new id = get_param(1);
    if (is_user_connected(id))
        CmdOpenLoadout(id);
    return 1;
}

public MenuPrimaryHandler(id, menu, item)
{
    // Custom (Gl): meni je STATIČKI (g_iMenuPrimary) — menu_destroy ga je
    // uništavao pa je sledeći menu_display padao sa runtime error 10
    // (16 botova u DM modu = svaki respawn otvara meni).
    if (item == MENU_EXIT)
    {
        return PLUGIN_HANDLED;
    }

    new szData[12], szName[64], iAccess, iCallback;
    menu_item_getinfo(menu, item, iAccess, szData, charsmax(szData), szName, charsmax(szName), iCallback);

    g_iPrimary[id] = str_to_num(szData);

    // Primeni novi izbor tek pri sledećem respawnu
    if (is_user_alive(id))
    {
        remove_task(id + TASK_LOADOUT_CHANGE);
        set_task(0.1, "TaskApplyLoadout", id + TASK_LOADOUT_CHANGE);
    }

    menu_display(id, g_iMenuSecondary);
    return PLUGIN_HANDLED;
}

public MenuSecondaryHandler(id, menu, item)
{
    // Custom (Gl): statički meni — bez menu_destroy (vidi gore).
    if (item == MENU_EXIT)
    {
        return PLUGIN_HANDLED;
    }

    new szData[12], szName[64], iAccess, iCallback;
    menu_item_getinfo(menu, item, iAccess, szData, charsmax(szData), szName, charsmax(szName), iCallback);

    g_iSecondary[id] = str_to_num(szData);

    // Primeni novi izbor tek pri sledećem respawnu
    if (is_user_alive(id))
    {
        remove_task(id + TASK_LOADOUT_CHANGE);
        set_task(0.1, "TaskApplyLoadout", id + TASK_LOADOUT_CHANGE);
    }

    client_print_color(id, print_chat, "^4[CS:GO]^1 Oruzje izabrano - vazi od sledeceg respawna.");
    return PLUGIN_HANDLED;
}

public TaskApplyLoadout(id)
{
    id -= TASK_LOADOUT_CHANGE;
    if (is_user_alive(id))
        GiveLoadout(id);
}

public FwdPlayerSpawn(id)
{
    if (get_cvar_num("csgo_mode") != 1)
        return HAM_IGNORED;

    if (!is_user_alive(id))
        return HAM_IGNORED;

    // preskacemo spectate/unassigned
    new CsTeams:iTeam = cs_get_user_team(id);

    if (iTeam == CS_TEAM_SPECTATOR || iTeam == CS_TEAM_UNASSIGNED)
        return HAM_IGNORED;

    // biram spawn najdalje od neprijatelja (kesirano po mapi) - provera slobodnog mesta u GetBestSpawn
    new Float:fOrigin[3];
    if (GetBestSpawn(id, fOrigin))
    {
        set_pev(id, pev_origin, fOrigin);
    }

    GiveLoadout(id);

    if (get_pcvar_num(g_pProtect))
    {
        set_pev(id, pev_takedamage, DAMAGE_NO);
        set_task(1.5, "TaskUnprotect", id);
    }

    if (!g_bMenuShown[id] && get_cvar_num("csgo_mode") == 1)
    {
        g_bMenuShown[id] = true;
        set_task(1.0, "TaskShowMenu", id);
    }

    return HAM_IGNORED;
}

public TaskShowMenu(id)
{
    if (is_user_connected(id))
        CmdOpenLoadout(id);
}

public TaskUnprotect(id)
{
    if (is_user_alive(id))
        set_pev(id, pev_takedamage, DAMAGE_AIM);
}

public FwdPlayerKilled(id, attacker, shouldgib)
{
    if (get_cvar_num("csgo_mode") != 1)
        return HAM_IGNORED;

    if (!is_user_connected(id))
        return HAM_IGNORED;

    if (cs_get_user_team(id) == CS_TEAM_SPECTATOR)
        return HAM_IGNORED;

    remove_task(id);
    set_task(get_pcvar_float(g_pRespawn), "TaskRespawn", id);
    return HAM_IGNORED;
}

public TaskRespawn(id)
{
    if (!is_user_connected(id))
        return;

    if (cs_get_user_team(id) == CS_TEAM_SPECTATOR
        || cs_get_user_team(id) == CS_TEAM_UNASSIGNED
        || is_user_alive(id))
        return;

    ExecuteHamB(Ham_CS_RoundRespawn, id);
    set_task(0.1, "TaskPostSpawn", id);
}

public TaskPostSpawn(id)
{
    if (!is_user_alive(id))
        return;

    GiveLoadout(id);
}

GiveLoadout(id)
{
    strip_user_weapons(id);

    if (!user_has_weapon(id, CSW_KNIFE))
        give_item(id, "weapon_knife");

    new CsTeams:iTeam = cs_get_user_team(id);

    if (g_iPrimary[id] >= 0 && g_iPrimary[id] < sizeof(g_szPrimaries))
        give_item(id, g_szPrimaries[g_iPrimary[id]]);
    else
        give_item(id, iTeam == CS_TEAM_CT ? "weapon_m4a1" : "weapon_ak47");

    if (g_iSecondary[id] >= 0 && g_iSecondary[id] < sizeof(g_szSecondaries))
        give_item(id, g_szSecondaries[g_iSecondary[id]]);
    else
        give_item(id, iTeam == CS_TEAM_CT ? "weapon_usp" : "weapon_glock18");

    if (get_pcvar_num(g_pGrenades))
    {
        give_item(id, "weapon_hegrenade");
        give_item(id, "weapon_flashbang");
        give_item(id, "weapon_smokegrenade");

        // Custom (Gl): weapon_molotov NIJE stock CS item — give_item je padao
        // sa runtime error 10 (135x u 3 min 8v8!) i prekidао ovu funkciju pa
        // igrači NISU dobijali armor. Molotov se kupuje preko csgo_molotov
        // plugina (say /molotov), ne iz DM loadouta.
        // give_item(id, "weapon_molotov");
    }

    if (get_pcvar_num(g_pArmor))
        give_item(id, "item_assaultsuit");
}

stock bool:IsHullVacant(const Float:origin[3], id)
{
    engfunc(EngFunc_TraceHull, origin, origin, DONT_IGNORE_MONSTERS, HULL_HUMAN, id, 0);
    return !get_tr2(0, TR_StartSolid) && !get_tr2(0, TR_AllSolid)
        && get_tr2(0, TR_InOpen);
}

bool:GetBestSpawn(self, Float:outOrigin[3])
{
    if (!g_spawnCount)
        CacheSpawnPoints();

    if (!g_spawnCount)
        return false;

    new bestIndex = -1;
    new Float:bestDist = -1.0;

    for (new i = 0; i < g_spawnCount; i++)
    {
        // Proveri da li je mesto slobodno
        if (!IsHullVacant(g_spawnPoints[i], self))
            continue;

        new Float:dist = NearestEnemyDistance(self, g_spawnPoints[i]);

        if (dist > bestDist + 0.1)
        {
            bestDist = dist;
            bestIndex = i;
        }
        else if (floatabs(dist - bestDist) < 0.1 && random(2))
        {
            bestIndex = i;
        }
    }

    if (bestIndex == -1)
        return false;

    outOrigin = g_spawnPoints[bestIndex];
    return true;
}

CacheSpawnPoints()
{
    g_spawnCount = 0;

    new ent = -1;

    // Ukljuci info_player_start i info_player_deathmatch
    while ((ent = find_ent_by_class(ent, "info_player_start")) && g_spawnCount < MAX_POINTS)
        pev(ent, pev_origin, g_spawnPoints[g_spawnCount++]);

    ent = -1;
    while ((ent = find_ent_by_class(ent, "info_player_deathmatch")) && g_spawnCount < MAX_POINTS)
        pev(ent, pev_origin, g_spawnPoints[g_spawnCount++]);
}

Float:NearestEnemyDistance(self, const Float:origin[3])
{
    new Float:best = 99999.0;
    new CsTeams:myTeam = cs_get_user_team(self);

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (i == self || !is_user_alive(i))
            continue;

        if (cs_get_user_team(i) == myTeam)
            continue;

        new Float:o[3];
        pev(i, pev_origin, o);

        new Float:dist = get_distance_f(origin, o);

        if (dist < best)
            best = dist;
    }

    return best;
}