// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <engine>
#include <hamsandwich>

#define PLUGIN "CS2 Smoke (volumetric approx)"
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

// Custom (Gl): CS2-style smoke apiksimacija na Gold engineu.
// Umesto jednom "puff" efekta — PERSISTENTNI klaster mekih spriteva koji
// raste (2s do punog radijusa), miruje i na kraju bledi. Dodato:
// bullet-interakcija — metak koji zavrsi unutar oblaka dima otvara
// privremeni "otvor" (sprite burst), kao u CS:GO 2.

#define SMOKE_LIFE        18.0    // ukupno vreme zivota
#define SMOKE_GROW        2.0     // koliko brzo dize pun radijus
#define SMOKE_MAX_R       120.0   // pun radijus oblaka
#define SMOKE_SPRITES     14      // spriteva po oblaku (manje = manje blješti)
#define SMOKE_MAX_CLOUDS  8       // max istovremenih oblaka
#define SMOKE_UPDATE      0.08    // interval update-a oblaka
#define SMOKE_ID          679
#define SMOKE_ALPHA       150.0   // max alpha (transparentno, bez additive glow-a)

new g_smokeSpr;
new g_pEnabled;

// Oblaci: sprajt entiteti, centar, vreme starta, pravci po sprajtu
new g_cloudEnt[SMOKE_MAX_CLOUDS][SMOKE_SPRITES];
new Float:g_cloudCenter[SMOKE_MAX_CLOUDS][3];
new Float:g_cloudStart[SMOKE_MAX_CLOUDS];
new Float:g_cloudDir[SMOKE_MAX_CLOUDS][SMOKE_SPRITES][3];
new g_cloudScale[SMOKE_MAX_CLOUDS][SMOKE_SPRITES];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_cs2smoke_enabled", "1");

    register_forward(FM_SetModel, "fwd_set_model", 0);
    // Fix: FM_TraceLine had wrong signature; use Ham_TraceAttack for bullet-smoke interaction
    RegisterHam(Ham_TraceAttack, "worldspawn", "fwd_traceline", 1);

    RegisterHam(Ham_Think, "grenade", "fwd_think_grenade", 0);
    register_logevent("ev_round_end", 2, "1=Round_End");

    server_print("[CS2 Smoke] v%s inicijalizovan (%d spriteva/oblak)", VERSION, SMOKE_SPRITES);
}

public plugin_precache()
{
    g_smokeSpr = precache_model("sprites/trinity_cubes/sg_smoke.spr");
}

public plugin_cfg()
{
    // ciscenje entiteta iz prethodne mape
    new ent = -1;

    while ((ent = find_ent_by_class(ent, "cs2smoke_spr")))
        remove_entity(ent);
}

// ---------- Detekcija smoke granate ----------
public fwd_set_model(ent, model[])
{
    if (!get_pcvar_num(g_pEnabled)) return FMRES_IGNORED;

    if (!pev_valid(ent)) return FMRES_IGNORED;

    static className[9];

    pev(ent, pev_classname, className, charsmax(className));

    if (equal(className, "grenade") && containi(model, "smokegrenade") != -1)
        set_pev(ent, pev_iuser3, SMOKE_ID);

    return FMRES_IGNORED;
}

// ---------- Eksplozija + zivotni ciklus ----------
public fwd_think_grenade(ent)
{
    if (!get_pcvar_num(g_pEnabled)) return HAM_IGNORED;

    if (!pev_valid(ent) || pev(ent, pev_iuser3) != SMOKE_ID)
        return HAM_IGNORED;

    static Float:damageTime, Float:gameTime;

    pev(ent, pev_dmgtime, damageTime);
    gameTime = get_gametime();

    if (gameTime < damageTime)
        return HAM_IGNORED;

    if (!pev(ent, pev_iuser4))
    {
        // prvi "boom" — pravimo oblak
        set_pev(ent, pev_iuser4, 1);
        set_pev(ent, pev_dmgtime, gameTime + SMOKE_LIFE);

        emit_sound(ent, CHAN_WEAPON, "weapons/sg_explode.wav", VOL_NORM, ATTN_NORM, 0, PITCH_NORM);

        static Float:origin[3];

        pev(ent, pev_origin, origin);

        spawn_cloud(origin);
    }
    else if (gameTime >= damageTime)
    {
        // kraj zivota — uklanjamo sprajtove i granatu
        remove_cloud_for(ent);
        set_pev(ent, pev_flags, (pev(ent, pev_flags) | FL_KILLME));
    }

    return HAM_IGNORED;
}

// ---------- Pravljenje oblaka ----------
spawn_cloud(const Float:origin[3])
{
    new slot = -1;

    for (new i = 0; i < SMOKE_MAX_CLOUDS; i++)
    {
        if (!g_cloudStart[i])
        {
            slot = i;
            break;
        }
    }

    if (slot == -1)
        return;   // previse aktivnih oblaka

    g_cloudStart[slot] = get_gametime();
    g_cloudCenter[slot] = origin;

    for (new s = 0; s < SMOKE_SPRITES; s++)
    {
        // nasumicni pravac u sferi (uniformna raspodela)
        static Float:dir[3], Float:len;

        dir[0] = random_float(-1.0, 1.0);
        dir[1] = random_float(-1.0, 1.0);
        dir[2] = random_float(-0.35, 1.0);   // blizi Kupoli

        len = floatsqroot(dir[0] * dir[0] + dir[1] * dir[1] + dir[2] * dir[2]);

        if (len < 0.001)
        {
            dir[0] = 0.0;
            dir[1] = 0.0;
            dir[2] = 1.0;
            len = 1.0;
        }

        g_cloudDir[slot][s][0] = dir[0] / len;
        g_cloudDir[slot][s][1] = dir[1] / len;
        g_cloudDir[slot][s][2] = dir[2] / len;

        // unutrasnji spritevi su blize centra (gustina u sredini)
        static Float:bias;

        bias = (s % 3 == 0) ? random_float(0.15, 0.45) : random_float(0.55, 1.0);
        g_cloudScale[slot][s] = floatround(bias * 100.0);

        new spr = engfunc(EngFunc_CreateNamedEntity, engfunc(EngFunc_AllocString, "env_sprite"));

        if (!pev_valid(spr))
            continue;

        g_cloudEnt[slot][s] = spr;

        set_pev(spr, pev_classname, "cs2smoke_spr");
        engfunc(EngFunc_SetModel, spr, "sprites/trinity_cubes/sg_smoke.spr");

        set_pev(spr, pev_movetype, MOVETYPE_NONE);
        set_pev(spr, pev_solid, SOLID_NOT);

        // Custom (Gl): kRenderTransAdd + beli sprite = ogroman beli bljesak
        // na ovoj mapi. Sivi alpha-blend izgleda kao dim, ne kao flashbang.
        static Float:smokeColor[3];
        smokeColor[0] = 170.0;
        smokeColor[1] = 170.0;
        smokeColor[2] = 170.0;

        set_pev(spr, pev_rendermode, kRenderTransAlpha);
        set_pev(spr, pev_rendercolor, smokeColor);
        set_pev(spr, pev_renderamt, SMOKE_ALPHA);
        set_pev(spr, pev_scale, 0.9);

        set_pev(spr, pev_origin, origin);
    }

    // jedan task po oblak azurira sve spriteve (jeftinije od per-sprite taskova)
    set_task(SMOKE_UPDATE, "task_update_cloud", slot, .flags = "b");
}

// ---------- Update oblaka (rast + bledi) ----------
public task_update_cloud(slot)
{
    if (!g_cloudStart[slot])
    {
        remove_task(slot);
        return;
    }

    new Float:now = get_gametime();
    new Float:age = now - g_cloudStart[slot];

    if (age > SMOKE_LIFE + 1.0)
    {
        kill_cloud(slot);
        return;
    }

    // radijus: 0 -> pun u SMOKE_GROW sekundi, pa stabilno (mali drift)
    new Float:radius = (age < SMOKE_GROW) ? (SMOKE_MAX_R * (age / SMOKE_GROW)) : SMOKE_MAX_R;

    // alpha: fade-in prvu sekundu, fade-out poslednje 2.5s
    new Float:alpha = SMOKE_ALPHA;

    if (age < 1.0)
        alpha = SMOKE_ALPHA * age;
    else if (age > SMOKE_LIFE - 2.5)
        alpha = SMOKE_ALPHA * ((SMOKE_LIFE - age) / 2.5);

    for (new s = 0; s < SMOKE_SPRITES; s++)
    {
        new spr = g_cloudEnt[slot][s];

        if (!pev_valid(spr))
            continue;

        static Float:pos[3], Float:drift, Float:scale;

        drift = float(g_cloudScale[slot][s]) / 100.0;

        // diskretni "zivi" drift — svaki sprite lagano dise
        drift += floatsin((age + float(s)) * 0.9) * 0.06;

        pos[0] = g_cloudCenter[slot][0] + g_cloudDir[slot][s][0] * radius * drift;
        pos[1] = g_cloudCenter[slot][1] + g_cloudDir[slot][s][1] * radius * drift;
        pos[2] = g_cloudCenter[slot][2] + g_cloudDir[slot][s][2] * radius * drift + (age * 1.2);

        set_pev(spr, pev_origin, pos);

        // unutrašnji spritevi su manji (gustina u sredini)
        scale = 0.8 + drift * 1.5;

        set_pev(spr, pev_scale, scale);
        set_pev(spr, pev_renderamt, alpha);
    }
}

kill_cloud(slot)
{
    for (new s = 0; s < SMOKE_SPRITES; s++)
    {
        if (g_cloudEnt[slot][s] && pev_valid(g_cloudEnt[slot][s]))
            remove_entity(g_cloudEnt[slot][s]);

        g_cloudEnt[slot][s] = 0;
    }

    g_cloudStart[slot] = 0.0;
    remove_task(slot);
}

// granata uklonjena van toka (round end, disconnect...) — njen oblak ide do kraja
remove_cloud_for(ent)
{
    static Float:origin[3];

    pev(ent, pev_origin, origin);

    for (new i = 0; i < SMOKE_MAX_CLOUDS; i++)
    {
        if (!g_cloudStart[i])
            continue;

        if (get_distance_f(origin, g_cloudCenter[i]) < 64.0)
        {
            kill_cloud(i);
            return;
        }
    }
}

// ---------- Bullet interakcija (CS2 mehanika) ----------
public fwd_traceline(victim, attacker, Float:damage, Float:direction[3], tracehandle, damagebits)
{
    if (!attacker || !is_user_connected(attacker))
        return FMRES_IGNORED;

    static Float:endPoint[3];

    get_tr2(tracehandle, TR_vecEndPos, endPoint);

    for (new i = 0; i < SMOKE_MAX_CLOUDS; i++)
    {
        if (!g_cloudStart[i])
            continue;

        new Float:age = get_gametime() - g_cloudStart[i];

        // samo rastuci oblak reaguje (kao u CS2)
        if (age > SMOKE_GROW)
            continue;

        static Float:radius, Float:dist;

        radius = SMOKE_MAX_R * (age / SMOKE_GROW);
        dist = get_distance_f(endPoint, g_cloudCenter[i]);

        if (dist <= radius)
        {
            // "otvor" u dimu: kratki burst spriteva na mestu metka
            for (new p = 0; p < 3; p++)
            {
                static Float:pos[3];

                pos[0] = endPoint[0] + random_float(-8.0, 8.0);
                pos[1] = endPoint[1] + random_float(-8.0, 8.0);
                pos[2] = endPoint[2] + random_float(-8.0, 8.0);

                message_begin(MSG_BROADCAST, SVC_TEMPENTITY);
                write_byte(TE_SPRITE);
                engfunc(EngFunc_WriteCoord, pos[0]);
                engfunc(EngFunc_WriteCoord, pos[1]);
                engfunc(EngFunc_WriteCoord, pos[2]);
                write_short(g_smokeSpr);
                write_byte(5);
                write_byte(90);
                message_end();
            }

            break;
        }
    }

    return FMRES_IGNORED;
}

// ---------- Cleanup ----------
public ev_round_end()
{
    for (new i = 0; i < SMOKE_MAX_CLOUDS; i++)
    {
        if (g_cloudStart[i])
            kill_cloud(i);
    }

    // neeksplodirane granate takodje
    new ent = -1;

    while ((ent = find_ent_by_class(ent, "grenade")))
    {
        if (pev_valid(ent) && pev(ent, pev_iuser3) == SMOKE_ID)
            set_pev(ent, pev_flags, (pev(ent, pev_flags) | FL_KILLME));
    }

    return PLUGIN_CONTINUE;
}

public client_disconnected(id)
{
    // oblaci su nezavisni entiteti — nema per-igraca stanja za ciscenje
}