// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_core — Connect Module
// Disconnect/connect hooks, refund helper and advertisement.

public client_disconnected(id)
{
	save_data(id, end ? 2 : 1);

	remove_task(id + TASK_AIM);
	remove_task(id + TASK_DATA);
	remove_task(id + TASK_SKINS);
	remove_task(id + TASK_AD);

	remove_seller(id);

	// Custom (Gl): market listingovi se refunduju u bazu kada vlasnik
	// izadje (skin ne sme da vise "u letu" bez vlasnika).
	refund_player_listings(id);
}

// Custom (Gl): vraca sve listinge igraca u bazu (direktno, bez lokalnog niza —
// igrac moze biti nepovezan/spremno u novom slou).
refund_player_listings(id)
{
	new marketSkin[marketInfo], name[64], steam[35];

	for (new i = ArraySize(market) - 1; i >= 0; i--)
	{
		ArrayGetArray(market, i, marketSkin);

		if (marketSkin[MARKET_OWNER] != id) continue;

		copy(name, charsmax(name), marketSkin[MARKET_OWNER_NAME]);
		copy(steam, charsmax(steam), marketSkin[MARKET_OWNER_STEAM]);

		refund_skin_to_db(name, steam, marketSkin[MARKET_WEAPON], marketSkin[MARKET_SKIN_NAME]);

		ArrayDeleteItem(market, i);
	}
}

stock refund_skin_to_db(name[], steam[], weapon[], skin[])
{
	new queryData[256], skinSafeName[64], weaponShort[32];

	mysql_escape_string(skin, skinSafeName, charsmax(skinSafeName));
	copy(weaponShort, charsmax(weaponShort), weapon);

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_skins` (`name`, `steamid`, `weapon`, `skin`) VALUES (^"%s^", ^"%s^", '%s', '%s') ON DUPLICATE KEY UPDATE count = count + 1;", name, steam, weaponShort, skinSafeName);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_skins` (`steamid`, `name`, `weapon`, `skin`) VALUES (^"%s^", ^"%s^", '%s', '%s') ON DUPLICATE KEY UPDATE count = count + 1;", steam, name, weaponShort, skinSafeName);
	}

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

public client_putinserver(id)
{
	// Custom (Gl): nova generacija sesije — svi stari async rezultati za ovaj
	// slot postaju nevazeci.
	playerSession[id]++;

	for (new i = 1; i <= CSW_P90; i++) playerData[id][ACTIVE][i] = NONE;

	playerData[id][MONEY] = 0.0;
	playerData[id][SKIN] = NONE;
	playerData[id][SUBMODEL] = 0;
	g_bNewAccount[id] = false;

	rem_bit(id, force);

	ArrayClear(playerSkins[id]);
	ArrayClear(stattrakSkins[id]);   // custom (Gl): ST lista se ponovo ucitava
	stTrakLoaded[id] = false;

	for (new i = SKINS_LOADED; i <= SKINS_BLOCKED; i++) playerData[id][i] = false;

	if (is_user_hltv(id) || is_user_bot(id)) return;

	get_user_authid(id, playerData[id][STEAM_ID], charsmax(playerData[][STEAM_ID]));
	get_user_name(id, playerData[id][NAME], charsmax(playerData[][NAME]));

	mysql_escape_string(playerData[id][NAME], playerData[id][SAFE_NAME], charsmax(playerData[][SAFE_NAME]));

	set_task(0.1, "load_data", id + TASK_DATA);
	set_task(0.1, "load_skins", id + TASK_SKINS);
	set_task(15.0, "show_advertisement", id + TASK_AD);
}

public show_advertisement(id)
{
	id -= TASK_AD;

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_CREATED", PLUGIN, VERSION, AUTHOR);
	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_HELP");
}

