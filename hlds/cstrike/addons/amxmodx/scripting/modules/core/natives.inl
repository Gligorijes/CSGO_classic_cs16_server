// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_core — Natives Module
// Public npc natives (money, skins, rarity, reward).

public Float:_csgo_get_money(id)
	return Float:playerData[id][MONEY];

public _csgo_add_money(id, Float:amount)
{
	// Custom (Gl): bez validacije je novac u botovima / neucitanim igracima
	// bio potekao pri load callbacku; botovi i nula ne smu da primaju EUR.
	// Custom (Gl) fix: novac se ne sme menjati pre nego sto se red ucita iz
	// baze, inace save_data pregazi stvarno stanje sa 0.
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || is_user_bot(id) || is_user_hltv(id) || !playerData[id][DATA_LOADED]) return;

	playerData[id][MONEY] = floatmax(0.0, playerData[id][MONEY] + amount);

	save_data(id);
}

public _csgo_set_money(id, Float:amount)
{
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || is_user_bot(id) || is_user_hltv(id) || !playerData[id][DATA_LOADED]) return;

	playerData[id][MONEY] = floatmax(0.0, amount);

	save_data(id);
}

public _csgo_get_menu(id)
	return playerData[id][MENU_BLOCKED];

public _csgo_get_hud(id)
	return !playerData[id][HUD_BLOCKED];

public _csgo_get_skin(id)
	return playerData[id][SKIN];

public _csgo_get_weapon_skin(id, weapon)
	return get_weapon_skin(id, weapon);

public _csgo_get_skin_name(id, skin, dataReturn[], dataLength)
{
	param_convert(3);

	if (skin > NONE) {
		get_skin_info(skin, SKIN_NAME, dataReturn, dataLength);
	} else {
		formatex(dataReturn, dataLength, "%L", id, "CSGO_CORE_DEFAULT");
	}
}

public _csgo_get_current_skin_name(id, dataReturn[], dataLength)
{
	param_convert(2);

	if (get_weapon_skin_name(id, playerData[id][TEMP][WEAPON_ENT], dataReturn, dataLength, 0, 1)) return;

	if (playerData[id][SKIN] > NONE) {
		get_skin_info(playerData[id][SKIN], SKIN_NAME, dataReturn, dataLength);
	} else {
		formatex(dataReturn, dataLength, "%L", id, "CSGO_CORE_DEFAULT");
	}
}

public _csgo_was_new_account(id)
{
	if (id < 1 || id > MAX_PLAYERS) return 0;
	if (!g_bNewAccount[id]) return 0;

	g_bNewAccount[id] = false;
	return 1;
}

public bool:_csgo_get_min_players()
{
	static players[32], playersCount;

	switch (minPlayerFilter) {
		case 0: playersCount = get_playersnum();
		case 1: get_players(players, playersCount, "c");
		case 2: get_players(players, playersCount, "h");
		case 3: get_players(players, playersCount, "ch");
	}

	return playersCount >= minPlayers;
}

// Custom (Gl): kapija za nagrade - proverava da li igrac moze da dobija nagrade.
// Nema create_cvar() u ovoj funkciji (poziva se na svaki kill/damage); svi
// cvari su registrovani jednom u plugin_init(), a warmup/knife stanje dolazi
// iz shared flagova koje postavljaju csgo_match i csgo_roundinfo.
public _csgo_can_reward(id)
{
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id)) return 0;

	// Botovi i HLTV ne dobijaju nagrade
	if (is_user_bot(id) || is_user_hltv(id)) return 0;

	// Samo u CLASSIC modu (0) - ne u DM (1) ili Retakes (2)
	if (get_cvar_num("csgo_mode") != 0) return 0;

	// Warmup i knife runda su eksplicitni shared flagovi (postavlja producer)
	if (get_pcvar_num(g_pWarmupActive)) return 0;
	if (get_pcvar_num(g_pKnifeActive)) return 0;

	// Provera minimalnog broja igraca (csgo_min_players filter)
	if (!_csgo_get_min_players()) return 0;

	return 1;
}

// Custom (Gl): jedinstveni API za pronalaženje skin indeksa po weapon short name i skin name
public _csgo_find_skin(const weapon[], const name[])
{
	// Custom (Gl): native string parametri se moraju konvertovati pre citanja.
	// Bez ovoga su craft i team-knives dobijali prazan/garbage string i
	// csgo_find_skin je uvek vracao -1 ("Skin nije prepoznat u core-u.").
	param_convert(1);
	param_convert(2);

	static skin[skinsInfo];
	new weaponLower[32], nameLower[64], skinWeapon[32], skinName[64];

	// Custom (Gl): normalizuj obe strane. Craft config dolazi iz .ini
	// sekcija (npr. M4A4, KNIFE_KARAMBIT, navodnici), a core koristi
	// SKIN_WEAPON_SHORT (M4A1 / KNIFE / bez navodnika). Bez ovoga craft
	// prijavi "Skin nije prepoznat u core-u." za deo skinova.
	copy(weaponLower, charsmax(weaponLower), weapon);
	replace_all(weaponLower, charsmax(weaponLower), "^"", "");
	replace_all(weaponLower, charsmax(weaponLower), "_", " ");
	trim(weaponLower);

	if (containi(weaponLower, "KNIFE") != -1) {
		copy(weaponLower, charsmax(weaponLower), "KNIFE");
	} else if (containi(weaponLower, "M4A4") != -1) {
		copy(weaponLower, charsmax(weaponLower), "M4A1");
	}

	strtolower(weaponLower);

	copy(nameLower, charsmax(nameLower), name);
	replace_all(nameLower, charsmax(nameLower), "^"", "");
	trim(nameLower);
	strtolower(nameLower);

	for (new i = 0; i < ArraySize(skins); i++) {
		ArrayGetArray(skins, i, skin);

		copy(skinWeapon, charsmax(skinWeapon), skin[SKIN_WEAPON_SHORT]);
		replace_all(skinWeapon, charsmax(skinWeapon), "^"", "");
		replace_all(skinWeapon, charsmax(skinWeapon), "_", " ");
		trim(skinWeapon);

		if (containi(skinWeapon, "KNIFE") != -1) {
			copy(skinWeapon, charsmax(skinWeapon), "KNIFE");
		} else if (containi(skinWeapon, "M4A4") != -1) {
			copy(skinWeapon, charsmax(skinWeapon), "M4A1");
		}

		strtolower(skinWeapon);

		copy(skinName, charsmax(skinName), skin[SKIN_NAME]);
		replace_all(skinName, charsmax(skinName), "^"", "");
		trim(skinName);
		strtolower(skinName);

		if (equal(skinWeapon, weaponLower) && equal(skinName, nameLower)) {
			return i;
		}
	}

	return -1;
}

// Custom (Gl): dohvata raritet skina po indeksu (iz core skins niza)
public _csgo_get_skin_rarity(skinId)
{
	if (skinId < 0 || skinId >= ArraySize(skins)) return 0;

	static skin[skinsInfo];
	ArrayGetArray(skins, skinId, skin);

	return skin[SKIN_RARITY];
}

public _csgo_give_random_skin(id)
{
	new skin[skinsInfo], skinId = random_num(0, ArraySize(skins) - 1);

	ArrayGetArray(skins, skinId, skin);

	add_skin(id, skinId, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);
}

