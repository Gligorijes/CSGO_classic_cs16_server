// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <fakemeta_util>
#include <engine>
#include <cstrike>
#include <hamsandwich>
#include <csgomod>   // OFFSET_CLIP / OFFSET_ITEM_LINUX konstante (trainer ammo)

#define PLUGIN "CS:GO Spray (Valorant)"
#undef VERSION
#define VERSION "2.0"
#define AUTHOR "Gligorije (custom)"

#define SPRAY_STEPS 30
#define SPRAY_WEAPONS 13
#define DOT_DISTANCE 900.0
#define DOT_LIFETIME 10.0
#define SPRAY_RESET_TIME 0.35

// Custom (Gl): m_flAccuracy / m_flLastFire su weapon memberi (OFFSET_ITEM_LINUX).
// Postavljanjem accuracy na 0 pre hica uklanja se CS 1.6 random spread;
// metak ide tacno tamo gde crosshair pokazuje, a pattern ostaje deterministicki.
#define OFFSET_ACCURACY 62
#define OFFSET_LAST_FIRE 63

// Parametri po oruzju: vertikalna brzina (stepeni po metku, negativno = gore),
// amplituda i frekvencija horizontalnog "sway"-a.
enum SprayParams
{
    Float:SP_VERTICAL,
    Float:SP_HAMP,
    Float:SP_HFREQ,
    Float:SP_HPHASE
}

new const g_sprayClassNames[SPRAY_WEAPONS][] =
{
    "weapon_ak47", "weapon_m4a1", "weapon_aug", "weapon_sg552",
    "weapon_famas", "weapon_galil", "weapon_m249", "weapon_p90",
    "weapon_mp5navy", "weapon_mac10", "weapon_tmp", "weapon_ump45",
    "weapon_glock18"
};

// Default parametri (zamenjeni config-om ako postoji)
new const g_defaultParams[SPRAY_WEAPONS][SprayParams] =
{
    // vertical  hamp   hfreq  hphase
    { -0.75,   0.55,  0.32,  0.0 },  // ak47
    { -0.55,   0.40,  0.30,  1.2 },  // m4a1
    { -0.60,   0.35,  0.28,  0.6 },  // aug
    { -0.55,   0.35,  0.28,  0.9 },  // sg552
    { -0.58,   0.35,  0.30,  0.3 },  // famas
    { -0.58,   0.35,  0.30,  0.9 },  // galil
    { -0.65,   0.45,  0.26,  0.4 },  // m249
    { -0.42,   0.30,  0.38,  0.5 },  // p90
    { -0.40,   0.28,  0.36,  0.8 },  // mp5navy
    { -0.38,   0.28,  0.40,  0.2 },  // mac10
    { -0.36,   0.26,  0.38,  0.7 },  // tmp
    { -0.44,   0.30,  0.34,  0.9 },  // ump45
    { -0.30,   0.22,  0.45,  0.0 }   // glock18
};

// Clip capciti za trainer infinite ammo (redosled = g_sprayClassNames)
new const g_maxClip[SPRAY_WEAPONS] =
{ 30, 30, 30, 30, 25, 35, 100, 50, 30, 30, 30, 25, 20 };

new g_sprayParams[SPRAY_WEAPONS][SprayParams];

new g_pEnabled;
new g_pStrength;
new g_pTrainer;
new g_pNoRecoil;   // Custom (Gl): no-recoil mod za merenje patterna
new g_pPerfectAccuracy; // Custom (Gl): 0 random spread dok stojis/cučis
new g_pViewbob;         // Custom (Gl): CS:GO-like viewmodel bob

// Pattern po igracu: trenutno oruzje (index) + broj metaka u seriji
new g_sprayWeapon[MAX_PLAYERS + 1];
new g_sprayStep[MAX_PLAYERS + 1];
new Float:g_lastFire[MAX_PLAYERS + 1];

// Generisani patterni (kumulativni uglovi): [oruzje][metak][0=pitch,1=yaw]
new Float:g_pattern[SPRAY_WEAPONS][SPRAY_STEPS][2];

// Vizualizacija pattern-a (env_sprite tacke ispred igraca)
new g_dots[MAX_PLAYERS + 1][SPRAY_STEPS];

// HUD sync za trainer
new g_syncHud;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_spray_enabled", "1");
    g_pStrength = register_cvar("csgo_spray_strength", "1.0");
    g_pTrainer = register_cvar("csgo_spray_trainer", "0");
    g_pNoRecoil = register_cvar("csgo_spray_norecoil", "0");   // 1 = view ne kickuje (pogledaj gde metci idu)
    g_pPerfectAccuracy = register_cvar("csgo_spray_perfect_accuracy", "1");
    g_pViewbob = register_cvar("csgo_spray_viewbob", "1");

    register_clcmd("say /sprayguide", "CmdSprayGuide", 0, "- pattern + tacke trenutnog oruzja");
    register_clcmd("say /spray", "CmdSprayToggleMenu", 0, "- spray podesavanja");

    for (new i = 0; i < sizeof(g_sprayClassNames); i++)
    {
        RegisterHam(Ham_Weapon_PrimaryAttack, g_sprayClassNames[i], "FwdWeaponFirePre", 0);
        RegisterHam(Ham_Weapon_PrimaryAttack, g_sprayClassNames[i], "FwdWeaponFire", 1);
        RegisterHam(Ham_Item_Deploy, g_sprayClassNames[i], "FwdWeaponDeploy", 1);
    }

    RegisterHam(Ham_Spawn, "player", "FwdPlayerSpawn", 1);
    RegisterHam(Ham_Killed, "player", "FwdPlayerKilled", 0);

    g_syncHud = CreateHudSyncObj();

    // Default params pa config override
    for (new i = 0; i < SPRAY_WEAPONS; i++)
        g_sprayParams[i] = g_defaultParams[i];

    GeneratePatterns();

    server_print("[CS:GO Spray] v%s inicijalizovan (%d oruzja)", VERSION, SPRAY_WEAPONS);
}

public plugin_precache()
{
    // Custom (Gl) 2026-12-15: dedicated additive glow dot (stari crosshair sheet je uklonjen).
    precache_model("sprites/csgo_dot.spr");
}

public plugin_cfg()
{
    LoadPatternsConfig();

    // Ciscenje vizualnih tacaka iz prethodne mape
    new ent = -1;

    while ((ent = find_ent_by_class(ent, "spray_guide_dot")))
        remove_entity(ent);
}

LoadPatternsConfig()
{
    new filePath[128], configsDir[64];

    get_localinfo("amxx_configsdir", configsDir, charsmax(configsDir));
    formatex(filePath, charsmax(filePath), "%s/csgo_spray_patterns.ini", configsDir);

    if (!file_exists(filePath))
    {
        server_print("[CS:GO Spray] Nema config fajla (%s) — koriste se default patterni.", filePath);
        return;
    }

    new line[128], className[32];
    new Float:vertical, Float:hAmp, Float:hFreq, Float:hPhase;

    new file = fopen(filePath, "r");

    while (!feof(file))
    {
        fgets(file, line, charsmax(line));
        trim(line);

        if (!line[0] || line[0] == ';' || line[0] == '/' || line[0] == '#')
            continue;

        if (parse(line, className, charsmax(className), any:vertical, any:hAmp, any:hFreq, any:hPhase) != 5)
            continue;

        for (new i = 0; i < SPRAY_WEAPONS; i++)
        {
            if (equal(className, g_sprayClassNames[i]))
            {
                g_sprayParams[i][SP_VERTICAL] = vertical;
                g_sprayParams[i][SP_HAMP] = hAmp;
                g_sprayParams[i][SP_HFREQ] = hFreq;
                g_sprayParams[i][SP_HPHASE] = hPhase;
                break;
            }
        }
    }

    fclose(file);

    GeneratePatterns();
    server_print("[CS:GO Spray] Patterni ucitani iz config-a.");
}

// ---------- Generisanje Valorant-stil pattern-a ----------
// Vertikala: zasićujuća kriva (brzi rast na pocetku, kasnije stabilno).
// Horizontalno: blagi sinus sway — ucitljivo, bez naglih skokova.
GeneratePatterns()
{
    for (new w = 0; w < SPRAY_WEAPONS; w++)
    {
        new Float:vertical = g_sprayParams[w][SP_VERTICAL];
        new Float:hAmp = g_sprayParams[w][SP_HAMP];
        new Float:hFreq = g_sprayParams[w][SP_HFREQ];
        new Float:hPhase = g_sprayParams[w][SP_HPHASE];

        for (new s = 0; s < SPRAY_STEPS; s++)
        {
            new Float:x = float(s);
            new Float:pitch = -vertical * (1.0 - floatpower(0.62, x));
            new Float:yaw = hAmp * floatsin(x * hFreq + hPhase) * (x / 4.0 < 1.0 ? x / 4.0 : 1.0);

            g_pattern[w][s][0] = pitch;
            g_pattern[w][s][1] = yaw;
        }
    }
}

// ---------- Hookovi ----------
public FwdWeaponDeploy(ent)
{
    new id = pev(ent, pev_owner);

    if (id < 1 || id > MAX_PLAYERS)
        return HAM_IGNORED;

    ResetSpray(id, ent);
    RemoveSprayDots(id);

    return HAM_IGNORED;
}

public FwdPlayerSpawn(id)
{
    g_sprayWeapon[id] = -1;
    g_sprayStep[id] = 0;
    RemoveSprayDots(id);

    // Custom (Gl): CS:GO-like viewmodel bob (blago, ne preterano).
    if (get_pcvar_num(g_pViewbob))
    {
        client_cmd(id, "cl_bob 0.015");
        client_cmd(id, "cl_bobcycle 0.98");
        client_cmd(id, "cl_bobup 0.5");
    }
}

public FwdPlayerKilled(id)
{
    RemoveSprayDots(id);
    return HAM_IGNORED;
}

public client_disconnected(id)
{
    RemoveSprayDots(id);
}

// Pre-hook: ocisti CS 1.6 random spread PRE nego sto engine izracuna metak.
// Samo kada igrac stoji/cuci na zemlji; u pokretu i skoku ostaje normalna
// CS:GO/CS 1.6 nepouzdanost.
public FwdWeaponFirePre(ent)
{
    if (!get_pcvar_num(g_pEnabled) || !get_pcvar_num(g_pPerfectAccuracy) || !pev_valid(ent))
        return HAM_IGNORED;

    new id = pev(ent, pev_owner);

    if (id < 1 || id > MAX_PLAYERS || !is_user_alive(id) || !IsAccurateStance(id))
        return HAM_IGNORED;

    set_pdata_float(ent, OFFSET_ACCURACY, 0.0, OFFSET_ITEM_LINUX);

    return HAM_IGNORED;
}

stock bool:IsAccurateStance(id)
{
    if (!(pev(id, pev_flags) & FL_ONGROUND))
        return false;

    static Float:vel[3];
    pev(id, pev_velocity, vel);

    new Float:speed = floatsqroot(vel[0] * vel[0] + vel[1] * vel[1] + vel[2] * vel[2]);

    return speed <= 80.0;
}

public FwdWeaponFire(ent)
{
    if (!get_pcvar_num(g_pEnabled) || !pev_valid(ent))
        return HAM_IGNORED;

    new id = pev(ent, pev_owner);

    if (id < 1 || id > MAX_PLAYERS || !is_user_alive(id))
        return HAM_IGNORED;

    // Trainer: infinite ammo + HUD sa trenutnim step-om pattern-a
    if (get_pcvar_num(g_pTrainer))
    {
        new className[32];
        pev(ent, pev_classname, className, charsmax(className));

        for (new i = 0; i < SPRAY_WEAPONS; i++)
        {
            if (equal(className, g_sprayClassNames[i]))
            {
                set_pdata_int(ent, OFFSET_CLIP, g_maxClip[i], OFFSET_ITEM_LINUX);
                break;
            }
        }
    }

    // tap-fire reset: pauza > 0.35s = nova serija (CS:GO-like)
    if (get_gametime() - g_lastFire[id] > SPRAY_RESET_TIME)
        g_sprayStep[id] = 0;

    g_lastFire[id] = get_gametime();

    // index oruzja po classname (bez pdata offset rizika)
    new className[32];
    pev(ent, pev_classname, className, charsmax(className));

    new w = -1;

    for (new i = 0; i < SPRAY_WEAPONS; i++)
    {
        if (equal(className, g_sprayClassNames[i]))
        {
            w = i;
            break;
        }
    }

    if (w < 0)
        return HAM_IGNORED;

    g_sprayWeapon[id] = w;

    new step = g_sprayStep[id];

    if (step >= SPRAY_STEPS)
        step = SPRAY_STEPS - 1;

    new Float:strength = get_pcvar_float(g_pStrength);

    new Float:punch[3];

    // Custom (Gl): no-recoil mod — engine kick se u potpunosti gusi svakim
    // hicem (pogled ostaje ravan, vidi se samo gde metci zaista idu).
    // Za merenje/tuning patterna: ukucaj csgo_spray_norecoil 1 u konzoli.
    if (get_pcvar_num(g_pNoRecoil))
    {
        punch[0] = 0.0;
        punch[1] = 0.0;
        punch[2] = 0.0;

        set_pev(id, pev_punchangle, punch);

        if (get_pcvar_num(g_pPerfectAccuracy) && IsAccurateStance(id))
            set_pdata_float(ent, OFFSET_ACCURACY, 0.0, OFFSET_ITEM_LINUX);

        return HAM_IGNORED;
    }

    punch[0] = g_pattern[w][step][0] * strength;
    punch[1] = g_pattern[w][step][1] * strength;
    punch[2] = 0.0;

    // Engine vec je dodao svoj random recoil — mi ga POTPUNO zamenjujemo
    // deterministickim patternom (pitch negativan = gore; ako testom bude
    // suprotno, samo negirati vrednosti u pattern generatoru).
    set_pev(id, pev_punchangle, punch);

    if (get_pcvar_num(g_pPerfectAccuracy) && IsAccurateStance(id))
        set_pdata_float(ent, OFFSET_ACCURACY, 0.0, OFFSET_ITEM_LINUX);

    g_sprayStep[id]++;

    // HUD u trainer modu
    if (get_pcvar_num(g_pTrainer))
    {
        set_hudmessage(255, 255, 255, -1.0, 0.85, 0, 0.0, 0.25, 0.0, 0.0, -1);
        ShowSyncHudMsg(id, g_syncHud, "SPRAY TRAINER — %s | metak %d/%d^nvert %+.2f | horiz %+.2f (x csgo_spray_strength %.2f)",
            g_sprayClassNames[w], g_sprayStep[id], SPRAY_STEPS,
            g_pattern[w][step][0], g_pattern[w][step][1], strength);
    }

    return HAM_IGNORED;
}

ResetSpray(id, ent)
{
    g_sprayStep[id] = 0;

    new className[32];
    pev(ent, pev_classname, className, charsmax(className));

    for (new i = 0; i < SPRAY_WEAPONS; i++)
    {
        if (equal(className, g_sprayClassNames[i]))
        {
            g_sprayWeapon[id] = i;
            return;
        }
    }

    g_sprayWeapon[id] = -1;
}

// ---------- Komande ----------
public CmdSprayGuide(id)
{
    if (!is_user_alive(id))
    {
        client_print_color(id, print_chat, "^4[Spray]^1 Mora biti ziv da vidis pattern.");
        return PLUGIN_HANDLED;
    }

    new w = g_sprayWeapon[id];

    if (w < 0)
    {
        client_print_color(id, print_chat, "^4[Spray]^1 Trenutno oruzje nema definisan pattern (nije auto).");
        return PLUGIN_HANDLED;
    }

    client_print_color(id, print_chat, "^4[Spray]^1 Pattern za^3 %s^1 (svi stepeni, tacke ispred tebe):", g_sprayClassNames[w]);

    for (new s = 0; s < SPRAY_STEPS; s++)
    {
        client_print(id, print_console, "  metak %2d: vert %.2f, horiz %+.2f", s + 1, g_pattern[w][s][0], g_pattern[w][s][1]);
    }

    // Crta se projekcija pattern-a kao sprite tacke ispred igraca
    ShowSprayDots(id, w);

    client_print_color(id, print_chat, "^4[Spray]^1 Detalji u konzoli (~).^3 Zelene tacke^1 = putanja sprejа — cilj/hvataj ih; povlaci prema centru.");

    return PLUGIN_HANDLED;
}

public CmdSprayToggleMenu(id)
{
    if (!get_pcvar_num(g_pEnabled))
    {
        client_print_color(id, print_chat, "^4[Spray]^1 Sistem je trenutno iskljucen (csgo_spray_enabled 0).");
        return PLUGIN_HANDLED;
    }

    client_print_color(id, print_chat, "^4[Spray]^1 Pattern sistem aktivan za %d oruzja. Vodic: ^3say /sprayguide", SPRAY_WEAPONS);

    if (get_pcvar_num(g_pTrainer))
        client_print_color(id, print_chat, "^4[Spray]^1 Trainer mod AKTIVAN (beskonacna municija + HUD).");

    return PLUGIN_HANDLED;
}

// ---------- Vizualizacija (spray range) ----------
ShowSprayDots(id, w)
{
    RemoveSprayDots(id);

    new Float:origin[3], Float:angles[3], Float:fwd[3], Float:right[3], Float:up[3];
    pev(id, pev_origin, origin);
    pev(id, pev_v_angle, angles);

    angle_vector(angles, ANGLEVECTOR_FORWARD, fwd);
    angle_vector(angles, ANGLEVECTOR_RIGHT, right);
    angle_vector(angles, ANGLEVECTOR_UP, up);

    for (new s = 0; s < SPRAY_STEPS; s++)
    {
        // Projekcija: 1 stepen na 900u udaljenosti ≈ 900 * tan(1°) ≈ 15.7u
        new Float:horiz = g_pattern[w][s][1] * 15.7;
        new Float:vert = -g_pattern[w][s][0] * 15.7;  // pitch negativan = gore

        new Float:pos[3];
        pos[0] = origin[0] + fwd[0] * DOT_DISTANCE + right[0] * horiz + up[0] * vert;
        pos[1] = origin[1] + fwd[1] * DOT_DISTANCE + right[1] * horiz + up[1] * vert;
        pos[2] = origin[2] + fwd[2] * DOT_DISTANCE + right[2] * horiz + up[2] * vert;

        new dot = engfunc(EngFunc_CreateNamedEntity, engfunc(EngFunc_AllocString, "env_sprite"));

        if (!pev_valid(dot))
            continue;

        set_pev(dot, pev_classname, "spray_guide_dot");
        engfunc(EngFunc_SetModel, dot, "sprites/csgo_dot.spr");

        set_pev(dot, pev_origin, pos);
        set_pev(dot, pev_movetype, MOVETYPE_NONE);
        set_pev(dot, pev_solid, SOLID_NOT);
        set_pev(dot, pev_rendermode, kRenderTransAdd);
        set_pev(dot, pev_renderamt, 220.0);
        set_pev(dot, pev_scale, 0.08);

        // Prve tacke svetlije (početak patterna)
        if (s < 6)
            set_pev(dot, pev_renderamt, 255.0);

        g_dots[id][s] = dot;
    }

    set_task(DOT_LIFETIME, "TaskRemoveDots", id);
}

public TaskRemoveDots(id)
{
    RemoveSprayDots(id);
}

RemoveSprayDots(id)
{
    if (id < 1 || id > MAX_PLAYERS)
        return;

    remove_task(id);

    for (new s = 0; s < SPRAY_STEPS; s++)
    {
        if (g_dots[id][s])
        {
            if (pev_valid(g_dots[id][s]))
                remove_entity(g_dots[id][s]);

            g_dots[id][s] = 0;
        }
    }
}