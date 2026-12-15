// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>
#include <sqlx>
#include <csgomod>
#include <csgo_data>

#define PLUGIN "CS:GO Crafting & Scraps"
#undef VERSION
#define VERSION "1.0"
#define AUTHOR "Gligorije (custom)"

// Custom (Gl): Scrap valuta, crafting skinova iz scrapova i Trade-Up
// ugovor (10 skinova istog rariteta -> 1 iz sledeceg).

#define RARITY_UNCOMMON        2
#define RARITY_RARE            3
#define RARITY_MYTHICAL        4
#define RARITY_LEGENDARY       5
#define RARITY_ANCIENT         6
#define RARITY_EXCEEDINGLY_RARE 7
#define RARITY_IMMORTAL        8

#define CRAFT_MENU_MAIN    0
#define CRAFT_MENU_SCRAP   1
#define CRAFT_MENU_BUILD   2
#define CRAFT_MENU_TRADEUP 3

#define TRADEUP_INPUTS 10
// Custom (Gl): core skin ID-evi idu preko 1200, pa 128 nije dovoljno za
// per-skin brojanje kopija u trade-up-u.
#define MAX_SKIN_MAP 2048

enum _:craftInfo { bool:LOADED, SCRAPS, bool:IN_MENU }

enum _:skinConfigInfo { SC_NAME[64], SC_WEAPON[32], SC_RARITY }

new playerData[MAX_PLAYERS + 1][craftInfo], playerName[MAX_PLAYERS + 1][64], playerSteamId[MAX_PLAYERS + 1][35],
	playerSafeName[MAX_PLAYERS + 1][64], Array:skinConfigs, Handle:sql, bool:sqlConnected, saveType, craftEnabled,
	saveTypePointer;

// Trade-up stanje po igracu
new g_tradeInputs[MAX_PLAYERS + 1][TRADEUP_INPUTS];
new g_tradeCount[MAX_PLAYERS + 1];
new g_tradeWeapon[MAX_PLAYERS + 1][32];

// Custom (Gl): generacija sesije — async rezultati za napusten slot se odbacuju.
new playerSession[MAX_PLAYERS + 1];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    saveTypePointer = get_cvar_pointer("csgo_save_type");
    bind_pcvar_num(saveTypePointer ? saveTypePointer : create_cvar("csgo_save_type", "0"), saveType);
    bind_pcvar_num(create_cvar("csgo_craft_enabled", "1"), craftEnabled);

    register_clcmd("say /craft", "cmd_craft", 0, "- scrap / craft / trade-up meni");
    register_clcmd("say /skrap", "cmd_craft", 0, "- scrap / craft / trade-up meni");
    register_clcmd("say /tradeup", "cmd_tradeup", 0, "- trade-up ugovor");

    register_logevent("ev_round_end", 2, "1=Round_End");
}

public plugin_natives()
{
    register_native("csgo_get_scrap", "_csgo_get_scrap", 1);
    register_native("csgo_add_scrap", "_csgo_add_scrap", 1);
    register_native("csgo_set_scrap", "_csgo_set_scrap", 1);
}

public plugin_cfg()
{
    if (!skinConfigs)
        skinConfigs = ArrayCreate(skinConfigInfo);
    else
        ArrayClear(skinConfigs);

    set_task(0.1, "sql_init");
    set_task(0.5, "load_skins_config");
}

public plugin_end()
{
    if (skinConfigs)
        ArrayDestroy(skinConfigs);
}

public csgo_reset_data()
{
    for (new i = 1; i <= MAX_PLAYERS; i++) {
        playerData[i][LOADED] = false;
        playerData[i][SCRAPS] = 0;
        playerData[i][IN_MENU] = false;

        g_tradeCount[i] = 0;
    }

    if (sql != Empty_Handle) {
        new queryData[64];

        formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_scraps`;");

        SQL_ThreadQuery(sql, "ignore_handle", queryData);
    }
}

#include "modules/craft/config.inl"
#include "modules/craft/persistence.inl"
#include "modules/craft/scrap.inl"
#include "modules/craft/tradeup.inl"
