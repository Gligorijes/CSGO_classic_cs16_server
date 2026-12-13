// csgo_accounts — Persistence Module
// Table setup, account load/save/delete and the csgo_check_account native.

public sql_init()
{
	new error[256];

	// Custom (Gl): zajednicki DB sloj (csgo_db.amxx) — handleovi su vlasnistvo csgo_db.
	sql = csgo_db_sql();

	new Handle:connection = csgo_db_connection();

	if (connection == Empty_Handle) {
		log_to_file("csgo-error.log", "[CS:GO Accounts] Init SQL Error: shared connection unavailable (pogledaj [CS:GO DB] u logu)");

		set_task(2.0, "sql_init");

		return;
	}

	new queryData[256], bool:hasError;

	// Custom (Gl): pass je sada salted SHA-256 format (~103 znaka), ne 32.
	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_accounts` (`name` VARCHAR(64), `steamid` VARCHAR(35), `pass` VARCHAR(192), PRIMARY KEY(steamid));");

	new Handle:query = SQL_PrepareQuery(connection, queryData);

	if (query == Empty_Handle) {
		log_to_file("csgo-error.log", "[CS:GO Accounts] Init SQL Error: could not prepare table query");

		set_task(2.0, "sql_init");

		return;
	}

	if (!SQL_Execute(query)) {
		SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "[CS:GO Accounts] Init SQL Error: %s", error);

		hasError = true;
	}

	SQL_FreeHandle(query);

	// Widen legacy pass column in-place (idempotent).
	query = SQL_PrepareQuery(connection, "ALTER TABLE `csgo_accounts` MODIFY `pass` VARCHAR(192);");

	if (query == Empty_Handle) {
		hasError = true;
	} else {
		if (!SQL_Execute(query)) {
			SQL_QueryError(query, error, charsmax(error));

			log_to_file("csgo-error.log", "[CS:GO Accounts] Init SQL Error (widen pass): %s", error);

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

public load_account(id)
{
	id -= TASK_LOAD;

	if (!sqlConnected) {
		set_task(1.0, "load_account", id + TASK_LOAD);

		return;
	}

	new queryData[128], tempId[2];

	tempId[0] = id;
	tempId[1] = playerSession[id];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_accounts` WHERE name = ^"%s^" LIMIT 1;", playerData[id][SAFE_NAME]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_accounts` WHERE steamid = ^"%s^" LIMIT 1;", playerData[id][STEAM_ID]);
	}

	SQL_ThreadQuery(sql, "load_account_handle", queryData, tempId, sizeof(tempId));
}

public load_account_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	new id = tempId[0];

	// Custom (Gl): odbaci rezultat za napusten slot / novu sesiju.
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || tempId[1] != playerSession[id]) return;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Accounts] SQL Error: %s (%d)", error, errorNum);

		return;
	}

	if (SQL_MoreResults(query)) {
		static storedPass[192];

		SQL_ReadResult(query, SQL_FieldNameToNum(query, "pass"), storedPass, charsmax(storedPass));

		if (storedPass[0]) {
			copy(playerData[id][PASSWORD], charsmax(playerData[][PASSWORD]), storedPass);

			// Custom (Gl): lozinka je OBAVEZNA. Vise nema auto-logina iz
			// setinfo/config.cfg niti Steam bypass-a; igrac mora da je unese.
			if (playerData[id][STATUS] < LOGGED) {
				playerData[id][STATUS] = NOT_LOGGED;
			}
		} else if (playerData[id][STATUS] == NOT_REGISTERED) {
			// Prazan pass = red bez lozinke; tretiraj kao neregistrovan.
		}
	}

	set_bit(id, dataLoaded);
}

public account_query(id, type)
{
	if (!is_user_connected(id)) return;

	new queryData[512], password[384];

	mysql_escape_string(playerData[id][PASSWORD], password, charsmax(password));

	switch (type) {
		case INSERT: formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_accounts` (name, steamid, pass) VALUES (^"%s^", ^"%s^", ^"%s^")", playerData[id][SAFE_NAME], playerData[id][STEAM_ID], password);
		case UPDATE: {
			switch (saveType) {
				case SAVE_NAME: formatex(queryData, charsmax(queryData), "UPDATE `csgo_accounts` SET pass = '%s', steamid = ^"%s^" WHERE name = ^"%s^"", password, playerData[id][STEAM_ID], playerData[id][SAFE_NAME]);
				case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "UPDATE `csgo_accounts` SET pass = '%s', name = ^"%s^" WHERE steamid = ^"%s^"", password, playerData[id][SAFE_NAME], playerData[id][STEAM_ID]);
			}
		}
		case DELETE: {
			switch (saveType) {
				case SAVE_NAME: formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_accounts` WHERE name = ^"%s^"", playerData[id][SAFE_NAME]);
				case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_accounts` WHERE steamid = ^"%s^"", playerData[id][STEAM_ID]);
			}
		}
	}

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

public ignore_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	if (failState) {
		if (failState == TQUERY_CONNECT_FAILED) log_to_file("csgo-error.log", "[CS:GO Accounts] Could not connect to SQL database. [%d] %s", errorNum, error);
		else if (failState == TQUERY_QUERY_FAILED) log_to_file("csgo-error.log", "[CS:GO Accounts] Query failed. [%d] %s", errorNum, error);
	}

	return PLUGIN_CONTINUE;
}

public _csgo_check_account(id)
{
	if (!accountsEnabled) {
		return true;
	}

	if (sql == Empty_Handle) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_DATABASE_ERROR");

		return false;
	}

	if (playerData[id][STATUS] < LOGGED) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_LOGIN_FIRST");

		account_menu(id);

		return false;
	}

	return true;
}
