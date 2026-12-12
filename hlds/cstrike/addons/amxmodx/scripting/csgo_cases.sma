#include <amxmodx>
#include <amxmisc>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>
#include <sqlx>
#include <csgo_db>
#include <csgomod>

#define PLUGIN	"CS:GO Cases"
#define AUTHOR	"O'Zone"

#define ADMIN_FLAG	ADMIN_CVAR

#define TASK_LOAD	9337
#define TASK_SKINS	9338

// Skin rarity constants — same layout as csgo_skins.ini and the skinRarity enum in csgo_core.sma
#define RARITY_COMMON			1
#define RARITY_UNCOMMON		2
#define RARITY_RATE			3
#define RARITY_MYTHICAL		4
#define RARITY_LEGENDARY		5
#define RARITY_ANCIENT			6
#define RARITY_EXCEEDINGLY_RARE	7
#define RARITY_IMMORTAL		8

// Per-mille rarity drop odds per case open (index = rarity): Common 79.9%, Uncommon 15.9%, Rare 3.2%,
// Mythical 0.64%, Knife/Glove-tier (Legendary/Ancient/Exceedingly Rare) 0.26% split between those tiers
new const Float:rarityOdds[] = { 0.0, 799.0, 159.0, 32.0, 6.4, 0.87, 0.87, 0.86, 0.0 };

// Rarity colors for chat announcements (index = rarity - 1): white, gray-blue, light blue, dark blue, purple, pink, red, gold
new const rarityColors[][] = { "", "^1", "^1", "^3", "^3", "^4", "^4", "^4" };

// Skin data layout parsed from csgo_skins.ini (fields: "Skin Name" "Model Path" "Submodel Index" "Price" "Rarity")
enum _:skinsInfo { SKIN_NAME[64], SKIN_MODEL[128], SKIN_SUBMODEL, SKIN_PRICE, SKIN_RARITY };

// Case type pools: maximum rarity each case type can drop (rarity bands from GDD)
// type 1 = CS:GO Weapon Case (Common/Uncommon/Rare), type 2 = Operation Bravo Case (adds Mythical),
// type 3 = Chroma Case (adds Legendary/Ancient/Exceedingly Rare — knife/glove tier)
enum _:caseInfo { CASE_TYPE, CASE_NAME[32], CASE_CVAR[24], CASE_DEFVAL[8], CASE_MAX_RARITY, Float:CASE_PRICE_POINTER };
enum _:playerCase { PCASE_CASE, PCASE_KEY };

new caseTypes[][caseInfo] = {
	{ 0,	"CS:GO Weapon Case",	"csgo_case_price_1",	"2.50",	RARITY_RATE,	0.0 },
	{ 0,	"Operation Bravo Case",	"csgo_case_price_2",	"5.00",	RARITY_MYTHICAL,	0.0 },
	{ 0,	"Chroma Case",		"csgo_case_price_3",	"10.00",	RARITY_EXCEEDINGLY_RARE,	0.0 }
};

new Array:skins, Array:playerSkins[MAX_PLAYERS + 1];

new playerData[MAX_PLAYERS + 1][playerCase][sizeof caseTypes], playerName[MAX_PLAYERS + 1][64], playerSteamId[MAX_PLAYERS + 1][35],
	Handle:sql, bool:sqlConnected, saveType, stTrakChance;
new Float:caseKeyPrice;

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	register_clcmd("say /cases", "cases_menu");
	register_clcmd("say /opencase", "cases_open_menu");
	register_clcmd("say /buycase", "cases_buy_menu");
	register_clcmd("say_team /cases", "cases_menu");
	register_clcmd("say_team /opencase", "cases_open_menu");
	register_clcmd("say_team /buycase", "cases_buy_menu");

	register_concmd("amx_case_give", "cmd_case_give", ADMIN_FLAG, "<name/#id> <type> <count>");
	register_concmd("amx_case_give_key", "cmd_case_give_key", ADMIN_FLAG, "<name/#id> <type> <count>");

	for (new i = 0; i < sizeof caseTypes; i++) {
		bind_pcvar_float(create_cvar(caseTypes[i][CASE_CVAR], caseTypes[i][CASE_DEFVAL]), caseTypes[i][CASE_PRICE_POINTER]);
	}

	bind_pcvar_float(create_cvar("csgo_case_key_price", "2.20"), caseKeyPrice);

	new saveTypePointer = get_cvar_pointer("csgo_save_type"), statTrakPointer = get_cvar_pointer("csgo_stattrak_chance");

	bind_pcvar_num(saveTypePointer ? saveTypePointer : create_cvar("csgo_save_type", "0"), saveType);
	bind_pcvar_num(statTrakPointer ? statTrakPointer : create_cvar("csgo_stattrak_chance", "10"), stTrakChance);
}

// Custom (Gl): nagrade (MVP, daily, level up) dolaze preko csgo_core
// case-queue (nVault) — zato što ti moduli učitavaju PRE csgo_cases.
// Ovdje samo primamo što je u redu.
public _csgo_give_case(id, caseType, count)
{
	if (!is_user_connected(id) || caseType < 0 || caseType >= sizeof caseTypes || count <= 0) return 0;

	playerData[id][PCASE_CASE][caseType] += count;

	save_inventory(id);

	client_print_color(id, print_chat, "%s Dobio si ^3%i^1x kutiju ^3%s^1!", CHAT_PREFIX, count, caseTypes[caseType][CASE_NAME]);

	return count;
}

public drain_case_queue(id)
{
	if (!is_user_connected(id)) return;

	new queued = csgo_take_pending_cases(id);

	if (queued > 0) _csgo_give_case(id, 0, queued);
}

public plugin_precache()
{
	skins = ArrayCreate(skinsInfo);

	new file[128], skin[skinsInfo], lineData[256], tempValue[5][128], bool:error;

	get_localinfo("amxx_configsdir", file, charsmax(file));
	format(file, charsmax(file), "%s/csgo_skins.ini", file);

	if (!file_exists(file)) set_fail_state("[CS:GO] No skins configuration file csgo_skins.ini!");

	new fileOpen = fopen(file, "r");

	while (!feof(fileOpen)) {
		fgets(fileOpen, lineData, charsmax(lineData)); trim(lineData);

		// Custom (Gl): SKINS_PATHS= je konfiguraciona direktiva (putanja do modela),
// nije skin linija — bez ovoga parser pada na file_exists i set_fail_state.
		if (lineData[0] == ';' || lineData[0] == '^0' || lineData[0] == '/' || lineData[0] == '[' || lineData[0] == EOS) continue;

		if (containi(lineData, "SKINS_PATHS") > -1) continue;

		parse(lineData, tempValue[0], charsmax(tempValue[]), tempValue[1], charsmax(tempValue[]), tempValue[2], charsmax(tempValue[]),
			tempValue[3], charsmax(tempValue[]), tempValue[4], charsmax(tempValue[]));

		formatex(skin[SKIN_NAME], charsmax(skin[SKIN_NAME]), tempValue[0]);
		formatex(skin[SKIN_MODEL], charsmax(skin[SKIN_MODEL]), tempValue[1]);

		skin[SKIN_SUBMODEL] = str_to_num(tempValue[2]);
		skin[SKIN_PRICE] = str_to_num(tempValue[3]);
		skin[SKIN_RARITY] = str_to_num(tempValue[4]);

		if (!file_exists(skin[SKIN_MODEL])) {
			log_to_file("csgo-error.log", "[CS:GO] The file %s containing the skin %s does not exist!", skin[SKIN_MODEL], skin[SKIN_NAME]);

			error = true;
		}

		ArrayPushArray(skins, skin);
	}

	fclose(fileOpen);

	if (error) set_fail_state("[CS:GO] Not all the skins were loaded. Check the error logs!");

	if (!ArraySize(skins)) set_fail_state("[CS:GO] No skin has been loaded. Check the configuration file csgo_skins.ini!");

	log_amx("Loaded %i skins for cases.", ArraySize(skins));

	for (new i = 1; i <= MAX_PLAYERS; i++) playerSkins[i] = ArrayCreate(64);
}

public plugin_cfg()
{
	new error[256];

	// Custom (Gl): zajednicki DB sloj (csgo_db.amxx) — handleovi su vlasnistvo csgo_db.
	sql = csgo_db_sql();

	new Handle:connectHandle = csgo_db_connection();

	if (connectHandle == Empty_Handle) {
		log_to_file("csgo-error.log", "[CS:GO Cases] Init SQL Error: shared connection unavailable (pogledaj [CS:GO DB] u logu)");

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

	if (!hasError) sqlConnected = true;
}

public plugin_end()
{
	ArrayDestroy(skins);

	for (new i = 1; i <= MAX_PLAYERS; i++) ArrayDestroy(playerSkins[i]);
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

	ArrayClear(playerSkins[id]);

	set_task(0.1, "load_inventory", id + TASK_LOAD);

	// Custom (Gl): praznimo nVault queue iz csgo_core (nagrade koje su
	// stigle pre nego što se ovaj plugin učitao)
	set_task(1.0, "drain_case_queue", id + TASK_LOAD + 1);
	set_task(0.1, "load_owned_skins", id + TASK_SKINS);
}

public client_disconnected(id)
{
	remove_task(id + TASK_LOAD);
	remove_task(id + TASK_SKINS);

	for (new i = 0; i < sizeof caseTypes; i++) {
		playerData[id][PCASE_CASE][i] = 0;
		playerData[id][PCASE_KEY][i] = 0;
	}

	ArrayClear(playerSkins[id]);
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

	// Custom (Gl): kutije se vise NE kupuju — dobijaju se kao nagrada
	// (MVP mape, daily reward, level-up). U meniju ostaje SAMO kupovina ključa.
	formatex(menuData, charsmax(menuData), "\wBuy a key \y[%.2f EUR]", caseKeyPrice);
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
		formatex(menuData, charsmax(menuData), "\w%s key \y[%.2f EUR]", caseTypes[i][CASE_NAME], caseKeyPrice);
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
		client_print_color(id, id, "%s You need ^3%.2f EUR^1 but only have ^3%.2f EUR^1.", CHAT_PREFIX, total, csgo_get_money(id));

		return PLUGIN_HANDLED;
	}

	csgo_add_money(id, -total);

	// Custom (Gl): samo ključ — kutije dolaze iz MVP / daily / level up
	playerData[id][PCASE_KEY][item]++;

	save_inventory(id);

	client_print_color(id, id, "%s Bought a ^3%s^1 key for ^3%.2f EUR^1.", CHAT_PREFIX, caseTypes[item][CASE_NAME], total);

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

	// Custom (Gl): kapija za nagrade
	if (!csgo_can_reward(id)) {
		client_print_color(id, id, "%s Nagrade su onemogucene u ovom rezimu.", CHAT_PREFIX);
		return;
	}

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

	csgo_give_skin(id, skinId);

	ArrayPushString(playerSkins[id], skin[SKIN_NAME]);

	new bool:statTrak = (stTrakChance > 0 && random_num(1, 100) <= stTrakChance);

	if (statTrak) csgo_mark_skin_stattrak(id, skinId);

	new color[3];

	copy(color, charsmax(color), rarityColors[skin[SKIN_RARITY] - 1]);

	for (new player = 1; player <= MAX_PLAYERS; player++) {
		if (!is_user_connected(player) || is_user_hltv(player) || is_user_bot(player)) continue;

		client_print_color(player, id, "%s %s opened ^3%s^1 and got: %s%s^1%s", CHAT_PREFIX, playerName[id], caseTypes[caseType][CASE_NAME], color, skin[SKIN_NAME], statTrak ? " ^3StatTrak(TM)^1" : "");
	}

	log_to_file("csgo-case.log", "Player %s opened case type %i (%s) and got skin %s (%i rarity)%s", playerName[id], caseType + 1, caseTypes[caseType][CASE_NAME], skin[SKIN_NAME], skin[SKIN_RARITY], statTrak ? " StatTrak" : "");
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

// Checks whether the player already owns a skin (owned skins are cached from csgo_skins at connect)
stock has_skin(id, skinId)
{
	if (skinId < 0 || skinId >= ArraySize(skins)) return 0;

	static skinName[64];

	ArrayGetString(skins, skinId, skinName, charsmax(skinName));

	for (new i = 0; i < ArraySize(playerSkins[id]); i++) {
		static ownedName[64];

		ArrayGetString(playerSkins[id], i, ownedName, charsmax(ownedName));

		if (equal(ownedName, skinName)) return 1;
	}

	return 0;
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

// SQL — load the list of skins owned by the player (async, from csgo_skins written by csgo_core)
public load_owned_skins(id)
{
	id -= TASK_SKINS;

	if (!sqlConnected) {
		set_task(1.0, "load_owned_skins", id + TASK_SKINS);

		return;
	}

	new queryData[256], tempId[1];

	tempId[0] = id;

	switch (saveType) {
		case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT skin FROM `csgo_skins` WHERE name = ^"%s^";", playerName[id]);
		case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT skin FROM `csgo_skins` WHERE steamid = ^"%s^";", playerSteamId[id]);
	}

	SQL_ThreadQuery(sql, "load_owned_skins_handle", queryData, tempId, sizeof(tempId));
}

public load_owned_skins_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	new id = tempId[0];

	// Async callback may arrive after the player disconnected
	if (!is_user_connected(id)) return;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Cases] Owned skins SQL Error: %s (%d)", error, errorNum);

		return;
	}

	while (SQL_MoreResults(query)) {
		static skinName[64];

		SQL_ReadResult(query, SQL_FieldNameToNum(query, "skin"), skinName, charsmax(skinName));

		ArrayPushString(playerSkins[id], skinName);

		SQL_NextRow(query);
	}
}

// SQL — load per-player case/key counts (async, per case type)
public load_inventory(id)
{
	id -= TASK_LOAD;

	if (!sqlConnected) {
		set_task(1.0, "load_inventory", id + TASK_LOAD);

		return;
	}

	new queryData[256], tempId[1];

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

// SQL - persist all case/key counts (one atomic INSERT ... ON DUPLICATE KEY UPDATE per case type)
save_inventory(id)
{
	if (!sqlConnected || !is_user_connected(id)) return;

	new queryData[256];

	for (new i = 0; i < sizeof caseTypes; i++) {
		formatex(queryData, charsmax(queryData), "INSERT INTO `csgo_case_inventory` (name, steamid, case_type, cases, keys) VALUES (^"%s^", ^"%s^", %i, %i, %i) ON DUPLICATE KEY UPDATE cases = %i, keys = %i;",
			playerName[id], playerSteamId[id], i, playerData[id][PCASE_CASE][i], playerData[id][PCASE_KEY][i], playerData[id][PCASE_CASE][i], playerData[id][PCASE_KEY][i]);

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	}
}

public ignore_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	if (failState) {
		if (failState == TQUERY_CONNECT_FAILED) log_to_file("csgo-error.log", "[CS:GO Cases] Could not connect to SQL database. [%d] %s", errorNum, error);
		else if (failState == TQUERY_QUERY_FAILED) log_to_file("csgo-error.log", "[CS:GO Cases] Query failed. [%d] %s", errorNum, error);
	}

	return PLUGIN_CONTINUE;
}