// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_core — Exchange & Give Module
// Skin exchange, questions and give-skin menus.

public exchange_skin_menu(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id) || end) return PLUGIN_HANDLED;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");

		return PLUGIN_HANDLED;
	}

	new menuData[128], playerId[3], skinsCount, players;

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_EXCHANGE_MENU");

	new menu = menu_create(menuData, "exchange_skin_menu_handle");

	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || id == player || is_user_bot(player) || is_user_hltv(player) || !ArraySize(playerSkins[player]) || playerData[player][EXCHANGE_BLOCKED]) continue;

		skinsCount = ArraySize(playerSkins[player]);

		formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_EXCHANGE_ITEM", playerData[player][NAME], skinsCount);

		num_to_str(player, playerId, charsmax(playerId));

		menu_additem(menu, menuData, playerId);

		players++;
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	if (!players) {
		menu_destroy(menu);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_EXCHANGE_NONE");
	} else menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public exchange_skin_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new playerId[3], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, playerId, charsmax(playerId), _, _, itemCallback);

	new player = str_to_num(playerId);

	menu_destroy(menu);

	if (!is_user_connected(player)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PLAYER_DISCONNECTED");

		return PLUGIN_HANDLED;
	}

	if (!ArraySize(playerSkins[player])) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_NO_SKINS_PLAYER");

		return PLUGIN_HANDLED;
	}

	if (!ArraySize(playerSkins[id])) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_NO_SKINS");

		return PLUGIN_HANDLED;
	}

	playerData[id][TEMP][EXCHANGE_PLAYER] = player;

	new menuData[128], skin[skinsInfo], tempId[5], skinId, skinsCount;

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_EXCHANGE_OWN_MENU");

	new menu = menu_create(menuData, "exchange_skin_handle");

	for (new i = 0; i < ArraySize(playerSkins[id]); i++) {
		skinId = get_player_skin_info(id, i, SKIN_ID), skinsCount = get_player_skin_info(id, i, SKIN_COUNT);

		if (!multipleSkins && has_skin(player, skinId)) continue;

		ArrayGetArray(skins, skinId, skin);

		num_to_str(skinId, tempId, charsmax(tempId));

		if (multipleSkins && skinsCount > 1) {
			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_EXCHANGE_OWN_ITEM", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], skin[SKIN_RARITY], skinsCount);
		} else {
			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_EXCHANGE_OWN_ITEM2", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], skin[SKIN_RARITY]);
		}

		menu_additem(menu, menuData, tempId);
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public exchange_skin_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new player = playerData[id][TEMP][EXCHANGE_PLAYER];

	if (!is_user_connected(player)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PLAYER_DISCONNECTED");

		return PLUGIN_HANDLED;
	}

	if (!ArraySize(playerSkins[player])) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_NO_SKINS_PLAYER");

		return PLUGIN_HANDLED;
	}

	new itemData[5], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	playerData[id][TEMP][EXCHANGE] = str_to_num(itemData);

	menu_destroy(menu);

	if (has_skin(id, playerData[id][TEMP][EXCHANGE], 1) == NONE) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_EXCHANGE_OWN_NONE");

		return PLUGIN_HANDLED;
	}

	new menuData[128], skin[skinsInfo], tempId[5], skinsCount = 0, skinId;

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_EXCHANGE_THEIR_MENU");

	new menu = menu_create(menuData, "exchange_for_skin_handle");

	for (new i = 0; i < ArraySize(playerSkins[player]); i++) {
		skinId = get_player_skin_info(player, i, SKIN_ID);

		if (!multipleSkins && has_skin(id, skinId)) continue;

		ArrayGetArray(skins, skinId, skin);

		formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_EXCHANGE_THEIR_ITEM", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], skin[SKIN_RARITY]);

		num_to_str(skinId, tempId, charsmax(tempId));
		menu_additem(menu, menuData, tempId);

		skinsCount++;
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	if (!skinsCount) {
		menu_destroy(menu);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ALREADY_HAVE_ALL_PLAYER");
	} else menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public exchange_for_skin_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new player = playerData[id][TEMP][EXCHANGE_PLAYER];

	if (!is_user_connected(player)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PLAYER_DISCONNECTED");

		return PLUGIN_HANDLED;
	}

	if (!ArraySize(playerSkins[player])) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_NO_SKINS_PLAYER");

		return PLUGIN_HANDLED;
	}

	new menuData[256], itemData[32], skin[skinsInfo], playerSkin[skinsInfo], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	menu_destroy(menu);

	playerData[id][TEMP][EXCHANGE_FOR_SKIN] = str_to_num(itemData);

	if (playerData[id][TEMP][EXCHANGE_FOR_SKIN] == playerData[id][TEMP][EXCHANGE]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_EXCHANGE_SAME_SKIN");

		return PLUGIN_HANDLED;
	}

	if (has_skin(player, playerData[id][TEMP][EXCHANGE_FOR_SKIN], 1) == NONE) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_EXCHANGE_NO_SKIN");

		return PLUGIN_HANDLED;
	}

	ArrayGetArray(skins, playerData[id][TEMP][EXCHANGE], skin);
	ArrayGetArray(skins, playerData[id][TEMP][EXCHANGE_FOR_SKIN], playerSkin);

	playerData[player][TEMP][EXCHANGE_PLAYER] = id;

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_EXCHANGE_QUESTION",
		playerData[id][NAME], playerSkin[SKIN_NAME], playerSkin[SKIN_WEAPON_SHORT], skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT]);

	show_menu(player, (MENU_KEY_8 | MENU_KEY_9 | MENU_KEY_0), menuData, -1, "Exchange");

	return PLUGIN_HANDLED;
}

public exchange_question_handle(id, key)
{
	if (!is_user_connected(id) || !csgo_check_account(id) || end) return PLUGIN_HANDLED;

	new player = playerData[id][TEMP][EXCHANGE_PLAYER], exchangeSkin = playerData[player][TEMP][EXCHANGE], exchangeForSkin = playerData[player][TEMP][EXCHANGE_FOR_SKIN];

	if (!is_user_connected(player)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_EXCHANGE_NO_PLAYER");

		return PLUGIN_HANDLED;
	}

	if (has_skin(player, exchangeSkin, 1) == NONE) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_EXCHANGE_NO_SKIN2");

		return PLUGIN_HANDLED;
	}

	if (has_skin(id, exchangeForSkin, 1) == NONE) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_EXCHANGE_NO_SKIN3");

		return PLUGIN_HANDLED;
	}

	switch (key + 1) {
		case 8: {
			new skin[skinsInfo], playerSkin[skinsInfo];

			ArrayGetArray(skins, exchangeSkin, playerSkin);
			ArrayGetArray(skins, exchangeForSkin, skin);

			remove_skin(player, exchangeSkin, playerSkin[SKIN_WEAPON_SHORT], playerSkin[SKIN_NAME]);
			remove_skin(id, exchangeForSkin, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

			add_skin(player, exchangeForSkin, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);
			add_skin(id, exchangeSkin, playerSkin[SKIN_WEAPON_SHORT], playerSkin[SKIN_NAME]);

			client_print_color(player, player, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_EXCHANGE_SUCCESS", playerData[id][NAME], skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT]);
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_EXCHANGE_SUCCESS", playerData[player][NAME], playerSkin[SKIN_NAME], playerSkin[SKIN_WEAPON_SHORT]);

			log_to_file("csgo-exchange.log", "Player %s has exchanged skin %s (%s) z graczem %s with player %s (%s)", playerData[id][NAME], skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], playerData[player][NAME], playerSkin[SKIN_NAME], playerSkin[SKIN_WEAPON_SHORT]);
		} default: {
			client_print_color(player, player, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_EXCHANGE_DECLINED");
		}
	}

	return PLUGIN_HANDLED;
}

public give_skin_menu(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id) || end) return PLUGIN_HANDLED;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");

		return PLUGIN_HANDLED;
	}

	new menuData[128], playerId[3], skinsCount, players;

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_GIVE_MENU");

	new menu = menu_create(menuData, "give_skin_menu_handle");

	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || id == player || is_user_hltv(player) || is_user_bot(player)) continue;

		skinsCount = ArraySize(playerSkins[player]);

		formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_GIVE_ITEM", playerData[player][NAME], skinsCount);

		num_to_str(player, playerId, charsmax(playerId));

		menu_additem(menu, menuData, playerId);

		players++;
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	if (!players) {
		menu_destroy(menu);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_GIVE_NONE");
	} else menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public give_skin_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new playerId[3], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, playerId, charsmax(playerId), _, _, itemCallback);

	new player = str_to_num(playerId);

	menu_destroy(menu);

	if (!is_user_connected(player)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PLAYER_DISCONNECTED");

		return PLUGIN_HANDLED;
	}

	if (!ArraySize(playerSkins[id])) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_NO_SKINS");

		return PLUGIN_HANDLED;
	}

	playerData[id][TEMP][GIVE_PLAYER] = player;

	new menuData[128], skin[skinsInfo], tempId[5], skinsCount = 0, skinId, skinCount;

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_GIVE_SELECT_MENU");

	new menu = menu_create(menuData, "give_skin_handle");

	for (new i = 0; i < ArraySize(playerSkins[id]); i++) {
		skinId = get_player_skin_info(id, i, SKIN_ID), skinCount = get_player_skin_info(id, i, SKIN_COUNT);

		if (!multipleSkins && has_skin(player, skinId)) continue;

		ArrayGetArray(skins, skinId, skin);

		num_to_str(skinId, tempId, charsmax(tempId));

		if (multipleSkins && skinCount > 1) formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_GIVE_SELECT_ITEM", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], skin[SKIN_RARITY], skinCount);
		else formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_GIVE_SELECT_ITEM2", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], skin[SKIN_RARITY]);

		menu_additem(menu, menuData, tempId);

		skinsCount++;
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	if (!skinsCount) {
		menu_destroy(menu);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_GIVE_SELECT_ALREADY");
	} else menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public give_skin_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new player = playerData[id][TEMP][GIVE_PLAYER];

	if (!is_user_connected(player)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PLAYER_DISCONNECTED");

		return PLUGIN_HANDLED;
	}

	new itemData[5], itemAccess, itemCallback, skinId;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	skinId = str_to_num(itemData);

	menu_destroy(menu);

	if (has_skin(id, skinId, 1) == NONE) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_GIVE_NO_SKIN");

		return PLUGIN_HANDLED;
	}

	if (!multipleSkins && has_skin(player, skinId)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_GIVE_ALREADY");

		return PLUGIN_HANDLED;
	}

	new skin[skinsInfo];

	ArrayGetArray(skins, skinId, skin);

	remove_skin(id, skinId, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

	add_skin(player, skinId, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

	client_print_color(player, player, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_GIVE_SUCCESS", playerData[id][NAME], skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT]);
	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_GIVE_SUCCESS2", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], playerData[player][NAME]);

	log_to_file("csgo-give.log", "Player %s gave skin %s (%s) to player %s", playerData[id][NAME], skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], playerData[player][NAME]);

	return PLUGIN_HANDLED;
}

