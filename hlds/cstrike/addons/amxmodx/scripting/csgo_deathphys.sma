// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>

// GoldSrc damage bits (nije definisano u ovom AMXX buildu)
#if !defined DMG_BLAST
    #define DMG_BLAST         64
#endif
#if !defined DMG_BLAST_SURFACE
    #define DMG_BLAST_SURFACE 128
#endif

#define PLUGIN  "CS2-Style Death Physics Lite"
#define VERSION "1.1"
#define AUTHOR  "Grok"

// ReHLDS/ReGameDLL friendly death impulse system.
// GoldSrc nema ragdoll — ovo je najbolja aproksimacija:
// velocity + avelocity + duzi corpse + scale po oruzju/HS/eksploziji.
//
// Napomena: ovaj build ne zavisi od <xs> modula (vektorska matematika je
// implementirana stock funkcijama) tako da ce compilovati na svakom
// AMX Mod X serveru bez dodatnih modula.

#define TASK_CORPSE_FIX  7200

new g_pEnabled;
new g_pImpulse;
new g_pHSMult;
new g_pExplodeMult;
new g_pKnifeMult;
new g_pSpin;
new g_pUpBoost;
new g_pCorpseStay;
new g_pDebug;

new Float:g_flLastHurtDir[33][3];
new Float:g_flLastHurtDmg[33];
new g_iLastHurtHitgroup[33];
new g_iLastAttacker[33];
new g_iLastWeapon[33];
new bool:g_bLastWasExplosion[33];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled     = register_cvar("deathphys_enabled", "1");
    g_pImpulse     = register_cvar("deathphys_impulse", "420");      // baza snage
    g_pHSMult      = register_cvar("deathphys_hs_mult", "1.55");     // headshot
    g_pExplodeMult = register_cvar("deathphys_explode_mult", "2.10"); // HE/molotov/C4
    g_pKnifeMult   = register_cvar("deathphys_knife_mult", "0.70");
    g_pSpin        = register_cvar("deathphys_spin", "180");         // avelocity spin
    g_pUpBoost     = register_cvar("deathphys_up", "90");            // blagi lift
    g_pCorpseStay  = register_cvar("deathphys_corpse_stay", "15");   // sekunde
    g_pDebug       = register_cvar("deathphys_debug", "0");

    RegisterHam(Ham_TakeDamage, "player", "Ham_TakeDamage_Pre", 0);
    RegisterHam(Ham_Killed, "player", "Ham_Killed_Post", 1);

    register_event("DeathMsg", "Event_DeathMsg", "a");

    // ReHLDS: duzi corpse (server-side)
    // mp_corpsestay postoji na ReGameDLL / modernim buildovima
    set_task(1.0, "Task_ApplyServerCvars");

    server_print("[DeathPhys] v%s loaded", VERSION);
}

public Task_ApplyServerCvars()
{
    if (!get_pcvar_num(g_pEnabled))
        return;

    new Float:stay = get_pcvar_float(g_pCorpseStay);

    if (get_cvar_pointer("mp_corpsestay") != 0)
        set_cvar_float("mp_corpsestay", stay);
}

public client_putinserver(id)
{
    ClearHurtData(id);
}

public client_disconnected(id)
{
    ClearHurtData(id);
    remove_task(id + TASK_CORPSE_FIX);
}

stock ClearHurtData(id)
{
    g_flLastHurtDir[id][0] = 0.0;
    g_flLastHurtDir[id][1] = 0.0;
    g_flLastHurtDir[id][2] = 0.0;
    g_flLastHurtDmg[id] = 0.0;
    g_iLastHurtHitgroup[id] = 0;
    g_iLastAttacker[id] = 0;
    g_iLastWeapon[id] = 0;
    g_bLastWasExplosion[id] = false;
}

// ===================== HURT TRACKING =====================

public Ham_TakeDamage_Pre(victim, inflictor, attacker, Float:damage, damagebits)
{
    if (!get_pcvar_num(g_pEnabled))
        return HAM_IGNORED;

    if (victim < 1 || victim > MaxClients || !is_user_connected(victim))
        return HAM_IGNORED;

    if (!is_user_alive(victim))
        return HAM_IGNORED;

    // Sačuvaj smer i tip poslednjeg hita (koristi se na death)
    g_flLastHurtDmg[victim] = damage;
    g_iLastHurtHitgroup[victim] = get_pdata_int(victim, 75, 5); // m_LastHitGroup
    g_iLastAttacker[victim] = attacker;

    // Explosions
    g_bLastWasExplosion[victim] = (damagebits & (DMG_BLAST | DMG_BLAST_SURFACE)) != 0;

    // Weapon id
    if (is_user_connected(attacker) && attacker != victim)
    {
        new clip, ammo, weapon = get_user_weapon(attacker, clip, ammo);
        g_iLastWeapon[victim] = weapon;
    }
    else
    {
        g_iLastWeapon[victim] = 0;
    }

    // Direction: attacker -> victim (ili inflictor za grenade)
    new Float:vOrigin[3], Float:aOrigin[3], Float:dir[3];
    pev(victim, pev_origin, vOrigin);

    new src = 0;
    if (pev_valid(inflictor) && (damagebits & (DMG_BLAST | DMG_BLAST_SURFACE)))
        src = inflictor;
    else if (is_user_connected(attacker))
        src = attacker;
    else if (pev_valid(inflictor))
        src = inflictor;

    if (src && pev_valid(src))
    {
        pev(src, pev_origin, aOrigin);
        vec_sub(vOrigin, aOrigin, dir);

        vec_normalize(dir);
        g_flLastHurtDir[victim][0] = dir[0];
        g_flLastHurtDir[victim][1] = dir[1];
        g_flLastHurtDir[victim][2] = dir[2];
    }

    return HAM_IGNORED;
}

// ===================== DEATH IMPULSE =====================

public Ham_Killed_Post(victim, attacker, shouldgib)
{
    if (!get_pcvar_num(g_pEnabled))
        return HAM_IGNORED;

    if (victim < 1 || victim > MaxClients || !is_user_connected(victim))
        return HAM_IGNORED;

    // Ne diraj gib (retko u CS)
    if (shouldgib)
        return HAM_IGNORED;

    ApplyDeathImpulse(victim);

    // Ponekad engine resetuje velocity odmah — reapply jednom sledeci frame.
    // Ranije su bila dva set_task poziva sa istim ID-om, pa se ponasanje
    // razlikovalo u zavisnosti od toga koji task prezivi.
    set_task(0.05, "Task_ReapplyImpulse", victim + TASK_CORPSE_FIX);

    return HAM_IGNORED;
}

public Event_DeathMsg()
{
    // Backup: neki buildovi pouzdanije jave DeathMsg. Ne zakazuj novi task
    // ako ga je Ham_Killed_Post vec zakazao (isti ID bi ga prepisao).
    if (!get_pcvar_num(g_pEnabled))
        return;

    new victim = read_data(2);
    if (victim < 1 || victim > MaxClients || !is_user_connected(victim))
        return;

    if (!task_exists(victim + TASK_CORPSE_FIX))
        set_task(0.05, "Task_ReapplyImpulse", victim + TASK_CORPSE_FIX);
}

public Task_ReapplyImpulse(taskid)
{
    new id = taskid - TASK_CORPSE_FIX;
    if (!is_user_connected(id))
        return;

    // Posle smrti entity još postoji kratko kao corpse/player
    if (is_user_alive(id))
        return;

    ApplyDeathImpulse(id);
}

stock ApplyDeathImpulse(id)
{
    if (!pev_valid(id))
        return;

    new Float:dir[3];
    dir[0] = g_flLastHurtDir[id][0];
    dir[1] = g_flLastHurtDir[id][1];
    dir[2] = g_flLastHurtDir[id][2];

    // Fallback smer
    if (vec_len(dir) < 0.01)
    {
        new Float:angles[3];
        pev(id, pev_angles, angles);
        angle_vector(angles, ANGLEVECTOR_FORWARD, dir);
        dir[0] = -dir[0];
        dir[1] = -dir[1];
        dir[2] = 0.2;
        vec_normalize(dir);
    }

    new Float:impulse = get_pcvar_float(g_pImpulse);
    new Float:dmg = g_flLastHurtDmg[id];

    // Scale po damage-u (cap)
    new Float:dmgScale = 0.75 + floatmin(dmg, 100.0) / 100.0 * 0.65;
    impulse *= dmgScale;

    // Headshot
    // HITGROUP_HEAD = 1
    if (g_iLastHurtHitgroup[id] == 1)
        impulse *= get_pcvar_float(g_pHSMult);

    // Explosion
    if (g_bLastWasExplosion[id])
    {
        impulse *= get_pcvar_float(g_pExplodeMult);
        dir[2] += 0.35;
        vec_normalize(dir);
    }

    // Knife — manji odbačaj
    if (g_iLastWeapon[id] == CSW_KNIFE)
        impulse *= get_pcvar_float(g_pKnifeMult);

    // Sniper / AWP — malo jači
    if (g_iLastWeapon[id] == CSW_AWP || g_iLastWeapon[id] == CSW_SCOUT)
        impulse *= 1.25;

    // Shotgun blizu — jači
    if (g_iLastWeapon[id] == CSW_M3 || g_iLastWeapon[id] == CSW_XM1014)
        impulse *= 1.20;

    new Float:vel[3];
    vel[0] = dir[0] * impulse;
    vel[1] = dir[1] * impulse;
    vel[2] = dir[2] * impulse + get_pcvar_float(g_pUpBoost);

    // Zadrži postojeći horizontalni momentum igrača (trčao je)
    new Float:curVel[3];
    pev(id, pev_velocity, curVel);
    vel[0] += curVel[0] * 0.35;
    vel[1] += curVel[1] * 0.35;
    vel[2] += curVel[2] * 0.15;

    set_pev(id, pev_velocity, vel);

    // Spin (avelocity) — GoldSrc delimično poštuje na death modelu
    new Float:spin = get_pcvar_float(g_pSpin);
    new Float:avel[3];
    avel[0] = random_float(-spin * 0.35, spin * 0.35);
    avel[1] = random_float(-spin, spin);
    avel[2] = random_float(-spin * 0.25, spin * 0.25);

    // HS — jači horizontalni spin
    if (g_iLastHurtHitgroup[id] == 1)
        avel[1] *= 1.4;

    set_pev(id, pev_avelocity, avel);

    // Malo bolji „limp“ osećaj: smanji friction kratko
    set_pev(id, pev_friction, 0.3);
    set_pev(id, pev_gravity, 1.05);

    if (get_pcvar_num(g_pDebug))
    {
        server_print("[DeathPhys] id=%d impulse=%.1f hs=%d exp=%d weap=%d dir=(%.2f %.2f %.2f)",
            id, impulse, g_iLastHurtHitgroup[id] == 1, g_bLastWasExplosion[id], g_iLastWeapon[id],
            dir[0], dir[1], dir[2]);
    }
}

// ---------- Vektorska matematika (zamena za <xs>, bez dodatnog modula) ----------

stock Float:vec_len(const Float:v[3])
{
    return floatsqroot(v[0]*v[0] + v[1]*v[1] + v[2]*v[2]);
}

stock vec_sub(const Float:a[3], const Float:b[3], Float:out[3])
{
    out[0] = a[0] - b[0];
    out[1] = a[1] - b[1];
    out[2] = a[2] - b[2];
}

stock bool:vec_normalize(Float:v[3])
{
    new Float:l = vec_len(v);
    if (l < 0.0001)
    {
        v[0] = 0.0; v[1] = 0.0; v[2] = 0.0;
        return false;
    }
    v[0] /= l;
    v[1] /= l;
    v[2] /= l;
    return true;
}
