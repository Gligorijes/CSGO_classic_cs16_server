// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// ============================================================================
// CS:GO Team Knives
// Custom plugin for Gligorije's CS:GO Classic 1.6 server.
//
// CT dobija CT noz, T dobija T noz. Ako igrac sam opremi drugi (custom)
// noz, plugin ga ne dira. Ako nema opremljen noz — dobija team default.
// ============================================================================

#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>
#include <csgomod>

#define PLUGIN  "CS:GO Team Knives"
#define TK_VERSION "1.0"
#define AUTHOR  "Gligorije (custom)"

#define TASK_KNIFE 8120

new g_pEnabled;
new g_pCTName;
new g_pTName;

new g_iCTSkin = -1;
new g_iTSkin = -1;

new g_iRetry[33];

public plugin_init()
{
    register_plugin(PLUGIN, TK_VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_team_knives_enabled", "1");
    g_pCTName  = register_cvar("csgo_team_knife_ct", "M9 Bayonet | Doppler Sapphire");
    g_pTName   = register_cvar("csgo_team_knife_t",  "Karambit | Fade");

    RegisterHam(Ham_Spawn, "player", "Ham_Spawn_Post", 1);
}

public plugin_cfg()
{
    ResolveKnifeIds();
}

stock ResolveKnifeIds()
{
    new ctName[64], tName[64];

    get_pcvar_string(g_pCTName, ctName, charsmax(ctName));
    get_pcvar_string(g_pTName, tName, charsmax(tName));

    g_iCTSkin = csgo_find_skin("KNIFE", ctName);
    g_iTSkin  = csgo_find_skin("KNIFE", tName);

    if (g_iCTSkin < 0)
        log_to_file("csgo-error.log", "[TeamKnives] CT noz nije nadjen: '%s'", ctName);

    if (g_iTSkin < 0)
        log_to_file("csgo-error.log", "[TeamKnives] T noz nije nadjen: '%s'", tName);

    if (g_iCTSkin >= 0 && g_iTSkin >= 0)
        log_amx("[CS:GO Team Knives] CT=%d T=%d", g_iCTSkin, g_iTSkin);
}

public client_disconnected(id)
{
    remove_task(id + TASK_KNIFE);
    g_iRetry[id] = 0;
}

public Ham_Spawn_Post(id)
{
    if (!is_user_alive(id) || is_user_bot(id) || is_user_hltv(id))
        return HAM_IGNORED;

    if (!get_pcvar_num(g_pEnabled))
        return HAM_IGNORED;

    g_iRetry[id] = 0;
    set_task(0.8, "Task_ApplyTeamKnife", id + TASK_KNIFE);

    return HAM_IGNORED;
}

public Task_ApplyTeamKnife(taskid)
{
    new id = taskid - TASK_KNIFE;

    if (!is_user_connected(id) || !is_user_alive(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    new CsTeams:team = cs_get_user_team(id);
    new skinId = (team == CS_TEAM_CT) ? g_iCTSkin : ((team == CS_TEAM_T) ? g_iTSkin : -1);

    if (skinId < 0)
        return;

    new active = csgo_get_weapon_skin(id, CSW_KNIFE);

    // Ako je opremljen custom noz (nije ni jedan od dva team defaulta),
    // postuj igracev izbor.
    if (active > -1 && active != g_iCTSkin && active != g_iTSkin)
        return;

    if (active == skinId)
        return;

    // Team noz je session-only default: ne upisuje se u inventar/bazu, pa se
    // ne moze prodati, trejdovati ni ponovo dobiti kroz give_skin (ranije je
    // svaki spawn trajno dodavao M9 Sapphire / Karambit Fade u csgo_skins).
    // Ako nalog/skinovi jos nisu ucitani, sacekaj i probaj ponovo.
    if (!csgo_apply_default_knife(id, skinId))
    {
        if (g_iRetry[id]++ < 5)
            set_task(1.0, "Task_ApplyTeamKnife", id + TASK_KNIFE);

        return;
    }

    g_iRetry[id] = 0;
}
