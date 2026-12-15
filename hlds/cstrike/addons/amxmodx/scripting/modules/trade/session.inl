// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_trade — Session Module
// Session lookup and lifecycle helpers.

// Session helpers

// Returns the initiator slot of the session the player takes part in (0 = none)
stock find_session(id)
{
	for (new i = 1; i <= MAX_PLAYERS; i++) {
		if (!tradeSession[i][ACTIVE]) continue;
		if (tradeSession[i][INITIATOR] == id || tradeSession[i][TARGET] == id) return i;
	}

	return 0;
}

// Returns 1 when the player is the initiator of the session, 2 when the target
stock side_of(id, initiator)
{
	if (tradeSession[initiator][INITIATOR] == id) return 1;

	return 2;
}

// Skin array of the given side (1 = initiator, 2 = target)
stock Array:side_skins(initiator, side)
{
	if (side == 1) return sessionInitSkins[initiator];

	return sessionTargetSkins[initiator];
}

// Euro offer of the given side
stock Float:side_euro(initiator, side)
{
	if (side == 1) return tradeSession[initiator][INIT_EURO];

	return tradeSession[initiator][TARGET_EURO];
}

stock set_side_euro(initiator, side, Float:amount)
{
	if (side == 1) tradeSession[initiator][INIT_EURO] = amount;
	else tradeSession[initiator][TARGET_EURO] = amount;
}

stock reset_session(id)
{
	if (!tradeSession[id][ACTIVE]) return;

	ArrayClear(sessionInitSkins[id]);
	ArrayClear(sessionTargetSkins[id]);
	tradeSession[id][ACTIVE] = false;
	tradeSession[id][STATE] = TRADE_NONE;
	tradeSession[id][INITIATOR] = 0;
	tradeSession[id][TARGET] = 0;
}

// Any change of the offer invalidates the confirmations of both sides
stock invalidate_confirmations(initiator)
{
	tradeSession[initiator][INIT_CONFIRMED] = false;
	tradeSession[initiator][TARGET_CONFIRMED] = false;
}

// Cancels the session the player takes part in and notifies the other side
stock cancel_trade_with(id, left = 0)
{
	new initiator = find_session(id);

	if (!initiator) return;

	new initId = tradeSession[initiator][INITIATOR], targetId = tradeSession[initiator][TARGET], other = initId == id ? targetId : initId;

	if (is_user_connected(other)) client_print_color(other, other, "%s Trade with %s was cancelled.", CHAT_PREFIX, playerName[id]);

	log_to_file("csgo-trade.log", "Trade cancelled between %s and %s (%s).", playerName[initId], playerName[targetId], left ? "disconnect" : "cancel");

	reset_session(initiator);
}

stock clear_inventory(id)
{
	if (invIds[id]) ArrayClear(invIds[id]);
	if (invWeapons[id]) ArrayClear(invWeapons[id]);
	if (invNames[id]) ArrayClear(invNames[id]);
	if (invCounts[id]) ArrayClear(invCounts[id]);
}
