// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>
#include <sqlx>
#include <csgomod>
#include <csgo_data>

#define PLUGIN	"CS:GO Daily Reward"
#define AUTHOR	"O'Zone"

#define SECONDS_IN_DAY	86400

#define TASK_LOAD	9142
#define TASK_HINT	3751

enum _:playerDaily { DAILY_LAST, DAILY_STREAK };

new const commandDaily[][] = { "say /daily", "say_team /daily", "say /nagrada", "say_team /nagrada", "say /bonus", "say_team /bonus" };

new playerData[MAX_PLAYERS + 1][playerDaily], playerName[MAX_PLAYERS + 1][64], playerSteamId[MAX_PLAYERS + 1][35],
	Handle:sql, bool:sqlConnected, dataLoaded, saveType, dailyEnabled, Float:dailyReward,
	Float:streakBonus, streakCap, Float:weekBonus, hintShown, saveTypePointer;

// Custom (Gl): generacija sesije — async rezultati za napusten slot se odbacuju.
new playerSession[MAX_PLAYERS + 1];

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	saveTypePointer = get_cvar_pointer("csgo_save_type");
	bind_pcvar_num(saveTypePointer ? saveTypePointer : create_cvar("csgo_save_type", "0"), saveType);
	bind_pcvar_num(create_cvar("csgo_daily_enabled", "1"), dailyEnabled);
	bind_pcvar_float(create_cvar("csgo_daily_reward", "1.00"), dailyReward);
	bind_pcvar_float(create_cvar("csgo_daily_streak_bonus", "0.25"), streakBonus);
	bind_pcvar_num(create_cvar("csgo_daily_streak_cap", "7"), streakCap);
	bind_pcvar_float(create_cvar("csgo_daily_week_bonus", "5.00"), weekBonus);

	for (new i = 0; i < sizeof commandDaily; i++) register_clcmd(commandDaily[i], "daily_command");

	RegisterHam(Ham_Spawn, "player", "player_spawn", 1);
}

public plugin_cfg()
	set_task(0.1, "sql_init");

public csgo_reset_data()
{
	for (new i = 1; i <= MAX_PLAYERS; i++) {
		playerData[i][DAILY_LAST] = 0;
		playerData[i][DAILY_STREAK] = 0;

		rem_bit(i, dataLoaded);
		rem_bit(i, hintShown);
	}

	if (sql != Empty_Handle) {
		new queryData[64];

		formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_daily`;");

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	}
}

public client_putinserver(id)
{
	// Custom (Gl): nova generacija sesije.
	playerSession[id]++;

	playerData[id][DAILY_LAST] = 0;
	playerData[id][DAILY_STREAK] = 0;

	rem_bit(id, dataLoaded);
	rem_bit(id, hintShown);

	playerName[id][0] = EOS;
	playerSteamId[id][0] = EOS;

	// Bots and HLTV proxy have no account, no steam id and no money
	if (is_user_bot(id) || is_user_hltv(id)) return PLUGIN_CONTINUE;

	get_user_authid(id, playerSteamId[id], charsmax(playerSteamId[]));
	get_user_name(id, playerName[id], charsmax(playerName[]));

	mysql_escape_string(playerName[id], playerName[id], charsmax(playerName[]));

	set_task(0.1, "load_daily", id + TASK_LOAD);

	return PLUGIN_CONTINUE;
}

public client_disconnected(id)
{
	remove_task(id + TASK_LOAD);
	remove_task(id + TASK_HINT);

	rem_bit(id, dataLoaded);
	rem_bit(id, hintShown);

	playerData[id][DAILY_LAST] = 0;
	playerData[id][DAILY_STREAK] = 0;

	playerName[id][0] = EOS;
	playerSteamId[id][0] = EOS;

	return PLUGIN_CONTINUE;
}

// One time per session hint, shown on the first spawn after the login
public player_spawn(id)
{
	if (!dailyEnabled || is_user_bot(id) || is_user_hltv(id) || get_bit(id, hintShown)) return HAM_IGNORED;

	set_bit(id, hintShown);

	set_task(3.0, "show_daily_hint", id + TASK_HINT);

	return HAM_IGNORED;
}

public show_daily_hint(id)
{
	id -= TASK_HINT;

	// Stale task slot guard, the task can outlive the disconnect
	if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id)) return;

	if (!csgo_check_account(id)) return;

	set_hudmessage(0, 255, 0, -1.0, 0.85, 0, 6.0, 6.0, 0.1, 0.1, -1);
	show_hudmessage(id, "Daily reward is waiting for you!^nType ^"/daily^" in chat to claim it.");
}

public daily_command(id)
{
	if (!dailyEnabled) return PLUGIN_HANDLED;

	if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id)) return PLUGIN_HANDLED;

	if (!csgo_check_account(id)) return PLUGIN_HANDLED;

	if (!get_bit(id, dataLoaded)) {
		client_print_color(id, id, "%s Your daily reward data is still loading, please try again in a moment.", CHAT_PREFIX);

		if (!task_exists(id + TASK_LOAD)) set_task(0.1, "load_daily", id + TASK_LOAD);

		return PLUGIN_HANDLED;
	}

	new now = get_systime(), lastDaily = playerData[id][DAILY_LAST], elapsed = now - lastDaily;

	// Reward can be claimed only once every 24 hours
	if (lastDaily && elapsed < SECONDS_IN_DAY) {
		show_time_left(id, SECONDS_IN_DAY - elapsed);

		return PLUGIN_HANDLED;
	}

	// Custom (Gl): kapija za nagrade PRE bilo kakve promene stanja. Ranije
	// se last_daily/streak upisao i kada nagrada nije mogla da se dodeli,
	// pa je igrac izgubio daily za taj dan.
	if (!csgo_can_reward(id)) {
		client_print_color(id, id, "%s Nagrade su onemogucene u ovom rezimu.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	// Streak is continued only if the previous reward was claimed yesterday (24-48h window)
	if (lastDaily && elapsed < 2 * SECONDS_IN_DAY) playerData[id][DAILY_STREAK]++;
	else playerData[id][DAILY_STREAK] = 1;

	new streak = playerData[id][DAILY_STREAK], week = streak % 7 == 0,
		Float:reward = dailyReward + streakBonus * float(min(streak, streakCap));

	// Custom (Gl): adaptivna ekonomija — nagrada zavisi od broja aktivnih
	// igrača (botovi i HLTV se ne racunaju).
	new players[32], playersCount, Float:adaptive = 1.0;

	get_players(players, playersCount, "ch");

	if (playersCount >= 8) adaptive = 1.5;
	else if (playersCount >= 4) adaptive = 1.0;
	else if (playersCount >= 2) adaptive = 0.75;
	else adaptive = 0.5;

	reward *= adaptive;

	// Bonus is paid for every finished seven day streak
	if (week) reward += weekBonus;

	playerData[id][DAILY_LAST] = now;

	csgo_add_money(id, reward);

	// Custom (Gl): svaki treci dan streak-a donosi jednu kutiju (type 1)
	if (streak % 3 == 0) csgo_give_case(id, 0, 1);

	client_print_color(id, id, "%s You claimed your daily reward of %.2f EUR (x%.2f players). Streak: %d day(s).", CHAT_PREFIX, reward, adaptive, streak);

	if (week) client_print_color(id, id, "%s CONGRATULATIONS! %d day streak! Weekly bonus of %.2f EUR has been added!", CHAT_PREFIX, streak, weekBonus);

	emit_sound(id, CHAN_ITEM, "items/gunpickup2.wav", VOL_NORM, ATTN_NORM, 0, PITCH_NORM);

	set_hudmessage(0, 255, 0, -1.0, 0.35, 0, 6.0, 6.0, 0.1, 0.1, -1);
	show_hudmessage(id, "Daily reward claimed!^n+%.2f EUR | Streak: %d day(s)", reward, streak);

	save_daily(id);

	return PLUGIN_HANDLED;
}

show_time_left(id, secondsLeft)
{
	new hours = secondsLeft / 3600, minutes = (secondsLeft % 3600) / 60, seconds = secondsLeft % 60;

	client_print_color(id, id, "%s Your daily reward is not ready yet. Next reward available in %d h %d min %d s.", CHAT_PREFIX, hours, minutes, seconds);
}

public save_daily(id)
{
	if (!get_bit(id, dataLoaded)) return;

	new queryData[256];

	// Custom (Gl): cd_where iz deljenog include-a (umesto switch duplikata)
	new where[128], setCol[96];

	if (saveType) formatex(setCol, charsmax(setCol), "name = ^"%s^"", playerName[id]);
	else formatex(setCol, charsmax(setCol), "steamid = ^"%s^"", playerSteamId[id]);

	cd_where(where, charsmax(where), playerName[id], playerSteamId[id], saveType);

	formatex(queryData, charsmax(queryData), "UPDATE `csgo_daily` SET last_daily = %d, streak = %d, %s WHERE %s;", playerData[id][DAILY_LAST], playerData[id][DAILY_STREAK], setCol, where);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

public load_daily(id)
{
	id -= TASK_LOAD;

	if (!sqlConnected) {
		set_task(1.0, "load_daily", id + TASK_LOAD);

		return;
	}

	new queryData[192], tempId[2];

	tempId[0] = id;
	tempId[1] = playerSession[id];

	new where[128];

	cd_where(where, charsmax(where), playerName[id], playerSteamId[id], saveType);

	formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_daily` WHERE %s LIMIT 1;", where);

	SQL_ThreadQuery(sql, "load_daily_handle", queryData, tempId, sizeof(tempId));
}

public load_daily_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	new id = tempId[0];

	// Stale task slot guard, async handler can arrive after the disconnect
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || tempId[1] != playerSession[id]) return PLUGIN_CONTINUE;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Daily Reward] SQL Error: %s (%d)", error, errorNum);

		return PLUGIN_CONTINUE;
	}

	if (SQL_MoreResults(query)) {
		playerData[id][DAILY_LAST] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "last_daily"));
		playerData[id][DAILY_STREAK] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "streak"));
	} else {
		new queryData[192];

		// INSERT IGNORE, without it the duplicated primary key query would fail
		formatex(queryData, charsmax(queryData), "INSERT IGNORE INTO `csgo_daily` (name, steamid) VALUES (^"%s^", ^"%s^");", playerName[id], playerSteamId[id]);

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	}

	set_bit(id, dataLoaded);

	return PLUGIN_CONTINUE;
}

public ignore_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	if (failState) {
		if (failState == TQUERY_CONNECT_FAILED) log_to_file("csgo-error.log", "[CS:GO Daily Reward] Could not connect to SQL database. [%d] %s", errorNum, error);
		else if (failState == TQUERY_QUERY_FAILED) log_to_file("csgo-error.log", "[CS:GO Daily Reward] Query failed. [%d] %s", errorNum, error);
	}

	return PLUGIN_CONTINUE;
}

public sql_init()
{
	// Custom (Gl): koristi deljeni csgo_data.inc sloj (cd_sql_init)
	new queryData[512];

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_daily` (`name` VARCHAR(64), `steamid` VARCHAR(35), `last_daily` INT NOT NULL DEFAULT 0, `streak` INT NOT NULL DEFAULT 0, PRIMARY KEY(steamid));");

	if (!cd_sql_init(sql, queryData, "[CS:GO Daily Reward]")) {
		sqlConnected = false;

		set_task(2.0, "sql_init");

		return;
	}

	sqlConnected = true;
}