// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_core — Persistence Module
// Player data/skin load and save.

public load_data(id)
{
	if (!sqlConnected) {
		set_task(1.0, "load_data", id);

		return;
	}

	id -= TASK_DATA;

	new playerId[2], queryData[128];

	playerId[0] = id;
	playerId[1] = playerSession[id];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_data` WHERE `name` = ^"%s^" LIMIT 1;", playerData[id][SAFE_NAME]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_data` WHERE `steamid` = ^"%s^" LIMIT 1;", playerData[id][STEAM_ID]);
	}

	SQL_ThreadQuery(sql, "load_data_handle", queryData, playerId, sizeof(playerId));
}

public load_data_handle(failState, Handle:query, error[], errorNum, playerId[], dataSize)
{
	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO] SQL Error: %s (%d)", error, errorNum);

		return;
	}

	new id = playerId[0];

	// Custom (Gl): odbaci rezultat za napusten slot / novu sesiju.
	if (!is_user_connected(id) || id < 1 || id > MAX_PLAYERS || playerId[1] != playerSession[id]) return;

	if (SQL_MoreResults(query)) {
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "money"), playerData[id][MONEY]);

		if (SQL_ReadResult(query, SQL_FieldNameToNum(query, "exchange"))) playerData[id][EXCHANGE_BLOCKED] = true;
		if (SQL_ReadResult(query, SQL_FieldNameToNum(query, "menu"))) playerData[id][MENU_BLOCKED] = true;
		if (SQL_ReadResult(query, SQL_FieldNameToNum(query, "hud"))) playerData[id][HUD_BLOCKED] = true;
		if (SQL_ReadResult(query, SQL_FieldNameToNum(query, "skins"))) playerData[id][SKINS_BLOCKED] = true;
	} else {
		new queryData[256];

		formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_data` (`name`, `steamid`, `money`, `exchange`, `menu`, `hud`, `skins`, `online`) VALUES (^"%s^",^"%s^", '0', '0', '0', '0', '0', '0');",
			playerData[id][SAFE_NAME], playerData[id][STEAM_ID]);

		SQL_ThreadQuery(sql, "ignore_handle", queryData);

		// Custom (Gl): novi igrac - csgo_welcome plugin daje welcome pack
		// (5 EUR + 2 kutije + 2 kljuca + 50 scrap) nakon sto se svi moduli ucitaju.
		g_bNewAccount[id] = true;
	}

	playerData[id][DATA_LOADED] = true;

	save_data(id);
}

stock save_data(id, end = 0)
{
	if (!playerData[id][DATA_LOADED]) return;

	new queryData[256];

	switch (saveType) {
		case SAVE_NAME: {
			formatex(queryData, charsmax(queryData), "UPDATE `csgo_data` SET `money` = %f, `exchange` = %i, `menu` = %i,  `hud` = %i, `skins` = %i, `online` = %i, `steamid` = ^"%s^" WHERE `name` = ^"%s^";",
				playerData[id][MONEY], playerData[id][EXCHANGE_BLOCKED], playerData[id][MENU_BLOCKED], playerData[id][HUD_BLOCKED], playerData[id][SKINS_BLOCKED], end ? 0 : 1, playerData[id][STEAM_ID], playerData[id][SAFE_NAME]);
		}
		case SAVE_STEAM_ID: {
			formatex(queryData, charsmax(queryData), "UPDATE `csgo_data` SET `money` = %f, `exchange` = %i, `menu` = %i, `hud` = %i, `skins` = %i, `online` = %i, `name` = ^"%s^" WHERE `steamid` = ^"%s^";",
				playerData[id][MONEY], playerData[id][EXCHANGE_BLOCKED], playerData[id][MENU_BLOCKED], playerData[id][HUD_BLOCKED], playerData[id][SKINS_BLOCKED], end ? 0 : 1, playerData[id][SAFE_NAME], playerData[id][STEAM_ID]);
		}
	}

	switch (end) {
		case 0, 1: SQL_ThreadQuery(sql, "ignore_handle", queryData);
		case 2: {
			static error[128], errorNum, Handle:query;

			if (connection == Empty_Handle) return;

			query = SQL_PrepareQuery(connection, queryData);

			if (query == Empty_Handle) {
				log_to_file("csgo-error.log", "Save Query Nonthreaded failed: could not prepare query");

				return;
			}

			if (!SQL_Execute(query)) {
				errorNum = SQL_QueryError(query, error, charsmax(error));

				log_to_file("csgo-error.log", "Save Query Nonthreaded failed. [%d] %s", errorNum, error);

				SQL_FreeHandle(query);

				return;
			}

			SQL_FreeHandle(query);
		}
	}

	if (end) playerData[id][DATA_LOADED] = false;
}

public load_skins(id)
{
	if (!sqlConnected) {
		set_task(1.0, "load_skins", id);

		return;
	}

	id -= TASK_SKINS;

	new playerId[2], queryData[128];

	playerId[0] = id;
	playerId[1] = playerSession[id];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE `name` = ^"%s^";", playerData[id][SAFE_NAME]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE `steamid` = ^"%s^";", playerData[id][STEAM_ID]);
	}

	SQL_ThreadQuery(sql, "load_skins_handle", queryData, playerId, sizeof(playerId));
}

public load_skins_handle(failState, Handle:query, error[], errorNum, playerId[], dataSize)
{
	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO] SQL Error: %s (%d)", error, errorNum);

		return;
	}

	new id = playerId[0], skin[skinsInfo];

	// Custom (Gl): odbaci rezultat za napusten slot / novu sesiju.
	if (!is_user_connected(id) || id < 1 || id > MAX_PLAYERS || playerId[1] != playerSession[id]) return;

	while (SQL_MoreResults(query)) {
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "skin"), skin[SKIN_NAME], charsmax(skin[SKIN_NAME]));
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "weapon"), skin[SKIN_WEAPON_SHORT], charsmax(skin[SKIN_WEAPON_SHORT]));

		if (contain(skin[SKIN_WEAPON_SHORT], "ACTIVE") != NONE) {
			replace(skin[SKIN_WEAPON_SHORT], charsmax(skin[SKIN_WEAPON_SHORT]), " ACTIVE", "");

			set_skin(id, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME], get_skin_id(skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT]));
		} else {
			new skinId = get_skin_id(skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT]);

			if (skinId > NONE) {
				static playerSkin[playerSkinsInfo];

				playerSkin[SKIN_ID] = skinId;
				playerSkin[SKIN_COUNT] = SQL_ReadResult(query, SQL_FieldNameToNum(query, "count"));

				ArrayPushArray(playerSkins[id], playerSkin);
			}
		}

		SQL_NextRow(query);
	}

	playerData[id][SKINS_LOADED] = true;

	// custom (Gl): ucitaj listu StatTrak skinova za ovog igraca
	load_stattrak_skins(id);
}

load_stattrak_skins(id)
{
	new queryData[256], tempId[2];

	tempId[0] = id;
	tempId[1] = playerSession[id];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT weapon, skin FROM `csgo_stattrak_skins` WHERE name = ^"%s^";", playerData[id][SAFE_NAME]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT weapon, skin FROM `csgo_stattrak_skins` WHERE steamid = ^"%s^";", playerData[id][STEAM_ID]);
	}

	ArrayClear(stattrakSkins[id]);
	stTrakLoaded[id] = false;

	SQL_ThreadQuery(sql, "load_stattrak_handle", queryData, tempId, sizeof(tempId));
}

public load_stattrak_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	new id = tempId[0];

	// custom (Gl): async stize i posle disconnecta — ne upisuj u tud slot
	if (!is_user_connected(id) || id < 1 || id > MAX_PLAYERS || tempId[1] != playerSession[id]) return;

	stTrakLoaded[id] = true;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO] StatTrak list error: %s (%d)", error, errorNum);

		return;
	}

	new weapon[35], skin[64], key[128];

	while (SQL_MoreResults(query)) {
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "weapon"), weapon, charsmax(weapon));
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "skin"), skin, charsmax(skin));

		formatex(key, charsmax(key), "%s|%s", weapon, skin);
		ArrayPushString(stattrakSkins[id], key);

		SQL_NextRow(query);
	}
}

mark_stattrak_skin(id, weapon[], skin[])
{
	if (!is_user_connected(id)) return;

	new queryData[256], skinSafeName[64], weaponShort[35];

	mysql_escape_string(skin, skinSafeName, charsmax(skinSafeName));
	copy(weaponShort, charsmax(weaponShort), weapon);

	formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_stattrak_skins` (`name`, `steamid`, `weapon`, `skin`) VALUES (^"%s^", ^"%s^", '%s', '%s');", playerData[id][SAFE_NAME], playerData[id][STEAM_ID], weaponShort, skinSafeName);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);

	new key[128];

	formatex(key, charsmax(key), "%s|%s", weaponShort, skinSafeName);
	ArrayPushString(stattrakSkins[id], key);
}

bool:is_stattrak_key(id, weapon[], skin[])
{
	new key[128];

	formatex(key, charsmax(key), "%s|%s", weapon, skin);

	for (new i = 0; i < ArraySize(stattrakSkins[id]); i++) {
		new existing[128];

		ArrayGetString(stattrakSkins[id], i, existing, charsmax(existing));

		if (equal(key, existing)) return true;
	}

	return false;
}

public _csgo_is_skin_stattrak(id)
{
	if (!is_user_connected(id) || !stTrakLoaded[id] || !playerData[id][SKINS_LOADED]) return 0;

	new skinId = playerData[id][ACTIVE][playerData[id][TEMP][WEAPON]];

	if (skinId <= NONE) return 0;

	static skin[skinsInfo];

	ArrayGetArray(skins, skinId, skin);

	return is_stattrak_key(id, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]) ? 1 : 0;
}

// Custom (Gl): kill count za equipovani StatTrak skin
public _csgo_get_equipped_stattrak(id)
{
	if (!is_user_connected(id) || !stTrakLoaded[id] || !playerData[id][SKINS_LOADED]) return -1;

	new skinId = playerData[id][ACTIVE][playerData[id][TEMP][WEAPON]];

	if (skinId <= NONE) return -1;

	static skin[skinsInfo];

	ArrayGetArray(skins, skinId, skin);

	if (!is_stattrak_key(id, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME])) return -1;

	return stattrakKills[id];
}

// Custom (Gl): daje konkretan skin po ID-iju (za cases/craft/trade module)
public _csgo_give_skin(id, skinId)
{
	if (!is_user_connected(id) || !playerData[id][SKINS_LOADED] || skinId < 0 || skinId >= ArraySize(skins)) return 0;

	if (!multipleSkins && has_skin(id, skinId)) return 0;

	static skin[skinsInfo];

	ArrayGetArray(skins, skinId, skin);

	add_skin(id, skinId, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

	return 1;
}

// Custom (Gl): uklanja jedan skin iz inventara (craft/trade-up/sell)
public _csgo_remove_skin(id, skinId)
{
	if (!is_user_connected(id) || !playerData[id][SKINS_LOADED]
		|| skinId < 0 || skinId >= ArraySize(skins)) return 0;

	if (has_skin(id, skinId, 1) == NONE) return 0;

	static skin[skinsInfo];
	ArrayGetArray(skins, skinId, skin);

	remove_skin(id, skinId, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);
	return 1;
}

// Custom (Gl): oznacava (weapon, skin) kao StatTrak u bazi + memoriji
public _csgo_mark_skin_stattrak(id, skinId)
{
	if (!is_user_connected(id) || !stTrakLoaded[id] || skinId < 0 || skinId >= ArraySize(skins)) return 0;

	static skin[skinsInfo];

	ArrayGetArray(skins, skinId, skin);

	mark_stattrak_skin(id, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

	return 1;
}

// Custom (Gl): broj skinova koje igrac poseduje (za /inv i trade menije)
public _csgo_get_owned_skin_count(id)
{
	if (!is_user_connected(id) || !playerData[id][SKINS_LOADED]) return 0;

	return ArraySize(playerSkins[id]);
}

// Custom (Gl): broj kopija konkretnog skina (za craft/trade-up proveru pre uklanjanja)
public _csgo_get_skin_count(id, skinId)
{
	if (!is_user_connected(id) || !playerData[id][SKINS_LOADED]) return 0;
	new idx = has_skin(id, skinId, 1);
	if (idx == NONE) return 0;
	new playerSkin[playerSkinsInfo];
	ArrayGetArray(playerSkins[id], idx, playerSkin);
	return playerSkin[SKIN_COUNT];
}

// Custom (Gl): opremi skin (isti redosled kao choose_skin handler u core-u)
public _csgo_equip_skin(id, skinId)
{
	if (!is_user_connected(id) || !playerData[id][SKINS_LOADED] || skinId < 0 || skinId >= ArraySize(skins)) return 0;

	if (has_skin(id, skinId, 1) == NONE) return 0;

	static skin[skinsInfo];
	ArrayGetArray(skins, skinId, skin);

	// Vec opremljen — ne diraj bazu (izbegava race DELETE/INSERT).
	if (playerData[id][ACTIVE][get_weapon_id(skin[SKIN_WEAPON_SHORT])] == skinId)
		return 1;

	remove_active_skin(id, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);
	set_skin(id, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME], skinId, 1);

	return 1;
}

// Custom (Gl): session-only default noz (team knives). Ne upisuje se u bazu i
// ne ulazi u playerSkins (igrac ga ne "poseduje"), pa se ne moze prodati,
// trejdovati, craftovati niti ponovo farmovati kroz give_skin. Vraca 1 ako je
// primenjen (ili je vec bio aktivan), 0 ako podaci jos nisu ucitani / skin
// nije noz.
public _csgo_apply_default_knife(id, skinId)
{
	if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id) || !playerData[id][SKINS_LOADED]) return 0;
	if (skinId < 0 || skinId >= ArraySize(skins)) return 0;

	static skin[skinsInfo];
	ArrayGetArray(skins, skinId, skin);

	if (!is_skin_knife(skin[SKIN_WEAPON_SHORT])) return 0;

	if (playerData[id][ACTIVE][CSW_KNIFE] == skinId) return 1;

	playerData[id][ACTIVE][CSW_KNIFE] = skinId;

	if (playerData[id][TEMP][WEAPON] == CSW_KNIFE) {
		reset_skin(id);
	}

	return 1;
}

public ignore_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	if (failState) {
		if (failState == TQUERY_CONNECT_FAILED) {
			log_to_file("csgo-error.log", "[CS:GO] Could not connect to SQL database. [%d] %s", errorNum, error);
		} else if (failState == TQUERY_QUERY_FAILED) {
			log_to_file("csgo-error.log", "[CS:GO] Query failed. [%d] %s", errorNum, error);
		}
	}

	return PLUGIN_CONTINUE;
}
