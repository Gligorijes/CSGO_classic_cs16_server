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

	new menuData[64];

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SKINS_MENU");

	new menu = menu_create(menuData, "skins_menu_handle");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SKINS_ITEM_SET");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SKINS_ITEM_BUY");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SKINS_ITEM_DRAW");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SKINS_ITEM_MARKET");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SKINS_ITEM_TRANSFER");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SKINS_ITEM_EXCHANGE");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SKINS_ITEM_GIVE");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, playerData[id][MENU_BLOCKED] ? "CSGO_CORE_SKINS_ITEM_MENU_STANDARD" : "CSGO_CORE_SKINS_ITEM_MENU_NEW");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, playerData[id][EXCHANGE_BLOCKED] ? "CSGO_CORE_SKINS_ITEM_EXCHANGE_DISABLED" : "CSGO_CORE_SKINS_ITEM_EXCHANGE_ENABLED");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, playerData[id][HUD_BLOCKED] ? "CSGO_CORE_SKINS_ITEM_HUD_DISABLED" : "CSGO_CORE_SKINS_ITEM_HUD_ENABLED");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, playerData[id][SKINS_BLOCKED] ? "CSGO_CORE_SKINS_ITEM_SKINS_DISABLED" : "CSGO_CORE_SKINS_ITEM_SKINS_ENABLED");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_PREVIOUS");
	menu_setprop(menu, MPROP_BACKNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_NEXT");
	menu_setprop(menu, MPROP_NEXTNAME, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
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

	switch (item) {
		case MENU_SET, MENU_BUY, MENU_RANDOM: choose_weapon_menu(id, item);
		case 3: market_menu(id);
		case 4: client_cmd(id, "transfer");
		case 5: exchange_skin_menu(id);
		case 6: give_skin_menu(id);
		case 7: {
			playerData[id][MENU_BLOCKED] = !playerData[id][MENU_BLOCKED];

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, playerData[id][MENU_BLOCKED] ? "CSGO_CORE_SKINS_MENU_STANDARD" : "CSGO_CORE_SKINS_MENU_NEW");

			save_data(id);

			skins_menu(id);
		} case 8: {
			playerData[id][EXCHANGE_BLOCKED] = !playerData[id][EXCHANGE_BLOCKED];

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, playerData[id][EXCHANGE_BLOCKED] ? "CSGO_CORE_SKINS_EXCHANGE_DISABLED" : "CSGO_CORE_SKINS_EXCHANGE_ENABLED");

			save_data(id);

			skins_menu(id);
		} case 9: {
			playerData[id][HUD_BLOCKED] = !playerData[id][HUD_BLOCKED];

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, playerData[id][HUD_BLOCKED] ? "CSGO_CORE_SKINS_HUD_DISABLED" : "CSGO_CORE_SKINS_HUD_ENABLED");

			save_data(id);

			skins_menu(id);
		} case 10: {
			playerData[id][SKINS_BLOCKED] = !playerData[id][SKINS_BLOCKED];

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, playerData[id][SKINS_BLOCKED] ? "CSGO_CORE_SKINS_SKINS_DISABLED" : "CSGO_CORE_SKINS_SKINS_ENABLED");

			reset_skin(id);

			save_data(id);

			skins_menu(id);
		}
	}

	menu_destroy(menu);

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
	new menuData[128], itemData[48], weapon[32], skin[skinsInfo], count = 0, skinCount = 0, playerSkinCount = 0;
	new bool:knivesAdded = false;

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_CHOOSE_WEAPON_MENU");

	new menu = menu_create(menuData, "choose_weapon_menu_handle");

	for (new i = (type == MENU_RANDOM && randomSkinPrice[WEAPON_ALL]) ? 0 : 1; i < ArraySize(weapons); i++) {
		ArrayGetString(weapons, i, weapon, charsmax(weapon));

		// LAN UX 2026-12-21: svi nozevi (KNIFE, KNIFE_BAYONET, ... KNIFE_URSUS)
		// su spojeni u jednu stavku "Nozevi" (kanonski kljuc KNIFE).
		if (is_skin_knife(weapon)) {
			if (knivesAdded) continue;

			knivesAdded = true;

			copy(weapon, charsmax(weapon), KNIFE);
		}

		if (type == MENU_ADD) {
			formatex(itemData, charsmax(itemData), "%s#%i", weapon, type);

			if (equal(weapon, KNIFE))
				formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_KNIVES");
			else
				copy(menuData, charsmax(menuData), weapon);

			menu_additem(menu, menuData, itemData);

			count++;

			continue;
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

		if (i == 0 && type == MENU_RANDOM) {
			formatex(weapon, charsmax(weapon), "%L", id, "CSGO_CORE_ALL");
			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_ALL");
		} else if (equal(weapon, KNIFE)) {
			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_CHOOSE_WEAPON_KNIVES", playerSkinCount, skinCount);
		} else {
			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_CHOOSE_WEAPON_ITEM", weapon, playerSkinCount, skinCount);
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
		case MENU_SET: set_weapon_skin(id, weapon);
		case MENU_BUY: buy_weapon_skin(id, weapon);
		case MENU_RANDOM: random_weapon_skin(id, weapon);
		case MENU_ADD: add_weapon_skin(id, weapon);
	}

	return PLUGIN_HANDLED;
}

stock is_default_skin_selected(id, weapon[])
{
	new active = playerData[id][ACTIVE][get_weapon_id(weapon)];

	if (active == NONE) return 1;

	// Session-only team noz (nije u inventaru) se racuna kao default.
	return has_skin(id, active, 1) == NONE ? 1 : 0;
}

public set_weapon_skin(id, weapon[])
{
	new menuData[192], marked[192], tempId[5], skin[skinsInfo], skinId, skinsCount;
	new knives = is_skin_knife(weapon);
	new defaultActive = is_default_skin_selected(id, weapon);

	if (knives)
		formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SET_MENU_KNIVES");
	else
		formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SET_MENU");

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

		if (knives) {
			// Ime vec sadrzi tip noza (npr. "Butterfly | Marble Fade").
			if (skinsCount > 1)
				formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SET_ITEM_KNIFE", skin[SKIN_NAME], skin[SKIN_RARITY], skinsCount);
			else
				formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SET_ITEM2_KNIFE", skin[SKIN_NAME], skin[SKIN_RARITY]);
		} else if (skinsCount > 1) {
			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SET_ITEM", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], skin[SKIN_RARITY], skinsCount);
		} else {
			formatex(menuData, charsmax(menuData), "%L", id, "CSGO_CORE_SET_ITEM2", skin[SKIN_NAME], skin[SKIN_WEAPON_SHORT], skin[SKIN_RARITY]);
		}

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

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public set_weapon_skin_handle(id, menu, item)
{
	if (!is_user_connected(id) || end) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new reopenWeapon[32];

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

	// Meni se NE zatvara posle izmene: odmah se ponovo prikaze sa
	// osvezenim [OPREMLJENO] markerom, da moze da se prelistava vise skinova.
	menu_destroy(menu);

	if (is_user_connected(id) && !end) {
		set_weapon_skin(id, reopenWeapon);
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

	if (equal(weapon, KNIFE))
		formatex(weaponLabel, charsmax(weaponLabel), "%L", id, "CSGO_CORE_KNIVES");
	else
		copy(weaponLabel, charsmax(weaponLabel), weapon);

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

