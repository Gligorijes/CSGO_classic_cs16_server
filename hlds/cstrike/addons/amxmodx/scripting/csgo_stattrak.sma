// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <csgomod>
#include <sqlx>
#include <csgo_db>
#include <csx>

#define PLUGIN	"CS:GO StatTrak"
#define AUTHOR	"O'Zone"

// Custom (Gl): pravi CSW_SHIELDGUN je 99; stari #define 2 je pogodio CSW_GLOCK
// pa "stit" exclusion nije ni radio nista.
#define CSW_SHIELDGUN	99
#define TASK_LOAD	9321

new const excludedWeapons = (1<<CSW_SHIELDGUN) | (1<<CSW_SMOKEGRENADE) | (1<<CSW_FLASHBANG) | (1<<CSW_HEGRENADE) | (1<<CSW_C4);

new playerData[MAX_PLAYERS + 1][CSW_P90 + 1], playerName[MAX_PLAYERS + 1][64], playerSteamId[MAX_PLAYERS + 1][35],
	Handle:sql, bool:sqlConnected, dataLoaded, saveType, statTrakEnabled, playerKills[MAX_PLAYERS + 1];

// Custom (Gl): generacija sesije — async rezultati za napusten slot se odbacuju.
new playerSession[MAX_PLAYERS + 1];

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	bind_pcvar_num(get_cvar_pointer("csgo_save_type"), saveType);
	bind_pcvar_num(create_cvar("csgo_stattrak_enabled", "1"), statTrakEnabled);

	// Custom (Gl): EvRoundEnd je postojao ali nikad nije bio registrovan,
	// pa se amortizovani upis nije desavao na kraju runde.
	register_event("RoundEnd", "EvRoundEnd", "a");
}

public plugin_natives()
{
	register_native("csgo_get_weapon_stattrak", "_csgo_get_weapon_stattrak", 1);
}

public plugin_cfg()
	set_task(0.1, "sql_init");

public client_putinserver(id)
{
	// Custom (Gl): nova generacija sesije.
	playerSession[id]++;

	for (new weapon = 1; weapon <= CSW_P90; weapon++) playerData[id][weapon] = 0;

	rem_bit(id, dataLoaded);

	if (is_user_hltv(id) || is_user_bot(id)) return;

	get_user_authid(id, playerSteamId[id], charsmax(playerSteamId[]));
	get_user_name(id, playerName[id], charsmax(playerName[]));

	mysql_escape_string(playerName[id], playerName[id], charsmax(playerName[]));

	set_task(0.1, "load_data", id + TASK_LOAD);
}

public client_death(killer, victim, weapon, hitPlace, TK)
{
	// Custom (Gl): StatTrak broji SAMO ubistva pravih igraca —
	// botovi i team-killovi se NE broje (glavna zalba na sistem).
	// weapon 0 (svet/nevalidno) se takodje ne broji.
	if (!statTrakEnabled || !is_user_connected(victim) || !is_user_connected(killer) || killer == victim) return;

	if (!csgo_can_reward(killer)) return;

	if (!weapon || is_user_bot(victim) || is_user_bot(killer) || TK || (1<<weapon) & excludedWeapons) return;

	playerData[killer][weapon]++;

	// Amortizovan upis: svaki 5. kill po igracu + round end + disconnect
	if (++playerKills[killer] % 5 == 0)
		save_data(killer);
	else
		set_task(60.0, "TaskFlushSave", killer);
}

public TaskFlushSave(id)
{
	if (is_user_connected(id) && get_bit(id, dataLoaded)) save_data(id);
}

public EvRoundEnd()
{
	for (new i = 1; i <= MAX_PLAYERS; i++)
	{
		if (!is_user_connected(i) || is_user_bot(i) || !get_bit(i, dataLoaded)) continue;

		save_data(i);
	}
}

public client_disconnected(id)
{
	remove_task(id + TASK_LOAD);

	if (is_user_connected(id)) remove_task(id);

	if (get_bit(id, dataLoaded)) save_data(id);
}

public load_data(id)
{
	id -= TASK_LOAD;

	if (!sqlConnected) {
		set_task(1.0, "load_data", id + TASK_LOAD);

		return;
	}

	new queryData[128], tempId[2];

	tempId[0] = id;
	tempId[1] = playerSession[id];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_stattrak` WHERE name = ^"%s^" LIMIT 1;", playerName[id]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_stattrak` WHERE steamid = ^"%s^" LIMIT 1;", playerSteamId[id]);
	}

	SQL_ThreadQuery(sql, "load_data_handle", queryData, tempId, sizeof(tempId));
}

public load_data_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	new id = tempId[0];

	// Custom (Gl): async može stićи posle disconnecta — slot može biti novi igrač
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || tempId[1] != playerSession[id]) return;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO StratTrak] SQL Error: %s (%d)", error, errorNum);

		return;
	}

	if (SQL_MoreResults(query)) {
		new weaponName[32];

		for (new weapon = 1; weapon <= CSW_P90; weapon++) {
			if ((1<<weapon) & excludedWeapons) continue;

			get_weaponname(weapon, weaponName, charsmax(weaponName));

			playerData[id][weapon] = SQL_ReadResult(query, SQL_FieldNameToNum(query, weaponName));
		}
	} else {
		new queryData[192];

		// Custom (Gl): INSERT IGNORE — bez toga duplikat kljuca tišo pada,
		// dataLoaded se setuje i Update onda ne pogođа ništa (nema cuvanja).
		formatex(queryData, charsmax(queryData), "INSERT IGNORE INTO `csgo_stattrak` (name, steamid) VALUES (^"%s^", ^"%s^");", playerName[id], playerSteamId[id]);

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	}

	set_bit(id, dataLoaded);
}

public save_data(id)
{
	if (!get_bit(id, dataLoaded)) return;

	new queryData[2048], queryTemp[128], weaponName[32];

	formatex(queryData, charsmax(queryData), "UPDATE `csgo_stattrak` SET ");

	for (new weapon = 1; weapon <= CSW_P90; weapon++) {
		if ((1<<weapon) & excludedWeapons) continue;

		get_weaponname(weapon, weaponName, charsmax(weaponName));

		formatex(queryTemp, charsmax(queryTemp), "%s = %d, ", weaponName, playerData[id][weapon]);

		add(queryData, charsmax(queryData), queryTemp);
	}

	switch (saveType) {
		case SAVE_NAME: formatex(queryTemp, charsmax(queryTemp), "steamid = ^"%s^" WHERE name = ^"%s^";", playerSteamId[id], playerName[id]);
		case SAVE_STEAM_ID: formatex(queryTemp, charsmax(queryTemp), "name = ^"%s^" WHERE steamid = ^"%s^";",  playerName[id], playerSteamId[id]);
	}

	add(queryData, charsmax(queryData), queryTemp);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

public ignore_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	if (failState) {
		if (failState == TQUERY_CONNECT_FAILED) log_to_file("csgo-error.log", "[CS:GO StatTrak] Could not connect to SQL database. [%d] %s", errorNum, error);
		else if (failState == TQUERY_QUERY_FAILED) log_to_file("csgo-error.log", "[CS:GO StatTrak] Query failed. [%d] %s", errorNum, error);
	}

	return PLUGIN_CONTINUE;
}

public sql_init()
{
	new error[256];

	// Custom (Gl): zajednicki DB sloj (csgo_db.amxx) — handleovi su vlasnistvo csgo_db.
	sql = csgo_db_sql();

	new Handle:connectHandle = csgo_db_connection();

	if (connectHandle == Empty_Handle) {
		log_to_file("csgo-error.log", "[CS:GO StatTrak] Init SQL Error: shared connection unavailable (pogledaj [CS:GO DB] u logu)");

		return;
	}

	new queryData[2048], queryTemp[64], weaponName[32], bool:hasError;

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_stattrak` (`name` VARCHAR(64), `steamid` VARCHAR(35), ");

	for (new weapon = 1; weapon <= CSW_P90; weapon++) {
		if ((1<<weapon) & excludedWeapons) continue;

		get_weaponname(weapon, weaponName, charsmax(weaponName));

		formatex(queryTemp, charsmax(queryTemp), "`%s` INT NOT NULL DEFAULT 0, ", weaponName);

		add(queryData, charsmax(queryData), queryTemp);
	}

	add(queryData, charsmax(queryData), "PRIMARY KEY(steamid));");

	new Handle:query = SQL_PrepareQuery(connectHandle, queryData);

	if (!SQL_Execute(query)) {
		SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "[CS:GO StatTrak] Init SQL Error: %s", error);

		hasError = true;

		return;
	}

	SQL_FreeHandle(query);

	if (!hasError) sqlConnected = true;
}

public _csgo_get_weapon_stattrak(id, weapon)
{
	if (!statTrakEnabled || (1<<weapon) & excludedWeapons || !get_bit(id, dataLoaded)) {
		return -1;
	}

	return playerData[id][weapon];
}
