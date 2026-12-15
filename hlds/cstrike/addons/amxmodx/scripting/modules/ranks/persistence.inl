// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_ranks — Persistence Module
// Load/save rank data, HUD preferences, statistics

public sql_init()
{
	new error[256];

	// Custom (Gl): shared DB layer (csgo_db.amxx) — handles owned by csgo_db.
	sql = csgo_db_sql();

	new Handle:connectHandle = csgo_db_connection();

	if (connectHandle == Empty_Handle) {
		log_to_file("csgo-error.log", "[CS:GO Ranks] Init SQL Error: shared connection unavailable (check [CS:GO DB] in log)");

		sqlConnected = false;

		set_task(2.0, "sql_init");

		return;
	}

	new queryData[1024], bool:hasError;

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_ranks` (`name` VARCHAR(64), `steamid` VARCHAR(35), `kills` INT NOT NULL DEFAULT 0, `rank` INT NOT NULL DEFAULT 0, `time` INT NOT NULL DEFAULT 0, ");
	add(queryData, charsmax(queryData), "`firstvisit` INT NOT NULL DEFAULT 0, `lastvisit` INT NOT NULL DEFAULT 0, `gold` INT NOT NULL DEFAULT 0, `silver` INT NOT NULL DEFAULT 0, `bronze` INT NOT NULL DEFAULT 0, `medals` INT NOT NULL DEFAULT 0, ");
	add(queryData, charsmax(queryData), "`bestkills` INT NOT NULL DEFAULT 0, `bestdeaths` INT NOT NULL DEFAULT 0, `besths` INT NOT NULL DEFAULT 0, `beststats` INT NOT NULL DEFAULT 0, `elorank` double NOT NULL DEFAULT 0, PRIMARY KEY (steamid));");

	// Custom (Gl): prepare+execute+free u svakoj grani (ranije je handle
	// curio i execute se nije proveravao).
	new Handle:query = SQL_PrepareQuery(connectHandle, queryData);

	if (query == Empty_Handle) {
		log_to_file("csgo-error.log", "[CS:GO Ranks] Init SQL Error: could not prepare csgo_ranks query");

		hasError = true;
	} else {
		if (!SQL_Execute(query)) {
			SQL_QueryError(query, error, charsmax(error));

			log_to_file("csgo-error.log", "[CS:GO Ranks] Init SQL Error: %s", error);

			hasError = true;
		}

		SQL_FreeHandle(query);
	}

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_hud` (`name` VARCHAR(64), `steamid` VARCHAR(35), `red` INT NOT NULL DEFAULT 0, `green` INT NOT NULL DEFAULT 0, `blue` INT NOT NULL DEFAULT 0, `x` INT NOT NULL DEFAULT 0, `y` INT NOT NULL DEFAULT 0, PRIMARY KEY (steamid));");

	query = SQL_PrepareQuery(connectHandle, queryData);

	if (query == Empty_Handle) {
		log_to_file("csgo-error.log", "[CS:GO Ranks] Init SQL Error: could not prepare csgo_hud query");

		hasError = true;
	} else {
		if (!SQL_Execute(query)) {
			SQL_QueryError(query, error, charsmax(error));

			log_to_file("csgo-error.log", "[CS:GO Ranks] Init SQL Error: %s", error);

			hasError = true;
		}

		SQL_FreeHandle(query);
	}

	if (!hasError) {
		sqlConnected = true;
	} else {
		sqlConnected = false;

		set_task(2.0, "sql_init");
	}
}

public load_data(id)
{
	if (!sqlConnected) {
		set_task(1.0, "load_data", id);

		return;
	}

	new playerId[2], queryData[128];

	playerId[0] = id;
	playerId[1] = playerSession[id];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_ranks` WHERE name = ^"%s^" LIMIT 1;", playerData[id][SAFE_NAME]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_ranks` WHERE `steamid` = ^"%s^" LIMIT 1;", playerData[id][STEAM_ID]);
	}

	SQL_ThreadQuery(sql, "load_data_handle", queryData, playerId, sizeof(playerId));
}

public load_data_handle(failState, Handle:query, error[], errorNum, playerId[], dataSize)
{
	new id = playerId[0];

	// Custom (Gl): odbaci rezultat za napusten slot / novu sesiju.
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || playerId[1] != playerSession[id]) return;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Ranks] SQL error: %s (%d)", error, errorNum);

		return;
	}

	if (SQL_NumRows(query)) {
		playerData[id][KILLS] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "kills"));
		playerData[id][RANK] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "rank"));
		playerData[id][TIME] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "time"));
		playerData[id][FIRST_VISIT] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "firstvisit"));
		playerData[id][LAST_VISIT] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "lastvisit"));
		playerData[id][BRONZE] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "bronze"));
		playerData[id][SILVER] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "silver"));
		playerData[id][GOLD] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "gold"));
		playerData[id][MEDALS] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "medals"));
		playerData[id][BEST_STATS] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "beststats"));
		playerData[id][BEST_KILLS] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "bestkills"));
		playerData[id][BEST_HS] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "besths"));
		playerData[id][BEST_DEATHS] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "bestdeaths"));

		SQL_ReadResult(query, SQL_FieldNameToNum(query, "elorank"), playerData[id][ELO_RANK]);

		check_rank(id, 1);
	} else {
		new queryData[256], firstVisit = get_systime();

		formatex(queryData, charsmax(queryData), "INSERT IGNORE INTO `csgo_ranks` (`name`, `steamid`, `firstvisit`, `elorank`) VALUES (^"%s^", ^"%s^", '%i', '%i');", playerData[id][SAFE_NAME], playerData[id][STEAM_ID], firstVisit, rankElo[2]);

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	}

	set_bit(id, loaded);

	new playerId[1], queryData[128];

	playerId[0] = id;

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_hud` WHERE name = ^"%s^" LIMIT 1;", playerData[id][SAFE_NAME]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_hud` WHERE `steamid` = ^"%s^" LIMIT 1;", playerData[id][STEAM_ID]);
	}

	SQL_ThreadQuery(sql, "load_hud_handle", queryData, playerId, sizeof(playerId));
}

// Custom (Gl): retry HUD load if SQL failed — without this HUD stays dead until reconnect
public retry_hud(id)
{
	if (!is_user_connected(id)) return;

	new playerId[1], queryData[128];

	playerId[0] = id;

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_hud` WHERE name = ^"%s^" LIMIT 1;", playerData[id][SAFE_NAME]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_hud` WHERE `steamid` = ^"%s^" LIMIT 1;", playerData[id][STEAM_ID]);
	}

	SQL_ThreadQuery(sql, "load_hud_handle", queryData, playerId, sizeof(playerId));
}

public load_hud_handle(failState, Handle:query, error[], errorNum, playerId[], dataSize)
{
	new id = playerId[0];

	// Custom (Gl): async can arrive after disconnect
	if (!is_user_connected(id)) return;

	// Custom (Gl): without retry HUD was dead for entire session if query failed
	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Ranks] SQL error (hud): %s (%d)", error, errorNum);

		remove_task(id + TASK_HUD);
		set_task(1.0, "retry_hud", id);

		return;
	}

	if (SQL_NumRows(query)) {
		playerData[id][PLAYER_HUD_RED] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "red"));
		playerData[id][PLAYER_HUD_GREEN] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "green"));
		playerData[id][PLAYER_HUD_BLUE] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "blue"));
		playerData[id][PLAYER_HUD_POSX] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "x"));
		playerData[id][PLAYER_HUD_POSY] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "y"));
	} else {
		new queryData[256];

		formatex(queryData, charsmax(queryData), "INSERT IGNORE INTO `csgo_hud` (`name`, `steamid`, `red`, `green`, `blue`, `x`, `y`) VALUES (^"%s^", ^"%s^", '%i', '%i', '%i', '%i', '%i');",
			playerData[id][SAFE_NAME], playerData[id][STEAM_ID], playerData[id][PLAYER_HUD_RED], playerData[id][PLAYER_HUD_GREEN], playerData[id][PLAYER_HUD_BLUE], playerData[id][PLAYER_HUD_POSX], playerData[id][PLAYER_HUD_POSY]);

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	}

	if (!task_exists(id + TASK_HUD)) set_task(hudRefresh < 0.1 ? 0.1 : (hudRefresh > 1.0 ? 1.0 : hudRefresh), "display_hud", id + TASK_HUD, .flags = "b");

	set_bit(id, hudLoaded);
}

stock save_data(id, end = 0)
{
	if (!get_bit(id, loaded)) return;

	new queryData[512], queryDataStats[128], queryDataMedals[128], playerId[1], time = playerData[id][TIME] + get_user_time(id);

	playerId[0] = id;

	playerData[id][CURRENT_STATS] = playerData[id][CURRENT_KILLS] * 2 + playerData[id][CURRENT_HS] - playerData[id][CURRENT_DEATHS] * 2;

	if (playerData[id][CURRENT_STATS] > playerData[id][BEST_STATS]) {
		formatex(queryDataStats, charsmax(queryDataStats), ", `bestkills` = %d, `besths` = %d, `bestdeaths` = %d, `beststats` = %d",
			playerData[id][CURRENT_KILLS], playerData[id][CURRENT_HS], playerData[id][CURRENT_DEATHS], playerData[id][CURRENT_STATS]);
	}

	new medals = playerData[id][GOLD] * 3 + playerData[id][SILVER] * 2 + playerData[id][BRONZE];

	if (medals > playerData[id][MEDALS]) {
		formatex(queryDataMedals, charsmax(queryDataMedals), ", `gold` = %d, `silver` = %d, `bronze` = %d, `medals` = %d",
			playerData[id][GOLD], playerData[id][SILVER], playerData[id][BRONZE], medals);
	}

	switch (saveType) {
		case SAVE_NAME: {
			formatex(queryData, charsmax(queryData), "UPDATE `csgo_ranks` SET `steamid` = ^"%s^", `kills` = %i, `rank` = %i, `elorank` = %f, `time` = %i, `lastvisit` = %i%s%s WHERE name = ^"%s^" AND `time` <= %i",
				playerData[id][STEAM_ID], playerData[id][KILLS], playerData[id][RANK], playerData[id][ELO_RANK], time, get_systime(), queryDataStats, queryDataMedals, playerData[id][SAFE_NAME], time);
		}
		case SAVE_STEAM_ID: {
			formatex(queryData, charsmax(queryData), "UPDATE `csgo_ranks` SET `name` = ^"%s^", `kills` = %i, `rank` = %i, `elorank` = %f, `time` = %i, `lastvisit` = %i%s%s WHERE steamid = ^"%s^" AND `time` <= %i",
				playerData[id][SAFE_NAME], playerData[id][KILLS], playerData[id][RANK], playerData[id][ELO_RANK], time, get_systime(), queryDataStats, queryDataMedals, playerData[id][STEAM_ID], time);
		}
	}

	switch(end) {
		case 0, 1: SQL_ThreadQuery(sql, "ignore_handle", queryData, playerId, sizeof(playerId));
		case 2: {
			static error[128], errorNum, Handle:query;

			// Custom (Gl): ne otvaraj novu konekciju po igracu. Koristi
			// deljenu konekciju iz csgo_db sloja.
			new Handle:sqlConnection = csgo_db_connection();

			if (sqlConnection == Empty_Handle) return;

			query = SQL_PrepareQuery(sqlConnection, queryData);

			if (query == Empty_Handle) {
				log_to_file("csgo-error.log", "Save query nonthreaded failed: could not prepare query");

				return;
			}

			if (!SQL_Execute(query)) {
				errorNum = SQL_QueryError(query, error, charsmax(error));

				log_to_file("csgo-error.log", "Save query nonthreaded failed. [%d] %s", errorNum, error);

				SQL_FreeHandle(query);

				return;
			}

			SQL_FreeHandle(query);
		}
	}

	if (end) rem_bit(id, loaded);
}

public ignore_handle(failState, Handle:query, error[], errorCode, data[], dataSize)
{
	if (failState == TQUERY_CONNECT_FAILED) log_to_file("csgo-error.log", "[CS:GO Ranks] Could not connect to SQL database. [%d] %s", errorCode, error);
	else if (failState == TQUERY_QUERY_FAILED) log_to_file("csgo-error.log", "[CS:GO Ranks] Query failed. [%d] %s", errorCode, error);
}