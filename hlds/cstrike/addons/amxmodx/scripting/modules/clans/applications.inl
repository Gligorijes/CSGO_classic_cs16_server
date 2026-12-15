// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_clans — Applications Module
// Join applications review and accept/deny.

public applications_menu(id)
{
	if (!is_user_connected(id) || !playerData[id][CLAN] || end) return PLUGIN_HANDLED;

	new queryData[256], tempId[2];

	tempId[0] = id;
	tempId[1] = playerSession[id];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT a.name, a.steamid, (SELECT money FROM `csgo_data` WHERE name = a.name) as money, (SELECT rank FROM `csgo_ranks` WHERE name = a.name) as rank FROM `csgo_clans_applications` a WHERE clan = '%i' ORDER BY rank DESC, money DESC", playerData[id][CLAN]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT a.name, a.steamid, (SELECT money FROM `csgo_data` WHERE steamid = a.steamid) as money, (SELECT rank FROM `csgo_ranks` WHERE steamid = a.steamid) as rank FROM `csgo_clans_applications` a WHERE clan = '%i' ORDER BY rank DESC, money DESC", playerData[id][CLAN]);
	}

	SQL_ThreadQuery(sql, "applications_menu_handle", queryData, tempId, sizeof(tempId));

	return PLUGIN_HANDLED;
}

public applications_menu_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Clans] SQL Error: %s (%d)", error, errorNum);

		return PLUGIN_HANDLED;
	}

	new id = tempId[0];

	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || tempId[1] != playerSession[id]) return PLUGIN_HANDLED;

	new itemName[192], itemData[128], userName[32], userSteamId[35], rankName[32], Float:money, rank, usersCount = 0;

	formatex(itemName, charsmax(itemName), "%L", id, "CSGO_CLANS_APPLICATION_TITLE");

	new menu = menu_create(itemName, "applications_confirm_menu");

	while (SQL_MoreResults(query)) {
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "name"), userName, charsmax(userName));
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "steamid"), userSteamId, charsmax(userSteamId));
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "money"), money);

		rank = SQL_ReadResult(query, SQL_FieldNameToNum(query, "rank"));

		csgo_get_rank_name(rank, rankName, charsmax(rankName));

		formatex(itemName, charsmax(itemName), "%L", id, "CSGO_CLANS_APPLICATION_ITEM", userName, rankName, money);
		formatex(itemData, charsmax(itemData), "%s#%s", userName, userSteamId);

		menu_additem(menu, itemName, itemData);

		SQL_NextRow(query);

		usersCount++;
	}

	formatex(itemName, charsmax(itemName), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, itemName);

	formatex(itemName, charsmax(itemName), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, itemName);

	formatex(itemName, charsmax(itemName), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, itemName);

	if (!usersCount) {
		menu_destroy(menu);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_APPLICATION_EMPTY");
	} else menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public applications_confirm_menu(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		leader_menu(id);

		return PLUGIN_HANDLED;
	}

	new menuData[128], itemData[128], userName[32], userSteamId[35], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	strtok2(itemData, userName, charsmax(userName), userSteamId, charsmax(userSteamId), '#');

	menu_destroy(menu);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_APPLICATION_DECIDE", userName);

	new menu = menu_create(menuData, "applications_confirm_handle");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_APPLICATION_ACCEPT_BANK");
	menu_additem(menu, menuData, itemData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_APPLICATION_ACCEPT_PLAYER");
	menu_additem(menu, menuData, itemData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_APPLICATION_DECLINE");
	menu_additem(menu, menuData, itemData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public applications_confirm_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemData[128], userName[32], userSteamId[35], itemAccess, itemCallback, player = 0;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	strtok2(itemData, userName, charsmax(userName), userSteamId, charsmax(userSteamId), '#');

	menu_destroy(menu);

	switch (saveType) {
		case SAVE_NAME: player = get_user_index(userName);
		case SAVE_STEAM_ID: {
			for (new i = 1; i <= MAX_PLAYERS; i++) {
				if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i)) continue;

				if (equal(playerData[i][STEAM_ID], userSteamId)) {
					player = i;

					break;
				}
			}
		}
	}

	if (item == 2) {
		remove_application(id, player, userName, userSteamId);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_APPLICATION_DECLINED", userName);

		return PLUGIN_HANDLED;
	}

	if (check_user_clan(userName, userSteamId)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_APPLICATION_CLAN");

		show_clan_menu(id);

		return PLUGIN_HANDLED;
	}

	if (((get_clan_info(playerData[id][CLAN], CLAN_LEVEL) * membersPerLevel) + membersStart) <= get_clan_info(playerData[id][CLAN], CLAN_MEMBERS)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_APPLICATION_FULL");

		return PLUGIN_HANDLED;
	}

	if (!item) {
		if (get_clan_money(playerData[id][CLAN]) < joinFee) {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_APPLICATION_FEE_BANK", floatround(joinFee));

			return PLUGIN_HANDLED;
		}
	} else {
		if (is_user_connected(player)) {
			if (csgo_get_money(player) < joinFee) {
				client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_APPLICATION_FEE_PLAYER", floatround(joinFee));

				return PLUGIN_HANDLED;
			}
		} else {
			new queryData[128], error[128], Handle:query, Float:money = 0.0, errorNum;

			switch (saveType) {
				case SAVE_NAME: {
					new safeName[64];

					mysql_escape_string(userName, safeName, charsmax(safeName));

					formatex(queryData, charsmax(queryData), "SELECT money FROM `csgo_data` WHERE `name` = ^"%s^"", safeName);
				}
				case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT money FROM `csgo_data` WHERE `steamid` = ^"%s^"", userSteamId);
			}

			query = SQL_PrepareQuery(connection, queryData);

			if (SQL_Execute(query)) {
				if (SQL_MoreResults(query)) SQL_ReadResult(query, SQL_FieldNameToNum(query, "money"), money);
			} else {
				errorNum = SQL_QueryError(query, error, charsmax(error));

				log_to_file("csgo-error.log", "SQL Query Error. [%d] %s", errorNum, error);
			}

			SQL_FreeHandle(query);

			if (money < joinFee) {
				client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_APPLICATION_FEE_PLAYER", floatround(joinFee));

				return PLUGIN_HANDLED;
			}
		}
	}

	if (!accept_application(id, player, userName, userSteamId)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_UNAVAILABLE");

		return PLUGIN_HANDLED;
	}

	if (!item) set_clan_info(playerData[id][CLAN], CLAN_MONEY, _, -joinFee);
	else if (is_user_connected(player)) csgo_add_money(player, -joinFee);
	else {
		new queryData[128], error[128], Handle:query, errorNum;

		switch (saveType) {
			case SAVE_NAME: {
				new safeName[64];

				mysql_escape_string(userName, safeName, charsmax(safeName));

				formatex(queryData, charsmax(queryData), "UPDATE `csgo_data` SET money = money - %.2f WHERE `name` = ^"%s^"", joinFee, safeName);
			}
			case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "UPDATE `csgo_data` SET money = money - %.2f WHERE `steamid` = ^"%s^"", joinFee, userSteamId);
		}

		query = SQL_PrepareQuery(connection, queryData);

		if (!SQL_Execute(query)) {
			errorNum = SQL_QueryError(query, error, charsmax(error));

			log_to_file("csgo-error.log", "SQL Query Error. [%d] %s", errorNum, error);
		}

		SQL_FreeHandle(query);
	}

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_APPLICATION_ACCEPTED", userName);

	return PLUGIN_HANDLED;
}
