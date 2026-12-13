// csgo_core — Admin Module
// Money, reset data, clear database and map restart.

public cmd_add_money(id)
{
	if (!csgo_check_account(id) || !(get_user_flags(id) & ADMIN_FLAG)) return PLUGIN_HANDLED;

	new playerName[32], tempMoney[4];

	read_argv(1, playerName, charsmax(playerName));
	read_argv(2, tempMoney, charsmax(tempMoney));

	new Float:addedMoney = str_to_float(tempMoney), player = cmd_target(id, playerName, 0);

	if (!player) {
		console_print(id, "%s %L", CONSOLE_PREFIX, id, "CSGO_CORE_ADD_MONEY_NO_PLAYER");

		return PLUGIN_HANDLED;
	}

	if (addedMoney < 0.1) {
		console_print(id, "%s %L", CONSOLE_PREFIX, id, "CSGO_CORE_ADD_MONEY_TOO_LOW");

		return PLUGIN_HANDLED;
	}

	playerData[player][MONEY] += addedMoney;

	save_data(player);

	client_print_color(player, player, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ADD_MONEY_GIVE", playerData[id][NAME], addedMoney);
	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ADD_MONEY_GIVE2", addedMoney, playerData[player][NAME]);

	log_to_file("csgo-admin.log", "%s gave %.2f Euro to player %s.", playerData[id][NAME], addedMoney, playerData[player][NAME]);

	return PLUGIN_HANDLED;
}

public cmd_reset_data(id)
{
	if (!csgo_check_account(id) || !(get_user_flags(id) & ADMIN_FLAG)) return PLUGIN_HANDLED;

	log_to_file("csgo-admin.log", "Admin %s forced full data reset.", PLUGIN, playerData[id][NAME]);

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_RESET_INFO");
	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_RESET_INFO2");

	clear_database(id);

	new ret;

	ExecuteForward(resetHandle, ret);

	set_task(10.0, "restart_map");

	return PLUGIN_HANDLED;
}

public clear_database(id)
{
	for (new i = 1; i <= MAX_PLAYERS; i++) playerData[i][DATA_LOADED] = false;

	sqlConnected = false;

	new tempData[32];

	formatex(tempData, charsmax(tempData), "DROP TABLE `csgo_mod`;");

	SQL_ThreadQuery(sql, "ignore_handle", tempData);
}

public restart_map()
{
	new currentMap[64];

	get_mapname(currentMap, charsmax(currentMap));

	server_cmd("changelevel ^"%s^"", currentMap);
}

