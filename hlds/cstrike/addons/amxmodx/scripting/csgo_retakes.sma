// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <cstrike>
#include <fun>
#include <engine>
#include <vector>
#include <hamsandwich>

#define PLUGIN "CS:GO Retakes Mode"
#define VERSION "1.1"
#define AUTHOR "Gligorije (custom)"

#define MAX_SITES 8

new Float:g_zeroVec[3] = { 0.0, 0.0, 0.0 };

new g_pRadius, g_pArmor, g_pDefuser, g_pMoney, g_pStartHp;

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

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);
    server_print("[CS:GO] %s v%s initialized.", PLUGIN, VERSION);

    g_pRadius = register_cvar("csgo_retakes_radius", "600");
    g_pArmor = register_cvar("csgo_retakes_armor", "1");
    g_pDefuser = register_cvar("csgo_retakes_defuser", "1");
    g_pMoney = register_cvar("csgo_retakes_money", "16000");
    g_pStartHp = register_cvar("csgo_retakes_start_hp", "100");

    register_logevent("EvRoundStart", 2, "0=World triggered", "1=Round_Start");
}

public EvRoundStart()
{
    if (get_cvar_num("csgo_mode") != 2)
        return;

    // cekamo respawn igraca pa tek onda rasporedjujemo postave
    set_task(0.5, "TaskSetupRetakes");
}

public TaskSetupRetakes()
{
    if (get_cvar_num("csgo_mode") != 2)
        return;

    new Float:sites[MAX_SITES][3];
    new count = 0;
    new ent = -1;

    while ((ent = find_ent_by_class(ent, "func_bomb_target")) && count < MAX_SITES)
        pev(ent, pev_origin, sites[count++]);

    if (!count)
    {
        // mapa nema bombsite (hostage/aim mape): runda se igra normalno
        return;
    }

    new idx = random(count);
    new Float:site[3];
    site = sites[idx];

    new Float:radius = get_pcvar_float(g_pRadius);
    new iMoney = get_pcvar_num(g_pMoney);
    new iHp = get_pcvar_num(g_pStartHp);
    new bool:bArmor = bool:get_pcvar_num(g_pArmor);
    new bool:bDefuser = bool:get_pcvar_num(g_pDefuser);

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

        // da igrac gleda ka site-u
        angles[0] = 0.0;
        angles[1] = get_angle_to_point(player, site);
        angles[2] = 0.0;

        set_pev(player, pev_angles, angles);
        set_pev(player, pev_v_angle, angles);
        set_pev(player, pev_fixangle, 1);

        set_pev(player, pev_health, float(iHp));

        // CS:GO retakes loadout (bez buy menija)
        strip_user_weapons(player);

        if (!user_has_weapon(player, CSW_KNIFE))
            give_item(player, "weapon_knife");

        if (iTeam == CS_TEAM_T)
        {
            give_item(player, g_szTPrimary[random(sizeof g_szTPrimary)]);
            give_item(player, "weapon_glock18");
            give_item(player, "weapon_hegrenade");
            give_item(player, "weapon_flashbang");
            give_item(player, "weapon_smokegrenade");
            tPlayers[tCount++] = player;
        }
        else
        {
            give_item(player, g_szCtPrimary[random(sizeof g_szCtPrimary)]);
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

    // C4 dajemo slucajnoj teroristi
    if (tCount > 0)
    {
        new iBombCarrier = tPlayers[random(tCount)];
        give_item(iBombCarrier, "weapon_c4");
    }

    new szMap[32];
    get_mapname(szMap, charsmax(szMap));

    if (idx < sizeof(g_szSiteNames))
        client_print_color(0, print_chat, "^4[CS:GO]^1 Retake na ^3%s^1 (%s). CT napadaju, T brane!", g_szSiteNames[idx], szMap);
    else
        client_print_color(0, print_chat, "^4[CS:GO]^1 Retake je zapoceo (%s). Srecno!", szMap);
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
