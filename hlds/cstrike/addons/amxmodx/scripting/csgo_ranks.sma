// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <sqlx>
#include <csgo_db>
#include <csx>
#include <fakemeta>
#include <fakemeta_stocks>
#include <engine>
#include <engine_stocks>
#include <hamsandwich>
#include <nvault>
#include <csgomod>

#define PLUGIN	"CS:GO Rank System"
#define AUTHOR	"O'Zone"

#pragma dynamic 65536
#pragma semicolon 1

// Custom (Gl): generacija sesije — async load rezultati za napusten slot se
// odbacuju (slot reuse).
new playerSession[MAX_PLAYERS + 1];

#include "modules/ranks/state.inl"
#include "modules/ranks/time_utils.inl"
#include "modules/ranks/rating.inl"
#include "modules/ranks/persistence.inl"
#include "modules/ranks/hud.inl"
#include "modules/ranks/statistics.inl"

new const commandMenu[][] = { "statsmenu", "menustaty", "say /statsmenu", "say_team /statsmenu", "say /statymenu", "say_team /statymenu",
	"say /menustaty", "say_team /menustaty" };
new const commandRank[][] = { "ranga", "say /ranga", "say_team /ranga", "say /myrank", "say_team /myrank" };
new const commandRanks[][] = { "rangi", "say /rangi", "say_team /rangi", "say /ranks", "say_team /ranks" };
new const commandTopRanks[][] = { "toprangi", "say /toprangi", "say_team /toprangi", "say /topranks", "say_team /topranks",
	"say /rangitop15", "say_team /rangitop15", "say /rankstop15", "say_team /rankstop15", "say /rtop15", "say_team /rtop15"};
new const commandTime[][] = { "czas", "say /czas", "say_team /czas", "say /time", "say_team /time" };
new const commandTopTime[][] = { "topczas", "say /topczas", "say_team /topczas", "say /toptime", "say_team /toptime", "say /czastop15",
	"say_team /czastop15", "say /timetop15", "say_team /timetop15", "say /ttop15", "say_team /ttop15", "say /ctop15", "say_team /ctop15" };
new const commandMedals[][] = { "medale", "say /medale", "say_team /medale", "say /medals", "say_team /medals" };
new const commandTopMedals[][] = { "topmedale", "say /topmedale", "say_team /topmedale", "say /topmedals", "say_team /topmedals",
	"say /medalstop15", "say_team /medalstop15", "say /medaletop15", "say_team /medaletop15", "say /mtop15", "say_team /mtop15"};
new const commandStats[][] = { "staty", "say /staty", "say_team /staty", "say /beststats", "say_team /beststats" };
new const commandTopStats[][] = { "topstaty", "say /topstaty", "say_team /topstaty", "say /topstats", "say_team /topstats",
	"say /statytop15", "say_team /statytop15", "say /statstop15", "say_team /statstop15", "say /stop15", "say_team /stop15"};
new const commandHud[][] = { "hud", "say /hud", "say_team /hud", "say /zmienhud", "say_team /zmienhud", "say /changehud", "say_team /changehud" };

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	bind_pcvar_num(create_cvar("csgo_ranks_unranked_kills", "100"), unrankedKills);
	bind_pcvar_float(create_cvar("csgo_ranks_winner_reward", "10.0"), winnerReward);
	bind_pcvar_string(create_cvar("csgo_ranks_icon_flags", "abcd"), iconFlags, charsmax(iconFlags));

	bind_pcvar_string(create_cvar("csgo_ranks_hud_site", ""), hudSite, charsmax(hudSite));
	bind_pcvar_float(create_cvar("csgo_ranks_hud_refresh", "0.5"), hudRefresh);
	bind_pcvar_num(create_cvar("csgo_ranks_hud_account", "0"), hudAccount);
	bind_pcvar_num(create_cvar("csgo_ranks_hud_clan", "0"), hudClan);
	bind_pcvar_num(create_cvar("csgo_ranks_hud_operation", "0"), hudOperation);

	bind_pcvar_num(get_cvar_pointer("csgo_save_type"), saveType);

	for (new i; i < sizeof commandMenu; i++) register_clcmd(commandMenu[i], "cmd_menu");
	for (new i; i < sizeof commandRank; i++) register_clcmd(commandRank[i], "cmd_rank");
	for (new i; i < sizeof commandRanks; i++) register_clcmd(commandRanks[i], "cmd_ranks");
	for (new i; i < sizeof commandTopRanks; i++) register_clcmd(commandTopRanks[i], "cmd_topranks");
	for (new i; i < sizeof commandTime; i++) register_clcmd(commandTime[i], "cmd_time");
	for (new i; i < sizeof commandTopTime; i++) register_clcmd(commandTopTime[i], "cmd_toptime");
	for (new i; i < sizeof commandMedals; i++) register_clcmd(commandMedals[i], "cmd_medals");
	for (new i; i < sizeof commandTopMedals; i++) register_clcmd(commandTopMedals[i], "cmd_topmedals");
	for (new i; i < sizeof commandStats; i++) register_clcmd(commandStats[i], "cmd_stats");
	for (new i; i < sizeof commandTopStats; i++) register_clcmd(commandTopStats[i], "cmd_topstats");
	for (new i; i < sizeof commandHud; i++) register_clcmd(commandHud[i], "change_hud");

	RegisterHam(Ham_Spawn, "player", "player_spawn", 1);

	register_message(SVC_INTERMISSION, "message_intermission");

	register_event("TextMsg", "restart_round", "a", "2&#Game_C", "2&#Game_w");
	register_event("HLTV", "new_round", "a", "1=0", "2=0");
	register_event("TextMsg", "hostages_rescued", "a", "2&#All_Hostages_R");
	register_event("StatusValue", "show_icon", "be", "1=2", "2!0");
	register_event("StatusValue", "hide_icon", "be", "1=1", "2=0");

	register_message(get_user_msgid("SayText"), "say_text");

	defaultInfo = get_xvar_id("PlayerName");

	hud = CreateHudSyncObj();
	aimHUD = CreateHudSyncObj();
}

public plugin_cfg()
{
	// Custom (Gl): per-map state mora da se resetuje. `mapChange` se
	// postavlja na intermission-u; bez ovoga new_round prestane da radi
	// posle prve mape, a svaki disconnect otvara novu SQL konekciju.
	mapChange = false;
	round = 0;
	block = false;

	set_task(0.1, "sql_init");
}

public csgo_reset_data()
{
	for (new i = 1; i <= MAX_PLAYERS; i++) rem_bit(i, loaded);

	sqlConnected = false;

	// Custom (Gl): reset = obrisi redove, ne dropuj tabele. `csgo` DB
	// korisnik nema DROP privilegiju.
	new tempData[128];

	formatex(tempData, charsmax(tempData), "DELETE FROM `csgo_ranks`;");

	SQL_ThreadQuery(sql, "ignore_handle", tempData);

	formatex(tempData, charsmax(tempData), "DELETE FROM `csgo_hud`;");

	SQL_ThreadQuery(sql, "ignore_handle", tempData);
}

public plugin_natives()
{
	register_native("csgo_add_kill", "_csgo_add_kill", 1);
	register_native("csgo_get_kills", "_csgo_get_kills", 1);
	register_native("csgo_get_rank", "_csgo_get_rank", 1);
	register_native("csgo_get_rank_name", "_csgo_get_rank_name", 1);
	register_native("csgo_get_current_rank_name", "_csgo_get_current_rank_name", 1);
	register_native("csgo_get_elo", "_csgo_get_elo", 1);
	register_native("csgo_adjust_elo", "_csgo_adjust_elo", 1);
	register_native("csgo_set_elo", "_csgo_set_elo", 1);
}

public plugin_end()
{
	// Sprites are auto-freed by AMXX on plugin unload
}

public client_putinserver(id)
{
	// Custom (Gl): nova generacija sesije.
	playerSession[id]++;

	for (new i = KILLS; i <= CURRENT_HS; i++) playerData[id][i] = 0;

	playerData[id][ELO_RANK] = _:100.0;

	playerData[id][PLAYER_HUD_RED] = 0;
	playerData[id][PLAYER_HUD_GREEN] = 255;
	playerData[id][PLAYER_HUD_BLUE] = 0;
	playerData[id][PLAYER_HUD_POSX] = 70;
	playerData[id][PLAYER_HUD_POSY] = 6;

	rem_bit(id, loaded);
	rem_bit(id, hudLoaded);
	rem_bit(id, visit);

	if (is_user_bot(id) || is_user_hltv(id)) return;

	get_user_authid(id, playerData[id][STEAM_ID], charsmax(playerData[][STEAM_ID]));
	get_user_name(id, playerData[id][NAME], charsmax(playerData[][NAME]));

	mysql_escape_string(playerData[id][NAME], playerData[id][SAFE_NAME], charsmax(playerData[][SAFE_NAME]));

	set_task(0.1, "load_data", id);
}

public client_disconnected(id)
{
	save_data(id, mapChange ? 2 : 1);

	remove_task(id);
	remove_task(id + TASK_HUD);
	remove_task(id + TASK_TIME);
}

public first_round()
	block = false;

public restart_round()
	round = 0;

public new_round()
{
	if (mapChange) return;

	if (!round) {
		set_task(30.0, "first_round");

		block = true;
	}

	round++;

	new bestId, bestFrags, tempFrags, bestDeaths, tempDeaths;

	for (new id = 1; id <= MAX_PLAYERS; id++) {
		if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id)) continue;

		tempFrags = get_user_frags(id);
		tempDeaths = get_user_deaths(id);

		if (tempFrags > 0 && tempFrags > bestFrags) {
			bestFrags = tempFrags;
			bestDeaths = tempDeaths;
			bestId = id;
		}
	}

	if (is_user_connected(bestId) && bestFrags) {
		new bestName[64];

		get_user_name(bestId, bestName, charsmax(bestName));

		for (new i = 1; i <= MAX_PLAYERS; i++) {
			if (!is_user_connected(i) || is_user_hltv(i) || is_user_bot(i)) continue;

			client_print_color(i, bestId, "%L", i, "CSGO_RANKS_CURRENT_LEADER", bestName, bestFrags, bestDeaths);
		}
	}
}

public message_intermission()
{
	mapChange = true;

	new playerName[32], medal[16], winnersId[3], winnersFrags[3], tempFrags, swapFrags, swapId;

	for (new id = 1; id <= MAX_PLAYERS; id++) {
		if (!is_user_connected(id) || is_user_hltv(id) || is_user_bot(id)) continue;

		tempFrags = get_user_frags(id);

		if (tempFrags > winnersFrags[THIRD]) {
			winnersFrags[THIRD] = tempFrags;
			winnersId[THIRD] = id;

			if (tempFrags > winnersFrags[SECOND]) {
				swapFrags = winnersFrags[SECOND];
				swapId = winnersId[SECOND];
				winnersFrags[SECOND] = tempFrags;
				winnersId[SECOND] = id;
				winnersFrags[THIRD] = swapFrags;
				winnersId[THIRD] = swapId;

				if (tempFrags > winnersFrags[FIRST]) {
					swapFrags = winnersFrags[FIRST];
					swapId = winnersId[FIRST];
					winnersFrags[FIRST] = tempFrags;
					winnersId[FIRST] = id;
					winnersFrags[SECOND] = swapFrags;
					winnersId[SECOND] = swapId;
				}
			}
		}
	}

	if (!winnersId[FIRST]) return PLUGIN_CONTINUE;

	for (new i = 2; i >= 0; i--) {
		// Custom (Gl): if map has fewer than 3 scorers, winnersId[SECOND/THIRD] remain 0
		// (world slot) — without guard medals written to row 0 and prints empty name.
		if (!winnersId[i] || !is_user_connected(winnersId[i])) continue;

		switch (i) {
			case THIRD: playerData[winnersId[i]][BRONZE]++;
			case SECOND: playerData[winnersId[i]][SILVER]++;
			case FIRST: {
				playerData[winnersId[i]][GOLD]++;

				// Custom (Gl): reward gate
				if (csgo_can_reward(winnersId[i])) {
					csgo_add_money(winnersId[i], winnerReward);

					// Custom (Gl): map MVP gets a case as reward
					if (!is_user_bot(winnersId[i]))
						client_print_color(winnersId[i], print_chat, "%s MVP mape! Nagrada: ^3+1 kutija^1 (say /cases).", CHAT_PREFIX);

					csgo_give_case(winnersId[i], 0, 1);
				}
			}
		}

		save_data(winnersId[i], 1);
	}

	for (new id = 1; id <= MAX_PLAYERS; id++) {
		if (!is_user_connected(id) || is_user_hltv(id) || is_user_bot(id)) continue;

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_RANKS_MEDALS_BEST");

		for (new i = 2; i >= 0; i--) {
			switch (i) {
				case THIRD: formatex(medal, charsmax(medal), "%L", id, "CSGO_RANKS_MEDALS_BRONZE");
				case SECOND: formatex(medal, charsmax(medal), "%L", id, "CSGO_RANKS_MEDALS_SILVER");
				case FIRST: formatex(medal, charsmax(medal), "%L", id, "CSGO_RANKS_MEDALS_GOLD");
			}

			get_user_name(winnersId[i], playerName, charsmax(playerName));

			if (i == FIRST) {
				client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_RANKS_MEDALS_BEST_MVP", playerName, winnersFrags[i], medal);
			} else {
				client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_RANKS_MEDALS_BEST_EVP", playerName, winnersFrags[i], medal);
			}
		}
	}

	for (new id = 1; id <= MAX_PLAYERS; id++) {
		if (!is_user_connected(id) || is_user_hltv(id) || is_user_bot(id)) continue;

		save_data(id, 1);
	}

	return PLUGIN_CONTINUE;
}

public say_text(msgId, msgDest, msgEnt)
{
	new id = get_msg_arg_int(1);

	if (is_user_connected(id)) {
		new tempMessage[192], message[192], playerName[32], chatPrefix[16], stats[8], body[8], rank;

		get_msg_arg_string(2, tempMessage, charsmax(tempMessage));
		rank = get_user_stats(id, stats, body);

		// Custom (Gl): rank can be 0/negative — then chatPrefix stays
		// uninitialized; explicitly clear it.
		if (rank > 3 || rank < 1) return PLUGIN_CONTINUE;

		chatPrefix[0] = EOS;
		message[0] = EOS;

		switch (rank) {
			case 1: formatex(chatPrefix, charsmax(chatPrefix), "^4[TOP1]");
			case 2: formatex(chatPrefix, charsmax(chatPrefix), "^4[TOP2]");
			case 3: formatex(chatPrefix, charsmax(chatPrefix), "^4[TOP3]");
		}

		if (!equal(tempMessage, "#Cstrike_Chat_All")) {
			add(message, charsmax(message), chatPrefix);
			add(message, charsmax(message), " ");
			add(message, charsmax(message), tempMessage);
		} else {
	        get_user_name(id, playerName, charsmax(playerName));

	        get_msg_arg_string(4, tempMessage, charsmax(tempMessage));
	        set_msg_arg_string(4, "");

	        add(message, charsmax(message), chatPrefix);
	        add(message, charsmax(message), "^3 ");
	        add(message, charsmax(message), playerName);
	        add(message, charsmax(message), "^1 : ");
	        add(message, charsmax(message), tempMessage);
		}

		set_msg_arg_string(2, message);
	}

	return PLUGIN_CONTINUE;
}

public change_hud(id)
{
	if (!is_user_connected(id) || !get_bit(id, hudLoaded)) return PLUGIN_HANDLED;

	new menuData[64], menu;

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_RANKS_HUD_SETTINGS_TITLE");

	menu = menu_create(menuData, "change_hud_handle");

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_RANKS_HUD_SETTINGS_RED", playerData[id][PLAYER_HUD_RED]);
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_RANKS_HUD_SETTINGS_GREEN", playerData[id][PLAYER_HUD_GREEN]);
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_RANKS_HUD_SETTINGS_BLUE", playerData[id][PLAYER_HUD_BLUE]);
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_RANKS_HUD_SETTINGS_X", playerData[id][PLAYER_HUD_POSX]);
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_RANKS_HUD_SETTINGS_Y", playerData[id][PLAYER_HUD_POSY]);
	menu_additem(menu, menuData);

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, menuData);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public change_hud_handle(id, menu, item)
{
	if (!is_user_connected(id) || !get_bit(id, hudLoaded)) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	switch (item) {
		case 0: client_cmd(id, "messagemode CSGO_RANKS_HUD_RED");
		case 1: client_cmd(id, "messagemode CSGO_RANKS_HUD_GREEN");
		case 2: client_cmd(id, "messagemode CSGO_RANKS_HUD_BLUE");
		case 3: client_cmd(id, "messagemode CSGO_RANKS_HUD_X");
		case 4: client_cmd(id, "messagemode CSGO_RANKS_HUD_Y");
	}

	menu_destroy(menu);

	return PLUGIN_HANDLED;
}

public _csgo_add_kill(id, amount)
{
	if (!is_user_connected(id)) return;

	playerData[id][KILLS] += amount;

	check_rank(id);
}

public _csgo_get_kills(id)
	return playerData[id][KILLS];

public _csgo_get_rank(id)
	return playerData[id][RANK];

public _csgo_get_rank_name(rank, data[], length)
{
	if (rank >= 0 && rank <= MAX_RANKS)
		copy(data, length, rankName[rank]);
	else
		data[0] = EOS;
}

public _csgo_get_current_rank_name(id, data[], length)
	copy(data, length, rankName[playerData[id][RANK]]);

public Float:_csgo_get_elo(id)
	return playerData[id][ELO_RANK];

// Custom (Gl): Mix leave penalty / abandoned match ELO korekcija.
// Vraca 1 ako je igrac ucitan i ELO je promenjen u memoriji (i sacuvan),
// 0 ako igrac nije na serveru ili podaci jos nisu ucitani (pozivalac tada
// moze da uradi direktan DB UPDATE za offline igraca).
public _csgo_adjust_elo(id, Float:delta)
{
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || !get_bit(id, loaded))
		return 0;

	new Float:newElo = floatmax(1.0, playerData[id][ELO_RANK] + delta);
	playerData[id][ELO_RANK] = _:newElo;
	check_rank(id);

	return 1;
}

public _csgo_set_elo(id, Float:value)
{
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || !get_bit(id, loaded))
		return 0;

	new Float:newElo = floatmax(1.0, value);
	playerData[id][ELO_RANK] = _:newElo;
	check_rank(id);

	return 1;
}