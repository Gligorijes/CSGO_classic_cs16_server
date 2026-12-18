// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// CS:GO Crosshair v7.3 - 20 pro stilova (HLTV Top 20) x 8 boja + native fallback.
//
// Radi na vanilla CS 1.6 klijentu, bez ikakvog client moda:
//   - assets: sprites/csgo_xh/sheet_<boja>.spr (256x256 ALPHATEST, 5x4 grid
//     48x48 celija = 20 stilova) + HUD manifesti sprites/csgo_xh/mNN_boja_v7.txt
//     (+ _he i _molo varijante; weapon_*.txt format; "zoom" i "zoom_autoaim"
//     pokazuju na celiju stila, _he nosi HE GRENADE ikonicu, _molo nosi
//     custom Molotov ikonicu). Sve ide preko FastDL-a (precache_generic).
//   - plugin salje WeaponList poruku sa stvarnim weapon id-om i imenom naseg
//     manifesta (osim za snajpere: awp/scout/g3sg1/sg550 zadrzavaju standardni
//     scope). Klijent tada ucita nas HUD layout za aktivno oruzje.
//   - FOV se drzi na 89 (za ne-snajpere) + HIDEHUD_CROSSHAIR sklanja CS
//     proceduralni crosshair, pa klijent crta "zoom" HUD sprite (nas crosshair)
//     na centru ekrana. Odlozena CurWeapon poruka postavlja zoom sprite.
//   - "Native CS 1.6" stavka vraca standardni HUD + cl_crosshair_* cvari.
//
// nVault format: "v6 <style> <color>"
//   style 0..19 = pro stil, 20 = native CS 1.6 crosshair

#include <amxmodx>
#include <cstrike>
#include <nvault>

native csgo_is_molotov_selected(id);

#define PLUGIN  "CS:GO Crosshair"
#define VERSION "7.4"
#define AUTHOR  "Gligorije (custom)"

#define TASK_SYNC   8400
#define TASK_MOLO_WATCH 8401
#define TASK_CW 8402
#define CW_REFRESH_DELAY 0.15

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
new bool:g_bApplied[33];     // custom HUD manifest + FOV 89 trenutno aktivni
new bool:g_bMolotovHud[33];  // poslednje stanje Molotov HUD manifesta

new g_msgWeaponList;
new g_msgSetFOV;
new g_msgCurWeapon;
new g_msgHideWeapon;

new g_Vault;
new g_pEnabled;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    register_clcmd("say /crosshair", "CmdMenu");
    register_clcmd("say_team /crosshair", "CmdMenu");
    register_clcmd("say /ch", "CmdMenu");
    register_clcmd("say /cross", "CmdMenu");

    // HE/Molotov HUD manifest imena su istovremeno i ime oruzja u WeaponList
    // poruci, pa klijent pri izboru granate iz HUD liste salje to ime kao
    // komandu - preusmeri ga na standardnu weapon_hegrenade komandu.
    new cmdname[64];

    for (new c = 0; c < COLOR_MAX; c++)
    {
        for (new s = 0; s < STYLE_MAX; s++)
        {
            formatex(cmdname, charsmax(cmdname), "csgo_xh/m%02d_%s_v7_he", s + 1, g_szSpriteColor[c]);
            register_clcmd(cmdname, "CmdSelectGrenade");
            formatex(cmdname, charsmax(cmdname), "csgo_xh/m%02d_%s_v7_molo", s + 1, g_szSpriteColor[c]);
            register_clcmd(cmdname, "CmdSelectGrenade");
        }
    }

    g_Vault = nvault_open("csgo_crosshair_sprite");
    g_pEnabled = register_cvar("csgo_crosshair_enabled", "1");

    g_msgWeaponList = get_user_msgid("WeaponList");
    g_msgSetFOV = get_user_msgid("SetFOV");
    g_msgCurWeapon = get_user_msgid("CurWeapon");
    g_msgHideWeapon = get_user_msgid("HideWeapon");

    register_message(g_msgSetFOV, "Hook_SetFOV");
    register_message(g_msgHideWeapon, "Hook_HideWeapon");

    register_event("CurWeapon", "Event_CurWeapon", "be", "1=1");
    register_event("ResetHUD", "Event_ResetHUD", "be");

    for (new i = 1; i <= 32; i++)
    {
        SetDefaults(i);
        g_iLastWpn[i] = -1;
        g_bApplied[i] = false;
        g_bMolotovHud[i] = false;
    }

    // HE <-> Molotov zamena (R) ne menja weapon id, pa CurWeapon event ne
    // stize; lagani watchdog osvezi HUD manifest cim se promeni izbor.
    set_task(0.25, "TaskMolotovHudWatch", TASK_MOLO_WATCH, .flags = "b");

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
            formatex(path, charsmax(path), "sprites/csgo_xh/m%02d_%s_v7.txt", s + 1, g_szSpriteColor[c]);
            precache_generic(path);

            formatex(path, charsmax(path), "sprites/csgo_xh/m%02d_%s_v7_molo.txt", s + 1, g_szSpriteColor[c]);
            precache_generic(path);

            formatex(path, charsmax(path), "sprites/csgo_xh/m%02d_%s_v7_he.txt", s + 1, g_szSpriteColor[c]);
            precache_generic(path);
        }
    }

    // Custom Molotov HUD weapon ikonica (320 + 640) za molotov manifeste.
    precache_generic("sprites/csgo_hud/molo_w.spr");
    precache_generic("sprites/csgo_hud/molo_w_hd.spr");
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
    g_bMolotovHud[id] = false;

    if (is_user_bot(id) || is_user_hltv(id))
        return;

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
    g_bMolotovHud[id] = false;
}

public Task_Sync(taskid)
{
    new id = taskid - TASK_SYNC;

    if (is_user_connected(id))
        SyncWeapon(id, true);
}

public TaskMolotovHudWatch()
{
    for (new id = 1; id <= MAX_PLAYERS; id++)
    {
        if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
            continue;

        new w = get_user_weapon(id);

        if (w < 1 || w > MAX_WPN)
            continue;

        new bool:nowMolo = (w == CSW_HEGRENADE && csgo_is_molotov_selected(id)) ? true : false;

        if (w != g_iLastWpn[id] || nowMolo != g_bMolotovHud[id])
            SyncWeapon(id, true);
    }
}

public Event_ResetHUD(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    // Ne resetuj g_iLastWpn/g_bApplied: SyncWeapon na osnovu njih vraca
    // standardno ime prethodno aktivnom oruzju ako je bilo preimenovano.
    remove_task(id + TASK_SYNC);
    set_task(0.3, "Task_Sync", id + TASK_SYNC);
}

public Event_CurWeapon(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    if (get_user_weapon(id) != g_iLastWpn[id])
        SyncWeapon(id, false);
}

// csgo_molotov plugin javi kad se promeni izabrana granata (HE <-> Molotov),
// da odmah ucitamo Molotov HUD manifest sa posebnom ikonicom.
public csgo_molotov_selected_changed(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    if (get_user_weapon(id) == CSW_HEGRENADE)
        SyncWeapon(id, false);
    else
        RefreshGrenadeHud(id);
}

public CmdSelectGrenade(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_HANDLED;

    engclient_cmd(id, "weapon_hegrenade");
    return PLUGIN_HANDLED;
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

stock bool:IsActiveMolotov(id)
{
    if (!is_user_connected(id) || get_user_weapon(id) != CSW_HEGRENADE)
        return false;

    return csgo_is_molotov_selected(id) ? true : false;
}

stock GetManifestName(id, buf[], len)
{
    if (IsActiveMolotov(id))
        formatex(buf, len, "csgo_xh/m%02d_%s_v7_molo", g_iStyle[id] + 1, g_szSpriteColor[g_iColorIdx[id]]);
    else if (get_user_weapon(id) == CSW_HEGRENADE)
        formatex(buf, len, "csgo_xh/m%02d_%s_v7_he", g_iStyle[id] + 1, g_szSpriteColor[g_iColorIdx[id]]);
    else
        formatex(buf, len, "csgo_xh/m%02d_%s_v7", g_iStyle[id] + 1, g_szSpriteColor[g_iColorIdx[id]]);
}

stock Msg_SetFOV(id, fovDeg)
{
    message_begin(MSG_ONE, g_msgSetFOV, _, id);
    write_byte(fovDeg);
    message_end();
}

stock Msg_SetHideCrosshair(id, bool:hide)
{
    message_begin(MSG_ONE, g_msgHideWeapon, _, id);
    write_byte(hide ? 64 : 0);      // HIDEHUD_CROSSHAIR (1<<6)
    message_end();
}

stock Msg_SendCurWeapon(id, w)
{
    new clip, ammo;
    get_user_weapon(id, clip, ammo);

    message_begin(MSG_ONE, g_msgCurWeapon, _, id);
    write_byte(1);                  // state = active
    write_byte(w);
    write_byte(clip);
    message_end();
}

// Salje WeaponList za tacno zadato oruzje (wpn) sa HUD podacima iz tabele i
// zadatim imenom manifesta (stock weapon_* ili nas csgo_xh/mNN_*_v7[_molo]).
stock SendWeaponList(id, wpn, const name[])
{
    if (wpn < 1 || wpn > MAX_WPN)
        return;

    message_begin(MSG_ONE, g_msgWeaponList, _, id);
    write_string(name);
    write_byte(g_iWpnHud[wpn][0]);
    write_byte(g_iWpnHud[wpn][1]);
    write_byte(g_iWpnHud[wpn][2]);
    write_byte(g_iWpnHud[wpn][3]);
    write_byte(g_iWpnHud[wpn][4]);
    write_byte(g_iWpnHud[wpn][5]);
    write_byte(g_iWpnHud[wpn][6]);
    write_byte(g_iWpnHud[wpn][7]);
    message_end();
}

stock QueueCurWeaponRefresh(id, w)
{
    // Odmah + kratko odlozeno: klijent u istom frejmu mozda jos nije primenio
    // novi FOV, pa druga poruka posle CW_REFRESH_DELAY osigurava zoom sprite.
    Msg_SendCurWeapon(id, w);
    remove_task(id + TASK_CW);
    set_task(CW_REFRESH_DELAY, "Task_RefreshCW", id + TASK_CW);
}

// Odrzava HUD manifest za grenade slot (HE / Molotov ikonica) u skladu sa
// trenutnim stilom, bojom i izabranom granatom (i dok granata nije aktivna).
stock RefreshGrenadeHud(id)
{
    new buf[64];

    if (!get_pcvar_num(g_pEnabled) || g_iStyle[id] == STYLE_NATIVE)
    {
        SendWeaponList(id, CSW_HEGRENADE, g_szWpnName[CSW_HEGRENADE]);
        return;
    }

    if (csgo_is_molotov_selected(id))
        formatex(buf, charsmax(buf), "csgo_xh/m%02d_%s_v7_molo", g_iStyle[id] + 1, g_szSpriteColor[g_iColorIdx[id]]);
    else
        formatex(buf, charsmax(buf), "csgo_xh/m%02d_%s_v7_he", g_iStyle[id] + 1, g_szSpriteColor[g_iColorIdx[id]]);

    SendWeaponList(id, CSW_HEGRENADE, buf);
}

// Vrati standardni HUD manifest + normalan FOV (za native rezim, disable, snajpere).
stock RestoreStandardHud(id, w)
{
    if (w < 1 || w > MAX_WPN)
        return;

    SendWeaponList(id, w, g_szWpnName[w]);
    Msg_SetHideCrosshair(id, false);
    Msg_SetFOV(id, 90);
    QueueCurWeaponRefresh(id, w);
    g_bApplied[id] = false;
}

stock SyncWeapon(id, bool:force)
{
    #pragma unused force

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    new w = get_user_weapon(id);

    if (w < 1 || w > MAX_WPN)
        return;

    // Ako je prethodno aktivno oruzje bilo preimenovano u nas manifest, vrati
    // mu standardno ime da klijentski izbor oruzja (slot tasteri / HUD meni)
    // i dalje salje ispravnu weapon_* komandu serveru.
    new prev = g_iLastWpn[id];

    if (prev >= 1 && prev <= MAX_WPN && prev != w && prev != CSW_HEGRENADE && g_bApplied[id])
        SendWeaponList(id, prev, g_szWpnName[prev]);

    g_iLastWpn[id] = w;
    g_bMolotovHud[id] = (w == CSW_HEGRENADE && csgo_is_molotov_selected(id)) ? true : false;

    // Grenade slot uvek nosi aktuelni HE/Molotov HUD manifest (i kad nije aktiv).
    if (w != CSW_HEGRENADE)
        RefreshGrenadeHud(id);

    if (!get_pcvar_num(g_pEnabled))
    {
        RestoreStandardHud(id, w);
        client_cmd(id, "crosshair 1");
        return;
    }

    if (g_iStyle[id] == STYLE_NATIVE)
    {
        RestoreStandardHud(id, w);

        client_cmd(id, "crosshair 1");
        client_cmd(id, "cl_crosshair_color ^"%d %d %d^"",
            g_iNativeColor[g_iColorIdx[id]][0],
            g_iNativeColor[g_iColorIdx[id]][1],
            g_iNativeColor[g_iColorIdx[id]][2]);
        client_cmd(id, "cl_crosshair_size ^"small^"");
        client_cmd(id, "cl_crosshair_translucent 0");
        client_cmd(id, "cl_dynamiccrosshair 0");

        return;
    }

    if (IsSniperWeapon(w))
    {
        // Snajperi zadrzavaju standardni scope i proceduralni crosshair.
        RestoreStandardHud(id, w);
        client_cmd(id, "crosshair 1");
        return;
    }

    // Ne-snajper: nas HUD manifest sa "zoom" celijom + FOV 89 -> klijent
    // crta nas crosshair sprite na centru ekrana. HIDEHUD_CROSSHAIR sklanja
    // CS proceduralni crosshair (a "crosshair 1" drzi static/zoom sprite
    // ukljucenim), pa QueueCurWeaponRefresh postavlja nas zoom sprite.
    new manifest[64];
    GetManifestName(id, manifest, charsmax(manifest));

    SendWeaponList(id, w, manifest);
    Msg_SetHideCrosshair(id, true);
    Msg_SetFOV(id, 89);
    client_cmd(id, "crosshair 1");
    QueueCurWeaponRefresh(id, w);
    g_bApplied[id] = true;
}

public Task_RefreshCW(taskid)
{
    new id = taskid - TASK_CW;

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    Msg_SendCurWeapon(id, get_user_weapon(id));
}

// Sprjecava da engine vrati FOV na 90 dok je aktivan HUD crosshair na ne-snajperu
// (FOV 89 drzi klijent u "zoom" stanju u kom crta nas zoom sprite).
public Hook_SetFOV(msgid, dest, id)
{
    if (id < 1 || id > 32 || !is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_CONTINUE;

    if (!get_pcvar_num(g_pEnabled) || g_iStyle[id] == STYLE_NATIVE)
        return PLUGIN_CONTINUE;

    new fov = get_msg_arg_int(1);

    if (fov == 90 && !IsSniperWeapon(get_user_weapon(id)))
        set_msg_arg_int(1, get_msg_argtype(1), 89);

    return PLUGIN_CONTINUE;
}

// Sacuvaj HIDEHUD_CROSSHAIR bit i u serverovim HideWeapon porukama dok je
// aktivan nas crosshair (npr. kada server posalje HideWeapon zbog blica).
public Hook_HideWeapon(msgid, dest, id)
{
    if (id < 1 || id > 32 || !is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_CONTINUE;

    if (!g_bApplied[id] || !is_user_alive(id))
        return PLUGIN_CONTINUE;

    if (!get_pcvar_num(g_pEnabled) || g_iStyle[id] == STYLE_NATIVE || IsSniperWeapon(get_user_weapon(id)))
        return PLUGIN_CONTINUE;

    new flags = get_msg_arg_int(1);
    if (!(flags & 64))
        set_msg_arg_int(1, get_msg_argtype(1), flags | 64);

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
