// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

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

// Per-mille rarity drop odds per case open (index = rarity) - LAN balance 2026-12-20:
// Common 72%, Uncommon 20%, Rare 6%, Mythical 1.5%, Legendary 0.25%, Ancient 0.15%, Exceedingly Rare 0.10%
new const Float:rarityOdds[] = { 0.0, 720.0, 200.0, 60.0, 15.0, 2.5, 1.5, 1.0, 0.0 };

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

new playerData[MAX_PLAYERS + 1][playerCase][sizeof caseTypes], playerName[MAX_PLAYERS + 1][64], playerSafeName[MAX_PLAYERS + 1][128], playerSteamId[MAX_PLAYERS + 1][35],
	Handle:sql, bool:sqlConnected, saveType, stTrakChance;

// Custom (Gl): generacija sesije — stari async load rezultati se odbacuju.
new playerSession[MAX_PLAYERS + 1];
new Float:caseKeyPrice;

public plugin_natives()
{
	// Custom (Gl): csgo_cases je JEDINI vlasnik case inventory-ja. Moduli
	// (ranks/daily/levels) zovu ovaj native; nema vise nVault queue-a u core-u.
	register_native("csgo_give_case", "_csgo_give_case", 1);
	register_native("csgo_give_key", "_csgo_give_key", 1);
}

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

	bind_pcvar_float(create_cvar("csgo_case_key_price", "1.00"), caseKeyPrice);

	new saveTypePointer = get_cvar_pointer("csgo_save_type"), statTrakPointer = get_cvar_pointer("csgo_stattrak_chance");

	bind_pcvar_num(saveTypePointer ? saveTypePointer : create_cvar("csgo_save_type", "0"), saveType);
	bind_pcvar_num(statTrakPointer ? statTrakPointer : create_cvar("csgo_stattrak_chance", "10"), stTrakChance);
}

// Custom (Gl): native za nagrade (MVP, daily, level up). Poziva se direktno
// iz drugih modula — nema vise nVault queue-a ni drain logike.
public _csgo_give_case(id, caseType, count)
{
	if (!is_user_connected(id) || caseType < 0 || caseType >= sizeof caseTypes || count <= 0) return 0;

	playerData[id][PCASE_CASE][caseType] += count;

	save_inventory(id);

	client_print_color(id, print_chat, "%s Dobio si ^3%i^1x kutiju ^3%s^1!", CHAT_PREFIX, count, caseTypes[caseType][CASE_NAME]);

	return count;
}

public _csgo_give_key(id, caseType, count)
{
	if (!is_user_connected(id) || caseType < 0 || caseType >= sizeof caseTypes || count <= 0) return 0;

	playerData[id][PCASE_KEY][caseType] += count;

	save_inventory(id);

	return count;
}

public csgo_reset_data()
{
	for (new i = 1; i <= MAX_PLAYERS; i++) {
		for (new c = 0; c < sizeof caseTypes; c++) {
			playerData[i][PCASE_CASE][c] = 0;
			playerData[i][PCASE_KEY][c] = 0;
		}

		ArrayClear(playerSkins[i]);
	}

	if (sql != Empty_Handle) {
		new queryData[64];

		formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_case_inventory`;");

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	}
}

#include "modules/cases/init.inl"
#include "modules/cases/menus.inl"
#include "modules/cases/persistence.inl"
