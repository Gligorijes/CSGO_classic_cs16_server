// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_trade — Offer & Confirmation Module
// Target offer review and two-sided confirmation menus.

// Offer review menu for the target
stock show_offer_menu(target)
{
	new initiator = find_session(target);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) return;

	new offerList[192], title[256];

	format_side_list(initiator, 1, offerList, charsmax(offerList));

	formatex(title, charsmax(title), "\yTRADE OFFER^n\w%s offers: %s", playerName[tradeSession[initiator][INITIATOR]], offerList);

	new menu = menu_create(title, "trade_offer_handle");

	if (tradeSession[initiator][TARGET_READY]) menu_additem(menu, "Change my items", "items");
	else menu_additem(menu, "Add my items", "items");

	menu_additem(menu, "Accept offer", "accept");
	menu_additem(menu, "Decline offer", "decline");

	menu_setprop(menu, MPROP_EXITNAME, "Close");
	menu_display(target, menu);
}

public trade_offer_handle(id, menu, item)
{
	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemData[16], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);
	menu_destroy(menu);

	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return PLUGIN_HANDLED;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) {
		cancel_trade_with(initiator);

		return PLUGIN_HANDLED;
	}

	if (equal(itemData, "items")) {
		show_builder(id);

		return PLUGIN_HANDLED;
	}

	if (equal(itemData, "decline")) {
		client_print_color(tradeSession[initiator][INITIATOR], tradeSession[initiator][INITIATOR], "%s %s declined the trade.", CHAT_PREFIX, playerName[id]);
		cancel_trade_with(id);

		return PLUGIN_HANDLED;
	}

	// Accept: when the offer contains items the target builds his own side first
	if (!tradeSession[initiator][TARGET_READY]) {
		client_print_color(id, id, "%s Add the items you want to offer, then press CONFIRM MY SIDE.", CHAT_PREFIX);
		show_builder(id);

		return PLUGIN_HANDLED;
	}

	tradeSession[initiator][TARGET_CONFIRMED] = true;

	if (tradeSession[initiator][INIT_CONFIRMED]) execute_trade(initiator);
	else {
		show_confirm_menu(tradeSession[initiator][INITIATOR]);
		show_confirm_menu(tradeSession[initiator][TARGET]);
	}

	return PLUGIN_HANDLED;
}

// Double confirmation menu for both sides
stock show_confirm_menu(id)
{
	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] != TRADE_CONFIRM) return;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) return;

	new side = side_of(id, initiator), other = side == 1 ? 2 : 1;
	new myList[192], otherList[192], status[16], title[256];

	format_side_list(initiator, side, myList, charsmax(myList));
	format_side_list(initiator, other, otherList, charsmax(otherList));

	if ((side == 1 && tradeSession[initiator][INIT_CONFIRMED]) || (side == 2 && tradeSession[initiator][TARGET_CONFIRMED])) copy(status, charsmax(status), "CONFIRMED");
	else copy(status, charsmax(status), "pending");

	formatex(title, charsmax(title), "\yTRADE CONFIRM^n\wYour side (%s): %s^nTheir side: %s", status, myList, otherList);

	new menu = menu_create(title, "trade_confirm_handle");

	menu_additem(menu, "CONFIRM TRADE", "confirm");
	menu_additem(menu, "Change my offer", "change");
	menu_additem(menu, "Cancel trade", "cancel");

	menu_setprop(menu, MPROP_EXITNAME, "Close");
	menu_display(id, menu);
}

public trade_confirm_handle(id, menu, item)
{
	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemData[16], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);
	menu_destroy(menu);

	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return PLUGIN_HANDLED;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) {
		cancel_trade_with(initiator);

		return PLUGIN_HANDLED;
	}

	new side = side_of(id, initiator);

	if (equal(itemData, "change")) {
		show_builder(id);

		return PLUGIN_HANDLED;
	}

	if (equal(itemData, "cancel")) {
		client_print_color(tradeSession[initiator][INITIATOR] == id ? tradeSession[initiator][TARGET] : tradeSession[initiator][INITIATOR], id,
			"%s %s cancelled the trade.", CHAT_PREFIX, playerName[id]);

		cancel_trade_with(id);

		return PLUGIN_HANDLED;
	}

	if (side == 1) tradeSession[initiator][INIT_CONFIRMED] = true;
	else tradeSession[initiator][TARGET_CONFIRMED] = true;

	if (tradeSession[initiator][INIT_CONFIRMED] && tradeSession[initiator][TARGET_CONFIRMED]) {
		execute_trade(initiator);

		return PLUGIN_HANDLED;
	}

	show_confirm_menu(tradeSession[initiator][INITIATOR]);
	show_confirm_menu(tradeSession[initiator][TARGET]);

	return PLUGIN_HANDLED;
}
