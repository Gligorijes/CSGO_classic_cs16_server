// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_core — Helpers II Module
// Skin info lookups, market helpers and utilities.

// Custom (Gl): callback za ucitavanje StatTrak kills
public load_stattrak_kills_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	new id = tempId[0];

	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || tempId[1] != playerSession[id]) return;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO] StatTrak kills load error: %s (%d)", error, errorNum);
		stattrakKills[id] = 0;
		return;
	}

	if (SQL_MoreResults(query)) {
		stattrakKills[id] = SQL_ReadResult(query, 0);
	} else {
		stattrakKills[id] = 0;
	}
}

stock get_skin_id(const name[], const weapon[])
{
	static skin[skinsInfo];

	for (new i = 0; i < ArraySize(skins); i++) {
		ArrayGetArray(skins, i, skin);

		if (equal(name, skin[SKIN_NAME]) && equal(weapon, skin[SKIN_WEAPON_SHORT])) {
			return i;
		}
	}

	return NONE;
}

stock get_skin_info(skinId, info, dataReturn[] = "", dataLength = 0)
{
	static skin[skinsInfo];

	ArrayGetArray(skins, skinId, skin);

	if (info == SKIN_NAME || SKIN_WEAPON_SHORT || info == SKIN_WEAPON || info == SKIN_MODEL) {
		copy(dataReturn, dataLength, skin[info]);

		return 0;
	}

	return skin[info];
}

stock get_player_skin_info(id, skinId, info)
{
	static playerSkin[playerSkinsInfo];

	ArrayGetArray(playerSkins[id], skinId, playerSkin);

	return playerSkin[info];
}

stock get_market_skins(id)
{
	if (!is_user_connected(id)) return 0;

	new marketSkin[marketInfo], amount = 0;

	for (new i = 0; i < ArraySize(market); i++) {
		ArrayGetArray(market, i, marketSkin);

		if (marketSkin[MARKET_OWNER] == id) amount++;
	}

	return amount;
}

stock check_market_skin(marketId, skinId, ownerId)
{
	static marketSkin[marketInfo];

	for (new i = 0; i < ArraySize(market); i++) {
		ArrayGetArray(market, i, marketSkin);

		if (marketSkin[MARKET_ID] == marketId && marketSkin[MARKET_SKIN] == skinId && marketSkin[MARKET_OWNER] == ownerId) {
			return i;
		}
	}

	return NONE;
}

stock remove_seller(id)
{
	static marketSkin[marketInfo];

	for (new i = 0; i < ArraySize(market); i++) {
		ArrayGetArray(market, i, marketSkin);

		if (marketSkin[MARKET_OWNER] == id) {
			ArrayDeleteItem(market, i);

			i -= 1;
		}
	}
}

stock fm_get_user_aiming_ent(id, const className[])
{
	if (!pev_valid(id) || !is_user_alive(id)) return 0;

	new Float:origin[3];

	fm_get_aim_origin(id, origin);

	new ent = -1, tempClass[32];

	while ((ent = engfunc(EngFunc_FindEntityInSphere, ent, origin, 0.005))) {
		if (!pev_valid(ent)) continue;

		pev(ent, pev_classname, tempClass, charsmax(tempClass));

		if (equali(className, tempClass)) return ent;
	}

	return 0;
}

stock explode_num(const string[], const character, output[], const maxParts)
{
	new currentPart = 0, stringLength = strlen(string), currentLength = 0, number[32];

	do {
		currentLength += (1 + copyc(number, charsmax(number), string[currentLength], character));

		output[currentPart++] = str_to_num(number);
	} while (currentLength < stringLength && currentPart < maxParts);
}
