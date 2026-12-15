// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_ranks — HUD Module
// HUD display, icons, spawn/aim HUD

public display_hud(id)
{
	id -= TASK_HUD;

	if (!pev_valid(id) || !is_user_connected(id) || is_user_bot(id) || !get_bit(id, hudLoaded) || !csgo_get_hud(id)) return PLUGIN_CONTINUE;

	static address[64], clan[64], operation[64], skin[64], statTrak[64], account[64], weaponStatTrak = -1, target;

	target = id;

	if (!is_user_alive(id)) {
		target = pev(id, pev_iuser2);

		set_hudmessage(255, 255, 255, 0.7, 0.25, 0, 0.0, 0.3, 0.0, 0.0, 3);
	} else {
		set_hudmessage(playerData[id][PLAYER_HUD_RED], playerData[id][PLAYER_HUD_GREEN], playerData[id][PLAYER_HUD_BLUE], float(playerData[id][PLAYER_HUD_POSX]) / 100.0, float(playerData[id][PLAYER_HUD_POSY]) / 100.0, 0, 0.0, 0.3, 0.0, 0.0, 3);
	}

	if (!target || !get_bit(target, loaded)) return PLUGIN_CONTINUE;

	static seconds, minutes, hours;

	seconds = (playerData[target][TIME] + get_user_time(target));
	minutes = 0;
	hours = 0;

	while (seconds >= 60) {
		seconds -= 60;
		minutes++;
	}

	while (minutes >= 60) {
		minutes -= 60;
		hours++;
	}

	csgo_get_user_clan_name(target, clan, charsmax(clan));
	csgo_get_user_operation_text(target, operation, charsmax(operation));
	csgo_get_current_skin_name(target, skin, charsmax(skin));

	format(skin, charsmax(skin), "%L", id, "CSGO_RANKS_HUD_SKIN", skin);

	if (hudAccount) {
		if (csgo_get_user_svip(target)) {
			formatex(account, charsmax(account), "%L", id, "CSGO_RANKS_HUD_SUPERVIP");
		} else if (csgo_get_user_vip(target)) {
			formatex(account, charsmax(account), "%L", id, "CSGO_RANKS_HUD_VIP");
		} else {
			formatex(account, charsmax(account), "%L", id, "CSGO_RANKS_HUD_DEFAULT");
		}
	} else {
		account = "";
	}

	if (hudClan) {
		format(clan, charsmax(clan), "%L", id, "CSGO_RANKS_HUD_CLAN", clan);
	} else {
		clan = "";
	}

	if (hudOperation) {
		format(operation, charsmax(operation), "%L", id, "CSGO_RANKS_HUD_OPERATION", operation);
	} else {
		operation = "";
	}

	if (strlen(hudSite)) {
		formatex(address, charsmax(address), "%L", id, "CSGO_RANKS_HUD_SITE", hudSite);
	} else {
		address = "";
	}

	// Custom (Gl): StatTrak shows ONLY if equipped skin is StatTrak variant
	// (10% rare drop chance) — not on every skin.
	weaponStatTrak = csgo_get_equipped_stattrak(target);

	if (weaponStatTrak > -1 && csgo_is_skin_stattrak(target)) {
		format(statTrak, charsmax(statTrak), "%L", id, "CSGO_RANKS_HUD_STATTRAK", weaponStatTrak);
	} else {
		statTrak = "";
	}

	if (!playerData[target][RANK]) {
		ShowSyncHudMsg(id, hud, "%L", id, "CSGO_RANKS_HUD_NO_RANK", address, account, clan, rankName[playerData[target][RANK]], playerData[target][KILLS], unrankedKills, skin, statTrak, csgo_get_money(target), operation, hours, minutes, seconds);
	} else if (playerData[target][RANK] < MAX_RANKS) {
		ShowSyncHudMsg(id, hud, "%L", id, "CSGO_RANKS_HUD_RANK", address, account, clan, rankName[playerData[target][RANK]], playerData[target][ELO_RANK], rankElo[playerData[target][RANK] + 1], skin, statTrak, csgo_get_money(target), operation, hours, minutes, seconds);
	} else {
		ShowSyncHudMsg(id, hud, "%L", id, "CSGO_RANKS_HUD_MAX_RANK", address, account, clan, rankName[playerData[target][RANK]], playerData[target][ELO_RANK], skin, statTrak, csgo_get_money(target), operation, hours, minutes, seconds);
	}

	return PLUGIN_CONTINUE;
}

public player_spawn(id)
{
	// Custom (Gl): bots hold useless HUD task (without this every bot
	// has 0.5s task that immediately bails)
	if (!is_user_alive(id) || is_user_bot(id)) return;

	if (!task_exists(id + TASK_HUD)) set_task(hudRefresh < 0.1 ? 0.1 : (hudRefresh > 1.0 ? 1.0 : hudRefresh), "display_hud", id + TASK_HUD, .flags="b");

	if (!get_bit(id, visit)) set_task(3.0, "check_time", id + TASK_TIME);

	save_data(id);
}

public check_time(id)
{
	id -= TASK_TIME;

	if (get_bit(id, visit)) return;

	if (!get_bit(id, loaded)) {
		set_task(3.0, "check_time", id + TASK_TIME);

		return;
	}

	set_bit(id, visit);

	new time = get_systime(), visitYear, Year, visitMonth, Month, visitDay, Day, visitHour, visitMinutes, visitSeconds;

	unix_to_time(time, visitYear, visitMonth, visitDay, visitHour, visitMinutes, visitSeconds, UT_TIMEZONE_SERVER);

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_RANKS_VISIT_HOUR", visitHour, visitMinutes, visitSeconds, visitDay, visitMonth, visitYear);

	if (playerData[id][FIRST_VISIT] == playerData[id][LAST_VISIT]) client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_RANKS_VISIT_FIRST");
	else {
		unix_to_time(playerData[id][LAST_VISIT], Year, Month, Day, visitHour, visitMinutes, visitSeconds, UT_TIMEZONE_SERVER);

		if (visitYear == Year && visitMonth == Month && visitDay == Day) client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_RANKS_VISIT_TODAY", visitHour, visitMinutes, visitSeconds);
		else if (visitYear == Year && visitMonth == Month && (visitDay - 1) == Day) client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_RANKS_VISIT_YESTERDAY", visitHour, visitMinutes, visitSeconds);
		else client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_RANKS_VISIT_BEFORE", visitHour, visitMinutes, visitSeconds, Day, Month, Year);
	}
}

public hide_icon(id)
{
	if (get_xvar_num(defaultInfo)) return;

	ClearSyncHud(id, aimHUD);
}

public show_icon(id)
{
	new target = read_data(2);

	if (!pev_valid(id) || !pev_valid(target) || !is_user_alive(id) || !is_user_alive(target)) return;

	new color[2], Float:height, defaultHUD = get_xvar_num(defaultInfo), flags = read_flags(iconFlags), rank = playerData[target][RANK];

	if (get_user_team(target) == 1) color[0] = 255;
	else color[1] = 255;

	// Custom (Gl): rank from memory may be corrupted (legacy row) — clamp
	rank = (playerData[target][RANK] >= 0 && playerData[target][RANK] <= MAX_RANKS) ? playerData[target][RANK] : 0;

	if (flags & BELOW_HEAD) height = 0.6;
	else height = 0.35;

	if (get_user_team(id) == get_user_team(target)) {
		if (flags && !defaultHUD) {
			new weaponName[32], weapon = get_user_weapon(target);

			if (weapon) xmod_get_wpnname(weapon, weaponName, charsmax(weaponName));

			set_hudmessage(color[0], 50, color[1], -1.0, height, 1, 0.01, 3.0, 0.01, 0.01);

			if (flags & TEAM_RANK) {
				if (flags & STATS) ShowSyncHudMsg(id, aimHUD, "%s : %s^n%d HP | %d AP | %s", playerData[target][NAME], rankName[rank], get_user_health(target), get_user_armor(target), weaponName);
				else ShowSyncHudMsg(id, aimHUD, "%s : %s", playerData[target][NAME], rankName[rank]);
			} else {
				if (flags & STATS) ShowSyncHudMsg(id, aimHUD, "%s^n%d HP | %d AP | %s", playerData[target][NAME], get_user_health(target), get_user_armor(target), weaponName);
				else ShowSyncHudMsg(id, aimHUD, "%s", playerData[target][NAME]);
			}
		}

		// create_attachment(id, target, 45, sprites[rank], 15);
	} else if (flags && !defaultHUD) {
		set_hudmessage(color[0], 50, color[1], -1.0, height, 1, 0.01, 3.0, 0.01, 0.01);

		if (flags & ENEMY_RANK) ShowSyncHudMsg(id, aimHUD, "%s : %s", playerData[target][NAME], rankName[rank]);
		else ShowSyncHudMsg(id, aimHUD, "%s", playerData[target][NAME]);
	}
}