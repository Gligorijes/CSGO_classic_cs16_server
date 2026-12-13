#include <amxmodx>
#include <fakemeta>
#include <engine>
#include <nvault>

#define PLUGIN "CS:GO Crosshair (switcher)"
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

#define COLOR_COUNT 8
#define SIZE_COUNT 2

new const g_szColors[COLOR_COUNT][] =
{
    "white", "green", "red", "blue", "cyan", "yellow", "orange", "sky"
};

new const g_szSizes[SIZE_COUNT][] = { "32", "64" };

// Model index po [velicina][boja] — precache u plugin_precache
new g_sprModel[SIZE_COUNT][COLOR_COUNT];

new g_pEnabled;

// Per-igraca konfiguracija
new bool:g_on[33];
new g_size[33];      // 0 = 32, 1 = 64
new g_color[33];     // 0-7

// Sprite entity po igracu
new g_sprEnt[33];

new g_vault;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_crosshair_enabled", "1");

    register_clcmd("say /crosshair", "CmdCrosshairMenu", 0, "- meni za crosshair");
    register_clcmd("say_team /crosshair", "CmdCrosshairMenu");

    g_vault = nvault_open("csgo_crosshair");

    // Jedan globalni task za sve aktivne crosshair-ove (20 Hz, jeftino)
    set_task(0.05, "TaskUpdateCrosshairs", .flags = "b");

    server_print("[CS:GO Crosshair] v%s inicijalizovan", VERSION);
}

public plugin_precache()
{
    new modelPath[64];

    for (new s = 0; s < SIZE_COUNT; s++)
        for (new c = 0; c < COLOR_COUNT; c++)
        {
            formatex(modelPath, charsmax(modelPath), "sprites/csgo_crosshair_%s-%s.spr", g_szSizes[s], g_szColors[c]);
            g_sprModel[s][c] = precache_model(modelPath);
        }
}

public plugin_cfg()
{
    // Ciscenje spriteova iz prethodne mape
    new ent = -1;

    while ((ent = find_ent_by_class(ent, "csgo_crosshair_spr")))
        remove_entity(ent);
}

ShowCrosshairMenu(id)
{
    new menu = menu_create("CS:GO Crosshair", "MenuCrosshairHandler");

    new num[4], buffer[64];

    menu_additem(menu, "\wUkljuci / Iskljuci crosshair", "0");

    menu_additem(menu, "\wVelicina \y(32 / 64)", "1");

    formatex(buffer, charsmax(buffer), "\wBoja \y(%s)", g_szColors[g_color[id]]);
    num_to_str(2, num, charsmax(num));
    menu_additem(menu, buffer, num);

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);

    menu_display(id, menu, 0);
}

public client_putinserver(id)
{
    g_on[id] = false;      // default off — igrac sam ukljuci
    g_size[id] = 0;
    g_color[id] = 0;
    g_sprEnt[id] = 0;

    new key[32], value[16];

    GetKey(id, key, charsmax(key));

    if (nvault_get(g_vault, key, value, charsmax(value)))
    {
        g_on[id] = bool:(str_to_num(value) & 1);
        g_size[id] = (str_to_num(value) >> 1) & 1;
        g_color[id] = (str_to_num(value) >> 2) & 7;
    }
}

public client_disconnected(id)
{
    RemoveCrosshair(id);
    g_sprEnt[id] = 0;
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

SaveCross(id)
{
    new value = (g_on[id] ? 1 : 0) | (g_size[id] << 1) | (g_color[id] << 2);
    new key[32], sz[12];

    GetKey(id, key, charsmax(key));
    num_to_str(value, sz, charsmax(sz));

    nvault_set(g_vault, key, sz);
}

// ---------- Sprite pracenje pogleda ----------
public TaskUpdateCrosshairs()
{
    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_alive(i) || !g_on[i] || !get_pcvar_num(g_pEnabled))
        {
            if (g_sprEnt[i])
            {
                RemoveCrosshair(i);
            }
            continue;
        }

        new ent = g_sprEnt[i];

        if (!ent || !pev_valid(ent))
        {
            ent = engfunc(EngFunc_CreateNamedEntity, engfunc(EngFunc_AllocString, "env_sprite"));

            if (!pev_valid(ent))
                continue;

            g_sprEnt[i] = ent;

            set_pev(ent, pev_classname, "csgo_crosshair_spr");
            set_pev(ent, pev_solid, SOLID_NOT);
            set_pev(ent, pev_movetype, MOVETYPE_FOLLOW);
            set_pev(ent, pev_aiment, i);
            set_pev(ent, pev_enemy, i);

            new model[64];
            formatex(model, charsmax(model), "sprites/csgo_crosshair_%s-%s.spr", g_szSizes[g_size[i]], g_szColors[g_color[i]]);
            engfunc(EngFunc_SetModel, ent, model);

            set_pev(ent, pev_rendermode, kRenderTransAdd);
            set_pev(ent, pev_renderamt, 255.0);
            set_pev(ent, pev_scale, 0.035); // Manji, precizniji krosher
        }

        // Pozicija tacno ispred pogleda (MOVETYPE_FOLLOW automatski prati aiment/igraca, ali doradimo origin offset)
        new Float:origin[3], Float:viewOfs[3], Float:angles[3], Float:fwd[3], Float:pos[3];

        pev(i, pev_origin, origin);
        pev(i, pev_view_ofs, viewOfs);
        pev(i, pev_v_angle, angles);

        angle_vector(angles, ANGLEVECTOR_FORWARD, fwd);

        pos[0] = origin[0] + viewOfs[0] + fwd[0] * 50.0;
        pos[1] = origin[1] + viewOfs[1] + fwd[1] * 50.0;
        pos[2] = origin[2] + viewOfs[2] + fwd[2] * 50.0;

        set_pev(ent, pev_origin, pos);
    }
}

RemoveCrosshair(id)
{
    if (g_sprEnt[id] && pev_valid(g_sprEnt[id]))
        remove_entity(g_sprEnt[id]);

    g_sprEnt[id] = 0;
}

// ---------- Meni ----------
public CmdCrosshairMenu(id)
{
    if (!is_user_connected(id))
        return PLUGIN_HANDLED;

    ShowCrosshairMenu(id);

    return PLUGIN_HANDLED;
}

public MenuCrosshairHandler(id, menu, item)
{
    menu_destroy(menu);

    if (item == MENU_EXIT)
    {
        return PLUGIN_HANDLED;
    }

    new data[4], name[64], access, callback;
    menu_item_getinfo(id, item, access, data, charsmax(data), name, charsmax(name), callback);

    new choice = str_to_num(data);

    switch (choice)
    {
        case 0:
        {
            g_on[id] = !g_on[id];

            if (!g_on[id])
                RemoveCrosshair(id);

            client_print_color(id, print_chat, "^4[CS:GO]^1 Crosshair: %s", g_on[id] ? "^3UKLJUCEN" : "^3iskljucen");
        }
        case 1:
        {
            g_size[id] = !g_size[id];

            if (g_sprEnt[id])
                RemoveCrosshair(id);   // rekreiraj sa novom velicinom

            client_print_color(id, print_chat, "^4[CS:GO]^1 Velicina: ^3%s", g_szSizes[g_size[id]]);
        }
        case 2:
        {
            g_color[id] = (g_color[id] + 1) % COLOR_COUNT;

            if (g_sprEnt[id])
                RemoveCrosshair(id);   // rekreiraj sa novom bojom

            client_print_color(id, print_chat, "^4[CS:GO]^1 Boja: ^3%s", g_szColors[g_color[id]]);
        }
    }

    SaveCross(id);

    return PLUGIN_HANDLED;
}