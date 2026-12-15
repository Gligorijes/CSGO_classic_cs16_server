// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// CS:GO Crosshair — sprite mode + native fallback.
//
// Sprite mode crta postojeci csgo_crosshair_32/64 sprite na tacnu tacku
// nisanjenja (Origin_AimEndEyes) preko TE_SPRITE, samo za igraca (MSG_ONE).
// Zato je poravnat sa metcima, a izgleda kao pravi CS:GO crosshair umesto
// sitnog native krstica. Native mode ostaje fallback.

#include <amxmodx>
#include <fakemeta>
#include <engine>
#include <cstrike>
#include <hamsandwich>
#include <nvault>

#define PLUGIN  "CS:GO Crosshair"
#define VERSION "4.0"
#define AUTHOR  "Gligorije (custom)"

#define TASK_DRAW   8400
#define TASK_APPLY  8410

#define DRAW_RATE   0.03

#define MODE_SPRITE 0
#define MODE_NATIVE 1
#define MODE_MAX    2

#define COLOR_MAX 8
#define SIZE_MAX  2

new const g_szModeName[MODE_MAX][] = { "SPRITE", "NATIVE" };

new const g_szColorName[COLOR_MAX][] = {
    "Bela", "Crvena", "Zelena", "Plava", "Zuta", "Cyan", "Sky", "Narandzasta"
};

new const g_szSpriteColor[COLOR_MAX][] = {
    "white", "red", "green", "blue", "yellow", "cyan", "sky", "orange"
};

new const g_iNativeColor[COLOR_MAX][3] = {
    {255, 255, 255},
    {255,  40,  40},
    { 40, 255,  40},
    { 60, 140, 255},
    {255, 255,  40},
    { 40, 255, 255},
    {120, 200, 255},
    {255, 150,  40}
};

new const g_szSizeName[SIZE_MAX][] = { "32", "64" };
new const g_szNativeSize[SIZE_MAX][] = { "small", "large" };

new g_iSprite[COLOR_MAX][SIZE_MAX];

new g_iMode[33];
new g_iColorIdx[33];
new g_iSize[33];
new bool:g_bDynamic[33];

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

    g_Vault = nvault_open("csgo_crosshair_sprite");
    g_pEnabled = register_cvar("csgo_crosshair_enabled", "1");

    for (new i = 1; i <= 32; i++)
        SetDefaults(i);

    server_print("[Crosshair] v%s loaded (sprite + native fallback)", VERSION);
}

public plugin_precache()
{
    new path[128];

    for (new c = 0; c < COLOR_MAX; c++)
    {
        for (new s = 0; s < SIZE_MAX; s++)
        {
            formatex(path, charsmax(path), "sprites/csgo_crosshair_%s-%s.spr",
                s == 0 ? "32" : "64", g_szSpriteColor[c]);

            g_iSprite[c][s] = precache_model(path);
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
    g_iMode[id]     = MODE_SPRITE;
    g_iColorIdx[id] = 2;      // zelena
    g_iSize[id]     = 1;      // 64
    g_bDynamic[id]  = true;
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

    if (g_iMode[id] == MODE_NATIVE)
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
}

stock StartDraw(id)
{
    StopDraw(id);
    set_task(DRAW_RATE, "Task_Draw", id + TASK_DRAW, _, _, "b");
}

stock StopDraw(id)
{
    remove_task(id + TASK_DRAW);
}

public Task_Draw(taskid)
{
    new id = taskid - TASK_DRAW;

    if (!is_user_connected(id) || !is_user_alive(id) || !get_pcvar_num(g_pEnabled))
        return;

    if (g_iMode[id] != MODE_SPRITE)
        return;

    if (cs_get_user_zoom(id) > 1)
        return;

    DrawSpriteCrosshair(id);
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

    // 32 sprite: value = dist / 50; 64 sprite: value = dist / 100.
    // Odrzava priblizno istu velicinu na ekranu bez obzira na distancu.
    new scale = floatround(useDist / (g_iSize[id] == 0 ? 50.0 : 100.0));

    if (g_bDynamic[id])
    {
        static Float:vel[3], Float:speed;

        pev(id, pev_velocity, vel);
        speed = floatsqroot(vel[0] * vel[0] + vel[1] * vel[1] + vel[2] * vel[2]);

        if (speed > 320.0)
            speed = 320.0;

        scale = floatround(float(scale) * (1.0 + speed / 800.0));
    }

    scale = clamp(scale, 1, 100);

    message_begin(MSG_ONE, SVC_TEMPENTITY, _, id);
    write_byte(TE_SPRITE);
    engfunc(EngFunc_WriteCoord, pos[0]);
    engfunc(EngFunc_WriteCoord, pos[1]);
    engfunc(EngFunc_WriteCoord, pos[2]);
    write_short(g_iSprite[g_iColorIdx[id]][g_iSize[id]]);
    write_byte(scale);
    write_byte(210);
    message_end();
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
    new menu = menu_create("\yCS:GO Crosshair", "MainHandler");
    new text[96];

    formatex(text, charsmax(text), "\wStil: \y%s", g_szModeName[g_iMode[id]]);
    menu_additem(menu, text, "0");

    formatex(text, charsmax(text), "\wBoja: \y%s", g_szColorName[g_iColorIdx[id]]);
    menu_additem(menu, text, "1");

    formatex(text, charsmax(text), "\wVelicina: \y%s", g_szSizeName[g_iSize[id]]);
    menu_additem(menu, text, "2");

    formatex(text, charsmax(text), "\wDynamic: %s", g_bDynamic[id] ? "\yON" : "\rOFF");
    menu_additem(menu, text, "3");

    menu_additem(menu, "\wReset na default", "4");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_setprop(menu, MPROP_EXITNAME, "Izlaz");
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
        case 0: g_iMode[id] = (g_iMode[id] + 1) % MODE_MAX;
        case 1: g_iColorIdx[id] = (g_iColorIdx[id] + 1) % COLOR_MAX;
        case 2: g_iSize[id] = (g_iSize[id] + 1) % SIZE_MAX;
        case 3: g_bDynamic[id] = !g_bDynamic[id];
        case 4:
        {
            SetDefaults(id);
            client_print_color(id, print_chat, "^4[Crosshair]^1 Resetovano.");
        }
    }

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

    new s1[8], s2[8], s3[8], s4[8];

    parse(val, s1, charsmax(s1), s2, charsmax(s2), s3, charsmax(s3), s4, charsmax(s4));

    g_iMode[id]     = clamp(str_to_num(s1), 0, MODE_MAX - 1);
    g_iColorIdx[id] = clamp(str_to_num(s2), 0, COLOR_MAX - 1);
    g_iSize[id]     = clamp(str_to_num(s3), 0, SIZE_MAX - 1);
    g_bDynamic[id]  = !!str_to_num(s4);
}

stock SaveSettings(id)
{
    if (g_Vault == INVALID_HANDLE || is_user_bot(id) || is_user_hltv(id))
        return;

    new key[35], val[64];

    get_user_authid(id, key, charsmax(key));

    if (!key[0])
        get_user_name(id, key, charsmax(key));

    formatex(val, charsmax(val), "%d %d %d %d",
        g_iMode[id], g_iColorIdx[id], g_iSize[id], g_bDynamic[id] ? 1 : 0);

    nvault_set(g_Vault, key, val);
}
