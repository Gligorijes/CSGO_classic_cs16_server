#include <amxmodx>
#include <nvault>
#include <csgomod>

#define PLUGIN "CS:GO Settings (QoL)"
#undef VERSION
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

// HL ScreenFade flags (nisu u amx include-ima)
#define FFADE_OUT 0x0001

// Per-player setovi (bitovi)
enum { SET_KILLFLASH = 0, SET_RIGHTHAND, SET_FOV_HIGH, SET_MAX }

new const g_szSetNames[SET_MAX][] = { "Kill flash (efekat na ubistvu)", "Leva ruka (off = leva)", "Veliki FOV (68 stepeni)" };

new bool:g_setOn[MAX_PLAYERS + 1][SET_MAX];
new g_vault;
new g_iMenuSettings;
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

    BuildMenu();

    server_print("[CS:GO Settings] v%s inicijalizovan", VERSION);
}

BuildMenu()
{
    g_iMenuSettings = menu_create("CS:GO Postavke", "MenuSettingsHandler");

    new szBuffer[96], num[4];

    for (new i = 0; i < SET_MAX; i++)
    {
        formatex(szBuffer, charsmax(szBuffer), "\w%s \y[%s]", g_szSetNames[i], "ON/OFF");
        num_to_str(i, num, charsmax(num));
        menu_additem(g_iMenuSettings, szBuffer, num);
    }

    // Crosshair i zvukovi su u svojim pluginima
    menu_additem(g_iMenuSettings, "\wCrosshair meni...", "100");
    menu_additem(g_iMenuSettings, "\wZvukovi meni...", "101");
    menu_additem(g_iMenuSettings, "\wSpray vodic (/sprayguide)", "102");

    menu_setprop(g_iMenuSettings, MPROP_EXIT, MEXIT_ALL);
}

public client_putinserver(id)
{
    for (new i = 0; i < SET_MAX; i++)
        g_setOn[id][i] = false;

    new key[32], value[16];

    GetKey(id, key, charsmax(key));

    if (nvault_get(g_vault, key, value, charsmax(value)))
    {
        new flags = str_to_num(value);

        for (new i = 0; i < SET_MAX; i++)
            g_setOn[id][i] = bool:(flags & (1 << i));
    }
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

    menu_display(id, g_iMenuSettings);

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
        return PLUGIN_HANDLED;
    }

    new data[4], name[64], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    new choice = str_to_num(data);

    if (choice >= 100)
    {
        switch (choice)
        {
            case 100: client_cmd(id, "say /crosshair");
            case 101: client_cmd(id, "say /zvukovi");
            case 102: client_cmd(id, "say /sprayguide");
        }

        return PLUGIN_HANDLED;
    }

    g_setOn[id][choice] = !g_setOn[id][choice];

    client_print_color(id, print_chat, "^4[CS:GO]^1 %s: %s",
        g_szSetNames[choice], g_setOn[id][choice] ? "^3ON^1" : "^3OFF");

    SaveSettings(id);
    BuildMenu();

    return PLUGIN_HANDLED;
}