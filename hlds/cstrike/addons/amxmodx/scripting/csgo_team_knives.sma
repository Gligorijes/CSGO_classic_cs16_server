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
// noz, plugin ga ne dira. Ako nema opremljen noz ? dobija team default.
// ============================================================================

#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>
#include <csgomod>

#define PLUGIN  "CS:GO Team Knives"
#define TK_VERSION "1.1"
#define AUTHOR  "Gligorije (custom)"

#define TASK_KNIFE        8120
#define TASK_KNIFE_DEPLOY 8121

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
    g_pCTName  = register_cvar("csgo_team_knife_ct", "M9 Bayonet | Doppler");
    g_pTName   = register_cvar("csgo_team_knife_t",  "Karambit | Fade");

    register_concmd("csgo_knife_status", "CmdKnifeStatus", ADMIN_ALL, "- prikaz team knife podesavanja i aktivnih nozeva");

    RegisterHam(Ham_Spawn, "player", "Ham_Spawn_Post", 1);
    RegisterHam(Ham_Item_Deploy, "weapon_knife", "Ham_KnifeDeploy_Post", 1);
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
    remove_task(id + TASK_KNIFE_DEPLOY);
    g_iRetry[id] = 0;
}

public Ham_Spawn_Post(id)
{
    if (!is_user_alive(id) || is_user_bot(id) || is_user_hltv(id))
        return HAM_IGNORED;

    if (!get_pcvar_num(g_pEnabled))
        return HAM_IGNORED;

    g_iRetry[id] = 0;
    remove_task(id + TASK_KNIFE);
    set_task(0.3, "Task_ApplyTeamKnife", id + TASK_KNIFE);

    return HAM_IGNORED;
}

// Svaki put kada se knife entitet deployuje (spawn, prelazak na noz, nova
// nozeva runda, team switch), proveri da li je team default noz ispravan.
public Ham_KnifeDeploy_Post(ent)
{
    new id = pev(ent, pev_owner);

    if (id < 1 || id > MAX_PLAYERS || !is_user_alive(id) || is_user_bot(id) || is_user_hltv(id))
        return HAM_IGNORED;

    if (!get_pcvar_num(g_pEnabled))
        return HAM_IGNORED;

    remove_task(id + TASK_KNIFE_DEPLOY);
    set_task(0.05, "Task_ApplyTeamKnifeDeploy", id + TASK_KNIFE_DEPLOY);

    return HAM_IGNORED;
}

public Task_ApplyTeamKnife(taskid)
{
    new id = taskid - TASK_KNIFE;
    ApplyTeamKnife(id);
}

public Task_ApplyTeamKnifeDeploy(taskid)
{
    new id = taskid - TASK_KNIFE_DEPLOY;
    ApplyTeamKnife(id);
}

stock ApplyTeamKnife(id)
{
    if (!is_user_connected(id) || !is_user_alive(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    if (!get_pcvar_num(g_pEnabled))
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
    // ne moze prodati, trejdovati ni ponovo dobiti kroz give_skin.
    // Ako nalog/skinovi jos nisu ucitani, sacekaj i probaj ponovo (do ~10s).
    if (!csgo_apply_default_knife(id, skinId))
    {
        if (g_iRetry[id]++ < 20)
        {
            remove_task(id + TASK_KNIFE);
            set_task(0.5, "Task_ApplyTeamKnife", id + TASK_KNIFE);
        }

        return;
    }

    g_iRetry[id] = 0;

    new name[32], authid[35];
    get_user_name(id, name, charsmax(name));
    get_user_authid(id, authid, charsmax(authid));

    log_to_file("csgo-team-knives.log", "[apply] %s <%s> team=%d active=%d -> skin=%d", name, authid, _:team, active, skinId);
}

public CmdKnifeStatus(id, level, cid)
{
    new ctName[64], tName[64];

    get_pcvar_string(g_pCTName, ctName, charsmax(ctName));
    get_pcvar_string(g_pTName, tName, charsmax(tName));

    console_print(id, "[TeamKnives] v%s | enabled=%d | CT='%s' (id %d) | T='%s' (id %d)",
        TK_VERSION, get_pcvar_num(g_pEnabled), ctName, g_iCTSkin, tName, g_iTSkin);

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        new name[32], active = csgo_get_weapon_skin(i, CSW_KNIFE);
        new skinName[64];
        new CsTeams:team = cs_get_user_team(i);

        get_user_name(i, name, charsmax(name));

        if (active > -1)
            csgo_get_skin_name(i, active, skinName, charsmax(skinName));
        else
            copy(skinName, charsmax(skinName), "NONE");

        console_print(id, "  #%d %s team=%d active=%d (%s)", i, name, _:team, active, skinName);
    }

    return PLUGIN_HANDLED;
}
