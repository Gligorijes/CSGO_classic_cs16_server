// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// ===========================================================================
// CS:GO HD Assets:
//   - dodeljuje CS:GO agent player modele (models/player/csgohd_<slot>, unique
//     imena da bi ih CS 1.6 klijent skinuo preko FastDL-a)
//   - postavlja CS:GO viewmodele za HE/FB/ Smoke/C4 (models/csgo_hd/nades/*)
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>

#define PLUGIN  "CS:GO HD Assets"
#define VERSION "1.0"
#define AUTHOR  "Gligorije (custom)"

#define OFFSET_PLAYER 41
#define OFFSET_LINUX  4
#define TASK_MODEL    7311

new const g_szCtModels[][] = { "csgohd_gsg9", "csgohd_gign", "csgohd_sas", "csgohd_urban", "csgohd_vip" };
new const g_szTModels[][] = { "csgohd_arctic", "csgohd_guerilla", "csgohd_leet", "csgohd_terror" };

new const g_szPrecache[][] = {
    "models/player/csgohd_gsg9/csgohd_gsg9.mdl",
    "models/player/csgohd_gign/csgohd_gign.mdl",
    "models/player/csgohd_sas/csgohd_sas.mdl",
    "models/player/csgohd_urban/csgohd_urban.mdl",
    "models/player/csgohd_vip/csgohd_vip.mdl",
    "models/player/csgohd_arctic/csgohd_arctic.mdl",
    "models/player/csgohd_guerilla/csgohd_guerilla.mdl",
    "models/player/csgohd_leet/csgohd_leet.mdl",
    "models/player/csgohd_terror/csgohd_terror.mdl",
    "models/csgo_hd/nades/v_he.mdl",
    "models/csgo_hd/nades/v_fb.mdl",
    "models/csgo_hd/nades/v_smoke.mdl",
    "models/csgo_hd/nades/v_c4.mdl"
};

new const g_szDeployWeapons[][] = { "weapon_hegrenade", "weapon_flashbang", "weapon_smokegrenade", "weapon_c4" };

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    RegisterHam(Ham_Spawn, "player", "FwdSpawnPost", 1);

    for (new i = 0; i < sizeof g_szDeployWeapons; i++)
        RegisterHam(Ham_Item_Deploy, g_szDeployWeapons[i], "FwdDeployPost", 1);

    register_event("ResetHUD", "EvResetHUD", "be");
}

public plugin_precache()
{
    for (new i = 0; i < sizeof g_szPrecache; i++)
    {
        if (!file_exists(g_szPrecache[i]))
            log_amx("[CS:GO HD] missing model: %s", g_szPrecache[i]);
        else
            precache_model(g_szPrecache[i]);
    }

    server_print("[CS:GO HD Assets] v%s loaded (%d player agenta + grenade/C4 viewmodeli)", VERSION, sizeof g_szCtModels + sizeof g_szTModels);
}

public EvResetHUD(id)
{
    if (is_user_connected(id) && !is_user_bot(id) && !is_user_hltv(id))
        set_task(0.2, "TaskSetPlayerModel", id + TASK_MODEL);
}

public FwdSpawnPost(id)
{
    if (is_user_alive(id))
        set_task(0.15, "TaskSetPlayerModel", id + TASK_MODEL);

    return HAM_IGNORED;
}

public TaskSetPlayerModel(taskid)
{
    new id = taskid - TASK_MODEL;

    if (!is_user_alive(id))
        return;

    new CsTeams:team = cs_get_user_team(id);

    if (team == CS_TEAM_CT)
        cs_set_user_model(id, g_szCtModels[random_num(0, sizeof g_szCtModels - 1)]);
    else if (team == CS_TEAM_T)
        cs_set_user_model(id, g_szTModels[random_num(0, sizeof g_szTModels - 1)]);
}

public FwdDeployPost(ent)
{
    new id = get_pdata_cbase(ent, OFFSET_PLAYER, OFFSET_LINUX);

    if (id < 1 || id > 32 || !is_user_alive(id))
        return HAM_IGNORED;

    switch (cs_get_weapon_id(ent))
    {
        case CSW_HEGRENADE: set_pev(id, pev_viewmodel2, "models/csgo_hd/nades/v_he.mdl");
        case CSW_FLASHBANG: set_pev(id, pev_viewmodel2, "models/csgo_hd/nades/v_fb.mdl");
        case CSW_SMOKEGRENADE: set_pev(id, pev_viewmodel2, "models/csgo_hd/nades/v_smoke.mdl");
        case CSW_C4: set_pev(id, pev_viewmodel2, "models/csgo_hd/nades/v_c4.mdl");
        default: return HAM_IGNORED;
    }

    return HAM_IGNORED;
}
