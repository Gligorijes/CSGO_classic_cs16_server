#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>
#include <sqlx>
#include <csgo_db>
#include <csgomod>

#define PLUGIN	"CS:GO Trade"
#define AUTHOR	"O'Zone"

// Safety caps
#define MAX_TRADE_ITEMS	32		// max skins offered by a single side
#define MAX_SKIN_MAP		2048		// max skins loaded from csgo_skins.ini
#define MAX_OFFER_AGG		64		// max aggregated (skin, owner) pairs during verification
#define SKIN_INVALID		-1

// Trade session states
enum _:tradeStates { TRADE_NONE, TRADE_BUILD, TRADE_REVIEW, TRADE_CONFIRM, TRADE_EXECUTING };

// One trade session per initiating player slot
enum _:sessionInfo {
	bool:ACTIVE,
	INITIATOR,
	TARGET,
	STATE,
	bool:INIT_CONFIRMED,
	bool:TARGET_CONFIRMED,
	bool:TARGET_READY,
	bool:EXECUTING,
	Float:INIT_EURO,
	Float:TARGET_EURO
};

new const commandTrade[][] = { "say /trade", "say_team /trade", "say /wymiana", "say_team /wymiana", "trade" };

new tradeSession[MAX_PLAYERS + 1][sessionInfo];
new Array:sessionInitSkins[MAX_PLAYERS + 1], Array:sessionTargetSkins[MAX_PLAYERS + 1];
new playerName[MAX_PLAYERS + 1][32], playerSafeName[MAX_PLAYERS + 1][64], playerSteamId[MAX_PLAYERS + 1][35];
new Array:invIds[MAX_PLAYERS + 1], Array:invWeapons[MAX_PLAYERS + 1], Array:invNames[MAX_PLAYERS + 1], Array:invCounts[MAX_PLAYERS + 1];
new bool:invLoading[MAX_PLAYERS + 1];
new skinMapName[MAX_SKIN_MAP][64], skinMapWeapon[MAX_SKIN_MAP][32], skinMapCount;
new Handle:sql, bool:sqlConnected, saveType, tradeEnabled, multipleSkins;

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	for (new i; i < sizeof commandTrade; i++) register_clcmd(commandTrade[i], "cmd_trade");

	register_clcmd("TRADE_EURO", "trade_euro_input");

	bind_pcvar_num(get_cvar_pointer("csgo_save_type"), saveType);
	bind_pcvar_num(get_cvar_pointer("csgo_multiple_skins"), multipleSkins);
	bind_pcvar_num(create_cvar("csgo_trade_enabled", "1"), tradeEnabled);

	for (new i = 1; i <= MAX_PLAYERS; i++) {
		sessionInitSkins[i] = ArrayCreate();
		sessionTargetSkins[i] = ArrayCreate();
		invIds[i] = ArrayCreate();
		invWeapons[i] = ArrayCreate(32);
		invNames[i] = ArrayCreate(64);
		invCounts[i] = ArrayCreate();
	}
}

public plugin_cfg()
{
	load_skin_map();

	set_task(0.1, "sql_init");
}

public sql_init()
{
	// Custom (Gl): zajednicki DB sloj (csgo_db.amxx) — handleovi su vlasnistvo csgo_db.
	sql = csgo_db_sql();

	if (csgo_db_connection() == Empty_Handle) {
		log_to_file("csgo-error.log", "[CS:GO Trade] Init SQL Error: shared connection unavailable (pogledaj [CS:GO DB] u logu)");

		return;
	}

	sqlConnected = true;
}

public client_putinserver(id)
{
	reset_session(id);
	clear_inventory(id);

	invLoading[id] = false;

	if (is_user_hltv(id) || is_user_bot(id)) return;

	get_user_authid(id, playerSteamId[id], charsmax(playerSteamId[]));
	get_user_name(id, playerName[id], charsmax(playerName[]));

	mysql_escape_string(playerName[id], playerSafeName[id], charsmax(playerSafeName[]));
}

public client_disconnected(id)
{
	// Disconnect cancels the session (both as initiator and as target)
	cancel_trade_with(id);

	clear_inventory(id);
}

// Loads the (weapon, skin name) -> skin id map from the csgo_skins.ini file.
// The order of the skin lines in the ini is the same order the core plugin
// pushes skins into its array, so the index used here matches the skin id.
stock load_skin_map()
{
	new file[128], lineData[512], weapon[32], shortWeapon[32], skinName[64], temp[128];

	get_localinfo("amxx_configsdir", file, charsmax(file));
	format(file, charsmax(file), "%s/csgo_skins.ini", file);

	if (!file_exists(file)) {
		log_to_file("csgo-error.log", "[CS:GO Trade] No skins configuration file csgo_skins.ini!");

		return;
	}

	new fileOpen = fopen(file, "r");

	skinMapCount = 0;

	while (!feof(fileOpen)) {
		fgets(fileOpen, lineData, charsmax(lineData));
		trim(lineData);

		if (!lineData[0] || lineData[0] == ';' || lineData[0] == '^0' || lineData[0] == '/') continue;

		if (lineData[0] == '[') {
			replace_all(lineData, charsmax(lineData), "[", "");
			replace_all(lineData, charsmax(lineData), "]", "");

			split(lineData, weapon, charsmax(weapon), temp, charsmax(temp), " - ");
			replace_all(weapon, charsmax(weapon), "_", " ");

			if (containi(weapon, "KNIFE") != -1) copy(shortWeapon, charsmax(shortWeapon), "KNIFE");
			else if (containi(weapon, "M4A4") != -1) copy(shortWeapon, charsmax(shortWeapon), "M4A1");
			else copy(shortWeapon, charsmax(shortWeapon), weapon);

			continue;
		}

		if (containi(lineData, "SKINS_PATHS") != -1) continue;

		// Skin line - the first quoted token is the skin name
		new start = -1, endPos = -1;

		for (new i = 0; lineData[i]; i++) {
			if (lineData[i] != '"') continue;

			if (start == -1) start = i + 1;
			else {
				endPos = i;
				break;
			}
		}

		if (start == -1 || endPos == -1) continue;

		new nameLength = endPos - start;

		if (nameLength <= 0 || nameLength >= charsmax(skinName)) continue;

		copy(skinName, nameLength + 1, lineData[start]);

		if (skinMapCount >= MAX_SKIN_MAP) {
			log_to_file("csgo-error.log", "[CS:GO Trade] Skin map limit (%d) reached, some skins may be untradeable!", MAX_SKIN_MAP);

			break;
		}

		copy(skinMapName[skinMapCount], charsmax(skinMapName[]), skinName);
		copy(skinMapWeapon[skinMapCount], charsmax(skinMapWeapon[]), shortWeapon);
		skinMapCount++;
	}

	fclose(fileOpen);

	log_amx("Trade: loaded %i skins for trading.", skinMapCount);
}

stock find_skin_id(const weapon[], const name[])
{
	for (new i = 0; i < skinMapCount; i++) {
		if (equali(name, skinMapName[i]) && equali(weapon, skinMapWeapon[i])) return i;
	}

	return SKIN_INVALID;
}

stock get_skin_info(skinId, name[], nameLength, weapon[], weaponLength)
{
	if (skinId < 0 || skinId >= skinMapCount) {
		formatex(name, nameLength, "Unknown");
		formatex(weapon, weaponLength, "Unknown");

		return;
	}

	copy(name, nameLength, skinMapName[skinId]);
	copy(weapon, weaponLength, skinMapWeapon[skinId]);
}

// Session helpers

// Returns the initiator slot of the session the player takes part in (0 = none)
stock find_session(id)
{
	for (new i = 1; i <= MAX_PLAYERS; i++) {
		if (!tradeSession[i][ACTIVE]) continue;
		if (tradeSession[i][INITIATOR] == id || tradeSession[i][TARGET] == id) return i;
	}

	return 0;
}

// Returns 1 when the player is the initiator of the session, 2 when the target
stock side_of(id, initiator)
{
	if (tradeSession[initiator][INITIATOR] == id) return 1;

	return 2;
}

// Skin array of the given side (1 = initiator, 2 = target)
stock Array:side_skins(initiator, side)
{
	if (side == 1) return sessionInitSkins[initiator];

	return sessionTargetSkins[initiator];
}

// Euro offer of the given side
stock Float:side_euro(initiator, side)
{
	if (side == 1) return tradeSession[initiator][INIT_EURO];

	return tradeSession[initiator][TARGET_EURO];
}

stock set_side_euro(initiator, side, Float:amount)
{
	if (side == 1) tradeSession[initiator][INIT_EURO] = amount;
	else tradeSession[initiator][TARGET_EURO] = amount;
}

stock reset_session(id)
{
	if (!tradeSession[id][ACTIVE]) return;

	ArrayClear(sessionInitSkins[id]);
	ArrayClear(sessionTargetSkins[id]);
	tradeSession[id][ACTIVE] = false;
	tradeSession[id][STATE] = TRADE_NONE;
	tradeSession[id][INITIATOR] = 0;
	tradeSession[id][TARGET] = 0;
}

// Any change of the offer invalidates the confirmations of both sides
stock invalidate_confirmations(initiator)
{
	tradeSession[initiator][INIT_CONFIRMED] = false;
	tradeSession[initiator][TARGET_CONFIRMED] = false;
}

// Cancels the session the player takes part in and notifies the other side
stock cancel_trade_with(id, left = 0)
{
	new initiator = find_session(id);

	if (!initiator) return;

	new initId = tradeSession[initiator][INITIATOR], targetId = tradeSession[initiator][TARGET], other = initId == id ? targetId : initId;

	if (is_user_connected(other)) client_print_color(other, other, "%s Trade with %s was cancelled.", CHAT_PREFIX, playerName[id]);

	log_to_file("csgo-trade.log", "Trade cancelled between %s and %s (%s).", playerName[initId], playerName[targetId], left ? "disconnect" : "cancel");

	reset_session(initiator);
}

stock clear_inventory(id)
{
	if (invIds[id]) ArrayClear(invIds[id]);
	if (invWeapons[id]) ArrayClear(invWeapons[id]);
	if (invNames[id]) ArrayClear(invNames[id]);
	if (invCounts[id]) ArrayClear(invCounts[id]);
}

// Commands

// Checks if the player can be invited into a new trade (connected human, not in a session already)
stock can_trade_with(player)
{
	if (!is_user_connected(player) || is_user_bot(player) || is_user_hltv(player)) return false;

	if (find_session(player)) return false;

	return true;
}

public cmd_trade(id)
{
	if (!tradeEnabled) {
		client_print_color(id, id, "%s Trading is disabled on this server.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id)) return PLUGIN_HANDLED;

	if (!csgo_check_account(id)) return PLUGIN_HANDLED;

	if (find_session(id)) {
		client_print_color(id, id, "%s You are already in a trade session.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	new args[64];

	read_args(args, charsmax(args));
	remove_quotes(args);
	trim(args);

	new target = 0;

	if (args[0] == '#') {
		new index = str_to_num(args[1]);

		if (index > 0 && index <= MAX_PLAYERS && index != id && can_trade_with(index)) target = index;
	} else if (args[0]) {
		for (new player = 1; player <= MAX_PLAYERS; player++) {
			if (player == id || !can_trade_with(player)) continue;
			if (containi(playerName[player], args) != -1) {
				target = player;
				break;
			}
		}
	}

	if (args[0] && !target) {
		client_print_color(id, id, "%s Player not found - use /trade to pick from the list.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	if (target) start_session(id, target);
	else show_picker(id);

	return PLUGIN_HANDLED;
}

stock start_session(initiator, target)
{
	if (!is_user_connected(initiator) || !is_user_connected(target) || initiator == target || is_user_bot(target) || is_user_hltv(target)) return;

	tradeSession[initiator][ACTIVE] = true;
	tradeSession[initiator][INITIATOR] = initiator;
	tradeSession[initiator][TARGET] = target;
	tradeSession[initiator][STATE] = TRADE_BUILD;
	tradeSession[initiator][INIT_CONFIRMED] = false;
	tradeSession[initiator][TARGET_CONFIRMED] = false;
	tradeSession[initiator][TARGET_READY] = false;
	tradeSession[initiator][EXECUTING] = false;
	tradeSession[initiator][INIT_EURO] = 0.0;
	tradeSession[initiator][TARGET_EURO] = 0.0;

	ArrayClear(sessionInitSkins[initiator]);
	ArrayClear(sessionTargetSkins[initiator]);

	client_print_color(initiator, initiator, "%s Trade session with %s opened - build your offer.", CHAT_PREFIX, playerName[target]);
	client_print_color(target, target, "%s %s wants to trade with you.", CHAT_PREFIX, playerName[initiator]);

	show_builder(initiator);
}

// Menus

stock show_picker(id)
{
	new menu = menu_create("TRADE - PICK A PLAYER", "trade_picker_handle"), itemData[4], players;

	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || is_user_bot(player) || is_user_hltv(player) || player == id) continue;

		num_to_str(player, itemData, charsmax(itemData));
		menu_additem(menu, playerName[player], itemData);

		players++;
	}

	menu_setprop(menu, MPROP_EXITNAME, "Close");

	if (!players) {
		menu_destroy(menu);
		client_print_color(id, id, "%s There is nobody to trade with.", CHAT_PREFIX);

		return;
	}

	menu_display(id, menu);
}

public trade_picker_handle(id, menu, item)
{
	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemData[4], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);
	menu_destroy(menu);

	new target = str_to_num(itemData);

	if (!is_user_connected(id) || target == id || !can_trade_with(target)) {
		client_print_color(id, id, "%s That player is not available anymore.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	if (find_session(id)) {
		client_print_color(id, id, "%s You are already in a trade session.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	start_session(id, target);

	return PLUGIN_HANDLED;
}

stock show_builder(id)
{
	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) return;

	new side = side_of(id, initiator);
	new skins = ArraySize(side_skins(initiator, side));
	new Float:euro = side_euro(initiator, side);

	new itemText[96], menu = menu_create("\yTRADE BUILDER^n\wYour side:", "trade_builder_handle");

	menu_additem(menu, "Add skin from your inventory", "add_skin");

	formatex(itemText, charsmax(itemText), "Add euro (current: %.2f)", euro);
	menu_additem(menu, itemText, "add_euro");

	if (skins || euro >= 0.01) menu_additem(menu, "Remove item from your side", "remove");
	else menu_additem(menu, "Remove item (side is empty)", "remove_disabled");

	if (side == 1 && tradeSession[initiator][STATE] == TRADE_BUILD) menu_additem(menu, "SEND OFFER", "send");
	else menu_additem(menu, "CONFIRM MY SIDE", "send");

	menu_additem(menu, "Cancel trade", "cancel");

	menu_setprop(menu, MPROP_EXITNAME, "Close");

	menu_display(id, menu);
}

public trade_builder_handle(id, menu, item)
{
	new initiator = find_session(id);

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		// The target gets his offer review menu back when he leaves the builder
		if (initiator && tradeSession[initiator][STATE] == TRADE_REVIEW && side_of(id, initiator) == 2) show_offer_menu(id);

		return PLUGIN_HANDLED;
	}

	new itemData[24], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);

	menu_destroy(menu);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return PLUGIN_HANDLED;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) {
		cancel_trade_with(initiator);

		return PLUGIN_HANDLED;
	}

	new side = side_of(id, initiator);

	if (equal(itemData, "add_skin")) load_inventory(id);
	else if (equal(itemData, "add_euro")) {
		client_print_color(id, id, "%s Type the euro amount you want to offer.", CHAT_PREFIX);
		client_cmd(id, "messagemode TRADE_EURO");
	} else if (equal(itemData, "remove")) show_remove_menu(id);
	else if (equal(itemData, "remove_disabled")) {
		client_print_color(id, id, "%s Your side is empty - nothing to remove.", CHAT_PREFIX);
		show_builder(id);
	} else if (equal(itemData, "send")) builder_send(id, initiator, side);
	else if (equal(itemData, "cancel")) cancel_trade_with(id);

	return PLUGIN_HANDLED;
}

// ADD SKIN: the player picks a skin from his own inventory (loaded via SQL)
stock load_inventory(id)
{
	if (invLoading[id]) {
		client_print_color(id, id, "%s Your inventory is still loading, please wait.", CHAT_PREFIX);

		return;
	}

	new initiator = find_session(id);

	if (!initiator) return;

	if (!sqlConnected) {
		client_print_color(id, id, "%s Database is not connected.", CHAT_PREFIX);

		return;
	}

	invLoading[id] = true;

	new queryData[256], data[2];

	data[0] = id;

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE `name` = ^"%s^";", playerSafeName[id]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE `steamid` = ^"%s^";", playerSteamId[id]);
	}

	SQL_ThreadQuery(sql, "load_inventory_handle", queryData, data, sizeof(data));
}

public load_inventory_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	new id = data[0];

	// Async handler can arrive after the player left - never touch a stale slot
	if (!is_user_connected(id)) return;

	invLoading[id] = false;

	if (failState) {
		log_to_file("csgo-trade.log", "[CS:GO Trade] Inventory query failed for %s: %s (%d)", playerName[id], error, errorNum);
		client_print_color(id, id, "%s Could not load your inventory.", CHAT_PREFIX);

		return;
	}

	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return;

	clear_inventory(id);

	new weapon[32], skin[64], count, skinId;

	while (SQL_MoreResults(query)) {
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "weapon"), weapon, charsmax(weapon));

		SQL_ReadResult(query, SQL_FieldNameToNum(query, "skin"), skin, charsmax(skin));
		count = SQL_ReadResult(query, SQL_FieldNameToNum(query, "count"));

		SQL_NextRow(query);

		// Equipped (ACTIVE) rows are not part of the tradable inventory
		if (contain(weapon, "ACTIVE") != -1) continue;

		if (count < 1) count = 1;

		skinId = find_skin_id(weapon, skin);

		if (skinId == SKIN_INVALID) continue;

		ArrayPushCell(invIds[id], skinId);
		ArrayPushString(invWeapons[id], weapon);
		ArrayPushString(invNames[id], skin);
		ArrayPushCell(invCounts[id], count);
	}

	if (!ArraySize(invIds[id])) {
		client_print_color(id, id, "%s You have no skins to offer.", CHAT_PREFIX);
		show_builder(id);

		return;
	}

	new menu = menu_create("ADD SKIN - YOUR INVENTORY", "trade_add_skin_handle"), itemText[192], itemData[8];

	for (new i = 0; i < ArraySize(invIds[id]); i++) {
		ArrayGetString(invNames[id], i, skin, charsmax(skin));
		count = ArrayGetCell(invCounts[id], i);

		formatex(itemText, charsmax(itemText), "%s (x%d)", skin, count);
		num_to_str(i, itemData, charsmax(itemData));

		menu_additem(menu, itemText, itemData);
	}

	menu_setprop(menu, MPROP_EXITNAME, "Back");

	menu_display(id, menu);
}

public trade_add_skin_handle(id, menu, item)
{
	if (item == MENU_EXIT) {
		menu_destroy(menu);
		show_builder(id);

		return PLUGIN_HANDLED;
	}

	new itemData[8], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);
	menu_destroy(menu);

	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return PLUGIN_HANDLED;

	new index = str_to_num(itemData);

	if (index < 0 || index >= ArraySize(invIds[id])) return PLUGIN_HANDLED;

	new side = side_of(id, initiator), Array:skins = side_skins(initiator, side);

	if (ArraySize(skins) >= MAX_TRADE_ITEMS) {
		client_print_color(id, id, "%s You can offer at most %d skins.", CHAT_PREFIX, MAX_TRADE_ITEMS);

		return PLUGIN_HANDLED;
	}

	ArrayPushCell(skins, ArrayGetCell(invIds[id], index));

	invalidate_confirmations(initiator);

	client_print_color(id, id, "%s Skin added to your offer.", CHAT_PREFIX);

	show_builder(id);

	return PLUGIN_HANDLED;
}

// ADD EUR input (messagemode)
public trade_euro_input(id)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return PLUGIN_HANDLED;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) {
		cancel_trade_with(initiator);

		return PLUGIN_HANDLED;
	}

	new input[16], Float:amount;

	read_args(input, charsmax(input));
	remove_quotes(input);
	trim(input);

	amount = str_to_float(input);

	if (amount < 0.0) amount = 0.0;

	new Float:balance = csgo_get_money(id);

	if (amount > balance) {
		client_print_color(id, id, "%s Not enough money - offer set to your balance (%.2f).", CHAT_PREFIX, balance);
		amount = balance;
	}

	new side = side_of(id, initiator);

	set_side_euro(initiator, side, amount);

	invalidate_confirmations(initiator);

	client_print_color(id, id, "%s Euro offer set to %.2f.", CHAT_PREFIX, amount);

	show_builder(id);

	return PLUGIN_HANDLED;
}

// REMOVE ITEM menu
stock show_remove_menu(id)
{
	new initiator = find_session(id);

	if (!initiator) return;

	new side = side_of(id, initiator), Array:skins = side_skins(initiator, side);
	new Float:euro = side_euro(initiator, side);
	new menu, itemData[8];

	if (ArraySize(skins)) {
		menu = menu_create("REMOVE ITEM - YOUR SIDE", "trade_remove_handle");

		new skinName[64], skinWeapon[32], itemText[128], skinId;

		for (new i = 0; i < ArraySize(skins); i++) {
			skinId = ArrayGetCell(skins, i);
			get_skin_info(skinId, skinName, charsmax(skinName), skinWeapon, charsmax(skinWeapon));

			formatex(itemText, charsmax(itemText), "%s | %s", skinWeapon, skinName);
			num_to_str(i, itemData, charsmax(itemData));

			menu_additem(menu, itemText, itemData);
		}

		if (euro >= 0.01) menu_additem(menu, "offered euro", "euro");
	} else if (euro >= 0.01) {
		menu = menu_create("REMOVE ITEM - YOUR SIDE", "trade_remove_handle");
		menu_additem(menu, "offered euro", "euro");
	} else return;

	menu_setprop(menu, MPROP_EXITNAME, "Back");

	menu_display(id, menu);
}

public trade_remove_handle(id, menu, item)
{
	if (item == MENU_EXIT) {
		menu_destroy(menu);
		show_builder(id);

		return PLUGIN_HANDLED;
	}

	new itemData[8], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);
	menu_destroy(menu);

	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return PLUGIN_HANDLED;

	new side = side_of(id, initiator), Array:skins = side_skins(initiator, side);

	if (equal(itemData, "euro")) set_side_euro(initiator, side, 0.0);
	else {
		new index = str_to_num(itemData);

		if (index < 0 || index >= ArraySize(skins)) return PLUGIN_HANDLED;

		ArrayDeleteItem(skins, index);
	}

	invalidate_confirmations(initiator);

	client_print_color(id, id, "%s Item removed from your offer.", CHAT_PREFIX);

	show_builder(id);

	return PLUGIN_HANDLED;
}

// SEND OFFER / CONFIRM MY SIDE from the builder
stock builder_send(id, initiator, side)
{
	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) {
		cancel_trade_with(initiator);

		return;
	}

	new skins = ArraySize(side_skins(initiator, side));
	new Float:euro = side_euro(initiator, side);

	// Initiator sends his offer for the first time
	if (side == 1 && tradeSession[initiator][STATE] == TRADE_BUILD) {
		if (!skins && euro < 0.01) {
			client_print_color(id, id, "%s Your offer is empty - add a skin or some euro first.", CHAT_PREFIX);
			show_builder(id);

			return;
		}

		invalidate_confirmations(initiator);
		tradeSession[initiator][STATE] = TRADE_REVIEW;

		client_print_color(id, id, "%s Offer sent to %s - waiting for his response.", CHAT_PREFIX, playerName[tradeSession[initiator][TARGET]]);
		show_offer_menu(tradeSession[initiator][TARGET]);

		return;
	}

	// The side is finalized (initiator re-finalize or target finalize)
	if (!skins && euro < 0.01) client_print_color(id, id, "%s Your side is empty - it will be treated as a gift.", CHAT_PREFIX);

	invalidate_confirmations(initiator);
	tradeSession[initiator][STATE] = TRADE_CONFIRM;
	tradeSession[initiator][TARGET_READY] = true;

	client_print_color(tradeSession[initiator][INITIATOR], tradeSession[initiator][INITIATOR], "%s Both sides are ready - confirm the trade.", CHAT_PREFIX);
	client_print_color(tradeSession[initiator][TARGET], tradeSession[initiator][TARGET], "%s Both sides are ready - confirm the trade.", CHAT_PREFIX);

	show_confirm_menu(tradeSession[initiator][INITIATOR]);
	show_confirm_menu(tradeSession[initiator][TARGET]);
}

// Offer review menu for the target
stock show_offer_menu(target)
{
	new initiator = find_session(target);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) return;

	new offerList[192], title[256];

	format_side_list(initiator, 1, offerList, charsmax(offerList));

	formatex(title, charsmax(title), "\yTRADE OFFER^n\w%s offers: %s", playerName[tradeSession[initiator][INITIATOR]], offerList);

	new menu = menu_create(title, "trade_offer_handle");

	if (tradeSession[initiator][TARGET_READY]) menu_additem(menu, "Change my items", "items");
	else menu_additem(menu, "Add my items", "items");

	menu_additem(menu, "Accept offer", "accept");
	menu_additem(menu, "Decline offer", "decline");

	menu_setprop(menu, MPROP_EXITNAME, "Close");
	menu_display(target, menu);
}

public trade_offer_handle(id, menu, item)
{
	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemData[16], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);
	menu_destroy(menu);

	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return PLUGIN_HANDLED;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) {
		cancel_trade_with(initiator);

		return PLUGIN_HANDLED;
	}

	if (equal(itemData, "items")) {
		show_builder(id);

		return PLUGIN_HANDLED;
	}

	if (equal(itemData, "decline")) {
		client_print_color(tradeSession[initiator][INITIATOR], tradeSession[initiator][INITIATOR], "%s %s declined the trade.", CHAT_PREFIX, playerName[id]);
		cancel_trade_with(id);

		return PLUGIN_HANDLED;
	}

	// Accept: when the offer contains items the target builds his own side first
	if (!tradeSession[initiator][TARGET_READY]) {
		client_print_color(id, id, "%s Add the items you want to offer, then press CONFIRM MY SIDE.", CHAT_PREFIX);
		show_builder(id);

		return PLUGIN_HANDLED;
	}

	tradeSession[initiator][TARGET_CONFIRMED] = true;

	if (tradeSession[initiator][INIT_CONFIRMED]) execute_trade(initiator);
	else {
		show_confirm_menu(tradeSession[initiator][INITIATOR]);
		show_confirm_menu(tradeSession[initiator][TARGET]);
	}

	return PLUGIN_HANDLED;
}

// Double confirmation menu for both sides
stock show_confirm_menu(id)
{
	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] != TRADE_CONFIRM) return;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) return;

	new side = side_of(id, initiator), other = side == 1 ? 2 : 1;
	new myList[192], otherList[192], status[16], title[256];

	format_side_list(initiator, side, myList, charsmax(myList));
	format_side_list(initiator, other, otherList, charsmax(otherList));

	if ((side == 1 && tradeSession[initiator][INIT_CONFIRMED]) || (side == 2 && tradeSession[initiator][TARGET_CONFIRMED])) copy(status, charsmax(status), "CONFIRMED");
	else copy(status, charsmax(status), "pending");

	formatex(title, charsmax(title), "\yTRADE CONFIRM^n\wYour side (%s): %s^nTheir side: %s", status, myList, otherList);

	new menu = menu_create(title, "trade_confirm_handle");

	menu_additem(menu, "CONFIRM TRADE", "confirm");
	menu_additem(menu, "Change my offer", "change");
	menu_additem(menu, "Cancel trade", "cancel");

	menu_setprop(menu, MPROP_EXITNAME, "Close");
	menu_display(id, menu);
}

public trade_confirm_handle(id, menu, item)
{
	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new itemData[16], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, itemData, charsmax(itemData), _, _, itemCallback);
	menu_destroy(menu);

	new initiator = find_session(id);

	if (!initiator || tradeSession[initiator][STATE] == TRADE_EXECUTING) return PLUGIN_HANDLED;

	if (!is_user_connected(tradeSession[initiator][INITIATOR]) || !is_user_connected(tradeSession[initiator][TARGET])) {
		cancel_trade_with(initiator);

		return PLUGIN_HANDLED;
	}

	new side = side_of(id, initiator);

	if (equal(itemData, "change")) {
		show_builder(id);

		return PLUGIN_HANDLED;
	}

	if (equal(itemData, "cancel")) {
		client_print_color(tradeSession[initiator][INITIATOR] == id ? tradeSession[initiator][TARGET] : tradeSession[initiator][INITIATOR], id,
			"%s %s cancelled the trade.", CHAT_PREFIX, playerName[id]);

		cancel_trade_with(id);

		return PLUGIN_HANDLED;
	}

	if (side == 1) tradeSession[initiator][INIT_CONFIRMED] = true;
	else tradeSession[initiator][TARGET_CONFIRMED] = true;

	if (tradeSession[initiator][INIT_CONFIRMED] && tradeSession[initiator][TARGET_CONFIRMED]) {
		execute_trade(initiator);

		return PLUGIN_HANDLED;
	}

	show_confirm_menu(tradeSession[initiator][INITIATOR]);
	show_confirm_menu(tradeSession[initiator][TARGET]);

	return PLUGIN_HANDLED;
}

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

	new queryData[512], data[2];

	data[0] = initiator;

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

	// Async handler can arrive after the player left - never touch a stale slot
	if (!is_user_connected(initiator)) return;

	if (failState) {
		log_to_file("csgo-trade.log", "[CS:GO Trade] Verification query failed: %s (%d)", error, errorNum);
		trade_abort(initiator, "database error during verification");

		return;
	}

	new initId = tradeSession[initiator][INITIATOR], targetId = tradeSession[initiator][TARGET];

	if (!tradeSession[initiator][ACTIVE] || tradeSession[initiator][STATE] != TRADE_EXECUTING) return;

	if (!is_user_connected(initId) || !is_user_connected(targetId)) {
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

// Applies the trade atomically: verify counts, remove both sides, give both
// sides. If anything fails mid-way, every removed/given skin is rolled back
// before the trade is aborted. Money is only moved after all skins succeed.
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

	// 2) Verify with the core inventory API that both sides still own every
	//    offered copy (this is the authoritative in-memory count).
	for (new i = 0; i < initSkinsSize && !failureReason[0]; i++) {
		if (csgo_get_skin_count(initId, initCore[i]) < count_offered_copies(initCore, initSkinsSize, initCore[i])) {
			formatex(failureReason, charsmax(failureReason), "%s does not own one of the offered skins anymore", playerName[initId]);
		}
	}

	for (new i = 0; i < targetSkinsSize && !failureReason[0]; i++) {
		if (csgo_get_skin_count(targetId, targetCore[i]) < count_offered_copies(targetCore, targetSkinsSize, targetCore[i])) {
			formatex(failureReason, charsmax(failureReason), "%s does not own one of the offered skins anymore", playerName[targetId]);
		}
	}

	if (failureReason[0]) {
		trade_abort(initiator, failureReason);

		return;
	}

	// 3) Remove both sides, remembering exactly what was removed for rollback.
	new removedInit[MAX_OFFER_AGG], removedInitCount = 0;
	new removedTarget[MAX_OFFER_AGG], removedTargetCount = 0;

	for (new i = 0; i < initSkinsSize; i++) {
		if (!csgo_remove_skin(initId, initCore[i])) {
			formatex(failureReason, charsmax(failureReason), "could not remove a skin from %s", playerName[initId]);
			break;
		}

		removedInit[removedInitCount++] = initCore[i];
	}

	for (new i = 0; i < targetSkinsSize && !failureReason[0]; i++) {
		if (!csgo_remove_skin(targetId, targetCore[i])) {
			formatex(failureReason, charsmax(failureReason), "could not remove a skin from %s", playerName[targetId]);
			break;
		}

		removedTarget[removedTargetCount++] = targetCore[i];
	}

	// 4) Give both sides, remembering what was already handed over.
	new givenTarget[MAX_OFFER_AGG], givenTargetCount = 0;
	new givenInit[MAX_OFFER_AGG], givenInitCount = 0;

	for (new i = 0; i < initSkinsSize && !failureReason[0]; i++) {
		if (!csgo_give_skin(targetId, initCore[i])) {
			formatex(failureReason, charsmax(failureReason), "could not give a skin to %s", playerName[targetId]);
			break;
		}

		givenTarget[givenTargetCount++] = initCore[i];
	}

	for (new i = 0; i < targetSkinsSize && !failureReason[0]; i++) {
		if (!csgo_give_skin(initId, targetCore[i])) {
			formatex(failureReason, charsmax(failureReason), "could not give a skin to %s", playerName[initId]);
			break;
		}

		givenInit[givenInitCount++] = targetCore[i];
	}

	// 5) On any failure, undo the partial trade so nobody loses skins.
	if (failureReason[0]) {
		// Take back skins that were already handed to the wrong side.
		for (new i = 0; i < givenTargetCount; i++) csgo_remove_skin(targetId, givenTarget[i]);
		for (new i = 0; i < givenInitCount; i++) csgo_remove_skin(initId, givenInit[i]);

		// Return every removed skin to its original owner.
		for (new i = 0; i < removedInitCount; i++) csgo_give_skin(initId, removedInit[i]);
		for (new i = 0; i < removedTargetCount; i++) csgo_give_skin(targetId, removedTarget[i]);

		new initList[192], targetList[192];

		format_side_list(initiator, 1, initList, charsmax(initList));
		format_side_list(initiator, 2, targetList, charsmax(targetList));

		log_to_file("csgo-trade.log", "Trade between %s and %s failed mid-way: %s. Rolled back. Items: %s + %.2f EUR vs %s + %.2f EUR.",
			playerName[initId], playerName[targetId], failureReason, initList, tradeSession[initiator][INIT_EURO], targetList, tradeSession[initiator][TARGET_EURO]);

		trade_abort(initiator, failureReason);

		return;
	}

	// 6) All skins moved successfully — now move the money.
	new Float:initEuro = tradeSession[initiator][INIT_EURO], Float:targetEuro = tradeSession[initiator][TARGET_EURO];

	if (initEuro > 0.0) {
		csgo_add_money(targetId, initEuro);
		csgo_add_money(initId, -initEuro);
	}

	if (targetEuro > 0.0) {
		csgo_add_money(initId, targetEuro);
		csgo_add_money(targetId, -targetEuro);
	}

	new initList[192], targetList[192];

	format_side_list(initiator, 1, initList, charsmax(initList));
	format_side_list(initiator, 2, targetList, charsmax(targetList));

	client_print_color(initId, initId, "%s Trade completed! You gave: %s + %.2f %s - you received: %s + %.2f %s.", CHAT_PREFIX, initList, initEuro, CURRENCY_SYMBOL, targetList, targetEuro, CURRENCY_SYMBOL);
	client_print_color(targetId, targetId, "%s Trade completed! You gave: %s + %.2f %s - you received: %s + %.2f %s.", CHAT_PREFIX, targetList, targetEuro, CURRENCY_SYMBOL, initList, initEuro, CURRENCY_SYMBOL);

	log_to_file("csgo-trade.log", "TRADE EXECUTED: %s (%s) gave %s + %.2f EUR to %s (%s) and received %s + %.2f EUR.",
		playerName[initId], playerSteamId[initId], initList, initEuro, playerName[targetId], playerSteamId[targetId], targetList, targetEuro);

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