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

    // DeathMsg: arg1 killer (index), arg2 victim (index), arg3 headshot, arg4 weapon
    register_event("DeathMsg", "EvDeathMsg", "ae", "2>0");

    // TeamScore: rezultat T/CT (nema engine native-a, event je izvor)
    register_event("TeamScore", "EvTeamScore", "a");

    // Damage indikator zrtvi
    RegisterHam(Ham_TakeDamage, "player", "FwdTakeDamage", 0);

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