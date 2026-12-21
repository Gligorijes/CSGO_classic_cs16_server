// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_core — Skins Menu Module
// Weapon skin picker, buy, random, add menus.

public skins_menu(id)
{
	if (!csgo_check_account(id) || end) return PLUGIN_HANDLED;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");

		return PLUGIN_HANDLED;
	}

	new menuData[128], menu = menu_create("\ySkinovi \rMeni\w:^n\dIzaberi:", "skins_menu_handle");

	menu_additem(menu, "\wOpremi skin \d(izaberi oruzje / noz)");
	menu_additem(menu, "\wNozevi \r(opremi noz)");
	menu_additem(menu, "\wKupi skin \d(/skinshop)");
	menu_additem(menu, "\wIzvuci skin \d(/draw)");
	menu_additem(menu, "\wSkin market \d(/market)");
	menu_additem(menu, "\wRazmena i pokloni \d(exchange / give)");
	menu_additem(menu, "\wPodesavanja skinova");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public skins_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	menu_destroy(menu);

	switch (item) {
		case 0: choose_weapon_menu(id, MENU_SET);
		case 1: open_knives_menu(id);
		case 2: choose_weapon_menu(id, MENU_BUY);
		case 3: choose_weapon_menu(id, MENU_RANDOM);
		case 4: market_menu(id);
		case 5: skins_trade_menu(id);
		case 6: skins_settings_menu(id);
	}

	return PLUGIN_HANDLED;
}

public skins_trade_menu(id)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	new menuData[64], menu = menu_create("\yRazmena i pokloni\w:", "skins_trade_menu_handle");

	menu_additem(menu, "\wRazmeni skin \r(/exchange)");
	menu_additem(menu, "\wPokloni skin \r(/give)");
	menu_additem(menu, "\wPrebaci novac \r(/transfer)");
	menu_additem(menu, "\w< Nazad");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public skins_trade_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	menu_destroy(menu);

	switch (item) {
		case 0: exchange_skin_menu(id);
		case 1: give_skin_menu(id);
		case 2: client_cmd(id, "transfer");
		case 3: skins_menu(id);
	}

	return PLUGIN_HANDLED;
}

public skins_settings_menu(id)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	new menuData[128], menu = menu_create("\yPodesavanja skinova\w:", "skins_settings_menu_handle");

	formatex(menuData, charsmax(menuData), "%L", id, playerData[id][MENU_BLOCKED] ? "CSGO_CORE_SKINS_ITEM_MENU_STANDARD" : "CSGO_CORE_SKINS_ITEM_MENU_NEW");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, playerData[id][EXCHANGE_BLOCKED] ? "CSGO_CORE_SKINS_ITEM_EXCHANGE_DISABLED" : "CSGO_CORE_SKINS_ITEM_EXCHANGE_ENABLED");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, playerData[id][HUD_BLOCKED] ? "CSGO_CORE_SKINS_ITEM_HUD_DISABLED" : "CSGO_CORE_SKINS_ITEM_HUD_ENABLED");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, playerData[id][SKINS_BLOCKED] ? "CSGO_CORE_SKINS_ITEM_SKINS_DISABLED" : "CSGO_CORE_SKINS_ITEM_SKINS_ENABLED");
	menu_additem(menu, menuData);

	menu_additem(menu, "\w< Nazad");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public skins_settings_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	menu_destroy(menu);

	switch (item) {
		case 0: {
			playerData[id][MENU_BLOCKED] = !playerData[id][MENU_BLOCKED];

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, playerData[id][MENU_BLOCKED] ? "CSGO_CORE_SKINS_MENU_STANDARD" : "CSGO_CORE_SKINS_MENU_NEW");

			save_data(id);

			skins_settings_menu(id);
		} case 1: {
			playerData[id][EXCHANGE_BLOCKED] = !playerData[id][EXCHANGE_BLOCKED];

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, playerData[id][EXCHANGE_BLOCKED] ? "CSGO_CORE_SKINS_EXCHANGE_DISABLED" : "CSGO_CORE_SKINS_EXCHANGE_ENABLED");

			save_data(id);

			skins_settings_menu(id);
		} case 2: {
			playerData[id][HUD_BLOCKED] = !playerData[id][HUD_BLOCKED];

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, playerData[id][HUD_BLOCKED] ? "CSGO_CORE_SKINS_HUD_DISABLED" : "CSGO_CORE_SKINS_HUD_ENABLED");

			save_data(id);

			skins_settings_menu(id);
		} case 3: {
			playerData[id][SKINS_BLOCKED] = !playerData[id][SKINS_BLOCKED];

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, playerData[id][SKINS_BLOCKED] ? "CSGO_CORE_SKINS_SKINS_DISABLED" : "CSGO_CORE_SKINS_SKINS_ENABLED");

			reset_skin(id);

			save_data(id);

			skins_settings_menu(id);
		} case 4: skins_menu(id);
	}

	return PLUGIN_HANDLED;
}

new const uxWeaponShorts[][] = { "AK47", "M4A1", "M4A4", "AWP", "DEAGLE", "USP", "GLOCK18", "GALIL", "FAMAS", "P90", "MP5NAVY", "UMP45", "MAC10", "TMP",
	"SCOUT", "AUG", "SG552", "P228", "FIVESEVEN", "ELITE", "M3", "XM1014", "M249", "SG550", "G3SG1" };
new const uxWeaponDisplays[][] = { "AK-47", "M4A1-S", "M4A4", "AWP", "Desert Eagle", "USP-S", "Glock-18", "Galil AR", "FAMAS", "P90", "MP5-Navy", "UMP-45", "MAC-10", "TMP",
	"Scout", "AUG", "SG 553", "P250", "Five-SeveN", "Dual Berettas", "M3 Super 90", "XM1014", "M249", "SCAR-20", "G3SG1" };
new const uxRarityNames[][] = { "Obicno", "Neuobicajeno", "Retko", "Mitsko", "Legendarno", "Drevno", "Izuzetno retko", "Imortalno" };

stock get_ux_rarity_name(rarity, output[], len)
{
	if (rarity < 1 || rarity > sizeof uxRarityNames) {
		copy(output, len, "Nepoznato");
		return;
	}

	copy(output, len, uxRarityNames[rarity - 1]);
}

stock get_ux_weapon_display(const weapon[], output[], len)
{
	if (equal(weapon, KNIFE)) {
		copy(output, len, "Nozevi");
		return;
	}

	for (new i = 0; i < sizeof uxWeaponShorts; i++) {
		if (equali(weapon, uxWeaponShorts[i])) {
			copy(output, len, uxWeaponDisplays[i]);
			return;
		}
	}

	copy(output, len, weapon);
}

stock open_knives_menu(id)
{
	if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id) || end) return;

	if (!csgo_check_account(id)) return;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");
		return;
	}

	if (count_owned_weapon_skins(id, KNIFE) < 1) {
		client_print_color(id, id, "%s Nemas nijedan noz u inventaru. Otvori kutije ^3/cases^1 ili kupi na ^3/market^1.", CHAT_PREFIX);
		return;
	}

	set_weapon_skin(id, KNIFE, 0);
}

public knives_command(id)
{
	open_knives_menu(id);

	return PLUGIN_HANDLED;
}

stock resolve_skin_command(const arg[], output[], len)
{
	if (equali(arg, "noz") || equali(arg, "nozevi") || equali(arg, "nozev") || equali(arg, "knife") || equali(arg, "knives")) {
		copy(output, len, KNIFE);
		return 1;
	}

	if (equali(arg, "ak") || equali(arg, "ak47") || equali(arg, "kalas") || equali(arg, "kalash")) copy(output, len, "AK47");
	else if (equali(arg, "m4") || equali(arg, "m4a4")) copy(output, len, "M4A4");
	else if (equali(arg, "m4a1") || equali(arg, "m4a1s") || equali(arg, "m4a1-s")) copy(output, len, "M4A1");
	else if (equali(arg, "awp") || equali(arg, "snajper") || equali(arg, "sniper")) copy(output, len, "AWP");
	else if (equali(arg, "deagle") || equali(arg, "de") || equali(arg, "desert")) copy(output, len, "DEAGLE");
	else if (equali(arg, "usp") || equali(arg, "usps") || equali(arg, "usp-s")) copy(output, len, "USP");
	else if (equali(arg, "glock") || equali(arg, "glock18")) copy(output, len, "GLOCK18");
	else if (equali(arg, "galil")) copy(output, len, "GALIL");
	else if (equali(arg, "famas")) copy(output, len, "FAMAS");
	else if (equali(arg, "p90")) copy(output, len, "P90");
	else if (equali(arg, "mp5") || equali(arg, "mp5navy") || equali(arg, "mp5-navy")) copy(output, len, "MP5NAVY");
	else if (equali(arg, "ump") || equali(arg, "ump45")) copy(output, len, "UMP45");
	else if (equali(arg, "mac") || equali(arg, "mac10")) copy(output, len, "MAC10");
	else if (equali(arg, "tmp")) copy(output, len, "TMP");
	else if (equali(arg, "scout") || equali(arg, "ssg") || equali(arg, "ssg08")) copy(output, len, "SCOUT");
	else if (equali(arg, "aug")) copy(output, len, "AUG");
	else if (equali(arg, "sg552") || equali(arg, "sg553") || equali(arg, "sg")) copy(output, len, "SG552");
	else if (equali(arg, "p228") || equali(arg, "p250")) copy(output, len, "P228");
	else if (equali(arg, "fiveseven") || equali(arg, "five-seven") || equali(arg, "fn57") || equali(arg, "57")) copy(output, len, "FIVESEVEN");
	else if (equali(arg, "elite") || equali(arg, "dual") || equali(arg, "duals") || equali(arg, "berettas")) copy(output, len, "ELITE");
	else if (equali(arg, "m3") || equali(arg, "shotgun")) copy(output, len, "M3");
	else if (equali(arg, "xm1014") || equali(arg, "xm")) copy(output, len, "XM1014");
	else if (equali(arg, "m249")) copy(output, len, "M249");
	else if (equali(arg, "sg550") || equali(arg, "scar") || equali(arg, "scar20")) copy(output, len, "SG550");
	else if (equali(arg, "g3sg1") || equali(arg, "g3")) copy(output, len, "G3SG1");
	else return 0;

	return 1;
}

public skin_quick_command(id)
{
	if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id)) return PLUGIN_HANDLED;

	if (!csgo_check_account(id) || end) return PLUGIN_HANDLED;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");

		return PLUGIN_HANDLED;
	}

	new args[96], t1[32], t2[32], t3[32], arg[32], weapon[32];

	read_args(args, charsmax(args));
	remove_quotes(args);
	trim(args);
	parse(args, t1, charsmax(t1), t2, charsmax(t2), t3, charsmax(t3));

	if (equal(t1, "say") || equal(t1, "say_team")) copy(arg, charsmax(arg), t3);
	else copy(arg, charsmax(arg), t2);

	trim(arg);

	if (!arg[0] || arg[0] == '/') {
		choose_weapon_menu(id, MENU_SET);
		return PLUGIN_HANDLED;
	}

	if (!resolve_skin_command(arg, weapon, charsmax(weapon))) {
		client_print_color(id, id, "%s Nepoznato oruzje. Primeri: ^3/skin awp^1, ^3/skin ak^1, ^3/skin m4^1, ^3/skin deagle^1, ^3/nozevi", CHAT_PREFIX);
		return PLUGIN_HANDLED;
	}

	if (equal(weapon, KNIFE)) {
		open_knives_menu(id);
		return PLUGIN_HANDLED;
	}

	// /skin m4: ako nema M4A4 skinova ali ima M4A1-S, otvori M4A1-S listu.
	if (equali(arg, "m4") && count_owned_weapon_skins(id, "M4A4") < 1 && count_owned_weapon_skins(id, "M4A1") > 0) {
		copy(weapon, charsmax(weapon), "M4A1");
	}

	if (count_owned_weapon_skins(id, weapon) < 1) {
		client_print_color(id, id, "%s Nemas skinova za ^3%s^1. Otvori kutije ^3/cases^1 ili kupi na ^3/market^1.", CHAT_PREFIX, arg);
		return PLUGIN_HANDLED;
	}

	set_weapon_skin(id, weapon, 0);

	return PLUGIN_HANDLED;
}

public skins_help(id)
{
	new motdTitle[32], motdFile[32];

	formatex(motdTitle, charsmax(motdTitle), "%L", id, "CSGO_CORE_HELP_MOTD_TITLE");
	formatex(motdFile, charsmax(motdFile), "%L", id, "CSGO_CORE_HELP_MOTD_FILE");

	show_motd(id, motdFile, motdTitle);

	skins_menu(id);

	return PLUGIN_HANDLED;
}

public set_skin_menu(id)
{
	if (!csgo_check_account(id)) return PLUGIN_HANDLED;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");

		return PLUGIN_HANDLED;
	}

	choose_weapon_menu(id, MENU_SET);

	return PLUGIN_HANDLED;
}

public buy_skin_menu(id)
{
	if (!csgo_check_account(id)) return PLUGIN_HANDLED;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");

		return PLUGIN_HANDLED;
	}

	choose_weapon_menu(id, MENU_BUY);

	return PLUGIN_HANDLED;
}

public random_skin_menu(id)
{
	if (!csgo_check_account(id)) return PLUGIN_HANDLED;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");

		return PLUGIN_HANDLED;
	}

	choose_weapon_menu(id, MENU_RANDOM);

	return PLUGIN_HANDLED;
}

public add_skin_menu(id, level, cid)
{
	if (!cmd_access(id, level, cid, 1)) return PLUGIN_HANDLED;

	if (!id || !csgo_check_account(id)) return PLUGIN_HANDLED;

	if (!playerData[id][SKINS_LOADED]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_INFO_LOADING");

		return PLUGIN_HANDLED;
	}

	choose_weapon_menu(id, MENU_ADD);

	return PLUGIN_HANDLED;
}

public choose_weapon_menu(id, type)
{
	new menuData[128], itemData[48], weapon[32], weaponLabel[32], skin[skinsInfo], count = 0, skinCount = 0, playerSkinCount = 0;
	new bool:knivesAdded = false;

	if (type == MENU_SET)
		copy(menuData, charsmax(menuData), "\yIzaberi \roruzje\w:^n\dSamo oruzja sa tvojim skinovima");
	else
		formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_CHOOSE_WEAPON_MENU");

	new menu = menu_create(menuData, "choose_weapon_menu_handle");

	for (new i = (type == MENU_RANDOM && randomSkinPrice[WEAPON_ALL]) ? 0 : 1; i < ArraySize(weapons); i++) {
		ArrayGetString(weapons, i, weapon, charsmax(weapon));

		if (is_skin_knife(weapon)) {
			if (knivesAdded) continue;

			knivesAdded = true;

			copy(weapon, charsmax(weapon), KNIFE);
		}

		skinCount = 0;
		playerSkinCount = 0;

		for (new j = 0; j < ArraySize(skins); j++) {
			ArrayGetArray(skins, j, skin);

			if (weapon_group_matches(weapon, skin[SKIN_WEAPON], skin[SKIN_WEAPON_SHORT])) {
				skinCount++;

				if (has_skin(id, j, 1) != NONE) {
					playerSkinCount++;
				}
			}
		}

		// Set meni: prikazi samo oruzja za koja igrac stvarno ima skin(ove).
		if (type == MENU_SET && playerSkinCount < 1) continue;

		get_ux_weapon_display(weapon, weaponLabel, charsmax(weaponLabel));

		if (type == MENU_ADD) {
			formatex(itemData, charsmax(itemData), "%s#%i", weapon, type);

			menu_additem(menu, weaponLabel, itemData);

			count++;

			continue;
		}

		if (i == 0 && type == MENU_RANDOM) {
			formatex(weapon, charsmax(weapon), "%L", id, "CSGO_CORE_ALL");
			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_ALL");
		} else if (type == MENU_SET) {
			formatex(menuData, charsmax(menuData), "%s \y[\r%i\y]", weaponLabel, playerSkinCount);
		} else if (equal(weapon, KNIFE)) {
			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_CHOOSE_WEAPON_KNIVES", playerSkinCount, skinCount);
		} else {
			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_CHOOSE_WEAPON_ITEM", weaponLabel, playerSkinCount, skinCount);
		}

		formatex(itemData, charsmax(itemData), "%s#%i", weapon, type);

		if (type != MENU_RANDOM || i == 0 || randomSkinPrice[get_weapon_id(weapon)] > 0.0) {
			menu_additem(menu, menuData, itemData);

			count++;
		}
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	if (!count) {
		if (type == MENU_SET)
			client_print_color(id, id, "%s Nemas nijedan skin u inventaru. Otvori kutije ^3/cases^1 ili kupi na ^3/market^1.", CHAT_PREFIX);
		else
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_CHOOSE_WEAPON_NONE");

		menu_destroy(menu);
	} else {
		menu_display(id, menu);
	}

	return PLUGIN_HANDLED;
}

public choose_weapon_menu_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemData[32], weapon[32], itemType[2], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	menu_destroy(menu);

	strtok2(itemData, weapon, charsmax(weapon), itemType, charsmax(itemType), '#');

	switch (str_to_num(itemType)) {
		case MENU_SET: set_weapon_skin(id, weapon, 0);
		case MENU_BUY: buy_weapon_skin(id, weapon);
		case MENU_RANDOM: random_weapon_skin(id, weapon);
		case MENU_ADD: add_weapon_skin(id, weapon);
	}

	return PLUGIN_HANDLED;
}

stock is_default_skin_selected(id, const weapon[])
{
	new active = playerData[id][ACTIVE][get_weapon_id(weapon)];

	if (active == NONE) return 1;

	// Session-only team noz (nije u inventaru) se racuna kao default.
	return has_skin(id, active, 1) == NONE ? 1 : 0;
}

public set_weapon_skin(id, const weapon[], page)
{
	new menuData[192], marked[192], tempId[5], skin[skinsInfo], skinId, skinsCount, rarityText[24], weaponTitle[32];
	new knives = is_skin_knife(weapon);
	new defaultActive = is_default_skin_selected(id, weapon);

	if (knives) {
		copy(menuData, charsmax(menuData), "\yIzaberi \rnoz\w:");
	} else {
		get_ux_weapon_display(weapon, weaponTitle, charsmax(weaponTitle));
		formatex(menuData, charsmax(menuData), "\y%s \w- izaberi \rskin\w:", weaponTitle);
	}

	new menu = menu_create(menuData, "set_weapon_skin_handle");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_DEFAULT");

	if (defaultActive) {
		formatex(marked, charsmax(marked), "\y> \w%s \y[OPREMLJENO]", menuData);
		copy(menuData, charsmax(menuData), marked);
	}

	menu_additem(menu, menuData, weapon);

	for (new i = 0; i < ArraySize(skins); i++) {
		ArrayGetArray(skins, i, skin);

		if (!weapon_group_matches(weapon, skin[SKIN_WEAPON], skin[SKIN_WEAPON_SHORT])) continue;

		skinId = has_skin(id, i, 1);

		if (skinId == NONE) continue;

		skinsCount = 0;

		if (multipleSkins) skinsCount = get_player_skin_info(id, skinId, SKIN_COUNT);

		get_ux_rarity_name(skin[SKIN_RARITY], rarityText, charsmax(rarityText));

		// Puno ime skina (za noz vec sadrzi tip: "Butterfly | Marble Fade") + citljiv raritet.
		if (skinsCount > 1)
			formatex(menuData, charsmax(menuData), "%s \r[%s] \dx%i", skin[SKIN_NAME], rarityText, skinsCount);
		else
			formatex(menuData, charsmax(menuData), "%s \r[%s]", skin[SKIN_NAME], rarityText);

		if (playerData[id][ACTIVE][get_weapon_id(skin[SKIN_WEAPON_SHORT])] == i) {
			formatex(marked, charsmax(marked), "\y> \w%s \y[OPREMLJENO]", menuData);
			copy(menuData, charsmax(menuData), marked);
		}

		num_to_str(i, tempId, charsmax(tempId));

		menu_additem(menu, menuData, tempId);
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu, page);

	return PLUGIN_HANDLED;
}

public set_weapon_skin_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new reopenWeapon[32], nextPage = 0;

	if (item) {
		new skin[skinsInfo], itemData[8], itemAccess, itemCallback, skinId;

		menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

		skinId = str_to_num(itemData);

		ArrayGetArray(skins, skinId, skin);

		remove_active_skin(id, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

		set_skin(id, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME], skinId, 1);

		if (is_skin_knife(skin[SKIN_WEAPON_SHORT])) {
			copy(reopenWeapon, charsmax(reopenWeapon), KNIFE);

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_SET_NEW_KNIFE", skin[SKIN_NAME]);
		} else {
			copy(reopenWeapon, charsmax(reopenWeapon), skin[SKIN_WEAPON]);

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_SET_NEW", skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_SET_INFO");
		}
	} else {
		new itemData[32], itemAccess, itemCallback, shortWeapon[32];

		menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

		copy(reopenWeapon, charsmax(reopenWeapon), itemData);

		if (is_skin_knife(itemData))
			copy(shortWeapon, charsmax(shortWeapon), KNIFE);
		else if (is_skin_m4a4(itemData))
			copy(shortWeapon, charsmax(shortWeapon), M4A1);
		else
			copy(shortWeapon, charsmax(shortWeapon), itemData);

		remove_active_skin(id, shortWeapon);

		set_skin(id, shortWeapon);

		if (is_skin_knife(shortWeapon)) {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_SET_DEFAULT_KNIFE");
		} else {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_SET_DEFAULT", shortWeapon);
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_SET_INFO");
		}
	}

	// Meni se NE zatvara posle izmene: odmah se ponovo prikaze na ISTOJ
	// stranici sa osvezenim [OPREMLJENO] markerom.
	nextPage = (item >= 0) ? (item / 7) : 0;

	menu_destroy(menu);

	if (is_user_connected(id) && !end) {
		set_weapon_skin(id, reopenWeapon, nextPage);
	}

	return PLUGIN_HANDLED;
}

public buy_weapon_skin(id, weapon[])
{
	new menuData[128], skin[skinsInfo], tempId[5], count;

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_BUY_MENU");

	new menu = menu_create(menuData, "buy_weapon_skin_handle");

	for (new i = 0; i < ArraySize(skins); i++) {
		ArrayGetArray(skins, i, skin);

		if (weapon_group_matches(weapon, skin[SKIN_WEAPON], skin[SKIN_WEAPON_SHORT]) && skin[SKIN_RARITY] != RARITY_IMMORTAL) {
			if (!multipleSkins && has_skin(id, i)) continue;

			num_to_str(i, tempId, charsmax(tempId));

			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_BUY_ITEM", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], skin[SKIN_RARITY], skin[SKIN_PRICE]);

			menu_additem(menu, menuData, tempId);

			count++;
		}
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	if (!count) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_BUY_NONE");

		menu_destroy(menu);
	} else {
		menu_display(id, menu);
	}
}

public buy_weapon_skin_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemData[32], itemAccess, itemCallback, skinId;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	skinId = str_to_num(itemData);

	menu_destroy(menu);

	if (!multipleSkins && has_skin(id, skinId)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ALREADY_HAVE");

		return PLUGIN_HANDLED;
	}

	new skin[skinsInfo];

	ArrayGetArray(skins, skinId, skin);

	if (playerData[id][MONEY] < skin[SKIN_PRICE]) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_NO_MONEY");

		return PLUGIN_HANDLED;
	}

	playerData[id][TEMP][BUY_SKIN] = skinId;
	playerData[id][TEMP][BUY_SUBMODEL] = skin[SKIN_SUBMODEL];
	playerData[id][TEMP][BUY_WEAPON] = get_weapon_id(skin[SKIN_WEAPON]);

	buy_weapon_skin_confirm(id);

	return PLUGIN_HANDLED;
}

public buy_weapon_skin_confirm(id)
{
	new skin[skinsInfo], menuData[256], itemData[32];

	ArrayGetArray(skins, playerData[id][TEMP][BUY_SKIN], skin);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_BUY_CONFIRMATION", skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME], skin[SKIN_PRICE]);

	new menu = menu_create(menuData, "buy_weapon_skin_confirm_handle");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_BUY_TRY");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_BUY_BUY");
	menu_additem(menu, menuData);

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_BACK");
	menu_setprop(menu, MPROP_EXITNAME, itemData);

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, itemData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public buy_weapon_skin_confirm_handle(id, menu, item)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	if (!multipleSkins && has_skin(id, playerData[id][TEMP][BUY_SKIN])) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ALREADY_HAVE");

		return PLUGIN_HANDLED;
	}

	switch (item) {
		case 0: {
			set_bit(id, force);

			#if !defined DISABLE_SUBMODELS
			set_pev(id, pev_viewmodel2, "");

			if (task_exists(id + TASK_DEPLOY)) remove_task(id + TASK_DEPLOY);

			set_task(0.1, "deploy_weapon_switch", id + TASK_DEPLOY);
			#else
			deploy_weapon_switch(id);
			#endif

			playerData[id][TEMP][COUNTDOWN] = get_gametime();

			set_task(0.1, "show_countdown", id + TASK_FORCE, .flags = "b");

			buy_weapon_skin_confirm(id);

			return PLUGIN_HANDLED;
		} case 1: {
			new skin[skinsInfo];

			ArrayGetArray(skins, playerData[id][TEMP][BUY_SKIN], skin);

			if (playerData[id][MONEY] < skin[SKIN_PRICE]) {
				client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_NO_MONEY");

				return PLUGIN_HANDLED;
			}

			playerData[id][MONEY] -= skin[SKIN_PRICE];

			save_data(id);

			add_skin(id, playerData[id][TEMP][BUY_SKIN], skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_BUY_SUCCESS", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT]);

			log_to_file("csgo-buy.log", "Player %s bought skin %s (%s)", playerData[id][NAME], skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT]);

			skins_menu(id);
		} case 2: {
			choose_weapon_menu(id, 1);
		}
	}


	if (task_exists(id + TASK_FORCE)) {
		client_print(id, print_center, "");

		remove_task(id + TASK_FORCE);

		reset_skin(id);
	}

	return PLUGIN_HANDLED;
}

public random_weapon_skin(id, weapon[])
{
	new menuData[256], itemData[32], allName[32], weaponLabel[32], Float:chance = (csgo_get_user_svip(id) ? skinChanceSVIP : skinChance) + csgo_get_clan_members(csgo_get_user_clan(id)) * skinChancePerMember;

	formatex(allName, charsmax(allName), "%L", id, "CSGO_CORE_ALL");
	get_ux_weapon_display(weapon, weaponLabel, charsmax(weaponLabel));

	if (equal(weapon, allName)) {
		formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_DRAW_RANDOM_SKIN_MENU", randomSkinPrice[WEAPON_ALL], chance);
	} else {
		formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_DRAW_SKIN_MENU", weaponLabel, randomSkinPrice[get_weapon_id(weapon)], chance);
	}

	new menu = menu_create(menuData, "random_weapon_skin_handle");

	formatex(itemData, charsmax(itemData), "\y%L", id, "CSGO_MENU_YES");
	menu_additem(menu, itemData, weapon);

	formatex(itemData, charsmax(itemData), "\w%L^n", id, "CSGO_MENU_NO");
	menu_additem(menu, itemData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_DRAW_INFO", skinChanceSVIP - skinChance, skinChancePerMember);

	menu_addtext(menu, menuData);

	formatex(itemData, charsmax(itemData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, itemData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public random_weapon_skin_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT || item) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new weapon[32], allName[32], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, weapon, charsmax(weapon), _, _, itemCallback);

	formatex(allName, charsmax(allName), "%L", id, "CSGO_CORE_ALL");

	if (!multipleSkins && !get_missing_weapon_skins_count(id, weapon, 1)) {
		if (equal(weapon, allName)) {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ALREADY_HAVE_ALL", weapon);
		} else {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ALREADY_HAVE_ALL_WEAPON", weapon);
		}

		return PLUGIN_HANDLED;
	}

	new Float:price = randomSkinPrice[equal(weapon, allName) ? WEAPON_ALL : get_weapon_id(weapon)];

	if (playerData[id][MONEY] < price) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_NO_MONEY");

		return PLUGIN_HANDLED;
	} else {
		playerData[id][MONEY] -= price;
	}

	new chance = (csgo_get_user_svip(id) ? skinChanceSVIP : skinChance) + floatround(csgo_get_clan_members(csgo_get_user_clan(id)) * skinChancePerMember, floatround_floor);

	if (random_num(1, 100) <= chance) {
		new skin[skinsInfo], skinId, skinsChance = 0, skinChance = random_num(1, multipleSkins ? get_weapon_skins_count(id, weapon, CHANCE) : get_missing_weapon_skins_count(id, weapon, CHANCE));

		for (new i = 0; i < ArraySize(skins); i++) {
			ArrayGetArray(skins, i, skin);

			if (weapon_group_matches(weapon, skin[SKIN_WEAPON], skin[SKIN_WEAPON_SHORT]) || equal(weapon, allName)) {
				if (skin[SKIN_RARITY] == RARITY_IMMORTAL || (!multipleSkins && has_skin(id, i))) continue;

				skinsChance += get_skin_chance(skin[SKIN_RARITY]);

				if (skinsChance >= skinChance) {
					skinId = i;

					break;
				}
			}
		}

		ArrayGetArray(skins, skinId, skin);

		add_skin(id, skinId, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

		// custom (Gl): StatTrak — rara verzija skinova (csgo_stattrak_chance %)
		if (stTrakChance > 0 && random_num(1, 100) <= stTrakChance) {
			mark_stattrak_skin(id, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

			client_print_color(id, print_chat, "%s Ovaj skin je ^3StatTrak(TM)^1 verzija!", CHAT_PREFIX);
		}

		for (new player = 1; player <= MAX_PLAYERS; player++) {
			if (!is_user_connected(player) || is_user_hltv(player) || is_user_bot(player)) continue;

			client_print_color(player, id, "%s %L", CHAT_PREFIX, player, "CSGO_CORE_DRAW_SUCCESS", playerData[id][NAME], skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT]);
		}

		log_to_file("csgo-random.log", "Player %s has drawn a skin %s (%s)", playerData[id][NAME], skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT]);
	} else {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_DRAW_NEXT_TIME");
	}

	save_data(id);

	skins_menu(id);

	return PLUGIN_HANDLED;
}

public add_weapon_skin(id, weapon[])
{
	new menuData[128], skin[skinsInfo], tempId[5], count;

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_ADD_MENU");

	new menu = menu_create(menuData, "add_weapon_skin_handle");

	for (new i = 0; i < ArraySize(skins); i++) {
		ArrayGetArray(skins, i, skin);

		if (weapon_group_matches(weapon, skin[SKIN_WEAPON], skin[SKIN_WEAPON_SHORT])) {
			num_to_str(i, tempId, charsmax(tempId));

			menu_additem(menu, skin[SKIN_NAME], tempId);

			count++;
		}
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	if (!count) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ADD_NONE");

		menu_destroy(menu);
	} else {
		menu_display(id, menu);
	}
}

public add_weapon_skin_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemData[32], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	playerData[id][TEMP][ADD_SKIN] = str_to_num(itemData);

	menu_destroy(menu);

	add_weapon_skin_player(id);

	return PLUGIN_HANDLED;
}

public add_weapon_skin_player(id)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	new menuData[64], userName[32], userId[6];

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_ADD_PLAYER_MENU");

	new menu = menu_create(menuData, "add_weapon_skin_player_handle");

	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || is_user_hltv(player) || is_user_bot(player)) continue;

		get_user_name(player, userName, charsmax(userName));

		num_to_str(player, userId, charsmax(userId));

		menu_additem(menu, userName, userId);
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

public add_weapon_skin_player_handle(id, menu, item)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new userName[32], itemData[6], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), userName, charsmax(userName), itemCallback);

	new player = str_to_num(itemData);

	if (!is_user_connected(player)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ADD_UNAVAILABLE");

		return PLUGIN_HANDLED;
	}

	if (!multipleSkins && has_skin(player, playerData[id][TEMP][ADD_SKIN])) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ADD_ALREADY_HAVE");

		return PLUGIN_HANDLED;
	}

	new skin[skinsInfo];

	ArrayGetArray(skins, playerData[id][TEMP][ADD_SKIN], skin);

	add_skin(player, playerData[id][TEMP][ADD_SKIN], skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME]);

	client_print_color(player, player, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ADD_SUCCESS", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT]);
	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ADD_SUCCESS2", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], playerData[id][NAME]);

	log_to_file("csgo-add.log", "Admin %s added skin %s (%s) to player %s", playerData[id][NAME], skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], playerData[player][NAME]);

	return PLUGIN_HANDLED;
}

