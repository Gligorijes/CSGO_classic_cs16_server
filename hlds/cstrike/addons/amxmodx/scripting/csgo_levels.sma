// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <csgo_data>
#include <amxmisc>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>
#include <sqlx>
#include <csx>
#include <csgomod>

#define PLUGIN	"CS:GO Levels"
#define AUTHOR	"O'Zone"

// Custom (Gl): XP and level system module (GDD). Every XP source awards
// points only to REAL players (bots never receive and never feed XP).
//
// Level curve (documented):
//   total XP required to BE level N = 25 * N * (N - 1) (LAN balance 2026-12-20)
//   e.g. level 2 = 50 XP, level 3 = 150 XP, level 4 = 300 XP, level 100 = 247500 XP.
//   The XP cost to go from level N-1 to level N is therefore 50 * (N - 1).
//
// Level-up rewards (GDD):
//   every level -> +1 case (csgo_cases inventory)
//   odd level   -> also +3.00 EUR via csgo_add_money() and +25 XP bonus

#define MAX_LEVEL		100
#define PROGRESS_SEGMENTS	20
#define XP_PER_DAMAGE_POINT	100

#define TASK_LOAD	5187
#define TASK_SAVE	5188

enum _:playerInfo { PLAYER_XP, PLAYER_LEVEL, PLAYER_CASES, PLAYER_NAME[32], PLAYER_SAFE_NAME[64], PLAYER_STEAM_ID[35] };

new playerData[MAX_PLAYERS + 1][playerInfo], playerDamage[MAX_PLAYERS + 1][MAX_PLAYERS + 1], playerDamageTotal[MAX_PLAYERS + 1],
	playerFragsOnRoundStart[MAX_PLAYERS + 1];

new Handle:sql, bool:sqlConnected, saveType, levelsLoaded, levelsDirty;

// Custom (Gl): generacija sesije — async rezultati za napusten slot se odbacuju.
new playerSession[MAX_PLAYERS + 1];

new saveTypePointer;
new levelsEnabled, xpKill, xpHeadshot, xpBombPlant, xpBombDefuse, xpRoundWin, xpMvp, xpAssist, assistDamage, xpLevelUpBonus;

new Float:moneyLevelUpReward;

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	saveTypePointer = get_cvar_pointer("csgo_save_type");
	bind_pcvar_num(saveTypePointer ? saveTypePointer : create_cvar("csgo_save_type", "0"), saveType);
	bind_pcvar_num(create_cvar("csgo_levels_enabled", "1"), levelsEnabled);
	bind_pcvar_num(create_cvar("csgo_levels_xp_kill", "20"), xpKill);
	bind_pcvar_num(create_cvar("csgo_levels_xp_headshot", "10"), xpHeadshot);
	bind_pcvar_num(create_cvar("csgo_levels_xp_bomb_plant", "30"), xpBombPlant);
	bind_pcvar_num(create_cvar("csgo_levels_xp_bomb_defuse", "30"), xpBombDefuse);
	bind_pcvar_num(create_cvar("csgo_levels_xp_round_win", "20"), xpRoundWin);
	bind_pcvar_num(create_cvar("csgo_levels_xp_mvp", "20"), xpMvp);
	bind_pcvar_num(create_cvar("csgo_levels_xp_assist", "10"), xpAssist);
	bind_pcvar_num(create_cvar("csgo_levels_assist_damage", "60"), assistDamage);
	bind_pcvar_num(create_cvar("csgo_levels_xp_bonus", "25"), xpLevelUpBonus);
	bind_pcvar_float(create_cvar("csgo_levels_money_reward", "3.0"), moneyLevelUpReward);

	register_clcmd("say /level", "show_level_info");
	register_clcmd("say_team /level", "show_level_info");
	register_clcmd("say /xp", "show_level_info");
	register_clcmd("say_team /xp", "show_level_info");

	register_concmd("amx_levels_give", "cmd_levels_give", ADMIN_CVAR, "<player> <xp>");

	register_event("Damage", "player_damage", "be", "2!0", "3=0", "4!0");
	register_event("SendAudio", "t_win_round", "a", "2&%!MRAD_terwin");
	register_event("SendAudio", "ct_win_round", "a", "2=%!MRAD_ctwin");
	register_logevent("round_start", 2, "0=World triggered", "1=Round_Start");

	RegisterHam(Ham_Spawn, "player", "player_spawn", 1);
}

public plugin_natives()
{
	register_native("csgo_get_case_tokens", "_csgo_get_case_tokens", 1);
	register_native("csgo_add_xp", "_csgo_add_xp", 1);
}

public plugin_cfg()
	set_task(0.1, "sql_init");

public csgo_reset_data()
{
	for (new i = 1; i <= MAX_PLAYERS; i++) {
		rem_bit(i, levelsLoaded);
		rem_bit(i, levelsDirty);

		playerData[i][PLAYER_XP] = 0;
		playerData[i][PLAYER_LEVEL] = 1;
		playerData[i][PLAYER_CASES] = 0;

		clear_temp_state(i);
	}

	sqlConnected = false;

	// Custom (Gl): reset = obrisi redove, ne dropuj tabelu. `csgo` DB
	// korisnik nema DROP privilegiju.
	new queryData[128];

	formatex(queryData, charsmax(queryData), "DELETE FROM `csgo_levels`;");

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

public sql_init()
{
	// Custom (Gl): koristi deljeni csgo_data.inc sloj (cd_sql_init)
	new queryData[256];

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_levels` (`name` VARCHAR(64), `steamid` VARCHAR(35), `xp` INT NOT NULL DEFAULT 0, `level` INT NOT NULL DEFAULT 1, ");
	add(queryData, charsmax(queryData), "`cases` INT NOT NULL DEFAULT 0, PRIMARY KEY(steamid));");

	if (!cd_sql_init(sql, queryData, "[CS:GO Levels]")) {
		sqlConnected = false;

		set_task(2.0, "sql_init");

		return;
	}

	sqlConnected = true;
}

public client_putinserver(id)
{
	// Custom (Gl): nova generacija sesije.
	playerSession[id]++;

	clear_temp_state(id);

	playerData[id][PLAYER_XP] = 0;
	playerData[id][PLAYER_LEVEL] = 1;
	playerData[id][PLAYER_CASES] = 0;

	rem_bit(id, levelsLoaded);
	rem_bit(id, levelsDirty);

	if (is_user_bot(id) || is_user_hltv(id)) return;

	get_user_authid(id, playerData[id][PLAYER_STEAM_ID], charsmax(playerData[][PLAYER_STEAM_ID]));
	get_user_name(id, playerData[id][PLAYER_NAME], charsmax(playerData[][PLAYER_NAME]));

	mysql_escape_string(playerData[id][PLAYER_NAME], playerData[id][PLAYER_SAFE_NAME], charsmax(playerData[][PLAYER_SAFE_NAME]));

	remove_task(id + TASK_LOAD);

	set_task(0.1, "load_data", id + TASK_LOAD);
}

public client_disconnected(id)
{
	remove_task(id + TASK_LOAD);
	remove_task(id + TASK_SAVE);
	remove_task(id);

	save_data(id);

	rem_bit(id, levelsLoaded);
	rem_bit(id, levelsDirty);

	clear_temp_state(id);
}

public player_spawn(id)
{
	if (!is_user_alive(id) || is_user_bot(id)) return HAM_IGNORED;

	// Custom (Gl): per-life assist temp data — the row (damage this player
	// dealt) is cleared on spawn so damage does not carry over into the next
	// life; the victim column is cleared on death in client_death.
	for (new i = 1; i <= MAX_PLAYERS; i++) playerDamage[id][i] = 0;

	return HAM_IGNORED;
}

public load_data(id)
{
	id -= TASK_LOAD;

	if (!sqlConnected) {
		if (is_user_connected(id)) set_task(1.0, "load_data", id + TASK_LOAD);

		return;
	}

	new queryData[192], tempId[2];

	tempId[0] = id;
	tempId[1] = playerSession[id];

	new where[128];

	cd_where(where, charsmax(where), playerData[id][PLAYER_SAFE_NAME], playerData[id][PLAYER_STEAM_ID], saveType);

	formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_levels` WHERE %s LIMIT 1;", where);

	SQL_ThreadQuery(sql, "load_data_handle", queryData, tempId, sizeof(tempId));
}

public load_data_handle(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
	new id = tempId[0];

	// Custom (Gl): async query can arrive after a disconnect — the slot may
	// already hold another player, so bail out early.
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || tempId[1] != playerSession[id]) return;

	if (failState) {
		log_to_file("csgo-error.log", "[CS:GO Levels] SQL Error: %s (%d)", error, errorNum);

		return;
	}

	if (SQL_MoreResults(query)) {
		playerData[id][PLAYER_XP] = max(0, SQL_ReadResult(query, SQL_FieldNameToNum(query, "xp")));
		playerData[id][PLAYER_LEVEL] = min(MAX_LEVEL, max(1, SQL_ReadResult(query, SQL_FieldNameToNum(query, "level"))));
		playerData[id][PLAYER_CASES] = max(0, SQL_ReadResult(query, SQL_FieldNameToNum(query, "cases")));
	} else {
		new queryData[192];

		// Custom (Gl): INSERT IGNORE — a stuck duplicate key would silently
		// disable every later UPDATE (no saving at all).
		formatex(queryData, charsmax(queryData), "INSERT IGNORE INTO `csgo_levels` (name, steamid) VALUES (^"%s^", ^"%s^");", playerData[id][PLAYER_SAFE_NAME], playerData[id][PLAYER_STEAM_ID]);

		SQL_ThreadQuery(sql, "ignore_handle", queryData);
	}

	set_bit(id, levelsLoaded);
}

public save_data(id)
{
	if (!get_bit(id, levelsLoaded) || !get_bit(id, levelsDirty)) return;

	rem_bit(id, levelsDirty);

	new queryData[256];

	// Custom (Gl): cd_where + set column po saveType-u (umesto switch duplikata)
	new where[128], setCol[96];

	if (saveType) formatex(setCol, charsmax(setCol), "`name` = ^"%s^"", playerData[id][PLAYER_SAFE_NAME]);
	else formatex(setCol, charsmax(setCol), "`steamid` = ^"%s^"", playerData[id][PLAYER_STEAM_ID]);

	cd_where(where, charsmax(where), playerData[id][PLAYER_SAFE_NAME], playerData[id][PLAYER_STEAM_ID], saveType);

	formatex(queryData, charsmax(queryData), "UPDATE `csgo_levels` SET %s, `xp` = %i, `level` = %i, `cases` = %i WHERE %s;", setCol, playerData[id][PLAYER_XP], playerData[id][PLAYER_LEVEL], playerData[id][PLAYER_CASES], where);

	SQL_ThreadQuery(sql, "ignore_handle", queryData);
}

public ignore_handle(failState, Handle:query, error[], errorNum, data[], dataSize)
{
	if (failState == TQUERY_CONNECT_FAILED) log_to_file("csgo-error.log", "[CS:GO Levels] Could not connect to SQL database. [%d] %s", errorNum, error);
	else if (failState == TQUERY_QUERY_FAILED) log_to_file("csgo-error.log", "[CS:GO Levels] Query failed. [%d] %s", errorNum, error);

	return PLUGIN_CONTINUE;
}

// Custom (Gl): native za dohvatanje case tokena (za profil u csgo_mode)
public _csgo_get_case_tokens(id)
{
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || !get_bit(id, levelsLoaded)) return 0;
	return playerData[id][PLAYER_CASES];
}

// Custom (Gl): direktan XP dodatak za missions/rewards (bez csgo_can_reward gate-a)
public _csgo_add_xp(id, amount)
{
	if (!levelsEnabled || amount <= 0 || id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || !get_bit(id, levelsLoaded)) return 0;

	playerData[id][PLAYER_XP] += amount;

	while (playerData[id][PLAYER_LEVEL] < MAX_LEVEL && playerData[id][PLAYER_XP] >= get_level_xp(playerData[id][PLAYER_LEVEL] + 1)) {
		playerData[id][PLAYER_LEVEL]++;
		give_level_reward(id);
	}

	set_bit(id, levelsDirty);

	if (!task_exists(id + TASK_SAVE)) set_task(5.0, "save_delayed", id + TASK_SAVE);

	return amount;
}

public show_level_info(id)
{
	if (!csgo_check_account(id)) return PLUGIN_HANDLED;

	if (!get_bit(id, levelsLoaded)) {
		client_print_color(id, id, "%s Podaci o nivou se jos ucitavaju, pokusaj ponovo za sekund.", CHAT_PREFIX);

		return PLUGIN_HANDLED;
	}

	new level = playerData[id][PLAYER_LEVEL], levelXp, neededXp, percent, bar[PROGRESS_SEGMENTS + 2];

	client_print_color(id, id, "%s Nivo: %d / %d  |  XP: %d  |  Case tokeni: %d", CHAT_PREFIX, level, MAX_LEVEL, playerData[id][PLAYER_XP], playerData[id][PLAYER_CASES]);

	if (level >= MAX_LEVEL) {
		client_print_color(id, id, "%s Napredak: dostigao si maksimalan nivo.", CHAT_PREFIX);
	} else {
		levelXp = playerData[id][PLAYER_XP] - get_level_xp(level);
		neededXp = get_level_xp(level + 1) - get_level_xp(level);
		percent = neededXp ? (levelXp * 100) / neededXp : 100;

		build_progress_bar(bar, charsmax(bar), neededXp ? (levelXp * PROGRESS_SEGMENTS) / neededXp : PROGRESS_SEGMENTS);

		client_print_color(id, id, "%s Napredak do nivoa %d: %d / %d XP [%s] %d%%", CHAT_PREFIX, level + 1, levelXp, neededXp, bar, percent);
	}

	if (level >= MAX_LEVEL) client_print_color(id, id, "%s Sledeca nagrada: maksimalan nivo dostignut.", CHAT_PREFIX);
	else if (!((level + 1) % 2)) client_print_color(id, id, "%s Sledeca nagrada (nivo %d): +1 kutija.", CHAT_PREFIX, level + 1);
	else client_print_color(id, id, "%s Sledeca nagrada (nivo %d): +%.2f EUR i +%d XP.", CHAT_PREFIX, level + 1, moneyLevelUpReward, xpLevelUpBonus);

	return PLUGIN_HANDLED;
}

public cmd_levels_give(id, level, cid)
{
	if (!cmd_access(id, level, cid, 3))
		return PLUGIN_HANDLED;

	new target[32], amount[12];

	read_argv(1, target, charsmax(target));
	read_argv(2, amount, charsmax(amount));

	new player = cmd_target(id, target, 0), addedXp = str_to_num(amount);

	if (!player || addedXp <= 0) {
		console_print(id, "%s Koristenje: amx_levels_give <igrac> <xp>", CONSOLE_PREFIX);

		return PLUGIN_HANDLED;
	}

	if (is_user_bot(player)) {
		console_print(id, "%s Nivoi se prate samo za prave igrace.", CONSOLE_PREFIX);

		return PLUGIN_HANDLED;
	}

	if (!get_bit(player, levelsLoaded)) {
		console_print(id, "%s Podaci o nivou igraca se jos nisu ucitali.", CONSOLE_PREFIX);

		return PLUGIN_HANDLED;
	}

	add_xp(player, addedXp);

	new adminName[32], playerName[32];

	get_user_name(id, adminName, charsmax(adminName));
	get_user_name(player, playerName, charsmax(playerName));

	console_print(id, "%s Dodato %i XP igracu %s (nivo %d, XP %d).", CONSOLE_PREFIX, addedXp, playerName, playerData[player][PLAYER_LEVEL], playerData[player][PLAYER_XP]);

	client_print_color(player, player, "%s Admin ti je dao +%d XP!", CHAT_PREFIX, addedXp);

	if (id) client_print_color(id, id, "%s Dao si +%d XP igracu %s (nivo %d, XP %d).", CHAT_PREFIX, addedXp, playerName, playerData[player][PLAYER_LEVEL], playerData[player][PLAYER_XP]);

	log_to_file("csgo-admin.log", "Admin %s gave %i XP to player %s.", adminName, addedXp, playerName);

	return PLUGIN_HANDLED;
}

public player_damage(victim)
{
	// Custom (Gl): botovi kao meta daju XP/damage napadacu (na LAN-u su glavni protivnici).
	if (!levelsEnabled || !is_user_connected(victim)) return PLUGIN_CONTINUE;

	new attacker = get_user_attacker(victim);

	if (!is_user_connected(attacker) || attacker == victim || is_user_bot(attacker) || !get_bit(attacker, levelsLoaded)) return PLUGIN_CONTINUE;

	// Custom (Gl): friendly damage (grenades, TK attempts) gives no progress.
	if (get_user_team(attacker) == get_user_team(victim)) return PLUGIN_CONTINUE;

	new damage = read_data(2);

	// Custom (Gl): assist accumulation in a simple per-player temp map
	// (attacker -> victim), cleared on death and on spawn.
	playerDamage[attacker][victim] += damage;

	// Custom (Gl): damage given XP — +1 XP per XP_PER_DAMAGE_POINT damage.
	playerDamageTotal[attacker] += damage;

	if (playerDamageTotal[attacker] >= XP_PER_DAMAGE_POINT) {
		new xpGain = playerDamageTotal[attacker] / XP_PER_DAMAGE_POINT;

		playerDamageTotal[attacker] -= xpGain * XP_PER_DAMAGE_POINT;

		add_xp(attacker, xpGain);
	}

	return PLUGIN_CONTINUE;
}

public client_death(killer, victim, weapon, hitPlace, TK)
{
	if (!levelsEnabled || !is_user_connected(killer) || killer == victim) return;

	// Custom (Gl): botovi ne dobijaju XP, ali HUMAN killer dobija XP i za kill bota
	// (na LAN-u sa društvom botovi su glavne mete); TK se ne racuna.
	if (is_user_bot(killer) || TK || get_user_team(killer) == get_user_team(victim)) return;

	new assistant = 0, damage = 0;

	for (new i = 1; i <= MAX_PLAYERS; i++) {
		if (i != killer && i != victim && is_user_connected(i) && !is_user_bot(i) && get_user_team(i) == get_user_team(killer)
			&& get_bit(i, levelsLoaded) && playerDamage[i][victim] >= assistDamage && playerDamage[i][victim] > damage) {
			assistant = i;
			damage = playerDamage[i][victim];
		}

		// Custom (Gl): temp assist map cleared on death (both directions).
		playerDamage[i][victim] = 0;
		playerDamage[victim][i] = 0;
	}

	if (assistant) add_xp(assistant, xpAssist);

	if (!get_bit(killer, levelsLoaded)) return;

	add_xp(killer, xpKill);

	// Custom (Gl): headshot kill — +5 XP on top of the kill XP.
	if (hitPlace == HIT_HEAD) add_xp(killer, xpHeadshot);
}

public bomb_planted(planter)
{
	if (!levelsEnabled || !planter || !is_user_connected(planter) || is_user_bot(planter) || !get_bit(planter, levelsLoaded)) return;

	add_xp(planter, xpBombPlant);
}

public bomb_defused(defuser)
{
	if (!levelsEnabled || !defuser || !is_user_connected(defuser) || is_user_bot(defuser) || !get_bit(defuser, levelsLoaded)) return;

	add_xp(defuser, xpBombDefuse);
}

public round_start()
{
	for (new i = 1; i <= MAX_PLAYERS; i++) {
		if (is_user_connected(i) && !is_user_bot(i) && !is_user_hltv(i)) playerFragsOnRoundStart[i] = get_user_frags(i);
	}
}

public t_win_round()
	round_win(1);

public ct_win_round()
	round_win(2);

public round_win(team)
{
	if (!levelsEnabled) return;

	new mvp = 0, mvpFrags = 0;

	for (new i = 1; i <= MAX_PLAYERS; i++) {
		if (!is_user_connected(i) || is_user_bot(i) || is_user_hltv(i) || !get_bit(i, levelsLoaded)) continue;

		if (get_user_team(i) == team) add_xp(i, xpRoundWin);

		// Custom (Gl): MVP-ish — player with most frags scored THIS round
		// (frags are map-wide, so the round start value is subtracted).
		new roundFrags = get_user_frags(i) - playerFragsOnRoundStart[i];

		if (roundFrags > mvpFrags) {
			mvp = i;
			mvpFrags = roundFrags;
		}
	}

	if (mvp) add_xp(mvp, xpMvp);

	// Custom (Gl): flush pending XP to MySQL at the end of every round.
	for (new i = 1; i <= MAX_PLAYERS; i++) {
		if (get_bit(i, levelsLoaded) && get_bit(i, levelsDirty)) save_data(i);
	}
}

add_xp(id, amount)
{
	if (!levelsEnabled || amount <= 0 || id < 1 || id > MAX_PLAYERS || !get_bit(id, levelsLoaded)) return;

	// Custom (Gl): kapija za nagrade - nista se ne dodaje ako uslovi nisu ispunjeni
	if (!csgo_can_reward(id)) return;

	playerData[id][PLAYER_XP] += amount;

	while (playerData[id][PLAYER_LEVEL] < MAX_LEVEL && playerData[id][PLAYER_XP] >= get_level_xp(playerData[id][PLAYER_LEVEL] + 1)) {
		playerData[id][PLAYER_LEVEL]++;

		give_level_reward(id);
	}

	set_bit(id, levelsDirty);

	if (!task_exists(id + TASK_SAVE)) set_task(5.0, "save_delayed", id + TASK_SAVE);
}

public save_delayed(id)
{
	id -= TASK_SAVE;

	if (is_user_connected(id) && get_bit(id, levelsDirty)) save_data(id);
}

give_level_reward(id)
{
	new level = playerData[id][PLAYER_LEVEL];

	// Custom (Gl): svaki nivo daje pravu kutiju u csgo_cases inventaru
	// (fallback na stari token ako native nije dostupan).
	new given = csgo_give_case(id, 0, 1);

	if (!given) playerData[id][PLAYER_CASES] += 1;

	if (level % 2) {
		// neparni nivo: dodatno novac + XP bonus (direktno u XP, bez rekurzije)
		csgo_add_money(id, moneyLevelUpReward);
		playerData[id][PLAYER_XP] += xpLevelUpBonus;

		client_print_color(id, id, "%s Novi nivo %d! Nagrada: +1 kutija, +%.2f EUR i +%d XP.", CHAT_PREFIX, level, moneyLevelUpReward, xpLevelUpBonus);
	} else {
		client_print_color(id, id, "%s Novi nivo %d! Nagrada: +1 kutija.", CHAT_PREFIX, level);
	}

	client_print_color(id, id, "%s Dostigao si nivo %d / %d!", CHAT_PREFIX, level, MAX_LEVEL);

	emit_sound(id, CHAN_ITEM, "items/gunpickup2.wav", 1.0, 0.8, SND_SPAWNING, PITCH_NORM);
}

stock get_level_xp(level)
	return 25 * level * (level - 1);

stock build_progress_bar(bar[], length, filled)
{
	bar[0] = EOS;

	add(bar, length, "[");

	for (new i = 0; i < PROGRESS_SEGMENTS; i++) add(bar, length, i < filled ? "#" : "-");

	add(bar, length, "]");
}

clear_temp_state(id)
{
	for (new i = 1; i <= MAX_PLAYERS; i++) {
		playerDamage[id][i] = 0;
		playerDamage[i][id] = 0;
	}

	playerDamageTotal[id] = 0;
	playerFragsOnRoundStart[id] = 0;
}