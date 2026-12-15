// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_clans — Management Module
// Member lists, bank, leader, invite, rename and member options.

public members_online_menu(id)
{
	if (!is_user_connected(id) || !playerData[id][CLAN] || end) return PLUGIN_HANDLED;

	new menuData[64], playersAvailable = 0;

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_MEMBERS_ONLINE");

	new menu = menu_create(menuData, "members_online_menu_handle");

	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || playerData[id][CLAN] != playerData[player][CLAN]) continue;

		playersAvailable++;

		get_user_name(player, menuData, charsmax(menuData));

		switch (get_user_status(player)) {
			case STATUS_MEMBER: format(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_STATUS_MEMBER", menuData);
			case STATUS_DEPUTY: format(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_STATUS_DEPUTY", menuData);
			case STATUS_LEADER: format(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_STATUS_LEADER", menuData);
		}

		menu_additem(menu, menuData);
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	if (!playersAvailable) client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_MEMBERS_NONE");
	else menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public members_online_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || !playerData[id][CLAN] || end) return PLUGIN_HANDLED;

	menu_destroy(menu);

	if (item == MENU_EXIT) show_clan_menu(id);
	else members_online_menu(id);

	return PLUGIN_HANDLED;
}

public bank_menu(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id) || !playerData[id][CLAN] || end) return PLUGIN_HANDLED;

	new menuData[128], callback = menu_makecallback("bank_menu_callback");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_BANK_MENU", get_clan_info(playerData[id][CLAN], CLAN_MONEY));

	new menu = menu_create(menuData, "bank_menu_handle");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_BANK_LIST");
	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_BANK_DEPOSIT");
	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_BANK_WITHDRAW");
	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public bank_menu_callback(id, menu, item)
{
	if (item == 2) return get_user_status(id) > STATUS_MEMBER ? ITEM_ENABLED : ITEM_DISABLED;

	return ITEM_ENABLED;
}

public bank_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	switch (item) {
		case 0: payments_list(id);
		case 1: {
			client_cmd(id, "messagemode ENTER_EURO_AMOUNT_TO_DEPOSIT");

			client_print(id, print_center, "%L", id, "CSGO_CLANS_DEPOSIT_CENTER");

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_DEPOSIT_CHAT");
		} case 2: {
			client_cmd(id, "messagemode ENTER_EURO_AMOUNT_TO_WITHDRAW");

			client_print(id, print_center, "%L", id, "CSGO_CLANS_WITHDRAW_CENTER");

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_WITHDRAW_CHAT");
		}
	}

	return PLUGIN_HANDLED;
}

public leader_menu(id)
{
	if (!is_user_connected(id) || !playerData[id][CLAN] || end) return PLUGIN_HANDLED;

	new csgoClan[clanInfo], menuData[128];

	ArrayGetArray(csgoClans, get_clan_id(playerData[id][CLAN]), csgoClan);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_LEADER_MENU", csgoClan[CLAN_MEMBERS], csgoClan[CLAN_LEVEL] * membersPerLevel + membersStart, csgoClan[CLAN_MONEY]);

	new menu = menu_create(menuData, "leader_menu_handle"), callback = menu_makecallback("leader_menu_callback");

	if (csgoClan[CLAN_LEVEL] != levelMax) formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_LEADER_UPGRADE", csgoClan[CLAN_LEVEL], levelMax, floatround(levelCost + nextLevelCost * csgoClan[CLAN_LEVEL]));
	else formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_LEADER_UPGRADE_MAX", csgoClan[CLAN_LEVEL], levelMax);

	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_LEADER_DISBAND");
	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_LEADER_INVITE");
	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_LEADER_MANAGE");
	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_LEADER_REVIEW");
	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_LEADER_WARS");
	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_LEADER_NAME");
	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_BACK");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public leader_menu_callback(id, menu, item)
{
	switch (item) {
		case 0: if (get_user_status(id) != STATUS_LEADER) return ITEM_DISABLED;
		case 2: if (((get_clan_info(playerData[id][CLAN], CLAN_LEVEL) * membersPerLevel) + membersStart) <= get_clan_info(playerData[id][CLAN], CLAN_MEMBERS)) return ITEM_DISABLED;
		case 4: if (((get_clan_info(playerData[id][CLAN], CLAN_LEVEL) * membersPerLevel) + membersStart) <= get_clan_info(playerData[id][CLAN], CLAN_MEMBERS) || !get_applications_count(playerData[id][CLAN])) return ITEM_DISABLED;
	}

	return ITEM_ENABLED;
}

public leader_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || !playerData[id][CLAN] || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		show_clan_menu(id);

		return PLUGIN_HANDLED;
	}

	switch (item) {
		case 0: {
			new csgoClan[clanInfo];

			ArrayGetArray(csgoClans, get_clan_id(playerData[id][CLAN]), csgoClan);

			if (csgoClan[CLAN_LEVEL] == levelMax) {
				client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_LEADER_MAX_LEVEL");

				leader_menu(id);

				return PLUGIN_HANDLED;
			}

			new Float:remainingEuro = csgoClan[CLAN_MONEY] - (levelCost + nextLevelCost * csgoClan[CLAN_LEVEL]);

			if (remainingEuro < 0.0) {
				client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_LEADER_NO_MONEY");

				leader_menu(id);

				return PLUGIN_HANDLED;
			}

			csgoClan[CLAN_LEVEL]++;
			csgoClan[CLAN_MONEY] = _:remainingEuro;

			new name[32];

			get_user_name(id, name, charsmax(name));

			for (new player = 1; player <= MAX_PLAYERS; player++) {
				if (!is_user_connected(player) || player == id || playerData[player][CLAN] != playerData[id][CLAN]) continue;

				client_print_color(player, player, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_LEADER_UPGRADED", name, csgoClan[CLAN_LEVEL]);
			}

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_LEADER_UPGRADED2", csgoClan[CLAN_LEVEL]);

			ArraySetArray(csgoClans, get_clan_id(playerData[id][CLAN]), csgoClan);

			save_clan(playerData[id][CLAN]);

			leader_menu(id);
		} case 1: disband_menu(id);
		case 2: invite_menu(id);
		case 3: members_menu(id);
		case 4: applications_menu(id);
		case 5: wars_menu(id);
		case 6: client_cmd(id, "messagemode SELECT_NEW_CLAN_NAME");
	}

	return PLUGIN_HANDLED;
}

public disband_menu(id)
{
	if (!is_user_connected(id) || !playerData[id][CLAN] || end) return PLUGIN_HANDLED;

	new menuData[64];

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_DISBAND_CONFIRMATION");

	new menu = menu_create(menuData, "disband_menu_handle");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_YES");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L^n", id, "CSGO_MENU_NO");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public disband_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || !playerData[id][CLAN] || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	menu_destroy(menu);

	switch (item) {
		case 0: {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_DISBAND_SUCCESS");

			remove_clan(id);

			show_clan_menu(id);
		} case 1: show_clan_menu(id);
	}

	return PLUGIN_HANDLED;
}

public invite_menu(id)
{
	if (!is_user_connected(id) || !playerData[id][CLAN] || end) return PLUGIN_HANDLED;

	new menuData[64], userName[32], userId[6], playersAvailable = 0;

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_INVITE_MENU");

	new menu = menu_create(menuData, "invite_menu_handle");

	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || is_user_hltv(player) || is_user_bot(player) || player == id || playerData[player][CLAN]) continue;

		playersAvailable++;

		get_user_name(player, userName, charsmax(userName));

		num_to_str(player, userId, charsmax(userId));

		menu_additem(menu, userName, userId);
	}

	if (!playersAvailable) client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_NONE");
	else menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public invite_menu_handle(id, menu, item)
{
	if (!is_user_connected(id)  || !playerData[id][CLAN] || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		show_clan_menu(id);

		return PLUGIN_HANDLED;
	}

	new userName[32], itemData[6], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), userName, charsmax(userName), itemCallback);

	new player = str_to_num(itemData);

	if (!is_user_connected(player)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_UNAVAILABLE");

		return PLUGIN_HANDLED;
	}

	if (get_clan_money(playerData[id][CLAN]) < joinFee) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_NO_MONEY", floatround(joinFee));

		return PLUGIN_HANDLED;
	}

	invite_confirm_menu(id, player);

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_INVITED", userName);

	show_clan_menu(id);

	return PLUGIN_HANDLED;
}

public invite_confirm_menu(id, player)
{
	if (!is_user_connected(id) || !playerData[id][CLAN] || end) return PLUGIN_HANDLED;

	new menuData[256], clanName[32], userName[32], userId[6];

	get_user_name(id, userName, charsmax(userName));

	get_clan_info(playerData[id][CLAN], CLAN_NAME, clanName, charsmax(clanName));

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_INVITE_INVITATION", userName, clanName);

	new menu = menu_create(menuData, "invite_confirm_menu_handle");

	num_to_str(id, userId, charsmax(userId));

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_INVITE_JOIN");
	menu_additem(menu, menuData, userId);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_INVITE_DECLINE");
	menu_additem(menu, menuData);

	menu_display(player, menu);

	return PLUGIN_HANDLED;
}

public invite_confirm_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT || item) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemData[6], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	new player = str_to_num(itemData);

	if (!is_user_connected(id)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_DISCONNECTED");

		return PLUGIN_HANDLED;
	}

	if (playerData[id][CLAN]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_ALREADY_IN");

		return PLUGIN_HANDLED;
	}

	if (((get_clan_info(playerData[player][CLAN], CLAN_LEVEL) * membersPerLevel) + membersStart) <= get_clan_info(playerData[player][CLAN], CLAN_MEMBERS)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_FULL");

		return PLUGIN_HANDLED;
	}

	if (get_clan_money(playerData[player][CLAN]) < joinFee) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_NO_MONEY", floatround(joinFee));

		return PLUGIN_HANDLED;
	}

	new clanName[32];

	get_clan_info(playerData[player][CLAN], CLAN_NAME, clanName, charsmax(clanName));

	set_user_clan(id, playerData[player][CLAN]);

	if (playerData[id][CLAN] != playerData[player][CLAN]) return PLUGIN_HANDLED;

	set_clan_info(playerData[id][CLAN], CLAN_MONEY, _, -joinFee);

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_INVITE_SUCCESS", clanName);

	return PLUGIN_HANDLED;
}

public change_name_handle(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id) || get_user_status(id) != STATUS_LEADER || end) return PLUGIN_HANDLED;

	new clanName[32];

	read_args(clanName, charsmax(clanName));
	remove_quotes(clanName);
	trim(clanName);

	filter_clan_name(clanName, charsmax(clanName));

	if (!clanName[0]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_CREATE_NO_NAME");

		show_clan_menu(id);

		return PLUGIN_HANDLED;
	}

	if (strlen_ex(clanName) < 3) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_CREATE_NAME_TOO_SHORT");

		show_clan_menu(id);

		return PLUGIN_HANDLED;
	}

	if (check_clan_name(clanName)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_CREATE_NAME_EXISTS");

		show_clan_menu(id);

		return PLUGIN_HANDLED;
	}

	set_clan_info(playerData[id][CLAN], CLAN_NAME, _, _, clanName, charsmax(clanName));

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_NAME_CHANGED", clanName);

	return PLUGIN_CONTINUE;
}

public members_menu(id)
{
	if (!is_user_connected(id) || !playerData[id][CLAN] || end) return PLUGIN_HANDLED;

	new queryData[128], tempId[2];

	tempId[0] = id;
	tempId[1] = playerSession[id];

	formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_clans_members` WHERE clan = '%i' ORDER BY flag DESC", playerData[id][CLAN]);

	SQL_ThreadQuery(sql, "members_menu_handle", queryData, tempId, sizeof(tempId));

	return PLUGIN_HANDLED;
}

public members_menu_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Clans] SQL Error: %s (%d)", error, errorNum);

		return PLUGIN_HANDLED;
	}

	new id = tempId[0];

	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || tempId[1] != playerSession[id]) return PLUGIN_HANDLED;

	new itemData[128], userSteamId[35], userName[32], flag, menu;

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_CLANS_MANAGE_MENU");

	menu = menu_create(itemData, "member_menu_handle");

	while (SQL_MoreResults(query)) {
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "name"), userName, charsmax(userName));
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "steamid"), userSteamId, charsmax(userSteamId));

		flag = SQL_ReadResult(query, SQL_FieldNameToNum(query, "flag"));

		formatex(itemData, charsmax(itemData), "%s#%s#%i", userName, userSteamId, flag);

		switch (flag) {
			case STATUS_MEMBER: format(userName, charsmax(userName), "%L", id, "CSGO_CLANS_STATUS_MEMBER", userName);
			case STATUS_DEPUTY: format(userName, charsmax(userName), "%L", id, "CSGO_CLANS_STATUS_DEPUTY", userName);
			case STATUS_LEADER: format(userName, charsmax(userName), "%L", id, "CSGO_CLANS_STATUS_LEADER", userName);
		}

		menu_additem(menu, userName, itemData);

		SQL_NextRow(query);
	}

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, itemData);

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, itemData);

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, itemData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public member_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new menuData[128], itemData[128], tempData[64], userSteamId[35], userName[32], tempFlag[2], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	menu_destroy(menu);

	strtok2(itemData, userName, charsmax(userName), tempData, charsmax(tempData), '#');
	strtok2(tempData, userSteamId, charsmax(userSteamId), tempFlag, charsmax(tempFlag), '#');

	new flag = str_to_num(tempFlag), userId = get_user_index(userName);

	if (userId == id) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_MANAGE_NO_YOURSELF");

		members_menu(id);

		return PLUGIN_HANDLED;
	}

	if (playerData[userId][CLAN]) playerData[id][CHOSEN_ID] = get_user_userid(userId);

	if (flag == STATUS_LEADER) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_MANAGE_NO_LEADER");

		members_menu(id);

		return PLUGIN_HANDLED;
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_MANAGE_SELECT");

	new menu = menu_create(menuData, "member_options_menu_handle"),
		callback = menu_makecallback("member_options_menu_callback");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_MANAGE_TRANSFER_LEADERSHIP");
	menu_additem(menu, menuData, itemData, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_MANAGE_ASSIGN_DEPUTY");
	menu_additem(menu, menuData, itemData, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_MANAGE_DEGRADE_DEPUTY");
	menu_additem(menu, menuData, itemData, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CLANS_MANAGE_KICK_MEMBER");
	menu_additem(menu, menuData, itemData, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_CONTINUE;
}

public member_options_menu_callback(id, menu, item)
{
	new itemData[128], tempData[64], userSteamId[35], userName[32], tempFlag[2], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	strtok2(itemData, userName, charsmax(userName), tempData, charsmax(tempData), '#');
	strtok2(tempData, userSteamId, charsmax(userSteamId), tempFlag, charsmax(tempFlag), '#');

	new flag = str_to_num(tempFlag);

	switch (item) {
		case 0: return get_user_status(id) == STATUS_LEADER ? ITEM_ENABLED : ITEM_DISABLED;
		case 1: return get_user_status(id) == STATUS_LEADER && flag == STATUS_MEMBER ? ITEM_ENABLED : ITEM_DISABLED;
		case 2: return get_user_status(id) == STATUS_LEADER && flag == STATUS_DEPUTY ? ITEM_ENABLED : ITEM_DISABLED;
	}

	return ITEM_ENABLED;
}

public member_options_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		show_clan_menu(id);

		return PLUGIN_HANDLED;
	}

	new itemData[128], tempData[64], userSteamId[35], userName[32], tempFlag[2], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	menu_destroy(menu);

	strtok2(itemData, userName, charsmax(userName), tempData, charsmax(tempData), '#');
	strtok2(tempData, userSteamId, charsmax(userSteamId), tempFlag, charsmax(tempFlag), '#');

	switch (item) {
		case 0: update_member(id, STATUS_LEADER, userName, userSteamId);
		case 1:	update_member(id, STATUS_DEPUTY, userName, userSteamId);
		case 2:	update_member(id, STATUS_MEMBER, userName, userSteamId);
		case 3: update_member(id, STATUS_NONE, userName, userSteamId);
	}

	menu_destroy(menu);

	return PLUGIN_CONTINUE;
}

stock update_member(id, status, const userName[] = "", const userSteamId[] = "")
{
	new bool:playerOnline;

	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || playerData[player][CLAN] != playerData[id][CLAN]) continue;

		if (get_user_userid(player) == playerData[id][CHOSEN_ID]) {
			switch (status) {
				case STATUS_LEADER: {
					set_user_status(id, STATUS_DEPUTY);
					set_user_status(player, STATUS_LEADER);

					client_print_color(player, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_MANAGE_UPDATE_LEADER");
				}
				case STATUS_DEPUTY: {
					set_user_status(player, STATUS_DEPUTY);

					client_print_color(player, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_MANAGE_UPDATE_DEPUTY");
				}
				case STATUS_MEMBER: {
					set_user_status(player, STATUS_MEMBER);

					client_print_color(player, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_MANAGE_UPDATE_MEMBER");
				}
				case STATUS_NONE: {
					set_user_clan(player);

					remove_member_applications(playerData[player][STEAM_ID]);

					client_print_color(player, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_MANAGE_UPDATE_NONE");
				}
			}

			playerOnline = true;

			continue;
		}

		switch (status) {
			case STATUS_LEADER: client_print_color(player, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_MANAGE_UPDATE_LEADER2", userName);
			case STATUS_DEPUTY: client_print_color(player, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_MANAGE_UPDATE_DEPUTY2", userName);
			case STATUS_MEMBER: client_print_color(player, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_MANAGE_UPDATE_MEMBER2", userName);
			case STATUS_NONE: client_print_color(player, id, "%s %L", CHAT_PREFIX, id, "CSGO_CLANS_MANAGE_UPDATE_NONE2", userName);
		}
	}

	if (!playerOnline) {
		save_member(id, status, _, userName, userSteamId);

		if (status == STATUS_NONE) {
			set_clan_info(playerData[id][CLAN], CLAN_MEMBERS, -1);

			if (strlen(userSteamId)) remove_member_applications(userSteamId);
		}
		if (status == STATUS_LEADER) set_user_status(id, STATUS_DEPUTY);
	}

	show_clan_menu(id);

	return PLUGIN_HANDLED;
}
