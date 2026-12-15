// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_ranks — Rating/ELO Module
// ELO formula, rank calculation, kill/death/bomb/hostage events

#define get_elo(%1,%2) (1.0 / (1.0 + floatpower(10.0, ((%1 - %2) / 400.0))))
#define set_elo(%1,%2,%3) (%1 + 30.0 * (%2 - %3))

stock check_rank(id, check = 0)
{
	playerData[id][RANK] = 0;

	if (playerData[id][KILLS] < unrankedKills) return;

	while (playerData[id][RANK] < MAX_RANKS && playerData[id][ELO_RANK] >= rankElo[playerData[id][RANK] + 1]) {
		playerData[id][RANK]++;
	}

	if (!check) save_data(id);
}

public client_death(killer, victim, weapon, hitPlace, TK)
{
	// Custom (Gl): bots NEVER farm ELO — bot kills don't count in rank system
	// (bot has no DB row so every kill would be free ELO). Team-kills also ignored.
	if (!is_user_connected(victim) || !is_user_connected(killer) || killer == victim) return;

	if (is_user_bot(victim) || is_user_bot(killer) || TK) return;

	playerData[victim][CURRENT_DEATHS]++;

	playerData[killer][CURRENT_KILLS]++;
	playerData[killer][KILLS]++;

	if (hitPlace == HIT_HEAD) playerData[killer][CURRENT_HS]++;

	if (csgo_can_reward(killer)) {
		playerData[killer][ELO_RANK] = _:set_elo(playerData[killer][ELO_RANK], 1.0, get_elo(playerData[victim][ELO_RANK], playerData[killer][ELO_RANK]));
		playerData[victim][ELO_RANK] = floatmax(1.0, set_elo(playerData[victim][ELO_RANK], 0.0, get_elo(playerData[killer][ELO_RANK], playerData[victim][ELO_RANK])));
	}

	check_rank(killer);
	check_rank(victim);

	client_print_color(victim, killer, "%L", victim, "CSGO_RANKS_KILLED", playerData[killer][NAME], get_user_health(killer));

	if (block) return;

	new tCount, ctCount, lastT, lastCT;

	for (new i = 1; i <= MAX_PLAYERS; i++) {
		if (!is_user_alive(i)) continue;

		switch (get_user_team(i)) {
			case 1: {
				tCount++;
				lastT = i;
			} case 2: {
				ctCount++;
				lastCT = i;
			}
		}
	}

	if (tCount == 1 && ctCount == 1) {
		new nameT[32], nameCT[32];

		get_user_name(lastT, nameT, charsmax(nameT));
		get_user_name(lastCT, nameCT, charsmax(nameCT));

		for (new i = 1; i <= MAX_PLAYERS; i++) {
			if (!is_user_connected(i) || is_user_hltv(i) || is_user_bot(i)) continue;

			set_dhudmessage(255, 128, 0, -1.0, 0.30, 0, 5.0, 5.0, 0.5, 0.15);
			show_dhudmessage(i, "%L", i, "CSGO_RANKS_VS_NAMES", nameT, nameCT);
		}
	} else if (tCount == 1 && ctCount > 1) {
		for (new i = 1; i <= MAX_PLAYERS; i++) {
			if (!is_user_connected(i) || is_user_hltv(i) || is_user_bot(i)) continue;

			set_dhudmessage(255, 128, 0, -1.0, 0.30, 0, 5.0, 5.0, 0.5, 0.15);
			show_dhudmessage(i, "%L", i, "CSGO_RANKS_VS_NUMBERS", tCount, ctCount);
		}
	} else if (tCount > 1 && ctCount == 1) {
		for (new i = 1; i <= MAX_PLAYERS; i++) {
			if (!is_user_connected(i) || is_user_hltv(i) || is_user_bot(i)) continue;

			set_dhudmessage(255, 128, 0, -1.0, 0.30, 0, 5.0, 5.0, 0.5, 0.15);
			show_dhudmessage(i, "%L", i, "CSGO_RANKS_VS_NUMBERS", ctCount, tCount);
		}
	}
}

// Custom (Gl): bomb handlers use CSX module forwards
// (bomb_explode(planter, defuser), bomb_defused(defuser) from csx.inc) —
// original signatures were correct, just missing guards.
public bomb_explode(planter, defuser)
{
	// Custom (Gl): same reward gate as kill/ELO (bot/HLTV, warmup,
	// knife round, DM, min players).
	if (!csgo_can_reward(planter)) return;

	playerData[planter][KILLS] += 3;
	playerData[planter][ELO_RANK] += 3.0;

	check_rank(planter);

	client_print_color(planter, print_chat, "%L", planter, "CSGO_RANKS_BOMB_EXPLODED");
}

public bomb_defused(defuser)
{
	// Custom (Gl): csgo_can_reward covers zero-row/HLTV/bot and min players.
	if (!csgo_can_reward(defuser)) return;

	playerData[defuser][KILLS] += 3;
	playerData[defuser][ELO_RANK] += 3.0;

	check_rank(defuser);

	client_print_color(defuser, print_chat, "%L", defuser, "CSGO_RANKS_BOMB_DEFUSED");
}

public hostages_rescued()
{
	new logUser[32], rescuer;

	read_logargv(0, logUser, charsmax(logUser));
	// get_loguser format in hostage rescued: "Name<userid><authid><team>" or similar, but read_logargv gives exact log event string
	// Let's use get_user_index or parse userid
	rescuer = get_user_index(logUser);

	if (!csgo_can_reward(rescuer)) return;

	playerData[rescuer][KILLS] += 3;
	playerData[rescuer][ELO_RANK] += 3.0;

	check_rank(rescuer);
}