// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_core — Market Module
// Player market sell/buy/withdraw flows.

public market_menu(id)
{
	if (!csgo_check_account(id) || end) return PLUGIN_HANDLED;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");

		return PLUGIN_HANDLED;
	}

	new menuData[64], callback = menu_makecallback("market_menu_callback");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_MARKET_MENU");

	new menu = menu_create(menuData, "market_menu_handle");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_MARKET_SELL");
	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_MARKET_PURCHASE");
	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_MARKET_WITHDRAW");
	menu_additem(menu, menuData, _, _, callback);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public market_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	switch (item) {
		case 0: market_sell_skin(id);
		case 1: market_buy_skin(id);
		case 2: market_withdraw_skin(id);
	}

	return PLUGIN_HANDLED;
}

public market_menu_callback(id, menu, item)
{
	switch (item) {
		case 0: if (!ArraySize(playerSkins[id]) || get_market_skins(id) >= maxMarketSkins) return ITEM_DISABLED;
		case 1: if (!ArraySize(market)) return ITEM_DISABLED;
		case 2: if (!get_market_skins(id)) return ITEM_DISABLED;
	}

	return ITEM_ENABLED;
}

public market_sell_skin(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id) || end) return PLUGIN_HANDLED;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");

		return PLUGIN_HANDLED;
	}

	if (!ArraySize(playerSkins[id])) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_NO_SKINS");

		return PLUGIN_HANDLED;
	}

	if (get_market_skins(id) >= maxMarketSkins) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_SELL_MAX", maxMarketSkins);

		return PLUGIN_HANDLED;
	}

	new menuTitle[128], menuData[128], skin[skinsInfo], tempId[5], skinId, skinsCount;

	if (marketCommision > 0.0) {
		formatex(menuTitle, charsmax(menuTitle), "%L", id, "CSGO_CORE_SELL_MENU_COMISSION", marketCommision);
	} else {
		formatex(menuTitle, charsmax(menuTitle), "%L", id, "CSGO_CORE_SELL_MENU");
	}

	new menu = menu_create(menuTitle, "market_sell_skin_handle");

	for (new i = 0; i < ArraySize(playerSkins[id]); i++) {
		skinId = get_player_skin_info(id, i, SKIN_ID), skinsCount = get_player_skin_info(id, i, SKIN_COUNT);

		ArrayGetArray(skins, skinId, skin);

		num_to_str(skinId, tempId, charsmax(tempId));

		if (multipleSkins && skinsCount > 1) {
			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SELL_ITEM", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], skin[SKIN_RARITY], skinsCount);
		} else {
			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SELL_ITEM2", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], skin[SKIN_RARITY]);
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

public market_sell_skin_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemData[5], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	playerData[id][SALE_SKIN] = str_to_num(itemData);

	menu_destroy(menu);

	if (has_skin(id, playerData[id][SALE_SKIN], 1) == NONE) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_SELL_NO_SKIN");

		return PLUGIN_HANDLED;
	}

	client_cmd(id, "messagemode SKIN_PRICE");

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_SELL_PRICE");

	client_print(id, print_center, "%L", id, "CSGO_CORE_SELL_PRICE2");

	return PLUGIN_HANDLED;
}

public set_skin_price(id)
{
	if (!csgo_check_account(id) || end) return PLUGIN_HANDLED;

	if (has_skin(id, playerData[id][SALE_SKIN], 1) == NONE) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_SELL_NO_SKIN");

		return PLUGIN_HANDLED;
	}

	if (get_market_skins(id) >= maxMarketSkins) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_SELL_MAX", maxMarketSkins);

		return PLUGIN_HANDLED;
	}

	new priceData[16], Float:price;

	read_args(priceData, charsmax(priceData));
	remove_quotes(priceData);

	price = str_to_float(priceData);

	if (price < 1.0 || price > 99999.0) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_SELL_WRONG_PRICE");

		return PLUGIN_HANDLED;
	}

	new marketSkin[marketInfo], skin[skinsInfo];

	ArrayGetArray(skins, playerData[id][SALE_SKIN], skin);

	marketSkin[MARKET_ID] = marketSkins++;
	marketSkin[MARKET_SKIN] = playerData[id][SALE_SKIN];
	marketSkin[MARKET_OWNER] = id;
	marketSkin[MARKET_PRICE] = price;

	// Custom (Gl): identitet vlasnika za refund pri disconnectu/map change
	copy(marketSkin[MARKET_OWNER_NAME], charsmax(marketSkin[MARKET_OWNER_NAME]), playerData[id][SAFE_NAME]);
	copy(marketSkin[MARKET_OWNER_STEAM], charsmax(marketSkin[MARKET_OWNER_STEAM]), playerData[id][STEAM_ID]);
	copy(marketSkin[MARKET_WEAPON], charsmax(marketSkin[MARKET_WEAPON]), skin[SKIN_WEAPON_SHORT]);
	copy(marketSkin[MARKET_SKIN_NAME], charsmax(marketSkin[MARKET_SKIN_NAME]), skin[SKIN_NAME]);

	ArrayPushArray(market, marketSkin);

	// Custom (Gl): remove_skin uklanja tacno JEDNU kopiju (lokalno + DB) i
	// skida equip samo ako je to bila poslednja kopija. Ranije je ovde bio i
	// dodatni change_local_skin, pa se uz csgo_multiple_skins 1 gubila
	// preostala kopija (2 -> 0) i equip se skidao prevremeno.
	remove_skin(id, playerData[id][SALE_SKIN], skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || is_user_hltv(player) || is_user_bot(player)) continue;

		client_print_color(player, id, "%s %L", CHAT_PREFIX, player, "CSGO_CORE_SELL_ISSUED", playerData[id][NAME], skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], price);
	}

	return PLUGIN_HANDLED;
}

public market_buy_skin(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id) || end) return PLUGIN_HANDLED;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");

		return PLUGIN_HANDLED;
	}

	new marketSkin[marketInfo], skin[skinsInfo], itemData[128], skinIds[16], skinsCounts = 0;

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_CORE_PURCHASE_MENU");

	new menu = menu_create(itemData, "market_buy_skin_handle");

	for (new i = 0; i < ArraySize(market); i++) {
		ArrayGetArray(market, i, marketSkin);

		// Custom (Gl): offline vlasnik (refund pending) ne moze da se kupi
		if ((marketSkin[MARKET_OWNER] == id) || !is_user_connected(marketSkin[MARKET_OWNER]) || (!multipleSkins && has_skin(id, marketSkin[MARKET_SKIN]))) continue;

		ArrayGetArray(skins, marketSkin[MARKET_SKIN], skin);

		formatex(skinIds, charsmax(skinIds), "%i#%i#%i", marketSkin[MARKET_ID], marketSkin[MARKET_SKIN], marketSkin[MARKET_OWNER]);

		formatex(itemData, charsmax(itemData), "%L", id, "CSGO_CORE_PURCHASE_ITEM", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], skin[SKIN_RARITY], marketSkin[MARKET_PRICE]);

		menu_additem(menu, itemData, skinIds);

		skinsCounts++;
	}

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, itemData);

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, itemData);

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, itemData);

	if (!skinsCounts) {
		menu_destroy(menu);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PURCHASE_NONE");
	} else menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public market_buy_skin_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemIds[16], skinIds[3], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemIds, charsmax(itemIds), _, _, itemCallback);

	explode_num(itemIds, '#', skinIds, sizeof(skinIds));

	new skinId = check_market_skin(skinIds[0], skinIds[1], skinIds[2]);

	if (skinId < 0) {
		market_menu(id);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PURCHASE_NO_SKIN");

		return PLUGIN_HANDLED;
	}

	new marketSkin[marketInfo], skin[skinsInfo], menuData[512], itemData[32];

	ArrayGetArray(market, skinId, marketSkin);
	ArrayGetArray(skins, marketSkin[MARKET_SKIN], skin);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_PURCHASE_CONFIRMATION",
		playerData[marketSkin[MARKET_OWNER]][NAME], skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], marketSkin[MARKET_PRICE]);

	new menu = menu_create(menuData, "market_buy_confirm_handle");

	formatex(itemData, charsmax(itemData), "\y%L", id, "CSGO_MENU_YES");
	menu_additem(menu, itemData, itemIds);

	formatex(itemData, charsmax(itemData), "\w%L^n", id, "CSGO_MENU_NO");
	menu_additem(menu, itemData);

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, itemData);

	menu_display(id, menu);

	return PLUGIN_CONTINUE;
}

public market_buy_confirm_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT || item) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemIds[16], skinIds[3], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemIds, charsmax(itemIds), _, _, itemCallback);

	explode_num(itemIds, '#', skinIds, sizeof(skinIds));

	new skinId = check_market_skin(skinIds[0], skinIds[1], skinIds[2]);

	if (skinId < 0) {
		market_menu(id);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PURCHASE_NO_SKIN");

		return PLUGIN_HANDLED;
	}

	new marketSkin[marketInfo];

	ArrayGetArray(market, skinId, marketSkin);

	// Custom (Gl): listing vlasnika koji nije na serveru se ne može kupiti
	// (refund je vec odradjen na disconnectu; ovo je zastita za brze klikove).
	if (!is_user_connected(marketSkin[MARKET_OWNER])) {
		market_menu(id);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PURCHASE_NO_SKIN");

		return PLUGIN_HANDLED;
	}

	if (playerData[id][MONEY] < marketSkin[MARKET_PRICE]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_NO_MONEY");

		return PLUGIN_HANDLED;
	}

	new skin[skinsInfo], Float:priceAfterCommision = floatround(marketSkin[MARKET_PRICE] * ((100.0 - marketCommision) / 100.0) * 100.0) / 100.0;

	// Custom (Gl): vlasnik je vec izgubio kopiju pri listingu — set_skin_price
	// je preko remove_skin uklonio i lokalno i DB; withdraw je vraca preko
	// add_skin. Zato se ovde NE sme ponovo remove_skin(owner): to bi dvostruko
	// skinulo kopiju (i obrisalo preostalu kod csgo_multiple_skins 1).
	ArrayDeleteItem(market, skinId);

	ArrayGetArray(skins, marketSkin[MARKET_SKIN], skin);

	playerData[marketSkin[MARKET_OWNER]][MONEY] += priceAfterCommision;
	playerData[id][MONEY] -= marketSkin[MARKET_PRICE];

	add_skin(id, marketSkin[MARKET_SKIN], skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PURCHASE_BOUGHT", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT]);

	client_print_color(marketSkin[MARKET_OWNER], marketSkin[MARKET_OWNER], "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PURCHASE_BOUGHT2", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], playerData[id][NAME]);
	client_print_color(marketSkin[MARKET_OWNER], marketSkin[MARKET_OWNER], "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PURCHASE_BOUGHT3", priceAfterCommision);

	log_to_file("csgo-sell.log", "Player %s sold skin %s (%s) to player %s for %.2f Euro", playerData[marketSkin[MARKET_OWNER]][NAME], skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], playerData[id][NAME], marketSkin[MARKET_PRICE]);

	return PLUGIN_CONTINUE;
}

public market_withdraw_skin(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id) || end) return PLUGIN_HANDLED;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");

		return PLUGIN_HANDLED;
	}

	new marketSkin[marketInfo], skin[skinsInfo], itemData[128], skinIds[16], skinsCounts = 0;

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_CORE_WITHDRAW_MENU");

	new menu = menu_create(itemData, "market_withdraw_skin_handle");

	for (new i = 0; i < ArraySize(market); i++) {
		ArrayGetArray(market, i, marketSkin);

		if (marketSkin[MARKET_OWNER] != id) continue;

		ArrayGetArray(skins, marketSkin[MARKET_SKIN], skin);

		formatex(skinIds, charsmax(skinIds), "%i#%i#%i", marketSkin[MARKET_ID], marketSkin[MARKET_SKIN], marketSkin[MARKET_OWNER]);

		formatex(itemData, charsmax(itemData), "%L", id, "CSGO_CORE_WITHDRAW_ITEM", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], skin[SKIN_RARITY], marketSkin[MARKET_PRICE]);

		menu_additem(menu, itemData, skinIds);

		skinsCounts++;
	}

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, itemData);

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, itemData);

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, itemData);

	if (!skinsCounts) {
		menu_destroy(menu);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_WITHDRAW_NONE");
	} else menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public market_withdraw_skin_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemIds[16], skinIds[3], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemIds, charsmax(itemIds), _, _, itemCallback);

	explode_num(itemIds, '#', skinIds, sizeof(skinIds));

	new skinId = check_market_skin(skinIds[0], skinIds[1], skinIds[2]);

	if (skinId < 0) {
		market_menu(id);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_WITHDRAW_NO_SKIN");

		return PLUGIN_HANDLED;
	}

	new marketSkin[marketInfo], skin[skinsInfo], menuData[512], itemData[32];

	ArrayGetArray(market, skinId, marketSkin);
	ArrayGetArray(skins, marketSkin[MARKET_SKIN], skin);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_WITHDRAW_CONFIRMATION",
		skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], marketSkin[MARKET_PRICE]);

	new menu = menu_create(menuData, "market_withdraw_confirm_handle");

	formatex(itemData, charsmax(itemData), "\y%L", id, "CSGO_MENU_YES");
	menu_additem(menu, itemData, itemIds);

	formatex(itemData, charsmax(itemData), "\w%L^n", id, "CSGO_MENU_NO");
	menu_additem(menu, itemData);

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, itemData);

	menu_display(id, menu);

	return PLUGIN_CONTINUE;
}

public market_withdraw_confirm_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT || item) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemIds[16], skinIds[3], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemIds, charsmax(itemIds), _, _, itemCallback);

	explode_num(itemIds, '#', skinIds, sizeof(skinIds));

	new skinId = check_market_skin(skinIds[0], skinIds[1], skinIds[2]);

	if (skinId < 0) {
		market_menu(id);

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_WITHDRAW_NO_SKIN");

		return PLUGIN_HANDLED;
	}

	new marketSkin[marketInfo], skin[skinsInfo];

	ArrayGetArray(market, skinId, marketSkin);
	ArrayGetArray(skins, marketSkin[MARKET_SKIN], skin);

	// Custom (Gl): withdraw vraca skin u DB (+1) I lokalno — pre je bio samo
	// lokalni povratak pa je DB ostajao umanjеn (skin se "materializovao").
	add_skin(id, marketSkin[MARKET_SKIN], skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

	ArrayDeleteItem(market, skinId);

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_PURCHASE_SUCCESS", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT]);

	return PLUGIN_CONTINUE;
}

