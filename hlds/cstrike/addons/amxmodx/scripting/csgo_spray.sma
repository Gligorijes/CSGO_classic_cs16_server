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

#define PLUGIN "CS:GO Spray (CS:GO patterni)"
#undef VERSION
#define VERSION "3.0"
#define AUTHOR "Gligorije (custom)"

#define SPRAY_STEPS 30
#define SPRAY_WEAPONS 15
#define SPRAY_DEFAULT_KEYS 12
#define DOT_DISTANCE 900.0
#define DOT_LIFETIME 10.0

// Custom (Gl): m_flAccuracy je weapon member (OFFSET_ITEM_LINUX).
// Postavljanjem accuracy na 0 pre hica uklanja se CS 1.6 random spread dok
// igrac stoji/cuci; metak ide tacno tamo gde crosshair pokazuje, a pattern
// ostaje deterministicki (u pokretu/skoku i dalje vazi normalna nepouzdanost).
#define OFFSET_ACCURACY 62

// Redosled mora da odgovara g_sprayClassNames, g_defaultKfPitch/Yaw i g_maxClip.
// 0..5 = automatske puske, 6..7 = auto-sniper puske, 8 = M249,
// 9..13 = SMG-ovi, 14 = Glock-18 (burst/auto pistolj).
new const g_sprayClassNames[SPRAY_WEAPONS][] =
{
    "weapon_ak47", "weapon_m4a1", "weapon_aug", "weapon_sg552",
    "weapon_famas", "weapon_galil", "weapon_sg550", "weapon_g3sg1",
    "weapon_m249", "weapon_p90", "weapon_mp5navy", "weapon_mac10",
    "weapon_tmp", "weapon_ump45", "weapon_glock18"
};

new const g_sprayDisplayNames[SPRAY_WEAPONS][] =
{
    "AK-47", "M4A1", "AUG", "SG 552", "FAMAS", "Galil",
    "SG 550", "G3SG1", "M249", "P90", "MP5 Navy", "MAC-10",
    "TMP", "UMP-45", "Glock-18"
};

// Zajednicki keyframe koraci (metak 1..30) za ugradjene CS:GO-like patterne.
new const g_kfGrid[SPRAY_DEFAULT_KEYS] = { 1, 3, 5, 7, 9, 11, 13, 16, 19, 22, 26, 30 };

// CS:GO-like kumulativni recoil keyframe-i:
//   pitch: NEGATIVNO = gore (recoil dize pogled)
//   yaw:   POZITIVNO = desno (recoil vuce pogled u desno)
// Vrednosti su "raw" CS:GO-like; efekat za pocetnike se dodatno skalira preko
// csgo_spray_vertical_scale (default 0.85) i csgo_spray_horizontal_scale (0.65).
new const Float:g_defaultKfPitch[SPRAY_WEAPONS][SPRAY_DEFAULT_KEYS] =
{
    // AK-47: jako vertikalno penjanje, pa desno -> levo -> desno -> levo
    { -1.00, -2.60, -4.00, -5.20, -6.10, -6.80, -7.20, -7.55, -7.75, -7.90, -8.00, -8.00 },
    // M4A1: mekse penjanje, uza i pitomija zmija (lakse za kontrolu od AK)
    { -0.85, -2.20, -3.40, -4.40, -5.10, -5.60, -5.90, -6.15, -6.30, -6.40, -6.45, -6.45 },
    // AUG
    { -0.90, -2.30, -3.50, -4.40, -5.00, -5.35, -5.50, -5.60, -5.70, -5.75, -5.80, -5.80 },
    // SG 552
    { -0.95, -2.40, -3.60, -4.60, -5.20, -5.60, -5.80, -5.90, -6.00, -6.10, -6.15, -6.15 },
    // FAMAS
    { -0.80, -2.00, -3.10, -3.90, -4.45, -4.75, -4.90, -5.00, -5.05, -5.10, -5.10, -5.10 },
    // Galil
    { -0.95, -2.40, -3.60, -4.60, -5.20, -5.60, -5.80, -5.95, -6.05, -6.10, -6.15, -6.15 },
    // SG 550 (auto-sniper)
    { -1.20, -3.00, -4.50, -5.70, -6.60, -7.20, -7.60, -7.90, -8.10, -8.20, -8.30, -8.30 },
    // G3SG1 (auto-sniper)
    { -1.20, -3.10, -4.60, -5.80, -6.70, -7.30, -7.70, -8.00, -8.20, -8.30, -8.40, -8.40 },
    // M249
    { -1.00, -2.60, -3.90, -5.00, -5.80, -6.30, -6.60, -6.80, -6.95, -7.05, -7.10, -7.10 },
    // P90
    { -0.65, -1.70, -2.50, -3.10, -3.45, -3.65, -3.75, -3.80, -3.85, -3.90, -3.90, -3.90 },
    // MP5 Navy
    { -0.60, -1.60, -2.35, -2.90, -3.25, -3.45, -3.55, -3.60, -3.65, -3.70, -3.70, -3.70 },
    // MAC-10
    { -0.60, -1.55, -2.25, -2.80, -3.10, -3.25, -3.35, -3.40, -3.45, -3.50, -3.50, -3.50 },
    // TMP
    { -0.55, -1.45, -2.10, -2.60, -2.90, -3.05, -3.15, -3.20, -3.25, -3.30, -3.30, -3.30 },
    // UMP-45
    { -0.70, -1.75, -2.55, -3.15, -3.55, -3.80, -3.90, -4.00, -4.05, -4.10, -4.10, -4.10 },
    // Glock-18
    { -0.50, -1.25, -1.75, -2.05, -2.25, -2.40, -2.45, -2.50, -2.55, -2.60, -2.60, -2.60 }
};

new const Float:g_defaultKfYaw[SPRAY_WEAPONS][SPRAY_DEFAULT_KEYS] =
{
    // AK-47: desni pik oko 13. metka, levo oko 19., desno oko 22., levo oko 26.
    { 0.00, 0.04, 0.08, 0.14, 0.35, 0.95, 1.65, 0.45, -1.05, 0.55, -1.15, -0.35 },
    // M4A1: blagi levi uvod, desno oko 13., levo oko 19., blago desno oko 22.
    { 0.00, -0.03, -0.06, -0.04, 0.15, 0.65, 1.15, 0.35, -0.75, 0.45, -0.80, -0.20 },
    // AUG
    { 0.00, 0.04, 0.10, 0.22, 0.50, 0.90, 1.20, 0.40, -0.70, -0.10, -0.65, -0.30 },
    // SG 552
    { 0.00, -0.04, -0.08, -0.04, 0.30, 0.80, 1.30, 0.25, -1.00, -0.20, -0.90, -0.45 },
    // FAMAS
    { 0.00, 0.03, 0.08, 0.15, 0.35, 0.65, 0.90, 0.20, -0.60, 0.10, -0.50, -0.25 },
    // Galil
    { 0.00, 0.04, 0.10, 0.18, 0.42, 0.95, 1.45, 0.38, -0.85, 0.35, -0.95, -0.40 },
    // SG 550
    { 0.00, 0.04, 0.08, 0.18, 0.45, 0.90, 1.25, 0.30, -0.75, 0.25, -0.75, -0.30 },
    // G3SG1 (ogledalo SG 550 da se oruzja razlikuju)
    { 0.00, -0.04, -0.08, -0.15, -0.40, -0.85, -1.20, -0.30, 0.75, -0.20, 0.70, 0.30 },
    // M249
    { 0.00, 0.06, 0.15, 0.30, 0.65, 1.15, 1.60, 0.50, -0.85, 0.45, -0.90, -0.35 },
    // P90
    { 0.00, 0.03, 0.08, 0.15, 0.35, 0.60, 0.80, 0.20, -0.45, 0.15, -0.45, -0.20 },
    // MP5 Navy
    { 0.00, 0.04, 0.10, 0.18, 0.42, 0.72, 0.95, 0.25, -0.55, 0.20, -0.55, -0.25 },
    // MAC-10
    { 0.00, 0.04, 0.09, 0.16, 0.38, 0.72, 1.00, 0.30, -0.55, 0.25, -0.55, -0.20 },
    // TMP
    { 0.00, 0.03, 0.07, 0.12, 0.30, 0.55, 0.75, 0.20, -0.40, 0.15, -0.35, -0.15 },
    // UMP-45
    { 0.00, 0.04, 0.10, 0.20, 0.45, 0.80, 1.05, 0.30, -0.60, 0.25, -0.60, -0.25 },
    // Glock-18
    { 0.00, 0.03, 0.07, 0.12, 0.25, 0.45, 0.60, 0.15, -0.35, 0.10, -0.30, -0.10 }
};

// Clip kapaciteti za trainer infinite ammo (redosled = g_sprayClassNames)
new const g_maxClip[SPRAY_WEAPONS] =
{
    30, 30, 30, 30, 25, 35, 30, 20, 100, 50, 30, 30, 30, 25, 20
};

new bool:g_keySet[SPRAY_WEAPONS][SPRAY_STEPS + 1];
new Float:g_keyPitch[SPRAY_WEAPONS][SPRAY_STEPS + 1];
new Float:g_keyYaw[SPRAY_WEAPONS][SPRAY_STEPS + 1];
new bool:g_configOverride[SPRAY_WEAPONS];
new g_configOverrideWeapons; // koliko oruzja je uzelo pattern iz csgo_spray_patterns.ini

new g_pEnabled;
new g_pStrength;
new g_pVertScale;
new g_pHorizScale;
new g_pResetTime;
new g_pTrainer;
new g_pNoRecoil;         // no-recoil mod za merenje patterna / trening
new g_pPerfectAccuracy;   // 0 random spread dok stojis/cucis
new g_pViewbob;           // CS:GO-like viewmodel bob

// Pattern po igracu: broj metaka u trenutnoj seriji + vreme zadnjeg hica
new g_sprayStep[MAX_PLAYERS + 1];
new Float:g_lastFire[MAX_PLAYERS + 1];

// Generisani kumulativni patterni (raw, pre easy scale-a):
// [oruzje][metak 0..29][0=pitch (neg=up), 1=yaw (pos=desno)]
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
    g_pVertScale = register_cvar("csgo_spray_vertical_scale", "0.85");
    g_pHorizScale = register_cvar("csgo_spray_horizontal_scale", "0.65");
    g_pResetTime = register_cvar("csgo_spray_reset_time", "0.40");
    g_pTrainer = register_cvar("csgo_spray_trainer", "0");
    g_pNoRecoil = register_cvar("csgo_spray_norecoil", "0");   // 1 = view ne kickuje (pogledaj gde metci idu)
    g_pPerfectAccuracy = register_cvar("csgo_spray_perfect_accuracy", "1");
    g_pViewbob = register_cvar("csgo_spray_viewbob", "1");

    register_clcmd("say /sprayguide", "CmdSprayGuide", 0, "- pattern + tacke trenutnog oruzja");
    register_clcmd("say_team /sprayguide", "CmdSprayGuide", 0, "- pattern + tacke trenutnog oruzja");
    register_clcmd("say /spray", "CmdSprayToggleMenu", 0, "- spray podesavanja");
    register_clcmd("say_team /spray", "CmdSprayToggleMenu", 0, "- spray podesavanja");
    register_concmd("csgo_spray_status", "CmdSprayStatus", ADMIN_ALL, "- ispis ucitanih spray patterna");
    register_concmd("csgo_spray_reload", "CmdSprayReload", ADMIN_ALL, "- reload csgo_spray_patterns.ini");

    for (new i = 0; i < sizeof(g_sprayClassNames); i++)
    {
        RegisterHam(Ham_Weapon_PrimaryAttack, g_sprayClassNames[i], "FwdWeaponFirePre", 0);
        RegisterHam(Ham_Weapon_PrimaryAttack, g_sprayClassNames[i], "FwdWeaponFire", 1);
        RegisterHam(Ham_Item_Deploy, g_sprayClassNames[i], "FwdWeaponDeploy", 1);
    }

    RegisterHam(Ham_Spawn, "player", "FwdPlayerSpawn", 1);
    RegisterHam(Ham_Killed, "player", "FwdPlayerKilled", 0);

    g_syncHud = CreateHudSyncObj();

    InitDefaultKeyframes();
    GeneratePatterns();

    server_print("[CS:GO Spray] v%s inicijalizovan (%d oruzja, %d metaka, CS:GO-like keyframe patterni)",
        VERSION, SPRAY_WEAPONS, SPRAY_STEPS);
}

public plugin_precache()
{
    // Dedicated additive glow dot za /sprayguide vizualizaciju.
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

ResetWeaponDefaults(w)
{
    g_configOverride[w] = false;

    for (new s = 1; s <= SPRAY_STEPS; s++)
    {
        g_keySet[w][s] = false;
        g_keyPitch[w][s] = 0.0;
        g_keyYaw[w][s] = 0.0;
    }

    for (new k = 0; k < SPRAY_DEFAULT_KEYS; k++)
    {
        new step = g_kfGrid[k];
        g_keySet[w][step] = true;
        g_keyPitch[w][step] = g_defaultKfPitch[w][k];
        g_keyYaw[w][step] = g_defaultKfYaw[w][k];
    }
}

InitDefaultKeyframes()
{
    for (new w = 0; w < SPRAY_WEAPONS; w++)
        ResetWeaponDefaults(w);
}

LoadPatternsConfig()
{
    InitDefaultKeyframes();
    g_configOverrideWeapons = 0;

    new filePath[160], configsDir[80];

    get_localinfo("amxx_configsdir", configsDir, charsmax(configsDir));
    formatex(filePath, charsmax(filePath), "%s/csgo_spray_patterns.ini", configsDir);

    if (!file_exists(filePath))
    {
        GeneratePatterns();
        server_print("[CS:GO Spray] Nema config fajla (%s) - koriste se default patterni.", filePath);
        return;
    }

    new file = fopen(filePath, "r");

    if (!file)
    {
        GeneratePatterns();
        return;
    }

    new line[128], className[32], strStep[16], strPitch[16], strYaw[16];
    new step, Float:pitch, Float:yaw, pos;
    new overrideCount = 0;

    while (!feof(file))
    {
        fgets(file, line, charsmax(line));
        trim(line);

        if (!line[0] || line[0] == ';' || line[0] == '/' || line[0] == '#')
            continue;

        // Format: weapon_xxx <metak 1..30> <pitch> <yaw>
        // Napomena: AMXX parse() sluzi za string tokene (buffer, len parove),
        // zato koristimo argparse() za citanje 4 odvojena tokena.
        if ((pos = argparse(line, 0, className, charsmax(className))) == -1)
            continue;

        if ((pos = argparse(line, pos, strStep, charsmax(strStep))) == -1)
            continue;

        if ((pos = argparse(line, pos, strPitch, charsmax(strPitch))) == -1)
            continue;

        if ((pos = argparse(line, pos, strYaw, charsmax(strYaw))) == -1)
            continue;

        step = str_to_num(strStep);

        if (step < 1 || step > SPRAY_STEPS)
            continue;

        pitch = str_to_float(strPitch);
        yaw = str_to_float(strYaw);

        for (new w = 0; w < SPRAY_WEAPONS; w++)
        {
            if (!equal(className, g_sprayClassNames[w]))
                continue;

            if (!g_configOverride[w])
            {
                g_configOverride[w] = true;
                overrideCount++;

                for (new s = 1; s <= SPRAY_STEPS; s++)
                    g_keySet[w][s] = false;
            }

            g_keySet[w][step] = true;
            g_keyPitch[w][step] = pitch;
            g_keyYaw[w][step] = yaw;
            break;
        }
    }

    fclose(file);

    // Ako je override nepotpun (manje od 2 tacke), vrati ugradjeni pattern.
    for (new w = 0; w < SPRAY_WEAPONS; w++)
    {
        if (!g_configOverride[w])
            continue;

        new count = 0;

        for (new s = 1; s <= SPRAY_STEPS; s++)
        {
            if (g_keySet[w][s])
                count++;
        }

        if (count < 2)
            ResetWeaponDefaults(w);
    }

    g_configOverrideWeapons = overrideCount;
    GeneratePatterns();
    server_print("[CS:GO Spray] Patterni ucitani iz config-a (%d oruzja override).", overrideCount);
}

public CmdSprayReload(id, level, cid)
{
    LoadPatternsConfig();
    console_print(id, "[CS:GO Spray] Reload zavrsen (%d oruzja override).", g_configOverrideWeapons);
    return PLUGIN_HANDLED;
}

// ---------- Interpolacija keyframe-a u 30-metni pattern ----------
GeneratePatterns()
{
    for (new w = 0; w < SPRAY_WEAPONS; w++)
    {
        for (new s = 1; s <= SPRAY_STEPS; s++)
        {
            if (g_keySet[w][s])
            {
                g_pattern[w][s - 1][0] = g_keyPitch[w][s];
                g_pattern[w][s - 1][1] = g_keyYaw[w][s];
                continue;
            }

            new prev = s - 1;
            while (prev >= 1 && !g_keySet[w][prev]) prev--;

            new next = s + 1;
            while (next <= SPRAY_STEPS && !g_keySet[w][next]) next++;

            if (prev < 1)
                prev = (next <= SPRAY_STEPS) ? next : 1;

            if (next > SPRAY_STEPS)
                next = prev;

            if (prev < 1 || next < 1)
            {
                g_pattern[w][s - 1][0] = 0.0;
                g_pattern[w][s - 1][1] = 0.0;
            }
            else if (prev == next)
            {
                g_pattern[w][s - 1][0] = g_keyPitch[w][prev];
                g_pattern[w][s - 1][1] = g_keyYaw[w][prev];
            }
            else
            {
                new Float:t = float(s - prev) / float(next - prev);
                g_pattern[w][s - 1][0] = g_keyPitch[w][prev] + (g_keyPitch[w][next] - g_keyPitch[w][prev]) * t;
                g_pattern[w][s - 1][1] = g_keyYaw[w][prev] + (g_keyYaw[w][next] - g_keyYaw[w][prev]) * t;
            }
        }
    }
}

stock WeaponIdToSprayIndex(weapon)
{
    switch (weapon)
    {
        case CSW_AK47: return 0;
        case CSW_M4A1: return 1;
        case CSW_AUG: return 2;
        case CSW_SG552: return 3;
        case CSW_FAMAS: return 4;
        case CSW_GALIL: return 5;
        case CSW_SG550: return 6;
        case CSW_G3SG1: return 7;
        case CSW_M249: return 8;
        case CSW_P90: return 9;
        case CSW_MP5NAVY: return 10;
        case CSW_MAC10: return 11;
        case CSW_TMP: return 12;
        case CSW_UMP45: return 13;
        case CSW_GLOCK18: return 14;
    }

    return -1;
}

stock GetSprayWeaponIndex(ent)
{
    if (!pev_valid(ent))
        return -1;

    return WeaponIdToSprayIndex(weapon_entity(ent));
}

// ---------- Hookovi ----------
public FwdWeaponDeploy(ent)
{
    new id = pev(ent, pev_owner);

    if (id < 1 || id > MAX_PLAYERS)
        return HAM_IGNORED;

    g_sprayStep[id] = 0;
    g_lastFire[id] = 0.0;

    // Cist pocetak posle promene oruzja (nema zaostalog recoil-a).
    new Float:zero[3];
    set_pev(id, pev_punchangle, zero);

    RemoveSprayDots(id);

    return HAM_IGNORED;
}

public FwdPlayerSpawn(id)
{
    g_sprayStep[id] = 0;
    g_lastFire[id] = 0.0;

    RemoveSprayDots(id);

    if (get_pcvar_num(g_pViewbob) && !is_user_bot(id) && !is_user_hltv(id))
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
    g_sprayStep[id] = 0;
    g_lastFire[id] = 0.0;
    RemoveSprayDots(id);
}

// Pre-hook: ocisti CS 1.6 random spread PRE nego sto engine izracuna metak.
// Samo kada igrac stoji/cuci na zemlji; u pokretu i skoku ostaje normalna
// CS:GO/CS 1.6 nepouzdanost. Takodje detektuje novi burst posle pauze i
// cisti zaostali recoil da prvi metak ide tacno u centar.
public FwdWeaponFirePre(ent)
{
    if (!get_pcvar_num(g_pEnabled) || !pev_valid(ent))
        return HAM_IGNORED;

    new id = pev(ent, pev_owner);

    if (id < 1 || id > MAX_PLAYERS || !is_user_alive(id))
        return HAM_IGNORED;

    static Float:now;
    now = get_gametime();

    new Float:resetTime = get_pcvar_float(g_pResetTime);

    if (resetTime < 0.1)
        resetTime = 0.1;

    if (g_sprayStep[id] > 0 && now - g_lastFire[id] > resetTime)
    {
        g_sprayStep[id] = 0;

        static Float:zero[3];
        set_pev(id, pev_punchangle, zero);
    }

    if (get_pcvar_num(g_pPerfectAccuracy) && IsAccurateStance(id))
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

    new w = GetSprayWeaponIndex(ent);

    if (w < 0)
        return HAM_IGNORED;

    static Float:now;
    now = get_gametime();

    new Float:resetTime = get_pcvar_float(g_pResetTime);

    if (resetTime < 0.1)
        resetTime = 0.1;

    // tap-fire reset: pauza > reset_time = nova serija (CS:GO-like)
    if (g_lastFire[id] > 0.0 && now - g_lastFire[id] > resetTime)
        g_sprayStep[id] = 0;

    g_lastFire[id] = now;

    if (get_pcvar_num(g_pTrainer))
        set_pdata_int(ent, OFFSET_CLIP, g_maxClip[w], OFFSET_ITEM_LINUX);

    new step = g_sprayStep[id];

    if (step < 0)
        step = 0;

    if (step >= SPRAY_STEPS)
        step = SPRAY_STEPS - 1;

    new Float:strength = get_pcvar_float(g_pStrength);
    new Float:vScale = get_pcvar_float(g_pVertScale);
    new Float:hScale = get_pcvar_float(g_pHorizScale);

    new Float:punch[3];

    if (get_pcvar_num(g_pNoRecoil))
    {
        punch[0] = 0.0;
        punch[1] = 0.0;
        punch[2] = 0.0;

        set_pev(id, pev_punchangle, punch);
    }
    else
    {
        // Engine vec je dodao svoj random recoil (KickBack) - mi ga POTPUNO
        // zamenjujemo deterministickim CS:GO-like patternom.
        // pitch: negativno = gore; yaw: pattern + = desno, engine yaw - = desno.
        punch[0] = g_pattern[w][step][0] * vScale * strength;
        punch[1] = -g_pattern[w][step][1] * hScale * strength;
        punch[2] = 0.0;

        set_pev(id, pev_punchangle, punch);
    }

    if (get_pcvar_num(g_pPerfectAccuracy) && IsAccurateStance(id))
        set_pdata_float(ent, OFFSET_ACCURACY, 0.0, OFFSET_ITEM_LINUX);

    if (g_sprayStep[id] < SPRAY_STEPS)
        g_sprayStep[id]++;

    // HUD u trainer modu
    if (get_pcvar_num(g_pTrainer))
    {
        new shown = g_sprayStep[id];

        if (shown < 1)
            shown = 1;
        else if (shown > SPRAY_STEPS)
            shown = SPRAY_STEPS;

        new Float:effPitch = g_pattern[w][step][0] * vScale * strength;
        new Float:effYaw = g_pattern[w][step][1] * hScale * strength;

        set_hudmessage(255, 255, 255, -1.0, 0.85, 0, 0.0, 0.25, 0.0, 0.0, -1);
        ShowSyncHudMsg(id, g_syncHud, "SPRAY TRAINER - %s | metak %d/%d^nvert %+.2f | horiz %+.2f (V %.2f H %.2f x %.2f)",
            g_sprayDisplayNames[w], shown, SPRAY_STEPS, effPitch, effYaw, vScale, hScale, strength);
    }

    return HAM_IGNORED;
}

// ---------- Komande ----------
public CmdSprayGuide(id)
{
    if (!is_user_alive(id))
    {
        client_print_color(id, print_chat, "^4[Spray]^1 Mora biti ziv da vidis pattern.");
        return PLUGIN_HANDLED;
    }

    new w = WeaponIdToSprayIndex(get_user_weapon(id));

    if (w < 0)
    {
        client_print_color(id, print_chat, "^4[Spray]^1 Trenutno oruzje nema definisan pattern (uzmi automatsku pusku, SMG ili Glock-18).");
        return PLUGIN_HANDLED;
    }

    new Float:strength = get_pcvar_float(g_pStrength);
    new Float:vScale = get_pcvar_float(g_pVertScale);
    new Float:hScale = get_pcvar_float(g_pHorizScale);

    client_print_color(id, print_chat, "^4[Spray]^1 Pattern za^3 %s^1 (CS:GO-like; easy V %.2f H %.2f):", g_sprayDisplayNames[w], vScale, hScale);

    for (new s = 0; s < SPRAY_STEPS; s++)
    {
        new Float:effPitch = g_pattern[w][s][0] * vScale * strength;
        new Float:effYaw = g_pattern[w][s][1] * hScale * strength;

        client_print(id, print_console, "  metak %2d: vert %+.2f, horiz %+.2f", s + 1, effPitch, effYaw);
    }

    // Crta se projekcija pattern-a kao sprite tacke ispred igraca
    ShowSprayDots(id, w);

    client_print_color(id, print_chat, "^4[Spray]^1 Tacke ispred tebe = putanja spreja (metak 1..30); ^3povlaci mis suprotno^1 od tacki. Detalji u konzoli (~).");

    return PLUGIN_HANDLED;
}

public CmdSprayToggleMenu(id)
{
    if (!get_pcvar_num(g_pEnabled))
    {
        client_print_color(id, print_chat, "^4[Spray]^1 Sistem je trenutno iskljucen (csgo_spray_enabled 0).");
        return PLUGIN_HANDLED;
    }

    new Float:strength = get_pcvar_float(g_pStrength);
    new Float:vScale = get_pcvar_float(g_pVertScale);
    new Float:hScale = get_pcvar_float(g_pHorizScale);

    client_print_color(id, print_chat, "^4[Spray]^1 CS:GO-like patterni aktivni za %d oruzja (easy V %.2f H %.2f, jacina %.2f). Vodic: ^3say /sprayguide",
        SPRAY_WEAPONS, vScale, hScale, strength);

    if (get_pcvar_num(g_pTrainer))
        client_print_color(id, print_chat, "^4[Spray]^1 Trainer mod AKTIVAN (beskonacna municija + HUD).");

    return PLUGIN_HANDLED;
}

public CmdSprayStatus(id, level, cid)
{
    new Float:strength = get_pcvar_float(g_pStrength);
    new Float:vScale = get_pcvar_float(g_pVertScale);
    new Float:hScale = get_pcvar_float(g_pHorizScale);
    new Float:resetTime = get_pcvar_float(g_pResetTime);

    console_print(id, "[CS:GO Spray] v%s | oruzja=%d | step=%d | V=%.2f H=%.2f x %.2f | reset=%.2fs | config_override=%d | enabled=%d trainer=%d",
        VERSION, SPRAY_WEAPONS, SPRAY_STEPS, vScale, hScale, strength, resetTime, g_configOverrideWeapons,
        get_pcvar_num(g_pEnabled), get_pcvar_num(g_pTrainer));

    for (new w = 0; w < SPRAY_WEAPONS; w++)
    {
        new Float:maxClimb = 0.0;
        new Float:maxRight = 0.0;
        new Float:maxLeft = 0.0;

        for (new s = 0; s < SPRAY_STEPS; s++)
        {
            new Float:effPitch = g_pattern[w][s][0] * vScale * strength;
            new Float:effYaw = g_pattern[w][s][1] * hScale * strength;

            if (effPitch < maxClimb)
                maxClimb = effPitch;

            if (effYaw > maxRight)
                maxRight = effYaw;

            if (effYaw < maxLeft)
                maxLeft = effYaw;
        }

        console_print(id, "  %s (%s): climb %.2f deg, right +%.2f, left %.2f",
            g_sprayDisplayNames[w], g_sprayClassNames[w], -maxClimb, maxRight, maxLeft);
    }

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

    new Float:strength = get_pcvar_float(g_pStrength);
    new Float:vScale = get_pcvar_float(g_pVertScale);
    new Float:hScale = get_pcvar_float(g_pHorizScale);

    for (new s = 0; s < SPRAY_STEPS; s++)
    {
        // 1 stepen na 900u udaljenosti ~= 900 * tan(1 deg) ~= 15.7u
        // Pattern: pitch negativan = gore; yaw pozitivan = desno.
        new Float:horiz = g_pattern[w][s][1] * hScale * strength * 15.7;
        new Float:vert = -g_pattern[w][s][0] * vScale * strength * 15.7;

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

        // Prve tacke svetlije (pocetak patterna)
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
