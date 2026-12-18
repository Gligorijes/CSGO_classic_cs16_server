// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// ===========================================================================
// CS:GO HD Assets:
//   - dodeljuje CS:GO agent player modele (models/player/csgohd_<slot>, unique
//     imena da bi ih CS 1.6 klijent skinuo preko FastDL-a)
//   - /agent meni za izbor omiljenog CS:GO agenta (pamti se po igracu)
//   - postavlja CS:GO viewmodele za HE/FB/Smoke/C4 (models/csgo_hd/nades/*)
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>
#include <nvault>

#define PLUGIN  "CS:GO HD Assets"
#define VERSION "1.1"
#define AUTHOR  "Gligorije (custom)"

#define OFFSET_PLAYER 41
#define OFFSET_LINUX  4
#define TASK_MODEL    7311

// Samo pravi CS:GO agent modeli (GSG9/GIGN/VIP/Guerrilla su bili stari
// CS 1.6 modeli koji su odskakali od CS:GO izgleda - uklonjeni).
new const g_szCtModels[][] = { "csgohd_sas", "csgohd_urban" };
new const g_szTModels[][] = { "csgohd_arctic", "csgohd_leet", "csgohd_terror" };

new const g_szAgentNames[][] = {
    "SEAL Team 6 (CT)",
    "FBI SWAT (CT)",
    "Bloody Darryl (T)",
    "Miami Darryl (T)",
    "Balkan (T)"
};

new const g_szPrecache[][] = {
    "models/player/csgohd_sas/csgohd_sas.mdl",
    "models/player/csgohd_urban/csgohd_urban.mdl",
    "models/player/csgohd_arctic/csgohd_arctic.mdl",
    "models/player/csgohd_leet/csgohd_leet.mdl",
    "models/player/csgohd_terror/csgohd_terror.mdl",
    "models/csgo_hd/nades/v_he.mdl",
    "models/csgo_hd/nades/v_fb.mdl",
    "models/csgo_hd/nades/v_smoke.mdl",
    "models/csgo_hd/nades/v_c4.mdl"
};

// weapon_hegrenade viewmodel (HE/Molotov) postavlja csgo_molotov plugin jer
// deli entitet za oba tipa; ovde samo ostale granate i C4.
new const g_szDeployWeapons[][] = { "weapon_flashbang", "weapon_smokegrenade", "weapon_c4" };

new g_iChoiceCt[MAX_PLAYERS + 1];
new g_iChoiceT[MAX_PLAYERS + 1];
new g_vault;
new g_pAgentSelect;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pAgentSelect = register_cvar("csgo_agent_select", "1");
    g_vault = nvault_open("csgo_agents");

    register_clcmd("say /agent", "CmdAgentMenu", 0, "- izaberi CS:GO agenta");
    register_clcmd("say_team /agent", "CmdAgentMenu");
    register_clcmd("say /agents", "CmdAgentMenu");

    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        g_iChoiceCt[i] = -1;
        g_iChoiceT[i] = -1;
    }

    RegisterHam(Ham_Spawn, "player", "FwdSpawnPost", 1);

    for (new i = 0; i < sizeof g_szDeployWeapons; i++)
        RegisterHam(Ham_Item_Deploy, g_szDeployWeapons[i], "FwdDeployPost", 1);

    register_event("ResetHUD", "EvResetHUD", "be");
}

public plugin_end()
{
    if (g_vault != INVALID_HANDLE)
        nvault_close(g_vault);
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

public client_putinserver(id)
{
    g_iChoiceCt[id] = -1;
    g_iChoiceT[id] = -1;

    if (is_user_bot(id) || is_user_hltv(id))
        return;

    LoadAgentChoice(id);
}

public client_disconnected(id)
{
    g_iChoiceCt[id] = -1;
    g_iChoiceT[id] = -1;
}

GetAgentKey(id, key[], len)
{
    new auth[35];
    get_user_authid(id, auth, charsmax(auth));

    if (!auth[0])
        formatex(key, len, "n_%d", id);
    else
        formatex(key, len, "a_%s", auth);
}

LoadAgentChoice(id)
{
    if (g_vault == INVALID_HANDLE)
        return;

    new key[48], val[32];

    GetAgentKey(id, key, charsmax(key));

    if (!nvault_get(g_vault, key, val, charsmax(val)))
        return;

    new t1[8], t2[8];
    parse(val, t1, charsmax(t1), t2, charsmax(t2));

    g_iChoiceCt[id] = clamp(str_to_num(t1), -1, sizeof g_szCtModels - 1);
    g_iChoiceT[id] = clamp(str_to_num(t2), -1, sizeof g_szTModels - 1);
}

SaveAgentChoice(id)
{
    if (g_vault == INVALID_HANDLE || is_user_bot(id) || is_user_hltv(id))
        return;

    new key[48], val[32];

    GetAgentKey(id, key, charsmax(key));
    formatex(val, charsmax(val), "%d %d", g_iChoiceCt[id], g_iChoiceT[id]);
    nvault_set(g_vault, key, val);
}

public CmdAgentMenu(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_HANDLED;

    if (!get_pcvar_num(g_pAgentSelect))
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Izbor agenta je iskljucen.");
        return PLUGIN_HANDLED;
    }

    new menu = menu_create("\yCS:GO Agent \d(izaberi model)", "AgentMenuHandler");
    new text[96], num[4];

    for (new i = 0; i < sizeof g_szAgentNames; i++)
    {
        new bool:selected = false;

        if (i < sizeof g_szCtModels)
            selected = (g_iChoiceCt[id] == i);
        else
            selected = (g_iChoiceT[id] == (i - sizeof g_szCtModels));

        formatex(text, charsmax(text), "%s%s", selected ? "\y> " : "\w", g_szAgentNames[i]);
        num_to_str(i, num, charsmax(num));
        menu_additem(menu, text, num);
    }

    new bool:isRandom = (g_iChoiceCt[id] < 0 && g_iChoiceT[id] < 0);
    formatex(text, charsmax(text), "%sRandom (default)", isRandom ? "\y> " : "\w");
    menu_additem(menu, text, "5");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Zatvori");
    menu_display(id, menu);

    return PLUGIN_HANDLED;
}

public AgentMenuHandler(id, menu, item)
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

    if (choice == 5)
    {
        g_iChoiceCt[id] = -1;
        g_iChoiceT[id] = -1;
        client_print_color(id, print_chat, "^4[CS:GO]^1 Agent: ^3Random (default)");
    }
    else if (choice >= 0 && choice < sizeof g_szAgentNames)
    {
        if (choice < sizeof g_szCtModels)
            g_iChoiceCt[id] = choice;
        else
            g_iChoiceT[id] = choice - sizeof g_szCtModels;

        client_print_color(id, print_chat, "^4[CS:GO]^1 Izabran agent: ^3%s^1 (vazi na sledecem spawnu).", g_szAgentNames[choice]);

        // Ako je igrac ziv i u odgovarajucem timu, primeni odmah
        if (is_user_alive(id))
        {
            new CsTeams:team = cs_get_user_team(id);

            if (team == CS_TEAM_CT && choice < sizeof g_szCtModels)
                cs_set_user_model(id, g_szCtModels[choice]);
            else if (team == CS_TEAM_T && choice >= sizeof g_szCtModels)
                cs_set_user_model(id, g_szTModels[choice - sizeof g_szCtModels]);
        }
    }

    SaveAgentChoice(id);

    return PLUGIN_HANDLED;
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

    if (!is_user_alive(id) || is_user_hltv(id))
        return;

    new CsTeams:team = cs_get_user_team(id);

    if (team == CS_TEAM_CT)
    {
        new idx = g_iChoiceCt[id];

        if (idx < 0 || idx >= sizeof g_szCtModels)
            idx = random_num(0, sizeof g_szCtModels - 1);

        cs_set_user_model(id, g_szCtModels[idx]);
    }
    else if (team == CS_TEAM_T)
    {
        new idx = g_iChoiceT[id];

        if (idx < 0 || idx >= sizeof g_szTModels)
            idx = random_num(0, sizeof g_szTModels - 1);

        cs_set_user_model(id, g_szTModels[idx]);
    }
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
