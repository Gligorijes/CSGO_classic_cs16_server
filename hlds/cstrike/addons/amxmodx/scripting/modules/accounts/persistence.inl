// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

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

	// Custom (Gl): Steam autorizacija ume da kasni, pa upit ne sme da se
	// posalje za slot koji jos nije potpuno usao (callback bi ga odbacio).
	if (!is_user_connected(id)) {
		if (is_user_connecting(id)) set_task(0.25, "load_account", id + TASK_LOAD);

		return;
	}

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

	new bool:hasRow = bool:SQL_MoreResults(query);

	if (hasRow) {
		static storedPass[192];

		SQL_ReadResult(query, SQL_FieldNameToNum(query, "pass"), storedPass, charsmax(storedPass));

		if (storedPass[0]) {
			copy(playerData[id][PASSWORD], charsmax(playerData[][PASSWORD]), storedPass);

			if (playerData[id][STATUS] < LOGGED) {
				playerData[id][STATUS] = NOT_LOGGED;
			}
		}
	}

	// Custom (Gl): Steam auto-login. SteamID je validan identitet, pa
	// autorizovan Steam korisnik ne mora da unosi posebnu CS:GO lozinku.
	// Cvar csgo_accounts_steam_autologin moze ovo da iskljuci (0).
	if (is_steam_autologin_available(id)) {
		playerData[id][STATUS] = LOGGED;
		set_bit(id, autoLogin);
		remove_task(id + TASK_PASSWORD);
		// Otkazi eventualni account_menu task zakazan pre nego sto je
		// async load zavrsio (inace bi se login meni prikazao posle auto-logina).
		remove_task(id);

		// Ako je meni vec bio otvoren dok je Steam autorizacija kasnila,
		// zatvori ga da igrac ne gleda zastareli "niste prijavljeni" ekran.
		menu_cancel(id);

		if (!hasRow) {
			// Napravi red sa praznom lozinkom; nalog je vezan za SteamID.
			account_query(id, INSERT);
		}

		set_bit(id, dataLoaded);
		ExecuteForward(loginForward, forwardResult, id);

		return;
	}

	set_bit(id, dataLoaded);
}

stock bool:is_steam_autologin_available(id)
{
	if (!steamAutoLogin || id < 1 || id > MAX_PLAYERS) return false;

	if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id)) return false;

	// Samo Steam-autorizovani klijenti; LAN/offline klijenti i dalje
	// koriste lozinku. AMXX nema is_user_authorized(), pa authid
	// proveravamo direktno (odbacujemo pending/LAN/offline/unknown).
	new auth[35];

	get_user_authid(id, auth, charsmax(auth));

	if (!auth[0] || equali(auth, "STEAM_ID_PENDING") || equali(auth, "STEAM_ID_LAN")
		|| equali(auth, "STEAM_ID_UNKNOWN") || equali(auth, "VALVE_ID_PENDING")
		|| equali(auth, "VALVE_ID_LAN") || equali(auth, "BOT")) return false;

	return (containi(auth, "STEAM_") == 0);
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
		// Custom (Gl): ne spamuj istu poruku 2x u istom frame-u (meni +
		// komanda). I dalje otvaramo account meni, ali obavestenje ima cooldown.
		new Float:now = get_gametime();

		if (now - g_lastLoginNotice[id] > 2.0) {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_LOGIN_FIRST");

			g_lastLoginNotice[id] = now;
		}

		account_menu(id);

		return false;
	}

	return true;
}
