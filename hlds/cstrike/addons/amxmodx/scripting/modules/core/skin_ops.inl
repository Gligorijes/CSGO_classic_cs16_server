// csgo_core — Skin Ops Module
// Local inventory add/remove/equip helpers.

stock remove_skin(id, skinId, weapon[], skin[])
{
	if (!playerData[id][SKINS_LOADED]) return;

	new queryData[256], skinSafeName[64];

	mysql_escape_string(skin, skinSafeName, charsmax(skinSafeName));

	new bool:lastCopy = !change_local_skin(id, skinId);

	if (lastCopy) {
		switch (saveType) {
			case SAVE_NAME: formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_skins` WHERE name = ^"%s^" AND weapon = '%s' AND skin = '%s'", playerData[id][SAFE_NAME], weapon, skinSafeName);
			case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_skins` WHERE steamid = ^"%s^" AND weapon = '%s' AND skin = '%s'", playerData[id][STEAM_ID], weapon, skinSafeName);
		}
	} else {
		switch (saveType) {
			case SAVE_NAME: formatex(queryData, charsmax(queryData), "UPDATE `csgo_skins` SET count = count - 1, steamid = ^"%s^" WHERE name = ^"%s^" AND weapon = '%s' AND skin = '%s';", playerData[id][STEAM_ID], playerData[id][SAFE_NAME], weapon, skinSafeName);
			case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "UPDATE `csgo_skins` SET count = count - 1, name = ^"%s^" WHERE steamid = ^"%s^" AND weapon = '%s' AND skin = '%s';", playerData[id][SAFE_NAME], playerData[id][STEAM_ID], weapon, skinSafeName);
		}
	}

	// Custom (Gl): skini opremljenost samo kada je uklonjena POSLEDNJA kopija.
	// Dok igrac poseduje bar jednu kopiju, equipovani skin ostaje equipovan
	// (ranije je trade/sell gubio equip cim se prodala rezervna kopija).
	if (lastCopy && playerData[id][ACTIVE][get_weapon_id(weapon)] == skinId) {
		set_skin(id, weapon);

		remove_active_skin(id, weapon);
	}

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

stock remove_active_skin(id, weapon[])
{
	if (!playerData[id][SKINS_LOADED]) return;

	new queryData[256];

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_skins` WHERE name = ^"%s^" AND weapon = '%s ACTIVE';", playerData[id][SAFE_NAME], weapon);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_skins` WHERE steamid = ^"%s^" AND weapon = '%s ACTIVE';", playerData[id][STEAM_ID], weapon);
	}

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

stock add_skin(id, skinId, weapon[], skin[])
{
	if (!playerData[id][SKINS_LOADED] || (!multipleSkins && has_skin(id, skinId))) return;

	new queryData[256], skinSafeName[64];

	mysql_escape_string(skin, skinSafeName, charsmax(skinSafeName));

	formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_skins` (`name`, `steamid`, `weapon`, `skin`) VALUES (^"%s^", ^"%s^", '%s', '%s') ON DUPLICATE KEY UPDATE count = count + 1;", playerData[id][SAFE_NAME], playerData[id][STEAM_ID], weapon, skinSafeName);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);

	if (skinId > NONE) {
		change_local_skin(id, skinId, 1);

		if (playerData[id][ACTIVE][get_weapon_id(weapon)] == NONE) {
			set_skin(id, weapon, skin, skinId, 1);
		}
	}
}

stock set_skin(id, weapon[], skin[] = "", skinId = NONE, active = 0)
{
	if (skinId >= ArraySize(skins) || skinId < NONE) return;

	new weaponId = get_weapon_id(weapon);

	playerData[id][ACTIVE][weaponId] = skinId;

	if (playerData[id][TEMP][WEAPON] == weaponId) {
		reset_skin(id);
	}

	// Custom (Gl): ucitaj StatTrak kills za novi equipovani skin
	if (stTrakChance > 0 && playerData[id][SKINS_LOADED]) {
		static equippedSkin[skinsInfo];
		ArrayGetArray(skins, skinId, equippedSkin);

		if (is_stattrak_key(id, equippedSkin[SKIN_WEAPON_SHORT], equippedSkin[SKIN_NAME])) {
			// Ucitaj kills iz baze za ovaj skin
			new queryData[256], skinSafeName[64], weaponKey[32];
			mysql_escape_string(equippedSkin[SKIN_NAME], skinSafeName, charsmax(skinSafeName));
			copy(weaponKey, charsmax(weaponKey), equippedSkin[SKIN_WEAPON_SHORT]);

			switch (saveType) {
				case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT kills FROM `csgo_stattrak_skins` WHERE name = ^"%s^" AND weapon = '%s' AND skin = '%s';", playerData[id][SAFE_NAME], weaponKey, skinSafeName);
				case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT kills FROM `csgo_stattrak_skins` WHERE steamid = ^"%s^" AND weapon = '%s' AND skin = '%s';", playerData[id][STEAM_ID], weaponKey, skinSafeName);
			}

			new tempId[2];
			tempId[0] = id;
			tempId[1] = playerSession[id];
			SQL_ThreadQuery(sql, "load_stattrak_kills_handle", queryData, tempId, sizeof(tempId));
		} else {
			stattrakKills[id] = 0;
		}
	}

	if (active && playerData[id][SKINS_LOADED]) {
		new queryData[256], skinSafeName[64];

		mysql_escape_string(skin, skinSafeName, charsmax(skinSafeName));

		formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_skins` (`name`, `steamid`, `weapon`, `skin`) VALUES (^"%s^", ^"%s^", '%s ACTIVE', '%s');", playerData[id][SAFE_NAME], playerData[id][STEAM_ID], weapon, skinSafeName);

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	}
}

