// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_core — Admin Module
// Money, reset data, clear database and map restart.

public cmd_add_money(id, level, cid)
{
	if (!cmd_access(id, level, cid, 3)) return PLUGIN_HANDLED;

	if (id && !csgo_check_account(id)) return PLUGIN_HANDLED;

	new playerName[32], tempMoney[16];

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

	new adminName[32];

	if (id) get_user_name(id, adminName, charsmax(adminName));
	else copy(adminName, charsmax(adminName), "Console");

	log_to_file("csgo-admin.log", "%s gave %.2f Euro to player %s.", adminName, addedMoney, playerData[player][NAME]);

	return PLUGIN_HANDLED;
}

public cmd_reset_data(id, level, cid)
{
	if (!cmd_access(id, level, cid, 1)) return PLUGIN_HANDLED;

	if (id && !csgo_check_account(id)) return PLUGIN_HANDLED;

	new adminName[32];

	if (id) get_user_name(id, adminName, charsmax(adminName));
	else copy(adminName, charsmax(adminName), "Console");

	log_to_file("csgo-admin.log", "Admin %s forced full data reset.", adminName);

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
	// Custom (Gl): reset = obrisi redove, NE dropuj semu. `csgo` MySQL user
	// namerno nema DROP privilegiju, a stari kod je pokusavao
	// "DROP TABLE `csgo_mod`" (ime baze, ne tabele).
	for (new i = 1; i <= MAX_PLAYERS; i++) {
		playerData[i][DATA_LOADED] = false;
		playerData[i][MONEY] = 0.0;
		playerData[i][SKIN] = NONE;

		ArrayClear(playerSkins[i]);
		ArrayClear(stattrakSkins[i]);
	}

	ArrayClear(market);

	if (connection == Empty_Handle) {
		sqlConnected = false;

		return;
	}

	core_sql_exec(connection, "DELETE FROM `csgo_data`;", "reset csgo_data");
	core_sql_exec(connection, "DELETE FROM `csgo_skins`;", "reset csgo_skins");
	core_sql_exec(connection, "DELETE FROM `csgo_stattrak_skins`;", "reset csgo_stattrak_skins");

	sqlConnected = false;
}

public restart_map()
{
	new currentMap[64];

	get_mapname(currentMap, charsmax(currentMap));

	server_cmd("changelevel ^"%s^"", currentMap);
}

