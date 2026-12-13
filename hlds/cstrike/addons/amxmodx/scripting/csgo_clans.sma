#include <amxmodx>
#include <hamsandwich>
#include <fakemeta>
#include <sqlx>
#include <csgo_db>
#include <csgomod>

#define PLUGIN	"CS:GO Clans"
#define AUTHOR	"O'Zone"

#define TASK_INFO 9843

new const commandClan[][] = { "say /clan", "say_team /clan", "say /clans", "say_team /clans", "say /klany", "say_team /klany", "say /klan", "say_team /klan", "klan", "clan" };

enum _:clanInfo { CLAN_ID, CLAN_LEVEL, Float:CLAN_MONEY, CLAN_KILLS, CLAN_MEMBERS, CLAN_WINS, Trie:CLAN_STATUS, CLAN_NAME[32] };
enum _:warInfo { WAR_ID, WAR_CLAN, WAR_CLAN2, WAR_PROGRESS, WAR_PROGRESS2, WAR_DURATION, WAR_REWARD };
enum _:statusInfo { STATUS_NONE, STATUS_MEMBER, STATUS_DEPUTY, STATUS_LEADER };
enum _:playerInfo { NAME[32], SAFE_NAME[64], STEAM_ID[35], CLAN, CHOSEN_ID, WAR_FRAGS, WAR_REWARD };

new playerData[MAX_PLAYERS + 1][playerInfo], Handle:sql, bool:sqlConnected, Array:csgoClans, Array:csgoWars, Handle:connection, bool:end, info, loaded,
	Float:createFee, Float:joinFee, membersStart, levelMax, chatPrefix, Float:levelCost, Float:nextLevelCost, membersPerLevel, saveType;

// Custom (Gl): generacija sesije — async rezultati za napusten slot se odbacuju.
new playerSession[MAX_PLAYERS + 1];

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	csgoClans = ArrayCreate(clanInfo);
	csgoWars = ArrayCreate(warInfo);

	for (new i; i < sizeof commandClan; i++) register_clcmd(commandClan[i], "show_clan_menu");

	register_clcmd("SELECT_CLAN_NAME", "create_clan_handle");
	register_clcmd("SELECT_NEW_CLAN_NAME", "change_name_handle");
	register_clcmd("ENTER_EURO_AMOUNT_TO_DEPOSIT", "deposit_money_handle");
	register_clcmd("ENTER_EURO_AMOUNT_TO_WITHDRAW", "withdraw_money_handle");
	register_clcmd("ENTER_KILLS_AMOUNT", "set_war_frags_handle");
	register_clcmd("ENTER_PRIZE_EURO_AMOUNT", "set_war_reward_handle");

	bind_pcvar_float(create_cvar("csgo_clans_create_fee", "250"), createFee);
	bind_pcvar_float(create_cvar("csgo_clans_join_fee", "50"), joinFee);
	bind_pcvar_num(create_cvar("csgo_clans_members_start", "3"), membersStart);
	bind_pcvar_num(create_cvar("csgo_clans_members_per_level", "1"), membersPerLevel);
	bind_pcvar_num(create_cvar("csgo_clans_level_max", "7"), levelMax);
	bind_pcvar_num(create_cvar("csgo_clans_chat_prefix", "1"), chatPrefix);
	bind_pcvar_float(create_cvar("csgo_clans_level_cost", "250"), levelCost);
	bind_pcvar_float(create_cvar("csgo_clans_next_level_cost", "125"), nextLevelCost);

	bind_pcvar_num(get_cvar_pointer("csgo_save_type"), saveType);

	RegisterHam(Ham_Spawn, "player", "player_spawn", 1);

	register_message(get_user_msgid("SayText"), "say_text");
	register_message(SVC_INTERMISSION, "message_intermission");

	register_forward(FM_AddToFullPack, "add_to_full_pack", 1);
}

public plugin_natives()
{
	register_native("csgo_get_user_clan", "_csgo_get_user_clan", 1);
	register_native("csgo_get_user_clan_name", "_csgo_get_user_clan_name", 1);
	register_native("csgo_get_clan_name", "_csgo_get_clan_name", 1);
	register_native("csgo_get_clan_members", "_csgo_get_clan_members", 1);
}

public plugin_cfg()
{
	new csgoClan[clanInfo];

	ArrayPushArray(csgoClans, csgoClan);

	set_task(0.1, "sql_init");
}

public plugin_end()
{
	ArrayDestroy(csgoClans);
}

public csgo_reset_data()
{
	for (new i = 1; i <= MAX_PLAYERS; i++) playerData[i][CLAN_ID] = 0;

	sqlConnected = false;

	new tempData[256];

	formatex(tempData, charsmax(tempData), "DROP TABLE `csgo_clans`; DROP TABLE `csgo_clans_applications`; DROP TABLE `csgo_clans_members`; DROP TABLE `csgo_clans_wars`;");

	SQL_ThreadQuery(sql, "ignore_handle", tempData);
}


#include "modules/clans/init.inl"
#include "modules/clans/main_menu.inl"
#include "modules/clans/manage.inl"
#include "modules/clans/applications.inl"
#include "modules/clans/wars.inl"
#include "modules/clans/info.inl"
#include "modules/clans/persistence.inl"
#include "modules/clans/logic.inl"
