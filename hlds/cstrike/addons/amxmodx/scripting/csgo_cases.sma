#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>
#include <sqlx>
#include <csgomod>

#define PLUGIN	"CS:GO Cases"
#define AUTHOR	"O'Zone"

#define ADMIN_FLAG	ADMIN_CVAR

#define TASK_LOAD	9337

// Skin rarity constants — same layout as csgo_skins.ini and the skinRarity enum in csgo_core.sma
#define RARITY_COMMON			1
#define RARITY_UNCOMMON		2
#define RARITY_RATE			3
#define RARITY_MYTHICAL		4
#define RARITY_LEGENDARY		5
#define RARITY_ANCIENT			6
#define RARITY_EXCEEDINGLY_RARE	7
#define RARITY_IMMORTAL		8

// Per-mille rarity drop odds (out of 1000) per case open
enum _:rarityOdds { Float:RARITY_ODDS_COMMON = 799.0, Float:RARITY_ODDS_UNCOMMON = 159.0, Float:RARITY_ODDS_RATE = 32.0,
	Float:RARITY_ODDS_MYTHICAL = 6.4, Float:RARITY_ODDS_KNIFE = 2.6 };

// Rarity per-mille weights for rarity -> color (chat announcement)
new const rarityColors[][] = { "", "^1", "^1", "^3", "^3", "^4", "^4", "^4" };

// Case type pools: maximum rarity each case type can drop (rarity bands from GDD)
// type 1 = CS:GO Weapon Case (Common/Uncommon/Rare), type 2 = Operation Bravo Case (adds Mythical),
// type 3 = Chroma Case (adds Legendary/Ancient/Exceedingly Rare — knife/glove tier)
new const caseTypes[][caseInfo] = {
	{ 0,	"CS:GO Weapon Case",	"csgo_case_price_1",	"2.50",	RARITY_RATE },
	{ 0,	"Operation Bravo Case",	"csgo_case_price_2",	"5.00",	RARITY_MYTHICAL },
	{ 0,	"Chroma Case",		"csgo_case_price_3",	"10.00",	RARITY_EXCEEDINGLY_RARE }
};

enum _:caseInfo { CASE_TYPE, CASE_NAME[32], CASE_CVAR[24], CASE_DEFVAL[8], CASE_MAX_RARITY };
enum _:playerCase { PCASE_CASE, PCASE_KEY };

new Array:skins;

new playerData[MAX_PLAYERS + 1][playerCase], playerName[MAX_PLAYERS + 1][64], playerSteamId[MAX_PLAYERS + 1][35],
	Handle:sql, bool:sqlConnected, saveType, stTrakChance;
new Float:caseKeyPrice;

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	register_clcmd("say /cases", "cases_menu");

	register_concmd("amx_case_give", "cmd_case_give", ADMIN_FLAG, "<name/#id> <type> <count>");
	register_concmd("amx_case_give_key", "cmd_case_give_key", ADMIN_FLAG, "<name/#id> <type> <count>");

	for (new i = 0; i < sizeof caseTypes; i++) {
		bind_pcvar_float(create_cvar(caseTypes[i][CASE_CVAR], caseTypes[i][CASE_DEFVAL]), caseTypes[i][CASE_PRICE_FLOAT]);
	}

	bind_pcvar_float(create_cvar("csgo_case_key_price", "2.50"), caseKeyPrice);
	bind_pcvar_num(get_cvar_pointer("csgo_save_type"), saveType);
	bind_pcvar_num(get_cvar_pointer("csgo_stattrak_chance"), stTrakChance);
}

public plugin_precache()
{
	skins = ArrayCreate(64);

	new file[128], skinName[64], skinModel[128], lineData[256], tempValue[5][128], bool:error;

	get_localinfo("amxx_configsdir", file, charsmax(file));
	format(file, charsmax(file), "%s/csgo_skins.ini", file);

	if (!file_exists(file)) set_fail_state("[CS:GO] No skins configuration file csgo_skins.ini!");

	new fileOpen = fopen(file, "r");

	while (!feof(fileOpen)) {
		fgets(fileOpen, lineData, charsmax(lineData)); trim(lineData);

		if (lineData[0] == ';' || lineData[0] == '^0' || lineData[0] == '/' || lineData[0] == '[' || lineData[0] == EOS) continue;

		parse(lineData, tempValue[0], charsmax(tempValue[]), tempValue[1], charsmax(tempValue[]), tempValue[2], charsmax(tempValue[]),
			tempValue[3], charsmax(tempValue[]), tempValue[4], charsmax(tempValue[]));

		formatex(skinName, charsmax(skinName), tempValue[0]);
		formatex(skinModel, charsmax(skinModel), tempValue[1]);

		if (!file_exists(skinModel)) {
			log_to_file("csgo-error.log", "[CS:GO] The file %s containing the skin %s does not exist!", skinModel, skinName);

			error = true;
		}

		ArrayPushString(skins, skinName);
	}

	fclose(fileOpen);

	if (error) set_fail_state("[CS:GO] Not all the skins were loaded. Check the error logs!");

	if (!ArraySize(skins)) set_fail_state("[CS:GO] No skin has been loaded. Check the configuration file csgo_skins.ini!");

	log_amx("Loaded %i skins for cases.", ArraySize(skins));
}

public plugin_cfg()
{
	new configPath[64], host[64], user[64], pass[64], db[64], error[256], errorNum;

	get_localinfo("amxx_configsdir", configPath, charsmax(configPath));

	get_cvar_string("csgo_sql_host", host, charsmax(host));
	get_cvar_string("csgo_sql_user", user, charsmax(user));
	get_cvar_string("csgo_sql_pass", pass, charsmax(pass));
	get_cvar_string("csgo_sql_db", db, charsmax(db));

	sql = SQL_MakeDbTuple(host, user, pass, db);

	new Handle:connectHandle = SQL_Connect(sql, errorNum, error, charsmax(error));

	if (errorNum) {
		log_to_file("csgo-error.log", "[CS:GO Cases] Init SQL Error: %s (%i)", error, errorNum);

		return;
	}

	new queryData[256], bool:hasError;

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_case_inventory` (name VARCHAR(64), steamid VARCHAR(35), case_type INT NOT NULL DEFAULT 0, cases INT NOT NULL DEFAULT 0, keys INT NOT NULL DEFAULT 0, PRIMARY KEY(name, steamid, case_type));");

	new Handle:query = SQL_PrepareQuery(connectHandle, queryData);

	if (!SQL_Execute(query)) {
		SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "[CS:GO Cases] Init SQL Error: %s", error);

		hasError = true;
	}

	SQL_FreeHandle(query);
	SQL_FreeHandle(connectHandle);

	if (!hasError) sqlConnected = true;
}

public plugin_end()
{
	ArrayDestroy(skins);

	SQL_FreeHandle(sql);
}

public client_putinserver(id)
{
	for (new i = 0; i < sizeof caseTypes; i++) {
		playerData[id][PCASE_CASE][i] = 0;
		playerData[id][PCASE_KEY][i] = 0;
	}

	if (is_user_hltv(id) || is_user_bot(id)) return;

	get_user_authid(id, playerSteamId[id], charsmax(playerSteamId[]));
	get_user_name(id, playerName[id], charsmax(playerName[]));

	mysql_escape_string(playerName[id], playerName[id], charsmax(playerName[]));

	set_task(0.1, "load_inventory", id + TASK_LOAD);
}

public client_disconnected(id)
{
	remove_task(id + TASK_LOAD);

	for (new i = 0; i < sizeof caseTypes; i++) {
		playerData[id][PCASE_CASE][i] = 0;
		playerData[id][PCASE_KEY][i] = 0;
	}
}

// Cases menu — say /cases
public cases_menu(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

	if (!sqlConnected) {
		client_print_color(id, id, "%s Inventory is still loading, try again in a moment.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	new menuData[128], menu = menu_create("CS:GO Cases^n\yCases and keys for your favourite skins!", "cases_menu_handle");

	formatex(menuData, charsmax(menuData), "\wBuy a case + key");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "\wOpen a case (instant)");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "\wShow my inventory");
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "MENU_EXIT");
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

// BUY: case + key of chosen type, price deducted from the account via native
public cases_buy_menu(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

	new menuData[128], menu = menu_create("Choose a case to buy (case + key):", "cases_buy_menu_handle");

	for (new i = 0; i < sizeof caseTypes; i++) {
		formatex(menuData, charsmax(menuData), "\w%s \y[$%.2f + $%.2f key]", caseTypes[i][CASE_NAME], caseTypes[i][CASE_PRICE_FLOAT], caseKeyPrice);
		menu_additem(menu, menuData);
	}

	formatex(menuData, charsmax(menuData), "%L", id, "MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);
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

	new Float:total = caseTypes[item][CASE_PRICE_FLOAT] + caseKeyPrice;

	if (csgo_get_money(id) < total) {
		client_print_color(id, id, "%s You need ^3$%.2f^1 (case + key) but only have ^3$%.2f^1.", CHAT_PREFIX, total, csgo_get_money(id));

		return PLUGIN_HANDLED;
	}

	csgo_add_money(id, -total);

	playerData[id][PCASE_CASE][item]++;
	playerData[id][PCASE_KEY][item]++;

	save_inventory(id);

	client_print_color(id, id, "%s Bought ^3%s^1 with a key for ^3$%.2f^1.", CHAT_PREFIX, caseTypes[item][CASE_NAME], total);

	log_to_file("csgo-case.log", "Player %s bought case type %i (%s) with key for %.2f Euro", playerName[id], item + 1, caseTypes[item][CASE_NAME], total);

	cases_menu(id);

	return PLUGIN_HANDLED;
}

// OPEN: consumes 1 case + 1 key, instant RNG roll, gives the skin via native
public cases_open_menu(id)
{
	if (!is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

	new menuData[128], count, menu = menu_create("Choose a case to open:", "cases_open_menu_handle");

	for (new i = 0; i < sizeof caseTypes; i++) {
		count = 0;

		for (new j = 0; j < sizeof caseTypes; j++) {
			if (caseTypes[j][CASE_MAX_RARITY] == caseTypes[i][CASE_MAX_RARITY]) count++;
		}

		formatex(menuData, charsmax(menuData), "%s \y[cases: %d, keys: %d]", caseTypes[i][CASE_NAME], playerData[id][PCASE_CASE][i], playerData[id][PCASE_KEY][i]);
		menu_additem(menu, menuData);
	}

	formatex(menuData, charsmax(menuData), "%L", id, "MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);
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
		client_print_color(id, id, "%s You have no ^3%s^1. Buy one in the shop first!", CHAT_PREFIX, caseTypes[item][CASE_NAME]);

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

	if (!playerData[id][PCASE_CASE][caseType] || !playerData[id][PCASE_KEY][caseType]) return;

	playerData[id][PCASE_CASE][caseType]--;
	playerData[id][PCASE_KEY][caseType]--;

	save_inventory(id);

	emit_sound(id, CHAN_ITEM, "items/gunpickup2.wav", 1.0, 0.8, SND_SPAWNING, PITCH_NORM);

	new skinId = roll_case_skin(id, caseType);

	if (skinId < 0) {
		client_print_color(id, id, "%s The case was empty (you already own every skin in this pool).", CHAT_PREFIX);

		return;
	}

	new skin[skinsInfo];

	ArrayGetArray(skins, skinId, skin);

	csgo_give_skin(id, skinId);

	new bool:statTrak = (stTrakChance > 0 && random_num(1, 100) <= stTrakChance);

	if (statTrak) csgo_mark_skin_stattrak(id, skinId);

	new color[3];

	copy(color, charsmax(color), rarityColors[skin[SKIN_RARITY] - 1]);

	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || is_user_hltv(player) || is_user_bot(player)) continue;

		client_print_color(player, id, "%s %s opened ^3%s^1 and got: %s%s^1%s", CHAT_PREFIX, playerName[id], caseTypes[caseType][CASE_NAME], color, skin[SKIN_NAME], statTrak ? " ^3StatTrak(TM)^1" : "");
	}

	log_to_file("csgo-case.log", "Player %s opened case type %i (%s) and got skin %s (%s rarity)%s", playerName[id], caseType + 1, caseTypes[caseType][CASE_NAME], skin[SKIN_NAME], skin[SKIN_RARITY], statTrak ? " StatTrak" : "");
}

// Roll the rarity first, then pick a random skin of that rarity the player doesn't own from the case weapon pool
stock roll_case_skin(id, caseType)
{
	new maxRarity = caseTypes[caseType][CASE_MAX_RARITY], rarity, Float:odds = 0.0, skin[skinsInfo], available, i;

	for (i = 0; i < ArraySize(skins); i++) {
		ArrayGetArray(skins, i, skin);

		if (skin[SKIN_RARITY] < 1 || skin[SKIN_RARITY] > maxRarity || has_skin(id, i)) continue;

		available++;

		switch (skin[SKIN_RARITY]) {
			case RARITY_COMMON: odds += RARITY_ODDS_COMMON;
			case RARITY_UNCOMMON: odds += RARITY_ODDS_UNCOMMON;
			case RARITY_RATE: odds += RARITY_ODDS_RATE;
			case RARITY_MYTHICAL: odds += RARITY_ODDS_MYTHICAL;
			default: odds += RARITY_ODDS_KNIFE;
		}
	}

	if (!available) return -1;

	odds = random_float(0.0, odds);

	new Float:current = 0.0;

	for (i = 0; i < ArraySize(skins); i++) {
		ArrayGetArray(skins, i, skin);

		if (skin[SKIN_RARITY] < 1 || skin[SKIN_RARITY] > maxRarity || has_skin(id, i)) continue;

		switch (skin[SKIN_RARITY]) {
			case RARITY_COMMON: current += RARITY_ODDS_COMMON;
			case RARITY_UNCOMMON: current += RARITY_ODDS_UNCOMMON;
			case RARITY_RATE: current += RARITY_ODDS_RATE;
			case RARITY_MYTHICAL: current += RARITY_ODDS_MYTHICAL;
			default: current += RARITY_ODDS_KNIFE;
		}

		if (current >= odds) return i;
	}

	rarity = 0;

	return rarity - 1;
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
}

// ADMIN: amx_case_give <name/#id> <type> <count> — gives cases
public cmd_case_give(id, level, cid)
{
	if (!(get_user_flags(id) & level)) return PLUGIN_HANDLED_ACCESS_DENIED;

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
	if (!(get_user_flags(id) & level)) return PLUGIN_HANDLED_ACCESS_DENIED;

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

// SQL — load per-player case/key counts (async, per case type)
public load_inventory(id)
{
	id -= TASK_LOAD;

	if (!sqlConnected) {
		set_task(1.0, "load_inventory", id + TASK_LOAD);

		return;
	}

	new queryData[256], tempId[1], query[2][512];

	tempId[0] = id;

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT case_type, cases, keys FROM `csgo_case_inventory` WHERE name = ^"%s^";", playerName[id]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT case_type, cases, keys FROM `csgo_case_inventory` WHERE steamid = ^"%s^";", playerSteamId[id]);
	}

	SQL_ThreadQuery(sql, "load_inventory_handle", queryData, tempId, sizeof(tempId));
}

public load_inventory_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	new id = tempId[0];

	// Async callback may arrive after the player disconnected
	if (!is_user_connected(id)) return;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Cases] SQL Error: %s (%d)", error, errorNum);

		return;
	}

	while (SQL_MoreResults(query)) {
		new caseType = SQL_ReadResult(query, SQL_FieldNameToNum(query, "case_type")), cases = SQL_ReadResult(query, SQL_FieldNameToNum(query, "cases")),
			keys = SQL_ReadResult(query, SQL_FieldNameToNum(query, "keys"));

		if (caseType >= 0 && caseType < sizeof caseTypes) {
			playerData[id][PCASE_CASE][caseType] = cases;
			playerData[id][PCASE_KEY][caseType] = keys;
		}

		SQL_NextRow(query);
	}
}

// SQL — persist all case/key counts (INSERT ... ON DUPLICATE KEY UPDATE per case type)
save_inventory(id)
{
	if (!sqlConnected || !is_user_connected(id)) return;

	new queryData[512], query[2][512];

	formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_case_inventory` (name, steamid, case_type, cases, keys) VALUES ");

	for (new i = 0; i < sizeof caseTypes; i++) {
		switch (saveType) {
			case SAVE_NAME: formatex(query, charsmax(query[]), "%s(^"%s^", ^"%s^", %i, %i, %i)", i ? ", " : "", playerName[id], playerSteamId[id], i, playerData[id][PCASE_CASE][i], playerData[id][PCASE_KEY][i]);
			case SAVE_STEAM_ID: formatex(query, charsmax(query[]), "%s(^"%s^", ^"%s^", %i, %i, %i)", i ? ", " : "", playerName[id], playerSteamId[id], i, playerData[id][PCASE_CASE][i], playerData[id][PCASE_KEY][i]);
		}

		add(queryData, charsmax(queryData), query);
	}

	switch (saveType) {
		case SAVE_NAME: formatex(query, charsmax(query[]), " ON DUPLICATE KEY UPDATE cases = VALUES(cases), keys = VALUES(keys) WHERE name = ^"%s^";", playerName[id]);
		case SAVE_STEAM_ID: formatex(query, charsmax(query[]), " ON DUPLICATE KEY UPDATE cases = VALUES(cases), keys = VALUES(keys) WHERE steamid = ^"%s^";", playerSteamId[id]);
	}

	add(queryData, charsmax(queryData), query);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

public ignore_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	if (failState) {
		if (failState == TQUERY_CONNECT_FAILED) log_to_file("csgo-error.log", "[CS:GO Cases] Could not connect to SQL database. [%d] %s", errorNum, error);
		else if (failState == TQUERY_QUERY_FAILED) log_to_file("csgo-error.log", "[CS:GO Cases] Query failed. [%d] %s", errorNum, error);
	}

	return PLUGIN_CONTINUE;
}