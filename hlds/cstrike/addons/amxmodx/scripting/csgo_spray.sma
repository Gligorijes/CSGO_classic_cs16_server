#include <amxmodx>
#include <fakemeta>
#include <cstrike>
#include <hamsandwich>

#define PLUGIN "CS:GO Spray (Valorant)"
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

#define SPRAY_STEPS 30
#define SPRAY_WEAPONS 13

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

new const g_sprayParams[SPRAY_WEAPONS][SprayParams] =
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

new g_pEnabled;
new g_pStrength;

// Pattern po igracu: trenutno oruzje (index) + broj metaka u seriji
new g_sprayWeapon[33];
new g_sprayStep[33];
new Float:g_lastFire[33];

// Generisani patterni (kumulativni uglovi): [oruzje][metak][0=pitch,1=yaw]
new Float:g_pattern[SPRAY_WEAPONS][SPRAY_STEPS][2];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_spray_enabled", "1");
    g_pStrength = register_cvar("csgo_spray_strength", "1.0");

    register_clcmd("say /sprayguide", "CmdSprayGuide", 0, "- prikazuje pattern trenutnog oruzja");
    register_clcmd("say /spray", "CmdSprayToggleMenu", 0, "- meni za spray podesavanja");

    for (new i = 0; i < sizeof(g_sprayClassNames); i++)
    {
        RegisterHam(Ham_Weapon_PrimaryAttack, g_sprayClassNames[i], "FwdWeaponFire", 1);
        RegisterHam(Ham_Item_Deploy, g_sprayClassNames[i], "FwdWeaponDeploy", 1);
    }

    RegisterHam(Ham_Spawn, "player", "FwdPlayerSpawn", 1);

    GeneratePatterns();

    server_print("[CS:GO Spray] v%s inicijalizovan (%d oruzja)", VERSION, SPRAY_WEAPONS);
}

// ---------- Generisanje Valorant-stil pattern-a ----------
// Vertikala: zasićujuća kriva (brzi rast na pocetku, kasnije stabilno).
// Horizontalno: blagi sinus sway — ucitljivo, bez naglih skokova.
GeneratePatterns()
{
    for (new w = 0; w < sizeof(g_sprayParams); w++)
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

    if (id < 1 || id > 32)
        return HAM_IGNORED;

    ResetSpray(id, ent);

    return HAM_IGNORED;
}

public FwdPlayerSpawn(id)
{
    g_sprayWeapon[id] = -1;
    g_sprayStep[id] = 0;
}

public FwdWeaponFire(ent)
{
    if (!get_pcvar_num(g_pEnabled))
        return HAM_IGNORED;

    new id = pev(ent, pev_owner);

    if (id < 1 || id > 32 || !is_user_alive(id))
        return HAM_IGNORED;

    // tap-fire reset: pauza > 0.15s = nova serija (kao Valorant)
    if (get_gametime() - g_lastFire[id] > 0.15)
        g_sprayStep[id] = 0;

    g_lastFire[id] = get_gametime();

    // index oruzja po classname (bez pdata offset rizika)
    new className[32];
    pev(ent, pev_classname, className, charsmax(className));

    new w = -1;

    for (new i = 0; i < sizeof(g_sprayClassNames); i++)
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
    punch[0] = g_pattern[w][step][0] * strength;
    punch[1] = g_pattern[w][step][1] * strength;
    punch[2] = 0.0;

    // Engine vec je dodao svoj random recoil — mi ga POTPUNO zamenjujemo
    // deterministickim patternom (pitch negativan = gore).
    set_pev(id, pev_punchangle, punch);

    g_sprayStep[id]++;

    return HAM_IGNORED;
}

ResetSpray(id, ent)
{
    g_sprayStep[id] = 0;

    new className[32];
    pev(ent, pev_classname, className, charsmax(className));

    for (new i = 0; i < sizeof(g_sprayClassNames); i++)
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

    client_print_color(id, print_chat, "^4[Spray]^1 Pattern za^3 %s^1 (prvih 8 metaka, stepeni):", g_sprayClassNames[w]);

    for (new s = 0; s < 8 && s < SPRAY_STEPS; s++)
    {
        client_print(id, print_console, "  metak %2d: vert %.2f, horiz %+.2f", s + 1, g_pattern[w][s][0], g_pattern[w][s][1]);
    }

    client_print_color(id, print_chat, "^4[Spray]^1 Detalji u konzoli (~). Povlaci dole po patternu — sprej je ucitljiv.");

    return PLUGIN_HANDLED;
}

public CmdSprayToggleMenu(id)
{
    if (!get_pcvar_num(g_pEnabled))
    {
        client_print_color(id, print_chat, "^4[Spray]^1 Sistem je trenutno iskljucen (csgo_spray_enabled 0).");
        return PLUGIN_HANDLED;
    }

    client_print_color(id, print_chat, "^4[Spray]^1 Pattern sistem aktivan za 13 oruzja. Vodič: ^3say /sprayguide");

    return PLUGIN_HANDLED;
}