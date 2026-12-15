// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_core — Trade Module
// Atomic trade commit, ledger and verification.

// Custom (Gl): CSV parser za listu core skin ID-eva iz trade plugina.
// Vraca broj procitanih ID-eva; duplikati su dozvoljeni (jedan clan = 1 kopija).
stock trade_parse_skin_csv(const csv[], ids[], counts[], maxItems)
{
	new len = strlen(csv), start = 0, count = 0, temp[16];

	while (start < len && count < maxItems) {
		new pos = strfind(csv, ",", false, start), n;

		if (pos == -1) {
			copy(temp, charsmax(temp), csv[start]);
			start = len;
		} else {
			n = pos - start;

			if (n > charsmax(temp)) n = charsmax(temp);

			for (new i = 0; i < n; i++) temp[i] = csv[start + i];

			temp[n] = EOS;
			start = pos + 1;
		}

		trim(temp);

		if (!temp[0]) continue;

		new skinId = str_to_num(temp);

		if (skinId < 0) continue;

		new found = -1;

		for (new i = 0; i < count; i++) {
			if (ids[i] == skinId) {
				found = i;
				break;
			}
		}

		if (found == -1) {
			ids[count] = skinId;
			counts[count] = 1;
			count++;
		} else {
			counts[found]++;
		}
	}

	return count;
}

// Custom (Gl): broj kopija skina u in-memory inventaru (bez native poziva).
stock trade_memory_count(id, skinId)
{
	new idx = has_skin(id, skinId, 1);

	if (idx == NONE) return 0;

	static playerSkin[playerSkinsInfo];

	ArrayGetArray(playerSkins[id], idx, playerSkin);

	return playerSkin[SKIN_COUNT];
}

stock bool:trade_db_exec(Handle:conn, const sql[], error[], errorLen, const context[])
{
	new Handle:query = SQL_PrepareQuery(conn, sql);

	if (query == Empty_Handle) {
		formatex(error, errorLen, "%s: could not prepare query", context);

		return false;
	}

	if (!SQL_Execute(query)) {
		new dbError[256];

		SQL_QueryError(query, dbError, charsmax(dbError));

		formatex(error, errorLen, "%s: %s", context, dbError);

		SQL_FreeHandle(query);

		return false;
	}

	SQL_FreeHandle(query);

	return true;
}

// Custom (Gl): atomski trade commit. Sve promene (ledger, novac, inventory)
// idu u JEDNU transakciju na shared synchronous konekciji; na bilo koju
// gresku radi se ROLLBACK i in-memory stanje se ne dira. Tek posle COMMIT-a
// se azurira memorija, tako da nema "pola trade-a".
stock trade_commit_execute(initiator, target, const initSteam[], const targetSteam[], const initName[], const targetName[],
	const initCsv[], const targetCsv[], Float:initEuro, Float:targetEuro, const tradeKey[], error[], errorLen)
{
	if (initiator < 1 || initiator > MAX_PLAYERS || target < 1 || target > MAX_PLAYERS || initiator == target) {
		copy(error, errorLen, "invalid trade participants");

		return false;
	}

	if (!is_user_connected(initiator) || !is_user_connected(target)) {
		copy(error, errorLen, "a player disconnected before commit");

		return false;
	}

	if (!equal(initSteam, playerData[initiator][STEAM_ID]) || !equal(targetSteam, playerData[target][STEAM_ID])) {
		copy(error, errorLen, "player identity changed during trade");

		return false;
	}

	if (!playerData[initiator][DATA_LOADED] || !playerData[target][DATA_LOADED]) {
		copy(error, errorLen, "player data is not loaded yet");

		return false;
	}

	if (initEuro < 0.0 || targetEuro < 0.0 || initEuro > playerData[initiator][MONEY] + 0.001 || targetEuro > playerData[target][MONEY] + 0.001) {
		copy(error, errorLen, "not enough euro");

		return false;
	}

	new initIds[TRADE_COMMIT_MAX], initNeeded[TRADE_COMMIT_MAX], initCount = trade_parse_skin_csv(initCsv, initIds, initNeeded, TRADE_COMMIT_MAX);
	new targetIds[TRADE_COMMIT_MAX], targetNeeded[TRADE_COMMIT_MAX], targetCount = trade_parse_skin_csv(targetCsv, targetIds, targetNeeded, TRADE_COMMIT_MAX);

	if ((initCsv[0] && !initCount) || (targetCsv[0] && !targetCount)) {
		copy(error, errorLen, "invalid skin offer");

		return false;
	}

	// Validacija ID-eva i in-memory kolicina pre bilo kakvog SQL-a.
	for (new i = 0; i < initCount; i++) {
		if (initIds[i] >= ArraySize(skins) || trade_memory_count(initiator, initIds[i]) < initNeeded[i]) {
			copy(error, errorLen, "initiator no longer owns an offered skin");

			return false;
		}
	}

	for (new i = 0; i < targetCount; i++) {
		if (targetIds[i] >= ArraySize(skins) || trade_memory_count(target, targetIds[i]) < targetNeeded[i]) {
			copy(error, errorLen, "target no longer owns an offered skin");

			return false;
		}

		if (!multipleSkins && trade_memory_count(initiator, targetIds[i]) > 0) {
			copy(error, errorLen, "initiator already owns a skin that is being received");

			return false;
		}
	}

	for (new i = 0; i < initCount; i++) {
		if (!multipleSkins && trade_memory_count(target, initIds[i]) > 0) {
			copy(error, errorLen, "target already owns a skin that is being received");

			return false;
		}
	}

	new Handle:conn = csgo_db_connection();

	if (conn == Empty_Handle) {
		copy(error, errorLen, "database is not connected");

		return false;
	}

	new sql[768], safeInitSteam[80], safeTargetSteam[80], safeInitName[140], safeTargetName[140], safeKey[200];

	mysql_escape_string(initSteam, safeInitSteam, charsmax(safeInitSteam));
	mysql_escape_string(targetSteam, safeTargetSteam, charsmax(safeTargetSteam));
	mysql_escape_string(initName, safeInitName, charsmax(safeInitName));
	mysql_escape_string(targetName, safeTargetName, charsmax(safeTargetName));
	mysql_escape_string(tradeKey, safeKey, charsmax(safeKey));

	new items[512];

	formatex(items, charsmax(items), "init=%s;target=%s", initCsv, targetCsv);

	if (!trade_db_exec(conn, "START TRANSACTION;", error, errorLen, "begin trade")) return false;

	// Idempotency: isti trade_key se moze upisati samo jednom. Ako red vec
	// postoji, UNIQUE ce odbiti INSERT i ceo trade se odbija.
	formatex(sql, charsmax(sql), "INSERT INTO `csgo_trade_ledger` (`trade_key`, `init_steam`, `target_steam`, `init_name`, `target_name`, `init_euro`, `target_euro`, `items`) VALUES ('%s', '%s', '%s', '%s', '%s', %.2f, %.2f, '%s');",
		safeKey, safeInitSteam, safeTargetSteam, safeInitName, safeTargetName, initEuro, targetEuro, items);

	if (!trade_db_exec(conn, sql, error, errorLen, "trade ledger insert")) {
		trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

		return false;
	}

	// Zakljucaj oba reda novca i procitaj stvarne vrednosti iz baze.
	formatex(sql, charsmax(sql), "SELECT `steamid`, `money` FROM `csgo_data` WHERE `steamid` IN ('%s', '%s') ORDER BY `steamid` FOR UPDATE;", safeInitSteam, safeTargetSteam);

	new Handle:query = SQL_PrepareQuery(conn, sql);

	if (query == Empty_Handle || !SQL_Execute(query)) {
		new dbError[128] = "money row lock failed";

		if (query != Empty_Handle) {
			SQL_QueryError(query, dbError, charsmax(dbError));
			SQL_FreeHandle(query);
		}

		copy(error, errorLen, dbError);
		trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

		return false;
	}

	new Float:dbInitMoney = -1.0, Float:dbTargetMoney = -1.0;

	while (SQL_MoreResults(query)) {
		new rowSteam[35], Float:rowMoney;

		SQL_ReadResult(query, 0, rowSteam, charsmax(rowSteam));
		SQL_ReadResult(query, 1, rowMoney);

		if (equal(rowSteam, initSteam)) dbInitMoney = rowMoney;
		else if (equal(rowSteam, targetSteam)) dbTargetMoney = rowMoney;

		SQL_NextRow(query);
	}

	SQL_FreeHandle(query);

	if (dbInitMoney < -0.5 || dbTargetMoney < -0.5) {
		copy(error, errorLen, "account row missing");
		trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

		return false;
	}

	if (initEuro > dbInitMoney + 0.001 || targetEuro > dbTargetMoney + 0.001) {
		copy(error, errorLen, "not enough euro in database");
		trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

		return false;
	}

	// Ukloni ponudjene skinove inicijatora.
	new bool:initLast[TRADE_COMMIT_MAX], bool:targetLast[TRADE_COMMIT_MAX];

	for (new i = 0; i < initCount; i++) {
		static skin[skinsInfo];

		ArrayGetArray(skins, initIds[i], skin);

		new safeWeapon[100], safeSkin[160];

		mysql_escape_string(skin[SKIN_WEAPON_SHORT], safeWeapon, charsmax(safeWeapon));
		mysql_escape_string(skin[SKIN_NAME], safeSkin, charsmax(safeSkin));

		formatex(sql, charsmax(sql), "SELECT `count` FROM `csgo_skins` WHERE `steamid` = '%s' AND `weapon` = '%s' AND `skin` = '%s' FOR UPDATE;", safeInitSteam, safeWeapon, safeSkin);

		new rowCount = -1;
		query = SQL_PrepareQuery(conn, sql);

		if (query == Empty_Handle || !SQL_Execute(query)) {
			if (query != Empty_Handle) SQL_FreeHandle(query);

			copy(error, errorLen, "could not lock offered skin");
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}

		if (SQL_MoreResults(query)) rowCount = SQL_ReadResult(query, 0);

		SQL_FreeHandle(query);

		if (rowCount < initNeeded[i]) {
			copy(error, errorLen, "not enough copies of an offered skin");
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}

		initLast[i] = (rowCount <= initNeeded[i]);

		if (rowCount > initNeeded[i]) {
			formatex(sql, charsmax(sql), "UPDATE `csgo_skins` SET `count` = `count` - %d WHERE `steamid` = '%s' AND `weapon` = '%s' AND `skin` = '%s';", initNeeded[i], safeInitSteam, safeWeapon, safeSkin);
		} else {
			formatex(sql, charsmax(sql), "DELETE FROM `csgo_skins` WHERE `steamid` = '%s' AND `weapon` = '%s' AND `skin` = '%s';", safeInitSteam, safeWeapon, safeSkin);
		}

		if (!trade_db_exec(conn, sql, error, errorLen, "remove initiator skin")) {
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}

		if (initLast[i] && playerData[initiator][ACTIVE][get_weapon_id(skin[SKIN_WEAPON_SHORT])] == initIds[i]) {
			formatex(sql, charsmax(sql), "DELETE FROM `csgo_skins` WHERE `steamid` = '%s' AND `weapon` = '%s ACTIVE';", safeInitSteam, safeWeapon);

			if (!trade_db_exec(conn, sql, error, errorLen, "remove initiator active row")) {
				trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

				return false;
			}
		}
	}

	// Dodaj skinove inicijatora targetu.
	for (new i = 0; i < initCount; i++) {
		static addSkin[skinsInfo];

		ArrayGetArray(skins, initIds[i], addSkin);

		new safeWeapon[100], safeSkin[160];

		mysql_escape_string(addSkin[SKIN_WEAPON_SHORT], safeWeapon, charsmax(safeWeapon));
		mysql_escape_string(addSkin[SKIN_NAME], safeSkin, charsmax(safeSkin));

		formatex(sql, charsmax(sql), "SELECT `count` FROM `csgo_skins` WHERE `steamid` = '%s' AND `weapon` = '%s' AND `skin` = '%s' FOR UPDATE;", safeTargetSteam, safeWeapon, safeSkin);

		new rowCount = -1;
		query = SQL_PrepareQuery(conn, sql);

		if (query == Empty_Handle || !SQL_Execute(query)) {
			if (query != Empty_Handle) SQL_FreeHandle(query);

			copy(error, errorLen, "could not lock target skin");
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}

		if (SQL_MoreResults(query)) rowCount = SQL_ReadResult(query, 0);

		SQL_FreeHandle(query);

		if (rowCount >= 1) {
			formatex(sql, charsmax(sql), "UPDATE `csgo_skins` SET `count` = `count` + %d WHERE `steamid` = '%s' AND `weapon` = '%s' AND `skin` = '%s';", initNeeded[i], safeTargetSteam, safeWeapon, safeSkin);
		} else {
			formatex(sql, charsmax(sql), "INSERT INTO `csgo_skins` (`name`, `steamid`, `weapon`, `skin`, `count`) VALUES ('%s', '%s', '%s', '%s', %d);", safeTargetName, safeTargetSteam, safeWeapon, safeSkin, initNeeded[i]);
		}

		if (!trade_db_exec(conn, sql, error, errorLen, "give skin to target")) {
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}
	}

	// Ukloni ponudjene skinove targeta.
	for (new i = 0; i < targetCount; i++) {
		static skin[skinsInfo];

		ArrayGetArray(skins, targetIds[i], skin);

		new safeWeapon[100], safeSkin[160];

		mysql_escape_string(skin[SKIN_WEAPON_SHORT], safeWeapon, charsmax(safeWeapon));
		mysql_escape_string(skin[SKIN_NAME], safeSkin, charsmax(safeSkin));

		formatex(sql, charsmax(sql), "SELECT `count` FROM `csgo_skins` WHERE `steamid` = '%s' AND `weapon` = '%s' AND `skin` = '%s' FOR UPDATE;", safeTargetSteam, safeWeapon, safeSkin);

		new rowCount = -1;
		query = SQL_PrepareQuery(conn, sql);

		if (query == Empty_Handle || !SQL_Execute(query)) {
			if (query != Empty_Handle) SQL_FreeHandle(query);

			copy(error, errorLen, "could not lock offered target skin");
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}

		if (SQL_MoreResults(query)) rowCount = SQL_ReadResult(query, 0);

		SQL_FreeHandle(query);

		if (rowCount < targetNeeded[i]) {
			copy(error, errorLen, "not enough copies of an offered target skin");
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}

		targetLast[i] = (rowCount <= targetNeeded[i]);

		if (rowCount > targetNeeded[i]) {
			formatex(sql, charsmax(sql), "UPDATE `csgo_skins` SET `count` = `count` - %d WHERE `steamid` = '%s' AND `weapon` = '%s' AND `skin` = '%s';", targetNeeded[i], safeTargetSteam, safeWeapon, safeSkin);
		} else {
			formatex(sql, charsmax(sql), "DELETE FROM `csgo_skins` WHERE `steamid` = '%s' AND `weapon` = '%s' AND `skin` = '%s';", safeTargetSteam, safeWeapon, safeSkin);
		}

		if (!trade_db_exec(conn, sql, error, errorLen, "remove target skin")) {
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}

		if (targetLast[i] && playerData[target][ACTIVE][get_weapon_id(skin[SKIN_WEAPON_SHORT])] == targetIds[i]) {
			formatex(sql, charsmax(sql), "DELETE FROM `csgo_skins` WHERE `steamid` = '%s' AND `weapon` = '%s ACTIVE';", safeTargetSteam, safeWeapon);

			if (!trade_db_exec(conn, sql, error, errorLen, "remove target active row")) {
				trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

				return false;
			}
		}
	}

	// Dodaj skinove targeta inicijatoru.
	for (new i = 0; i < targetCount; i++) {
		static addSkin[skinsInfo];

		ArrayGetArray(skins, targetIds[i], addSkin);

		new safeWeapon[100], safeSkin[160];

		mysql_escape_string(addSkin[SKIN_WEAPON_SHORT], safeWeapon, charsmax(safeWeapon));
		mysql_escape_string(addSkin[SKIN_NAME], safeSkin, charsmax(safeSkin));

		formatex(sql, charsmax(sql), "SELECT `count` FROM `csgo_skins` WHERE `steamid` = '%s' AND `weapon` = '%s' AND `skin` = '%s' FOR UPDATE;", safeInitSteam, safeWeapon, safeSkin);

		new rowCount = -1;
		query = SQL_PrepareQuery(conn, sql);

		if (query == Empty_Handle || !SQL_Execute(query)) {
			if (query != Empty_Handle) SQL_FreeHandle(query);

			copy(error, errorLen, "could not lock initiator skin");
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}

		if (SQL_MoreResults(query)) rowCount = SQL_ReadResult(query, 0);

		SQL_FreeHandle(query);

		if (rowCount >= 1) {
			formatex(sql, charsmax(sql), "UPDATE `csgo_skins` SET `count` = `count` + %d WHERE `steamid` = '%s' AND `weapon` = '%s' AND `skin` = '%s';", targetNeeded[i], safeInitSteam, safeWeapon, safeSkin);
		} else {
			formatex(sql, charsmax(sql), "INSERT INTO `csgo_skins` (`name`, `steamid`, `weapon`, `skin`, `count`) VALUES ('%s', '%s', '%s', '%s', %d);", safeInitName, safeInitSteam, safeWeapon, safeSkin, targetNeeded[i]);
		}

		if (!trade_db_exec(conn, sql, error, errorLen, "give skin to initiator")) {
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}
	}

	// Novac: svako placa ono sto je ponudio, druga strana to prima.
	if (initEuro > 0.0) {
		formatex(sql, charsmax(sql), "UPDATE `csgo_data` SET `money` = `money` - %.2f WHERE `steamid` = '%s';", initEuro, safeInitSteam);

		if (!trade_db_exec(conn, sql, error, errorLen, "charge initiator")) {
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}

		formatex(sql, charsmax(sql), "UPDATE `csgo_data` SET `money` = `money` + %.2f WHERE `steamid` = '%s';", initEuro, safeTargetSteam);

		if (!trade_db_exec(conn, sql, error, errorLen, "credit target")) {
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}
	}

	if (targetEuro > 0.0) {
		formatex(sql, charsmax(sql), "UPDATE `csgo_data` SET `money` = `money` - %.2f WHERE `steamid` = '%s';", targetEuro, safeTargetSteam);

		if (!trade_db_exec(conn, sql, error, errorLen, "charge target")) {
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}

		formatex(sql, charsmax(sql), "UPDATE `csgo_data` SET `money` = `money` + %.2f WHERE `steamid` = '%s';", targetEuro, safeInitSteam);

		if (!trade_db_exec(conn, sql, error, errorLen, "credit initiator")) {
			trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

			return false;
		}
	}

	if (!trade_db_exec(conn, "COMMIT;", error, errorLen, "commit trade")) {
		trade_db_exec(conn, "ROLLBACK;", error, errorLen, "rollback");

		return false;
	}

	// Tek posle COMMIT-a: in-memory stanje (bez dodatnih DB upisa).
	for (new i = 0; i < initCount; i++) {
		static skin[skinsInfo];

		ArrayGetArray(skins, initIds[i], skin);

		for (new n = 0; n < initNeeded[i]; n++) change_local_skin(initiator, initIds[i], 0);

		if (initLast[i] && playerData[initiator][ACTIVE][get_weapon_id(skin[SKIN_WEAPON_SHORT])] == initIds[i]) {
			set_skin(initiator, skin[SKIN_WEAPON_SHORT]);
		}
	}

	for (new i = 0; i < targetCount; i++) {
		static skin[skinsInfo];

		ArrayGetArray(skins, targetIds[i], skin);

		for (new n = 0; n < targetNeeded[i]; n++) change_local_skin(target, targetIds[i], 0);

		if (targetLast[i] && playerData[target][ACTIVE][get_weapon_id(skin[SKIN_WEAPON_SHORT])] == targetIds[i]) {
			set_skin(target, skin[SKIN_WEAPON_SHORT]);
		}
	}

	for (new i = 0; i < initCount; i++) {
		for (new n = 0; n < initNeeded[i]; n++) change_local_skin(target, initIds[i], 1);
	}

	for (new i = 0; i < targetCount; i++) {
		for (new n = 0; n < targetNeeded[i]; n++) change_local_skin(initiator, targetIds[i], 1);
	}

	playerData[initiator][MONEY] = floatmax(0.0, playerData[initiator][MONEY] - initEuro + targetEuro);
	playerData[target][MONEY] = floatmax(0.0, playerData[target][MONEY] - targetEuro + initEuro);

	save_data(initiator);
	save_data(target);

	error[0] = EOS;

	return true;
}

public _csgo_trade_commit(plugin, params)
{
	if (params != 13) return 0;

	new initiator = get_param(1), target = get_param(2);
	new initSteam[35], targetSteam[35], initName[64], targetName[64], initCsv[512], targetCsv[512], tradeKey[96];
	new error[192], errorLen = get_param(13);
	new Float:initEuro = get_param_f(9), Float:targetEuro = get_param_f(10);

	param_convert(3);
	get_string(3, initSteam, charsmax(initSteam));
	param_convert(4);
	get_string(4, targetSteam, charsmax(targetSteam));
	param_convert(5);
	get_string(5, initName, charsmax(initName));
	param_convert(6);
	get_string(6, targetName, charsmax(targetName));
	param_convert(7);
	get_string(7, initCsv, charsmax(initCsv));
	param_convert(8);
	get_string(8, targetCsv, charsmax(targetCsv));
	param_convert(11);
	get_string(11, tradeKey, charsmax(tradeKey));

	new result = trade_commit_execute(initiator, target, initSteam, targetSteam, initName, targetName, initCsv, targetCsv, initEuro, targetEuro, tradeKey, error, charsmax(error));

	param_convert(12);
	set_string(12, error, errorLen);

	return result;
}

