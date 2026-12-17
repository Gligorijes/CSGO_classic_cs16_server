// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// ===========================================================================
// CS:GO Economy + Halftime + Overtime
//   - escalating loss bonus (CS:GO: 1400 / 1900 / 2400 / 2900 / 3400)
//   - CS:GO kill rewards (SMG +300, shotgun +600 delta preko CS 1.6 base)
//   - team bomb plant / defuse bonus
//   - halftime side swap posle 15 rundi (+ reset ekonomije)
//   - overtime (MR3) kad je rezultat neresen posle 30 rundi
// ===========================================================================

#include <amxmodx>
#include <cstrike>

#define PLUGIN  "CS:GO Economy"
#define VERSION "1.0"
#define AUTHOR  "Gligorije (custom)"

#define TASK_INIT       8520
#define TASK_HALFTIME   8521
#define TASK_OVERTIME   8522

new g_pEnabled;
new g_pLossBonus;
new g_pPlantBonus;
new g_pDefuseBonus;
new g_pKillRewards;
new g_pHalftime;
new g_pOvertime;
new g_pRegularRounds;

new g_iLossStreakT;
new g_iLossStreakCT;
new g_iPendingBonusT;
new g_iPendingBonusCT;

new g_iPendingWinner;       // 1 = T, 2 = CT, 0 = none/draw
new g_iRoundsPlayed;
new g_iRegularRounds;
new g_iDecisionRound;
new bool:g_bHalftimeDone;
new bool:g_bOvertimeActive;

new g_iScoreT, g_iScoreCT;
new g_iPrevScoreT, g_iPrevScoreCT;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled        = register_cvar("csgo_economy_enabled", "1");
    g_pLossBonus      = register_cvar("csgo_economy_loss_bonus", "1");
    g_pPlantBonus     = register_cvar("csgo_economy_plant_bonus", "300");
    g_pDefuseBonus    = register_cvar("csgo_economy_defuse_bonus", "300");
    g_pKillRewards    = register_cvar("csgo_economy_kill_rewards", "1");
    g_pHalftime       = register_cvar("csgo_economy_halftime", "1");
    g_pOvertime       = register_cvar("csgo_economy_overtime", "1");
    g_pRegularRounds  = register_cvar("csgo_regular_rounds", "30");

    register_logevent("EvRoundStart", 2, "0=World triggered", "1=Round_Start");
    register_logevent("EvRoundEnd", 2, "0=World triggered", "1=Round_End");
    register_logevent("EvBombPlanted", 3, "2=Planted_The_Bomb");
    register_logevent("EvBombDefused", 3, "2=Bomb_Defused");

    register_event("SendAudio", "EvWinT", "a", "2&%!MRAD_terwin");
    register_event("SendAudio", "EvWinCT", "a", "2=%!MRAD_ctwin");
    register_event("TextMsg", "EvDraw", "a", "2&#Round_Draw");
    register_event("TeamScore", "EvTeamScore", "a");
    register_event("DeathMsg", "EvDeathMsg", "ae", "2>0");

    server_print("[CS:GO Economy] v%s inicijalizovan", VERSION);
}

public plugin_cfg()
{
    g_iLossStreakT = 0;
    g_iLossStreakCT = 0;
    g_iPendingBonusT = 0;
    g_iPendingBonusCT = 0;
    g_iPendingWinner = 0;
    g_iRoundsPlayed = 0;
    g_iRegularRounds = get_pcvar_num(g_pRegularRounds);
    g_iDecisionRound = g_iRegularRounds;
    g_bHalftimeDone = false;
    g_bOvertimeActive = false;
    g_iScoreT = 0;
    g_iScoreCT = 0;
    g_iPrevScoreT = 0;
    g_iPrevScoreCT = 0;

    if (g_iRegularRounds < 2)
        g_iRegularRounds = 30;

    set_cvar_num("csgo_regular_rounds", g_iRegularRounds);
    remove_task(TASK_INIT);
    set_task(6.5, "TaskInitEconomy", TASK_INIT);
}

public TaskInitEconomy()
{
    // cekamo csgo_mode da ucita sacuvani rezim
    if (!get_pcvar_num(g_pEnabled) || get_cvar_num("csgo_mode") != 0)
        return;

    // Overtime: drzimo engine maxrounds iznad odlucujuce runde, a nas plugin
    // odlucuje kada partija stvarno treba da se zavrsi.
    if (get_pcvar_num(g_pOvertime))
        set_cvar_num("mp_maxrounds", g_iRegularRounds + 6);
}

IsClassicRound()
{
    if (!get_pcvar_num(g_pEnabled))
        return false;

    if (get_cvar_num("csgo_mode") != 0)
        return false;

    if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
        return false;

    return true;
}

// ---------- Round outcome ----------
public EvWinT()
{
    g_iPendingWinner = 1;
}

public EvWinCT()
{
    g_iPendingWinner = 2;
}

public EvDraw()
{
    g_iPendingWinner = 0;
}

public EvTeamScore()
{
    new team[8], scoreStr[8];

    read_data(1, team, charsmax(team));
    read_data(2, scoreStr, charsmax(scoreStr));

    new score = str_to_num(scoreStr);

    if (equal(team, "CT"))
        g_iScoreCT = score;
    else if (equal(team, "T"))
        g_iScoreT = score;
}

public EvRoundStart()
{
    if (!IsClassicRound())
        return;

    // Loss bonus se deli na pocetku sledece runde (engine je vec dao base 1400)
    if (get_pcvar_num(g_pLossBonus))
    {
        if (g_iPendingBonusCT > 0)
        {
            GiveTeamBonus(CS_TEAM_CT, g_iPendingBonusCT);
            g_iPendingBonusCT = 0;
        }

        if (g_iPendingBonusT > 0)
        {
            GiveTeamBonus(CS_TEAM_T, g_iPendingBonusT);
            g_iPendingBonusT = 0;
        }
    }
    else
    {
        g_iPendingBonusCT = 0;
        g_iPendingBonusT = 0;
    }
}

public EvRoundEnd()
{
    if (!IsClassicRound())
        return;

    // Fallback ako SendAudio nije stigao: uporedi skorove sa prethodnom rundom
    new winner = g_iPendingWinner;

    if (!winner)
    {
        if (g_iScoreT > g_iPrevScoreT)
            winner = 1;
        else if (g_iScoreCT > g_iPrevScoreCT)
            winner = 2;
    }

    g_iPendingWinner = 0;
    g_iPrevScoreT = g_iScoreT;
    g_iPrevScoreCT = g_iScoreCT;
    g_iRoundsPlayed++;

    if (get_pcvar_num(g_pLossBonus))
    {
        if (winner == 1)
        {
            g_iLossStreakT = 0;
            if (g_iLossStreakCT < 5) g_iLossStreakCT++;
            g_iPendingBonusCT = CalcLossBonusExtra(g_iLossStreakCT);
            g_iPendingBonusT = 0;
        }
        else if (winner == 2)
        {
            g_iLossStreakCT = 0;
            if (g_iLossStreakT < 5) g_iLossStreakT++;
            g_iPendingBonusT = CalcLossBonusExtra(g_iLossStreakT);
            g_iPendingBonusCT = 0;
        }
    }

    // Halftime (posle regularnih/2 rundi)
    new half = g_iRegularRounds / 2;

    if (get_pcvar_num(g_pHalftime) && !g_bHalftimeDone && g_iRoundsPlayed == half)
    {
        g_bHalftimeDone = true;
        AnnounceHalftime();
        set_task(1.0, "TaskHalftime", TASK_HALFTIME);
        return;
    }

    // Overtime / kraj regularnog dela
    if (get_pcvar_num(g_pOvertime))
    {
        if (g_iRoundsPlayed == g_iDecisionRound - 1)
        {
            // unapred podigni limit da engine ne prekine pre nase odluke
            set_cvar_num("mp_maxrounds", g_iDecisionRound + 6);
        }

        if (g_iRoundsPlayed == g_iDecisionRound)
        {
            new diff = g_iScoreT - g_iScoreCT;

            if (diff == 0)
            {
                // Produzetak (MR3)
                g_iDecisionRound += 6;
                set_cvar_num("mp_maxrounds", g_iDecisionRound);

                if (!g_bOvertimeActive)
                {
                    g_bOvertimeActive = true;
                    client_print_color(0, print_chat, "^4[CS:GO]^1 Rezultat je neresen - sledi ^3OVERTIME (MR3)^1! Srecno!");
                    set_task(1.0, "TaskOvertime", TASK_OVERTIME);
                }
                else
                {
                    client_print_color(0, print_chat, "^4[CS:GO]^1 Jos jedan ^3OVERTIME (MR3)^1!");
                    set_task(1.0, "TaskOvertime", TASK_OVERTIME);
                }
                return;
            }

            // Partija je odlucena - spusti limit da engine zavrsi mapu
            set_cvar_num("mp_maxrounds", g_iRoundsPlayed);
        }
    }
}

// CS:GO loss bonus ukupno: 1400, 1900, 2400, 2900, 3400.
// CS 1.6 engine vec daje 1400 na poraz, pa dodajemo samo razliku.
stock CalcLossBonusExtra(streak)
{
    if (streak <= 1)
        return 0;

    new extra = (streak - 1) * 500;

    if (extra > 2000)
        extra = 2000;

    return extra;
}

GiveTeamBonus(CsTeams:team, amount)
{
    if (amount <= 0)
        return;

    new maxMoney = get_cvar_num("mp_maxmoney");
    if (maxMoney <= 0) maxMoney = 16000;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_hltv(i))
            continue;

        if (cs_get_user_team(i) != team)
            continue;

        new money = cs_get_user_money(i) + amount;
        if (money > maxMoney) money = maxMoney;
        cs_set_user_money(i, money, 1);
    }
}

public TaskHalftime()
{
    if (!get_pcvar_num(g_pHalftime))
        return;

    // Reset ekonomije na start money za obe ekipe pre zamene strana
    new startMoney = get_cvar_num("mp_startmoney");
    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_hltv(i))
            continue;

        cs_set_user_money(i, startMoney, 1);
    }

    g_iLossStreakT = 0;
    g_iLossStreakCT = 0;
    g_iPendingBonusT = 0;
    g_iPendingBonusCT = 0;

    client_print_color(0, print_chat, "^4[CS:GO]^1 ^3HALFTIME^1 - timovi menjaju strane! Ekonomija je resetovana.");
    server_cmd("swapteams");
}

AnnounceHalftime()
{
    client_print_color(0, print_chat, "^4[CS:GO]^1 ^3HALFTIME^1 - zamena strana za 1 sekundu...");
}

public TaskOvertime()
{
    // CS:GO overtime start money 10000 (i za T i za CT)
    new startMoney = 10000;
    new maxMoney = get_cvar_num("mp_maxmoney");
    if (maxMoney < startMoney) startMoney = maxMoney;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_hltv(i))
            continue;

        cs_set_user_money(i, startMoney, 1);
    }

    g_iLossStreakT = 0;
    g_iLossStreakCT = 0;
    g_iPendingBonusT = 0;
    g_iPendingBonusCT = 0;
}

// ---------- Kill reward (CS:GO delta preko CS 1.6 osnove) ----------
public EvDeathMsg()
{
    if (!get_pcvar_num(g_pKillRewards) || !IsClassicRound())
        return PLUGIN_CONTINUE;

    new killer = read_data(1);
    new victim = read_data(2);

    if (!killer || killer == victim || !is_user_connected(killer) || is_user_bot(killer))
        return PLUGIN_CONTINUE;

    if (cs_get_user_team(killer) == cs_get_user_team(victim))
        return PLUGIN_CONTINUE;

    new weapon[32];
    read_data(4, weapon, charsmax(weapon));

    new extra = 0;

    if (equal(weapon, "mac10") || equal(weapon, "tmp") || equal(weapon, "mp5navy") || equal(weapon, "ump45") || equal(weapon, "p90"))
        extra = 300; // CS:GO SMG kill reward 600 (CS 1.6 base 300)
    else if (equal(weapon, "m3") || equal(weapon, "xm1014"))
        extra = 600; // CS:GO shotgun kill reward 900 (CS 1.6 base 300)

    if (extra > 0)
    {
        new maxMoney = get_cvar_num("mp_maxmoney");
        if (maxMoney <= 0) maxMoney = 16000;

        new money = cs_get_user_money(killer) + extra;
        if (money > maxMoney) money = maxMoney;
        cs_set_user_money(killer, money, 1);
    }

    return PLUGIN_CONTINUE;
}

// ---------- Bomb team bonus ----------
public EvBombPlanted()
{
    if (!IsClassicRound())
        return;

    new bonus = get_pcvar_num(g_pPlantBonus);
    if (bonus > 0)
        GiveTeamBonus(CS_TEAM_T, bonus);
}

public EvBombDefused()
{
    if (!IsClassicRound())
        return;

    new bonus = get_pcvar_num(g_pDefuseBonus);
    if (bonus > 0)
        GiveTeamBonus(CS_TEAM_CT, bonus);
}
