// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_clans — Init Module
// Connect/death hooks and session bookkeeping.

public client_putinserver(id)
{
	// Custom (Gl): nova generacija sesije.
	playerSession[id]++;

	if (is_user_bot(id) || is_user_hltv(id)) return;

	playerData[id][CLAN] = 0;
	playerData[id][WAR_FRAGS] = 25;
	playerData[id][WAR_REWARD] = 100;

	get_user_authid(id, playerData[id][STEAM_ID], charsmax(playerData[][STEAM_ID]));
	get_user_name(id, playerData[id][NAME], charsmax(playerData[][NAME]));

	mysql_escape_string(playerData[id][NAME], playerData[id][SAFE_NAME], charsmax(playerData[][SAFE_NAME]));

	set_task(0.1, "load_clan_data", id);
}

public client_disconnected(id)
{
	remove_task(id);
	remove_task(id + TASK_INFO);

	rem_bit(id, loaded);
	rem_bit(id, info);

	playerData[id][CLAN] = 0;
}

public client_death(killer, victim, weaponId, hitPlace, teamKill)
{
	if (!playerData[killer][CLAN] || !is_user_connected(killer) || !is_user_connected(victim) || !is_user_alive(killer) || get_user_team(victim) == get_user_team(killer)) return PLUGIN_CONTINUE;

	set_clan_info(playerData[killer][CLAN], CLAN_KILLS, 1);

	if (playerData[victim][CLAN]) check_war(killer, victim);

	return PLUGIN_CONTINUE;
}
