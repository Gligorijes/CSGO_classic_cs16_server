// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// CS:GO Crosshair v6.0 — 20 pro stilova (HLTV Top 20) x 8 boja + native fallback.
//
// Tehnika je ista kao na CSGO Classy Covert serverima (radi na vanilla CS 1.6
// klijentu, bez ikakvog client moda):
//   - assets: sprites/csgo_xh/sheet_<boja>.spr (240x192 ALPHATEST, 5x4 grid
//     48x48 celija = 20 stilova) + 160 HUD manifesta sprites/csgo_xh/mNN_boja.txt
//     (weapon_*.txt format; "zoom" i "zoom_autoaim" pokazuju na celiju stila).
//     Manifesti i sheetovi se salju klijentu preko FastDL-a (precache_generic).
//   - plugin hvata odlaznu WeaponList poruku i menja ime oruzja u ime naseg
//     manifesta (osim za snajpere: awp/scout/g3sg1/sg550 zadrzavaju standardni
//     scope). Klijent tada ucita nas HUD layout.
//   - FOV se drzi na 89 (za ne-snajpere) pa klijent crta "zoom" HUD sprite
//     (nas crosshair) na centru ekrana; native crosshair je ugasen sa
//     "crosshair 0". Na snajperima vraca se FOV 90 i standardni scope.
//   - "Native CS 1.6" stavka vraca standardni HUD + cl_crosshair_* cvari.
//
// nVault format: "v6 <style> <color>"
//   style 0..19 = pro stil, 20 = native CS 1.6 crosshair

#include <amxmodx>
#include <cstrike>
#include <nvault>

#define PLUGIN  "CS:GO Crosshair"
#define VERSION "6.0"
#define AUTHOR  "Gligorije (custom)"

#define TASK_SYNC   8400

#define STYLE_MAX    20
#define STYLE_NATIVE STYLE_MAX
#define COLOR_MAX    8

#define MAX_WPN 30

new const g_szStyleName[STYLE_MAX][] = {
    "ZywOo", "donk", "ropz", "m0NESY", "sh1ro",
    "molodoy", "flameZ", "frozen", "KSCERATO", "Spinx",
    "Twistzz", "mezii", "Senzu", "XANTARES", "YEKINDAR",
    "xertioN", "torzsi", "NiKo", "iM", "b1t"
};

// Default boja za svaki stil (kao na pro preview-u; korisnik posle moze da menja).
new const g_iStyleColor[STYLE_MAX] = {
    0, 2, 2, 5, 2,
    0, 5, 2, 5, 2,
    2, 5, 2, 2, 2,
    3, 2, 2, 5, 2
};

new const g_szColorName[COLOR_MAX][] = {
    "Bela", "Crvena", "Zelena", "Plava", "Zuta", "Cyan", "Sky", "Narandzasta"
};

new const g_szSpriteColor[COLOR_MAX][] = {
    "white", "red", "green", "blue", "yellow", "cyan", "sky", "orange"
};

new const g_iNativeColor[COLOR_MAX][3] = {
    {255, 255, 255},
    {255,  64,  64},
    { 70, 255,  70},
    { 80, 140, 255},
    {255, 255,  70},
    { 60, 255, 255},
    {130, 210, 255},
    {255, 155,  50}
};

// Standardni HUD podaci po CSW weapon id-u (isto kao u CSGO Classy Covert):
// primAmmoID, primMax, secAmmoID, secMax, slotID, numberInSlot, weaponIDbyte, flags
new const g_szWpnName[MAX_WPN + 1][] = {
    "", "weapon_p228", "", "weapon_scout", "weapon_hegrenade", "weapon_xm1014",
    "weapon_c4", "weapon_mac10", "weapon_aug", "weapon_smokegrenade", "weapon_elite",
    "weapon_fiveseven", "weapon_ump45", "weapon_sg550", "weapon_galil", "weapon_famas",
    "weapon_usp", "weapon_glock18", "weapon_awp", "weapon_mp5navy", "weapon_m249",
    "weapon_m3", "weapon_m4a1", "weapon_tmp", "weapon_g3sg1", "weapon_flashbang",
    "weapon_deagle", "weapon_sg552", "weapon_ak47", "weapon_knife", "weapon_p90"
};

new const g_iWpnHud[MAX_WPN + 1][8] = {
    {  0,   0,   0,   0,  0,  0,  0,  0 },
    {  9,  52,  -1,  -1,  1,  3,  1,  0 },   // p228
    {  0,   0,   0,   0,  0,  0,  0,  0 },
    {  2,  90,  -1,  -1,  0,  9,  3,  0 },   // scout
    { 12,   1,  -1,  -1,  3,  1,  4, 24 },   // hegrenade
    {  5,  32,  -1,  -1,  0, 12,  5,  0 },   // xm1014
    { 14,   1,  -1,  -1,  4,  3,  6, 24 },   // c4
    {  6, 100,  -1,  -1,  0, 13,  7,  0 },   // mac10
    {  4,  90,  -1,  -1,  0, 14,  8,  0 },   // aug
    { 13,   1,  -1,  -1,  3,  3,  9, 24 },   // smokegrenade
    { 10, 120,  -1,  -1,  1,  5, 10,  0 },   // elite
    {  7, 100,  -1,  -1,  1,  6, 11,  0 },   // fiveseven
    {  6, 100,  -1,  -1,  0, 15, 12,  0 },   // ump45
    {  4,  90,  -1,  -1,  0, 16, 13,  0 },   // sg550
    {  4,  90,  -1,  -1,  0, 17, 14,  0 },   // galil
    {  4,  90,  -1,  -1,  0, 18, 15,  0 },   // famas
    {  6, 100,  -1,  -1,  1,  4, 16,  0 },   // usp
    { 10, 120,  -1,  -1,  1,  2, 17,  0 },   // glock18
    {  1,  30,  -1,  -1,  0,  2, 18,  0 },   // awp
    { 10, 120,  -1,  -1,  0,  7, 19,  0 },   // mp5navy
    {  3, 200,  -1,  -1,  0,  4, 20,  0 },   // m249
    {  5,  32,  -1,  -1,  0,  5, 21,  0 },   // m3
    {  4,  90,  -1,  -1,  0,  6, 22,  0 },   // m4a1
    { 10, 120,  -1,  -1,  0, 11, 23,  0 },   // tmp
    {  2,  90,  -1,  -1,  0,  3, 24,  0 },   // g3sg1
    { 11,   2,  -1,  -1,  3,  2, 25, 24 },   // flashbang
    {  8,  35,  -1,  -1,  1,  1, 26,  0 },   // deagle
    {  4,  90,  -1,  -1,  0, 10, 27,  0 },   // sg552
    {  2,  90,  -1,  -1,  0,  1, 28,  0 },   // ak47
    { -1,  -1,  -1,  -1,  2,  1, 29,  0 },   // knife
    {  7, 100,  -1,  -1,  0,  8, 30,  0 }    // p90
};

new g_iStyle[33];
new g_iColorIdx[33];
new g_iLastWpn[33];
new bool:g_bApplied[33];     // sprite rezim aktivan (blokira engine WeaponList/CurWeapon)
new bool:g_bSending[33];     // upravo saljemo nasu WeaponList/CurWeapon poruku

// Debug (privremeno, dok ne proradi crosshair)
new g_iDbgSync[33];
new g_iDbgHookWl[33];
new g_iDbgHookCw[33];

#define HUD_HIDE_CROSS ((1<<6) + (1<<1))
#define HUD_DRAW_CROSS (1<<7)

new g_msgWeaponList;
new g_msgSetFOV;
new g_msgCurWeapon;
new g_msgHideWeapon;

new g_Vault;
new g_pEnabled;
new g_szMap[32];

public plugin_cfg()
{
    get_mapname(g_szMap, charsmax(g_szMap));
}

// Na aimbotz trening mapi privremeno koristimo native crosshair (sprite rezim
// u sebi blokira engine CurWeapon poruke, sto bi pokvarilo infinite ammo iz
// yapb_aim_botz plugina).
stock bool:IsAimbotzMap()
{
    return equali(g_szMap, "aimbotz") ? true : false;
}

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    register_clcmd("say /crosshair", "CmdMenu");
    register_clcmd("say_team /crosshair", "CmdMenu");
    register_clcmd("say /ch", "CmdMenu");
    register_clcmd("say /cross", "CmdMenu");

    g_Vault = nvault_open("csgo_crosshair_sprite");
    g_pEnabled = register_cvar("csgo_crosshair_enabled", "1");

    g_msgWeaponList = get_user_msgid("WeaponList");
    g_msgSetFOV = get_user_msgid("SetFOV");
    g_msgCurWeapon = get_user_msgid("CurWeapon");
    g_msgHideWeapon = get_user_msgid("HideWeapon");

    register_message(g_msgWeaponList, "Hook_WeaponList");
    register_message(g_msgCurWeapon, "Hook_CurWeapon");

    register_event("CurWeapon", "Event_CurWeapon", "be", "1=1");
    register_event("ResetHUD", "Event_ResetHUD", "be");

    for (new i = 1; i <= 32; i++)
    {
        SetDefaults(i);
        g_iLastWpn[i] = -1;
        g_bApplied[i] = false;
    }

    server_print("[Crosshair] v%s loaded (HUD manifest: %d pro stilova x %d boja + native fallback)", VERSION, STYLE_MAX, COLOR_MAX);
}

public plugin_precache()
{
    new path[128];

    for (new c = 0; c < COLOR_MAX; c++)
    {
        formatex(path, charsmax(path), "sprites/csgo_xh/sheet_%s.spr", g_szSpriteColor[c]);
        precache_generic(path);

        for (new s = 0; s < STYLE_MAX; s++)
        {
            formatex(path, charsmax(path), "sprites/csgo_xh/m%02d_%s.txt", s + 1, g_szSpriteColor[c]);
            precache_generic(path);
        }
    }
}

public plugin_natives()
{
    register_native("csgo_crosshair_open_menu", "_csgo_crosshair_open_menu", 1);
}

public _csgo_crosshair_open_menu(plugin, params)
{
    new id = get_param(1);

    if (is_user_connected(id))
        CmdMenu(id);

    return 1;
}

public plugin_end()
{
    if (g_Vault != INVALID_HANDLE)
        nvault_close(g_Vault);
}

public client_putinserver(id)
{
    g_iLastWpn[id] = -1;
    g_bApplied[id] = false;
    g_iDbgSync[id] = 0;
    g_iDbgHookWl[id] = 0;
    g_iDbgHookCw[id] = 0;

    if (is_user_bot(id) || is_user_hltv(id))
        return;

    new uname[32];
    get_user_name(id, uname, charsmax(uname));
    log_to_file("xh-debug.log", "[connect] id=%d name=%s", id, uname);

    SetDefaults(id);
    LoadSettings(id);
    set_task(1.0, "Task_Sync", id + TASK_SYNC);
}

public client_disconnected(id)
{
    SaveSettings(id);
    remove_task(id + TASK_SYNC);
    g_iLastWpn[id] = -1;
    g_bApplied[id] = false;
}

public Task_Sync(taskid)
{
    new id = taskid - TASK_SYNC;

    if (is_user_connected(id))
        SyncWeapon(id, true);
}

public Event_ResetHUD(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    g_iLastWpn[id] = -1;
    g_bApplied[id] = false;
    remove_task(id + TASK_SYNC);
    set_task(0.3, "Task_Sync", id + TASK_SYNC);
}

public Event_CurWeapon(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    new w = get_user_weapon(id);

    // Kao u Covert-u: u sprite rezimu re-sinhronizujemo HUD na svaki CurWeapon
    // event (promena oruzja, pucanj, reload...), jer smo blokirali engine
    // WeaponList/CurWeapon poruke.
    if (w != g_iLastWpn[id] || (g_iStyle[id] != STYLE_NATIVE && get_pcvar_num(g_pEnabled) && !IsAimbotzMap()))
    {
        g_iLastWpn[id] = w;
        SyncWeapon(id, false);
    }
}

stock SetDefaults(id)
{
    g_iStyle[id]    = 0;                        // ZywOo
    g_iColorIdx[id] = g_iStyleColor[0];         // bela
}

stock bool:IsSniperWeapon(w)
{
    return (w == CSW_AWP || w == CSW_SCOUT || w == CSW_G3SG1 || w == CSW_SG550);
}

stock GetManifestName(id, buf[], len)
{
    formatex(buf, len, "csgo_xh/m%02d_%s", g_iStyle[id] + 1, g_szSpriteColor[g_iColorIdx[id]]);
}

stock Msg_SetFOV(id, fovDeg)
{
    if (g_iDbgSync[id] > 0)
    {
        g_iDbgSync[id]--;
        log_to_file("xh-debug.log", "[send FOV] id=%d fov=%d", id, fovDeg);
    }

    message_begin(MSG_ONE, g_msgSetFOV, _, id);
    write_byte(fovDeg);
    message_end();
}

stock Msg_CurWeapon(id, active, weaponByte, clip)
{
    if (g_iDbgSync[id] > 0)
    {
        g_iDbgSync[id]--;
        log_to_file("xh-debug.log", "[send CW] id=%d active=%d wb=%d clip=%d sending=%d", id, active, weaponByte, clip, g_bSending[id]);
    }

    new bool:oldSending = g_bSending[id];
    g_bSending[id] = true;

    message_begin(MSG_ONE, g_msgCurWeapon, _, id);
    write_byte(active);
    write_byte(weaponByte);
    write_byte(clip);
    message_end();

    g_bSending[id] = oldSending;
}

// Kao u Covert-u: HideWeapon flagovi za sakrivanje native crosshaira.
stock HideNormalCrosshair(id, bool:hide)
{
    message_begin(MSG_ONE, g_msgHideWeapon, _, id);
    write_byte(hide ? HUD_HIDE_CROSS : HUD_DRAW_CROSS);
    message_end();
}

stock SendWeaponList(id, const name[])
{
    new w = get_user_weapon(id);

    if (w < 1 || w > MAX_WPN)
        return;

    if (g_iDbgSync[id] > 0)
    {
        g_iDbgSync[id]--;
        log_to_file("xh-debug.log", "[send WL] id=%d w=%d name=%s a1=%d a2=%d a3=%d a4=%d slot=%d id=%d flags=%d sending=%d",
            id, w, name, g_iWpnHud[w][0], g_iWpnHud[w][1], g_iWpnHud[w][2], g_iWpnHud[w][3], g_iWpnHud[w][4], 2, g_iWpnHud[w][7], g_bSending[id]);
    }

    new bool:oldSending = g_bSending[id];
    g_bSending[id] = true;

    message_begin(MSG_ONE, g_msgWeaponList, _, id);
    write_string(name);
    write_byte(g_iWpnHud[w][0]);
    write_byte(g_iWpnHud[w][1]);
    write_byte(g_iWpnHud[w][2]);
    write_byte(g_iWpnHud[w][3]);
    write_byte(g_iWpnHud[w][4]);
    write_byte(0);
    write_byte(2);      // CSW_SHIELD placeholder (kao u Covert-u)
    write_byte(g_iWpnHud[w][7]);
    message_end();

    g_bSending[id] = oldSending;
}

// Vrati standardni HUD manifest + normalan FOV (za native rezim, disable, snajpere).
stock RestoreStandardHud(id, w, bool:force)
{
    if (!g_bApplied[id] && !force)
        return;

    if (w >= 1 && w <= MAX_WPN)
        SendWeaponList(id, g_szWpnName[w]);

    Msg_SetFOV(id, 90);
    g_bApplied[id] = false;
}

stock SyncWeapon(id, bool:force)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    new clip, ammo;
    new w = get_user_weapon(id, clip, ammo);

    if (w < 1 || w > MAX_WPN)
        return;

    if (force || g_iDbgSync[id] < 12)
    {
        if (force)
            g_iDbgSync[id] = 12;

        log_to_file("xh-debug.log", "[Sync] id=%d force=%d w=%d clip=%d style=%d color=%d applied=%d", id, force, w, clip, g_iStyle[id], g_iColorIdx[id], g_bApplied[id]);
    }

    g_iLastWpn[id] = w;

    if (!get_pcvar_num(g_pEnabled))
    {
        RestoreStandardHud(id, w, force);
        HideNormalCrosshair(id, false);
        client_cmd(id, "crosshair 1");
        g_bApplied[id] = false;
        return;
    }

    if (g_iStyle[id] == STYLE_NATIVE || IsAimbotzMap())
    {
        RestoreStandardHud(id, w, force);
        HideNormalCrosshair(id, false);

        client_cmd(id, "crosshair 1");
        client_cmd(id, "cl_crosshair_color ^"%d %d %d^"",
            g_iNativeColor[g_iColorIdx[id]][0],
            g_iNativeColor[g_iColorIdx[id]][1],
            g_iNativeColor[g_iColorIdx[id]][2]);
        client_cmd(id, "cl_crosshair_size ^"small^"");
        client_cmd(id, "cl_crosshair_translucent 0");
        client_cmd(id, "cl_dynamiccrosshair 0");
        g_bApplied[id] = false;
        return;
    }

    // Sprite (HUD manifest) crosshair: sakrij native proceduralni crosshair
    // (HideWeapon flag + crosshair 0). Engine WeaponList/CurWeapon poruke su
    // blokirane u Hook_WeaponList / Hook_CurWeapon dok je g_bApplied aktivan;
    // mi saljemo sopstvene (kao CSGO Classy Covert).
    client_cmd(id, "crosshair 0");
    HideNormalCrosshair(id, true);

    if (IsSniperWeapon(w))
    {
        // Snajperi: standardni manifest (scope) pod HUD id-om 2 + sinhronizacija.
        SendWeaponList(id, g_szWpnName[w]);
        Msg_CurWeapon(id, 1, 2, clip);
        g_bApplied[id] = true;
        return;
    }

    // Ne-snajper: nas HUD manifest + Covert redosled poruka:
    // WeaponList(manifest) -> SetFOV(89) -> CurWeapon(1, 2, clip) -> SetFOV(90)
    new manifest[64];
    GetManifestName(id, manifest, charsmax(manifest));

    SendWeaponList(id, manifest);
    Msg_SetFOV(id, 89);
    Msg_CurWeapon(id, 1, 2, clip);
    Msg_SetFOV(id, 90);
    g_bApplied[id] = true;
}

stock bool:ShouldBlockEngineHud(id)
{
    if (id < 1 || id > 32 || !is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return false;

    if (!get_pcvar_num(g_pEnabled) || g_iStyle[id] == STYLE_NATIVE || IsAimbotzMap())
        return false;

    if (g_bSending[id])
        return false;

    return true;
}

// Blokira engine WeaponList poruke u sprite rezimu (mi saljemo svoje).
public Hook_WeaponList(msgid, dest, id)
{
    new block = ShouldBlockEngineHud(id) ? 1 : 0;

    if (id >= 1 && id <= 32 && g_iDbgHookWl[id] < 25)
    {
        g_iDbgHookWl[id]++;
        new nm[64];
        get_msg_arg_string(1, nm, charsmax(nm));
        log_to_file("xh-debug.log", "[hook WL] id=%d dest=%d sending=%d applied=%d block=%d name='%s'", id, dest, g_bSending[id], g_bApplied[id], block, nm);
    }

    if (block)
        return PLUGIN_HANDLED;

    return PLUGIN_CONTINUE;
}

// Blokira engine CurWeapon poruke u sprite rezimu (mi saljemo svoje sa HUD id 2).
public Hook_CurWeapon(msgid, dest, id)
{
    new block = ShouldBlockEngineHud(id) ? 1 : 0;

    if (id >= 1 && id <= 32 && g_iDbgHookCw[id] < 25)
    {
        g_iDbgHookCw[id]++;
        log_to_file("xh-debug.log", "[hook CW] id=%d dest=%d sending=%d applied=%d block=%d a1=%d a2=%d a3=%d", id, dest, g_bSending[id], g_bApplied[id], block, get_msg_arg_int(1), get_msg_arg_int(2), get_msg_arg_int(3));
    }

    if (block)
        return PLUGIN_HANDLED;

    return PLUGIN_CONTINUE;
}

public CmdMenu(id)
{
    if (!is_user_connected(id))
        return PLUGIN_HANDLED;

    ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

stock ShowMainMenu(id)
{
    new menu = menu_create("\yCS:GO Crosshair \r[v6]", "MainHandler");
    new text[128], styleName[32];

    if (g_iStyle[id] == STYLE_NATIVE)
        copy(styleName, charsmax(styleName), "Native CS 1.6");
    else
        formatex(styleName, charsmax(styleName), "%s", g_szStyleName[g_iStyle[id]]);

    formatex(text, charsmax(text), "\wCrosshair: \y%s \d[%d/%d]\w  \r>>", styleName, g_iStyle[id] + 1, STYLE_MAX + 1);
    menu_additem(menu, text, "0");

    formatex(text, charsmax(text), "\wBoja: \y%s", g_szColorName[g_iColorIdx[id]]);
    menu_additem(menu, text, "1");

    menu_additem(menu, "\wReset na default \d(ZywOo, bela)", "4");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
    menu_setprop(menu, MPROP_BACKNAME, "Nazad");
    menu_setprop(menu, MPROP_NEXTNAME, "Dalje");
    menu_display(id, menu);
}

public MainHandler(id, menu, item)
{
    if (item == MENU_EXIT)
    {
        menu_destroy(menu);
        return PLUGIN_HANDLED;
    }

    new data[4], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), _, _, callback);
    menu_destroy(menu);

    switch (str_to_num(data))
    {
        case 0:
        {
            ShowStyleMenu(id);
            return PLUGIN_HANDLED;
        }
        case 1:
        {
            ShowColorMenu(id);
            return PLUGIN_HANDLED;
        }
        case 4:
        {
            SetDefaults(id);
            client_print_color(id, print_chat, "^4[Crosshair]^1 Resetovano (ZywOo, bela).");
        }
    }

    SyncWeapon(id, true);
    SaveSettings(id);
    ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

stock ShowStyleMenu(id)
{
    new menu = menu_create("\yCrosshair stil \d(pro / native)", "StyleHandler");
    new text[96], num[4];

    for (new s = 0; s < STYLE_MAX; s++)
    {
        formatex(text, charsmax(text), "%s%s \d[%s]", (s == g_iStyle[id]) ? "\y> " : "\w", g_szStyleName[s], g_szColorName[g_iStyleColor[s]]);
        num_to_str(s, num, charsmax(num));
        menu_additem(menu, text, num);
    }

    formatex(text, charsmax(text), "%sNative CS 1.6 crosshair", (g_iStyle[id] == STYLE_NATIVE) ? "\y> " : "\w");
    num_to_str(STYLE_NATIVE, num, charsmax(num));
    menu_additem(menu, text, num);

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Nazad");
    menu_setprop(menu, MPROP_BACKNAME, "Prethodna");
    menu_setprop(menu, MPROP_NEXTNAME, "Sledeca");
    menu_display(id, menu);
}

public StyleHandler(id, menu, item)
{
    if (item == MENU_EXIT)
    {
        menu_destroy(menu);
        ShowMainMenu(id);
        return PLUGIN_HANDLED;
    }

    new data[8], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), _, _, callback);
    menu_destroy(menu);

    new style = str_to_num(data);

    if (style < 0 || style > STYLE_NATIVE)
        style = 0;

    g_iStyle[id] = style;

    if (style < STYLE_MAX)
        g_iColorIdx[id] = g_iStyleColor[style];   // pro default boja

    SyncWeapon(id, true);
    SaveSettings(id);
    ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

stock ShowColorMenu(id)
{
    new menu = menu_create("\yCrosshair boja", "ColorHandler");
    new text[64], num[4];

    for (new c = 0; c < COLOR_MAX; c++)
    {
        formatex(text, charsmax(text), "%s%s", (c == g_iColorIdx[id]) ? "\y> " : "\w", g_szColorName[c]);
        num_to_str(c, num, charsmax(num));
        menu_additem(menu, text, num);
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Nazad");
    menu_display(id, menu);
}

public ColorHandler(id, menu, item)
{
    if (item == MENU_EXIT)
    {
        menu_destroy(menu);
        ShowMainMenu(id);
        return PLUGIN_HANDLED;
    }

    new data[8], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), _, _, callback);
    menu_destroy(menu);

    new c = str_to_num(data);

    if (c < 0 || c >= COLOR_MAX)
        c = 0;

    g_iColorIdx[id] = c;

    SyncWeapon(id, true);
    SaveSettings(id);
    ShowMainMenu(id);

    return PLUGIN_HANDLED;
}

stock LoadSettings(id)
{
    if (g_Vault == INVALID_HANDLE)
        return;

    new key[35], val[64];

    get_user_authid(id, key, charsmax(key));

    if (!key[0])
        get_user_name(id, key, charsmax(key));

    if (!nvault_get(g_Vault, key, val, charsmax(val)))
        return;

    new t1[8], t2[8], t3[8], t4[8], t5[8];

    parse(val, t1, charsmax(t1), t2, charsmax(t2), t3, charsmax(t3), t4, charsmax(t4), t5, charsmax(t5));

    if (equal(t1, "v6"))
    {
        g_iStyle[id]    = clamp(str_to_num(t2), 0, STYLE_NATIVE);
        g_iColorIdx[id] = clamp(str_to_num(t3), 0, COLOR_MAX - 1);
    }
    else if (equal(t1, "v5"))
    {
        // v5 format: "v5 <style> <color> <size> <dynamic>"
        g_iStyle[id]    = clamp(str_to_num(t2), 0, STYLE_NATIVE);
        g_iColorIdx[id] = clamp(str_to_num(t3), 0, COLOR_MAX - 1);
    }
    else if (t1[0])
    {
        // stari v4 format: "<mode> <color> <size> <dynamic>" -> zadrzi boju, default stil
        g_iStyle[id] = 0;
        g_iColorIdx[id] = clamp(str_to_num(t2), 0, COLOR_MAX - 1);
    }
}

stock SaveSettings(id)
{
    if (g_Vault == INVALID_HANDLE || is_user_bot(id) || is_user_hltv(id))
        return;

    new key[35], val[64];

    get_user_authid(id, key, charsmax(key));

    if (!key[0])
        get_user_name(id, key, charsmax(key));

    formatex(val, charsmax(val), "v6 %d %d", g_iStyle[id], g_iColorIdx[id]);

    nvault_set(g_Vault, key, val);
}
