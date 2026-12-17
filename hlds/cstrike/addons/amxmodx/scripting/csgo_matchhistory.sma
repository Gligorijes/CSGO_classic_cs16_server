// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// ===========================================================================
// CS:GO Match History / Statistics
//   Belezi samo odigrane/racunate meceve: Klasika, Mix i Retakes.
//   Iskljucuje warmup, nozevu rundu, DM, botove, HLTV i spektatore bez rundi.
//   Tabele: csgo_matches, csgo_match_players (MySQL, shared csgo_db sloj).
// ===========================================================================

#include <amxmodx>
#include <cstrike>
#include <fakemeta>
#include <hamsandwich>
#include <sqlx>
#include <csgo_db>
#include <csgomod>

#define PLUGIN  "CS:GO Match History"
#undef VERSION
#define VERSION "1.0"
#define AUTHOR  "Gligorije (custom)"

#define TASK_SQL_INIT 8610
#define TASK_CAPTURE_ELO 8611
#define MAX_DC 32

new g_pEnabled;

new g_iKills[MAX_PLAYERS + 1];
new g_iDeaths[MAX_PLAYERS + 1];
new g_iDamage[MAX_PLAYERS + 1];
new g_iHS[MAX_PLAYERS + 1];
new g_iRoundsPresent[MAX_PLAYERS + 1];
new g_iLastTeam[MAX_PLAYERS + 1];
new Float:g_fEloBefore[MAX_PLAYERS + 1];
new bool:g_bEloCaptured[MAX_PLAYERS + 1];

// Snapshot igraca koji su odigrali runde pa se diskonektovali pre kraja mape
new g_szDcAuth[MAX_DC][35];
new g_szDcName[MAX_DC][64];
new g_iDcTeam[MAX_DC];
new g_iDcKills[MAX_DC];
new g_iDcDeaths[MAX_DC];
new g_iDcDamage[MAX_DC];
new g_iDcHS[MAX_DC];
new g_iDcRounds[MAX_DC];
new Float:g_fDcEloBefore[MAX_DC];
new Float:g_fDcEloAfter[MAX_DC];
new bool:g_bDcUsed[MAX_DC];

new g_iRoundsCounted;
new g_iMapStart;
new g_iScoreT, g_iScoreCT;
new bool:g_bMatchSaved;
new bool:g_bTablesReady;

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_matchhistory_enabled", "1");

    register_event("TeamScore", "EvTeamScore", "a");
    register_event("DeathMsg", "EvDeathMsg", "ae", "2>0");
    register_event("30", "EvMatchEnd", "be");

    register_logevent("EvRoundStart", 2, "0=World triggered", "1=Round_Start");
    register_logevent("EvRoundEnd", 2, "0=World triggered", "1=Round_End");

    RegisterHam(Ham_TakeDamage, "player", "FwdTakeDamage", 0);

    register_clcmd("say /lastmatch", "CmdLastMatch", 0, "- statistika poslednjeg meca");
    register_clcmd("say_team /lastmatch", "CmdLastMatch");
    register_clcmd("say /matchhistory", "CmdMatchHistory", 0, "- poslednji mecevi");
    register_clcmd("say_team /matchhistory", "CmdMatchHistory");
    register_clcmd("say /mecevi", "CmdMatchHistory");
    register_clcmd("say_team /mecevi", "CmdMatchHistory");

    server_print("[CS:GO Match History] v%s inicijalizovan", VERSION);
}

public plugin_cfg()
{
    g_iRoundsCounted = 0;
    g_iMapStart = get_systime();
    g_iScoreT = 0;
    g_iScoreCT = 0;
    g_bMatchSaved = false;

    for (new i = 1; i <= MAX_PLAYERS; i++)
        ClearPlayerStats(i);

    for (new i = 0; i < MAX_DC; i++)
    {
        g_bDcUsed[i] = false;
        g_szDcAuth[i][0] = EOS;
        g_szDcName[i][0] = EOS;
    }

    remove_task(TASK_SQL_INIT);
    set_task(0.6, "SqlInitTables", TASK_SQL_INIT);
}

public client_putinserver(id)
{
    ClearPlayerStats(id);
}

public client_disconnected(id)
{
    if (!g_bMatchSaved && !is_user_bot(id) && !is_user_hltv(id) && g_iRoundsPresent[id] > 0 && IsCountedNow())
    {
        new auth[35], name[64];
        get_user_authid(id, auth, charsmax(auth));
        get_user_name(id, name, charsmax(name));

        if (auth[0] && !equal(auth, "STEAM_ID_PENDING"))
        {
            for (new i = 0; i < MAX_DC; i++)
            {
                if (g_bDcUsed[i])
                    continue;

                copy(g_szDcAuth[i], charsmax(g_szDcAuth[]), auth);
                copy(g_szDcName[i], charsmax(g_szDcName[]), name);
                g_iDcTeam[i] = g_iLastTeam[id] ? g_iLastTeam[id] : _:cs_get_user_team(id);
                g_iDcKills[i] = g_iKills[id];
                g_iDcDeaths[i] = g_iDeaths[id];
                g_iDcDamage[i] = g_iDamage[id];
                g_iDcHS[i] = g_iHS[id];
                g_iDcRounds[i] = g_iRoundsPresent[id];
                g_fDcEloAfter[i] = csgo_get_elo(id);
                g_fDcEloBefore[i] = g_bEloCaptured[id] ? g_fEloBefore[id] : g_fDcEloAfter[i];
                g_bDcUsed[i] = true;
                break;
            }
        }
    }

    ClearPlayerStats(id);
}

ClearPlayerStats(id)
{
    g_iKills[id] = 0;
    g_iDeaths[id] = 0;
    g_iDamage[id] = 0;
    g_iHS[id] = 0;
    g_iRoundsPresent[id] = 0;
    g_iLastTeam[id] = 0;
    g_fEloBefore[id] = 0.0;
    g_bEloCaptured[id] = false;
}

IsCountedNow()
{
    if (!get_pcvar_num(g_pEnabled))
        return false;

    new mode = get_cvar_num("csgo_mode");

    if (mode != 0 && mode != 2)
        return false;

    if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
        return false;

    return true;
}

stock bool:DbExec(const sql[], const context[], bool:logError = true)
{
    new Handle:conn = csgo_db_connection();

    if (conn == Empty_Handle)
        return false;

    new Handle:q = SQL_PrepareQuery(conn, sql);

    if (q == Empty_Handle)
    {
        if (logError) log_to_file("csgo-error.log", "[MatchHistory] %s: prepare failed", context);
        return false;
    }

    if (!SQL_Execute(q))
    {
        if (logError)
        {
            new err[256];
            SQL_QueryError(q, err, charsmax(err));
            log_to_file("csgo-error.log", "[MatchHistory] %s: %s", context, err);
        }
        SQL_FreeHandle(q);
        return false;
    }

    SQL_FreeHandle(q);
    return true;
}

public SqlInitTables()
{
    new Handle:conn = csgo_db_connection();

    if (conn == Empty_Handle)
    {
        set_task(2.0, "SqlInitTables", TASK_SQL_INIT);
        return;
    }

    g_bTablesReady = DbExec("CREATE TABLE IF NOT EXISTS `csgo_matches` (`id` INT NOT NULL AUTO_INCREMENT, `map` VARCHAR(64) NOT NULL, `mode` TINYINT NOT NULL DEFAULT 0, `score_t` INT NOT NULL DEFAULT 0, `score_ct` INT NOT NULL DEFAULT 0, `rounds` INT NOT NULL DEFAULT 0, `duration` INT NOT NULL DEFAULT 0, `created` INT NOT NULL DEFAULT 0, PRIMARY KEY (`id`), KEY `created_idx` (`created`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;", "csgo_matches create")
        && DbExec("CREATE TABLE IF NOT EXISTS `csgo_match_players` (`id` INT NOT NULL AUTO_INCREMENT, `match_id` INT NOT NULL, `steamid` VARCHAR(35) NOT NULL, `name` VARCHAR(64) NOT NULL, `team` TINYINT NOT NULL DEFAULT 0, `kills` INT NOT NULL DEFAULT 0, `deaths` INT NOT NULL DEFAULT 0, `damage` INT NOT NULL DEFAULT 0, `hs` INT NOT NULL DEFAULT 0, `rounds` INT NOT NULL DEFAULT 0, `mvp` TINYINT NOT NULL DEFAULT 0, `won` TINYINT NOT NULL DEFAULT 0, `elo_before` DOUBLE NOT NULL DEFAULT 0, `elo_after` DOUBLE NOT NULL DEFAULT 0, PRIMARY KEY (`id`), KEY `match_id` (`match_id`), KEY `steamid` (`steamid`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;", "csgo_match_players create");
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
    if (!IsCountedNow())
        return;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        if (!g_bEloCaptured[i])
        {
            g_bEloCaptured[i] = true;
            g_fEloBefore[i] = csgo_get_elo(i);
        }
    }
}

public EvRoundEnd()
{
    if (!IsCountedNow())
        return;

    g_iRoundsCounted++;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (is_user_connected(i) && !is_user_bot(i) && !is_user_hltv(i))
        {
            g_iLastTeam[i] = _:cs_get_user_team(i);
            g_iRoundsPresent[i]++;
        }
    }
}

public EvDeathMsg()
{
    if (!IsCountedNow())
        return PLUGIN_CONTINUE;

    new killer = read_data(1);
    new victim = read_data(2);
    new hs = read_data(3);

    if (victim >= 1 && victim <= MAX_PLAYERS)
        g_iDeaths[victim]++;

    if (killer >= 1 && killer <= MAX_PLAYERS && killer != victim)
    {
        g_iKills[killer]++;

        if (hs)
            g_iHS[killer]++;
    }

    return PLUGIN_CONTINUE;
}

public FwdTakeDamage(victim, inflictor, attacker, Float:damage, damagebits)
{
    if (damage <= 0.0 || !IsCountedNow())
        return HAM_IGNORED;

    if (attacker < 1 || attacker > MAX_PLAYERS || victim < 1 || victim > MAX_PLAYERS || attacker == victim)
        return HAM_IGNORED;

    if (!is_user_connected(attacker) || !is_user_connected(victim))
        return HAM_IGNORED;

    if (cs_get_user_team(attacker) == cs_get_user_team(victim))
        return HAM_IGNORED;

    g_iDamage[attacker] += floatround(damage);

    return HAM_IGNORED;
}

public EvMatchEnd()
{
    SaveMatch();
}

public server_changelevel(map[])
{
    SaveMatch();
    return PLUGIN_CONTINUE;
}

public plugin_end()
{
    SaveMatch();
}

SaveMatch()
{
    if (g_bMatchSaved || !g_bTablesReady || !get_pcvar_num(g_pEnabled))
        return;

    if (!IsCountedNow() && g_iRoundsCounted <= 0)
        return;

    if (g_iRoundsCounted <= 0)
        return;

    new mode = get_cvar_num("csgo_mode");

    if (mode != 0 && mode != 2)
        return;

    // Da li ima bar jedan pravi igrac koji je odigrao/prisustvovao racunatoj rundi?
    // topKey: 1..32 = connected slot, 100+i = diskonektovani snapshot
    new participants = 0;
    new topKey = 0;
    new topKills = -1;
    new topDeaths = 0;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        if (g_iRoundsPresent[i] <= 0)
            continue;

        participants++;

        if (g_iKills[i] > topKills || (g_iKills[i] == topKills && g_iDeaths[i] < topDeaths))
        {
            topKills = g_iKills[i];
            topDeaths = g_iDeaths[i];
            topKey = i;
        }
    }

    for (new i = 0; i < MAX_DC; i++)
    {
        if (!g_bDcUsed[i] || g_iDcRounds[i] <= 0)
            continue;

        participants++;

        if (g_iDcKills[i] > topKills || (g_iDcKills[i] == topKills && g_iDcDeaths[i] < topDeaths))
        {
            topKills = g_iDcKills[i];
            topDeaths = g_iDcDeaths[i];
            topKey = 100 + i;
        }
    }

    if (!participants)
        return;

    new Handle:conn = csgo_db_connection();

    if (conn == Empty_Handle)
        return;

    g_bMatchSaved = true;

    new mapName[64], safeMap[128];
    get_mapname(mapName, charsmax(mapName));
    mysql_escape_string(mapName, safeMap, charsmax(safeMap));

    new duration = get_systime() - g_iMapStart;
    if (duration < 0) duration = 0;

    new query[512];
    formatex(query, charsmax(query), "INSERT INTO `csgo_matches` (`map`, `mode`, `score_t`, `score_ct`, `rounds`, `duration`, `created`) VALUES (^"%s^", '%d', '%d', '%d', '%d', '%d', '%d');",
        safeMap, mode, g_iScoreT, g_iScoreCT, g_iRoundsCounted, duration, get_systime());

    new Handle:q = SQL_PrepareQuery(conn, query);

    if (q == Empty_Handle)
    {
        g_bMatchSaved = false;
        return;
    }

    if (!SQL_Execute(q))
    {
        new err[256];
        SQL_QueryError(q, err, charsmax(err));
        log_to_file("csgo-error.log", "[MatchHistory] match insert failed: %s", err);
        SQL_FreeHandle(q);
        g_bMatchSaved = false;
        return;
    }

    new matchId = SQL_GetInsertId(q);
    SQL_FreeHandle(q);

    if (matchId <= 0)
        return;

    for (new i = 1; i <= get_maxplayers(); i++)
    {
        if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i))
            continue;

        if (g_iRoundsPresent[i] <= 0)
            continue;

        new name[64], safeName[128], auth[35], safeAuth[64];
        get_user_name(i, name, charsmax(name));
        get_user_authid(i, auth, charsmax(auth));
        mysql_escape_string(name, safeName, charsmax(safeName));
        mysql_escape_string(auth, safeAuth, charsmax(safeAuth));

        new team = _:cs_get_user_team(i);
        new won = 0;

        if ((team == 1 && g_iScoreT > g_iScoreCT) || (team == 2 && g_iScoreCT > g_iScoreT))
            won = 1;

        new mvp = (topKey == i) ? 1 : 0;
        new Float:eloAfter = csgo_get_elo(i);
        new Float:eloBefore = g_bEloCaptured[i] ? g_fEloBefore[i] : eloAfter;

        formatex(query, charsmax(query), "INSERT INTO `csgo_match_players` (`match_id`, `steamid`, `name`, `team`, `kills`, `deaths`, `damage`, `hs`, `rounds`, `mvp`, `won`, `elo_before`, `elo_after`) VALUES ('%d', ^"%s^", ^"%s^", '%d', '%d', '%d', '%d', '%d', '%d', '%d', '%d', '%.2f', '%.2f');",
            matchId, safeAuth, safeName, team, g_iKills[i], g_iDeaths[i], g_iDamage[i], g_iHS[i], g_iRoundsPresent[i], mvp, won, eloBefore, eloAfter);

        DbExec(query, "match player insert");
    }

    // Upisi i igrace koji su odigrali runde pa se diskonektovali pre kraja mape
    for (new i = 0; i < MAX_DC; i++)
    {
        if (!g_bDcUsed[i] || g_iDcRounds[i] <= 0)
            continue;

        new safeName[128], safeAuth[64];
        mysql_escape_string(g_szDcName[i], safeName, charsmax(safeName));
        mysql_escape_string(g_szDcAuth[i], safeAuth, charsmax(safeAuth));

        new team = g_iDcTeam[i];
        new won = 0;

        if ((team == 1 && g_iScoreT > g_iScoreCT) || (team == 2 && g_iScoreCT > g_iScoreT))
            won = 1;

        new mvp = (topKey == 100 + i) ? 1 : 0;

        formatex(query, charsmax(query), "INSERT INTO `csgo_match_players` (`match_id`, `steamid`, `name`, `team`, `kills`, `deaths`, `damage`, `hs`, `rounds`, `mvp`, `won`, `elo_before`, `elo_after`) VALUES ('%d', ^"%s^", ^"%s^", '%d', '%d', '%d', '%d', '%d', '%d', '%d', '%d', '%.2f', '%.2f');",
            matchId, safeAuth, safeName, team, g_iDcKills[i], g_iDcDeaths[i], g_iDcDamage[i], g_iDcHS[i], g_iDcRounds[i], mvp, won, g_fDcEloBefore[i], g_fDcEloAfter[i]);

        DbExec(query, "match dc player insert");
    }
}

ModeName(mode, buf[], len)
{
    switch (mode)
    {
        case 1: copy(buf, len, "DM");
        case 2: copy(buf, len, "Retakes");
        default: copy(buf, len, "Klasika/Mix");
    }
}

public CmdLastMatch(id)
{
    new Handle:conn = csgo_db_connection();
    if (conn == Empty_Handle)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Baza trenutno nije dostupna.");
        return PLUGIN_HANDLED;
    }

    new Handle:q = SQL_PrepareQuery(conn, "SELECT id, `map`, mode, score_t, score_ct, rounds, duration, created FROM csgo_matches ORDER BY id DESC LIMIT 1;");

    if (q == Empty_Handle || !SQL_Execute(q) || !SQL_MoreResults(q))
    {
        if (q != Empty_Handle) SQL_FreeHandle(q);
        client_print_color(id, print_chat, "^4[CS:GO]^1 Jos nema zabelezenih meceva.");
        return PLUGIN_HANDLED;
    }

    new map[64], mode, scoreT, scoreCT, rounds, duration, created;
    new matchId = SQL_ReadResult(q, SQL_FieldNameToNum(q, "id"));
    SQL_ReadResult(q, SQL_FieldNameToNum(q, "map"), map, charsmax(map));
    mode = SQL_ReadResult(q, SQL_FieldNameToNum(q, "mode"));
    scoreT = SQL_ReadResult(q, SQL_FieldNameToNum(q, "score_t"));
    scoreCT = SQL_ReadResult(q, SQL_FieldNameToNum(q, "score_ct"));
    rounds = SQL_ReadResult(q, SQL_FieldNameToNum(q, "rounds"));
    duration = SQL_ReadResult(q, SQL_FieldNameToNum(q, "duration"));
    created = SQL_ReadResult(q, SQL_FieldNameToNum(q, "created"));
    SQL_FreeHandle(q);

    new modeStr[32], dateStr[32];
    ModeName(mode, modeStr, charsmax(modeStr));
    format_time(dateStr, charsmax(dateStr), "%d.%m.%Y %H:%M", created);

    client_print_color(id, print_chat, "^4[CS:GO]^1 Poslednji mec ^3#%d^1 | ^3%s^1 | %s | ^3T %d : %d CT^1 | %d rundi | %d min | %s",
        matchId, map, modeStr, scoreT, scoreCT, rounds, duration / 60, dateStr);

    new rowQuery[256];
    formatex(rowQuery, charsmax(rowQuery), "SELECT name, team, kills, deaths, damage, hs, rounds, mvp, won FROM csgo_match_players WHERE match_id = '%d' ORDER BY kills DESC, deaths ASC LIMIT 10;", matchId);

    q = SQL_PrepareQuery(conn, rowQuery);

    if (q == Empty_Handle || !SQL_Execute(q))
    {
        if (q != Empty_Handle) SQL_FreeHandle(q);
        return PLUGIN_HANDLED;
    }

    new pName[64], team, kills, deaths, damage, hs, pRounds, mvp, won;

    while (SQL_MoreResults(q))
    {
        SQL_ReadResult(q, SQL_FieldNameToNum(q, "name"), pName, charsmax(pName));
        team = SQL_ReadResult(q, SQL_FieldNameToNum(q, "team"));
        kills = SQL_ReadResult(q, SQL_FieldNameToNum(q, "kills"));
        deaths = SQL_ReadResult(q, SQL_FieldNameToNum(q, "deaths"));
        damage = SQL_ReadResult(q, SQL_FieldNameToNum(q, "damage"));
        hs = SQL_ReadResult(q, SQL_FieldNameToNum(q, "hs"));
        pRounds = SQL_ReadResult(q, SQL_FieldNameToNum(q, "rounds"));
        mvp = SQL_ReadResult(q, SQL_FieldNameToNum(q, "mvp"));
        won = SQL_ReadResult(q, SQL_FieldNameToNum(q, "won"));

        new adr = pRounds > 0 ? damage / pRounds : 0;
        new hsPct = kills > 0 ? (hs * 100 / kills) : 0;

        client_print_color(id, print_chat, "^4[CS:GO]^1 %s^3[%s]^1 %s%d K / %d D^1 | ADR ^3%d^1 | HS ^3%d%%^1%s%s",
            pName, team == 1 ? "T" : (team == 2 ? "CT" : "SPEC"), won ? "WIN " : "", kills, deaths, adr, hsPct, mvp ? " | ^3MVP" : "", "");

        SQL_NextRow(q);
    }

    SQL_FreeHandle(q);

    return PLUGIN_HANDLED;
}

public CmdMatchHistory(id)
{
    new Handle:conn = csgo_db_connection();
    if (conn == Empty_Handle)
    {
        client_print_color(id, print_chat, "^4[CS:GO]^1 Baza trenutno nije dostupna.");
        return PLUGIN_HANDLED;
    }

    new Handle:q = SQL_PrepareQuery(conn, "SELECT id, `map`, mode, score_t, score_ct, rounds, created FROM csgo_matches ORDER BY id DESC LIMIT 8;");

    if (q == Empty_Handle || !SQL_Execute(q) || !SQL_MoreResults(q))
    {
        if (q != Empty_Handle) SQL_FreeHandle(q);
        client_print_color(id, print_chat, "^4[CS:GO]^1 Jos nema zabelezenih meceva.");
        return PLUGIN_HANDLED;
    }

    client_print_color(id, print_chat, "^4[CS:GO]^1 Poslednjih 8 meceva:");

    new matchId, map[64], mode, scoreT, scoreCT, rounds, created, modeStr[32], dateStr[32];

    while (SQL_MoreResults(q))
    {
        matchId = SQL_ReadResult(q, SQL_FieldNameToNum(q, "id"));
        SQL_ReadResult(q, SQL_FieldNameToNum(q, "map"), map, charsmax(map));
        mode = SQL_ReadResult(q, SQL_FieldNameToNum(q, "mode"));
        scoreT = SQL_ReadResult(q, SQL_FieldNameToNum(q, "score_t"));
        scoreCT = SQL_ReadResult(q, SQL_FieldNameToNum(q, "score_ct"));
        rounds = SQL_ReadResult(q, SQL_FieldNameToNum(q, "rounds"));
        created = SQL_ReadResult(q, SQL_FieldNameToNum(q, "created"));

        ModeName(mode, modeStr, charsmax(modeStr));
        format_time(dateStr, charsmax(dateStr), "%d.%m %H:%M", created);

        client_print_color(id, print_chat, "^4#%d^1 %s | %s | ^3%d:%d^1 (%d r) | %s", matchId, map, modeStr, scoreT, scoreCT, rounds, dateStr);

        SQL_NextRow(q);
    }

    SQL_FreeHandle(q);

    return PLUGIN_HANDLED;
}
