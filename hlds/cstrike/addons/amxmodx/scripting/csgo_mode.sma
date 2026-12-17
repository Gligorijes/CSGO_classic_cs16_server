// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <amxmisc>
#include <nvault>
#include <csgomod>

// Native from csgo_dm
native csgo_dm_open_loadout(id);

#define PLUGIN "CS:GO Mode Manager"
#undef VERSION
#define VERSION "1.1"
#define AUTHOR "Gligorije (custom)"

#define MODE_CLASSIC 0
#define MODE_DM 1
#define MODE_RETAKES 2

new const g_szModeNames[][] =
{
    "Klasika (Bomb / Hostage)",
    "DeathMatch (respawn + meni)",
    "Retakes (bomb site obracuni)"
};

new g_iMenuMode;
new g_vault;
new bool:g_modeApplied = false;
new g_iOrigTimeLimit;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_vault = nvault_open("csgo_mode");

    register_cvar("csgo_mode", "0");
    register_cvar("csgo_mode_info", "1");

    register_clcmd("say /rezim", "CmdOpenModeMenu");
    register_clcmd("say_team /rezim", "CmdOpenModeMenu");
    register_clcmd("say /mode", "CmdOpenModeMenu");
    register_clcmd("say /modovi", "CmdOpenModeMenu");
    register_concmd("amx_rezim", "CmdSetModeConsole", ADMIN_CVAR);

    g_iMenuMode = menu_create("\wCS:GO \yRezim igre\w:", "MenuModeHandler");

    new szBuffer[128], szNumber[12];
    for (new i = 0; i < sizeof(g_szModeNames); i++)
    {
        formatex(szBuffer, charsmax(szBuffer), "\w[%d] \y%s", i + 1, g_szModeNames[i]);
        formatex(szNumber, charsmax(szNumber), "%d", i);
        menu_additem(g_iMenuMode, szBuffer, szNumber);
    }

    menu_setprop(g_iMenuMode, MPROP_EXIT, MEXIT_ALL);
}

public plugin_end()
{
    if (g_vault != INVALID_HANDLE)
        nvault_close(g_vault);

    if (g_iMenuMode) menu_destroy(g_iMenuMode);
}

public plugin_cfg()
{
    // Original mp_timelimit from server.cfg, da se vrati posle DM-a.
    if (!g_iOrigTimeLimit)
        g_iOrigTimeLimit = get_cvar_num("mp_timelimit");

    // Apply mode only on first map of server session to avoid interfering
    // with knife round/warmup on subsequent map changes.
    if (!g_modeApplied)
    {
        g_modeApplied = true;

        // Ucitavamo rezim iz baze da prezivi restart servera
        new iMode = nvault_get(g_vault, "mode");

        if (iMode >= MODE_CLASSIC && iMode <= MODE_RETAKES)
        {
            set_task(5.0, "TaskInitMode", iMode);
        }
        else
        {
            new szMode[4];
            num_to_str(get_cvar_num("csgo_mode"), szMode, charsmax(szMode));
            nvault_set(g_vault, "mode", szMode);
        }
    }
}

public TaskInitMode(iMode)
{
    ApplyMode(iMode);
}

public CmdOpenModeMenu(id)
{
    if (!is_user_connected(id))
        return PLUGIN_HANDLED;

    if (!(get_user_flags(id) & ADMIN_CVAR))
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Samo admini mogu promeniti rezim igre.");
        return PLUGIN_HANDLED;
    }

    menu_display(id, g_iMenuMode);
    return PLUGIN_HANDLED;
}

public MenuModeHandler(id, menu, item)
{
    if (item == MENU_EXIT)
    {
        return PLUGIN_HANDLED;
    }

    new szData[12], szName[64], iAccess, iCallback;
    menu_item_getinfo(menu, item, iAccess, szData, charsmax(szData), szName, charsmax(szName), iCallback);

    new iMode = str_to_num(szData);

    ApplyMode(iMode);

    new szAdmin[32], szAuthid[32];
    get_user_name(id, szAdmin, charsmax(szAdmin));
    get_user_authid(id, szAuthid, charsmax(szAuthid));
    log_amx("%s (%s) promenio rezim igre na: %s", szAdmin, szAuthid, g_szModeNames[iMode]);

    return PLUGIN_HANDLED;
}

public CmdSetModeConsole(id, level, cid)
{
    if (!cmd_access(id, level, cid, 2))
        return PLUGIN_HANDLED;

    new szMode[4];
    read_argv(1, szMode, charsmax(szMode));

    new iMode = str_to_num(szMode);

    if (iMode < MODE_CLASSIC || iMode > MODE_RETAKES)
    {
        console_print(id, "* Koristenje: amx_rezim <0-2>  (0-Klasika, 1-DeathMatch, 2-Retakes)");
        return PLUGIN_HANDLED;
    }

    ApplyMode(iMode);

    console_print(id, "* Rezim igre promenjen na: %s", g_szModeNames[iMode]);

    return PLUGIN_HANDLED;
}

ApplyMode(iMode)
{
    if (iMode < MODE_CLASSIC || iMode > MODE_RETAKES)
        iMode = MODE_CLASSIC;

    set_cvar_num("csgo_mode", iMode);

    new szVaultValue[4];
    num_to_str(iMode, szVaultValue, charsmax(szVaultValue));
    nvault_set(g_vault, "mode", szVaultValue);

    switch (iMode)
    {
        case MODE_DM:
        {
            set_cvar_num("mp_freezetime", 0);
            set_cvar_num("mp_buytime", 20);
            set_cvar_num("mp_roundtime", 10);
            set_cvar_num("mp_startmoney", 16000);

            // DM ne sme da se zavrsi - beskonacne runde
            set_cvar_num("mp_round_infinite", 1);

            // Custom (Gl): DM traje 10 minuta po mapi (bez obzira na mapcycle)
            set_cvar_num("mp_timelimit", 10);
        }
        case MODE_RETAKES:
        {
            set_cvar_num("mp_freezetime", 0);
            set_cvar_num("mp_buytime", 10);
            set_cvar_num("mp_roundtime", 1);
            set_cvar_num("mp_c4timer", 40);
            set_cvar_num("mp_startmoney", 16000);
            set_cvar_num("mp_timelimit", 20);   // Custom (Gl): povratak na default
            set_cvar_num("mp_round_infinite", 0);
        }
        default:
        {
            set_cvar_num("mp_freezetime", 6);
            set_cvar_num("mp_buytime", 1);
            set_cvar_float("mp_roundtime", 1.92);
            set_cvar_num("mp_c4timer", 35);
            set_cvar_num("mp_startmoney", 800);
            // Vrati originalni mp_timelimit (DM ga je postavio na 10).
            set_cvar_num("mp_timelimit", g_iOrigTimeLimit);

            // Ostali rezimi - runde se zavrsavaju normalno
            set_cvar_num("mp_round_infinite", 0);
        }
    }

    if (get_cvar_num("csgo_mode_info"))
    {
        client_print(0, print_chat, "[CS:GO] Rezim igre: %s", g_szModeNames[iMode]);
        client_print(0, print_chat, "[CS:GO] Novo podesavanje je aktivno od ove runde.");
    }

    // restartujemo rundu da se nova podesavanja odmah primene
    set_task(0.2, "TaskRestartRound");
}

public TaskRestartRound()
{
    server_cmd("sv_restart 1");
}
