// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_clans — Logic Module
// Members, applications, wars and clan economy helpers.

stock save_member(id, status = 0, change = 0, const userName[] = "", const userSteamId[] = "")
{
	new queryData[256], safeName[64], playerSteamId[35], setWhereClause[128], whereClause[128];

	if (strlen(userName)) mysql_escape_string(userName, safeName, charsmax(safeName));
	else copy(safeName, charsmax(safeName), playerData[id][SAFE_NAME]);

	if (strlen(userSteamId)) copy(playerSteamId, charsmax(playerSteamId), userSteamId);
	else copy(playerSteamId, charsmax(playerSteamId), playerData[id][STEAM_ID]);

	switch (saveType) {
		case SAVE_NAME: {
			formatex(whereClause, charsmax(whereClause), " WHERE name = ^"%s^"", safeName);
			formatex(setWhereClause, charsmax(setWhereClause), ", steamid = ^"%s^" WHERE name = ^"%s^"", playerSteamId, safeName);
		}
		case SAVE_STEAM_ID: {
			new playerSteamId[35];

			if (strlen(userSteamId)) copy(playerSteamId, charsmax(playerSteamId), userSteamId);
			else copy(playerSteamId, charsmax(playerSteamId), playerData[id][STEAM_ID]);

			formatex(whereClause, charsmax(whereClause), " WHERE steamid = ^"%s^"", playerSteamId);
			formatex(setWhereClause, charsmax(setWhereClause), ", name = ^"%s^" WHERE steamid = ^"%s^"", safeName, playerSteamId);
		}
	}

	if (status) {
		if (change) formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans_members` SET clan = '%i', flag = '%i'%s", playerData[id][CLAN], status, setWhereClause);
		else formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans_members` SET flag = '%i'%s", status, setWhereClause);
	} else formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans_members` SET clan = '0', flag = '0', deposit = '0', withdraw = '0'%s", setWhereClause);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);

	if (change) {
		formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_clans_applications`%s", whereClause);

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	}
}

stock declare_war(id, clanId)
{
	new queryData[192], clanName[32];

	formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_clans_wars` (`clan`, `clan2`, `duration`, `reward`) VALUES ('%i', '%i', '%i', '%i')", playerData[id][CLAN], clanId, playerData[id][WAR_FRAGS], playerData[id][WAR_REWARD]);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);

	get_clan_info(playerData[id][CLAN], CLAN_NAME, clanName, charsmax(clanName));

	for (new i = 1; i <= MAX_PLAYERS; i++) {
		if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i) || playerData[i][CLAN] != clanId || get_user_status(i) <= STATUS_MEMBER) continue;

		client_print_color(i, i, "%s %L", CHAT_PREFIX, i, "CSGO_CLANS_WARS_DECLARED", clanName);
	}
}

stock accept_war(id, warId, clanId, duration, Float:money, const enemyClanName[])
{
	new queryData[192], csgoWar[warInfo], clanName[32];

	formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans_wars` SET started = '1' WHERE id = '%i'", warId);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);

	if (!get_clan_id(clanId)) {
		formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans` SET money = money - '%.2f' WHERE id = '%i'", money, clanId);

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	} else set_clan_info(clanId, CLAN_MONEY, _, -money);

	set_clan_info(playerData[id][CLAN], CLAN_MONEY, _, -money);
	get_clan_info(playerData[id][CLAN], CLAN_NAME, clanName, charsmax(clanName));

	csgoWar[WAR_ID] = warId;
	csgoWar[WAR_CLAN] = clanId;
	csgoWar[WAR_CLAN2] = playerData[id][CLAN];
	csgoWar[WAR_DURATION] = duration;
	csgoWar[WAR_REWARD] = floatround(money * 2);

	ArrayPushArray(csgoWars, csgoWar);

	// Custom (Gl): registruj FM_AddToFullPack kada rat pocinje
	if (!g_bWarActive) {
		g_bWarActive = true;
		g_iForwardFullPack = register_forward(FM_AddToFullPack, "add_to_full_pack", 1);
	}

	for (new i = 1; i <= MAX_PLAYERS; i++) {
		if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i) || !playerData[i][CLAN] || (playerData[i][CLAN] != playerData[id][CLAN] && playerData[i][CLAN] != clanId)) continue;

		client_print_color(i, i, "%s %L", CHAT_PREFIX, i, "CSGO_CLANS_WARS_STARTED", playerData[i][CLAN] == playerData[id][CLAN] ? clanName : enemyClanName, csgoWar[WAR_DURATION], csgoWar[WAR_REWARD]);
	}
}

stock remove_war(warId, started = 0)
{
	new queryData[128], error[128], Handle:query, bool:result, errorNum;

	formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_clans_wars` WHERE id = '%i' AND started = '%i'", warId, started);

	query = SQL_PrepareQuery(connection, queryData);

	if (SQL_Execute(query)) {
		if (SQL_AffectedRows(query)) result = true;
	} else {
		errorNum = SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "SQL Query Error. [%d] %s", errorNum, error);
	}

	SQL_FreeHandle(query);

	// Custom (Gl): unregistruj FM_AddToFullPack ako nema vise aktivnih ratova
	if (ArraySize(csgoWars) <= 1) { // <=1 jer ovaj jos nije obrisan iz array-a
		g_bWarActive = false;
		if (g_iForwardFullPack) {
			unregister_forward(FM_AddToFullPack, g_iForwardFullPack, 1);
			g_iForwardFullPack = 0;
		}
	}

	return result;
}

public remove_clan_wars(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Clans] Remove Clan SQL Error: %s (%d)", error, errorNum);

		return;
	}

	new id = tempId[0], queryData[128], clanName[32], clanId[2], Float:reward, enemyClan;

	while (SQL_MoreResults(query)) {
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "name"), clanName, charsmax(clanName));

		clanId[0] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "clan"));
		clanId[1] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "clan2"));

		SQL_ReadResult(query, SQL_FieldNameToNum(query, "reward"), reward);

		enemyClan = id == clanId[0] ? clanId[1] : clanId[0];

		if (get_clan_id(enemyClan)) {
			set_clan_info(enemyClan, CLAN_MONEY, _, reward);

			for (new i = 1; i <= MAX_PLAYERS; i++) {
				if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i) || playerData[i][CLAN] != enemyClan) continue;

				client_print_color(i, i, "%s %L", CHAT_PREFIX, i, "CSGO_CLANS_WARS_DISBANDED", clanName);
			}
		} else {
			formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans` SET money = money + %.2f WHERE id = '%i'", reward, enemyClan);

			SQL_ThreadQuery(sql, "ignore_handle", queryData);
		}

		SQL_NextRow(query);
	}

	formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_clans_wars` WHERE clan = '%i' OR clan2 = '%i'", id, id);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

public save_war(warId)
{
	static queryData[128], csgoWar[warInfo];

	ArrayGetArray(csgoWars, warId, csgoWar);

	formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans_wars` SET progress = '%i', progress2 = '%i' WHERE id = '%i'", csgoWar[WAR_PROGRESS], csgoWar[WAR_PROGRESS2], csgoWar[WAR_ID]);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

stock check_war(killer, victim)
{
	static csgoWar[warInfo], killerClan[32], victimClan[32], killerName[32], victimName[32];

	for (new i = 0; i < ArraySize(csgoWars); i++) {
		ArrayGetArray(csgoWars, i, csgoWar);

		if ((playerData[killer][CLAN] == csgoWar[WAR_CLAN] && playerData[victim][CLAN] == csgoWar[WAR_CLAN2]) || (playerData[killer][CLAN] == csgoWar[WAR_CLAN2] && playerData[victim][CLAN] == csgoWar[WAR_CLAN])) {
			new progress = playerData[killer][CLAN] == csgoWar[WAR_CLAN] ? WAR_PROGRESS : WAR_PROGRESS2;

			csgoWar[progress]++;

			get_clan_info(playerData[victim][CLAN], CLAN_NAME, victimClan, charsmax(victimClan));
			get_user_name(victim, victimName, charsmax(victimName));

			if (csgoWar[progress] == csgoWar[WAR_DURATION]) {
				get_clan_info(playerData[killer][CLAN], CLAN_NAME, killerClan, charsmax(killerClan));
				get_user_name(killer, killerName, charsmax(killerName));

				client_print_color(killer, killer, "%s %L", CHAT_PREFIX, killer, "CSGO_CLANS_WARS_WIN", victimName, victimClan);
				client_print_color(victim, victim, "%s %L", CHAT_PREFIX, victim, "CSGO_CLANS_WARS_LOSS", killerName, killerClan);

				for (new i = 1; i <= MAX_PLAYERS; i++) {
					if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i) || !playerData[i][CLAN] || i == killer || i == victim) continue;

					if (playerData[i][CLAN] == playerData[killer][CLAN]) client_print_color(i, killer, "%L", killer, "CSGO_CLANS_WARS_WIN2", killerName, victimName, victimClan);
					if (playerData[i][CLAN] == playerData[victim][CLAN]) client_print_color(i, victim, "%L", victim, "CSGO_CLANS_WARS_LOSS2", victimName, killerName, killerClan);
				}

				set_clan_info(playerData[killer][CLAN], CLAN_MONEY, _, float(csgoWar[WAR_REWARD]));
				set_clan_info(playerData[killer][CLAN], CLAN_WINS, 1);

				remove_war(csgoWar[WAR_ID], 1);

				ArrayDeleteItem(csgoWars, i);

			} else {
				client_print_color(killer, killer, "%s %L", CHAT_PREFIX, killer, "CSGO_CLANS_WARS_KILL", victimName, victimClan, csgoWar[progress], csgoWar[progress == WAR_PROGRESS ? WAR_PROGRESS2 : WAR_PROGRESS], csgoWar[WAR_DURATION]);

				ArraySetArray(csgoWars, i, csgoWar);

				save_war(i);
			}

			break;
		}
	}
}

stock check_war_enemy(id, enemy)
{
	static csgoWar[warInfo];

	for (new i = 0; i < ArraySize(csgoWars); i++) {
		ArrayGetArray(csgoWars, i, csgoWar);

		if ((playerData[id][CLAN] == csgoWar[WAR_CLAN] && playerData[enemy][CLAN] == csgoWar[WAR_CLAN2]) || (playerData[id][CLAN] == csgoWar[WAR_CLAN2] && playerData[enemy][CLAN] == csgoWar[WAR_CLAN])) return true;
	}

	return false;
}

stock add_payment(id, Float:money, withdraw = false)
{
	new queryData[256], type[16];

	formatex(type, charsmax(type), "%s", withdraw ? "withdraw" : "deposit");

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans_members` SET %s = %s + %.2f, steamid = ^"%s^" WHERE name = ^"%s^"", type, type, money, playerData[id][STEAM_ID], playerData[id][SAFE_NAME]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans_members` SET %s = %s + %.2f, name = ^"%s^" WHERE steamid = ^"%s^"", type, type, money, playerData[id][SAFE_NAME], playerData[id][STEAM_ID]);
	}

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

stock add_application(id, clanId)
{
	new queryData[256];

	formatex(queryData, charsmax(queryData), "INSERT IGNORE INTO `csgo_clans_applications` (`name`, `steamid`, `clan`) VALUES (^"%s^", ^"%s^", '%i');", playerData[id][SAFE_NAME], playerData[id][STEAM_ID], clanId);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);

	for (new i = 1; i <= MAX_PLAYERS; i++) {
		if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i) || playerData[i][CLAN] != clanId || get_user_status(i) <= STATUS_MEMBER) continue;

		client_print_color(i, i, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_SENT", playerData[id][NAME]);
	}
}

stock check_applications(id, clanId)
{
	new queryData[192], error[128], Handle:query, bool:foundApplication, errorNum;

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_clans_applications` WHERE `name` = ^"%s^" AND clan = '%i'", playerData[id][SAFE_NAME], clanId);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_clans_applications` WHERE `steamid` = ^"%s^" AND clan = '%i'", playerData[id][STEAM_ID], clanId);
	}

	query = SQL_PrepareQuery(connection, queryData);

	if (SQL_Execute(query)) {
		if (SQL_NumResults(query)) foundApplication = true;
	} else {
		errorNum = SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "SQL Query Error. [%d] %s", errorNum, error);
	}

	SQL_FreeHandle(query);

	return foundApplication;
}

stock bool:accept_application(id, player, const userName[] = "", const userSteamId[] = "")
{
	if (is_user_connected(player)) {
		new clanName[32];

		get_clan_info(playerData[id][CLAN], CLAN_NAME, clanName, charsmax(clanName));

		set_user_clan(player, playerData[id][CLAN]);

		if (playerData[player][CLAN] != playerData[id][CLAN]) return false;

		client_print_color(player, player, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_ACCEPTED", clanName);
	} else {
		set_clan_info(playerData[id][CLAN], CLAN_MEMBERS, 1);

		save_member(id, STATUS_MEMBER, 1, userName, userSteamId);
	}

	return true;
}

stock remove_application(id, player, const userName[] = "", const userSteamId[] = "")
{
	if (is_user_connected(player)) {
		new clanName[32], playerName[32];

		get_clan_info(playerData[id][CLAN], CLAN_NAME, clanName, charsmax(clanName));
		get_user_name(id, playerName, charsmax(playerName));

		client_print_color(player, player, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_DECLINED", playerName, clanName);
	}

	new queryData[192];

	switch (saveType) {
		case SAVE_NAME: {
			new safeName[64];

			if (strlen(userName)) mysql_escape_string(userName, safeName, charsmax(safeName));
			else copy(safeName, charsmax(safeName), playerData[id][SAFE_NAME]);

			formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_clans_applications` WHERE name = ^"%s^" AND clan = '%i'", safeName, playerData[id][CLAN]);
		}
		case SAVE_STEAM_ID: {
			formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_clans_applications` WHERE steamid = ^"%s^" AND clan = '%i'", userSteamId, playerData[id][CLAN]);
		}
	}

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

stock remove_member_applications(const userSteamId[])
{
	if (!strlen(userSteamId)) return;

	new queryData[192];

	formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_clans_applications` WHERE steamid = ^"%s^"", userSteamId);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

stock check_clan_name(const clanName[])
{
	new queryData[192], error[128], safeClanName[64], Handle:query, bool:foundClan, errorNum;

	mysql_escape_string(clanName, safeClanName, charsmax(safeClanName));

	formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_clans` WHERE `name` = ^"%s^"", safeClanName);

	query = SQL_PrepareQuery(connection, queryData);

	if (SQL_Execute(query)) {
		if (SQL_NumResults(query)) foundClan = true;
	} else {
		errorNum = SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "SQL Query Error. [%d] %s", errorNum, error);
	}

	SQL_FreeHandle(query);

	return foundClan;
}

stock check_user_clan(const userName[] = "", const userSteamId[] = "")
{
	new queryData[192], error[128], Handle:query, bool:foundClan, errorNum;

	switch (saveType) {
		case SAVE_NAME: {
			new safeName[64];

			mysql_escape_string(userName, safeName, charsmax(safeName));

			formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_clans_members` WHERE `name` = ^"%s^" AND clan > 0", safeName);
		}
		case SAVE_STEAM_ID: {
			formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_clans_members` WHERE `steamid` = ^"%s^" AND clan > 0", userSteamId);
		}
	}

	query = SQL_PrepareQuery(connection, queryData);

	if (SQL_Execute(query)) {
		if (SQL_NumResults(query)) foundClan = true;
	} else {
		errorNum = SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "SQL Query Error. [%d] %s", errorNum, error);
	}

	SQL_FreeHandle(query);

	return foundClan;
}

stock bool:create_clan(id, const clanName[])
{
	new csgoClan[clanInfo], queryData[192], error[128], safeClanName[64], Handle:query, errorNum, bool:clanCreated;

	mysql_escape_string(clanName, safeClanName, charsmax(safeClanName));

	formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_clans` (`name`) VALUES (^"%s^")", safeClanName);

	query = SQL_PrepareQuery(connection, queryData);

	if (!SQL_Execute(query)) {
		errorNum = SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "SQL Query Error. [%d] %s", errorNum, error);
	}

	formatex(queryData, charsmax(queryData), "SELECT id FROM `csgo_clans` WHERE name = ^"%s^"", safeClanName);

	query = SQL_PrepareQuery(connection, queryData);

	if (SQL_Execute(query)) {
		if (SQL_NumResults(query)) {
			clanCreated = true;

			playerData[id][CLAN] = SQL_ReadResult(query, 0);

			copy(csgoClan[CLAN_NAME], charsmax(csgoClan[CLAN_NAME]), clanName);
			csgoClan[CLAN_STATUS] = _:TrieCreate();
			csgoClan[CLAN_ID] = playerData[id][CLAN];

			ArrayPushArray(csgoClans, csgoClan);

			set_user_clan(id, playerData[id][CLAN], 1);
			set_user_status(id, STATUS_LEADER);
		}
	} else {
		errorNum = SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "SQL Query Error. [%d] %s", errorNum, error);
	}

	SQL_FreeHandle(query);

	return clanCreated;
}

stock remove_clan(id)
{
	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || is_user_hltv(player) || is_user_bot(player) || player == id) continue;

		if (playerData[player][CLAN] == playerData[id][CLAN]) {
			playerData[player][CLAN] = 0;

			client_print_color(player, player, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_DISBAND_INFO");
		}
	}

	new queryData[192], tempId[1];

	tempId[0] = playerData[id][CLAN];

	formatex(queryData, charsmax(queryData), "SELECT a.*, (SELECT name FROM `csgo_clans` WHERE id = '%i') as name FROM `csgo_clans_wars` a WHERE (clan = '%i' OR clan2 = '%i') AND started = '1'", playerData[id][CLAN], playerData[id][CLAN], playerData[id][CLAN]);
	SQL_ThreadQuery(sql, "remove_clan_wars", queryData, tempId, sizeof(tempId));

	formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_clans` WHERE id = '%i'", playerData[id][CLAN]);
	SQL_ThreadQuery(sql, "ignore_handle", queryData);

	formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_clans_applications` WHERE clan = '%i'", playerData[id][CLAN]);
	SQL_ThreadQuery(sql, "ignore_handle", queryData);

	formatex(queryData, charsmax(queryData), "UPDATE `csgo_clans_members` SET flag = '0', clan = '0', deposit = '0', withdraw = '0' WHERE clan = '%i'", playerData[id][CLAN]);
	SQL_ThreadQuery(sql, "ignore_handle", queryData);

	ArrayDeleteItem(csgoClans, get_clan_id(playerData[id][CLAN]));

	playerData[id][CLAN] = 0;
}

stock check_clan_loaded(clanId)
{
	static csgoClan[clanInfo];

	for (new i = 1; i < ArraySize(csgoClans); i++) {
		ArrayGetArray(csgoClans, i, csgoClan);

		if (clanId == csgoClan[CLAN_ID]) return true;
	}

	return false;
}

stock get_applications_count(clanId)
{
	new queryData[128], error[128], Handle:query, applicationsCount = 0, errorNum;

	formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_clans_applications` WHERE `clan` = '%i'", clanId);

	query = SQL_PrepareQuery(connection, queryData);

	if (SQL_Execute(query)) {
		while (SQL_MoreResults(query)) {
			applicationsCount++;

			SQL_NextRow(query);
		}
	} else {
		errorNum = SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "SQL Query Error. [%d] %s", errorNum, error);
	}

	SQL_FreeHandle(query);

	return applicationsCount;
}

stock get_wars_count(clanId, started = 1, iniciated = 0)
{
	new queryData[128], error[128], Handle:query, warsCount = 0, errorNum;

	if(started) formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_clans_wars` WHERE (clan = '%i' OR clan2 = '%i') AND started = '1'", clanId, clanId);
	else formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_clans_wars` WHERE %s = '%i' AND started = '0'", iniciated ? "clan" : "clan2", clanId);

	query = SQL_PrepareQuery(connection, queryData);

	if (SQL_Execute(query)) {
		while (SQL_MoreResults(query)) {
			warsCount++;

			SQL_NextRow(query);
		}
	} else {
		errorNum = SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "SQL Query Error. [%d] %s", errorNum, error);
	}

	SQL_FreeHandle(query);

	return warsCount;
}

stock Float:get_clan_money(clanId)
{
	if (get_clan_id(clanId)) {
		new csgoClan[clanInfo];

		ArrayGetArray(csgoClans, get_clan_id(clanId), csgoClan);

		return csgoClan[CLAN_MONEY];
	}

	new queryData[128], error[128], Handle:query, Float:money = 0.0, errorNum;

	formatex(queryData, charsmax(queryData), "SELECT money FROM `csgo_clans` WHERE id = '%i'", clanId);

	query = SQL_PrepareQuery(connection, queryData);

	if (SQL_Execute(query)) {
		if (SQL_NumResults(query)) SQL_ReadResult(query, 0, money);
	} else {
		errorNum = SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "SQL Query Error. [%d] %s", errorNum, error);
	}

	SQL_FreeHandle(query);

	return money;
}

stock get_clan_id(clanId)
{
	static csgoClan[clanInfo];

	for (new i = 1; i < ArraySize(csgoClans); i++) {
		ArrayGetArray(csgoClans, i, csgoClan);

		if (clanId == csgoClan[CLAN_ID]) return i;
	}

	return 0;
}

stock get_clan_info(clanId, info, dataReturn[] = "", dataLength = 0)
{
	static csgoClan[clanInfo];

	for (new i = 1; i < ArraySize(csgoClans); i++) {
		ArrayGetArray(csgoClans, i, csgoClan);

		if (csgoClan[CLAN_ID] != clanId) continue;

		if (info == CLAN_NAME) {
			copy(dataReturn, dataLength, csgoClan[info]);

			return 0;
		}

		return csgoClan[info];
	}

	return 0;
}

stock set_clan_info(clanId, info, value = 0, Float:money = 0.0, dataSet[] = "", dataLength = 0)
{
	static csgoClan[clanInfo];

	for (new i = 1; i < ArraySize(csgoClans); i++) {
		ArrayGetArray(csgoClans, i, csgoClan);

		if (csgoClan[CLAN_ID] != clanId) continue;

		if (info == CLAN_NAME) formatex(csgoClan[CLAN_NAME], dataLength, "%s", dataSet);
		else if(info == CLAN_MONEY) csgoClan[CLAN_MONEY] += money;
		else csgoClan[info] += value;

		ArraySetArray(csgoClans, i, csgoClan);

		save_clan(csgoClan[CLAN_ID]);

		break;
	}
}

stock explode(const string[], const character, output[][], const maxParts, const maxLength)
{
	new currentPart = 0, stringLength = strlen(string), currentLength = 0;

	do {
		currentLength += (1 + copyc(output[currentPart++], maxLength, string[currentLength], character));
	} while(currentLength < stringLength && currentPart < maxParts);
}

stock strlen_ex(const string[])
{
	new size;
	for (new i, stringLength = strlen(string); i < stringLength; i++)
	{
		if ((string[i] & 0xE0) == 0xC0)
			i++;

		size++;
	}

	return size;
}

stock filter_clan_name(clanName[], length)
{
	new safeClanName[32], namePosition;

	for (new i = 0; clanName[i] && namePosition < length - 1 && namePosition < charsmax(safeClanName); i++) {
		new character = clanName[i] & 0xFF;

		// Custom (Gl): ASCII kodovi umesto char konstanti (Pawn ne podrzava ^/" u char)
		if (character < 32 || character == 94 || character == 34 || character == 37 || character == 35 || character == 59) continue;

		safeClanName[namePosition++] = clanName[i];
	}

	safeClanName[namePosition] = 0;

	copy(clanName, length, safeClanName);
}
