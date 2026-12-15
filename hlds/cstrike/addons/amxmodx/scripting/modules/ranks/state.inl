// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_ranks — State Module
// Global arrays, cvars, handles, player data

#define MAX_RANKS 18

#define TASK_HUD 7501
#define TASK_TIME 6701

#define STATS 1
#define TEAM_RANK 2
#define ENEMY_RANK 4
#define BELOW_HEAD 8

new const rankName[MAX_RANKS + 1][] = {
	"Unranked",
	"Silver I",
	"Silver II",
	"Silver III",
	"Silver IV",
	"Silver Elite",
	"Silver Elite Master",
	"Gold Nova I",
	"Gold Nova II",
	"Gold Nova III",
	"Gold Nova Master",
	"Master Guardian I",
	"Master Guardian II",
	"Master Guardian Elite",
	"Distinguished Master Guardian",
	"Legendary Eagle",
	"Legendary Eagle Master",
	"Supreme Master First Class",
	"Global Elite"
};

new const rankElo[MAX_RANKS + 1] = {
	-1,
	0,
	100,
	120,
	140,
	160,
	180,
	200,
	215,
	230,
	245,
	260,
	275,
	290,
	315,
	340,
	370,
	410,
	450
};

enum _:playerInfo { 
	KILLS, RANK, TIME, FIRST_VISIT, LAST_VISIT, BRONZE, SILVER, GOLD, MEDALS, BEST_STATS, BEST_KILLS,
	BEST_DEATHS, BEST_HS, CURRENT_STATS, CURRENT_KILLS, CURRENT_DEATHS, CURRENT_HS, PLAYER_HUD_RED, PLAYER_HUD_GREEN,
	PLAYER_HUD_BLUE, PLAYER_HUD_POSX, PLAYER_HUD_POSY, Float:ELO_RANK, NAME[32], SAFE_NAME[64], STEAM_ID[35] 
};

enum _:winners { THIRD, SECOND, FIRST };

new playerData[MAX_PLAYERS + 1][playerInfo], sprites[MAX_RANKS + 1], Handle:sql, bool:sqlConnected, bool:mapChange,
	bool:block, loaded, hudLoaded, visit, hud, aimHUD, defaultInfo, round, hudSite[64], hudAccount, hudClan, hudOperation,
	iconFlags[8], unrankedKills, saveType, Float:winnerReward, Float:hudRefresh;

public plugin_precache()
{
	new spriteFile[32], bool:error;

	for (new i = 0; i <= MAX_RANKS; i++) {
		spriteFile[0] = '^0';

		formatex(spriteFile, charsmax(spriteFile), "sprites/csgo_ranks/%d.spr", i);

		if (!file_exists(spriteFile)) {
			log_to_file("csgo-error.log", "[CS:GO] Missing sprite file: ^"%s^"", spriteFile);

			error = true;
		} else {
			sprites[i] = precache_model(spriteFile);
		}
	}

	if (error) set_fail_state("Missing sprite files, loading the plugin is impossible! Check the logs in csgo_error.log!");
}