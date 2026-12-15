// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_trade — Builder / Commands Module
// Invite flow, inventory picker, offer builder and euro input.

// Commands

// Checks if the player can be invited into a new trade (connected human, not in a session already)
stock can_trade_with(player)
{
	if (!is_user_connected(player) || is_user_bot(player) || is_user_hltv(player)) return false;

	if (find_session(player)) return false;

	return true;
}

public cmd_trade(id)
{
	if (!tradeEnabled) {
		client_print_color(id, id, "%s Trading is disabled on this server.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id)) return PLUGIN_HANDLED;

	if (!csgo_check_account(id)) return PLUGIN_HANDLED;

	if (find_session(id)) {
		client_print_color(id, id, "%s You are already in a trade session.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	new args[64];

	read_args(args, charsmax(args));
	remove_quotes(args);
	trim(args);

	new target = 0;

	if (args[0] == '#') {
		new index = str_to_num(args[1]);

		if (index > 0 && index <= MAX_PLAYERS && index != id && can_trade_with(index)) target = index;
	} else if (args[0]) {
		for (new player = 1; player <= MAX_PLAYERS; player++) {
			if (player == id || !can_trade_with(player)) continue;
			if (containi(playerName[player], args) != -1) {
				target = player;
				break;
			}
		}
	}

	if (args[0] && !target) {
		client_print_color(id, id, "%s Player not found - use /trade to pick from the list.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	if (target) start_session(id, target);
	else show_picker(id);

	return PLUGIN_HANDLED;
}

stock start_session(initiator, target)
{
	if (!is_user_connected(initiator) || !is_user_connected(target) || initiator == target || is_user_bot(target) || is_user_hltv(target)) return;

	tradeSession[initiator][ACTIVE] = true;
	tradeSession[initiator][INITIATOR] = initiator;
	tradeSession[initiator][TARGET] = target;
	tradeSession[initiator][STATE] = TRADE_BUILD;
	tradeSession[initiator][INIT_CONFIRMED] = false;
	tradeSession[initiator][TARGET_CONFIRMED] = false;
	tradeSession[initiator][TARGET_READY] = false;
	tradeSession[initiator][EXECUTING] = false;
	tradeSession[initiator][INIT_EURO] = 0.0;
	tradeSession[initiator][TARGET_EURO] = 0.0;

	ArrayClear(sessionInitSkins[initiator]);
	ArrayClear(sessionTargetSkins[initiator]);

	client_print_color(initiator, initiator, "%s Trade session with %s opened - build your offer.", CHAT_PREFIX, playerName[target]);
	client_print_color(target, target, "%s %s wants to trade with you.", CHAT_PREFIX, playerName[initiator]);

	show_builder(initiator);
}

// Menus

stock show_picker(id)
{
	new menu = menu_create("TRADE - PICK A PLAYER", "trade_picker_handle"), itemData[4], players;

	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || is_user_bot(player) || is_user_hltv(player) || player == id) continue;

		num_to_str(player, itemData, charsmax(itemData));
		menu_additem(menu, playerName[player], itemData);

		players++;
	}

	menu_setprop(menu, MPROP_EXITNAME, "Close");

	if (!players) {
		menu_destroy(menu);
		client_print_color(id, id, "%s There is nobody to trade with.", CHAT_PREFIX);

		return;
	}

	menu_display(id, menu);
}

public trade_picker_handle(id, menu, item)
{
	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemData[4], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);
	menu_destroy(menu);

	new target = str_to_num(itemData);

	if (!is_user_connected(id) || target == id || !can_trade_with(target)) {
		client_print_color(id, id, "%s That player is not available anymore.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	if (find_session(id)) {
		client_print_color(id, id, "%s You are already in a trade session.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	start_session(id, target);

	return PLUGIN_HANDLED;
}

stock show_builder(id)
{
	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) return;

	new side = side_of(id, initiator);
	new skins = ArraySize(side_skins(initiator, side));
	new Float:euro = side_euro(initiator, side);

	new itemText[96], menu = menu_create("\yTRADE BUILDER^n\wYour side:", "trade_builder_handle");

	menu_additem(menu, "Add skin from your inventory", "add_skin");

	formatex(itemText, charsmax(itemText), "Add euro (current: %.2f)", euro);
	menu_additem(menu, itemText, "add_euro");

	if (skins || euro >= 0.01) menu_additem(menu, "Remove item from your side", "remove");
	else menu_additem(menu, "Remove item (side is empty)", "remove_disabled");

	if (side == 1 && tradeSession[initiator][STATE] == TRADE_BUILD) menu_additem(menu, "SEND OFFER", "send");
	else menu_additem(menu, "CONFIRM MY SIDE", "send");

	menu_additem(menu, "Cancel trade", "cancel");

	menu_setprop(menu, MPROP_EXITNAME, "Close");

	menu_display(id, menu);
}

public trade_builder_handle(id, menu, item)
{
	new initiator = find_session(id);

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		// The target gets his offer review menu back when he leaves the builder
		if (initiator && tradeSession[initiator][STATE] == TRADE_REVIEW && side_of(id, initiator) == 2) show_offer_menu(id);

		return PLUGIN_HANDLED;
	}

	new itemData[24], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	menu_destroy(menu);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return PLUGIN_HANDLED;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) {
		cancel_trade_with(initiator);

		return PLUGIN_HANDLED;
	}

	new side = side_of(id, initiator);

	if (equal(itemData, "add_skin")) load_inventory(id);
	else if (equal(itemData, "add_euro")) {
		client_print_color(id, id, "%s Type the euro amount you want to offer.", CHAT_PREFIX);
		client_cmd(id, "messagemode TRADE_EURO");
	} else if (equal(itemData, "remove")) show_remove_menu(id);
	else if (equal(itemData, "remove_disabled")) {
		client_print_color(id, id, "%s Your side is empty - nothing to remove.", CHAT_PREFIX);
		show_builder(id);
	} else if (equal(itemData, "send")) builder_send(id, initiator, side);
	else if (equal(itemData, "cancel")) cancel_trade_with(id);

	return PLUGIN_HANDLED;
}

// ADD SKIN: the player picks a skin from his own inventory (loaded via SQL)
stock load_inventory(id)
{
	if (invLoading[id]) {
		client_print_color(id, id, "%s Your inventory is still loading, please wait.", CHAT_PREFIX);

		return;
	}

	new initiator = find_session(id);

	if (!initiator) return;

	if (!sqlConnected) {
		client_print_color(id, id, "%s Database is not connected.", CHAT_PREFIX);

		return;
	}

	invLoading[id] = true;

	new queryData[256], data[2];

	data[0] = id;
	data[1] = playerSession[id];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE `name` = ^"%s^";", playerSafeName[id]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE `steamid` = ^"%s^";", playerSteamId[id]);
	}

	SQL_ThreadQuery(sql, "load_inventory_handle", queryData, data, sizeof(data));
}

public load_inventory_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	new id = data[0];

	// Async handler can arrive after the player left / slot reused
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || data[1] != playerSession[id]) return;

	invLoading[id] = false;

	if (failState) {
		log_to_file("csgo-trade.log", "[CS:GO Trade] Inventory query failed for %s: %s (%d)", playerName[id], error, errorNum);
		client_print_color(id, id, "%s Could not load your inventory.", CHAT_PREFIX);

		return;
	}

	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return;

	clear_inventory(id);

	new weapon[32], skin[64], count, skinId;

	while (SQL_MoreResults(query)) {
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "weapon"), weapon, charsmax(weapon));

		SQL_ReadResult(query, SQL_FieldNameToNum(query, "skin"), skin, charsmax(skin));
		count = SQL_ReadResult(query, SQL_FieldNameToNum(query, "count"));

		SQL_NextRow(query);

		// Equipped (ACTIVE) rows are not part of the tradable inventory
		if (contain(weapon, "ACTIVE") != -1) continue;

		if (count < 1) count = 1;

		skinId = find_skin_id(weapon, skin);

		if (skinId == SKIN_INVALID) continue;

		ArrayPushCell(invIds[id], skinId);
		ArrayPushString(invWeapons[id], weapon);
		ArrayPushString(invNames[id], skin);
		ArrayPushCell(invCounts[id], count);
	}

	if (!ArraySize(invIds[id])) {
		client_print_color(id, id, "%s You have no skins to offer.", CHAT_PREFIX);
		show_builder(id);

		return;
	}

	new menu = menu_create("ADD SKIN - YOUR INVENTORY", "trade_add_skin_handle"), itemText[192], itemData[8];

	for (new i = 0; i < ArraySize(invIds[id]); i++) {
		ArrayGetString(invNames[id], i, skin, charsmax(skin));
		count = ArrayGetCell(invCounts[id], i);

		formatex(itemText, charsmax(itemText), "%s (x%d)", skin, count);
		num_to_str(i, itemData, charsmax(itemData));

		menu_additem(menu, itemText, itemData);
	}

	menu_setprop(menu, MPROP_EXITNAME, "Back");

	menu_display(id, menu);
}

public trade_add_skin_handle(id, menu, item)
{
	if (item == MENU_EXIT) {
		menu_destroy(menu);
		show_builder(id);

		return PLUGIN_HANDLED;
	}

	new itemData[8], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);
	menu_destroy(menu);

	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return PLUGIN_HANDLED;

	new index = str_to_num(itemData);

	if (index < 0 || index >= ArraySize(invIds[id])) return PLUGIN_HANDLED;

	new side = side_of(id, initiator), Array:skins = side_skins(initiator, side);

	if (ArraySize(skins) >= MAX_TRADE_ITEMS) {
		client_print_color(id, id, "%s You can offer at most %d skins.", CHAT_PREFIX, MAX_TRADE_ITEMS);

		return PLUGIN_HANDLED;
	}

	ArrayPushCell(skins, ArrayGetCell(invIds[id], index));

	invalidate_confirmations(initiator);

	client_print_color(id, id, "%s Skin added to your offer.", CHAT_PREFIX);

	show_builder(id);

	return PLUGIN_HANDLED;
}

// ADD EUR input (messagemode)
public trade_euro_input(id)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return PLUGIN_HANDLED;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) {
		cancel_trade_with(initiator);

		return PLUGIN_HANDLED;
	}

	new input[16], Float:amount;

	read_args(input, charsmax(input));
	remove_quotes(input);
	trim(input);

	amount = str_to_float(input);

	if (amount < 0.0) amount = 0.0;

	new Float:balance = csgo_get_money(id);

	if (amount > balance) {
		client_print_color(id, id, "%s Not enough money - offer set to your balance (%.2f).", CHAT_PREFIX, balance);
		amount = balance;
	}

	new side = side_of(id, initiator);

	set_side_euro(initiator, side, amount);

	invalidate_confirmations(initiator);

	client_print_color(id, id, "%s Euro offer set to %.2f.", CHAT_PREFIX, amount);

	show_builder(id);

	return PLUGIN_HANDLED;
}

// REMOVE ITEM menu
stock show_remove_menu(id)
{
	new initiator = find_session(id);

	if (!initiator) return;

	new side = side_of(id, initiator), Array:skins = side_skins(initiator, side);
	new Float:euro = side_euro(initiator, side);
	new menu, itemData[8];

	if (ArraySize(skins)) {
		menu = menu_create("REMOVE ITEM - YOUR SIDE", "trade_remove_handle");

		new skinName[64], skinWeapon[32], itemText[128], skinId;

		for (new i = 0; i < ArraySize(skins); i++) {
			skinId = ArrayGetCell(skins, i);
			get_skin_info(skinId, skinName, charsmax(skinName), skinWeapon, charsmax(skinWeapon));

			formatex(itemText, charsmax(itemText), "%s | %s", skinWeapon, skinName);
			num_to_str(i, itemData, charsmax(itemData));

			menu_additem(menu, itemText, itemData);
		}

		if (euro >= 0.01) menu_additem(menu, "offered euro", "euro");
	} else if (euro >= 0.01) {
		menu = menu_create("REMOVE ITEM - YOUR SIDE", "trade_remove_handle");
		menu_additem(menu, "offered euro", "euro");
	} else return;

	menu_setprop(menu, MPROP_EXITNAME, "Back");

	menu_display(id, menu);
}

public trade_remove_handle(id, menu, item)
{
	if (item == MENU_EXIT) {
		menu_destroy(menu);
		show_builder(id);

		return PLUGIN_HANDLED;
	}

	new itemData[8], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);
	menu_destroy(menu);

	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return PLUGIN_HANDLED;

	new side = side_of(id, initiator), Array:skins = side_skins(initiator, side);

	if (equal(itemData, "euro")) set_side_euro(initiator, side, 0.0);
	else {
		new index = str_to_num(itemData);

		if (index < 0 || index >= ArraySize(skins)) return PLUGIN_HANDLED;

		ArrayDeleteItem(skins, index);
	}

	invalidate_confirmations(initiator);

	client_print_color(id, id, "%s Item removed from your offer.", CHAT_PREFIX);

	show_builder(id);

	return PLUGIN_HANDLED;
}

// SEND OFFER / CONFIRM MY SIDE from the builder
stock builder_send(id, initiator, side)
{
	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) {
		cancel_trade_with(initiator);

		return;
	}

	new skins = ArraySize(side_skins(initiator, side));
	new Float:euro = side_euro(initiator, side);

	// Initiator sends his offer for the first time
	if (side == 1 && tradeSession[initiator][STATE] == TRADE_BUILD) {
		if (!skins && euro < 0.01) {
			client_print_color(id, id, "%s Your offer is empty - add a skin or some euro first.", CHAT_PREFIX);
			show_builder(id);

			return;
		}

		invalidate_confirmations(initiator);
		tradeSession[initiator][STATE] = TRADE_REVIEW;

		client_print_color(id, id, "%s Offer sent to %s - waiting for his response.", CHAT_PREFIX, playerName[tradeSession[initiator][TARGET]]);
		show_offer_menu(tradeSession[initiator][TARGET]);

		return;
	}

	// The side is finalized (initiator re-finalize or target finalize)
	if (!skins && euro < 0.01) client_print_color(id, id, "%s Your side is empty - it will be treated as a gift.", CHAT_PREFIX);

	invalidate_confirmations(initiator);
	tradeSession[initiator][STATE] = TRADE_CONFIRM;
	tradeSession[initiator][TARGET_READY] = true;

	client_print_color(tradeSession[initiator][INITIATOR], tradeSession[initiator][INITIATOR], "%s Both sides are ready - confirm the trade.", CHAT_PREFIX);
	client_print_color(tradeSession[initiator][TARGET], tradeSession[initiator][TARGET], "%s Both sides are ready - confirm the trade.", CHAT_PREFIX);

	show_confirm_menu(tradeSession[initiator][INITIATOR]);
	show_confirm_menu(tradeSession[initiator][TARGET]);
}
