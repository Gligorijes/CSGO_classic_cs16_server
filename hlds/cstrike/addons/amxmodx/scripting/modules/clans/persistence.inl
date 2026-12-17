// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_clans — Persistence Module
// SQL init, clan load/save, natives.

public sql_init()
{
	// Custom (Gl): zajednicki DB sloj (csgo_db.amxx) - handleovi su vlasnistvo csgo_db.
	sql = csgo_db_sql();

	connection = csgo_db_connection();

	if (connection == Empty_Handle) {
		static bool:logged;

		if (!logged) {
			log_to_file("csgo-error.log", "[CS:GO Clans] Init SQL Error: shared connection unavailable (pogledaj [CS:GO DB] u logu)");
			logged = true;
		}

		sqlConnected = false;

		set_task(2.0, "sql_init");

		return;
	}

	new queryData[512], bool:hasError;

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_clans` (`id` INT NOT NULL AUTO_INCREMENT, `name` VARCHAR(64) NOT NULL, `members` INT NOT NULL DEFAULT 1, ");
	add(queryData, charsmax(queryData), "`money` DOUBLE(16, 2) NOT NULL DEFAULT 0, `kills` INT NOT NULL DEFAULT 0, `level` INT NOT NULL DEFAULT 0, `wins` INT NOT NULL DEFAULT 0, PRIMARY KEY (`id`));");

	if (!clan_sql_exec(connection, queryData, "[CS:GO Clans] csgo_clans"))
		hasError = true;

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_clans_members` (`name` varchar(64), `steamid` VARCHAR(35), `clan` INT NOT NULL, ");
	add(queryData, charsmax(queryData), "`flag` INT NOT NULL DEFAULT 0, `deposit` DOUBLE(16, 2) NOT NULL DEFAULT 0, `withdraw` DOUBLE(16, 2) NOT NULL DEFAULT 0, PRIMARY KEY (steamid));");

	if (!clan_sql_exec(connection, queryData, "[CS:GO Clans] csgo_clans_members"))
		hasError = true;

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_clans_applications` (`name` VARCHAR(64), `steamid` VARCHAR(35), `clan` INT NOT NULL, PRIMARY KEY (steamid, clan));");

	if (!clan_sql_exec(connection, queryData, "[CS:GO Clans] csgo_clans_applications"))
		hasError = true;

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_clans_wars` (`id` INT NOT NULL AUTO_INCREMENT, `clan` INT NOT NULL DEFAULT 0, `clan2` INT NOT NULL DEFAULT 0, ");
	add(queryData, charsmax(queryData), "`progress` INT NOT NULL DEFAULT 0, `progress2` INT NOT NULL DEFAULT 0, `duration` INT NOT NULL DEFAULT 0, `reward` INT NOT NULL DEFAULT 0, `started` INT NOT NULL DEFAULT 0, PRIMARY KEY (`id`));");

	if (!clan_sql_exec(connection, queryData, "[CS:GO Clans] csgo_clans_wars"))
		hasError = true;

	if (!hasError) {
		sqlConnected = true;
	} else {
		sqlConnected = false;

		set_task(2.0, "sql_init");
	}
}

stock bool:clan_sql_exec(Handle:conn, const sql[], const context[])
{
	new Handle:query = SQL_PrepareQuery(conn, sql);

	if (query == Empty_Handle) {
		log_to_file("csgo-error.log", "%s: could not prepare query", context);

		return false;
	}

	if (!SQL_Execute(query)) {
		new error[256];

		SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "%s: %s", context, error);

		SQL_FreeHandle(query);

		return false;
	}

	SQL_FreeHandle(query);

	return true;
}

stock bool:clan_sql_affected(Handle:conn, const sql[], const context[], &affected)
{
	affected = 0;

	new Handle:query = SQL_PrepareQuery(conn, sql);

	if (query == Empty_Handle) {
		log_to_file("csgo-error.log", "%s: could not prepare query", context);

		return false;
	}

	if (!SQL_Execute(query)) {
		new error[256];

		SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "%s: %s", context, error);

		SQL_FreeHandle(query);

		return false;
	}

	affected = SQL_AffectedRows(query);

	SQL_FreeHandle(query);

	return true;
}

// Custom (Gl): atomski clan bank commit (Phase 6 dug) - jedna MySQL transakcija
// preko csgo_data, csgo_clans i csgo_clans_members. Memorija se azurira tek
// ako COMMIT uspe.
stock bool:clan_bank_commit(id, Float:amount, bool:withdraw)
{
	new Handle:conn = csgo_db_connection();

	if (conn == Empty_Handle) {
		client_print_color(id, id, "%s Banka trenutno nije dostupna (DB).", CHAT_PREFIX);

		return false;
	}

	new query[512], bool:ok = true;
	new affected = 0;

	if (!clan_sql_exec(conn, "START TRANSACTION;", "bank begin")) return false;

	if (!withdraw) {
		// Skini igracu iz csgo_data (samo ako ima dovoljno)
		formatex(query, charsmax(query), "UPDATE `csgo_data` SET `money` = `money` - %.2f WHERE `steamid` = ^"%s^" AND `money` >= %.2f;", amount, playerData[id][STEAM_ID], amount);

		ok = clan_sql_affected(conn, query, "bank deposit player", affected) && affected > 0;

		// Dodaj u clan banku
		if (ok) {
			formatex(query, charsmax(query), "UPDATE `csgo_clans` SET `money` = `money` + %.2f WHERE `id` = '%i';", amount, playerData[id][CLAN]);

			ok = clan_sql_affected(conn, query, "bank deposit clan", affected) && affected > 0;
		}

		// Evidencija uplate clana
		if (ok) {
			formatex(query, charsmax(query), "UPDATE `csgo_clans_members` SET `deposit` = `deposit` + %.2f, `name` = ^"%s^" WHERE `steamid` = ^"%s^";", amount, playerData[id][SAFE_NAME], playerData[id][STEAM_ID]);

			ok = clan_sql_affected(conn, query, "bank deposit member", affected) && affected > 0;
		}
	} else {
		// Skini iz clan banke (samo ako ima dovoljno)
		formatex(query, charsmax(query), "UPDATE `csgo_clans` SET `money` = `money` - %.2f WHERE `id` = '%i' AND `money` >= %.2f;", amount, playerData[id][CLAN], amount);

		ok = clan_sql_affected(conn, query, "bank withdraw clan", affected) && affected > 0;

		// Evidencija podizanja clana
		if (ok) {
			formatex(query, charsmax(query), "UPDATE `csgo_clans_members` SET `withdraw` = `withdraw` + %.2f, `name` = ^"%s^" WHERE `steamid` = ^"%s^";", amount, playerData[id][SAFE_NAME], playerData[id][STEAM_ID]);

			ok = clan_sql_affected(conn, query, "bank withdraw member", affected) && affected > 0;
		}

		// Dodaj igracu u csgo_data
		if (ok) {
			formatex(query, charsmax(query), "UPDATE `csgo_data` SET `money` = `money` + %.2f WHERE `steamid` = ^"%s^";", amount, playerData[id][STEAM_ID]);

			ok = clan_sql_affected(conn, query, "bank withdraw player", affected) && affected > 0;
		}
	}

	if (ok) {
		clan_sql_exec(conn, "COMMIT;", "bank commit");
	} else {
		clan_sql_exec(conn, "ROLLBACK;", "bank rollback");
	}

	return ok;
}

public ignore_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	if (failState) {
		if (failState == TQUERY_CONNECT_FAILED) log_to_file("csgo-error.log", "[CS:GO Clans] Could not connect to SQL database. [%d] %s", errorNum, error);
		else if (failState == TQUERY_QUERY_FAILED) log_to_file("csgo-error.log", "[CS:GO Clans] Query failed. [%d] %s", errorNum, error);
	}

	return PLUGIN_CONTINUE;
}

public save_clan(clanId)
{
	static queryData[256], safeClanName[64], csgoClan[clanInfo];

	ArrayGetArray(csgoClans, get_clan_id(clanId), csgoClan);

	mysql_escape_string(csgoClan[CLAN_NAME], safeClanName, charsmax(safeClanName));

	formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans` SET name = ^"%s^", level = '%i', money = '%.2f', kills = '%i', members = '%i', wins = '%i' WHERE id = '%i'",
		safeClanName, csgoClan[CLAN_LEVEL], csgoClan[CLAN_MONEY], csgoClan[CLAN_KILLS], csgoClan[CLAN_MEMBERS], csgoClan[CLAN_WINS], clanId);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

public load_clan_data(id)
{
	if (!sqlConnected) {
		set_task(1.0, "load_clan_data", id);

		return;
	}

	new queryData[256], tempId[2];

	tempId[0] = id;
	tempId[1] = playerSession[id];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT a.flag, b.* FROM `csgo_clans_members` a JOIN `csgo_clans` b ON a.clan = b.id WHERE a.name = ^"%s^" LIMIT 1;", playerData[id][SAFE_NAME]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT a.flag, a.name as nick, b.* FROM `csgo_clans_members` a JOIN `csgo_clans` b ON a.clan = b.id WHERE a.steamid = ^"%s^" LIMIT 1;", playerData[id][STEAM_ID]);
	}

	SQL_ThreadQuery(sql, "load_clan_data_handle", queryData, tempId, sizeof(tempId));
}

public load_clan_data_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Clans] Data SQL Error: %s (%d)", error, errorNum);

		return;
	}

	new id = tempId[0];

	// Custom (Gl): odbaci rezultat za napusten slot / novu sesiju.
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || tempId[1] != playerSession[id]) return;

	if (SQL_MoreResults(query)) {
		new csgoClan[clanInfo];

		csgoClan[CLAN_ID] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "id"));

		if (!check_clan_loaded(csgoClan[CLAN_ID])) {
			SQL_ReadResult(query, SQL_FieldNameToNum(query, "name"), csgoClan[CLAN_NAME], charsmax(csgoClan[CLAN_NAME]));

			filter_clan_name(csgoClan[CLAN_NAME], charsmax(csgoClan[CLAN_NAME]));

			csgoClan[CLAN_LEVEL] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "level"));
			csgoClan[CLAN_KILLS] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "kills"));
			csgoClan[CLAN_WINS] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "wins"));
			csgoClan[CLAN_MEMBERS] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "members"));

			SQL_ReadResult(query, SQL_FieldNameToNum(query, "money"), csgoClan[CLAN_MONEY]);

			csgoClan[CLAN_STATUS] = _:TrieCreate();

			ArrayPushArray(csgoClans, csgoClan);

			new queryData[128];

			formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_clans_wars` WHERE clan = '%i' AND started = '1'", csgoClan[CLAN_ID]);

			SQL_ThreadQuery(sql, "load_wars_data_handle", queryData);
		}

		playerData[id][CLAN] = csgoClan[CLAN_ID];

		new status = SQL_ReadResult(query, SQL_FieldNameToNum(query, "flag"));

		switch (saveType) {
			case SAVE_NAME: TrieSetCell(Trie:get_clan_info(playerData[id][CLAN], CLAN_STATUS), playerData[id][NAME], status);
			case SAVE_STEAM_ID: {
				TrieSetCell(Trie:get_clan_info(playerData[id][CLAN], CLAN_STATUS), playerData[id][STEAM_ID], status);

				new playerName[32];

				SQL_ReadResult(query, SQL_FieldNameToNum(query, "nick"), playerName, charsmax(playerName));

				if (!equal(playerData[id][NAME], playerName)) {
					new queryData[256];

					formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans_members` SET `name` = ^"%s^" WHERE `steamid` = ^"%s^"", playerData[id][SAFE_NAME], playerData[id][STEAM_ID]);

					SQL_ThreadQuery(sql, "ignore_handle", queryData);

					formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans_applications` SET `name` = ^"%s^" WHERE `steamid` = ^"%s^"", playerData[id][SAFE_NAME], playerData[id][STEAM_ID]);

					SQL_ThreadQuery(sql, "ignore_handle", queryData);
				}
			}
		}
	} else {
		new queryData[256];

		formatex(queryData, charsmax(queryData), "INSERT IGNORE INTO `csgo_clans_members` (`name`, `steamid`) VALUES (^"%s^", ^"%s^")", playerData[id][SAFE_NAME], playerData[id][STEAM_ID]);

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	}

	set_bit(id, loaded);
}

public player_spawn(id)
	if (!get_bit(id, info) && is_user_alive(id)) set_task(0.1, "show_clan_info", id + TASK_INFO);

public show_clan_info(id)
{
	id -= TASK_INFO;

	if (get_bit(id, info)) return;

	if (!get_bit(id, loaded)) {
		set_task(3.0, "show_clan_info", id + TASK_INFO);

		return;
	}

	set_bit(id, info);

	if (get_user_status(id) > STATUS_MEMBER) {
		new applications = get_applications_count(playerData[id][CLAN]), wars = get_wars_count(playerData[id][CLAN], 0);

		if (applications > 0 && wars > 0) client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INFO_APPLICATIONS_WARS", applications, wars);
		else if(applications > 0) client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INFO_APPLICATIONS", applications);
		else if(wars > 0) client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INFO_WARS", wars);
	}
}

public load_wars_data_handle(failState, Handle:query, error[], errorNum)
{
	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Clans] Wars SQL Error: %s (%d)", error, errorNum);

		return;
	}

	new csgoWar[warInfo];

	while (SQL_MoreResults(query)) {
		csgoWar[WAR_ID] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "id"));
		csgoWar[WAR_CLAN] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "clan"));
		csgoWar[WAR_CLAN2] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "clan2"));
		csgoWar[WAR_PROGRESS] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "progress"));
		csgoWar[WAR_PROGRESS2] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "progress2"));
		csgoWar[WAR_DURATION] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "duration"));
		csgoWar[WAR_REWARD] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "reward"));

		ArrayPushArray(csgoWars, csgoWar);

		SQL_NextRow(query);
	}
}

public _csgo_get_user_clan(id)
	return playerData[id][CLAN];

public _csgo_get_clan_name(clanId, dataReturn[], dataLength)
{
	param_convert(2);

	get_clan_info(clanId, CLAN_NAME, dataReturn, dataLength);
}

public _csgo_get_user_clan_name(id, dataReturn[], dataLength)
{
	param_convert(2);

	if (!playerData[id][CLAN]) {
		static clanName[16];

		formatex(clanName, charsmax(clanName), "%L", id, "CSGO_CLANS_NONE");

		copy(dataReturn, dataLength, clanName);

		return;
	}

	get_clan_info(playerData[id][CLAN], CLAN_NAME, dataReturn, dataLength);
}

public _csgo_get_clan_members(clanId)
	return get_clan_info(clanId, CLAN_MEMBERS);

