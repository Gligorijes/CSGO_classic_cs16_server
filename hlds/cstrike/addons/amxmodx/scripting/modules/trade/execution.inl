// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_trade — Execution Module
// Atomic commit, verification and post-commit presentation.

// Execution

stock execute_trade(initiator)
{
	if (!tradeSession[initiator][ACTIVE] || tradeSession[initiator][EXECUTING]) return;

	// The executing flag makes a double execution impossible
	tradeSession[initiator][EXECUTING] = true;
	tradeSession[initiator][STATE] = TRADE_EXECUTING;

	new initId = tradeSession[initiator][INITIATOR], targetId = tradeSession[initiator][TARGET];

	if (!is_user_connected(initId) || !is_user_connected(targetId)) {
		trade_abort(initiator, "a player disconnected before execution");

		return;
	}

	if (!sqlConnected) {
		trade_abort(initiator, "database is not connected");

		return;
	}

	new queryData[512], data[3];

	data[0] = initiator;
	data[1] = playerSession[initId];
	data[2] = playerSession[targetId];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE `name` = ^"%s^" OR `name` = ^"%s^";", playerSafeName[initId], playerSafeName[targetId]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE `steamid` = ^"%s^" OR `steamid` = ^"%s^";", playerSteamId[initId], playerSteamId[targetId]);
	}

	client_print_color(initId, initId, "%s Verifying the trade...", CHAT_PREFIX);
	client_print_color(targetId, targetId, "%s Verifying the trade...", CHAT_PREFIX);

	SQL_ThreadQuery(sql, "verify_trade_handle", queryData, data, sizeof(data));
}

public verify_trade_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	new initiator = data[0];

	// Async handler can arrive after the player left / slot reused
	if (initiator < 1 || initiator > MAX_PLAYERS || !is_user_connected(initiator) || data[1] != playerSession[initiator]) return;

	if (failState) {
		log_to_file("csgo-trade.log", "[CS:GO Trade] Verification query failed: %s (%d)", error, errorNum);
		trade_abort(initiator, "database error during verification");

		return;
	}

	new initId = tradeSession[initiator][INITIATOR], targetId = tradeSession[initiator][TARGET];

	if (!tradeSession[initiator][ACTIVE] || tradeSession[initiator][STATE] != TRADE_EXECUTING) return;

	if (!is_user_connected(initId) || !is_user_connected(targetId) || playerSession[initId] != data[1] || playerSession[targetId] != data[2]) {
		trade_abort(initiator, "a player disconnected during verification");

		return;
	}

	// Aggregate only the offered (skin, owner) pairs from the re-verification result
	new aggSkin[MAX_OFFER_AGG], aggOwner[MAX_OFFER_AGG], aggCount[MAX_OFFER_AGG], aggTotal;
	new rowWeapon[32], rowSkin[64], rowCount, rowSkinId, rowOwner, Array:initSkins = sessionInitSkins[initiator], Array:targetSkins = sessionTargetSkins[initiator];
	new initSkinsSize = ArraySize(initSkins), targetSkinsSize = ArraySize(targetSkins);

	while (SQL_MoreResults(query)) {
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "weapon"), rowWeapon, charsmax(rowWeapon));
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "skin"), rowSkin, charsmax(rowSkin));
		rowCount = SQL_ReadResult(query, SQL_FieldNameToNum(query, "count"));

		rowOwner = 0;

		if (saveType == SAVE_STEAM_ID) {
			new rowSteamId[35];

			SQL_ReadResult(query, SQL_FieldNameToNum(query, "steamid"), rowSteamId, charsmax(rowSteamId));

			if (equal(rowSteamId, playerSteamId[initId])) rowOwner = initId;
			else if (equal(rowSteamId, playerSteamId[targetId])) rowOwner = targetId;
		} else {
			new rowName[64];

			SQL_ReadResult(query, SQL_FieldNameToNum(query, "name"), rowName, charsmax(rowName));

			if (equal(rowName, playerSafeName[initId]) && !equal(rowName, playerSafeName[targetId])) rowOwner = initId;
			else if (equal(rowName, playerSafeName[targetId]) && !equal(rowName, playerSafeName[initId])) rowOwner = targetId;
			else if (equal(rowName, playerSafeName[initId]) && equal(rowName, playerSafeName[targetId])) rowOwner = initId;
		}

		SQL_NextRow(query);

		if (contain(rowWeapon, "ACTIVE") != -1) continue;

		if (rowCount < 1) rowCount = 1;

		rowSkinId = find_skin_id(rowWeapon, rowSkin);

		if (rowSkinId == SKIN_INVALID) continue;

		// Only rows that are actually offered by one of the sides matter
		new offered = (rowOwner == initId && skin_offered_count(initSkins, rowSkinId)) || (rowOwner == targetId && skin_offered_count(targetSkins, rowSkinId));

		if (!offered) continue;

		new slot = -1;

		for (new i = 0; i < aggTotal; i++) {
			if (aggSkin[i] == rowSkinId && aggOwner[i] == rowOwner) {
				slot = i;
				break;
			}
		}

		if (slot == -1) {
			if (aggTotal >= MAX_OFFER_AGG) {
				trade_abort(initiator, "too many skins to verify at once");

				return;
			}

			slot = aggTotal;
			aggSkin[slot] = rowSkinId;
			aggOwner[slot] = rowOwner;
			aggCount[slot] = 0;
			aggTotal++;
		}

		aggCount[slot] += rowCount;
	}

	new bool:verified = true, reason[128];

	// Re-verify that each side still owns every offered skin
	for (new i = 0; i < initSkinsSize; i++) {
		new skinId = ArrayGetCell(initSkins, i), needed = skin_offered_count(initSkins, skinId), owned = 0;

		for (new j = 0; j < aggTotal; j++) {
			if (aggSkin[j] == skinId && aggOwner[j] == initId) owned += aggCount[j];
		}

		if (owned < needed) {
			verified = false;
			formatex(reason, charsmax(reason), "%s does not own one of the offered skins anymore", playerName[initId]);
			break;
		}

		if (!multipleSkins) {
			for (new j = 0; j < aggTotal; j++) {
				if (aggSkin[j] == skinId && aggOwner[j] == targetId) {
					verified = false;
					formatex(reason, charsmax(reason), "%s already owns a copy of the offered skin and multiple skins are disabled", playerName[targetId]);
					break;
				}
			}
		}

		if (!verified) break;
	}

	if (verified) {
		for (new i = 0; i < targetSkinsSize; i++) {
			new skinId = ArrayGetCell(targetSkins, i), needed = skin_offered_count(targetSkins, skinId), owned = 0;

			for (new j = 0; j < aggTotal; j++) {
				if (aggSkin[j] == skinId && aggOwner[j] == targetId) owned += aggCount[j];
			}

			if (owned < needed) {
				verified = false;
				formatex(reason, charsmax(reason), "%s does not own one of the offered skins anymore", playerName[targetId]);
				break;
			}

			if (!multipleSkins) {
				for (new j = 0; j < aggTotal; j++) {
					if (aggSkin[j] == skinId && aggOwner[j] == initId) {
						verified = false;
						formatex(reason, charsmax(reason), "%s already owns a copy of the offered skin and multiple skins are disabled", playerName[initId]);
						break;
					}
				}
			}

			if (!verified) break;
		}
	}

	// Re-verify the euro balances of both sides
	if (verified && tradeSession[initiator][INIT_EURO] > csgo_get_money(initId) + 0.001) {
		verified = false;
		formatex(reason, charsmax(reason), "%s does not have enough euro", playerName[initId]);
	}

	if (verified && tradeSession[initiator][TARGET_EURO] > csgo_get_money(targetId) + 0.001) {
		verified = false;
		formatex(reason, charsmax(reason), "%s does not have enough euro", playerName[targetId]);
	}

	if (!verified) {
		log_to_file("csgo-trade.log", "Trade between %s and %s aborted: %s.", playerName[initId], playerName[targetId], reason);
		trade_abort(initiator, reason);

		return;
	}

	apply_trade(initiator);
}

// Convert local skinMap ID -> core skin index
stock local_to_core_skin(localSkinId)
{
	if (localSkinId < 0 || localSkinId >= skinMapCount) return -1;
	return csgo_find_skin(skinMapWeapon[localSkinId], skinMapName[localSkinId]);
}

// Counts how many copies of a skin are present in an offer list (list stores
// one entry per copy, so duplicates are meaningful).
stock count_offered_copies(const offer[], offerSize, skinId)
{
	new copies = 0;

	for (new i = 0; i < offerSize; i++) {
		if (offer[i] == skinId) copies++;
	}

	return copies;
}

// Applies the trade atomically. All verification, inventory moves, money
// moves and the idempotency ledger entry are performed by csgo_core in a
// single SQL transaction (csgo_trade_commit). The trade plugin never mutates
// items or money itself, so a partial trade is impossible.
stock apply_trade(initiator)
{
	new initId = tradeSession[initiator][INITIATOR], targetId = tradeSession[initiator][TARGET];
	new Array:initSkins = sessionInitSkins[initiator], Array:targetSkins = sessionTargetSkins[initiator];
	new initSkinsSize = ArraySize(initSkins), targetSkinsSize = ArraySize(targetSkins);
	new failureReason[128];

	failureReason[0] = EOS;

	if (initSkinsSize > MAX_OFFER_AGG || targetSkinsSize > MAX_OFFER_AGG) {
		trade_abort(initiator, "too many skins to trade at once");

		return;
	}

	// 1) Resolve local skin IDs to core IDs (and fail before touching anything)
	new initCore[MAX_OFFER_AGG], targetCore[MAX_OFFER_AGG];

	for (new i = 0; i < initSkinsSize; i++) {
		initCore[i] = local_to_core_skin(ArrayGetCell(initSkins, i));

		if (initCore[i] < 0) {
			formatex(failureReason, charsmax(failureReason), "invalid skin offered by %s", playerName[initId]);
			break;
		}
	}

	for (new i = 0; i < targetSkinsSize && !failureReason[0]; i++) {
		targetCore[i] = local_to_core_skin(ArrayGetCell(targetSkins, i));

		if (targetCore[i] < 0) {
			formatex(failureReason, charsmax(failureReason), "invalid skin offered by %s", playerName[targetId]);
			break;
		}
	}

	if (failureReason[0]) {
		trade_abort(initiator, failureReason);

		return;
	}

	// 2) Serialize both offers into comma separated core skin ID lists.
	new initCsv[512], targetCsv[512], tempId[16];

	initCsv[0] = EOS;
	targetCsv[0] = EOS;

	for (new i = 0; i < initSkinsSize; i++) {
		formatex(tempId, charsmax(tempId), "%d", initCore[i]);

		if (i) add(initCsv, charsmax(initCsv), ",");

		add(initCsv, charsmax(initCsv), tempId);
	}

	for (new i = 0; i < targetSkinsSize; i++) {
		formatex(tempId, charsmax(tempId), "%d", targetCore[i]);

		if (i) add(targetCsv, charsmax(targetCsv), ",");

		add(targetCsv, charsmax(targetCsv), tempId);
	}

	// 3) Unique idempotency key for this trade attempt.
	new tradeKey[96];
	formatex(tradeKey, charsmax(tradeKey), "%s|%s|%d|%d", playerSteamId[initId], playerSteamId[targetId], get_systime(), random_num(100000, 999999));

	new Float:initEuro = tradeSession[initiator][INIT_EURO], Float:targetEuro = tradeSession[initiator][TARGET_EURO], error[192];

	// 4) Core-owned atomic commit (transaction + row locks + ledger).
	if (!csgo_trade_commit(initId, targetId, playerSteamId[initId], playerSteamId[targetId], playerName[initId], playerName[targetId],
		initCsv, targetCsv, initEuro, targetEuro, tradeKey, error, charsmax(error))) {

		log_to_file("csgo-trade.log", "Trade between %s and %s aborted by atomic commit: %s (key %s, items %s vs %s).",
			playerName[initId], playerName[targetId], error, tradeKey, initCsv, targetCsv);

		trade_abort(initiator, error[0] ? error : "database rejected the trade");

		return;
	}

	new initList[192], targetList[192];

	format_side_list(initiator, 1, initList, charsmax(initList));
	format_side_list(initiator, 2, targetList, charsmax(targetList));

	client_print_color(initId, initId, "%s Trade completed! You gave: %s + %.2f %s - you received: %s + %.2f %s.", CHAT_PREFIX, initList, initEuro, CURRENCY_SYMBOL, targetList, targetEuro, CURRENCY_SYMBOL);
	client_print_color(targetId, targetId, "%s Trade completed! You gave: %s + %.2f %s - you received: %s + %.2f %s.", CHAT_PREFIX, targetList, targetEuro, CURRENCY_SYMBOL, initList, initEuro, CURRENCY_SYMBOL);

	log_to_file("csgo-trade.log", "TRADE EXECUTED: %s (%s) gave %s + %.2f EUR to %s (%s) and received %s + %.2f EUR. Key: %s",
		playerName[initId], playerSteamId[initId], initList, initEuro, playerName[targetId], playerSteamId[targetId], targetList, targetEuro, tradeKey);

	reset_session(initiator);
}

// Aborts the trade with a reason, notifies both players and logs it
stock trade_abort(initiator, const reason[])
{
	if (!tradeSession[initiator][ACTIVE]) return;

	new initId = tradeSession[initiator][INITIATOR], targetId = tradeSession[initiator][TARGET];

	log_to_file("csgo-trade.log", "Trade between %s and %s aborted: %s.", playerName[initId], playerName[targetId], reason);

	if (is_user_connected(initId)) client_print_color(initId, initId, "%s Trade aborted: %s.", CHAT_PREFIX, reason);
	if (is_user_connected(targetId)) client_print_color(targetId, targetId, "%s Trade aborted: %s.", CHAT_PREFIX, reason);

	reset_session(initiator);
}

// Formatting helpers

// Counts how many times a skin id is offered on the given side
stock skin_offered_count(Array:skins, skinId)
{
	new count;

	for (new i = 0; i < ArraySize(skins); i++) {
		if (ArrayGetCell(skins, i) == skinId) count++;
	}

	return count;
}

// Formats the offer of one side as "Skin Name x2, Skin Name, 100.00 EUR"
stock format_side_list(initiator, side, buffer[], len)
{
	new Array:skins = side_skins(initiator, side), skinsSize = ArraySize(skins);
	new Float:euro = side_euro(initiator, side);

	buffer[0] = EOS;

	new bool:used[MAX_TRADE_ITEMS], skinName[64], skinWeapon[32], itemText[160];

	for (new i = 0; i < skinsSize && i < MAX_TRADE_ITEMS; i++) {
		if (used[i]) continue;

		new skinId = ArrayGetCell(skins, i), count = 1;

		for (new j = i + 1; j < skinsSize && j < MAX_TRADE_ITEMS; j++) {
			if (ArrayGetCell(skins, j) == skinId) {
				count++;
				used[j] = true;
			}
		}

		get_skin_info(skinId, skinName, charsmax(skinName), skinWeapon, charsmax(skinWeapon));

		if (count > 1) formatex(itemText, charsmax(itemText), "%s x%d", skinName, count);
		else formatex(itemText, charsmax(itemText), "%s", skinName);

		if (buffer[0]) format(buffer, len, "%s, %s", buffer, itemText);
		else copy(buffer, len, itemText);
	}

	if (euro >= 0.01) {
		formatex(itemText, charsmax(itemText), "%.2f EUR", euro);

		if (buffer[0]) format(buffer, len, "%s + %s", buffer, itemText);
		else copy(buffer, len, itemText);
	}

	if (!buffer[0]) copy(buffer, len, "nothing");
}
