// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// ===========================================================================
// CS:GO Anti-Cheat v1.0 — WH blocker + aimbot detection
//
// 1) WALLHACK BLOCKER (network level, radi na vanilla CS 1.6 klijentu):
//    Hook na FM_AddToFullPack izbacuje zive protivnike iz snapshot-a klijentu
//    kada nisu vidljivi (nema line-of-sight do glave/grudi/nogu). Klijent bukvalno
//    ne dobije origin/entitet igraca iza zida, pa ESP/box/chams WH nema sta da crta.
//    Timski drugovi, mrtvi igraci, spectator/HLTV i sopstveni igrac ostaju normalni.
//    LOS se kesira po paru (host, target) da TraceLine ne optereti tick.
//
// 2) AIMBOT DETECTION:
//    - "snap" detekcija: poredi ugao pogleda u trenutku pogotka sa ugloм iz
//      prethodnog usercmd-a (tick snap) i sa uglom ~100ms ranije (window snap);
//      ako se igrac u jednom ticku okrenuo veliki ugao i pogodio veoma blizu
//      centra protivnika (head/chest), skuplja suspicion poene.
//    - recompenzacija za recoil: poredi efektivni pogled (v_angle + punchangle)
//      sa metom, tako da spray/recoil ne pravi lazni snap.
//    - "invisible tracking" (WH+aimbot): ako igrac 0.8s+ prati kretanje
//      nevidljivog protivnika iza zida (pogled se okrece zajedno sa metom,
//      mala greska) -> visoki suspicion poeni.
//    - poeni se trose vremenom; kada predju csgo_ac_score_limit:
//      action 0 = samo log, 1 = kick, 2 = ban (banid + writeid, opciono IP ban).
//    - botovi/HLTV i admini sa ADMIN_IMMUNITY (cvar) su izuzeti iz detekcije.
//
// 3) LOGOVANJE / ADMIN:
//    logs/csgo-anticheat.log, chat obavestenje na akciju, RCON:
//    csgo_ac_status, csgo_ac_checkvis <#host> <#target>.
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>

#define PLUGIN  "CS:GO Anti-Cheat"
#define VERSION "1.0"
#define AUTHOR  "Gligorije (custom)"

#define TASK_AC_MONITOR 8710
#define TASK_AC_DECAY   8711

#define AC_HIST_SIZE     20
#define AC_SNAP_WINDOW   0.10
#define AC_SNAP_TOL      0.15
#define AC_TRACK_INTERVAL 0.10

#define AC_MAX_CLIENTS 32

new g_iMaxClients;

// Cvars
new g_pEnabled;
new g_pWallEnabled;
new g_pVisInterval;
new g_pAimEnabled;
new g_pWhTrackEnabled;
new g_pAction;
new g_pBanMinutes;
new g_pBanIP;
new g_pScoreLimit;
new g_pDecayInterval;
new g_pImmunity;

new g_pSnapTickAngle;
new g_pSnapTickError;
new g_pSnapTickPoints;
new g_pSnapWindowAngle;
new g_pSnapWindowError;
new g_pSnapWindowPoints;
new g_pSnapComboBonus;
new g_pSnapComboTime;
new g_pSnapMinDistance;

new g_pTrackTime;
new g_pTrackTurn;
new g_pTrackError;
new g_pTrackPoints;
new g_pTrackCooldown;

new g_pLockEnabled;
new g_pLockTime;
new g_pLockTurn;
new g_pLockMove;
new g_pLockError;
new g_pLockPoints;
new g_pLockCooldown;

// Visibility cache: [host][target]
new Float:g_fVisNext[MAX_PLAYERS + 1][MAX_PLAYERS + 1];
new bool:g_bVisCache[MAX_PLAYERS + 1][MAX_PLAYERS + 1];

// Suspicion score
new g_iScore[MAX_PLAYERS + 1];
new bool:g_bPunished[MAX_PLAYERS + 1];
new Float:g_fLastSnapTick[MAX_PLAYERS + 1];
new bool:g_bHasSnapTick[MAX_PLAYERS + 1];
new Float:g_fNextDecay;

// View angle history (usercmd)
new Float:g_histTime[MAX_PLAYERS + 1][AC_HIST_SIZE];
new Float:g_histAng[MAX_PLAYERS + 1][AC_HIST_SIZE][3];
new g_histPos[MAX_PLAYERS + 1];

new Float:g_curCmdAng[MAX_PLAYERS + 1][3];
new Float:g_prevCmdAng[MAX_PLAYERS + 1][3];
new Float:g_curCmdTime[MAX_PLAYERS + 1];
new Float:g_prevCmdTime[MAX_PLAYERS + 1];
new bool:g_bHasCmd[MAX_PLAYERS + 1];
new bool:g_bPrevValid[MAX_PLAYERS + 1];
new Float:g_fLastEval[MAX_PLAYERS + 1];

// Invisible target tracking (WH+aimbot)
new g_iTrackTarget[MAX_PLAYERS + 1];
new Float:g_fTrackStart[MAX_PLAYERS + 1];
new Float:g_fTrackLast[MAX_PLAYERS + 1];
new Float:g_fTrackTurn[MAX_PLAYERS + 1];
new Float:g_fTrackLastFwd[MAX_PLAYERS + 1][3];
new Float:g_fTrackCooldown[MAX_PLAYERS + 1];

// Visible target perfect-lock tracking (smooth/visible aimbot)
new g_iLockTarget[MAX_PLAYERS + 1];
new Float:g_fLockStart[MAX_PLAYERS + 1];
new Float:g_fLockLast[MAX_PLAYERS + 1];
new Float:g_fLockTurn[MAX_PLAYERS + 1];
new Float:g_fLockMove[MAX_PLAYERS + 1];
new Float:g_fLockLastFwd[MAX_PLAYERS + 1][3];
new Float:g_fLockLastPos[MAX_PLAYERS + 1][3];
new Float:g_fLockCooldown[MAX_PLAYERS + 1];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_iMaxClients = get_maxplayers();

    if (g_iMaxClients < 1 || g_iMaxClients > MAX_PLAYERS)
        g_iMaxClients = get_cvar_num("maxplayers");

    if (g_iMaxClients < 1 || g_iMaxClients > MAX_PLAYERS)
        g_iMaxClients = 16;

    g_pEnabled = register_cvar("csgo_ac_enabled", "1");
    g_pWallEnabled = register_cvar("csgo_ac_wallblock", "1");
    g_pVisInterval = register_cvar("csgo_ac_vis_interval", "0.04");
    g_pAimEnabled = register_cvar("csgo_ac_aimbot", "1");
    g_pWhTrackEnabled = register_cvar("csgo_ac_whtrack", "1");

    g_pAction = register_cvar("csgo_ac_action", "2");          // 0=log, 1=kick, 2=ban
    g_pBanMinutes = register_cvar("csgo_ac_ban_minutes", "0"); // 0=permanent
    g_pBanIP = register_cvar("csgo_ac_ban_ip", "1");
    g_pScoreLimit = register_cvar("csgo_ac_score_limit", "110");
    g_pDecayInterval = register_cvar("csgo_ac_decay_interval", "15");
    g_pImmunity = register_cvar("csgo_ac_immunity", "1");

    g_pSnapTickAngle = register_cvar("csgo_ac_snap_tick_angle", "18.0");
    g_pSnapTickError = register_cvar("csgo_ac_snap_tick_error", "1.2");
    g_pSnapTickPoints = register_cvar("csgo_ac_snap_tick_points", "45");
    g_pSnapWindowAngle = register_cvar("csgo_ac_snap_window_angle", "25.0");
    g_pSnapWindowError = register_cvar("csgo_ac_snap_window_error", "1.8");
    g_pSnapWindowPoints = register_cvar("csgo_ac_snap_window_points", "12");
    g_pSnapComboBonus = register_cvar("csgo_ac_snap_combo_bonus", "18");
    g_pSnapComboTime = register_cvar("csgo_ac_snap_combo_time", "10.0");
    g_pSnapMinDistance = register_cvar("csgo_ac_snap_min_distance", "200.0");

    g_pTrackTime = register_cvar("csgo_ac_track_time", "0.8");
    g_pTrackTurn = register_cvar("csgo_ac_track_turn", "12.0");
    g_pTrackError = register_cvar("csgo_ac_track_error", "4.0");
    g_pTrackPoints = register_cvar("csgo_ac_track_points", "100");
    g_pTrackCooldown = register_cvar("csgo_ac_track_cooldown", "6.0");

    g_pLockEnabled = register_cvar("csgo_ac_lock", "1");
    g_pLockTime = register_cvar("csgo_ac_lock_time", "2.0");
    g_pLockTurn = register_cvar("csgo_ac_lock_turn", "15.0");
    g_pLockMove = register_cvar("csgo_ac_lock_move", "180.0");
    g_pLockError = register_cvar("csgo_ac_lock_error", "1.2");
    g_pLockPoints = register_cvar("csgo_ac_lock_points", "35");
    g_pLockCooldown = register_cvar("csgo_ac_lock_cooldown", "15.0");

    register_concmd("csgo_ac_status", "CmdAcStatus", ADMIN_ALL, "- prikaz anti-cheat podesavanja i sumnji");
    register_concmd("csgo_ac_checkvis", "CmdAcCheckVis", ADMIN_ALL, "<host> <target> - provera LOS kesa");

    // Post forward: SUPERCEED uklanja entitet iz fullpack-a (isti mehanizam kao csgo_hud markeri).
    register_forward(FM_AddToFullPack, "FwdAddToFullPack", 1);
    register_forward(FM_CmdStart, "FwdCmdStart", 0);

    RegisterHam(Ham_TraceAttack, "player", "FwdTraceAttack", 1);
    RegisterHam(Ham_Spawn, "player", "FwdSpawnPost", 1);

    set_task(AC_TRACK_INTERVAL, "TaskAcMonitor", TASK_AC_MONITOR, "", 0, "b");
    set_task(1.0, "TaskAcDecay", TASK_AC_DECAY, "", 0, "b");

    server_print("[CS:GO Anti-Cheat] v%s init (WH snapshot blocker + aimbot snap/track detekcija)", VERSION);
}

public plugin_cfg()
{
    server_print("[CS:GO Anti-Cheat] wallblock=%d vis_interval=%.2fs aimbot=%d whtrack=%d action=%d score_limit=%d",
        get_pcvar_num(g_pWallEnabled), get_pcvar_float(g_pVisInterval),
        get_pcvar_num(g_pAimEnabled), get_pcvar_num(g_pWhTrackEnabled),
        get_pcvar_num(g_pAction), get_pcvar_num(g_pScoreLimit));
}

// ===================== HELPERS =====================

stock bool:IsHumanAlive(id)
{
    if (id < 1 || id > g_iMaxClients)
        return false;

    if (!is_user_connected(id) || !is_user_alive(id) || is_user_bot(id) || is_user_hltv(id))
        return false;

    return true;
}

stock bool:IsTrackEnemy(host, target)
{
    if (host == target || target < 1 || target > g_iMaxClients)
        return false;

    if (!is_user_alive(target))
        return false;

    new th = get_user_team(host);
    new tt = get_user_team(target);

    return (th >= 1 && th <= 2 && tt >= 1 && tt <= 2 && th != tt);
}

stock bool:IsImmune(id)
{
    if (!get_pcvar_num(g_pImmunity))
        return false;

    return ((get_user_flags(id) & ADMIN_IMMUNITY) != 0);
}

stock AngleToForward(const Float:ang[3], Float:fwd[3])
{
    new Float:sp = floatsin(ang[0], degrees);
    new Float:cp = floatcos(ang[0], degrees);
    new Float:sy = floatsin(ang[1], degrees);
    new Float:cy = floatcos(ang[1], degrees);

    fwd[0] = cp * cy;
    fwd[1] = cp * sy;
    fwd[2] = -sp;
}

stock Float:AngleBetween(const Float:a[3], const Float:b[3])
{
    new Float:lenA = floatsqroot(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]);
    new Float:lenB = floatsqroot(b[0] * b[0] + b[1] * b[1] + b[2] * b[2]);

    if (lenA < 0.0001 || lenB < 0.0001)
        return 180.0;

    new Float:dot = (a[0] * b[0] + a[1] * b[1] + a[2] * b[2]) / (lenA * lenB);

    if (dot > 1.0)
        dot = 1.0;
    else if (dot < -1.0)
        dot = -1.0;

    return floatacos(dot, degrees);
}

stock Float:AngleToPoint(const Float:fwd[3], const Float:from[3], const Float:point[3])
{
    new Float:diff[3];

    diff[0] = point[0] - from[0];
    diff[1] = point[1] - from[1];
    diff[2] = point[2] - from[2];

    return AngleBetween(fwd, diff);
}

stock Float:PointDistance(const Float:a[3], const Float:b[3])
{
    new Float:dx = a[0] - b[0];
    new Float:dy = a[1] - b[1];
    new Float:dz = a[2] - b[2];

    return floatsqroot(dx * dx + dy * dy + dz * dz);
}

// ===================== WALLHACK BLOCKER =====================

// Vraca true ako izmedju ociju hosta i tacke nema cvrste prepreke.
stock bool:TracePointClear(const Float:start[3], const Float:end[3], host, target)
{
    engfunc(EngFunc_TraceLine, start, end, 0, host, 0);

    new pHit = get_tr2(0, TR_pHit);
    new Float:frac;
    get_tr2(0, TR_flFraction, frac);

    if (pHit == target)
        return true;

    if (frac >= 0.999)
        return true;

    return false;
}

stock bool:IsPlayerVisibleRaw(host, target)
{
    static Float:start[3], Float:end[3], Float:ofs[3], Float:org[3], Float:vofs[3];

    pev(host, pev_origin, start);
    pev(host, pev_view_ofs, ofs);
    start[0] += ofs[0];
    start[1] += ofs[1];
    start[2] += ofs[2];

    pev(target, pev_origin, org);
    pev(target, pev_view_ofs, vofs);

    // 1) glava / oci
    end[0] = org[0] + vofs[0];
    end[1] = org[1] + vofs[1];
    end[2] = org[2] + vofs[2];

    if (TracePointClear(start, end, host, target))
        return true;

    // 2) centar tela
    end[0] = org[0];
    end[1] = org[1];
    end[2] = org[2];

    if (TracePointClear(start, end, host, target))
        return true;

    // 3) donji deo tela (noge)
    end[2] = org[2] - 22.0;

    if (TracePointClear(start, end, host, target))
        return true;

    return false;
}

stock bool:IsVisibleCached(host, target)
{
    static Float:now, Float:interval;

    now = get_gametime();

    if (now < g_fVisNext[host][target])
        return g_bVisCache[host][target];

    interval = get_pcvar_float(g_pVisInterval);

    if (interval < 0.02)
        interval = 0.02;
    else if (interval > 0.50)
        interval = 0.50;

    g_fVisNext[host][target] = now + interval;
    g_bVisCache[host][target] = IsPlayerVisibleRaw(host, target);

    return g_bVisCache[host][target];
}

public FwdAddToFullPack(esHandle, e, ent, host, hostFlags, player, pSet)
{
    // 99% poziva su entiteti van igraca (oruzja, projektili, mape...) - cist int filter.
    if (ent < 1 || ent > g_iMaxClients || host < 1 || host > g_iMaxClients || ent == host)
        return FMRES_IGNORED;

    // Bot/HLTV hostovi ne primaju mrezu; brzi izlaz pre cvar/alive poziva.
    if (is_user_bot(host) || is_user_hltv(host))
        return FMRES_IGNORED;

    if (!is_user_alive(host))
        return FMRES_IGNORED;

    if (!get_pcvar_num(g_pEnabled) || !get_pcvar_num(g_pWallEnabled))
        return FMRES_IGNORED;

    if (!is_user_alive(ent))
        return FMRES_IGNORED;

    // Ako je host u observer modu, ne diraj.
    if (pev(host, pev_iuser1))
        return FMRES_IGNORED;

    new th = get_user_team(host);
    new tt = get_user_team(ent);

    // Timski drugovi uvek vidljivi; samo T vs CT.
    if (th < 1 || th > 2 || tt < 1 || tt > 2 || th == tt)
        return FMRES_IGNORED;

    if (!IsVisibleCached(host, ent))
        return FMRES_SUPERCEDE;

    return FMRES_IGNORED;
}

// ===================== AIMBOT: VIEW HISTORY =====================

public FwdCmdStart(id, uc_handle, seed)
{
    if (id < 1 || id > g_iMaxClients)
        return FMRES_IGNORED;

    if (!is_user_alive(id) || is_user_bot(id) || is_user_hltv(id))
        return FMRES_IGNORED;

    if (!get_pcvar_num(g_pEnabled) || !get_pcvar_num(g_pAimEnabled))
        return FMRES_IGNORED;

    static Float:ang[3];
    get_uc(uc_handle, UC_ViewAngles, ang);

    new Float:now = get_gametime();

    g_bPrevValid[id] = g_bHasCmd[id];

    if (g_bHasCmd[id])
    {
        g_prevCmdAng[id][0] = g_curCmdAng[id][0];
        g_prevCmdAng[id][1] = g_curCmdAng[id][1];
        g_prevCmdAng[id][2] = g_curCmdAng[id][2];
        g_prevCmdTime[id] = g_curCmdTime[id];
    }

    g_curCmdAng[id][0] = ang[0];
    g_curCmdAng[id][1] = ang[1];
    g_curCmdAng[id][2] = ang[2];
    g_curCmdTime[id] = now;
    g_bHasCmd[id] = true;

    new pos = g_histPos[id];
    g_histPos[id] = (pos + 1) % AC_HIST_SIZE;
    g_histTime[id][pos] = now;
    g_histAng[id][pos][0] = ang[0];
    g_histAng[id][pos][1] = ang[1];
    g_histAng[id][pos][2] = ang[2];

    return FMRES_IGNORED;
}

stock bool:GetHistoryAngle(id, Float:targetTime, Float:out[3])
{
    new best = -1;
    new Float:bestDiff = AC_SNAP_TOL;

    for (new i = 0; i < AC_HIST_SIZE; i++)
    {
        new Float:t = g_histTime[id][i];

        if (t <= 0.0)
            continue;

        new Float:d = floatabs(t - targetTime);

        if (d < bestDiff)
        {
            bestDiff = d;
            best = i;
        }
    }

    if (best < 0)
        return false;

    out[0] = g_histAng[id][best][0];
    out[1] = g_histAng[id][best][1];
    out[2] = g_histAng[id][best][2];

    return true;
}

// ===================== AIMBOT: HIT SNAP DETECTION =====================

public FwdTraceAttack(victim, attacker, Float:damage, Float:direction[3], tracehandle, damagebits)
{
    if (!get_pcvar_num(g_pEnabled) || !get_pcvar_num(g_pAimEnabled))
        return HAM_IGNORED;

    if (attacker < 1 || attacker > g_iMaxClients || victim < 1 || victim > g_iMaxClients || attacker == victim)
        return HAM_IGNORED;

    if (!IsHumanAlive(attacker) || !is_user_alive(victim))
        return HAM_IGNORED;

    if (!(damagebits & DMG_BULLET) || damage <= 0.0)
        return HAM_IGNORED;

    if (g_bPunished[attacker] || IsImmune(attacker))
        return HAM_IGNORED;

    new ta = get_user_team(attacker);
    new tv = get_user_team(victim);

    if (ta < 1 || ta > 2 || ta == tv)
        return HAM_IGNORED;

    new Float:now = get_gametime();

    // Jedan metak = jedan dogadjaj (shotgun ima vise TraceAttack poziva po ispaljenju).
    if (now - g_fLastEval[attacker] < 0.04)
        return HAM_IGNORED;

    g_fLastEval[attacker] = now;

    static Float:eye[3], Float:ofs[3], Float:org[3], Float:vofs[3];
    static Float:head[3], Float:chest[3];
    static Float:curAng[3], Float:punch[3], Float:effAng[3];
    static Float:curFwd[3], Float:effFwd[3], Float:prevFwd[3], Float:winFwd[3];

    pev(attacker, pev_origin, eye);
    pev(attacker, pev_view_ofs, ofs);
    eye[0] += ofs[0];
    eye[1] += ofs[1];
    eye[2] += ofs[2];

    pev(victim, pev_origin, org);
    pev(victim, pev_view_ofs, vofs);

    head[0] = org[0] + vofs[0];
    head[1] = org[1] + vofs[1];
    head[2] = org[2] + vofs[2];

    chest[0] = org[0];
    chest[1] = org[1];
    chest[2] = org[2];

    new Float:dist = PointDistance(eye, head);
    new Float:minDist = get_pcvar_float(g_pSnapMinDistance);

    if (dist < minDist)
        return HAM_IGNORED;

    pev(attacker, pev_v_angle, curAng);
    pev(attacker, pev_punchangle, punch);

    // Efektivni pogled = gde crosshair zaista pokazuje (ukljucujuci recoil punch).
    effAng[0] = curAng[0] + punch[0];
    effAng[1] = curAng[1] + punch[1];
    effAng[2] = 0.0;

    AngleToForward(effAng, effFwd);
    AngleToForward(curAng, curFwd);

    new Float:headErr = AngleToPoint(effFwd, eye, head);
    new Float:chestErr = AngleToPoint(effFwd, eye, chest);
    new Float:errCurrent = (headErr < chestErr) ? headErr : chestErr;

    // --- Tick snap: skok pogleda u jednom usercmd-u (izmedju dve komande) ---
    new bool:snapTick = false;
    new bool:snapWindow = false;
    new Float:tickDelta = 0.0;
    new Float:windowDelta = 0.0;
    new Float:tickAngle = get_pcvar_float(g_pSnapTickAngle);
    new Float:tickError = get_pcvar_float(g_pSnapTickError);
    new Float:windowAngle = get_pcvar_float(g_pSnapWindowAngle);
    new Float:windowError = get_pcvar_float(g_pSnapWindowError);

    if (g_bPrevValid[attacker] && (now - g_prevCmdTime[attacker]) <= 0.08)
    {
        AngleToForward(g_prevCmdAng[attacker], prevFwd);
        tickDelta = AngleBetween(prevFwd, curFwd);

        if (tickDelta >= tickAngle && errCurrent <= tickError)
            snapTick = true;
    }

    // --- Window snap: veliki skok u poslednjih ~100ms ---
    if (!snapTick)
    {
        static Float:winAng[3];

        if (GetHistoryAngle(attacker, now - AC_SNAP_WINDOW, winAng))
        {
            AngleToForward(winAng, winFwd);
            windowDelta = AngleBetween(winFwd, curFwd);

            if (windowDelta >= windowAngle && errCurrent <= windowError)
                snapWindow = true;
        }
    }

    if (snapTick)
    {
        new pts = get_pcvar_num(g_pSnapTickPoints);
        new Float:comboTime = get_pcvar_float(g_pSnapComboTime);

        if (g_bHasSnapTick[attacker] && (now - g_fLastSnapTick[attacker]) <= comboTime)
            pts += get_pcvar_num(g_pSnapComboBonus);

        g_bHasSnapTick[attacker] = true;
        g_fLastSnapTick[attacker] = now;

        static detail[128];
        formatex(detail, charsmax(detail), "dmg=%.0f tickDelta=%.1f err=%.2f dist=%.0f", damage, tickDelta, errCurrent, dist);
        AddSuspicion(attacker, pts, "aimbot_snap_tick", detail);
    }
    else if (snapWindow)
    {
        new pts = get_pcvar_num(g_pSnapWindowPoints);

        static detail[128];
        formatex(detail, charsmax(detail), "dmg=%.0f windowDelta=%.1f err=%.2f dist=%.0f", damage, windowDelta, errCurrent, dist);
        AddSuspicion(attacker, pts, "aimbot_snap_window", detail);
    }

    return HAM_IGNORED;
}

// ===================== AIMBOT: WH TRACKING DETECTION =====================

public TaskAcMonitor()
{
    if (!get_pcvar_num(g_pEnabled) || !get_pcvar_num(g_pAimEnabled) || !get_pcvar_num(g_pWhTrackEnabled))
        return;

    static Float:now;
    now = get_gametime();

    static Float:maxErr, Float:trackTime, Float:trackTurn;
    maxErr = get_pcvar_float(g_pTrackError);
    trackTime = get_pcvar_float(g_pTrackTime);
    trackTurn = get_pcvar_float(g_pTrackTurn);

    for (new id = 1; id <= g_iMaxClients; id++)
    {
        if (!IsHumanAlive(id) || g_bPunished[id] || IsImmune(id))
            continue;

        static Float:ang[3], Float:punch[3], Float:eye[3], Float:ofs[3], Float:fwd[3];
        pev(id, pev_v_angle, ang);
        pev(id, pev_punchangle, punch);
        ang[0] += punch[0];
        ang[1] += punch[1];
        AngleToForward(ang, fwd);

        pev(id, pev_origin, eye);
        pev(id, pev_view_ofs, ofs);
        eye[0] += ofs[0];
        eye[1] += ofs[1];
        eye[2] += ofs[2];

        new bestTarget = 0;
        new Float:bestErr = 999.0;
        static Float:bestOrg[3];
        bestOrg[0] = 0.0;
        bestOrg[1] = 0.0;
        bestOrg[2] = 0.0;

        for (new v = 1; v <= g_iMaxClients; v++)
        {
            if (!IsTrackEnemy(id, v))
                continue;

            static Float:org[3], Float:vofs[3], Float:head[3], Float:errHead, Float:errChest, Float:err;
            pev(v, pev_origin, org);
            pev(v, pev_view_ofs, vofs);

            head[0] = org[0] + vofs[0];
            head[1] = org[1] + vofs[1];
            head[2] = org[2] + vofs[2];

            errHead = AngleToPoint(fwd, eye, head);
            errChest = AngleToPoint(fwd, eye, org);
            err = (errHead < errChest) ? errHead : errChest;

            if (err < bestErr)
            {
                bestErr = err;
                bestTarget = v;
                bestOrg[0] = org[0];
                bestOrg[1] = org[1];
                bestOrg[2] = org[2];
            }
        }

        if (bestTarget == 0 || bestErr > maxErr)
        {
            g_iTrackTarget[id] = 0;
            g_fTrackTurn[id] = 0.0;
            g_fTrackStart[id] = 0.0;
            g_iLockTarget[id] = 0;
            g_fLockTurn[id] = 0.0;
            g_fLockMove[id] = 0.0;
            continue;
        }

        if (IsVisibleCached(id, bestTarget))
        {
            // Vidljiva meta: normalno pracenje; proveri eventualni "savrseni lock".
            g_iTrackTarget[id] = 0;
            g_fTrackTurn[id] = 0.0;
            g_fTrackStart[id] = 0.0;

            if (!get_pcvar_num(g_pLockEnabled) || bestErr > get_pcvar_float(g_pLockError))
            {
                g_iLockTarget[id] = 0;
                g_fLockTurn[id] = 0.0;
                g_fLockMove[id] = 0.0;
                continue;
            }

            if (g_iLockTarget[id] == bestTarget && g_fLockLast[id] > 0.0)
            {
                if ((now - g_fLockLast[id]) <= 0.5)
                {
                    new Float:dv = AngleBetween(g_fLockLastFwd[id], fwd);

                    if (dv < 35.0)
                        g_fLockTurn[id] += dv;

                    new Float:dm = PointDistance(g_fLockLastPos[id], bestOrg);

                    if (dm < 200.0)
                        g_fLockMove[id] += dm;

                    g_fLockLastFwd[id][0] = fwd[0];
                    g_fLockLastFwd[id][1] = fwd[1];
                    g_fLockLastFwd[id][2] = fwd[2];
                    g_fLockLastPos[id][0] = bestOrg[0];
                    g_fLockLastPos[id][1] = bestOrg[1];
                    g_fLockLastPos[id][2] = bestOrg[2];
                    g_fLockLast[id] = now;

                    if ((now - g_fLockStart[id]) >= get_pcvar_float(g_pLockTime)
                        && g_fLockTurn[id] >= get_pcvar_float(g_pLockTurn)
                        && g_fLockMove[id] >= get_pcvar_float(g_pLockMove)
                        && now >= g_fLockCooldown[id])
                    {
                        static lockDetail[128];
                        formatex(lockDetail, charsmax(lockDetail), "lockTarget=%d err=%.2f turn=%.1f move=%.0f dur=%.2f",
                            bestTarget, bestErr, g_fLockTurn[id], g_fLockMove[id], now - g_fLockStart[id]);

                        g_fLockCooldown[id] = now + get_pcvar_float(g_pLockCooldown);
                        g_iLockTarget[id] = 0;
                        g_fLockTurn[id] = 0.0;
                        g_fLockMove[id] = 0.0;
                        g_fLockStart[id] = 0.0;

                        AddSuspicion(id, get_pcvar_num(g_pLockPoints), "aimbot_lock_track", lockDetail);
                    }
                }
                else
                {
                    g_fLockStart[id] = now;
                    g_fLockLast[id] = now;
                    g_fLockTurn[id] = 0.0;
                    g_fLockMove[id] = 0.0;
                    g_fLockLastFwd[id][0] = fwd[0];
                    g_fLockLastFwd[id][1] = fwd[1];
                    g_fLockLastFwd[id][2] = fwd[2];
                    g_fLockLastPos[id][0] = bestOrg[0];
                    g_fLockLastPos[id][1] = bestOrg[1];
                    g_fLockLastPos[id][2] = bestOrg[2];
                }
            }
            else
            {
                g_iLockTarget[id] = bestTarget;
                g_fLockStart[id] = now;
                g_fLockLast[id] = now;
                g_fLockTurn[id] = 0.0;
                g_fLockMove[id] = 0.0;
                g_fLockLastFwd[id][0] = fwd[0];
                g_fLockLastFwd[id][1] = fwd[1];
                g_fLockLastFwd[id][2] = fwd[2];
                g_fLockLastPos[id][0] = bestOrg[0];
                g_fLockLastPos[id][1] = bestOrg[1];
                g_fLockLastPos[id][2] = bestOrg[2];
            }

            continue;
        }

        // Nevidljiva meta: reset lock stanja, proveri WH+aimbot pracenje.
        g_iLockTarget[id] = 0;
        g_fLockTurn[id] = 0.0;
        g_fLockMove[id] = 0.0;

        if (g_iTrackTarget[id] == bestTarget && g_fTrackLast[id] > 0.0)
        {
            if ((now - g_fTrackLast[id]) <= 0.5)
            {
                new Float:delta = AngleBetween(g_fTrackLastFwd[id], fwd);

                // Ignorisi teleport/spin vece od 35 stepeni u jednom ticku.
                if (delta < 35.0)
                    g_fTrackTurn[id] += delta;
            }

            g_fTrackLastFwd[id][0] = fwd[0];
            g_fTrackLastFwd[id][1] = fwd[1];
            g_fTrackLastFwd[id][2] = fwd[2];
            g_fTrackLast[id] = now;

            if ((now - g_fTrackStart[id]) >= trackTime && g_fTrackTurn[id] >= trackTurn && now >= g_fTrackCooldown[id])
            {
                static detail[128];
                formatex(detail, charsmax(detail), "hiddenTarget=%d err=%.2f turn=%.1f dur=%.2f",
                    bestTarget, bestErr, g_fTrackTurn[id], now - g_fTrackStart[id]);

                g_fTrackCooldown[id] = now + get_pcvar_float(g_pTrackCooldown);
                g_iTrackTarget[id] = 0;
                g_fTrackTurn[id] = 0.0;
                g_fTrackStart[id] = 0.0;

                AddSuspicion(id, get_pcvar_num(g_pTrackPoints), "wh_aim_track", detail);
            }
        }
        else
        {
            g_iTrackTarget[id] = bestTarget;
            g_fTrackStart[id] = now;
            g_fTrackLast[id] = now;
            g_fTrackTurn[id] = 0.0;
            g_fTrackLastFwd[id][0] = fwd[0];
            g_fTrackLastFwd[id][1] = fwd[1];
            g_fTrackLastFwd[id][2] = fwd[2];
        }
    }
}

// ===================== SUSPICION / PUNISHMENT =====================

stock AddSuspicion(id, points, const event[], const detail[])
{
    if (id < 1 || id > g_iMaxClients || g_bPunished[id] || points <= 0)
        return;

    if (!get_pcvar_num(g_pEnabled) || IsImmune(id))
        return;

    new name[32], authid[35];

    get_user_name(id, name, charsmax(name));
    get_user_authid(id, authid, charsmax(authid));

    new score = g_iScore[id] + points;
    g_iScore[id] = score;

    log_to_file("csgo-anticheat.log", "FLAG %s <%s> | %s +%d => score %d | %s",
        name, authid, event, points, score, detail);

    new limit = get_pcvar_num(g_pScoreLimit);

    if (limit < 1)
        limit = 1;

    if (score >= limit)
        PunishCheater(id, event, detail);
}

stock bool:IsValidAuthID(const authid[])
{
    return (authid[0] != EOS
        && !equal(authid, "STEAM_ID_LAN")
        && !equal(authid, "STEAM_ID_PENDING")
        && !equal(authid, "STEAM_ID_UNKNOWN")
        && !equal(authid, "VALVE_ID_LAN")
        && !equal(authid, "VALVE_ID_PENDING"));
}

stock PunishCheater(id, const event[], const detail[])
{
    if (g_bPunished[id])
        return;

    new name[32], authid[35], ip[24];

    get_user_name(id, name, charsmax(name));
    get_user_authid(id, authid, charsmax(authid));
    get_user_ip(id, ip, charsmax(ip), 1);

    new action = get_pcvar_num(g_pAction);
    new score = g_iScore[id];

    log_to_file("csgo-anticheat.log", "DETECT action=%d | %s <%s> ip=%s | score=%d | %s | %s",
        action, name, authid, ip, score, event, detail);

    if (action <= 0)
    {
        console_print(0, "[Anti-Cheat] %s <%s> flagged (%s, score %d) - log-only mod", name, authid, event, score);
        g_iScore[id] = 0;
        return;
    }

    g_bPunished[id] = true;
    g_iScore[id] = 0;

    if (action == 1)
    {
        client_print_color(0, print_chat, "^4[Anti-Cheat]^1 Igrac ^3%s^1 je izbacen (detekcija: %s).", name, event);
        server_cmd("kick #%d ^"Anti-Cheat: %s^"", get_user_userid(id), event);
        return;
    }

    // action == 2: ban
    new minutes = get_pcvar_num(g_pBanMinutes);
    if (minutes < 0)
        minutes = 0;

    new bool:validAuth = IsValidAuthID(authid);
    new bool:banIp = ((get_pcvar_num(g_pBanIP) != 0) || !validAuth) && ip[0] != EOS;
    new userid = get_user_userid(id);
    new cmd[256], tmp[256];

    client_print_color(0, print_chat, "^4[Anti-Cheat]^1 Igrac ^3%s^1 je banovan (detekcija: %s).", name, event);

    formatex(cmd, charsmax(cmd), "kick #%d ^"Anti-Cheat: %s^"", userid, event);

    if (validAuth)
    {
        formatex(tmp, charsmax(tmp), "%s;wait;banid %d ^"%s^";wait;writeid", cmd, minutes, authid);
        copy(cmd, charsmax(cmd), tmp);
    }

    if (banIp)
    {
        formatex(tmp, charsmax(tmp), "%s;wait;addip %d ^"%s^";wait;writeip", cmd, minutes, ip);
        copy(cmd, charsmax(cmd), tmp);
    }

    server_cmd("%s", cmd);
}

public TaskAcDecay()
{
    static Float:now;
    now = get_gametime();

    if (now < g_fNextDecay)
        return;

    new Float:interval = get_pcvar_float(g_pDecayInterval);

    if (interval < 1.0)
        interval = 1.0;

    g_fNextDecay = now + interval;

    for (new i = 1; i <= g_iMaxClients; i++)
    {
        if (g_iScore[i] > 0)
            g_iScore[i]--;
    }
}

// ===================== STATE RESET =====================

stock ResetVisibilityCache(id)
{
    if (id < 1 || id > g_iMaxClients)
        return;

    for (new i = 1; i <= g_iMaxClients; i++)
    {
        g_fVisNext[id][i] = 0.0;
        g_bVisCache[id][i] = false;
        g_fVisNext[i][id] = 0.0;
        g_bVisCache[i][id] = false;
    }
}

stock ResetAimRuntime(id)
{
    g_bHasCmd[id] = false;
    g_bPrevValid[id] = false;
    g_curCmdTime[id] = 0.0;
    g_prevCmdTime[id] = 0.0;
    g_curCmdAng[id][0] = 0.0;
    g_curCmdAng[id][1] = 0.0;
    g_curCmdAng[id][2] = 0.0;
    g_prevCmdAng[id][0] = 0.0;
    g_prevCmdAng[id][1] = 0.0;
    g_prevCmdAng[id][2] = 0.0;
    g_histPos[id] = 0;
    g_fLastEval[id] = 0.0;

    for (new i = 0; i < AC_HIST_SIZE; i++)
    {
        g_histTime[id][i] = 0.0;
        g_histAng[id][i][0] = 0.0;
        g_histAng[id][i][1] = 0.0;
        g_histAng[id][i][2] = 0.0;
    }

    g_iTrackTarget[id] = 0;
    g_fTrackStart[id] = 0.0;
    g_fTrackLast[id] = 0.0;
    g_fTrackTurn[id] = 0.0;
    g_fTrackCooldown[id] = 0.0;
    g_fTrackLastFwd[id][0] = 0.0;
    g_fTrackLastFwd[id][1] = 0.0;
    g_fTrackLastFwd[id][2] = 0.0;

    g_iLockTarget[id] = 0;
    g_fLockStart[id] = 0.0;
    g_fLockLast[id] = 0.0;
    g_fLockTurn[id] = 0.0;
    g_fLockMove[id] = 0.0;
    g_fLockLastFwd[id][0] = 0.0;
    g_fLockLastFwd[id][1] = 0.0;
    g_fLockLastFwd[id][2] = 0.0;
    g_fLockLastPos[id][0] = 0.0;
    g_fLockLastPos[id][1] = 0.0;
    g_fLockLastPos[id][2] = 0.0;
    g_fLockCooldown[id] = 0.0;
}

public client_putinserver(id)
{
    if (id < 1 || id > g_iMaxClients)
        return;

    g_iScore[id] = 0;
    g_bPunished[id] = false;
    g_bHasSnapTick[id] = false;
    g_fLastSnapTick[id] = 0.0;

    ResetAimRuntime(id);
    ResetVisibilityCache(id);
}

public client_disconnected(id)
{
    if (id < 1 || id > g_iMaxClients)
        return;

    g_iScore[id] = 0;
    g_bPunished[id] = false;
    g_bHasSnapTick[id] = false;
    g_fLastSnapTick[id] = 0.0;

    ResetAimRuntime(id);
    ResetVisibilityCache(id);
}

public FwdSpawnPost(id)
{
    if (id < 1 || id > g_iMaxClients)
        return HAM_IGNORED;

    g_bHasSnapTick[id] = false;
    g_fLastSnapTick[id] = 0.0;

    ResetAimRuntime(id);

    return HAM_IGNORED;
}

// ===================== ADMIN DIAGNOSTIKA =====================

public CmdAcStatus(id, level, cid)
{
    console_print(id, "[CS:GO Anti-Cheat] v%s | enabled=%d wallblock=%d vis_interval=%dms aimbot=%d whtrack=%d lock=%d action=%d",
        VERSION, get_pcvar_num(g_pEnabled), get_pcvar_num(g_pWallEnabled),
        floatround(get_pcvar_float(g_pVisInterval) * 1000.0), get_pcvar_num(g_pAimEnabled),
        get_pcvar_num(g_pWhTrackEnabled), get_pcvar_num(g_pLockEnabled), get_pcvar_num(g_pAction));

    console_print(id, "  score_limit=%d decay=%.0fs ban_minutes=%d ban_ip=%d immunity=%d | snapTick=%.1fdeg/%.2fdeg/%dpts snapWindow=%.1fdeg/%.2fdeg/%dpts combo=+%d track=%.1fs/%.1fdeg/%.2fdeg/%dpts lock=%.1fs/%.1fdeg/%.0fu/%.2fdeg/%dpts",
        get_pcvar_num(g_pScoreLimit), get_pcvar_float(g_pDecayInterval),
        get_pcvar_num(g_pBanMinutes), get_pcvar_num(g_pBanIP), get_pcvar_num(g_pImmunity),
        get_pcvar_float(g_pSnapTickAngle), get_pcvar_float(g_pSnapTickError), get_pcvar_num(g_pSnapTickPoints),
        get_pcvar_float(g_pSnapWindowAngle), get_pcvar_float(g_pSnapWindowError), get_pcvar_num(g_pSnapWindowPoints),
        get_pcvar_num(g_pSnapComboBonus),
        get_pcvar_float(g_pTrackTime), get_pcvar_float(g_pTrackTurn), get_pcvar_float(g_pTrackError), get_pcvar_num(g_pTrackPoints),
        get_pcvar_float(g_pLockTime), get_pcvar_float(g_pLockTurn), get_pcvar_float(g_pLockMove), get_pcvar_float(g_pLockError), get_pcvar_num(g_pLockPoints));

    for (new i = 1; i <= g_iMaxClients; i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        new name[32], authid[35];
        get_user_name(i, name, charsmax(name));
        get_user_authid(i, authid, charsmax(authid));

        console_print(id, "  #%d %s <%s> score=%d trackTarget=%d",
            i, name, authid, g_iScore[i], g_iTrackTarget[i]);
    }

    return PLUGIN_HANDLED;
}

public CmdAcCheckVis(id, level, cid)
{
    if (read_argc() < 3)
    {
        console_print(id, "Koristi: csgo_ac_checkvis <host> <target>");
        return PLUGIN_HANDLED;
    }

    new arg[16], host, target;

    read_argv(1, arg, charsmax(arg));
    host = (arg[0] == '#') ? str_to_num(arg[1]) : str_to_num(arg);

    read_argv(2, arg, charsmax(arg));
    target = (arg[0] == '#') ? str_to_num(arg[1]) : str_to_num(arg);

    if (!is_user_connected(host) || !is_user_connected(target))
    {
        console_print(id, "Nevalidan host/target.");
        return PLUGIN_HANDLED;
    }

    new th = get_user_team(host);
    new tt = get_user_team(target);
    new bool:raw = IsPlayerVisibleRaw(host, target);
    new bool:cached = IsVisibleCached(host, target);

    console_print(id, "host=%d team=%d | target=%d team=%d | raw_visible=%d cached_visible=%d",
        host, th, target, tt, raw, cached);

    return PLUGIN_HANDLED;
}
