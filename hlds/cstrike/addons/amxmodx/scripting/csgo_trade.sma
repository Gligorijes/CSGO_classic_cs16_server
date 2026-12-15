// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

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

// Custom (Gl): generacija sesije — async rezultati za napusten slot se odbacuju.
new playerSession[MAX_PLAYERS + 1];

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
	// Custom (Gl): nova generacija sesije.
	playerSession[id]++;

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

#include "modules/trade/skin_map.inl"
#include "modules/trade/session.inl"
#include "modules/trade/builder.inl"
#include "modules/trade/offer.inl"
#include "modules/trade/execution.inl"
