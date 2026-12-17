// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <engine>
#include <hamsandwich>
#include <xs>

#define PLUGIN  "CS2 Smoke Volumetric v2"
#define VERSION "2.1"
#define AUTHOR  "Grok / Gligorije"

// ===================== KONFIG =====================
#define MAX_CLOUDS          10
#define SPRITES_PER_CLOUD   28
#define HOLES_PER_CLOUD     12
#define SMOKE_ID            679

#define LIFE_TIME           18.0
#define GROW_TIME           2.2
#define FADE_START          15.0      // od koje sekunde počinje fade
#define MAX_RADIUS          155.0
#define UPDATE_INTERVAL     0.07

#define HOLE_BASE_RADIUS    28.0
#define HOLE_MAX_RADIUS     55.0
#define HOLE_GROW_PER_HIT   9.0
#define HOLE_LIFE           4.5
#define HOLE_FADE_TIME      1.2

#define INSIDE_FADE_ALPHA   35        // screen fade kad si u dimu (0 = isključeno)
// Custom (Gl) 2026-12-15: IndexAlpha sivi dim (kRenderTransAlpha). renderamt je
// 0..255, a per-pixel alpha dolazi iz spr-a (csgo_smoke.spr) — zato je bazna
// vrednost niža nego ranije (aditivni beli puff je bio 95 ali se sabirao u bljesak).
#define SPRITE_BASE_ALPHA   100.0

// ==================================================

new g_sprHole;
new g_msgScreenFade;

// Flat arrays instead of nested structs (Pawn limitation)
new g_C_ACTIVE[MAX_CLOUDS];
new g_C_ActiveCount; // broj aktivnih dimova — brzi early-out u Fwd_TraceLine
new Float:g_C_CENTER[MAX_CLOUDS][3];
new Float:g_C_START[MAX_CLOUDS];
new Float:g_C_RADIUS[MAX_CLOUDS];
new g_C_ENTS[MAX_CLOUDS][SPRITES_PER_CLOUD];
new Float:g_C_DIR[MAX_CLOUDS][SPRITES_PER_CLOUD][3];
new Float:g_C_BIAS[MAX_CLOUDS][SPRITES_PER_CLOUD];
new Float:g_C_SCALE[MAX_CLOUDS][SPRITES_PER_CLOUD];
new g_C_HOLES_ACTIVE[MAX_CLOUDS][HOLES_PER_CLOUD];
new Float:g_C_HOLES_ORIGIN[MAX_CLOUDS][HOLES_PER_CLOUD][3];
new Float:g_C_HOLES_RADIUS[MAX_CLOUDS][HOLES_PER_CLOUD];
new Float:g_C_HOLES_START[MAX_CLOUDS][HOLES_PER_CLOUD];
new Float:g_C_HOLES_HITS[MAX_CLOUDS][HOLES_PER_CLOUD];

new g_pEnabled;
new g_pMaxRadius;
new g_pLife;
new g_pGrow;
new g_pInsideFade;
new g_pHoleEnabled;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    // Custom (Gl): imena uskladena sa server.cfg/README (csgo_ prefiks).
    g_pEnabled     = register_cvar("csgo_cs2smoke_enabled", "1");
    g_pMaxRadius   = register_cvar("csgo_cs2smoke_radius", "155");
    g_pLife        = register_cvar("csgo_cs2smoke_life", "18");
    g_pGrow        = register_cvar("csgo_cs2smoke_grow", "2.2");
    g_pInsideFade  = register_cvar("csgo_cs2smoke_inside_fade", "1");
    g_pHoleEnabled = register_cvar("csgo_cs2smoke_holes", "1");

    register_forward(FM_SetModel, "Fwd_SetModel", 0);
    register_forward(FM_TraceLine, "Fwd_TraceLine", 1);

    RegisterHam(Ham_Think, "grenade", "Ham_GrenadeThink", 0);
    RegisterHam(Ham_Spawn, "player", "Ham_PlayerSpawn_Post", 1);

    register_logevent("Event_RoundEnd", 2, "0=World triggered", "1=Round_End");
    register_event("HLTV", "Event_NewRound", "a", "1=0", "2=0");

    g_msgScreenFade = get_user_msgid("ScreenFade");

    set_task(UPDATE_INTERVAL, "Task_GlobalUpdate", _, _, _, "b");

    server_print("[CS2 Smoke v2] loaded — %d sprites/cloud, bullet holes ON", SPRITES_PER_CLOUD);
}

public plugin_precache()
{
    // Custom (Gl) 2026-12-15: novi sivi pufnasti dim (INDEXALPHA, 8 frame-ova)
    // + mali wisp za rupe od metaka. Stari beli aditivni smoke_csgo.spr se vise
    // ne koristi ovde (bio je 64x64 beli puff zbog kog je dim bio bljesak).
    precache_model("sprites/csgo_smoke.spr");
    g_sprHole = precache_model("sprites/smoke_hole.spr");

    precache_sound("weapons/sg_explode.wav");
}

public plugin_cfg()
{
    CleanupAllClouds();
}

// ===================== DETEKCIJA GRANATE =====================

public Fwd_SetModel(ent, const model[])
{
    if (!pev_valid(ent) || !get_pcvar_num(g_pEnabled))
        return FMRES_IGNORED;

    static classname[12];
    pev(ent, pev_classname, classname, charsmax(classname));

    if (equal(classname, "grenade") && containi(model, "smokegrenade") != -1)
        set_pev(ent, pev_iuser3, SMOKE_ID);

    return FMRES_IGNORED;
}

public Ham_GrenadeThink(ent)
{
    if (!pev_valid(ent) || pev(ent, pev_iuser3) != SMOKE_ID)
        return HAM_IGNORED;

    if (!get_pcvar_num(g_pEnabled))
        return HAM_IGNORED;

    static Float:dmgtime, Float:now;
    pev(ent, pev_dmgtime, dmgtime);
    now = get_gametime();

    if (now < dmgtime)
        return HAM_IGNORED;

    if (!pev(ent, pev_iuser4))
    {
        set_pev(ent, pev_iuser4, 1);

        new Float:life = get_pcvar_float(g_pLife);
        set_pev(ent, pev_dmgtime, now + life);

        emit_sound(ent, CHAN_WEAPON, "weapons/sg_explode.wav", VOL_NORM, ATTN_NORM, 0, PITCH_NORM);

        static Float:origin[3];
        pev(ent, pev_origin, origin);
        origin[2] = SnapToGround(origin) + 2.0;

        CreateCloud(origin);
    }
    else
    {
        set_pev(ent, pev_flags, pev(ent, pev_flags) | FL_KILLME);
    }

    return HAM_IGNORED;
}

// ===================== CLOUD LIFE CYCLE =====================

CreateCloud(const Float:origin[3])
{
    new slot = -1;
    for (new i = 0; i < MAX_CLOUDS; i++)
    {
        if (!g_C_ACTIVE[i])
        {
            slot = i;
            break;
        }
    }
    if (slot == -1)
        return;

    g_C_ACTIVE[slot] = 1;
    g_C_ActiveCount++;
    g_C_START[slot]  = get_gametime();
    g_C_CENTER[slot][0] = origin[0];
    g_C_CENTER[slot][1] = origin[1];
    g_C_CENTER[slot][2] = origin[2];
    g_C_RADIUS[slot] = 0.0;

    for (new h = 0; h < HOLES_PER_CLOUD; h++)
        g_C_HOLES_ACTIVE[slot][h] = 0;

    for (new s = 0; s < SPRITES_PER_CLOUD; s++)
    {
        new Float:dir[3];
        dir[0] = random_float(-1.0, 1.0);
        dir[1] = random_float(-1.0, 1.0);
        dir[2] = random_float(-0.25, 1.0);

        new Float:len = floatsqroot(dir[0]*dir[0] + dir[1]*dir[1] + dir[2]*dir[2]);
        if (len < 0.001) { dir[0] = 0.0; dir[1] = 0.0; dir[2] = 1.0; len = 1.0; }

        g_C_DIR[slot][s][0] = dir[0] / len;
        g_C_DIR[slot][s][1] = dir[1] / len;
        g_C_DIR[slot][s][2] = dir[2] / len;

        g_C_BIAS[slot][s] = (s % 4 == 0) ? random_float(0.12, 0.40) : random_float(0.50, 1.0);
        g_C_SCALE[slot][s] = random_float(0.85, 1.35);

        new ent = engfunc(EngFunc_CreateNamedEntity, engfunc(EngFunc_AllocString, "env_sprite"));
        if (!pev_valid(ent))
        {
            g_C_ENTS[slot][s] = 0;
            continue;
        }

        g_C_ENTS[slot][s] = ent;

        set_pev(ent, pev_classname, "cs2smoke_spr");
        engfunc(EngFunc_SetModel, ent, "sprites/csgo_smoke.spr");
        set_pev(ent, pev_movetype, MOVETYPE_NONE);
        set_pev(ent, pev_solid, SOLID_NOT);

        // Custom (Gl) 2026-12-15: alpha blend (ne aditivno!) + sivi rendercolor.
        // Svaki puff dobija blago drugaciju nijansu sive radi dubine oblaka.
        static Float:smokeColor[3];
        new shade = random_num(150, 210);
        smokeColor[0] = float(shade);
        smokeColor[1] = float(shade);
        smokeColor[2] = float(min(255, shade + 8));

        set_pev(ent, pev_rendermode, kRenderTransAlpha);
        set_pev(ent, pev_rendercolor, smokeColor);
        set_pev(ent, pev_renderamt, 0.0);
        set_pev(ent, pev_scale, 0.8);
        set_pev(ent, pev_origin, origin);
        set_pev(ent, pev_framerate, random_float(5.0, 9.0));
        set_pev(ent, pev_spawnflags, 1);
        dllfunc(DLLFunc_Spawn, ent);
        set_pev(ent, pev_frame, float(random_num(0, 7)));
    }
}

public Task_GlobalUpdate()
{
    if (!get_pcvar_num(g_pEnabled))
        return;

    new Float:now = get_gametime();
    new Float:life = get_pcvar_float(g_pLife);
    new Float:grow = get_pcvar_float(g_pGrow);
    new Float:maxR = get_pcvar_float(g_pMaxRadius);

    for (new i = 0; i < MAX_CLOUDS; i++)
    {
        if (!g_C_ACTIVE[i])
            continue;

        new Float:age = now - g_C_START[i];

        if (age >= life + 0.5)
        {
            KillCloud(i);
            continue;
        }

        if (age < grow)
            g_C_RADIUS[i] = maxR * (age / grow);
        else
            g_C_RADIUS[i] = maxR;

        new Float:alpha = SPRITE_BASE_ALPHA;
        if (age < 0.8)
            alpha = SPRITE_BASE_ALPHA * (age / 0.8);
        else if (age > FADE_START)
            alpha = SPRITE_BASE_ALPHA * ((life - age) / (life - FADE_START));

        if (alpha < 0.0) alpha = 0.0;

        UpdateCloudSprites(i, age, alpha);
        UpdateHoles(i, now);
    }

    if (get_pcvar_num(g_pInsideFade) && INSIDE_FADE_ALPHA > 0)
        ApplyInsideFade();
}

UpdateCloudSprites(slot, Float:age, Float:baseAlpha)
{
    new Float:radius = g_C_RADIUS[slot];

    for (new s = 0; s < SPRITES_PER_CLOUD; s++)
    {
        new ent = g_C_ENTS[slot][s];
        if (!ent || !pev_valid(ent))
            continue;

        new Float:bias = g_C_BIAS[slot][s];
        new Float:pulse = floatsin((age + float(s) * 0.37) * 1.1) * 0.05;
        bias += pulse;
        if (bias < 0.08) bias = 0.08;
        if (bias > 1.05) bias = 1.05;

        new Float:pos[3];
        pos[0] = g_C_CENTER[slot][0] + g_C_DIR[slot][s][0] * radius * bias;
        pos[1] = g_C_CENTER[slot][1] + g_C_DIR[slot][s][1] * radius * bias;
        pos[2] = g_C_CENTER[slot][2] + g_C_DIR[slot][s][2] * radius * bias * 0.85;
        pos[2] += age * 1.1;

        ClampToWorld(g_C_CENTER[slot], pos);

        new Float:finalAlpha = baseAlpha;
        new Float:holeFactor = GetHoleFactor(slot, pos);
        finalAlpha *= holeFactor;

        if (bias < 0.45)
            finalAlpha *= 1.15;

        if (finalAlpha > 255.0) finalAlpha = 255.0;

        new Float:scale = g_C_SCALE[slot][s] * (0.75 + bias * 1.6);

        set_pev(ent, pev_origin, pos);
        set_pev(ent, pev_scale, scale);
        set_pev(ent, pev_renderamt, finalAlpha);
    }
}

// 1.0 = pun dim, 0.0 = potpuno otvoreno (rupa)
Float:GetHoleFactor(slot, const Float:pos[3])
{
    if (!get_pcvar_num(g_pHoleEnabled))
        return 1.0;

    new Float:factor = 1.0;
    new Float:now = get_gametime();

    for (new h = 0; h < HOLES_PER_CLOUD; h++)
    {
        if (!g_C_HOLES_ACTIVE[slot][h])
            continue;

        new Float:hAge = now - g_C_HOLES_START[slot][h];
        if (hAge > HOLE_LIFE)
            continue;

        new Float:dist = get_distance_f(pos, g_C_HOLES_ORIGIN[slot][h]);
        new Float:r = g_C_HOLES_RADIUS[slot][h];

        if (dist >= r)
            continue;

        new Float:t = dist / r;
        new Float:clear = (1.0 - t) * (1.0 - t);

        if (hAge > HOLE_LIFE - HOLE_FADE_TIME)
        {
            new Float:f = (HOLE_LIFE - hAge) / HOLE_FADE_TIME;
            clear *= f;
        }

        factor *= (1.0 - clear * 0.92);
    }

    if (factor < 0.05) factor = 0.05;
    return factor;
}

UpdateHoles(slot, Float:now)
{
    for (new h = 0; h < HOLES_PER_CLOUD; h++)
    {
        if (!g_C_HOLES_ACTIVE[slot][h])
            continue;

        if (now - g_C_HOLES_START[slot][h] > HOLE_LIFE)
            g_C_HOLES_ACTIVE[slot][h] = 0;
    }
}

KillCloud(slot)
{
    for (new s = 0; s < SPRITES_PER_CLOUD; s++)
    {
        new ent = g_C_ENTS[slot][s];
        if (ent && pev_valid(ent))
            remove_entity(ent);
        g_C_ENTS[slot][s] = 0;
    }

    for (new h = 0; h < HOLES_PER_CLOUD; h++)
        g_C_HOLES_ACTIVE[slot][h] = 0;

    if (g_C_ACTIVE[slot])
    {
        g_C_ACTIVE[slot] = 0;

        if (g_C_ActiveCount > 0)
            g_C_ActiveCount--;
    }

    g_C_START[slot] = 0.0;
}

CleanupAllClouds()
{
    for (new i = 0; i < MAX_CLOUDS; i++)
        if (g_C_ACTIVE[i])
            KillCloud(i);

    g_C_ActiveCount = 0;

    new ent = -1;
    while ((ent = find_ent_by_class(ent, "cs2smoke_spr")))
        remove_entity(ent);
}

// ===================== BULLET HOLES =====================

public Fwd_TraceLine(Float:start[3], Float:end[3], conditions, id, trace)
{
    // Najcesci slucaj: nema aktivnog dima -> izadji bez ijednog native poziva.
    if (!g_C_ActiveCount)
        return FMRES_IGNORED;

    // Samo bullet trace-ovi (ne svaki trace u igri).
    if (!(conditions & 1))
        return FMRES_IGNORED;

    if (!get_pcvar_num(g_pEnabled) || !get_pcvar_num(g_pHoleEnabled))
        return FMRES_IGNORED;

    if (id < 1 || id > MAX_PLAYERS)
        return FMRES_IGNORED;

    if (!is_user_connected(id) || is_user_bot(id))
        return FMRES_IGNORED;

    if (!(pev(id, pev_button) & IN_ATTACK) && !(pev(id, pev_oldbuttons) & IN_ATTACK))
        return FMRES_IGNORED;

    static Float:endPos[3];
    get_tr2(trace, TR_vecEndPos, endPos);

    new Float:now = get_gametime();
    new Float:grow = get_pcvar_float(g_pGrow);

    for (new i = 0; i < MAX_CLOUDS; i++)
    {
        if (!g_C_ACTIVE[i])
            continue;

        new Float:age = now - g_C_START[i];

        if (age < grow * 0.4)
            continue;

        new Float:dist = get_distance_f(endPos, g_C_CENTER[i]);
        if (dist > g_C_RADIUS[i] + 10.0)
            continue;

        if (!SegmentIntersectsSphere(start, endPos, g_C_CENTER[i], g_C_RADIUS[i]))
            continue;

        ApplyBulletHole(i, endPos);
        break;
    }

    return FMRES_IGNORED;
}

ApplyBulletHole(slot, const Float:hit[3])
{
    new Float:now = get_gametime();
    new best = -1;
    new Float:bestDist = 9999.0;

    for (new h = 0; h < HOLES_PER_CLOUD; h++)
    {
        if (!g_C_HOLES_ACTIVE[slot][h])
            continue;

        new Float:d = get_distance_f(hit, g_C_HOLES_ORIGIN[slot][h]);
        if (d < bestDist)
        {
            bestDist = d;
            best = h;
        }
    }

    if (best != -1 && bestDist < 40.0)
    {
        g_C_HOLES_RADIUS[slot][best] += HOLE_GROW_PER_HIT;
        if (g_C_HOLES_RADIUS[slot][best] > HOLE_MAX_RADIUS)
            g_C_HOLES_RADIUS[slot][best] = HOLE_MAX_RADIUS;

        g_C_HOLES_HITS[slot][best] += 1.0;
        g_C_HOLES_START[slot][best] = now;
    }
    else
    {
        new free = -1;
        for (new h = 0; h < HOLES_PER_CLOUD; h++)
        {
            if (!g_C_HOLES_ACTIVE[slot][h])
            {
                free = h;
                break;
            }
        }
        if (free == -1)
            return;

        g_C_HOLES_ACTIVE[slot][free] = 1;
        g_C_HOLES_ORIGIN[slot][free][0] = hit[0];
        g_C_HOLES_ORIGIN[slot][free][1] = hit[1];
        g_C_HOLES_ORIGIN[slot][free][2] = hit[2];
        g_C_HOLES_RADIUS[slot][free] = HOLE_BASE_RADIUS;
        g_C_HOLES_START[slot][free] = now;
        g_C_HOLES_HITS[slot][free] = 1.0;
    }

    for (new p = 0; p < 4; p++)
    {
        message_begin_f(MSG_PVS, SVC_TEMPENTITY, hit);
        write_byte(TE_SPRITE);
        engfunc(EngFunc_WriteCoord, hit[0] + random_float(-10.0, 10.0));
        engfunc(EngFunc_WriteCoord, hit[1] + random_float(-10.0, 10.0));
        engfunc(EngFunc_WriteCoord, hit[2] + random_float(-8.0, 12.0));
        write_short(g_sprHole);
        write_byte(random_num(6, 11));
        write_byte(180);
        message_end();
    }
}

// ===================== INSIDE FADE =====================

ApplyInsideFade()
{
    new MaxClients = get_maxplayers();
    for (new id = 1; id <= MaxClients; id++)
    {
        if (!is_user_alive(id))
            continue;

        static Float:origin[3];
        pev(id, pev_origin, origin);

        new bool:inside = false;
        for (new i = 0; i < MAX_CLOUDS; i++)
        {
            if (!g_C_ACTIVE[i])
                continue;

            if (get_distance_f(origin, g_C_CENTER[i]) < g_C_RADIUS[i] * 0.85)
            {
                if (GetHoleFactor(i, origin) > 0.55)
                {
                    inside = true;
                    break;
                }
            }
        }

        if (inside)
        {
            message_begin(MSG_ONE_UNRELIABLE, g_msgScreenFade, _, id);
            write_short(1<<10);
            write_short(1<<10);
            write_short(0x0000);
            write_byte(180);
            write_byte(180);
            write_byte(180);
            write_byte(INSIDE_FADE_ALPHA);
            message_end();
        }
    }
}

// ===================== UTILS =====================

Float:SnapToGround(const Float:origin[3])
{
    new Float:start[3], Float:end[3];
    start = origin;
    end = origin;
    start[2] += 16.0;
    end[2] -= 128.0;

    engfunc(EngFunc_TraceLine, start, end, IGNORE_MONSTERS, 0, 0);

    new Float:frac;
    get_tr2(0, TR_flFraction, frac);

    if (frac >= 1.0)
        return origin[2];

    new Float:hit[3];
    get_tr2(0, TR_vecEndPos, hit);
    return hit[2];
}

ClampToWorld(const Float:center[3], Float:pos[3])
{
    engfunc(EngFunc_TraceLine, center, pos, IGNORE_MONSTERS, 0, 0);

    new Float:frac;
    get_tr2(0, TR_flFraction, frac);

    if (frac < 1.0)
    {
        new Float:hit[3];
        get_tr2(0, TR_vecEndPos, hit);
        pos[0] = hit[0];
        pos[1] = hit[1];
        pos[2] = hit[2];
    }
}

bool:SegmentIntersectsSphere(const Float:a[3], const Float:b[3], const Float:center[3], Float:radius)
{
    new Float:ab[3], Float:ac[3];
    xs_vec_sub(b, a, ab);
    xs_vec_sub(center, a, ac);

    new Float:abLenSq = xs_vec_dot(ab, ab);
    if (abLenSq < 0.001)
        return get_distance_f(a, center) <= radius;

    new Float:t = xs_vec_dot(ac, ab) / abLenSq;
    if (t < 0.0) t = 0.0;
    if (t > 1.0) t = 1.0;

    new Float:closest[3];
    closest[0] = a[0] + ab[0] * t;
    closest[1] = a[1] + ab[1] * t;
    closest[2] = a[2] + ab[2] * t;

    return get_distance_f(closest, center) <= radius;
}

// ===================== ROUND / SPAWN =====================

public Event_RoundEnd()
{
    CleanupAllClouds();
}

public Event_NewRound()
{
    CleanupAllClouds();
}

public Ham_PlayerSpawn_Post(id)
{
    return HAM_IGNORED;
}

public client_disconnected(id)
{
}