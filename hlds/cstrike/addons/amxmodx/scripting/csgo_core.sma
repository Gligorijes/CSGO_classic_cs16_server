// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <amxmisc>
#include <fakemeta>
#include <fakemeta_util>
#include <hamsandwich>
#include <cstrike>
#include <engine>
#include <sqlx>
#include <csgo_db>
#include <xs>
#include <nvault>
#include <csgomod>

// Custom (Gl): native za rebuild DB tuple nakon config exec
native csgo_db_rebuild_tuple();

#define PLUGIN	"CS:GO Mod Core"
#define AUTHOR	"O'Zone"

#pragma dynamic 65536
#pragma semicolon 1

// Custom (Gl): ADMIN_ADMIN nije stvarni flag koji admin ima (AMXX ga ne
// dodeljuje iz users.ini). Koristimo ADMIN_CVAR + cmd_access provere.
#define ADMIN_FLAG	ADMIN_CVAR

#define FIELD_PLAYER	EV_INT_iuser3
#define FIELD_SKIN		EV_INT_iuser4

#define TASK_SKINS	1045
#define TASK_DATA	2592
#define TASK_AIM	3309
#define TASK_AD		4234
#define TASK_SHELL	5892
#define TASK_SPEC   6012
#define TASK_DEPLOY 7321
#define TASK_FORCE  8568

// Custom (Gl): maksimalan broj skin kopija po strani u atomskom trade-u.
#define TRADE_COMMIT_MAX 64

// Uncomment to disable support for skins based on submodels
//#define DISABLE_SUBMODELS

#if !defined DISABLE_SUBMODELS
#define ANIMATION_IDLE				0
#define ANIMATION_IDLE_UNSIL_USP	8
#define ANIMATION_IDLE_UNSIL_M4A1	7

#define WPNSTATE_USP_SILENCED		(1<<0)
#define WPNSTATE_GLOCK18_BURST_MODE	(1<<1)
#define WPNSTATE_M4A1_SILENCED		(1<<2)
#define WPNSTATE_ELITE_LEFT			(1<<3)
#define WPNSTATE_FAMAS_BURST_MODE	(1<<4)

#define WEAPONTYPE_ELITE	1
#define WEAPONTYPE_GLOCK18	2
#define WEAPONTYPE_FAMAS	3
#define WEAPONTYPE_OTHER	4
#define WEAPONTYPE_M4A1		5
#define WEAPONTYPE_USP		6

#define OBSERVER	4
#endif

#define WEAPON_ALL	31

#define UNSILENCED 	0
#define SILENCED 	1

#define CHANCE      1
#define NONE		-1

#define M4A1		"M4A1"
#define M4A4		"M4A4"
#define KNIFE		"KNIFE"

new const commandSkins[][] = { "skins", "skiny", "say /skins", "say_team /skins", "say /skiny",
	"say_team /skiny", "say /modele", "say_team /modele", "say /model", "say_team /model", "say /jackpot", "say_team /jackpot" };
new const commandKnives[][] = { "nozevi", "noz", "knives", "knife", "say /nozevi", "say_team /nozevi", "say /noz", "say_team /noz",
	"say /knife", "say_team /knife", "say /knives", "say_team /knives" };
new const commandSet[][] = { "set", "ustaw", "say /ustaw", "say_team /ustaw", "say /set", "say_team /set" };
new const commandBuy[][] = { "skinshop", "say /skinshop", "say_team /skinshop", "say /skinbuy", "say_team /skinbuy" };
new const commandRandom[][] = { "draw", "losuj", "say /los", "say_team /los", "say /losuj", "say_team /losuj", "say /draw", "say_team /draw", "say /drawing", "say_team /drawing" };
new const commandExchange[][] = { "exchange", "wymien", "say /exchange", "say_team /exchange", "say /zamien", "say_team /zamien", "say /wymien", "say_team /wymien", "say /wymiana", "say_team /wymiana" };
new const commandGive[][] = { "give", "daj", "say /give", "say_team /give", "say /oddaj", "say_team /oddaj", "say /daj", "say_team /daj" };
new const commandMarket[][] = { "market", "rynek", "say /market", "say_team /market", "say /rynek", "say_team /rynek" };
new const commandSell[][] = { "sell", "wystaw", "say /wystaw", "say_team /wystaw", "say /sprzedaj", "say_team /sprzedaj", "say /sell", "say_team /sell" };
new const commandPurchase[][] = { "purchase", "wykup", "say /wykup", "say_team /wykup", "say /purchase", "say_team /purchase" };
new const commandWithdraw[][] = { "withdraw", "wycofaj", "say /wycofaj", "say_team /wycofaj", "say /withdraw", "say_team /withdraw" };

new const ammoType[][] = { "", "357sig", "", "762nato", "", "buckshot", "", "45acp", "556nato", "", "9mm", "57mm", "45acp", "556nato", "556nato", "556nato",
						"45acp", "9mm", "338magnum", "9mm", "556natobox", "buckshot", "556nato", "9mm", "762nato", "", "50ae", "556nato", "762nato", "", "57mm" };

new const weaponSlots[] = { -1, 2, -1, 1, 4, 1, 5, 1, 1, 4, 2, 2, 1, 1, 1, 1, 2, 2, 1, 1, 1, 1, 1, 1, 1, 4, 2, 1, 1, 3, 1 };
new const maxBPAmmo[] = { -1, 52, -1, 90, 1, 32, 1, 100, 90, 1, 120, 100, 100, 90, 90, 90, 100, 120, 30, 120, 200, 32, 90, 120, 90, 2, 35, 90, 90, -1, 100 };

#if !defined DISABLE_SUBMODELS
new const defaultShell[] = "models/pshell.mdl",
		  shotgunShell[] = "models/shotgunshell.mdl";
#endif

new const availableWeapons[][] = { "weapon_p228", "weapon_scout", "weapon_hegrenade", "weapon_xm1014", "weapon_c4", "weapon_mac10",
		"weapon_aug", "weapon_smokegrenade", "weapon_elite", "weapon_fiveseven", "weapon_ump45", "weapon_sg550", "weapon_galil",
		"weapon_famas", "weapon_usp", "weapon_glock18", "weapon_awp", "weapon_mp5navy", "weapon_m249", "weapon_m3", "weapon_m4a1",
		"weapon_tmp", "weapon_g3sg1", "weapon_flashbang", "weapon_deagle", "weapon_sg552", "weapon_ak47", "weapon_knife", "weapon_p90" };

enum _:tempInfo { WEAPON, WEAPONS, WEAPON_ENT, EXCHANGE_PLAYER, EXCHANGE, EXCHANGE_FOR_SKIN, GIVE_PLAYER, SALE_SKIN, BUY_SKIN,
	BUY_WEAPON, BUY_SUBMODEL, ADD_SKIN, Float:COUNTDOWN };
enum _:playerInfo { ACTIVE[CSW_P90 + 1], Float:MONEY, SKIN, SUBMODEL, bool:SKINS_LOADED, bool:DATA_LOADED, bool:EXCHANGE_BLOCKED,
	bool:MENU_BLOCKED, bool:SKINS_BLOCKED, bool:HUD_BLOCKED, TEMP[tempInfo], NAME[32], SAFE_NAME[64], STEAM_ID[35] };
enum _:playerSkinsInfo { SKIN_ID, SKIN_COUNT };
enum _:skinsInfo { SKIN_NAME[64], SKIN_WEAPON[32], SKIN_WEAPON_SHORT[32], SKIN_MODEL[128], SKIN_SUBMODEL, SKIN_PRICE, SKIN_RARITY };
// Custom (Gl): MARKET_OWNER_* cuvaju identitet vlasnika listinga da bi skin
// mogao da se vrati u bazu i kada vlasnik nije na serveru (refund).
enum _:marketInfo { MARKET_ID, MARKET_SKIN, MARKET_OWNER, Float:MARKET_PRICE, MARKET_OWNER_NAME[64], MARKET_OWNER_STEAM[35], MARKET_WEAPON[32], MARKET_SKIN_NAME[64] };
enum _:typeInfo { TYPE_NAME, TYPE_STEAM_ID };
enum _:skinRarity { RARITY_COMMON = 1, RARITY_UNCOMMON, RARITY_RATE, RARITY_MYTHICAL, RARIRTY_LEGENDARY, RARITY_ANCIENT, RARITY_EXCEEDINGLY_RARE, RARITY_IMMORTAL };
enum _:menuTypes { MENU_SET, MENU_BUY, MENU_RANDOM, MENU_ADD };

new playerData[MAX_PLAYERS + 1][playerInfo], Array:playerSkins[MAX_PLAYERS + 1], Float:randomSkinPrice[WEAPON_ALL + 1], overallSkinChance[WEAPON_ALL + 1],
	bool:canPickup[MAX_PLAYERS + 1], Array:skins, Array:weapons, Array:market, Handle:sql, Handle:connection, saveType, marketSkins, multipleSkins, defaultSkins,
	skinChance, skinChanceSVIP, silencerAttached, Float:skinChancePerMember, maxMarketSkins, Float:marketCommision, Float:killReward, Float:killHSReward,
	Float:bombReward, Float:defuseReward, Float:hostageReward, Float:winReward, Float:botMultiplier, Float:vipMultiplier, Float:svipMultiplier, minPlayers,
	minPlayerFilter, bool:end, bool:sqlConnected, sqlHost[64], sqlUser[64], sqlPassword[64], sqlDatabase[64], skinsPath[64], force, resetHandle, weaponHud,
	stTrakChance, Array:stattrakSkins[MAX_PLAYERS + 1], bool:stTrakLoaded[MAX_PLAYERS + 1], stattrakKills[MAX_PLAYERS + 1];   // custom (Gl): StatTrak skinovi + kill cache
new bool:g_bNewAccount[MAX_PLAYERS + 1];   // custom (Gl): tek kreiran red u csgo_data (welcome pack)

// Custom (Gl): zajednicki "aktivan" flagovi koje postavljaju csgo_match i
// csgo_roundinfo. Reward gate ih samo cita, pa nema zavisnosti od load reda.
new g_pWarmupActive, g_pKnifeActive;

// Custom (Gl): generacija sesije po slotu. Async callbackovi nose (slot,
// generacija) i odbacuju rezultat ako se igrac u medjuvremenu diskonektovao
// ili je novi igrac zauzeo isti slot.
new playerSession[MAX_PLAYERS + 1];

native csgo_get_zeus(id);

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	register_cvar("csgo_version", VERSION, FCVAR_SERVER);

	// Custom (Gl): default vrednosti za shared state flagove. Produceri
	// (csgo_match / csgo_roundinfo) ih menjaju, core ih samo cita.
	g_pWarmupActive = register_cvar("csgo_match_warmup_active", "0");
	g_pKnifeActive = register_cvar("csgo_round_knife_active", "0");

	register_dictionary("csgomod.txt");

	bind_pcvar_string(create_cvar("csgo_sql_host", "localhost", FCVAR_SPONLY | FCVAR_PROTECTED), sqlHost, charsmax(sqlHost));
	bind_pcvar_string(create_cvar("csgo_sql_user", "user", FCVAR_SPONLY | FCVAR_PROTECTED), sqlUser, charsmax(sqlUser));
	bind_pcvar_string(create_cvar("csgo_sql_pass", "password", FCVAR_SPONLY | FCVAR_PROTECTED), sqlPassword, charsmax(sqlPassword));
	bind_pcvar_string(create_cvar("csgo_sql_db", "database", FCVAR_SPONLY | FCVAR_PROTECTED), sqlDatabase, charsmax(sqlDatabase));

	bind_pcvar_num(create_cvar("csgo_save_type", "1"), saveType);
	bind_pcvar_num(create_cvar("csgo_multiple_skins", "1"), multipleSkins);
	bind_pcvar_num(create_cvar("csgo_default_skins", "1"), defaultSkins);
	bind_pcvar_num(create_cvar("csgo_min_players", "1"), minPlayers);
	bind_pcvar_num(create_cvar("csgo_min_player_filter", "0"), minPlayerFilter);
	bind_pcvar_num(create_cvar("csgo_max_market_skins", "5"), maxMarketSkins);
	bind_pcvar_num(create_cvar("csgo_skin_chance", "40"), skinChance);
	bind_pcvar_num(create_cvar("csgo_stattrak_chance", "10"), stTrakChance);   // custom (Gl): sansa da skin padne kao StatTrak
	bind_pcvar_num(create_cvar("csgo_svip_skin_chance", "45"), skinChanceSVIP);
	bind_pcvar_num(create_cvar("csgo_silencer_attached", "1"), silencerAttached);
	bind_pcvar_float(create_cvar("csgo_market_commision", "5"), marketCommision);
	bind_pcvar_float(create_cvar("csgo_clan_skin_chance_per_member", "1"), skinChancePerMember);
	bind_pcvar_float(create_cvar("csgo_kill_reward", "1.00"), killReward);
	bind_pcvar_float(create_cvar("csgo_kill_hs_reward", "0.40"), killHSReward);
	bind_pcvar_float(create_cvar("csgo_bomb_reward", "4.0"), bombReward);
	bind_pcvar_float(create_cvar("csgo_defuse_reward", "4.0"), defuseReward);
	bind_pcvar_float(create_cvar("csgo_hostages_reward", "4.0"), hostageReward);
	bind_pcvar_float(create_cvar("csgo_round_reward", "1.50"), winReward);
	bind_pcvar_float(create_cvar("csgo_multiplier_vip", "1.25"), vipMultiplier);
	bind_pcvar_float(create_cvar("csgo_multiplier_svip", "1.5"), svipMultiplier);
	bind_pcvar_float(create_cvar("csgo_multiplier_bot", "1.0"), botMultiplier);

	for (new i; i < sizeof commandSkins; i++) register_clcmd(commandSkins[i], "skins_menu");
	register_clcmd("say /skin", "skin_quick_command");
	register_clcmd("say_team /skin", "skin_quick_command");
	for (new i; i < sizeof commandKnives; i++) register_clcmd(commandKnives[i], "knives_command");
	for (new i; i < sizeof commandSet; i++) register_clcmd(commandSet[i], "set_skin_menu");
	for (new i; i < sizeof commandBuy; i++) register_clcmd(commandBuy[i], "buy_skin_menu");
	for (new i; i < sizeof commandRandom; i++) register_clcmd(commandRandom[i], "random_skin_menu");
	for (new i; i < sizeof commandExchange; i++) register_clcmd(commandExchange[i], "exchange_skin_menu");
	for (new i; i < sizeof commandGive; i++) register_clcmd(commandGive[i], "give_skin_menu");
	for (new i; i < sizeof commandMarket; i++) register_clcmd(commandMarket[i], "market_menu");
	for (new i; i < sizeof commandSell; i++) register_clcmd(commandSell[i], "market_sell_skin");
	for (new i; i < sizeof commandPurchase; i++) register_clcmd(commandPurchase[i], "market_buy_skin");
	for (new i; i < sizeof commandWithdraw; i++) register_clcmd(commandWithdraw[i], "market_withdraw_skin");

	register_menucmd(register_menuid("Exchange"), (MENU_KEY_8 | MENU_KEY_9 | MENU_KEY_0), "exchange_question_handle");

	register_clcmd("SKIN_PRICE", "set_skin_price");

	register_concmd("csgo_add_skin", "add_skin_menu");
	register_concmd("csgo_reset_data", "cmd_reset_data", ADMIN_FLAG);
	register_concmd("csgo_add_money", "cmd_add_money", ADMIN_FLAG, "<player> <money>");

	register_logevent("log_event_operation", 3, "1=triggered");

	register_event("TextMsg", "hostages_rescued", "a", "2&#All_Hostages_R");
	register_event("SendAudio", "t_win_round" , "a", "2&%!MRAD_terwin");
	register_event("SendAudio", "ct_win_round", "a", "2=%!MRAD_ctwin");
	#if defined DISABLE_SUBMODELS
	register_event("SetFOV", "set_fov" , "be");
	#endif
	register_event("Money", "event_money", "be");

	register_message(SVC_INTERMISSION, "message_intermission");

	register_forward(FM_SetModel, "set_model", 0);

	#if !defined DISABLE_SUBMODELS
	// Custom (Gl): MORA biti registrovano - update_client_data_post blokira
	// klijentsku predikciju oruzja (CD_flNextAttack / CD_WeaponAnim) i salje
	// animaciju sa ispravnim skin submodelom. Bez ovoga klijent na fire/ostalim
	// akcijama sam upise body=2 (EV_WeaponAnimation(anim, 2)) i prikaze
	// pogresan skin (submodel 2).
	register_forward(FM_UpdateClientData, "update_client_data_post", 1);

	register_forward(FM_PlaybackEvent, "client_playback_event");
	register_forward(FM_ClientUserInfoChanged, "client_user_info_changed");
	#endif

	RegisterHam(Ham_AddPlayerItem, "player", "add_player_item", 1);
	RegisterHam(Ham_Spawn, "player", "player_spawn", 1);

	for (new i = 0; i < sizeof availableWeapons; i++) {
		RegisterHam(Ham_Item_Deploy, availableWeapons[i], "weapon_deploy_post", 1);

		#if !defined DISABLE_SUBMODELS
		RegisterHam(Ham_CS_Weapon_SendWeaponAnim, availableWeapons[i], "weapon_send_weapon_anim_post", 1);
		RegisterHam(Ham_Weapon_PrimaryAttack, availableWeapons[i], "weapon_primary_attack");
		#endif
	}

	#if !defined DISABLE_SUBMODELS
	new const traceBullets[][] = { "func_breakable", "func_wall", "func_door", "func_plat", "func_rotating", "worldspawn", "func_door_rotating" };

	for (new i = 0; i < sizeof traceBullets; i++) {
		RegisterHam(Ham_TraceAttack, traceBullets[i], "trace_attack_post", 1);
	}
	#endif

	RegisterHam(Ham_Weapon_SecondaryAttack, "weapon_m4a1", "m4a1_secondary_attack", 0);

	resetHandle = CreateMultiForward("csgo_reset_data", ET_IGNORE);

	weaponHud = CreateHudSyncObj();
}

public plugin_precache()
{
	skins = ArrayCreate(skinsInfo);
	market = ArrayCreate(marketInfo);
	weapons = ArrayCreate(32, 32);

	#if !defined DISABLE_SUBMODELS
	precache_model(defaultShell);
	precache_model(shotgunShell);
	#endif

	new file[128];

	get_localinfo("amxx_configsdir", file, charsmax(file));
	format(file, charsmax(file), "%s/csgo_skins.ini", file);

	if (!file_exists(file)) set_fail_state("[CS:GO] No skins configuration file csgo_skins.ini!");

	new skin[skinsInfo], lineData[256], tempValue[5][128], bool:error, skinsCount = 0, fileCount = 0, fileOpen = fopen(file, "r"), Array:files = ArrayCreate(64, 128);

	while (!feof(fileOpen)) {
		fgets(fileOpen, lineData, charsmax(lineData)); trim(lineData);

		if (lineData[0] == ';' || lineData[0] == '^0' || lineData[0] == '/') continue;

		if (contain(lineData, "SKINS_PATH") != -1) {
			strtok2(lineData, tempValue[0], charsmax(tempValue[]), skinsPath, charsmax(skinsPath), '=', 1);

			continue;
		}

		if (lineData[0] == '[') {
			replace_all(lineData, charsmax(lineData), "[", "");
			replace_all(lineData, charsmax(lineData), "]", "");

			split(lineData, skin[SKIN_WEAPON], charsmax(skin[SKIN_WEAPON]), tempValue[0], charsmax(tempValue[]), " - ");

			replace_all(skin[SKIN_WEAPON], charsmax(skin[SKIN_WEAPON]), "_", " ");

			ArrayPushString(weapons, skin[SKIN_WEAPON]);

			if (is_skin_knife(skin[SKIN_WEAPON])) {
				formatex(skin[SKIN_WEAPON_SHORT], charsmax(skin[SKIN_WEAPON_SHORT]), KNIFE);
			} else if (is_skin_m4a4(skin[SKIN_WEAPON])) {
				copy(skin[SKIN_WEAPON_SHORT], charsmax(skin[SKIN_WEAPON_SHORT]), M4A1);
			} else {
				copy(skin[SKIN_WEAPON_SHORT], charsmax(skin[SKIN_WEAPON_SHORT]), skin[SKIN_WEAPON]);
			}

			continue;
		} else {
			parse(lineData, tempValue[0], charsmax(tempValue[]), tempValue[1], charsmax(tempValue[]), tempValue[2], charsmax(tempValue[]), tempValue[3], charsmax(tempValue[]), tempValue[4], charsmax(tempValue[]));

			formatex(skin[SKIN_NAME], charsmax(skin[SKIN_NAME]), tempValue[0]);
			formatex(skin[SKIN_MODEL], charsmax(skin[SKIN_MODEL]), tempValue[1]);

			skin[SKIN_SUBMODEL] = str_to_num(tempValue[2]);
			skin[SKIN_PRICE] = str_to_num(tempValue[3]);
			skin[SKIN_RARITY] = str_to_num(tempValue[4]);

			if (is_skin_knife(skin[SKIN_WEAPON_SHORT])) {
				if (skin[SKIN_RARITY] < RARITY_EXCEEDINGLY_RARE) {
					skin[SKIN_RARITY] = RARITY_EXCEEDINGLY_RARE;
				}
			} else if (skin[SKIN_RARITY] == RARITY_EXCEEDINGLY_RARE) {
				skin[SKIN_RARITY] = RARITY_ANCIENT;
			}

			if (!file_exists(skin[SKIN_MODEL])) {
				log_to_file("csgo-error.log", "[CS:GO] The file %s containing the skin %s does not exist!", skin[SKIN_MODEL], skin[SKIN_NAME]);

				error = true;
			} else {
				new bool:found;

				for (new i = 0; i < ArraySize(files); i++) {
					ArrayGetString(files, i, file, charsmax(file));

					if (equal(file, skin[SKIN_MODEL])) found = true;
				}

				// GoldSrc precache lista broji svaki poziv (i duplikate) prema
				// limitu od 512 modela - precache-uj samo prvi put po modelu.
				if (!found) {
					precache_model(skin[SKIN_MODEL]);
					ArrayPushString(files, skin[SKIN_MODEL]);
				}

				skinsCount++;
			}

			ArrayPushArray(skins, skin);
		}
	}

	fclose(fileOpen);

	for (new i = 0; i < sizeof availableWeapons; i++) {
		static weapon[32], weaponModel[128];

		copy(weapon, charsmax(weapon), availableWeapons[i]);

		if (equal(weapon, "weapon_c4") || equal(weapon, "weapon_hegrenade") || equal(weapon, "weapon_flashbang") || equal(weapon, "weapon_smokegrenade")) continue;

		#if !defined DISABLE_SUBMODELS
		formatex(weaponModel, charsmax(weaponModel), "models/%s/%s/v_%s_0.mdl", skinsPath, weapon[7], weapon[7]);
		#else
		formatex(weaponModel, charsmax(weaponModel), "models/%s/%s/v_%s.mdl", skinsPath, weapon[7], weapon[7]);
		#endif

		if (!file_exists(weaponModel)) {
			log_to_file("csgo-error.log", "[CS:GO] The file %s containing one of the default skins does not exist!", weaponModel);

			error = true;
		} else {
			new bool:precached;

			for (new i = 0; i < ArraySize(skins); i++) {
				ArrayGetArray(skins, i, skin);

				if (equal(weaponModel, skin[SKIN_MODEL])) {
					precached = true;
				}
			}

			if (!precached) {
				fileCount++;

				precache_model(weaponModel);
			}

			skinsCount++;
		}
	}

	if (error) set_fail_state("[CS:GO] Not all the skins were loaded. Check the error logs!");

	if (!ArraySize(skins)) set_fail_state("[CS:GO] No skin has been loaded. Check the configuration file csgo_skins.ini!");

	for (new i = 1; i <= MAX_PLAYERS; i++) playerSkins[i] = ArrayCreate(playerSkinsInfo);
	for (new i = 1; i <= MAX_PLAYERS; i++) stattrakSkins[i] = ArrayCreate(64);   // custom (Gl): ST lista po igracu

	log_amx("CS:GO Mod by O'Zone (v%s).", VERSION);
	log_amx("Loaded %i skins from %i files.", skinsCount, ArraySize(files) + fileCount);

	set_task(0.1, "load_skins_details");
}

public load_skins_details()
{
	new file[128];

	get_localinfo("amxx_configsdir", file, charsmax(file));
	format(file, charsmax(file), "%s/csgo_skins.ini", file);

	if (!file_exists(file)) set_fail_state("[CS:GO] No skins configuration file csgo_skins.ini!");

	new skin[skinsInfo], lineData[256], tempValue[4][64], tempPrice[16], fileOpen = fopen(file, "r");

	while (!feof(fileOpen)) {
		fgets(fileOpen, lineData, charsmax(lineData)); trim(lineData);

		if (lineData[0] == ';' || lineData[0] == '^0' || lineData[0] == '/') continue;

		if (lineData[0] == '[') {
			replace_all(lineData, charsmax(lineData), "[", "");
			replace_all(lineData, charsmax(lineData), "]", "");

			split(lineData, skin[SKIN_WEAPON], charsmax(skin[SKIN_WEAPON]), tempPrice, charsmax(tempPrice), " - ");

			randomSkinPrice[equal(skin[SKIN_WEAPON], "RANDOM") ? WEAPON_ALL : get_weapon_id(skin[SKIN_WEAPON])] = str_to_float(tempPrice);

			continue;
		} else {
			parse(lineData, tempValue[0], charsmax(tempValue[]), tempValue[1], charsmax(tempValue[]), tempValue[2], charsmax(tempValue[]), tempValue[3], charsmax(tempValue[]));

			overallSkinChance[get_weapon_id(skin[SKIN_WEAPON])] += (str_to_num(tempValue[3]) > 1 ? str_to_num(tempValue[3]) : 1);
		}
	}
}


// Custom (Gl): izvrsava jedan DDL/DML upit na shared konekciji i oslobadja
// handle u SVIM granama. Vraca false na prepare/execute gresku.
stock bool:core_sql_exec(Handle:conn, const sql[], const context[])
{
	new Handle:query = SQL_PrepareQuery(conn, sql);

	if (query == Empty_Handle) {
		log_to_file("csgo-error.log", "[CS:GO Mod] Init SQL Error (%s): could not prepare query", context);

		return false;
	}

	if (!SQL_Execute(query)) {
		new error[256];

		SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "[CS:GO Mod] Init SQL Error (%s): %s", context, error);

		SQL_FreeHandle(query);

		return false;
	}

	SQL_FreeHandle(query);

	return true;
}

stock init_sql_connection()
{
	// Custom (Gl): zajednicki DB sloj (csgo_db.amxx) — jedan tuple/connection
	// za sve pluginove; handleovi su vlasnistvo csgo_db, ne oslobadjati ih.
	sql = csgo_db_sql();

	connection = csgo_db_connection();

	if (connection == Empty_Handle) {
		log_to_file("csgo-error.log", "[CS:GO Mod] Init SQL Error: shared connection unavailable (pogledaj [CS:GO DB] u logu)");

		sqlConnected = false;

		set_task(2.0, "init_db");

		return;
	}

	new queryData[512], bool:ok = true;

	// Custom (Gl): PK je (steamid, weapon, skin) — isto kao phase5_skins_pk.sql.
	// save_type "1" (SteamID) je produkcijski; phase5 SQL migrira stare tabele.
	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_skins` (name VARCHAR(64), steamid VARCHAR(35), weapon VARCHAR(35), skin VARCHAR(64), count INT NOT NULL DEFAULT 1, PRIMARY KEY(steamid, weapon, skin));");

	if (!core_sql_exec(connection, queryData, "csgo_skins")) ok = false;

	// StatTrak skinovi — koji (oruzje, skin) parovi su ST varijanta.
	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_stattrak_skins` (name VARCHAR(64), steamid VARCHAR(35), weapon VARCHAR(35), skin VARCHAR(64), kills INT NOT NULL DEFAULT 0, PRIMARY KEY(steamid, weapon, skin));");

	if (!core_sql_exec(connection, queryData, "csgo_stattrak_skins")) ok = false;

	if (!core_sql_exec(connection, "ALTER TABLE `csgo_stattrak_skins` ADD COLUMN IF NOT EXISTS kills INT NOT NULL DEFAULT 0;", "csgo_stattrak_skins.kills")) ok = false;

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_data` (name VARCHAR(64), steamid VARCHAR(35), money DECIMAL(12,2) NOT NULL DEFAULT 0.00, exchange INT NOT NULL DEFAULT 0, menu INT NOT NULL DEFAULT 0, online INT NOT NULL DEFAULT 0, PRIMARY KEY(steamid));");

	if (!core_sql_exec(connection, queryData, "csgo_data")) ok = false;

	if (!core_sql_exec(connection, "ALTER TABLE `csgo_data` ADD COLUMN IF NOT EXISTS hud INT NOT NULL DEFAULT 0;", "csgo_data.hud")) ok = false;
	if (!core_sql_exec(connection, "ALTER TABLE `csgo_data` ADD COLUMN IF NOT EXISTS skins INT NOT NULL DEFAULT 0;", "csgo_data.skins")) ok = false;

	// Custom (Gl): ledger za idempotentne trade transakcije. trade_key je
	// UNIQUE — ponovljen commit istog treta se odbija.
	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_trade_ledger` (`id` BIGINT NOT NULL AUTO_INCREMENT, `trade_key` VARCHAR(96) NOT NULL, `init_steam` VARCHAR(35) NOT NULL, `target_steam` VARCHAR(35) NOT NULL, `init_name` VARCHAR(64), `target_name` VARCHAR(64), `init_euro` DECIMAL(12,2) NOT NULL DEFAULT 0, `target_euro` DECIMAL(12,2) NOT NULL DEFAULT 0, `items` TEXT, `created` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY(`id`), UNIQUE KEY `trade_key` (`trade_key`));");

	if (!core_sql_exec(connection, queryData, "csgo_trade_ledger")) ok = false;

	if (ok) {
		sqlConnected = true;
	} else {
		sqlConnected = false;

		set_task(2.0, "init_db");
	}
}

public init_db()
{
	init_sql_connection();
}

public plugin_cfg()
{
	// Custom (Gl): per-map state. `end` se postavlja na intermission-u i
	// mora se resetovati na svakoj novoj mapi, inace svi disconnecti posle
	// prve mape idu kroz sinhroni save.
	end = false;

	new configPath[64];

	get_localinfo("amxx_configsdir", configPath, charsmax(configPath));

	server_cmd("exec %s/csgo_mod.cfg", configPath);

	// Local overrides: cstrike/secret.cfg is gitignored (already exec'd by
	// server.cfg) and is re-exec'd AFTER csgo_mod.cfg so production DB creds
	// (csgo_sql_*) win over the committed template. The engine resolves
	// "exec secret.cfg" relative to the game dir.
	server_cmd("exec secret.cfg");
	server_exec();

	// Rebuild DB tuple with production credentials from secret.cfg
	csgo_db_rebuild_tuple();

	init_sql_connection();
}

public plugin_end()
{
	// Custom (Gl): na kraju mape — refund svih preostalih market listingа u bazu.
	// plugin_end se izvrsava posle plugin_precache, pa market array vec postoji.
	new marketSkin[marketInfo];

	for (new i = ArraySize(market) - 1; i >= 0; i--)
	{
		ArrayGetArray(market, i, marketSkin);

		refund_skin_to_db(marketSkin[MARKET_OWNER_NAME], marketSkin[MARKET_OWNER_STEAM], marketSkin[MARKET_WEAPON], marketSkin[MARKET_SKIN_NAME]);

		ArrayDeleteItem(market, i);
	}

	// Original plugin_end cleanup
	ArrayDestroy(skins);

	for (new i = 1; i <= MAX_PLAYERS; i++) ArrayDestroy(playerSkins[i]);
	for (new i = 1; i <= MAX_PLAYERS; i++) ArrayDestroy(stattrakSkins[i]);
}

public plugin_natives()
{
	register_native("csgo_get_money", "_csgo_get_money", 1);
	register_native("csgo_add_money", "_csgo_add_money", 1);
	register_native("csgo_set_money", "_csgo_set_money", 1);

	register_native("csgo_get_menu", "_csgo_get_menu", 1);
	register_native("csgo_get_hud", "_csgo_get_hud", 1);
	register_native("csgo_get_skin", "_csgo_get_skin", 1);
	register_native("csgo_get_weapon_skin", "_csgo_get_weapon_skin", 1);
	register_native("csgo_get_skin_name", "_csgo_get_skin_name", 1);
	register_native("csgo_get_current_skin_name", "_csgo_get_current_skin_name", 1);
	register_native("csgo_get_min_players", "_csgo_get_min_players", 0);
	register_native("csgo_can_reward", "_csgo_can_reward", 1);   // custom (Gl): kapija za nagrade
	register_native("csgo_was_new_account", "_csgo_was_new_account", 1);   // custom (Gl): welcome pack za novog igraca
	register_native("csgo_find_skin", "_csgo_find_skin", 1);   // custom (Gl): jedinstveni API za skinove
	register_native("csgo_get_skin_rarity", "_csgo_get_skin_rarity", 1);   // custom (Gl): raritet skina po indeksu
	register_native("csgo_give_random_skin", "_csgo_give_random_skin", 1);
	register_native("csgo_is_skin_stattrak", "_csgo_is_skin_stattrak", 1);   // custom (Gl)
	register_native("csgo_get_equipped_stattrak", "_csgo_get_equipped_stattrak", 1);   // custom (Gl): kill count za equipovani ST skin
	register_native("csgo_give_skin", "_csgo_give_skin", 1);   // custom (Gl): daje konkretan skin (cases/craft/trade)
	// Custom (Gl): csgo_give_case je vlasnistvo csgo_cases (jedan izvor istine
	// za inventory kutija). Core ga vise ne registruje i ne drzi nVault queue.
	register_native("csgo_remove_skin", "_csgo_remove_skin", 1);   // custom (Gl): uklanjaskin iz inventara
	register_native("csgo_mark_skin_stattrak", "_csgo_mark_skin_stattrak", 1);   // custom (Gl): ST mark na skin
	register_native("csgo_get_owned_skin_count", "_csgo_get_owned_skin_count", 1);   // custom (Gl): broj skinova u inventaru
	register_native("csgo_get_skin_count", "_csgo_get_skin_count", 1);   // custom (Gl): broj kopija konkretnog skina
	register_native("csgo_equip_skin", "_csgo_equip_skin", 1);   // custom (Gl): opremi skin (meni)
	register_native("csgo_apply_default_knife", "_csgo_apply_default_knife", 1);   // custom (Gl): session-only team noz (bez DB/vlasnistva)
	register_native("csgo_trade_commit", "_csgo_trade_commit", 1);   // custom (Gl): atomski trade commit (transakcija + ledger)
}

// Custom (Gl): kutije se dodeljuju iskljucivo kroz csgo_cases native
// (csgo_give_case). Core ne drzi paralelni nVault queue — jedan izvor istine.


#include "modules/core/connect.inl"
#include "modules/core/skins_menu.inl"
#include "modules/core/exchange.inl"
#include "modules/core/market.inl"
#include "modules/core/admin.inl"
#include "modules/core/gameplay.inl"
#include "modules/core/persistence.inl"
#include "modules/core/natives.inl"
#include "modules/core/helpers.inl"
#include "modules/core/skin_ops.inl"
#include "modules/core/trade.inl"
#include "modules/core/helpers2.inl"
