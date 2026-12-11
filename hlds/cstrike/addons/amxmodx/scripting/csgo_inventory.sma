// CS:GO Inventory — GDD inventory module.
//
// Reads the player's owned skins straight from the csgo_core-owned `csgo_skins`
// table (read-only, no table management here) and presents them through:
//   - say /inv        — two page menu: weapon filter -> skins of that weapon
//                       (with count and StatTrak marker), selecting a skin equips it
//                       by writing the ACTIVE row exactly like csgo_core's set_skin.
//   - say /invweb     — regenerates inv_<steamid>.html in the amxmodx configs dir
//                       (all owned skins grouped by weapon, coloured by rarity read
//                       from csgo_skins.ini) and shows it as the MOTD.
//
// Stale inventory pages are deleted on map change (older than 24h) and on disconnect.

#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>
#include <sqlx>
#include <file>
#include <csgomod>

#define PLUGIN	"CS:GO Inventory"
#define AUTHOR	"O'Zone"

// Skins shown per page in the weapon filter menu
#define MENU_PER_PAGE	8
// inv_*.html files older than this (in seconds) are removed on map change
#define FILE_MAX_AGE	86400

// Rarity ids used by csgo_skins.ini (same layout as the skinRarity enum in csgo_core.sma)
#define RARITY_COMMON			1
#define RARITY_UNCOMMON		2
#define RARITY_RARE			3
#define RARITY_MYTHICAL		4
#define RARITY_LEGENDARY		5
#define RARITY_ANCIENT		6
#define RARITY_EXCEEDINGLY_RARE	7
#define RARITY_IMMORTAL		8
#define MAX_RARITY			8

#define KEY_SEPARATOR	'#'

// What the async load should do once the inventory data arrives
enum _:invLoadState { IL_MENU = 1, IL_WEB };
// Why the StatTrak query is running
enum _:stattrakQueryType { ST_MENU, ST_WEB };

new const commandInv[][] = { "say /inv", "say_team /inv", "say /inventar", "say_team /inventar", "say /inventory", "say_team /inventory" };
new const commandInvWeb[][] = { "say /invweb", "say_team /invweb" };

// Weapon short names (as stored by csgo_core in csgo_skins.weapon) and their HUD names
new const weaponShorts[][] = { "AK47", "M4A1", "M4A4", "AWP", "DEAGLE", "USP", "GLOCK18", "GALIL", "FAMAS", "P90", "MP5NAVY",
	"UMP45", "MAC10", "TMP", "SCOUT", "AUG", "SG552", "P228", "FIVESEVEN", "ELITE", "M3", "XM1014", "M249", "SG550", "G3SG1", "KNIFE" };

new const weaponDisplays[][] = { "AK-47", "M4A1", "M4A4", "AWP", "Desert Eagle", "USP-S", "Glock-18", "Galil SAR", "Famas", "P90", "MP5-Navy",
	"UMP-45", "MAC-10", "TMP", "Scout", "AUG", "SG 552", "P228", "Five-SeveN", "Dual Berettas", "M3 Super 90", "XM1014", "M249", "SG 550", "G3SG1", "Knife" };

// Rarity colors for the MOTD page (index = rarity - 1)
new const rarityColors[][] = { "#b0c3d9", "#5e98d9", "#4b69ff", "#8847ff", "#d32ce6", "#eb4b4b", "#ffd700", "#ffae39" };
new const rarityNames[][] = { "Common", "Uncommon", "Rare", "Mythical", "Legendary", "Ancient", "Exceedingly Rare", "Immortal" };

// One owned skin row of the csgo_skins table (ACTIVE suffix already stripped)
enum _:invSkinInfo { IS_NAME[64], IS_WEAPON[32], IS_COUNT, bool:IS_ACTIVE };

// One skin row of csgo_skins.ini: "Skin Name" "Model Path" "Submodel Index" "Price" "Rarity"
enum _:skinConfigInfo { SC_NAME[64], SC_WEAPON[32], SC_MODEL[128], SC_SUBMODEL, SC_PRICE, SC_RARITY };

new Array:playerInventory[MAX_PLAYERS + 1];
new Array:playerStattrak[MAX_PLAYERS + 1];
new playerMenuWeapon[MAX_PLAYERS + 1][32];

new Array:skinConfigs;
new Handle:sql, bool:sqlConnected;

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	for (new i = 0; i < sizeof commandInv; i++) register_clcmd(commandInv[i], "inv_menu");
	for (new i = 0; i < sizeof commandInvWeb; i++) register_clcmd(commandInvWeb[i], "inv_web_menu");
}

public plugin_precache()
{
	for (new i = 1; i <= MAX_PLAYERS; i++) {
		playerInventory[i] = ArrayCreate(invSkinInfo);
		playerStattrak[i] = ArrayCreate(128);
	}

	load_skins_config();
}

public plugin_cfg()
{
	clean_stale_files();

	if (sql) {
		SQL_FreeHandle(sql);

		sql = Empty_Handle;
	}

	new host[64], user[64], pass[64], db[64], error[256], errorNum;

	get_cvar_string("csgo_sql_host", host, charsmax(host));
	get_cvar_string("csgo_sql_user", user, charsmax(user));
	get_cvar_string("csgo_sql_pass", pass, charsmax(pass));
	get_cvar_string("csgo_sql_db", db, charsmax(db));

	sql = SQL_MakeDbTuple(host, user, pass, db);

	new Handle:connectHandle = SQL_Connect(sql, errorNum, error, charsmax(error));

	if (errorNum) {
		log_to_file("csgo-error.log", "[CS:GO Mod] Inventory Init SQL Error: %s (%i)", error, errorNum);

		sqlConnected = false;

		return;
	}

	SQL_FreeHandle(connectHandle);

	sqlConnected = true;
}

public plugin_end()
{
	if (sql) SQL_FreeHandle(sql);

	ArrayDestroy(skinConfigs);

	for (new i = 1; i <= MAX_PLAYERS; i++) {
		ArrayDestroy(playerInventory[i]);
		ArrayDestroy(playerStattrak[i]);
	}
}

public client_putinserver(id)
{
	reset_player_state(id);
}

public client_disconnected(id)
{
	reset_player_state(id);

	new steamId[35], fileName[35], configsDir[64], filePath[128];

	get_user_authid(id, steamId, charsmax(steamId));

	// Bots and players without a valid authid never generated an inventory page
	if (!steamId[0] || equal(steamId, "BOT")) return;

	steamid_filename(steamId, fileName, charsmax(fileName));

	get_localinfo("amxx_configsdir", configsDir, charsmax(configsDir));
	formatex(filePath, charsmax(filePath), "%s/inv_%s.html", configsDir, fileName);

	if (file_exists(filePath)) delete_file(filePath);
}

// Sides the inventory as a plain list (menu) or as an MOTD web page
public inv_menu(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

	if (!sqlConnected) {
		client_print_color(id, id, "%s Inventory is temporarily unavailable. Try again in a moment.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	client_print_color(id, id, "%s Loading your inventory...", CHAT_PREFIX);

	load_inventory(id, IL_MENU);

	return PLUGIN_HANDLED;
}

public inv_web_menu(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

	if (!sqlConnected) {
		client_print_color(id, id, "%s Inventory is temporarily unavailable. Try again in a moment.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	client_print_color(id, id, "%s Generating your inventory page...", CHAT_PREFIX);

	load_inventory(id, IL_WEB);

	return PLUGIN_HANDLED;
}

// Builds the skin -> weapon/rarity map from csgo_skins.ini (configs dir)
stock load_skins_config()
{
	skinConfigs = ArrayCreate(skinConfigInfo);

	new file[128], lineData[256], section[64], tempValue[5][128], bool:error;

	get_localinfo("amxx_configsdir", file, charsmax(file));
	formatex(file, charsmax(file), "%s/csgo_skins.ini", file);

	if (!file_exists(file)) {
		log_to_file("csgo-error.log", "[CS:GO] No skins configuration file csgo_skins.ini! The inventory MOTD will not have rarity colors.");

		return;
	}

	new fileOpen = fopen(file, "r");

	if (!fileOpen) {
		log_to_file("csgo-error.log", "[CS:GO] Could not open csgo_skins.ini!");

		return;
	}

	new skin[skinConfigInfo], weaponShort[32];

	while (!feof(fileOpen)) {
		fgets(fileOpen, lineData, charsmax(lineData)); trim(lineData);

		if (lineData[0] == ';' || lineData[0] == '^0' || lineData[0] == '/' || lineData[0] == EOS) continue;

		if (lineData[0] == '[') {
			// [WEAPON - Price of drawing] — the weapon short name is what the csgo_skins table stores
			replace_all(lineData, charsmax(lineData), "[", "");
			replace_all(lineData, charsmax(lineData), "]", "");

			split(lineData, skin[SC_WEAPON], charsmax(skin[SC_WEAPON]), tempValue[0], charsmax(tempValue[]), " - ");

			replace_all(skin[SC_WEAPON], charsmax(skin[SC_WEAPON]), "_", " ");

			if (containi(skin[SC_WEAPON], "KNIFE") != -1) copy(weaponShort, charsmax(weaponShort), "KNIFE");
			else if (equali(skin[SC_WEAPON], "M4A4")) copy(weaponShort, charsmax(weaponShort), "M4A1");
			else copy(weaponShort, charsmax(weaponShort), skin[SC_WEAPON]);

			copy(skin[SC_WEAPON], charsmax(skin[SC_WEAPON]), weaponShort);

			continue;
		}

		// "Skin Name" "Model Path" "Submodel Index" "Price" "Rarity"
		parse(lineData, tempValue[0], charsmax(tempValue[]), tempValue[1], charsmax(tempValue[]), tempValue[2], charsmax(tempValue[]),
			tempValue[3], charsmax(tempValue[]), tempValue[4], charsmax(tempValue[]));

		formatex(skin[SC_NAME], charsmax(skin[SC_NAME]), tempValue[0]);
		formatex(skin[SC_MODEL], charsmax(skin[SC_MODEL]), tempValue[1]);

		skin[SC_SUBMODEL] = str_to_num(tempValue[2]);
		skin[SC_PRICE] = str_to_num(tempValue[3]);
		skin[SC_RARITY] = str_to_num(tempValue[4]);

		// Knife tier skins are never below Exceedingly Rare (same rule as csgo_core)
		if (equal(skin[SC_WEAPON], "KNIFE") && skin[SC_RARITY] < RARITY_EXCEEDINGLY_RARE) skin[SC_RARITY] = RARITY_EXCEEDINGLY_RARE;

		if (!file_exists(skin[SC_MODEL])) {
			log_to_file("csgo-error.log", "[CS:GO] The file %s containing the skin %s does not exist!", skin[SC_MODEL], skin[SC_NAME]);

			error = true;
		}

		ArrayPushArray(skinConfigs, skin);
	}

	fclose(fileOpen);

	log_amx("Loaded %i skins (with rarity) for the inventory.", ArraySize(skinConfigs));
}

// SQL — loads every owned skin of the player (async, read-only on the csgo_core table)
stock load_inventory(id, state)
{
	if (!is_user_connected(id)) return;

	new playerName[64], playerSteamId[35], playerSafeName[64], queryData[512], tempId[2];

	get_user_name(id, playerName, charsmax(playerName));
	mysql_escape_string(playerName, playerSafeName, charsmax(playerSafeName));

	get_user_authid(id, playerSteamId, charsmax(playerSteamId));

	tempId[0] = id;
	tempId[1] = state;

	switch (get_save_type()) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE name = ^"%s^";", playerSafeName);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE steamid = ^"%s^";", playerSteamId);
	}

	SQL_ThreadQuery(sql, "inv_skins_handle", queryData, tempId, sizeof(tempId));
}

public inv_skins_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	new id = data[0], loadState = data[1];

	if (!is_user_connected(id)) return;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO] Inventory SQL Error: %s (%d)", error, errorNum);

		client_print_color(id, id, "%s Could not load your inventory. Try again later.", CHAT_PREFIX);

		return;
	}

	ArrayClear(playerInventory[id]);

	// ACTIVE rows (weapon = "<weapon> ACTIVE") mark the currently equipped skin
	new Array:activeKeys = ArrayCreate(128);

	new weaponField = SQL_FieldNameToNum(query, "weapon"), skinField = SQL_FieldNameToNum(query, "skin"), countField = SQL_FieldNameToNum(query, "count"),
		weapon[35], skinName[64], key[128], count;

	while (SQL_MoreResults(query)) {
		SQL_ReadResult(query, weaponField, weapon, charsmax(weapon));
		SQL_ReadResult(query, skinField, skinName, charsmax(skinName));
		SQL_ReadResult(query, countField, count);

		if (count < 1) {
			SQL_NextRow(query);

			continue;
		}

		if (contain(weapon, "ACTIVE") != -1) {
			replace(weapon, charsmax(weapon), " ACTIVE", "");

			formatex(key, charsmax(key), "%s%c%s", weapon, KEY_SEPARATOR, skinName);

			ArrayPushString(activeKeys, key);

			SQL_NextRow(query);

			continue;
		}

		new entry[invSkinInfo];

		formatex(entry[IS_NAME], charsmax(entry[IS_NAME]), skinName);
		formatex(entry[IS_WEAPON], charsmax(entry[IS_WEAPON]), weapon);

		entry[IS_COUNT] = count;
		entry[IS_ACTIVE] = false;

		ArrayPushArray(playerInventory[id], entry);

		SQL_NextRow(query);
	}

	for (new i = 0; i < ArraySize(playerInventory[id]); i++) {
		new entry[invSkinInfo];

		ArrayGetArray(playerInventory[id], i, entry);

		formatex(key, charsmax(key), "%s%c%s", entry[IS_WEAPON], KEY_SEPARATOR, entry[IS_NAME]);

		if (array_has_key(activeKeys, key)) entry[IS_ACTIVE] = true;

		ArraySetArray(playerInventory[id], i, entry);
	}

	ArrayDestroy(activeKeys);

	if (loadState == IL_MENU) {
		if (ArraySize(playerInventory[id])) show_weapon_menu(id);
		else client_print_color(id, id, "%s You don't own any skins yet.", CHAT_PREFIX);
	} else if (loadState == IL_WEB) {
		load_stattrak(id, ST_WEB);
	}
}

// SQL — loads the StatTrak skins: per weapon for the menu, everything for the web page
stock load_stattrak(id, type)
{
	if (!is_user_connected(id)) return;

	new playerName[64], playerSteamId[35], playerSafeName[64], queryData[512], tempId[2];

	get_user_name(id, playerName, charsmax(playerName));
	mysql_escape_string(playerName, playerSafeName, charsmax(playerSafeName));

	get_user_authid(id, playerSteamId, charsmax(playerSteamId));

	tempId[0] = id;
	tempId[1] = type;

	if (type == ST_MENU) {
		switch (get_save_type()) {
			case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT skin FROM `csgo_stattrak_skins` WHERE name = ^"%s^" AND weapon = '%s';", playerSafeName, playerMenuWeapon[id]);
			case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT skin FROM `csgo_stattrak_skins` WHERE steamid = ^"%s^" AND weapon = '%s';", playerSteamId, playerMenuWeapon[id]);
		}
	} else {
		switch (get_save_type()) {
			case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT weapon, skin FROM `csgo_stattrak_skins` WHERE name = ^"%s^";", playerSafeName);
			case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT weapon, skin FROM `csgo_stattrak_skins` WHERE steamid = ^"%s^";", playerSteamId);
		}
	}

	SQL_ThreadQuery(sql, "inv_stattrak_handle", queryData, tempId, sizeof(tempId));
}

public inv_stattrak_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	new id = data[0], queryType = data[1];

	if (!is_user_connected(id)) return;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO] StatTrak SQL Error: %s (%d)", error, errorNum);

		if (queryType == ST_MENU) show_skins_menu(id);
		else client_print_color(id, id, "%s Could not load your inventory page. Try again later.", CHAT_PREFIX);

		return;
	}

	ArrayClear(playerStattrak[id]);

	new weapon[35], skinName[64], key[128];

	while (SQL_MoreResults(query)) {
		SQL_ReadResult(query, SQL_FieldNameToNum(query, "skin"), skinName, charsmax(skinName));

		if (queryType == ST_MENU) {
			formatex(weapon, charsmax(weapon), playerMenuWeapon[id]);
		} else {
			SQL_ReadResult(query, SQL_FieldNameToNum(query, "weapon"), weapon, charsmax(weapon));
		}

		formatex(key, charsmax(key), "%s%c%s", weapon, KEY_SEPARATOR, skinName);

		ArrayPushString(playerStattrak[id], key);

		SQL_NextRow(query);
	}

	if (queryType == ST_MENU) show_skins_menu(id);
	else write_web_page(id);
}

// First menu page: weapon filter list derived from the owned skins
public show_weapon_menu(id)
{
	new menuData[192], menu = menu_create("\yCS:GO Inventory^n\wOwned skins - choose a weapon", "inv_weapon_menu_handle"), Array:listed = ArrayCreate(32), count = 0;

	formatex(menuData, charsmax(menuData), "\wEvery owned skin (all weapons) \y(%i skins)", ArraySize(playerInventory[id]));

	menu_additem(menu, menuData, "");
	count++;

	for (new i = 0; i < ArraySize(playerInventory[id]); i++) {
		static entry[invSkinInfo];

		ArrayGetArray(playerInventory[id], i, entry);

		if (array_has_key(listed, entry[IS_WEAPON])) continue;

		ArrayPushString(listed, entry[IS_WEAPON]);

		new weaponCount = 0, displayName[32];

		for (new j = 0; j < ArraySize(playerInventory[id]); j++) {
			static other[invSkinInfo];

			ArrayGetArray(playerInventory[id], j, other);

			if (equal(entry[IS_WEAPON], other[IS_WEAPON])) weaponCount++;
		}

		get_weapon_display_name(entry[IS_WEAPON], displayName, charsmax(displayName));

		formatex(menuData, charsmax(menuData), "\w%s \y(%i skins)", displayName, weaponCount);

		menu_additem(menu, menuData, entry[IS_WEAPON]);
		count++;
	}

	ArrayDestroy(listed);

	set_menu_props(menu);

	if (!count) {
		menu_destroy(menu);

		client_print_color(id, id, "%s You don't own any skins yet.", CHAT_PREFIX);

		return;
	}

	menu_display(id, menu);
}

public inv_weapon_menu_handle(id, menu, item)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new weapon[32], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, weapon, charsmax(weapon), _, _, itemCallback);
	menu_destroy(menu);

	if (!ArraySize(playerInventory[id])) return PLUGIN_HANDLED;

	copy(playerMenuWeapon[id], charsmax(playerMenuWeapon), weapon);

	load_stattrak(id, ST_MENU);

	return PLUGIN_HANDLED;
}

// Second menu page: owned skins of the selected weapon, selecting one equips it
public show_skins_menu(id)
{
	new menuData[192], menu = menu_create("\yCS:GO Inventory^n\wSelect a skin to equip", "inv_skins_menu_handle"), count = 0, bool:allWeapons = !playerMenuWeapon[id][0];

	for (new i = 0; i < ArraySize(playerInventory[id]); i++) {
		static entry[invSkinInfo];

		ArrayGetArray(playerInventory[id], i, entry);

		if (!allWeapons && !equal(entry[IS_WEAPON], playerMenuWeapon[id])) continue;

		static key[128];

		formatex(key, charsmax(key), "%s%c%s", entry[IS_WEAPON], KEY_SEPARATOR, entry[IS_NAME]);

		formatex(menuData, charsmax(menuData), "\w%s", entry[IS_NAME]);

		if (allWeapons) {
			static displayName[32];

			get_weapon_display_name(entry[IS_WEAPON], displayName, charsmax(displayName));

			formatex(menuData, charsmax(menuData), "%s \y(%s)", menuData, displayName);
		}

		if (entry[IS_COUNT] > 1) formatex(menuData, charsmax(menuData), "%s \y(x%d)", menuData, entry[IS_COUNT]);
		if (entry[IS_ACTIVE]) formatex(menuData, charsmax(menuData), "%s \y[EQUIPPED]", menuData);
		if (array_has_key(playerStattrak[id], key)) formatex(menuData, charsmax(menuData), "%s \r[StatTrak]", menuData);

		menu_additem(menu, menuData, key);
		count++;
	}

	set_menu_props(menu);

	if (!count) {
		menu_destroy(menu);

		client_print_color(id, id, "%s You don't own any skins of this weapon.", CHAT_PREFIX);

		show_weapon_menu(id);

		return;
	}

	menu_display(id, menu);
}

public inv_skins_menu_handle(id, menu, item)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	new key[128], weapon[32], skinName[64], itemAccess, itemCallback;

	menu_item_getinfo(menu, item, itemAccess, key, charsmax(key), _, _, itemCallback);
	menu_destroy(menu);

	strtok2(key, weapon, charsmax(weapon), skinName, charsmax(skinName), KEY_SEPARATOR);

	if (!equip_skin(id, weapon, skinName)) return PLUGIN_HANDLED;

	client_print_color(id, id, "%s Equipped ^3%s^1 (%s).", CHAT_PREFIX, skinName, weapon);

	show_skins_menu(id);

	return PLUGIN_HANDLED;
}

// Equips a skin exactly like csgo_core's set_skin: drop the old ACTIVE row, write the new one
stock bool:equip_skin(id, weapon[], skin[])
{
	if (!is_user_connected(id) || !sqlConnected) return false;

	new playerName[64], playerSteamId[35], playerSafeName[64], skinSafeName[64], queryData[512];

	get_user_name(id, playerName, charsmax(playerName));
	mysql_escape_string(playerName, playerSafeName, charsmax(playerSafeName));

	get_user_authid(id, playerSteamId, charsmax(playerSteamId));

	mysql_escape_string(skin, skinSafeName, charsmax(skinSafeName));

	switch (get_save_type()) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_skins` WHERE name = ^"%s^" AND weapon = '%s ACTIVE';", playerSafeName, weapon);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_skins` WHERE steamid = ^"%s^" AND weapon = '%s ACTIVE';", playerSteamId, weapon);
	}

	SQL_ThreadQuery(sql, "ignore_handle", queryData);

	switch (get_save_type()) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_skins` (`name`, `steamid`, `weapon`, `skin`) VALUES (^"%s^", ^"%s^", '%s ACTIVE', '%s');", playerSafeName, playerSteamId, weapon, skinSafeName);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_skins` (`name`, `steamid`, `weapon`, `skin`) VALUES (^"%s^", ^"%s^", '%s ACTIVE', '%s');", playerSafeName, playerSteamId, weapon, skinSafeName);
	}

	SQL_ThreadQuery(sql, "ignore_handle", queryData);

	// Update the local state so the menu reflects the change right away
	for (new i = 0; i < ArraySize(playerInventory[id]); i++) {
		static entry[invSkinInfo];

		ArrayGetArray(playerInventory[id], i, entry);

		if (equal(entry[IS_WEAPON], weapon)) {
			entry[IS_ACTIVE] = equal(entry[IS_NAME], skin) ? true : false;

			ArraySetArray(playerInventory[id], i, entry);
		}
	}

	return true;
}

// MOTD page: every owned skin grouped by weapon, colored by rarity from csgo_skins.ini
public write_web_page(id)
{
	new configsDir[64], filePath[128], playerName[32], steamId[35], fileName[35], escapedName[384], escapedPlayer[192], line[1024], displayName[32], key[128], color[8];

	get_user_name(id, playerName, charsmax(playerName));
	get_user_authid(id, steamId, charsmax(steamId));

	escape_html(playerName, escapedPlayer, charsmax(escapedPlayer));
	steamid_filename(steamId, fileName, charsmax(fileName));

	get_localinfo("amxx_configsdir", configsDir, charsmax(configsDir));
	formatex(filePath, charsmax(filePath), "%s/inv_%s.html", configsDir, fileName);

	new fileHandle = fopen(filePath, "w");

	if (!fileHandle) {
		log_to_file("csgo-error.log", "[CS:GO] Could not create the inventory file %s!", filePath);

		client_print_color(id, id, "%s Could not create your inventory page. Try again later.", CHAT_PREFIX);

		return;
	}

	fprintf(fileHandle, "<!DOCTYPE html>^n<html>^n<head>^n<meta charset=^"utf-8^">^n<title>Inventory - %s</title>^n<style>^n", escapedPlayer);
	fprintf(fileHandle, "body { background-color:#1b2838; color:#c7d5e0; font-family:Verdana,Arial,sans-serif; font-size:13px; margin:12px; }^n");
	fprintf(fileHandle, "h1 { font-size:16px; color:#ffffff; margin:0px 0px 4px 0px; }^n");
	fprintf(fileHandle, ".summary { color:#8f98a0; font-size:11px; margin-bottom:10px; }^n");
	fprintf(fileHandle, "h2 { font-size:12px; color:#ffffff; background-color:#2a475e; padding:3px 6px; margin:8px 0px 3px 0px; }^n");
	fprintf(fileHandle, "table { width:100%%; border-collapse:collapse; }^n");
	fprintf(fileHandle, "td { padding:2px 4px; font-size:12px; border-bottom:1px solid #2a2a2a; vertical-align:top; }^n");
	fprintf(fileHandle, ".count { color:#8f98a0; font-size:11px; }^n");
	fprintf(fileHandle, ".stattrak { color:#cf6a32; font-weight:bold; }^n");
	fprintf(fileHandle, ".equipped { color:#a4d007; font-weight:bold; }^n");
	fprintf(fileHandle, ".none { color:#8f98a0; font-size:12px; }^n");
	fprintf(fileHandle, "</style>^n</head>^n<body>^n<h1>Inventory - %s</h1>^n", escapedPlayer);
	fprintf(fileHandle, "<div class=summary>Owned skins: %i</div>^n", ArraySize(playerInventory[id]));

	if (!ArraySize(playerInventory[id])) {
		fprintf(fileHandle, "<div class=none>You don't own any skins yet.</div>^n");
	} else {
		new Array:listed = ArrayCreate(32);

		for (new i = 0; i < ArraySize(playerInventory[id]); i++) {
			static entry[invSkinInfo];

			ArrayGetArray(playerInventory[id], i, entry);

			if (array_has_key(listed, entry[IS_WEAPON])) continue;

			ArrayPushString(listed, entry[IS_WEAPON]);

			new weaponCount = 0;

			for (new j = 0; j < ArraySize(playerInventory[id]); j++) {
				static other[invSkinInfo];

				ArrayGetArray(playerInventory[id], j, other);

				if (equal(entry[IS_WEAPON], other[IS_WEAPON])) weaponCount++;
			}

			get_weapon_display_name(entry[IS_WEAPON], displayName, charsmax(displayName));

			formatex(line, charsmax(line), "<h2>%s (%i)</h2>^n<table>^n", displayName, weaponCount);
			fprintf(fileHandle, "%s", line);

			for (new j = 0; j < ArraySize(playerInventory[id]); j++) {
				static other[invSkinInfo];

				ArrayGetArray(playerInventory[id], j, other);

				if (!equal(entry[IS_WEAPON], other[IS_WEAPON])) continue;

				escape_html(other[IS_NAME], escapedName, charsmax(escapedName));
				skin_rarity(other[IS_WEAPON], other[IS_NAME], color);

				formatex(key, charsmax(key), "%s%c%s", other[IS_WEAPON], KEY_SEPARATOR, other[IS_NAME]);

				formatex(line, charsmax(line), "<tr>^n<td nowrap style=^"color:%s^" title=^"%s^">%s</td>^n<td class=count>x%i</td>^n", color, get_rarity_name(other[IS_WEAPON], other[IS_NAME]), escapedName, other[IS_COUNT]);

				if (array_has_key(playerStattrak[id], key)) formatex(line, charsmax(line), "%s<td class=stattrak>StatTrak</td>^n", line);

				if (other[IS_ACTIVE]) formatex(line, charsmax(line), "%s<td class=equipped>Equipped</td>^n", line);

				formatex(line, charsmax(line), "%s</tr>^n", line);
				fprintf(fileHandle, "%s", line);
			}

			fprintf(fileHandle, "</table>^n");
		}

		ArrayDestroy(listed);
	}

	fprintf(fileHandle, "</body>^n</html>^n");

	fclose(fileHandle);

	show_motd(id, filePath, "Inventory");

	log_to_file("csgo-inventory.log", "Generated inventory MOTD for player %s (%s).", playerName, steamId);
}

// Removes inv_*.html files older than 24h from the amxmodx configs dir (map change)
public clean_stale_files()
{
	new configsDir[64], fileName[64], filePath[128], FileType:fileType, dirHandle;

	get_localinfo("amxx_configsdir", configsDir, charsmax(configsDir));

	dirHandle = open_dir(configsDir, fileName, charsmax(fileName), fileType);

	while (dirHandle && next_file(dirHandle, fileName, charsmax(fileName), fileType)) {
		if (fileType != FileType_File) continue;
		if (contain(fileName, "inv_") != 0) continue;
		if (contain(fileName, ".html") == -1) continue;

		formatex(filePath, charsmax(filePath), "%s/%s", configsDir, fileName);

		if (get_systime() - GetFileTime(filePath, FileTime_Created) > FILE_MAX_AGE) delete_file(filePath);
	}

	if (dirHandle) close_dir(dirHandle);
}

stock set_menu_props(menu)
{
	new itemData[64];

	formatex(itemData, charsmax(itemData), "Previous page");
	menu_setprop(menu, MPROP_BACKNAME, itemData);

	formatex(itemData, charsmax(itemData), "Next page");
	menu_setprop(menu, MPROP_NEXTNAME, itemData);

	formatex(itemData, charsmax(itemData), "Exit");
	menu_setprop(menu, MPROP_EXITNAME, itemData);

	menu_setprop(menu, MPROP_PERPAGE, MENU_PER_PAGE);
}

stock reset_player_state(id)
{
	if (id < 1 || id > MAX_PLAYERS) return;

	if (playerInventory[id]) ArrayClear(playerInventory[id]);
	if (playerStattrak[id]) ArrayClear(playerStattrak[id]);

	playerMenuWeapon[id][0] = EOS;
}

// Reads the save type cvar owned by csgo_core (0 = name, 1 = steamid)
stock get_save_type()
{
	new Handle:pcvar = get_cvar_pointer("csgo_save_type");

	return pcvar ? get_pcvar_num(pcvar) : SAVE_NAME;
}

stock get_weapon_display_name(weapon[], output[], len)
{
	for (new i = 0; i < sizeof weaponShorts; i++) {
		if (equali(weapon, weaponShorts[i])) {
			copy(output, len, weaponDisplays[i]);

			return;
		}
	}

	copy(output, len, weapon);
}

// Looks the skin up in the csgo_skins.ini map built at startup
stock get_skin_config(const weapon[], const skin[], config[skinConfigInfo])
{
	for (new i = 0; i < ArraySize(skinConfigs); i++) {
		copy(config, 0, "");  // placeholder, never executed
		ArrayGetArray(skinConfigs, i, config);

		if (equali(weapon, config[SC_WEAPON]) && equali(skin, config[SC_NAME])) return 1;
	}

	return 0;
}

stock skin_rarity(const weapon[], const skin[], color[8])
{
	new config[skinConfigInfo];

	if (get_skin_config(weapon, skin, config)) {
		new rarity = config[SC_RARITY];

		if (rarity < 1) rarity = 1;
		if (rarity > MAX_RARITY) rarity = MAX_RARITY;

		copy(color, 8, rarityColors[rarity - 1]);

		return rarity;
	}

	copy(color, 8, "#c7d5e0");

	return 0;
}

stock get_rarity_name(const weapon[], const skin[])
{
	new config[skinConfigInfo];

	if (!get_skin_config(weapon, skin, config)) return 0;

	new rarity = config[SC_RARITY];

	if (rarity < 1) rarity = 1;
	if (rarity > MAX_RARITY) rarity = MAX_RARITY;

	return rarity - 1;
}

stock get_skin_count(id, weapon[], skin[])
{
	for (new i = 0; i < ArraySize(playerInventory[id]); i++) {
		static entry[invSkinInfo];

		ArrayGetArray(playerInventory[id], i, entry);

		if (equal(entry[IS_WEAPON], weapon) && equal(entry[IS_NAME], skin)) return entry[IS_COUNT];
	}

	return 0;
}

stock array_has_key(Array:array, const key[])
{
	new existing[128];

	for (new i = 0; i < ArraySize(array); i++) {
		ArrayGetString(array, i, existing, charsmax(existing));

		if (equal(existing, key)) return true;
	}

	return false;
}

stock escape_html(const source[], dest[], len)
{
	copy(dest, len, source);

	replace_all(dest, len, "&", "&");
	replace_all(dest, len, "<", "<");
	replace_all(dest, len, ">", ">");
	replace_all(dest, len, "^"", """);
}

// Steam ids contain characters that are invalid in file names (":" and friends)
stock steamid_filename(steamId[], output[], len)
{
	copy(output, len, steamId);

	replace_all(output, len, ":", "_");
	replace_all(output, len, "/", "_");
	replace_all(output, len, "\\", "_");
	replace_all(output, len, "*", "_");
	replace_all(output, len, "?", "_");
	replace_all(output, len, "^"", "_");
	replace_all(output, len, "<", "_");
	replace_all(output, len, ">", "_");
	replace_all(output, len, "|", "_");
}

public ignore_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	if (failState) {
		if (failState == TQUERY_CONNECT_FAILED) log_to_file("csgo-error.log", "[CS:GO] Inventory could not connect to SQL database. [%d] %s", errorNum, error);
		else if (failState == TQUERY_QUERY_FAILED) log_to_file("csgo-error.log", "[CS:GO] Inventory query failed. [%d] %s", errorNum, error);
	}

	return PLUGIN_CONTINUE;
}