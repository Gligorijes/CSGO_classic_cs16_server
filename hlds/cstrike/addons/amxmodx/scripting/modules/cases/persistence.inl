// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_cases — Persistence Module
// csgo_case_inventory load/save and async callbacks.

// SQL — load the list of skins owned by the player (async, from csgo_skins written by csgo_core)
public load_owned_skins(id)
{
	id -= TASK_SKINS;

	if (!sqlConnected) {
		set_task(1.0, "load_owned_skins", id + TASK_SKINS);

		return;
	}

	new queryData[256], tempId[2];

	tempId[0] = id;
	tempId[1] = playerSession[id];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT skin FROM `csgo_skins` WHERE name = ^"%s^" AND weapon NOT LIKE '%% ACTIVE';", playerSafeName[id]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT skin FROM `csgo_skins` WHERE steamid = ^"%s^";", playerSteamId[id]);
	}

	SQL_ThreadQuery(sql, "load_owned_skins_handle", queryData, tempId, sizeof(tempId));
}

public load_owned_skins_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	new id = tempId[0];

	// Async callback may arrive after the player disconnected / slot reuse
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || tempId[1] != playerSession[id]) return;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Cases] Owned skins SQL Error: %s (%d)", error, errorNum);

		return;
	}

	while (SQL_MoreResults(query)) {
		static skinName[64];

		SQL_ReadResult(query, SQL_FieldNameToNum(query, "skin"), skinName, charsmax(skinName));

		ArrayPushString(playerSkins[id], skinName);

		SQL_NextRow(query);
	}
}

// SQL — load per-player case/key counts (async, per case type)
public load_inventory(id)
{
	id -= TASK_LOAD;

	if (!sqlConnected) {
		set_task(1.0, "load_inventory", id + TASK_LOAD);

		return;
	}

	new queryData[256], tempId[2];

	tempId[0] = id;
	tempId[1] = playerSession[id];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT case_type, cases, `keys` FROM `csgo_case_inventory` WHERE name = ^"%s^";", playerSafeName[id]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT case_type, cases, `keys` FROM `csgo_case_inventory` WHERE steamid = ^"%s^";", playerSteamId[id]);
	}

	SQL_ThreadQuery(sql, "load_inventory_handle", queryData, tempId, sizeof(tempId));
}

public load_inventory_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	new id = tempId[0];

	// Async callback may arrive after the player disconnected / slot reuse
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || tempId[1] != playerSession[id]) return;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Cases] SQL Error: %s (%d)", error, errorNum);

		return;
	}

	while (SQL_MoreResults(query)) {
		new caseType = SQL_ReadResult(query, SQL_FieldNameToNum(query, "case_type")), cases = SQL_ReadResult(query, SQL_FieldNameToNum(query, "cases")),
			keys = SQL_ReadResult(query, SQL_FieldNameToNum(query, "keys"));

		if (caseType >= 0 && caseType < sizeof caseTypes) {
			playerData[id][PCASE_CASE][caseType] = cases;
			playerData[id][PCASE_KEY][caseType] = keys;
		}

		SQL_NextRow(query);
	}
}

// SQL - persist all case/key counts (one atomic INSERT ... ON DUPLICATE KEY UPDATE per case type)
save_inventory(id)
{
	if (!sqlConnected || !is_user_connected(id)) return;

	new queryData[256];

	for (new i = 0; i < sizeof caseTypes; i++) {
		formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_case_inventory` (`name`, `steamid`, `case_type`, `cases`, `keys`) VALUES (^"%s^", ^"%s^", %i, %i, %i) ON DUPLICATE KEY UPDATE `cases` = %i, `keys` = %i;",
			playerSafeName[id], playerSteamId[id], i, playerData[id][PCASE_CASE][i], playerData[id][PCASE_KEY][i], playerData[id][PCASE_CASE][i], playerData[id][PCASE_KEY][i]);

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	}
}

public ignore_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	if (failState) {
		if (failState == TQUERY_CONNECT_FAILED) log_to_file("csgo-error.log", "[CS:GO Cases] Could not connect to SQL database. [%d] %s", errorNum, error);
		else if (failState == TQUERY_QUERY_FAILED) log_to_file("csgo-error.log", "[CS:GO Cases] Query failed. [%d] %s", errorNum, error);
	}

	return PLUGIN_CONTINUE;
}
