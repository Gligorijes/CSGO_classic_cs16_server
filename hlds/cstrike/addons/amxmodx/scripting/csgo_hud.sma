// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <cstrike>
#include <hamsandwich>
#include <csgomod>

#define PLUGIN "CS:GO HUD (killfeed + damage + score)"
#undef VERSION
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

// ---- Cvars ----
new g_pKillfeed;
new g_pDamage;
new g_pScore;
new g_pDamageReport;
new g_pBombTimer;
new g_pMultiKill;
new g_pFloatDamage;

// ---- Floating damage numbers (env_sprite digit grupe, vidljive samo napadacu) ----
#define TASK_FLOAT_AGG 9050
#define TASK_FLOAT_ANIM 9100
#define MAX_DMG_GROUPS 16
#define MAX_DMG_PER_GROUP 5
#define DMG_MARKER 4242
#define HITGROUP_HEAD_F 1

new bool:g_bFloatDmg[MAX_PLAYERS + 1];
new g_iFloatAttacker[MAX_PLAYERS + 1];
new g_iFloatDmg[MAX_PLAYERS + 1];
new bool:g_bFloatHS[MAX_PLAYERS + 1];
new bool:g_bFloatPending[MAX_PLAYERS + 1];
new Float:g_fFloatPos[MAX_PLAYERS + 1][3];

new Float:g_fLastHitPos[MAX_PLAYERS + 1][3];
new g_iLastHitGroup[MAX_PLAYERS + 1];
new bool:g_bHasHitPos[MAX_PLAYERS + 1];

new g_iDmgEnt[MAX_DMG_GROUPS][MAX_DMG_PER_GROUP];
new g_iDmgEntCount[MAX_DMG_GROUPS];
new Float:g_fDmgBaseOrigin[MAX_DMG_GROUPS][MAX_DMG_PER_GROUP][3];
new Float:g_fDmgAge[MAX_DMG_GROUPS];
new Float:g_fDmgLastUpdate[MAX_DMG_GROUPS];
new g_iDmgOwner[MAX_DMG_GROUPS];
new bool:g_bDmgGroupUsed[MAX_DMG_GROUPS];
new g_iDmgActiveGroups;

// Custom (Gl): medju-round pracenje stete po (napadac -> zrtva) za damage report
new g_dmgGiven[MAX_PLAYERS + 1][MAX_PLAYERS + 1];

// ---- Stanje ----
new g_streak[MAX_PLAYERS + 1];               // streak ubistava po igracu
new g_iRoundKills[MAX_PLAYERS + 1];          // multi-kill brojac po rundi
new g_tScore, g_ctScore;         // rezultat timova
new g_syncDamage;
new g_syncScore;
new g_syncBomb;
new g_syncMulti;

// CS:GO C4 timer HUD
#define TASK_BOMB_TIMER 8511
new bool:g_bBombPlanted;
new g_iBombSeconds;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pKillfeed = register_cvar("csgo_hud_killfeed", "1");
    g_pDamage   = register_cvar("csgo_hud_damage", "1");
    g_pScore    = register_cvar("csgo_hud_score", "1");
    g_pDamageReport = register_cvar("csgo_hud_damage_report", "1");
    g_pBombTimer = register_cvar("csgo_hud_bombtimer", "1");
    g_pMultiKill = register_cvar("csgo_hud_multikill", "1");
    g_pFloatDamage = register_cvar("csgo_hud_floatdamage", "1");

    // DeathMsg: arg1 killer (index), arg2 victim (index), arg3 headshot, arg4 weapon
    register_event("DeathMsg", "EvDeathMsg", "ae", "2>0");

    // TeamScore: rezultat T/CT (nema engine native-a, event je izvor)
    register_event("TeamScore", "EvTeamScore", "a");

    // Damage indikator zrtvi
    RegisterHam(Ham_TakeDamage, "player", "FwdTakeDamage", 0);
    RegisterHam(Ham_TraceAttack, "player", "FwdTraceAttack", 0);
    register_forward(FM_AddToFullPack, "FwdAddToFullPack", 1);

    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        g_bFloatDmg[i] = true;
        g_iLastHitGroup[i] = 0;
        g_bHasHitPos[i] = false;
        g_bFloatPending[i] = false;
        g_iFloatAttacker[i] = 0;
        g_iFloatDmg[i] = 0;
        g_bFloatHS[i] = false;
    }

    // Refresh score HUD-a + damage report na kraju runde
    register_logevent("EvRoundStart", 2, "0=World triggered", "1=Round_Start");
    register_logevent("EvRoundEnd", 2, "0=World triggered", "1=Round_End");

    // CS:GO bomb timer HUD
    register_logevent("EvBombPlanted", 3, "2=Planted_The_Bomb");
    register_logevent("EvBombDefused", 3, "2=Bomb_Defused");
    register_logevent("EvBombExploded", 3, "2=Target_Bombed");

    RegisterHam(Ham_Killed, "player", "FwdKilled", 0);
    RegisterHam(Ham_Spawn, "player", "FwdSpawn", 1);

    g_syncDamage = CreateHudSyncObj();
    g_syncScore = CreateHudSyncObj();
    g_syncBomb = CreateHudSyncObj();
    g_syncMulti = CreateHudSyncObj();

    server_print("[CS:GO HUD] v%s inicijalizovan", VERSION);
}

public plugin_precache()
{
    new path[48];

    for (new i = 0; i <= 9; i++)
    {
        formatex(path, charsmax(path), "sprites/csgo_dmg/d%d.spr", i);
        precache_model(path);
    }

    precache_model("sprites/csgo_dmg/hs.spr");
}

public plugin_natives()
{
    register_native("csgo_hud_set_floatdamage", "_csgo_hud_set_floatdamage", 1);
    register_native("csgo_hud_get_floatdamage", "_csgo_hud_get_floatdamage", 1);
}

public _csgo_hud_set_floatdamage(id, enabled)
{
    if (id >= 1 && id <= MAX_PLAYERS)
        g_bFloatDmg[id] = bool:enabled;

    return 1;
}

public _csgo_hud_get_floatdamage(id)
{
    if (id >= 1 && id <= MAX_PLAYERS)
        return g_bFloatDmg[id] ? 1 : 0;

    return 0;
}

public plugin_end()
{
    for (new slot = 0; slot < MAX_DMG_GROUPS; slot++)
    {
        remove_task(TASK_FLOAT_ANIM + slot);

        if (g_bDmgGroupUsed[slot])
            RemoveDmgGroup(slot);
    }

    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        remove_task(TASK_FLOAT_AGG + i);
        g_bFloatPending[i] = false;
    }
}

public client_disconnected(id)
{
    remove_task(TASK_FLOAT_AGG + id);
    g_bFloatPending[id] = false;
    g_iFloatDmg[id] = 0;
    g_iFloatAttacker[id] = 0;
    g_bFloatHS[id] = false;
    g_bHasHitPos[id] = false;
    g_iLastHitGroup[id] = 0;
}

// ---------- KILLFEED (CS:GO stil) ----------
public EvDeathMsg()
{
    new killer = read_data(1);
    new victim = read_data(2);
    new headshot = read_data(3);
    new weapon[32];

    read_data(4, weapon, charsmax(weapon));

    // CS:GO multi-kill najave (samo za ljudske igrace, po rundi)
    if (killer >= 1 && killer <= MAX_PLAYERS)
    {
        if (killer != victim && victim >= 1 && victim <= MAX_PLAYERS)
            g_iRoundKills[victim] = 0;

        if (killer != victim && is_user_connected(killer) && !is_user_bot(killer) && get_pcvar_num(g_pMultiKill))
        {
            g_iRoundKills[killer]++;

            switch (g_iRoundKills[killer])
            {
                case 2: ShowMultiKill(killer, "DOUBLE KILL");
                case 3: ShowMultiKill(killer, "TRIPLE KILL");
                case 4: ShowMultiKill(killer, "QUADRA KILL");
                case 5: ShowMultiKill(killer, "ACE!");
            }
        }
    }

    if (!get_pcvar_num(g_pKillfeed))
        return PLUGIN_CONTINUE;

    // Samoubistvo / svet — preskoci feed
    if (!killer || killer == victim)
        return PLUGIN_CONTINUE;

    new killerName[32], victimName[32], killerTeam[8], victimTeam[8];

    get_user_name(killer, killerName, charsmax(killerName));
    get_user_name(victim, victimName, charsmax(victimName));

    TeamTag(killer, killerTeam, charsmax(killerTeam));
    TeamTag(victim, victimTeam, charsmax(victimTeam));

    // streak
    new streakTxt[16];
    streakTxt[0] = EOS;

    g_streak[killer]++;
    g_streak[victim] = 0;

    if (g_streak[killer] >= 3)
        formatex(streakTxt, charsmax(streakTxt), " ^4[streak x%d]", g_streak[killer]);

    // Weapon ikonica kao tekst
    new wpnIcon[12];

    if (strlen(weapon))
        formatex(wpnIcon, charsmax(wpnIcon), "(%s)", weapon);
    else
        formatex(wpnIcon, charsmax(wpnIcon), "(weapon)");

    client_print_color(0, print_chat, "^4[CS:GO]^1 %s^3%s^1 %s^3 %s^1 %s^3%s^1%s",
        killerName, killerTeam, ">", wpnIcon, victimName, victimTeam,
        headshot ? " ^4[HS]" : "", streakTxt);

    return PLUGIN_CONTINUE;
}

TeamTag(id, tag[], len)
{
    switch (get_user_team(id))
    {
        case 1: copy(tag, len, "[T]");
        case 2: copy(tag, len, "[CT]");
        default: copy(tag, len, "");
    }
}

public EvTeamScore()
{
    // arg1 = team ("T"/"CT"), arg2 = score
    new team[8], scoreStr[8];

    read_data(1, team, charsmax(team));
    read_data(2, scoreStr, charsmax(scoreStr));

    new score = str_to_num(scoreStr);

    if (equal(team, "CT"))
        g_ctScore = score;
    else if (equal(team, "T"))
        g_tScore = score;

    return PLUGIN_CONTINUE;
}

// ---------- FLOATING DAMAGE NUMBERS ----------
public FwdTraceAttack(victim, attacker, Float:damage, Float:direction[3], tracehandle, damagebits)
{
    if (victim < 1 || victim > MAX_PLAYERS || attacker < 1 || attacker > MAX_PLAYERS || attacker == victim)
        return HAM_IGNORED;

    if (!get_pcvar_num(g_pFloatDamage) || !is_user_connected(attacker) || !is_user_connected(victim))
        return HAM_IGNORED;

    if (tracehandle > 0)
    {
        new Float:endPos[3];
        get_tr2(tracehandle, TR_vecEndPos, endPos);

        if (endPos[0] != 0.0 || endPos[1] != 0.0 || endPos[2] != 0.0)
        {
            g_fLastHitPos[victim] = endPos;
            g_bHasHitPos[victim] = true;
        }

        g_iLastHitGroup[victim] = get_tr2(tracehandle, TR_iHitgroup);
    }

    return HAM_IGNORED;
}

public FwdAddToFullPack(esHandle, e, ent, host, hostFlags, player, pSet)
{
    if (g_iDmgActiveGroups <= 0)
        return FMRES_IGNORED;

    if (ent < 1 || !pev_valid(ent))
        return FMRES_IGNORED;

    if (pev(ent, pev_iuser2) != DMG_MARKER)
        return FMRES_IGNORED;

    if (pev(ent, pev_iuser1) != host)
        return FMRES_SUPERCEDE;

    return FMRES_IGNORED;
}

AddFloatDamage(victim, attacker, Float:damage)
{
    if (!get_pcvar_num(g_pFloatDamage) || damage <= 0.0)
        return;

    if (attacker < 1 || attacker > MAX_PLAYERS || victim < 1 || victim > MAX_PLAYERS || attacker == victim)
        return;

    if (!is_user_connected(attacker) || is_user_bot(attacker) || is_user_hltv(attacker))
        return;

    if (!is_user_connected(victim))
        return;

    if (get_user_team(attacker) == get_user_team(victim))
        return;

    if (!g_bFloatDmg[attacker] || !csgo_get_hud(attacker))
        return;

    new amount = floatround(damage);

    if (amount <= 0)
        return;

    if (amount > 999)
        amount = 999;

    g_iFloatAttacker[victim] = attacker;
    g_iFloatDmg[victim] += amount;

    if (g_bHasHitPos[victim])
    {
        g_fFloatPos[victim] = g_fLastHitPos[victim];
        g_bHasHitPos[victim] = false;
    }
    else
    {
        new Float:origin[3];
        pev(victim, pev_origin, origin);
        g_fFloatPos[victim][0] = origin[0];
        g_fFloatPos[victim][1] = origin[1];
        g_fFloatPos[victim][2] = origin[2] + 48.0;
    }

    if (g_iLastHitGroup[victim] == HITGROUP_HEAD_F)
        g_bFloatHS[victim] = true;

    g_iLastHitGroup[victim] = 0;

    if (!g_bFloatPending[victim])
    {
        g_bFloatPending[victim] = true;
        set_task(0.07, "TaskSpawnFloatDamage", TASK_FLOAT_AGG + victim);
    }
}

public TaskSpawnFloatDamage(taskid)
{
    new victim = taskid - TASK_FLOAT_AGG;

    if (victim < 1 || victim > MAX_PLAYERS || !g_bFloatPending[victim])
        return;

    g_bFloatPending[victim] = false;

    new attacker = g_iFloatAttacker[victim];
    new amount = g_iFloatDmg[victim];
    new bool:hs = g_bFloatHS[victim];
    new Float:pos[3];

    pos = g_fFloatPos[victim];

    g_iFloatAttacker[victim] = 0;
    g_iFloatDmg[victim] = 0;
    g_bFloatHS[victim] = false;

    if (amount <= 0 || !attacker || !is_user_connected(attacker) || is_user_bot(attacker) || is_user_hltv(attacker))
        return;

    if (!get_pcvar_num(g_pFloatDamage) || !g_bFloatDmg[attacker] || !csgo_get_hud(attacker))
        return;

    SpawnDmgGroup(attacker, amount, hs, pos);
}

SpawnDmgGroup(owner, amount, bool:hs, const Float:pos[3])
{
    new slot = -1;

    for (new i = 0; i < MAX_DMG_GROUPS; i++)
    {
        if (!g_bDmgGroupUsed[i])
        {
            slot = i;
            break;
        }
    }

    if (slot < 0)
        return;

    new numStr[6];
    num_to_str(amount, numStr, charsmax(numStr));

    new chars[4], charCount = 0;

    for (new i = 0; numStr[i] != EOS && charCount < 3; i++)
        chars[charCount++] = numStr[i];

    new tokenCount = charCount + (hs ? 1 : 0);

    if (tokenCount <= 0 || tokenCount > MAX_DMG_PER_GROUP)
        return;

    new Float:vAng[3], Float:right[3], Float:up[3], Float:fwd[3];
    pev(owner, pev_v_angle, vAng);
    right[0] = 1.0; right[1] = 0.0; right[2] = 0.0;
    engfunc(EngFunc_AngleVectors, vAng, fwd, right, up);

    if (floatabs(right[0]) < 0.001 && floatabs(right[1]) < 0.001)
    {
        right[0] = 1.0;
        right[1] = 0.0;
        right[2] = 0.0;
    }

    const Float:DIGIT_W = 8.4;
    const Float:HS_W = 13.9;
    const Float:GAP_W = 0.6;

    new Float:totalW = 0.0;

    for (new i = 0; i < charCount; i++)
        totalW += DIGIT_W;

    if (hs)
        totalW += HS_W;

    totalW += GAP_W * float(tokenCount - 1);

    new Float:cursor = -totalW * 0.5;
    new Float:centerPos[3];
    centerPos[0] = pos[0] + random_float(-2.5, 2.5);
    centerPos[1] = pos[1] + random_float(-2.5, 2.5);
    centerPos[2] = pos[2] + random_float(2.0, 5.0);

    g_bDmgGroupUsed[slot] = true;
    g_iDmgOwner[slot] = owner;
    g_iDmgEntCount[slot] = 0;
    g_fDmgAge[slot] = 0.0;
    g_fDmgLastUpdate[slot] = get_gametime();
    g_iDmgActiveGroups++;

    new Float:color[3];

    if (hs)
    {
        color[0] = 255.0;
        color[1] = 205.0;
        color[2] = 65.0;
    }
    else
    {
        color[0] = 255.0;
        color[1] = 68.0;
        color[2] = 60.0;
    }

    new entIdx = 0;

    for (new i = 0; i < charCount && entIdx < MAX_DMG_PER_GROUP; i++)
    {
        new Float:cx = cursor + DIGIT_W * 0.5;
        cursor += DIGIT_W + GAP_W;

        new path[48];
        formatex(path, charsmax(path), "sprites/csgo_dmg/d%c.spr", chars[i]);

        new ent = CreateDmgSprite(path, centerPos, right, cx, color, owner);

        if (ent)
        {
            g_iDmgEnt[slot][entIdx] = ent;
            g_fDmgBaseOrigin[slot][entIdx][0] = centerPos[0] + right[0] * cx;
            g_fDmgBaseOrigin[slot][entIdx][1] = centerPos[1] + right[1] * cx;
            g_fDmgBaseOrigin[slot][entIdx][2] = centerPos[2] + right[2] * cx;
            entIdx++;
        }
    }

    if (hs && entIdx < MAX_DMG_PER_GROUP)
    {
        new Float:cx = cursor + HS_W * 0.5;
        new ent = CreateDmgSprite("sprites/csgo_dmg/hs.spr", centerPos, right, cx, color, owner);

        if (ent)
        {
            g_iDmgEnt[slot][entIdx] = ent;
            g_fDmgBaseOrigin[slot][entIdx][0] = centerPos[0] + right[0] * cx;
            g_fDmgBaseOrigin[slot][entIdx][1] = centerPos[1] + right[1] * cx;
            g_fDmgBaseOrigin[slot][entIdx][2] = centerPos[2] + right[2] * cx;
            entIdx++;
        }
    }

    for (new k = entIdx; k < MAX_DMG_PER_GROUP; k++)
        g_iDmgEnt[slot][k] = 0;

    g_iDmgEntCount[slot] = entIdx;

    if (!entIdx)
    {
        g_bDmgGroupUsed[slot] = false;
        g_iDmgActiveGroups--;
        return;
    }

    remove_task(TASK_FLOAT_ANIM + slot);
    set_task(0.045, "TaskFloatDamageAnim", TASK_FLOAT_ANIM + slot, .flags = "b");
}

CreateDmgSprite(const model[], const Float:centerPos[3], const Float:right[3], Float:offset, const Float:color[3], owner)
{
    new ent = engfunc(EngFunc_CreateNamedEntity, engfunc(EngFunc_AllocString, "env_sprite"));

    if (!pev_valid(ent))
        return 0;

    set_pev(ent, pev_classname, "csgo_dmg_num");
    engfunc(EngFunc_SetModel, ent, model);

    new Float:origin[3];
    origin[0] = centerPos[0] + right[0] * offset;
    origin[1] = centerPos[1] + right[1] * offset;
    origin[2] = centerPos[2] + right[2] * offset;

    set_pev(ent, pev_origin, origin);
    set_pev(ent, pev_movetype, MOVETYPE_NONE);
    set_pev(ent, pev_solid, SOLID_NOT);
    set_pev(ent, pev_rendermode, kRenderTransAdd);
    set_pev(ent, pev_rendercolor, color);
    set_pev(ent, pev_renderamt, 255.0);
    set_pev(ent, pev_scale, 0.42);
    set_pev(ent, pev_iuser1, owner);
    set_pev(ent, pev_iuser2, DMG_MARKER);

    return ent;
}

public TaskFloatDamageAnim(taskid)
{
    new slot = taskid - TASK_FLOAT_ANIM;

    if (slot < 0 || slot >= MAX_DMG_GROUPS)
    {
        remove_task(taskid);
        return;
    }

    if (!g_bDmgGroupUsed[slot])
    {
        remove_task(taskid);
        return;
    }

    new Float:now = get_gametime();
    new Float:dt = now - g_fDmgLastUpdate[slot];

    if (dt <= 0.0)
        dt = 0.04;

    if (dt > 0.15)
        dt = 0.15;

    g_fDmgLastUpdate[slot] = now;
    g_fDmgAge[slot] += dt;

    const Float:LIFETIME = 0.65;
    new Float:age = g_fDmgAge[slot];

    if (age >= LIFETIME)
    {
        RemoveDmgGroup(slot);
        remove_task(taskid);
        return;
    }

    new Float:rise = 30.0 * age;
    new Float:alpha = 255.0;

    if (age > 0.20)
    {
        alpha = 255.0 * (1.0 - (age - 0.20) / (LIFETIME - 0.20));

        if (alpha < 0.0)
            alpha = 0.0;
    }

    for (new k = 0; k < g_iDmgEntCount[slot]; k++)
    {
        new ent = g_iDmgEnt[slot][k];

        if (!ent || !pev_valid(ent))
            continue;

        new Float:origin[3];
        origin[0] = g_fDmgBaseOrigin[slot][k][0];
        origin[1] = g_fDmgBaseOrigin[slot][k][1];
        origin[2] = g_fDmgBaseOrigin[slot][k][2] + rise;

        set_pev(ent, pev_origin, origin);
        set_pev(ent, pev_renderamt, alpha);
    }
}

RemoveDmgGroup(slot)
{
    for (new k = 0; k < MAX_DMG_PER_GROUP; k++)
    {
        new ent = g_iDmgEnt[slot][k];

        if (ent && pev_valid(ent))
            engfunc(EngFunc_RemoveEntity, ent);

        g_iDmgEnt[slot][k] = 0;
    }

    g_iDmgEntCount[slot] = 0;

    if (!g_bDmgGroupUsed[slot])
        return;

    g_bDmgGroupUsed[slot] = false;
    g_iDmgOwner[slot] = 0;

    if (g_iDmgActiveGroups > 0)
        g_iDmgActiveGroups--;
}

// ---------- DAMAGE INDIKATOR ----------
public FwdTakeDamage(victim, inflictor, attacker, Float:damage, damagebits)
{
    if (damage <= 0.0)
        return HAM_IGNORED;

    // Custom (Gl): akumulacija za kraj-runde damage report
    if (get_pcvar_num(g_pDamageReport) && attacker >= 1 && attacker <= MAX_PLAYERS && victim >= 1 && victim <= MAX_PLAYERS
        && attacker != victim && !is_user_bot(attacker) && !is_user_bot(victim))
    {
        g_dmgGiven[attacker][victim] += floatround(damage);
    }

    // Floating damage numbers (prikazuju se samo napadacu koji je pravi igrac)
    AddFloatDamage(victim, attacker, damage);

    if (!get_pcvar_num(g_pDamage))
        return HAM_IGNORED;

    if (!is_user_connected(victim) || !is_user_alive(victim))
        return HAM_IGNORED;

    // Samo prava steta od igraca (ne HE/flash/spawn world)
    if (inflictor == victim || !is_user_connected(attacker) || attacker == victim)
        return HAM_IGNORED;

    if (!csgo_get_hud(victim))   // igrac ugasio HUD u modovom meniju
        return HAM_IGNORED;

    // Ugao: gde je napadac u odnosu na pogled zrtve
    new Float:vAng[3], Float:vicOrigin[3], Float:attOrigin[3];
    pev(victim, pev_v_angle, vAng);
    pev(victim, pev_origin, vicOrigin);
    pev(attacker, pev_origin, attOrigin);

    new Float:dx = attOrigin[0] - vicOrigin[0];
    new Float:dy = attOrigin[1] - vicOrigin[1];

    new Float:angleTo = floatatan2(dy, dx, degrees);   // svetski ugao ka napadaču
    new Float:diff = angleTo - vAng[1];

    // normalizuj na -180..180
    while (diff > 180.0) diff -= 360.0;
    while (diff < -180.0) diff += 360.0;

    // 4-way indikator (^^^^ = escaped caret za Pawn kompajler)
    new arrow[8];

    if (diff >= -45.0 && diff < 45.0)
        copy(arrow, charsmax(arrow), "^^");
    else if (diff >= 45.0 && diff < 135.0)
        copy(arrow, charsmax(arrow), ">");
    else if (diff >= -135.0 && diff < -45.0)
        copy(arrow, charsmax(arrow), "<");
    else
        copy(arrow, charsmax(arrow), "v");

    // X pozicija po uglu: desno (pozitivno diff) = desno
    new Float:xPos = 0.5 + floatsin(diff, degrees) * 0.3;
    new Float:yPos = (floatabs(diff) < 90.0) ? 0.28 : 0.72;

    if (xPos < 0.05) xPos = 0.05;
    if (xPos > 0.95) xPos = 0.95;

    set_hudmessage(255, 60, 60, xPos, yPos, 0, 0.0, 0.6, 0.1, 0.1, -1);
    ShowSyncHudMsg(victim, g_syncDamage, "%s -%d HP", arrow, floatround(damage));

    return HAM_IGNORED;
}

// ---------- SCORE HUD ----------
public EvRoundStart()
{
    g_bBombPlanted = false;
    remove_task(TASK_BOMB_TIMER);

    for (new i = 1; i <= MAX_PLAYERS; i++)
        g_iRoundKills[i] = 0;

    if (get_pcvar_num(g_pScore))
        set_task(1.5, "TaskScoreHud");
}

public EvRoundEnd()
{
    g_bBombPlanted = false;
    remove_task(TASK_BOMB_TIMER);

    if (get_pcvar_num(g_pDamageReport))
        set_task(0.5, "TaskDamageReport");
}

// ---------- CS:GO MULTI-KILL ----------
stock ShowMultiKill(id, const label[])
{
    new name[32];
    get_user_name(id, name, charsmax(name));

    set_hudmessage(255, 205, 70, -1.0, 0.30, 0, 0.1, 1.8, 0.3, 0.3, -1);
    ShowSyncHudMsg(0, g_syncMulti, "%s^n%s", name, label);
}

// ---------- CS:GO BOMB TIMER ----------
public EvBombPlanted()
{
    if (!get_pcvar_num(g_pBombTimer))
        return;

    g_bBombPlanted = true;
    g_iBombSeconds = get_cvar_num("mp_c4timer");

    if (g_iBombSeconds <= 0)
        g_iBombSeconds = 35;

    remove_task(TASK_BOMB_TIMER);
    ShowBombTimer(true);
    set_task(1.0, "TaskBombTimer", TASK_BOMB_TIMER, .flags = "b");
}

public TaskBombTimer()
{
    if (!g_bBombPlanted)
    {
        remove_task(TASK_BOMB_TIMER);
        return;
    }

    g_iBombSeconds--;

    if (g_iBombSeconds <= 0)
    {
        g_bBombPlanted = false;
        remove_task(TASK_BOMB_TIMER);
        return;
    }

    ShowBombTimer(false);
}

stock ShowBombTimer(bool:justPlanted)
{
    new r = 255, g = 90, b = 90;

    if (!justPlanted && g_iBombSeconds <= 10)
    {
        // Zadnjih 10 sekundi: brzo treperenje crveno/belo
        g = (g_iBombSeconds % 2) ? 45 : 235;
        b = (g_iBombSeconds % 2) ? 45 : 235;
    }

    set_hudmessage(r, g, b, -1.0, 0.20, 0, 0.0, 1.15, 0.0, 0.0, -1);

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || !csgo_get_hud(i))
            continue;

        if (justPlanted)
            ShowSyncHudMsg(i, g_syncBomb, "C4 POSTAVLJENA^n%d s", g_iBombSeconds);
        else
            ShowSyncHudMsg(i, g_syncBomb, "C4: %d s", g_iBombSeconds);
    }
}

stock ShowBombResult(const text[], r, g, b)
{
    set_hudmessage(r, g, b, -1.0, 0.20, 0, 0.0, 2.0, 0.2, 0.2, -1);

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (is_user_connected(i) && csgo_get_hud(i))
            ShowSyncHudMsg(i, g_syncBomb, "%s", text);
    }
}

public EvBombDefused()
{
    g_bBombPlanted = false;
    remove_task(TASK_BOMB_TIMER);

    if (get_pcvar_num(g_pBombTimer))
        ShowBombResult("BOMBA DEFUSED", 90, 255, 130);
}

public EvBombExploded()
{
    g_bBombPlanted = false;
    remove_task(TASK_BOMB_TIMER);

    if (get_pcvar_num(g_pBombTimer))
        ShowBombResult("BOMBA EKSPLODIRALA", 255, 60, 60);
}

public TaskDamageReport()
{
    for (new attacker = 1; attacker <= get_maxplayers(); attacker++)
    {
        if (!is_user_connected(attacker) || is_user_bot(attacker) || is_user_hltv(attacker))
            continue;

        new bool:hasDamage = false;

        for (new victim = 1; victim <= get_maxplayers(); victim++)
        {
            if (g_dmgGiven[attacker][victim] > 0)
            {
                hasDamage = true;
                break;
            }
        }

        if (!hasDamage)
            continue;

        client_print_color(attacker, print_chat, "^4[CS:GO]^1 Damage report (runda):");

        for (new victim = 1; victim <= get_maxplayers(); victim++)
        {
            if (g_dmgGiven[attacker][victim] <= 0)
                continue;

            new victimName[32];

            get_user_name(victim, victimName, charsmax(victimName));

            client_print(attacker, print_chat, "  %s: %d dmg", victimName, g_dmgGiven[attacker][victim]);
        }
    }

    for (new i = 1; i <= get_maxplayers(); i++)
        for (new j = 1; j <= get_maxplayers(); j++)
            g_dmgGiven[i][j] = 0;
}

public FwdKilled(id)
{
    if (get_pcvar_num(g_pScore))
        set_task(0.5, "TaskScoreHud");
}

public FwdSpawn(id)
{
    if (get_pcvar_num(g_pScore))
        set_task(1.0, "TaskScoreHud");
}

public TaskScoreHud()
{
    new tAlive = 0, ctAlive = 0;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_alive(i))
            continue;

        switch (get_user_team(i))
        {
            case 1: tAlive++;
            case 2: ctAlive++;
        }
    }

    new mode[32];

    switch (get_cvar_num("csgo_mode"))
    {
        case 1: copy(mode, charsmax(mode), "DM");
        case 2: copy(mode, charsmax(mode), "Retakes");
        default: copy(mode, charsmax(mode), "Klasika");
    }

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || !csgo_get_hud(i))
            continue;

        set_hudmessage(230, 230, 230, 0.02, 0.12, 0, 0.0, 1.2, 0.1, 0.1, -1);
        ShowSyncHudMsg(i, g_syncScore, "CS:GO Remake | %s | %d : %d | Zivi: T %d : %d CT",
            mode, g_tScore, g_ctScore, tAlive, ctAlive);
    }
}