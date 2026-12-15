// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// CS:GO Crosshair v5.0 — 20 pro stilova (HLTV Top 20) x 8 boja + velicina + native fallback.
//
// Sprite mode: jedan env_sprite po igracu (sakriven od ostalih preko FM_AddToFullPack),
// model = sprites/csgo_xh/c_<boja>.spr (128x128, ALPHATEST, 20 frame-ova = 20 stilova).
// Stil se bira preko pev_frame (0..19), boja preko fajla, velicina preko pev_scale.
// Zasto ne TE_SPRITE? TE_SPRITE uvek crta frame 0, pa bi trebalo 160 zasebnih .spr
// fajlova (20 stilova x 8 boja) = +144 precache modela -> rusilo bi 512 limit na
// velikim CS:GO mapama. Ovako se precache-uje samo 8 fajlova.
//
// nVault format: "v5 <style> <color> <size> <dynamic>"
//   style   0..19 = pro stil, 20 = native CS 1.6 crosshair
//   color   0..7  (bela, crvena, zelena, plava, zuta, cyan, sky, narandzasta)
//   size    0..2  (mala 0.8x, srednja 1.0x, velika 1.3x)
//   dynamic 0/1   (scale raste sa brzinom kretanja)

#include <amxmodx>
#include <fakemeta>
#include <engine>
#include <cstrike>
#include <hamsandwich>
#include <nvault>

#define PLUGIN  "CS:GO Crosshair"
#define VERSION "5.0"
#define AUTHOR  "Gligorije (custom)"

#define TASK_DRAW   8400
#define TASK_APPLY  8410

#define DRAW_RATE   0.03

#define STYLE_MAX   20
#define STYLE_NATIVE STYLE_MAX
#define COLOR_MAX   8
#define SIZE_MAX    3

#define XH_CLASSNAME "csgo_xh_spr"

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

new const g_szSizeName[SIZE_MAX][] = { "Mala", "Srednja", "Velika" };
new const g_szNativeSize[SIZE_MAX][] = { "small", "medium", "large" };
new const Float:g_fSizeMul[SIZE_MAX] = { 0.8, 1.0, 1.3 };

new g_iStyle[33];
new g_iColorIdx[33];
new g_iSize[33];
new bool:g_bDynamic[33];

new g_iEnt[33];
new g_iEntColor[33];

new g_Vault;
new g_pEnabled;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    register_clcmd("say /crosshair", "CmdMenu");
    register_clcmd("say_team /crosshair", "CmdMenu");
    register_clcmd("say /ch", "CmdMenu");
    register_clcmd("say /cross", "CmdMenu");

    RegisterHam(Ham_Spawn, "player", "Ham_Spawn_Post", 1);
    register_forward(FM_AddToFullPack, "Fwd_AddToFullPack", 1);

    g_Vault = nvault_open("csgo_crosshair_sprite");
    g_pEnabled = register_cvar("csgo_crosshair_enabled", "1");

    for (new i = 1; i <= 32; i++)
        SetDefaults(i);

    server_print("[Crosshair] v%s loaded (%d pro stilova x %d boja + native fallback)", VERSION, STYLE_MAX, COLOR_MAX);
}

public plugin_precache()
{
    new path[128];

    for (new c = 0; c < COLOR_MAX; c++)
    {
        formatex(path, charsmax(path), "sprites/csgo_xh/c_%s.spr", g_szSpriteColor[c]);
        precache_model(path);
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
    g_iEnt[id] = 0;

    if (is_user_bot(id) || is_user_hltv(id))
        return;

    SetDefaults(id);
    LoadSettings(id);
    set_task(1.0, "Task_Apply", id + TASK_APPLY);
}

public client_disconnected(id)
{
    SaveSettings(id);
    StopDraw(id);
    KillCrosshairEnt(id);
    remove_task(id + TASK_APPLY);
}

public Task_Apply(taskid)
{
    new id = taskid - TASK_APPLY;

    if (is_user_connected(id))
        ApplySettings(id);
}

public Ham_Spawn_Post(id)
{
    if (!is_user_alive(id) || is_user_bot(id) || is_user_hltv(id))
        return HAM_IGNORED;

    set_task(0.2, "Task_Apply", id + TASK_APPLY);

    return HAM_IGNORED;
}

stock SetDefaults(id)
{
    g_iStyle[id]    = 0;                        // ZywOo
    g_iColorIdx[id] = g_iStyleColor[0];         // bela
    g_iSize[id]     = 1;                        // srednja
    g_bDynamic[id]  = false;                    // pro stilovi su static
}

stock ApplySettings(id)
{
    if (!is_user_connected(id))
        return;

    if (!get_pcvar_num(g_pEnabled))
    {
        StopDraw(id);
        client_cmd(id, "crosshair 1");
        return;
    }

    if (g_iStyle[id] == STYLE_NATIVE)
    {
        StopDraw(id);

        client_cmd(id, "crosshair 1");
        client_cmd(id, "cl_crosshair_color ^"%d %d %d^"",
            g_iNativeColor[g_iColorIdx[id]][0],
            g_iNativeColor[g_iColorIdx[id]][1],
            g_iNativeColor[g_iColorIdx[id]][2]);
        client_cmd(id, "cl_crosshair_size ^"%s^"", g_szNativeSize[g_iSize[id]]);
        client_cmd(id, "cl_crosshair_translucent 0");
        client_cmd(id, "cl_dynamiccrosshair %d", g_bDynamic[id] ? 1 : 0);

        return;
    }

    client_cmd(id, "crosshair 0");

    if (is_user_alive(id))
        StartDraw(id);
    else
        KillCrosshairEnt(id);
}

stock StartDraw(id)
{
    remove_task(id + TASK_DRAW);
    set_task(DRAW_RATE, "Task_Draw", id + TASK_DRAW, _, _, "b");
}

stock StopDraw(id)
{
    remove_task(id + TASK_DRAW);
    KillCrosshairEnt(id);
}

public Task_Draw(taskid)
{
    new id = taskid - TASK_DRAW;

    if (!is_user_connected(id) || !is_user_alive(id) || !get_pcvar_num(g_pEnabled) || g_iStyle[id] == STYLE_NATIVE)
    {
        KillCrosshairEnt(id);
        return;
    }

    if (cs_get_user_zoom(id) > 1)
    {
        KillCrosshairEnt(id);
        return;
    }

    DrawSpriteCrosshair(id);
}

stock EnsureCrosshairEnt(id)
{
    new color = g_iColorIdx[id];

    if (pev_valid(g_iEnt[id]) && g_iEntColor[id] == color)
    {
        set_pev(g_iEnt[id], pev_frame, float(g_iStyle[id]));
        return g_iEnt[id];
    }

    KillCrosshairEnt(id);

    new ent = engfunc(EngFunc_CreateNamedEntity, engfunc(EngFunc_AllocString, "env_sprite"));

    if (!pev_valid(ent))
        return 0;

    new path[128];
    formatex(path, charsmax(path), "sprites/csgo_xh/c_%s.spr", g_szSpriteColor[color]);

    set_pev(ent, pev_classname, XH_CLASSNAME);
    set_pev(ent, pev_owner, id);
    engfunc(EngFunc_SetModel, ent, path);
    set_pev(ent, pev_movetype, MOVETYPE_NONE);
    set_pev(ent, pev_solid, SOLID_NOT);
    set_pev(ent, pev_rendermode, kRenderTransAlpha);
    set_pev(ent, pev_renderamt, 255.0);
    // Custom (Gl) fix: bez eksplicitnog rendercolor-a env_sprite je dobijao
    // pogresan tint (crvenkast); bela boja + none fx = boja iz palete spr-a.
    static Float:whiteColor[3];
    whiteColor[0] = 255.0; whiteColor[1] = 255.0; whiteColor[2] = 255.0;
    set_pev(ent, pev_rendercolor, whiteColor);
    set_pev(ent, pev_renderfx, kRenderFxNone);
    set_pev(ent, pev_framerate, 0.0);
    set_pev(ent, pev_scale, 0.5);
    set_pev(ent, pev_spawnflags, 1);
    dllfunc(DLLFunc_Spawn, ent);
    set_pev(ent, pev_frame, float(g_iStyle[id]));

    g_iEnt[id] = ent;
    g_iEntColor[id] = color;

    return ent;
}

stock KillCrosshairEnt(id)
{
    new ent = g_iEnt[id];

    if (ent && pev_valid(ent))
        engfunc(EngFunc_RemoveEntity, ent);

    g_iEnt[id] = 0;
}

// Sakrij tudji crosshair sprite: svaki igrac vidi samo svoj.
public Fwd_AddToFullPack(es_handle, e, ent, host, hostflags, player, pSet)
{
    if (!player || !pev_valid(ent))
        return FMRES_IGNORED;

    static classname[16];

    pev(ent, pev_classname, classname, charsmax(classname));

    if (equal(classname, XH_CLASSNAME) && pev(ent, pev_owner) != host)
    {
        set_es(es_handle, ES_Effects, get_es(es_handle, ES_Effects) | EF_NODRAW);
    }

    return FMRES_IGNORED;
}

stock DrawSpriteCrosshair(id)
{
    static eye[3], aim[3];

    get_user_origin(id, eye, 1);   // eyes
    get_user_origin(id, aim, 3);   // aim end from eyes

    new dist = get_distance(eye, aim);

    if (dist < 32)
        dist = 512;

    if (dist > 512)
        dist = 512;

    static Float:angles[3], Float:fwd[3], Float:pos[3];

    pev(id, pev_v_angle, angles);
    angle_vector(angles, ANGLEVECTOR_FORWARD, fwd);

    // Malo ispred pogodjene tacke da sprite ne z-fightuje sa zidom.
    new Float:useDist = float(dist) - 1.0;

    if (useDist < 16.0)
        useDist = 16.0;

    pos[0] = eye[0] + fwd[0] * useDist;
    pos[1] = eye[1] + fwd[1] * useDist;
    pos[2] = eye[2] + fwd[2] * useDist;

    new ent = EnsureCrosshairEnt(id);

    if (!ent)
        return;

    // Konstanta velicina na ekranu: world size raste linearno sa distansom.
    // Custom (Gl) 2026-12-15: prva kalibracija (dist/800) je bila ~3x premala
    // u igri (ZywOo ~12px na 1080p); dist/250 daje ~40px za ZywOo (srednja).
    new Float:fScale = (useDist / 250.0) * g_fSizeMul[g_iSize[id]];

    if (g_bDynamic[id])
    {
        static Float:vel[3], Float:speed;

        pev(id, pev_velocity, vel);
        speed = floatsqroot(vel[0] * vel[0] + vel[1] * vel[1] + vel[2] * vel[2]);

        if (speed > 320.0)
            speed = 320.0;

        fScale *= (1.0 + speed / 800.0);
    }

    if (fScale < 0.05)
        fScale = 0.05;

    set_pev(ent, pev_origin, pos);
    set_pev(ent, pev_scale, fScale);
    set_pev(ent, pev_frame, float(g_iStyle[id]));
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
    new menu = menu_create("\yCS:GO Crosshair \r[v5]", "MainHandler");
    new text[128], styleName[32];

    if (g_iStyle[id] == STYLE_NATIVE)
        copy(styleName, charsmax(styleName), "Native CS 1.6");
    else
        formatex(styleName, charsmax(styleName), "%s", g_szStyleName[g_iStyle[id]]);

    formatex(text, charsmax(text), "\wCrosshair: \y%s \d[%d/%d]\w  \r>>", styleName, g_iStyle[id] + 1, STYLE_MAX + 1);
    menu_additem(menu, text, "0");

    formatex(text, charsmax(text), "\wBoja: \y%s", g_szColorName[g_iColorIdx[id]]);
    menu_additem(menu, text, "1");

    formatex(text, charsmax(text), "\wVelicina: \y%s", g_szSizeName[g_iSize[id]]);
    menu_additem(menu, text, "2");

    formatex(text, charsmax(text), "\wDynamic: %s", g_bDynamic[id] ? "\yON" : "\rOFF");
    menu_additem(menu, text, "3");

    menu_additem(menu, "\wReset na default \d(ZywOo, bela, srednja)", "4");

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
        case 2:
        {
            g_iSize[id] = (g_iSize[id] + 1) % SIZE_MAX;
        }
        case 3:
        {
            g_bDynamic[id] = !g_bDynamic[id];
        }
        case 4:
        {
            SetDefaults(id);
            client_print_color(id, print_chat, "^4[Crosshair]^1 Resetovano (ZywOo, bela, srednja).");
        }
    }

    ApplySettings(id);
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

    ApplySettings(id);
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

    ApplySettings(id);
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

    new t1[8], t2[8], t3[8], t4[8], t5[8], t6[8];

    parse(val, t1, charsmax(t1), t2, charsmax(t2), t3, charsmax(t3), t4, charsmax(t4), t5, charsmax(t5), t6, charsmax(t6));

    if (equal(t1, "v5"))
    {
        g_iStyle[id]    = clamp(str_to_num(t2), 0, STYLE_NATIVE);
        g_iColorIdx[id] = clamp(str_to_num(t3), 0, COLOR_MAX - 1);
        g_iSize[id]     = clamp(str_to_num(t4), 0, SIZE_MAX - 1);
        g_bDynamic[id]  = !!str_to_num(t5);
    }
    else
    {
        // Migracija sa starog v4 formata: "<mode> <color> <size> <dynamic>"
        // Zadrzavamo boju/velicinu/dynamic, stil ide na default (ZywOo).
        new oldColor = clamp(str_to_num(t2), 0, COLOR_MAX - 1);
        new oldSize = clamp(str_to_num(t3), 0, 1);

        if (t1[0])
        {
            g_iStyle[id] = 0;
            g_iColorIdx[id] = oldColor;
            g_iSize[id] = oldSize;   // 0 -> Mala, 1 -> Srednja
            g_bDynamic[id] = !!str_to_num(t4);
        }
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

    formatex(val, charsmax(val), "v5 %d %d %d %d",
        g_iStyle[id], g_iColorIdx[id], g_iSize[id], g_bDynamic[id] ? 1 : 0);

    nvault_set(g_Vault, key, val);
}
