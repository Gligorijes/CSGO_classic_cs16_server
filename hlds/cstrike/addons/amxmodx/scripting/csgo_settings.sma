// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <nvault>
#include <csgomod>

// Native from csgo_crosshair
native csgo_crosshair_open_menu(id);

// Native from csgo_hud
native csgo_hud_set_floatdamage(id, enabled);

#define PLUGIN "CS:GO Settings (QoL)"
#undef VERSION
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

// HL ScreenFade flags (nisu u amx include-ima)
#define FFADE_OUT 0x0001

// Per-player setovi (bitovi)
enum { SET_KILLFLASH = 0, SET_RIGHTHAND, SET_FOV_HIGH, SET_FLOATDMG, SET_MAX }

#define SETTINGS_VERSION_BIT (1 << 7)
#define SETTINGS_FLOAT_VERSION_BIT (1 << 6)

new const g_szSetNames[SET_MAX][] = { "Kill flash (bljesak na ubistvu)", "Ruka (viewmodel)", "FOV 68 (CS:GO stil)", "Floating damage brojevi" };

new bool:g_setOn[MAX_PLAYERS + 1][SET_MAX];
new g_vault;
new g_iMenuSettings[MAX_PLAYERS + 1];
new g_msgScreenFade;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    register_clcmd("say /postavke", "CmdSettingsMenu", 0, "- podesavanja servera (viewmodel, efekti)");
    register_clcmd("say /settings", "CmdSettingsMenu", 0, "- podesavanja servera (viewmodel, efekti)");
    register_clcmd("say_team /postavke", "CmdSettingsMenu");

    register_clcmd("say /viewmodel", "CmdViewmodelMenu", 0, "- brzi meni za ruku i FOV");

    g_vault = nvault_open("csgo_settings");
    g_msgScreenFade = get_user_msgid("ScreenFade");

    server_print("[CS:GO Settings] v%s inicijalizovan", VERSION);
}

public plugin_end()
{
    if (g_vault != INVALID_HANDLE)
        nvault_close(g_vault);

    for (new i = 1; i <= MAX_PLAYERS; i++) {
        if (g_iMenuSettings[i]) {
            menu_destroy(g_iMenuSettings[i]);
            g_iMenuSettings[i] = 0;
        }
    }
}

stock BuildMenu(id)
{
    new menu = menu_create("CS:GO Postavke", "MenuSettingsHandler");

    new szBuffer[96], num[4];

    for (new i = 0; i < SET_MAX; i++)
    {
        switch (i)
        {
            case SET_RIGHTHAND:
                formatex(szBuffer, charsmax(szBuffer), "\wRuka: \y[%s]", g_setOn[id][i] ? "Desna" : "Leva");
            case SET_FOV_HIGH:
                formatex(szBuffer, charsmax(szBuffer), "\wFOV: \y[%s]", g_setOn[id][i] ? "68 (CS:GO)" : "90 (klasika)");
            default:
                formatex(szBuffer, charsmax(szBuffer), "\w%s \y[%s]", g_szSetNames[i], g_setOn[id][i] ? "ON" : "OFF");
        }

        num_to_str(i, num, charsmax(num));
        menu_additem(menu, szBuffer, num);
    }

    // Crosshair i zvukovi su u svojim pluginima
    menu_additem(menu, "\wCrosshair meni...", "100");
    menu_additem(menu, "\wZvukovi meni...", "101");
    menu_additem(menu, "\wSpray vodic (/sprayguide)", "102");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);

    return menu;
}

public client_disconnected(id)
{
    if (id >= 1 && id <= MAX_PLAYERS && g_iMenuSettings[id]) {
        menu_destroy(g_iMenuSettings[id]);
        g_iMenuSettings[id] = 0;
    }
}

public client_putinserver(id)
{
    // Defaulti: desna ruka (cl_righthand 1), FOV 90, kill flash OFF
    for (new i = 0; i < SET_MAX; i++)
        g_setOn[id][i] = false;

    g_setOn[id][SET_RIGHTHAND] = true;

    new key[32], value[16];

    GetKey(id, key, charsmax(key));

    if (nvault_get(g_vault, key, value, charsmax(value)))
    {
        new flags = str_to_num(value);

        // Stariji zapisi nisu cuvali desnu ruku kao default (bit je bio 0)
        if (!(flags & SETTINGS_VERSION_BIT))
            flags |= (1 << SET_RIGHTHAND) | SETTINGS_VERSION_BIT;

        // Novi floating damage brojevi su podrazumevano ukljuceni
        if (!(flags & SETTINGS_FLOAT_VERSION_BIT))
            flags |= (1 << SET_FLOATDMG) | SETTINGS_FLOAT_VERSION_BIT;

        for (new i = 0; i < SET_MAX; i++)
            g_setOn[id][i] = bool:(flags & (1 << i));
    }
    else
    {
        g_setOn[id][SET_FLOATDMG] = true;
    }

    if (!is_user_bot(id) && !is_user_hltv(id))
        set_task(1.0, "TaskApplySettings", id);
}

public TaskApplySettings(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    client_cmd(id, "cl_righthand %d", g_setOn[id][SET_RIGHTHAND] ? 1 : 0);
    client_cmd(id, "default_fov %d", g_setOn[id][SET_FOV_HIGH] ? 68 : 90);
    csgo_hud_set_floatdamage(id, g_setOn[id][SET_FLOATDMG] ? 1 : 0);
}

GetKey(id, key[], len)
{
    static auth[35];

    get_user_authid(id, auth, charsmax(auth));

    if (!auth[0])
        formatex(key, len, "%d", get_user_userid(id));
    else
        formatex(key, len, "%s", auth);
}

SaveSettings(id)
{
    new flags = 0;

    for (new i = 0; i < SET_MAX; i++)
        if (g_setOn[id][i])
            flags |= (1 << i);

    flags |= SETTINGS_VERSION_BIT | SETTINGS_FLOAT_VERSION_BIT;

    new key[32], value[12];

    GetKey(id, key, charsmax(key));
    num_to_str(flags, value, charsmax(value));

    nvault_set(g_vault, key, value);
}

// ---------- Kill flash (ScreenFade direktno serverom) ----------
public client_death(killer, victim, weapon, hitPlace, TK)
{
    if (!g_setOn[killer][SET_KILLFLASH] || killer == victim || is_user_bot(killer) || TK)
        return PLUGIN_CONTINUE;

    // ScreenFade: kratki beli flash (0.12s in, 0.05s hold)
    message_begin(MSG_ONE, g_msgScreenFade, {0, 0, 0}, killer);
    write_short(floatround(0.12 * 4096.0));   // duration
    write_short(floatround(0.05 * 4096.0));   // hold
    write_short(FFADE_OUT);                    // fade flags
    write_byte(255);
    write_byte(255);
    write_byte(255);
    write_byte(120);                           // alpha
    message_end();

    return PLUGIN_CONTINUE;
}

// ---------- Meniji ----------
public CmdSettingsMenu(id)
{
    if (!is_user_connected(id))
        return PLUGIN_HANDLED;

    if (g_iMenuSettings[id])
        menu_destroy(g_iMenuSettings[id]);

    g_iMenuSettings[id] = BuildMenu(id);
    menu_display(id, g_iMenuSettings[id]);

    return PLUGIN_HANDLED;
}

public CmdViewmodelMenu(id)
{
    if (!is_user_connected(id))
        return PLUGIN_HANDLED;

    new menu = menu_create("Viewmodel / Ruka", "MenuViewmodelHandler");

    menu_additem(menu, "\wDesna ruka \y(default)", "0");
    menu_additem(menu, "\wLeva ruka", "1");
    menu_additem(menu, "\wFOV: CS:GO stil \y(68)", "2");
    menu_additem(menu, "\wFOV: Klasika \y(90)", "3");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_display(id, menu);

    return PLUGIN_HANDLED;
}

public MenuViewmodelHandler(id, menu, item)
{
    if (item == MENU_EXIT)
    {
        menu_destroy(menu);
        return PLUGIN_HANDLED;
    }

    new data[4], name[64], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    new choice = str_to_num(data);

    switch (choice)
    {
        case 0:
        {
            g_setOn[id][SET_RIGHTHAND] = true;
            client_cmd(id, "cl_righthand 1");
            client_print_color(id, print_chat, "^4[CS:GO]^1 Ruka: ^3desna");
        }
        case 1:
        {
            g_setOn[id][SET_RIGHTHAND] = false;
            client_cmd(id, "cl_righthand 0");
            client_print_color(id, print_chat, "^4[CS:GO]^1 Ruka: ^3leva");
        }
        case 2:
        {
            g_setOn[id][SET_FOV_HIGH] = true;
            client_cmd(id, "default_fov 68");
            client_print_color(id, print_chat, "^4[CS:GO]^1 FOV: ^368 (CS:GO stil)");
        }
        case 3:
        {
            g_setOn[id][SET_FOV_HIGH] = false;
            client_cmd(id, "default_fov 90");
            client_print_color(id, print_chat, "^4[CS:GO]^1 FOV: ^390 (klасика)");
        }
    }

    SaveSettings(id);

    return PLUGIN_HANDLED;
}

public MenuSettingsHandler(id, menu, item)
{
    if (item == MENU_EXIT)
    {
        menu_destroy(menu);

        if (id >= 1 && id <= MAX_PLAYERS) g_iMenuSettings[id] = 0;

        return PLUGIN_HANDLED;
    }

    new data[4], name[64], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    if (id >= 1 && id <= MAX_PLAYERS) g_iMenuSettings[id] = 0;

    new choice = str_to_num(data);

    if (choice >= 100)
    {
        switch (choice)
        {
            case 100: csgo_crosshair_open_menu(id);
            case 101: client_cmd(id, "say /zvukovi");
            case 102: client_cmd(id, "say /sprayguide");
        }

        return PLUGIN_HANDLED;
    }

    g_setOn[id][choice] = !g_setOn[id][choice];

    if (choice == SET_RIGHTHAND)
    {
        client_cmd(id, "cl_righthand %d", g_setOn[id][SET_RIGHTHAND] ? 1 : 0);
        client_print_color(id, print_chat, "^4[CS:GO]^1 Ruka: ^3%s", g_setOn[id][SET_RIGHTHAND] ? "desna" : "leva");
    }
    else if (choice == SET_FOV_HIGH)
    {
        client_cmd(id, "default_fov %d", g_setOn[id][SET_FOV_HIGH] ? 68 : 90);
        client_print_color(id, print_chat, "^4[CS:GO]^1 FOV: ^3%d (%s)", g_setOn[id][SET_FOV_HIGH] ? 68 : 90, g_setOn[id][SET_FOV_HIGH] ? "CS:GO" : "klasika");
    }
    else if (choice == SET_FLOATDMG)
    {
        csgo_hud_set_floatdamage(id, g_setOn[id][SET_FLOATDMG] ? 1 : 0);
        client_print_color(id, print_chat, "^4[CS:GO]^1 Floating damage brojevi: ^3%s", g_setOn[id][SET_FLOATDMG] ? "ON" : "OFF");
    }
    else
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 %s: %s",
            g_szSetNames[choice], g_setOn[id][choice] ? "^3ON^1" : "^3OFF");
    }

    SaveSettings(id);

    return PLUGIN_HANDLED;
}