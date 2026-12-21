// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_core — Helpers Module
// Weapon skin names, chances, ownership lookups.

stock get_weapon_skin_name(id, ent, dataReturn[], dataLength, weapon = 0, check = 0)
{
	static ownerName[32], weaponName[32], defaultName[32];

	formatex(defaultName, charsmax(defaultName), "%L", id, "CSGO_CORE_DEFAULT");

	if (is_valid_ent(ent)) {
		new weaponOwner = entity_get_int(ent, FIELD_PLAYER);

		if (is_user_connected(weaponOwner) && !is_user_hltv(weaponOwner) && !is_user_bot(weaponOwner)) {
			new weaponSkin = entity_get_int(ent, FIELD_SKIN);

			if (weaponSkin > NONE) {
				get_skin_info(weaponSkin, SKIN_NAME, dataReturn, dataLength);
			} else {
				copy(dataReturn, dataLength, defaultName);
			}

			if (check && weaponOwner != id) {
				get_user_name(weaponOwner, ownerName, charsmax(ownerName));

				format(dataReturn, dataLength, "%s (%s)", dataReturn, ownerName);

				return true;
			}
		}

		if (weapon) {
			get_weaponname(weapon, weaponName, charsmax(weaponName));

			strtoupper(weaponName);

			if (equal(dataReturn, defaultName) || !dataReturn[0]) {
				formatex(dataReturn, dataLength, weaponName[7]);
			} else if (!is_skin_m4a4(dataReturn)) {
				format(dataReturn, dataLength, "%s | %s", weaponName[7], dataReturn);
			}
		}
	}

	return false;
}

stock Float:get_multiplier(id, target = 0)
{
	if (is_user_bot(target)) return botMultiplier;
	else if (csgo_get_user_svip(id)) return svipMultiplier;
	else if (csgo_get_user_vip(id)) return vipMultiplier;
	else return 1.0;
}

stock get_weapon_skins_count(id, weapon[], action = 0)
{
	new skin[skinsInfo], allName[32], weaponSkinsCount = 0;

	formatex(allName, charsmax(allName), "%L", id, "CSGO_CORE_ALL");

	for (new i = 0; i < ArraySize(skins); i++) {
		ArrayGetArray(skins, i, skin);

		if (action == CHANCE && skin[SKIN_RARITY] == RARITY_IMMORTAL) continue;

		if (weapon_group_matches(weapon, skin[SKIN_WEAPON], skin[SKIN_WEAPON_SHORT]) || equal(weapon, allName)) {
			weaponSkinsCount += action == CHANCE ? get_skin_chance(skin[SKIN_RARITY]) : 1;
		}
	}

	return weaponSkinsCount;
}

stock get_missing_weapon_skins_count(id, weapon[], action = 0)
{
	new skin[skinsInfo], marketSkin[marketInfo], allName[32], playerSkinsCount = 0, skinId;

	formatex(allName, charsmax(allName), "%L", id, "CSGO_CORE_ALL");

	for (new i = 0; i < ArraySize(playerSkins[id]); i++) {
		skinId = get_player_skin_info(id, i, SKIN_ID);

		ArrayGetArray(skins, skinId, skin);

		if (action == CHANCE && skin[SKIN_RARITY] == RARITY_IMMORTAL) continue;

		if (weapon_group_matches(weapon, skin[SKIN_WEAPON], skin[SKIN_WEAPON_SHORT]) || equal(weapon, allName)) {
			playerSkinsCount += action == CHANCE ? get_skin_chance(skin[SKIN_RARITY]) : 1;
		}
	}

	for (new i = 0; i < ArraySize(market); i++) {
		ArrayGetArray(market, i, marketSkin);

		if (marketSkin[MARKET_OWNER] == id) {
			ArrayGetArray(skins, marketSkin[MARKET_SKIN], skin);

			if (action == CHANCE && skin[SKIN_RARITY] == RARITY_IMMORTAL) continue;

			if (weapon_group_matches(weapon, skin[SKIN_WEAPON], skin[SKIN_WEAPON_SHORT]) || equal(weapon, allName)) {
				playerSkinsCount += action == CHANCE ? get_skin_chance(skin[SKIN_RARITY]) : 1;
			}
		}
	}

	return get_weapon_skins_count(id, weapon, action) - playerSkinsCount;
}

stock get_skin_chance(rarity)
{
	return power(2, RARITY_EXCEEDINGLY_RARE - rarity);
}

stock get_weapon_id(const weapon[])
{
	if (is_skin_knife(weapon)) {
		return CSW_KNIFE;
	}

	if (is_skin_m4a4(weapon)) {
		return CSW_M4A1;
	}

	new weaponName[32];

	format(weaponName, charsmax(weaponName), "weapon_%s", weapon);

	strtolower(weaponName);

	return get_weaponid(weaponName);
}

stock is_skin_m4a4(const skinName[])
{
	return containi(skinName, M4A4) != -1;
}

stock is_skin_knife(const skinName[])
{
	return containi(skinName, KNIFE) != -1;
}

// LAN UX 2026-12-21: svi nozevi (KNIFE, KNIFE_BAYONET, ... KNIFE_URSUS) su
// spojeni u jednu "KNIFE" grupu u menijima; M4A4 ima svoj SKIN_WEAPON.
stock weapon_group_matches(const weapon[], const skinWeapon[], const skinWeaponShort[])
{
	if (is_skin_knife(weapon)) return equal(skinWeaponShort, KNIFE) ? 1 : 0;

	return equali(weapon, skinWeapon) ? 1 : 0;
}

stock count_owned_weapon_skins(id, const weapon[])
{
	new skin[skinsInfo], owned = 0;

	for (new i = 0; i < ArraySize(skins); i++) {
		ArrayGetArray(skins, i, skin);

		if (weapon_group_matches(weapon, skin[SKIN_WEAPON], skin[SKIN_WEAPON_SHORT]) && has_skin(id, i, 1) != NONE) {
			owned++;
		}
	}

	return owned;
}

stock has_skin(id, skin, check = 0)
{
	if (!check) {
		static marketSkin[marketInfo];

		for (new i = 0; i < ArraySize(market); i++) {
			ArrayGetArray(market, i, marketSkin);

			if (marketSkin[MARKET_OWNER] == id && marketSkin[MARKET_SKIN] == skin) {
				return 1;
			}
		}
	}

	for (new i = 0; i < ArraySize(playerSkins[id]); i++) {
		if (get_player_skin_info(id, i, SKIN_ID) == skin) {
			return check ? i : 1;
		}
	}

	return check ? NONE : 0;
}

stock change_local_skin(id, skinId, add = 0)
{
	new playerSkin[playerSkinsInfo], skinIndex = has_skin(id, skinId, 1);

	if (skinIndex > NONE) {
		ArrayGetArray(playerSkins[id], skinIndex, playerSkin);

		if (!add) {
			playerSkin[SKIN_COUNT]--;

			if (playerSkin[SKIN_COUNT] <= 0) {
				ArrayDeleteItem(playerSkins[id], skinIndex);

				return false;
			}
		} else playerSkin[SKIN_COUNT]++;

		ArraySetArray(playerSkins[id], skinIndex, playerSkin);
	} else if (add) {
		playerSkin[SKIN_ID] = skinId;
		playerSkin[SKIN_COUNT] = 1;

		ArrayPushArray(playerSkins[id], playerSkin);
	} else {
		return false;
	}

	return true;
}

