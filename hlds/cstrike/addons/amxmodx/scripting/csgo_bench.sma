// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <amxmisc>
#include <fakemeta>
#include <cstrike>
#include <hamsandwich>

#define PLUGIN "CS:GO Bench (Hitreg)"
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

// Distancijalni bucketi za merenje tacnosti pogodaka.
enum { B_NEAR = 0, B_MID, B_LONG, B_XLONG, B_MAX };

new const g_szBucketNames[B_MAX][] =
{
    "<400u", "400-1000u", "1000-1800u", ">1800u"
};

new g_pEnabled;
new g_pAutoFill;
new g_fillTarget;
new g_fillStep;

// Per-igrac brojaci (bucketi: [shots][hits])
new g_shots[MAX_PLAYERS + 1][B_MAX];
new g_hits[MAX_PLAYERS + 1][B_MAX];

// Jitter merenje pomocu 1s taska
new Float:g_nextExpect;
new g_jitterSamples;
new Float:g_jitterAbsSum;
new Float:g_jitterMax;
new g_spikeCount;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_bench_enabled", "1");
    g_pAutoFill = register_cvar("csgo_bench_autofill", "0");

    register_clcmd("say /bench", "CmdReportPublic", 0, "- prikazu bench izvestaj");
    register_concmd("amx_bench", "CmdReportConsole", ADMIN_CVAR, "- bench izvestaj u konzoli");
    register_concmd("amx_bench_reset", "CmdBenchReset", ADMIN_CVAR, "- resetuje brojace");
    register_concmd("amx_bench_bots", "CmdBenchBots", ADMIN_CVAR, "<n> - n botova po timu (8v8 worst case)");

    // Brojanje pucnjeva po oruzju (hamsandwich zahteva classname po oruzju)
    new const weapons[][] =
    {
        "weapon_ak47", "weapon_m4a1", "weapon_aug", "weapon_sg552",
        "weapon_famas", "weapon_galil", "weapon_m249", "weapon_p90",
        "weapon_mp5navy", "weapon_mac10", "weapon_tmp", "weapon_ump45",
        "weapon_scout", "weapon_awp", "weapon_g3sg1", "weapon_sg550",
        "weapon_deagle", "weapon_usp", "weapon_glock18", "weapon_p228",
        "weapon_fiveseven", "weapon_elite"
    };

    for (new i = 0; i < sizeof(weapons); i++)
        RegisterHam(Ham_Weapon_PrimaryAttack, weapons[i], "FwdWeaponFire", 0);

    RegisterHam(Ham_TakeDamage, "player", "FwdTakeDamage", 0);

    g_nextExpect = get_gametime() + 1.0;
    set_task(1.0, "TaskJitter", .flags = "b");

    server_print("[CS:GO Bench] v%s inicijalizovan (say /bench za izvestaj)", VERSION);
}

ResetCounters()
{
    for (new i = 1; i < 33; i++)
    {
        for (new b = 0; b < B_MAX; b++)
        {
            g_shots[i][b] = 0;
            g_hits[i][b] = 0;
        }
    }

    g_jitterSamples = 0;
    g_jitterAbsSum = 0.0;
    g_jitterMax = 0.0;
    g_spikeCount = 0;
}

public FwdWeaponFire(ent)
{
    if (!get_pcvar_num(g_pEnabled) || !pev_valid(ent))
        return HAM_IGNORED;

    new id = pev(ent, pev_owner);

    if (id < 1 || id > MAX_PLAYERS || !is_user_alive(id))
        return HAM_IGNORED;

    // bucket merimo po razdaljini do najblizeg zivog neprijatelja u trenutku pucnja
    new bucket = BucketFor(NearestEnemyDistance(id));

    g_shots[id][bucket]++;

    return HAM_IGNORED;
}

public FwdTakeDamage(victim, inflictor, attacker, Float:damage, damagebits)
{
    if (!get_pcvar_num(g_pEnabled) || damage <= 0.0)
        return HAM_IGNORED;

    if (attacker < 1 || attacker > MAX_PLAYERS || attacker == victim)
        return HAM_IGNORED;

    // isti bucket kao i pri pucnju: izmedju napadaca i zrtve
    new Float:attOrigin[3], Float:vicOrigin[3];
    pev(attacker, pev_origin, attOrigin);
    pev(victim, pev_origin, vicOrigin);

    new bucket = BucketFor(get_distance_f(attOrigin, vicOrigin));

    g_hits[attacker][bucket]++;

    return HAM_IGNORED;
}

BucketFor(Float:dist)
{
    if (dist < 400.0) return B_NEAR;
    if (dist < 1000.0) return B_MID;
    if (dist < 1800.0) return B_LONG;
    return B_XLONG;
}

Float:NearestEnemyDistance(self)
{
    new Float:best = 99999.0;
    new CsTeams:myTeam = cs_get_user_team(self);
    new Float:o[3];
    pev(self, pev_origin, o);

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (i == self || !is_user_alive(i))
            continue;

        if (cs_get_user_team(i) == myTeam)
            continue;

        new Float:o2[3];
        pev(i, pev_origin, o2);

        new Float:dist = get_distance_f(o, o2);

        if (dist < best)
            best = dist;
    }

    return best;
}

public TaskJitter()
{
    new Float:now = get_gametime();
    new Float:delta = now - (g_nextExpect - 1.0);

    new Float:dev = floatabs(delta - 1.0);

    if (dev < 10.0)   // ignorisi prve tickove i velike pauze (map change)
    {
        g_jitterSamples++;
        g_jitterAbsSum += dev;

        if (dev > g_jitterMax)
            g_jitterMax = dev;

        // Spikes logujemo sa timestampom da se mogu korelirati sa qconsole.log
        if (dev > 0.02)
        {
            log_to_file("bench.log", "SPIKE %.4fs at gametime %.1f", dev, now);
            g_spikeCount++;
        }
    }

    g_nextExpect = now + 1.0;
}

BuildReport(output[], len, id)
{
    new name[32];
    get_user_name(id, name, charsmax(name));

    new szLine[128], szPct[16], szJitter[64];

    if (g_jitterSamples)
    {
        formatex(szJitter, charsmax(szJitter), " | Tick jitter: avg %.3fs, max %.3fs (n=%d, spikes>20ms: %d)",
            g_jitterAbsSum / float(g_jitterSamples), g_jitterMax, g_jitterSamples, g_spikeCount);
    }
    else
    {
        formatex(szJitter, charsmax(szJitter), " | Tick jitter: nema uzoraka");
    }

    formatex(output, len, "^4[Bench]^1 %s:", name);

    new total_shots = 0, total_hits = 0;

    for (new b = 0; b < B_MAX; b++)
    {
        total_shots += g_shots[id][b];
        total_hits += g_hits[id][b];

        if (g_shots[id][b])
            formatex(szPct, charsmax(szPct), "%0.1f%%", 100.0 * float(g_hits[id][b]) / float(g_shots[id][b]));
        else
            formatex(szPct, charsmax(szPct), "-");

        formatex(szLine, charsmax(szLine), "^n   %-10s pucnjeva:^3 %d^1 | pogodaka:^3 %d^1 (%s)",
            g_szBucketNames[b], g_shots[id][b], g_hits[id][b], szPct);

        format(output, len, "%s%s", output, szLine);
    }

    if (total_shots)
        formatex(szPct, charsmax(szPct), "%0.1f%%", 100.0 * float(total_hits) / float(total_shots));
    else
        formatex(szPct, charsmax(szPct), "-");

    formatex(szLine, charsmax(szLine), "^n   UKUPNO:^3 %d^1 pucnjeva,^3 %d^1 pogodaka (%s)%s",
        total_shots, total_hits, szPct, szJitter);

    format(output, len, "%s%s", output, szLine);
}

public CmdReportPublic(id)
{
    new output[512];

    BuildReport(output, charsmax(output), id);
    client_print_color(id, print_chat, "%s", output);

    if (!get_pcvar_num(g_pEnabled))
        client_print_color(id, print_chat, "^4[Bench]^1 Napomena: csgo_bench_enabled = 0, brojaci ne rastu.");

    return PLUGIN_HANDLED;
}

public CmdReportConsole(id, level, cid)
{
    if (!cmd_access(id, level, cid, 1))
        return PLUGIN_HANDLED;

    new target[32], output[512];

    if (read_argc() > 1)
    {
        read_argv(1, target, charsmax(target));

        new player = cmd_target(id, target, CMDTARGET_ALLOW_SELF);

        if (!player)
            return PLUGIN_HANDLED;

        BuildReport(output, charsmax(output), player);
    }
    else
    {
        formatex(output, charsmax(output), "Tick jitter: avg %.4fs, max %.4fs (n=%d, spikes>20ms: %d)",
            g_jitterSamples ? g_jitterAbsSum / float(g_jitterSamples) : 0.0, g_jitterMax, g_jitterSamples, g_spikeCount);
    }

    console_print(id, "%s", output);
    log_to_file("bench.log", "%s", output);

    return PLUGIN_HANDLED;
}

public CmdBenchReset(id, level, cid)
{
    if (!cmd_access(id, level, cid, 1))
        return PLUGIN_HANDLED;

    ResetCounters();

    console_print(id, "[Bench] Brojaci resetovani.");

    return PLUGIN_HANDLED;
}

public plugin_cfg()
{
    // server.cfg se izvrsava NAKON plugin_cfg — cvor citamo kasnije (10s),
    // da se 8v8 fill pokrene tek kad je csgo_bench_autofill ucitan
    set_task(10.0, "TaskDelayedAutoFill");
}

public TaskDelayedAutoFill()
{
    new auto = get_pcvar_num(g_pAutoFill);

    if (auto > 0)
        StartFillBots(auto);
}

public TaskStartFill(target)
{
    StartFillBots(target);
}

StartFillBots(target)
{
    server_print("[Bench] Fill %d botova po timu...", target);

    server_cmd("yb kick all");

    g_fillTarget = target;
    g_fillStep = 0;

    set_task(1.0, "TaskAddBot");
}

public TaskAddBot()
{
    if (g_fillStep >= g_fillTarget * 2)
        return;

    server_cmd("yb add");

    g_fillStep++;
    set_task(0.35, "TaskAddBot");
}

public CmdBenchBots(id, level, cid)
{
    if (!cmd_access(id, level, cid, 2))
        return PLUGIN_HANDLED;

    new arg[4];
    read_argv(1, arg, charsmax(arg));

    new n = str_to_num(arg);

    if (n < 1 || n > 8)
    {
        console_print(id, "[Bench] Koristenje: amx_bench_bots <1-8>  (8 = 8v8 worst case)");
        return PLUGIN_HANDLED;
    }

    StartFillBots(n);

    console_print(id, "[Bench] Dodajem %d botova po timu...", n);

    return PLUGIN_HANDLED;
}

public client_putinserver(id)
{
    // Resetujemo licne brojace pri ulasku
    for (new b = 0; b < B_MAX; b++)
    {
        g_shots[id][b] = 0;
        g_hits[id][b] = 0;
    }
}