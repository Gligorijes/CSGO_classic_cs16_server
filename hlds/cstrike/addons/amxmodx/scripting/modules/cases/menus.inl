// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_cases — Menus Module
// Box open/buy menus, rolling, inventory and admin give commands.


// Custom (Gl): puni naziv itema u case poruci (oruzje | skin) + rarity na srpskom.
new const caseWeaponShorts[][] = {
	"AK47", "M4A1", "M4A4", "AWP", "DEAGLE", "USP", "GLOCK18", "GALIL", "FAMAS", "P90", "MP5NAVY",
	"UMP45", "MAC10", "TMP", "SCOUT", "AUG", "SG552", "P228", "FIVESEVEN", "ELITE", "M3", "XM1014",
	"M249", "SG550", "G3SG1"
};
new const caseWeaponDisplays[][] = {
	"AK-47", "M4A1-S", "M4A4", "AWP", "Desert Eagle", "USP-S", "Glock-18", "Galil AR", "FAMAS", "P90", "MP5-Navy",
	"UMP-45", "MAC-10", "TMP", "Scout", "AUG", "SG 552", "P228", "Five-SeveN", "Dual Berettas", "M3 Super 90", "XM1014",
	"M249", "SG 550", "G3SG1"
};
new const caseKnifeShorts[][] = {
	"KNIFE", "KNIFE_BAYONET", "KNIFE_BOWIE", "KNIFE_BUTTERFLY", "KNIFE_DAGGERS", "KNIFE_FALCHION", "KNIFE_FLIP",
	"KNIFE_GUT", "KNIFE_HUNTSMAN", "KNIFE_KARAMBIT", "KNIFE_M9_BAYONET", "KNIFE_NAVAJA", "KNIFE_NOMAD",
	"KNIFE_PARACORD", "KNIFE_SKELETON", "KNIFE_STILETTO", "KNIFE_SURVIVAL", "KNIFE_TALON", "KNIFE_URSUS"
};
new const caseKnifeDisplays[][] = {
	"Knife", "Bayonet", "Bowie Knife", "Butterfly Knife", "Shadow Daggers", "Falchion Knife", "Flip Knife",
	"Gut Knife", "Huntsman Knife", "Karambit", "M9 Bayonet", "Navaja Knife", "Nomad Knife",
	"Paracord Knife", "Skeleton Knife", "Stiletto Knife", "Survival Knife", "Talon Knife", "Ursus Knife"
};
new const caseRarityNames[][] = {
	"Obicno", "Neuobicajeno", "Retko", "Mitsko", "Legendarno", "Drevno", "Izuzetno retko", "Imortalno"
};

stock CaseWeaponDisplay(weapon[], output[], len)
{
	for (new i = 0; i < sizeof caseWeaponShorts; i++) {
		if (equali(weapon, caseWeaponShorts[i])) {
			copy(output, len, caseWeaponDisplays[i]);
			return;
		}
	}

	for (new i = 0; i < sizeof caseKnifeShorts; i++) {
		if (equali(weapon, caseKnifeShorts[i])) {
			copy(output, len, caseKnifeDisplays[i]);
			return;
		}
	}

	if (equal(weapon, "RANDOM")) {
		copy(output, len, "Random");
		return;
	}

	if (weapon[0])
		copy(output, len, weapon);
	else
		copy(output, len, "Nepoznato oruzje");
}

public cases_menu(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

	if (!sqlConnected) {
		client_print_color(id, id, "%s Inventory is still loading, try again in a moment.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	new menuData[128], menu = menu_create("CS:GO Cases^n\yCases and keys for your favourite skins!", "cases_menu_handle");

	// Custom (Gl): kutije se vise NE kupuju — dobijaju se kao nagrada
	// (MVP mape, daily reward, level-up). U meniju ostaje SAMO kupovina ključa.
	formatex(menuData, charsmax(menuData), "\wBuy a key \y[%.2f %s]", caseKeyPrice, CURRENCY_SYMBOL);
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "\wOpen a case (instant)");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "\wShow my inventory");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public cases_menu_handle(id, menu, item)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	menu_destroy(menu);

	switch (item) {
		case 0: cases_buy_menu(id);
		case 1: cases_open_menu(id);
		case 2: cases_show_inventory(id);
	}

	return PLUGIN_HANDLED;
}

// BUY: samo ključ (kutije su nagrada) — cena se oduzima preko native-a
public cases_buy_menu(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

	new menuData[128], menu = menu_create("Buy a key for a case type:", "cases_buy_menu_handle");

	for (new i = 0; i < sizeof caseTypes; i++) {
		formatex(menuData, charsmax(menuData), "\w%s key \y[%.2f %s]", caseTypes[i][CASE_NAME], caseKeyPrice, CURRENCY_SYMBOL);
		menu_additem(menu, menuData);
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public cases_buy_menu_handle(id, menu, item)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	menu_destroy(menu);

	if (item < 0 || item >= sizeof caseTypes) return PLUGIN_HANDLED;

	new Float:total = caseKeyPrice;

	if (csgo_get_money(id) < total) {
		client_print_color(id, id, "%s You need ^3%.2f %s^1 but only have ^3%.2f %s^1.", CHAT_PREFIX, total, CURRENCY_SYMBOL, csgo_get_money(id), CURRENCY_SYMBOL);

		return PLUGIN_HANDLED;
	}

	csgo_add_money(id, -total);

	// Custom (Gl): samo ključ — kutije dolaze iz MVP / daily / level up
	playerData[id][PCASE_KEY][item]++;

	save_inventory(id);

	client_print_color(id, id, "%s Bought a ^3%s^1 key for ^3%.2f %s^1.", CHAT_PREFIX, caseTypes[item][CASE_NAME], total, CURRENCY_SYMBOL);

	log_to_file("csgo-case.log", "Player %s bought key for case type %i (%s) for %.2f Euro", playerName[id], item + 1, caseTypes[item][CASE_NAME], total);

	cases_menu(id);

	return PLUGIN_HANDLED;
}

// OPEN: consumes 1 case + 1 key, instant RNG roll, gives the skin via native
public cases_open_menu(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

	new menuData[128], menu = menu_create("Choose a case to open:", "cases_open_menu_handle");

	for (new i = 0; i < sizeof caseTypes; i++) {
		formatex(menuData, charsmax(menuData), "\w%s \y[cases: %d, keys: %d]", caseTypes[i][CASE_NAME], playerData[id][PCASE_CASE][i], playerData[id][PCASE_KEY][i]);
		menu_additem(menu, menuData);
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public cases_open_menu_handle(id, menu, item)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	menu_destroy(menu);

	if (item < 0 || item >= sizeof caseTypes) return PLUGIN_HANDLED;

	if (!playerData[id][PCASE_CASE][item]) {
		client_print_color(id, id, "%s You have no ^3%s^1. Cases are rewards (MVP / daily / level up), only keys are sold.", CHAT_PREFIX, caseTypes[item][CASE_NAME]);

		return PLUGIN_HANDLED;
	}

	if (!playerData[id][PCASE_KEY][item]) {
		client_print_color(id, id, "%s You need a ^3case key^1 to open this case!", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	open_case(id, item);

	cases_menu(id);

	return PLUGIN_HANDLED;
}

// INSTANT open — no animation, RNG roll and instant reward
open_case(id, caseType)
{
	if (!is_user_connected(id) || !csgo_check_account(id)) return;

	// Custom (Gl): otvaranje kutije je inventory akcija, ne gameplay nagrada.
	// Ne sme da zavisi od warmup/knife runde ili broja igraca — ranije je
	// solo test uvek dobijao "Rewards are disabled in this mode.".

	if (!playerData[id][PCASE_CASE][caseType] || !playerData[id][PCASE_KEY][caseType]) return;

	playerData[id][PCASE_CASE][caseType]--;
	playerData[id][PCASE_KEY][caseType]--;

	save_inventory(id);

	emit_sound(id, CHAN_ITEM, "items/gunpickup2.wav", 1.0, 0.8, SND_SPAWNING, PITCH_NORM);

	new skinId = roll_case_skin(id, caseType);

	if (skinId < 0) {
		client_print_color(id, id, "%s The case was empty (you already own every skin in this pool).", CHAT_PREFIX);

		// Vrati kljuc i kutiju ako ne moze da dobije nagradu
		playerData[id][PCASE_CASE][caseType]++;
		playerData[id][PCASE_KEY][caseType]++;
		save_inventory(id);

		return;
	}

	new skin[skinsInfo];

	ArrayGetArray(skins, skinId, skin);

	// Custom (Gl) fix: proveri rezultat dodele pre nego sto se skin upise u
	// lokalni cache; ranije se cache i najava desavali i kada core odbije
	// dodelu (npr. multiple skins off), pa je igrac gubio kutiju bez skina.
	if (!csgo_give_skin(id, skinId)) {
		playerData[id][PCASE_CASE][caseType]++;
		playerData[id][PCASE_KEY][caseType]++;
		save_inventory(id);

		client_print_color(id, id, "%s Could not add the skin to your inventory (already owned?). The case and key were refunded.", CHAT_PREFIX);

		return;
	}

	ArrayPushString(playerSkins[id], skin[SKIN_NAME]);

	new bool:statTrak = (stTrakChance > 0 && random_num(1, 100) <= stTrakChance);

	if (statTrak) csgo_mark_skin_stattrak(id, skinId);

	new weaponDisplay[32], itemName[128], rarityName[32], rarityIdx = skin[SKIN_RARITY];

	CaseWeaponDisplay(skin[SKIN_WEAPON], weaponDisplay, charsmax(weaponDisplay));

	if (rarityIdx < 1) rarityIdx = 1;
	else if (rarityIdx > sizeof caseRarityNames) rarityIdx = sizeof caseRarityNames;

	copy(rarityName, charsmax(rarityName), caseRarityNames[rarityIdx - 1]);

	if (statTrak)
		formatex(itemName, charsmax(itemName), "StatTrak(TM) %s | %s", weaponDisplay, skin[SKIN_NAME]);
	else
		formatex(itemName, charsmax(itemName), "%s | %s", weaponDisplay, skin[SKIN_NAME]);

	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || is_user_hltv(player) || is_user_bot(player)) continue;

		client_print_color(player, id, "%s %s je otvorio %s i dobio: ^3%s^1 (%s).", CHAT_PREFIX, playerName[id], caseTypes[caseType][CASE_NAME], itemName, rarityName);
	}

	set_hudmessage(255, 215, 0, -1.0, 0.30, 0, 6.0, 4.5, 0.1, 0.1, -1);
	show_hudmessage(id, "Dobio si: %s^n(%s)", itemName, rarityName);

	log_to_file("csgo-case.log", "Player %s opened case type %i (%s) and got skin %s | %s (%i rarity%s)", playerName[id], caseType + 1, caseTypes[caseType][CASE_NAME], weaponDisplay, skin[SKIN_NAME], skin[SKIN_RARITY], statTrak ? " StatTrak" : "");
}

// Roll the rarity first, then pick a random skin of that rarity the player doesn't own from the case weapon pool
stock roll_case_skin(id, caseType)
{
	new maxRarity = caseTypes[caseType][CASE_MAX_RARITY], skin[skinsInfo];
	new availablePerRarity[9]; // index = rarity
	new Float:totalOdds = 0.0;

	// 1) Prebroj dostupne skinove po raritetu
	for (new i = 0; i < ArraySize(skins); i++) {
		ArrayGetArray(skins, i, skin);

		if (skin[SKIN_RARITY] < 1 || skin[SKIN_RARITY] > maxRarity || skin[SKIN_RARITY] == RARITY_IMMORTAL || has_skin(id, i)) continue;

		availablePerRarity[skin[SKIN_RARITY]]++;
	}

	// 2) Saberi rarityOdds samo za raritete sa bar jednim dostupnim skinom
	for (new r = 1; r <= maxRarity; r++) {
		if (availablePerRarity[r] > 0) {
			totalOdds += rarityOdds[r];
		}
	}

	if (totalOdds <= 0.0) return -1;

	// 3) Izvuci raritet
	new Float:roll = random_float(0.0, totalOdds);
	new Float:accum = 0.0;
	new chosenRarity = -1;

	for (new r = 1; r <= maxRarity; r++) {
		if (availablePerRarity[r] == 0) continue;

		accum += rarityOdds[r];
		if (accum >= roll) {
			chosenRarity = r;
			break;
		}
	}

	if (chosenRarity == -1) return -1;

	// 4) Izaberi random skin tog rariteta
	new candidates[128], count = 0;
	for (new i = 0; i < ArraySize(skins) && count < 128; i++) {
		ArrayGetArray(skins, i, skin);

		if (skin[SKIN_RARITY] == chosenRarity && !has_skin(id, i))
			candidates[count++] = i;
	}

	if (!count) return -1;

	return candidates[random(count)];
}

// Checks whether the player already owns a skin.
// Custom (Gl): koristi core native (weapon+skin par) umesto poredjenja samo
// po imenu skina. U csgo_skins.ini postoji 100+ istih imena na razlicitim
// oruzjima (npr. "Dragon Lore" AK/AWP), pa je stari name-only cache bio
// pogresan.
stock has_skin(id, skinId)
{
	if (skinId < 0 || skinId >= ArraySize(skins)) return 0;

	return csgo_get_skin_count(id, skinId) > 0;
}

// SHOW INVENTORY: case + key counts per type
public cases_show_inventory(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

	client_print_color(id, id, "%s ===== Case inventory =====", CHAT_PREFIX);

	for (new i = 0; i < sizeof caseTypes; i++) {
		client_print_color(id, id, "%s %s: ^3%d cases^1, ^3%d keys^1", CHAT_PREFIX, caseTypes[i][CASE_NAME], playerData[id][PCASE_CASE][i], playerData[id][PCASE_KEY][i]);
	}

	client_print_color(id, id, "%s Total skins owned: ^3%d^1", CHAT_PREFIX, csgo_get_owned_skin_count(id));

	cases_menu(id);

	return PLUGIN_HANDLED;
}

// ADMIN: amx_case_give <name/#id> <type> <count> — gives cases
public cmd_case_give(id, level, cid)
{
	if (!(get_user_flags(id) & level)) return PLUGIN_HANDLED;

	new targetName[32], targetType[4], targetCount[8];

	read_argv(1, targetName, charsmax(targetName));
	read_argv(2, targetType, charsmax(targetType));
	read_argv(3, targetCount, charsmax(targetCount));

	new target = cmd_target(id, targetName, 0);

	if (!target) {
		console_print(id, "%s Player not found.", CONSOLE_PREFIX);

		return PLUGIN_HANDLED;
	}

	new caseType = str_to_num(targetType) - 1, count = str_to_num(targetCount);

	if (caseType < 0 || caseType >= sizeof caseTypes || count < 1) {
		console_print(id, "%s Usage: amx_case_give <name/#id> <type 1-%i> <count>", CONSOLE_PREFIX, sizeof caseTypes);

		return PLUGIN_HANDLED;
	}

	playerData[target][PCASE_CASE][caseType] += count;

	save_inventory(target);

	console_print(id, "%s Gave %i x %s to %s.", CONSOLE_PREFIX, count, caseTypes[caseType][CASE_NAME], playerName[target]);
	client_print_color(target, target, "%s Admin gave you ^3%i x %s^1.", CHAT_PREFIX, count, caseTypes[caseType][CASE_NAME]);

	log_to_file("csgo-admin.log", "Admin %s gave %i x %s (cases) to player %s.", playerName[id], count, caseTypes[caseType][CASE_NAME], playerName[target]);

	return PLUGIN_HANDLED;
}

// ADMIN: amx_case_give_key <name/#id> <type> <count> — gives keys
public cmd_case_give_key(id, level, cid)
{
	if (!(get_user_flags(id) & level)) return PLUGIN_HANDLED;

	new targetName[32], targetType[4], targetCount[8];

	read_argv(1, targetName, charsmax(targetName));
	read_argv(2, targetType, charsmax(targetType));
	read_argv(3, targetCount, charsmax(targetCount));

	new target = cmd_target(id, targetName, 0);

	if (!target) {
		console_print(id, "%s Player not found.", CONSOLE_PREFIX);

		return PLUGIN_HANDLED;
	}

	new caseType = str_to_num(targetType) - 1, count = str_to_num(targetCount);

	if (caseType < 0 || caseType >= sizeof caseTypes || count < 1) {
		console_print(id, "%s Usage: amx_case_give_key <name/#id> <type 1-%i> <count>", CONSOLE_PREFIX, sizeof caseTypes);

		return PLUGIN_HANDLED;
	}

	playerData[target][PCASE_KEY][caseType] += count;

	save_inventory(target);

	console_print(id, "%s Gave %i x %s key to %s.", CONSOLE_PREFIX, count, caseTypes[caseType][CASE_NAME], playerName[target]);
	client_print_color(target, target, "%s Admin gave you ^3%i x %s key^1.", CHAT_PREFIX, count, caseTypes[caseType][CASE_NAME]);

	log_to_file("csgo-admin.log", "Admin %s gave %i x %s (keys) to player %s.", playerName[id], count, caseTypes[caseType][CASE_NAME], playerName[target]);

	return PLUGIN_HANDLED;
}
