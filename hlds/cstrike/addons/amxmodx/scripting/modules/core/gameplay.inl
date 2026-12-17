// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_core — Gameplay Module
// Death/round/weapon engine hooks and skin rendering.

public client_death(killer, victim, weaponId, hitPlace, teamKill)
{
	if (!is_user_connected(killer) || !is_user_connected(victim) || !is_user_alive(killer) || get_user_team(victim) == get_user_team(killer)) return PLUGIN_CONTINUE;

	// Custom (Gl): kapija za nagrade
	if (!csgo_can_reward(killer)) return PLUGIN_CONTINUE;

	playerData[killer][MONEY] += killReward * get_multiplier(killer, victim);

	if (hitPlace == HIT_HEAD) playerData[killer][MONEY] += killHSReward * get_multiplier(killer, victim);

	// Custom (Gl): StatTrak kill counter za equipovani skin
	// Proveri da li killer ima StatTrak skin za ovo oruzje
	if (playerData[killer][SKINS_LOADED]) {
		new weaponShort[32];
		get_weaponname(weaponId, weaponShort, charsmax(weaponShort));
		// Convert to short name (e.g., "weapon_ak47" -> "AK47")
		if (contain(weaponShort, "weapon_") == 0) {
			copy(weaponShort, charsmax(weaponShort), weaponShort[7]);
			strtoupper(weaponShort);
		}

		new activeSkinId = playerData[killer][ACTIVE][get_weapon_id(weaponShort)];
		if (activeSkinId > NONE) {
			static skin[skinsInfo];
			ArrayGetArray(skins, activeSkinId, skin);

			if (is_stattrak_key(killer, skin[SKIN_WEAPON_SHORT], skin[SKIN_NAME])) {
				// Increment StatTrak kill count in database
				new queryData[256], skinSafeName[64];
				mysql_escape_string(skin[SKIN_NAME], skinSafeName, charsmax(skinSafeName));
				new weaponKey[32];
				copy(weaponKey, charsmax(weaponKey), skin[SKIN_WEAPON_SHORT]);

				switch (saveType) {
					case SAVE_NAME: formatex(queryData, charsmax(queryData), "UPDATE `csgo_stattrak_skins` SET kills = kills + 1 WHERE name = ^"%s^" AND weapon = '%s' AND skin = '%s';", playerData[killer][SAFE_NAME], weaponKey, skinSafeName);
					case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "UPDATE `csgo_stattrak_skins` SET kills = kills + 1 WHERE steamid = ^"%s^" AND weapon = '%s' AND skin = '%s';", playerData[killer][STEAM_ID], weaponKey, skinSafeName);
				}

				SQL_ThreadQuery(sql, "ignore_handle", queryData);

				// Update local cache for HUD
				stattrakKills[killer]++;
			}
		}
	}

	save_data(killer);

	return PLUGIN_CONTINUE;
}

public log_event_operation()
{
	if (!csgo_get_min_players()) return PLUGIN_CONTINUE;

	new userLog[80], userAction[64], userName[32];

	read_logargv(0, userLog, charsmax(userLog));
	read_logargv(2, userAction, charsmax(userAction));
	parse_loguser(userLog, userName, charsmax(userName));

	new id = get_user_index(userName);

	if (!is_user_connected(id)) return PLUGIN_CONTINUE;

	if (equal(userAction, "Planted_The_Bomb")) {
		// Custom (Gl): kapija za nagrade
		if (!csgo_can_reward(id)) return PLUGIN_CONTINUE;

		new Float:money = bombReward * get_multiplier(id);

		playerData[id][MONEY] += money;

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_BOMB_PLANTED", money);

		save_data(id);
	}

	if (equal(userAction, "Defused_The_Bomb")) {
		// Custom (Gl): kapija za nagrade
		if (!csgo_can_reward(id)) return PLUGIN_CONTINUE;

		new Float:money = defuseReward * get_multiplier(id);

		playerData[id][MONEY] += money;

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_BOMB_DEFUSED", money);

		save_data(id);
	}

	return PLUGIN_CONTINUE;
}

public t_win_round()
	round_winner(1);

public ct_win_round()
	round_winner(2);

public round_winner(team)
{
	if (!csgo_get_min_players()) return;

	for (new id = 1; id <= MAX_PLAYERS; id++) {
		if (!is_user_connected(id) || is_user_hltv(id) || is_user_bot(id) || get_user_team(id) != team) continue;

		// Custom (Gl): kapija za nagrade
		if (!csgo_can_reward(id)) continue;

		new Float:money = winReward * get_multiplier(id);

		playerData[id][MONEY] += money;

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_ROUND_WIN", money);

		save_data(id);
	}
}

public hostages_rescued()
{
	if (!csgo_get_min_players()) return;

	new id = get_loguser_index();

	// Custom (Gl): get_loguser_index moze vratiti 0 (world slot) — nagrada
	// se tada gubila/index-out-of-bounds; botovi ne treba EUR.
	if (!id || !is_user_connected(id) || is_user_bot(id) || is_user_hltv(id)) return;

	// Custom (Gl): kapija za nagrade
	if (!csgo_can_reward(id)) return;

	new Float:money = hostageReward * get_multiplier(id);

	playerData[id][MONEY] += money;

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_HOSTAGES_RESCUED", money);

	save_data(id);
}

stock get_loguser_index()
{
	new userLog[96], userName[32];

	read_logargv(0, userLog, charsmax(userLog));
	parse_loguser(userLog, userName, charsmax(userName));

	return get_user_index(userName);
}

public message_intermission()
{
	end = true;

	for (new id = 1; id <= MAX_PLAYERS; id++) {
		if (!is_user_connected(id) || is_user_hltv(id) || is_user_bot(id)) continue;

		// Custom (Gl): kapija za nagrade — AFK/spec ne dobijaju novac
		if (!csgo_can_reward(id)) continue;

		new Float:money;

		playerData[id][MONEY] += (money = random_float(1.0, 3.0));

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_CORE_MAP_REWARD", money);

		save_data(id, 1);
	}

	return PLUGIN_CONTINUE;
}

#if defined DISABLE_SUBMODELS
public set_fov(id)
{
	if (playerData[id][SKIN] > NONE && (!playerData[id][TEMP][WEAPON_ENT] || is_valid_ent(playerData[id][TEMP][WEAPON_ENT])) && (playerData[id][TEMP][WEAPON] == CSW_AWP || playerData[id][TEMP][WEAPON] == CSW_SCOUT)) {
		switch (read_data(1)) {
			case 10..55: {
				if (playerData[id][TEMP][WEAPON] == CSW_AWP) {
					set_pev(id, pev_viewmodel2, "models/v_awp.mdl");
				} else {
					set_pev(id, pev_viewmodel2, "models/v_scout.mdl");
				}
			} case 90: {
				if (is_valid_ent(playerData[id][TEMP][WEAPON_ENT])) {
					change_skin(id, playerData[id][TEMP][WEAPON], playerData[id][TEMP][WEAPON_ENT]);
				} else {
					change_skin(id, playerData[id][TEMP][WEAPON]);
				}
			}
		}
	}
}
#endif

public show_countdown(id)
{
	id -= TASK_FORCE;

	new Float:currentTime = (playerData[id][TEMP][COUNTDOWN] + 5.0) - get_gametime();

	if (currentTime <= 0.0) {
		client_print(id, print_center, "");

		remove_task(id + TASK_FORCE);

		reset_skin(id);

		return;
	}

	client_print(id, print_center, "%L", id, "CSGO_CORE_SKIN_COUNTDOWN", currentTime);
}

public reset_skin(id)
{
	rem_bit(id, force);

	if (!is_user_alive(id)) return;

	static weaponName[32];

	get_weaponname(playerData[id][TEMP][WEAPON], weaponName, charsmax(weaponName));

	ExecuteHamB(Ham_Item_Deploy, find_ent_by_owner(NONE, weaponName, id));
}

public client_command(id)
{
	static weapons[32], weaponsNum;

	playerData[id][TEMP][WEAPONS] = get_user_weapons(id, weapons, weaponsNum);
}

public event_money(id)
{
	if (!is_user_connected(id)) return;

	new oldWeapons = playerData[id][TEMP][WEAPONS];

	client_command(id);

	new newWeapon = playerData[id][TEMP][WEAPONS] & ~oldWeapons;

	if (newWeapon) {
		new x = NONE;
		do ++x; while ((newWeapon /= 2) >= 1);

		ExecuteHamB(Ham_GiveAmmo, id, maxBPAmmo[x], ammoType[x], maxBPAmmo[x]);
	}
}

public weapon_deploy_post(ent)
{
	if (pev_valid(ent) != VALID_PDATA) return HAM_IGNORED;

	new id = get_pdata_cbase(ent, OFFSET_PLAYER, OFFSET_ITEM_LINUX);

	if (!pev_valid(id) || !is_user_alive(id)) return HAM_IGNORED;

	new weapon = weapon_entity(ent);

	playerData[id][TEMP][WEAPON] = weapon;
	playerData[id][SKIN] = NONE;
	playerData[id][SUBMODEL] = 0;

	if (playerData[id][SKINS_BLOCKED]) return HAM_IGNORED;

	if (weapon == CSW_P228 && csgo_get_user_zeus(id)) return HAM_IGNORED;

	#if !defined DISABLE_SUBMODELS
	if (weapon != CSW_HEGRENADE && weapon != CSW_SMOKEGRENADE && weapon != CSW_FLASHBANG && weapon != CSW_C4) {
		set_pev(id, pev_viewmodel2, "");
	}
	#endif

	change_skin(id, playerData[id][TEMP][WEAPON], ent);

	return HAM_IGNORED;
}

#if !defined DISABLE_SUBMODELS
public weapon_send_weapon_anim_post(ent, animation, skipLocal)
{
	if (pev_valid(ent) != VALID_PDATA) return HAM_IGNORED;

	new id = get_pdata_cbase(ent, OFFSET_PLAYER, OFFSET_ITEM_LINUX);

	if (!pev_valid(id) || !is_user_alive(id) || playerData[id][SKINS_BLOCKED]) return HAM_IGNORED;

	new weapon = weapon_entity(ent);

	switch (weapon) {
		case CSW_C4, CSW_HEGRENADE, CSW_FLASHBANG, CSW_SMOKEGRENADE: return HAM_IGNORED;
		default: send_weapon_animation(id, get_bit(id, force) ? playerData[id][TEMP][BUY_SUBMODEL] : playerData[id][SUBMODEL], animation);
	}

	return HAM_IGNORED;
}

public weapon_primary_attack(ent)
{
	if (pev_valid(ent) != VALID_PDATA) return HAM_IGNORED;

	new id = get_pdata_cbase(ent, OFFSET_PLAYER, OFFSET_ITEM_LINUX);

	if (!pev_valid(id) || !is_user_alive(id) || playerData[id][SKINS_BLOCKED]) return HAM_IGNORED;

	new weapon = weapon_entity(ent);

	switch (weapon) {
		case CSW_C4, CSW_HEGRENADE, CSW_FLASHBANG, CSW_SMOKEGRENADE: return HAM_IGNORED;
		default: {
			if (weapon == CSW_P228 && csgo_get_user_zeus(id)) return HAM_IGNORED;

			emulate_primary_attack(ent);
		}
	}

	return HAM_IGNORED;
}

public trace_attack_post(ent, attacker, Float:damage, Float:direction[3], ptr, damageType)
{
	if (pev_valid(attacker) != VALID_PDATA || playerData[attacker][SKINS_BLOCKED]) return HAM_IGNORED;

	new weapon = get_pdata_cbase(attacker, OFFSET_ACTIVE_ITEM, OFFSET_PLAYER_LINUX);

	if (!weapon || weapon_entity(weapon) == CSW_KNIFE) return HAM_IGNORED;

	static Float:vectorEnd[3];

	get_tr2(ptr, TR_vecEndPos, vectorEnd);

	engfunc(EngFunc_MessageBegin, MSG_PAS, SVC_TEMPENTITY, vectorEnd, 0);
	write_byte(TE_GUNSHOTDECAL);
	engfunc(EngFunc_WriteCoord, vectorEnd[0]);
	engfunc(EngFunc_WriteCoord, vectorEnd[1]);
	engfunc(EngFunc_WriteCoord, vectorEnd[2]);
	write_short(ent);
	write_byte(random_num(41, 45));
	message_end();

	return HAM_IGNORED;
}
#endif

public m4a1_secondary_attack(ent)
{
	if (pev_valid(ent) != VALID_PDATA) return HAM_IGNORED;

	new id = get_pdata_cbase(ent, OFFSET_PLAYER, OFFSET_ITEM_LINUX);

	if (!pev_valid(id) || !is_user_alive(id) || playerData[id][SKINS_BLOCKED]) return HAM_IGNORED;

	new skin = get_weapon_skin(id, weapon_entity(ent));

	if (skin > NONE) {
		static skinName[64];

		get_weapon_skin_name(id, ent, skinName, charsmax(skinName));

		if (is_skin_m4a4(skinName)) {
			cs_set_weapon_silen(ent, 0, 0);

			set_pdata_float(ent, OFFSET_SECONDARY_ATTACK, 9999.0, OFFSET_ITEM_LINUX);

			return HAM_SUPERCEDE;
		}
	}

	return HAM_IGNORED;
}

public player_spawn(id)
{
	if (!is_user_alive(id)) return;

	if (!task_exists(id + TASK_AIM)) set_task(0.1, "check_aim_weapon", id + TASK_AIM, .flags="b");

	new weapons[32], weaponsNum, weapon;

	get_user_weapons(id, weapons, weaponsNum);

	for (new i = 0; i < weaponsNum; i++) {
		weapon = weapons[i];

		ExecuteHamB(Ham_GiveAmmo, id, maxBPAmmo[weapon], ammoType[weapon], maxBPAmmo[weapon]);
	}
}

public add_player_item(id, ent)
{
	if (pev_valid(ent) != VALID_PDATA || !is_user_connected(id) || is_user_bot(id) || is_user_hltv(id)) return HAM_IGNORED;

	new owner = entity_get_int(ent, FIELD_PLAYER), currentSkin = entity_get_int(ent, FIELD_SKIN);

	if (!is_user_connected(owner) || (currentSkin > NONE && !skin_matches_weapon(currentSkin, weapon_entity(ent)))) {
		new weapon = weapon_entity(ent), skin = get_weapon_skin(id, weapon);

		entity_set_int(ent, FIELD_PLAYER, id);
		entity_set_int(ent, FIELD_SKIN, skin);

		if (skin > NONE) {
			new skinName[64];

			get_weapon_skin_name(id, ent, skinName, charsmax(skinName));

			if (is_skin_m4a4(skinName)) {
				cs_set_weapon_silen(ent, 0, 0);

				set_pdata_float(ent, OFFSET_SECONDARY_ATTACK, 9999.0, OFFSET_ITEM_LINUX);

				return HAM_IGNORED;
			}
		}

		if (silencerAttached && (weapon == CSW_USP || weapon == CSW_M4A1)) {
			cs_set_weapon_silen(ent, 1, 0);
		}
	}

	return HAM_IGNORED;
}

public set_model(ent, model[])
{
	if (!pev_valid(ent)) return HAM_IGNORED;

	new id = entity_get_edict(ent, EV_ENT_owner);

	if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id) || !fm_get_weaponbox_type(ent)) return HAM_IGNORED;

	new owner = entity_get_int(ent, FIELD_PLAYER);

	if (!is_user_connected(owner)) {
		entity_set_int(ent, FIELD_PLAYER, id);
		entity_set_int(ent, FIELD_SKIN, get_weapon_skin(id, fm_get_weaponbox_type(ent)));
	}

	return HAM_IGNORED;
}

#if !defined DISABLE_SUBMODELS
public update_client_data_post(id, sendWeapons, handleCD)
{
	if (!pev_valid(id) || playerData[id][SKINS_BLOCKED]) return FMRES_IGNORED;

	enum { SPEC_MODE, SPEC_TARGET, SPEC_END };

	static specInfo[MAX_PLAYERS + 1][SPEC_END], Float:gameTime, Float:lastEventCheck, specMode;

	new target = (specMode = pev(id, pev_iuser1)) ? pev(id, pev_iuser2) : id;

	if (pev_valid(target) != VALID_PDATA || !is_user_alive(target)) return FMRES_IGNORED;

	new ent = get_pdata_cbase(target, OFFSET_ACTIVE_ITEM, OFFSET_PLAYER_LINUX);

	if (!ent || pev_valid(ent) != VALID_PDATA) return FMRES_IGNORED;

	new weapon = weapon_entity(ent);

	// Custom (Gl): weapon_entity() vec cita OFFSET_ID (isto sto je stari `owner`);
	// !weapon pokriva prazan slot, pa se izbegava dupli get_pdata_int po klijentu
	// po snapshot-u (UpdateClientData je vruc forward).
	if (!weapon || weapon == CSW_HEGRENADE || weapon == CSW_SMOKEGRENADE || weapon == CSW_FLASHBANG || weapon == CSW_C4) return FMRES_IGNORED;

	gameTime = get_gametime();
	lastEventCheck = get_pdata_float(ent, OFFSET_LAST_EVENT_CHECK, OFFSET_ITEM_LINUX);

	if (specMode) {
		if (specInfo[id][SPEC_MODE] != specMode) {
			specInfo[id][SPEC_MODE] = specMode;
			specInfo[id][SPEC_TARGET] = 0;
		}

		if (specMode == OBSERVER && specInfo[id][SPEC_TARGET] != target) {
			specInfo[id][SPEC_TARGET] = target;

			new data[3];
			data[0] = id;
			data[1] = get_bit(target, force) ? playerData[target][TEMP][BUY_SUBMODEL] : playerData[target][SUBMODEL];

			if (get_pdata_int(ent, OFFSET_SILENCER, OFFSET_ITEM_LINUX) & WPNSTATE_USP_SILENCED || get_pdata_int(ent, OFFSET_SILENCER, OFFSET_ITEM_LINUX) & WPNSTATE_M4A1_SILENCED) {
				data[2] = ANIMATION_IDLE;
			} else {
				switch (weapon) {
					case CSW_USP: data[2] = ANIMATION_IDLE_UNSIL_USP;
					case CSW_M4A1: data[2] = ANIMATION_IDLE_UNSIL_M4A1;
					default: data[2] = ANIMATION_IDLE;
				}
			}

			if (task_exists(id + TASK_SPEC)) remove_task(id + TASK_SPEC);

			set_task(0.1, "observer_animation", id + TASK_SPEC, data, sizeof(data));
		}
	}

	if (!lastEventCheck) {
		set_cd(handleCD, CD_flNextAttack, gameTime + 0.001);

		switch (weapon) {
			case CSW_USP, CSW_M4A1: set_cd(handleCD, CD_WeaponAnim, ANIMATION_IDLE);
			default: set_cd(handleCD, CD_WeaponAnim, get_weapon_draw_animation(ent));
		}

		return FMRES_HANDLED;
	}

	if (lastEventCheck <= gameTime) {
		if (get_bit(target, force)) {
			send_weapon_animation(target, playerData[target][TEMP][BUY_SUBMODEL], get_weapon_draw_animation(ent, playerData[target][TEMP][BUY_WEAPON]));
		} else {
			send_weapon_animation(target, playerData[target][SUBMODEL], get_weapon_draw_animation(ent));
		}

		set_pdata_float(ent, OFFSET_LAST_EVENT_CHECK, 0.0, OFFSET_ITEM_LINUX);
	}

	return FMRES_IGNORED;
}

public observer_animation(data[])
{
	if (!is_user_connected(data[0])) return;

	send_weapon_animation(data[0], data[1], data[2]);
}

public client_playback_event(flags, id, event, Float:delay, Float:origin[3], Float:angle[3], Float:param1, Float:param2, param3, param4, param5, param6)
{
	if (!is_user_connected(id) || playerData[id][SKINS_BLOCKED]) return FMRES_IGNORED;

	static i, count, spectator, spectators[MAX_PLAYERS];

	get_players(spectators, count, "bch");

	for (i = 0; i < count; i++) {
		spectator = spectators[i];

		if (!is_user_connected(spectator) || pev(spectator, pev_iuser1) != OBSERVER || pev(spectator, pev_iuser2) != id) continue;

		return FMRES_SUPERCEDE;
	}

	return FMRES_IGNORED;
}

public client_user_info_changed(id)
{
	if (playerData[id][SKINS_BLOCKED]) return FMRES_IGNORED;

	static userInfo[6] = "cl_lw", clientValue[2], serverValue[2] = "1";

	if (get_user_info(id, userInfo, clientValue, charsmax(clientValue))) {
		set_user_info(id, userInfo, serverValue);

		return FMRES_SUPERCEDE;
	}

	return FMRES_IGNORED;
}
#endif

public check_aim_weapon(id)
{
	id -= TASK_AIM;

	if (!pev_valid(id) || !is_user_alive(id)) return FMRES_IGNORED;

	new ent = fm_get_user_aiming_ent(id, "weaponbox");

	if (!pev_valid(ent) || task_exists(ent)) {
		if (canPickup[id]) ClearSyncHud(id, weaponHud);

		canPickup[id] = false;

		return FMRES_IGNORED;
	}

	static Float:origin[2][3];

	pev(id, pev_origin, origin[0]);
	pev(ent, pev_origin, origin[1]);

	if (get_distance_f(origin[0], origin[1]) >= 120.0) {
		if (canPickup[id]) ClearSyncHud(id, weaponHud);

		canPickup[id] = false;

		return FMRES_IGNORED;
	}

	new skinName[64], weapon = fm_get_weaponbox_type(ent);

	if ((weapon == CSW_C4 && get_user_team(id) != 1) || !weapon) return FMRES_IGNORED;

	canPickup[id] = true;

	get_weapon_skin_name(id, ent, skinName, charsmax(skinName), weapon);

	set_hudmessage(0, 120, 250, -1.0, 0.7, 0, 1.0, 1.0, 0.1, 0.1, 3);

	ShowSyncHudMsg(id, weaponHud, "%L", id, "CSGO_CORE_PICKUP", skinName);

	if (get_user_button(id) & IN_USE) {
		static weaponName[32], data[2];

		data[0] = id;
		data[1] = ent;

		for (new i = 1; i <= CSW_P90; i++) {
			if (weaponSlots[i] == weaponSlots[weapon] && user_has_weapon(id, i)) {
				get_weaponname(i, weaponName, charsmax(weaponName));

				engclient_cmd(id, "drop", weaponName);

				break;
			}
		}

		set_task(0.1, "give_weapons", ent, data, sizeof(data));

		ClearSyncHud(id, weaponHud);
	}

	return FMRES_IGNORED;
}

public give_weapons(data[2])
{
	if (!is_user_alive(data[0])) return;

	if (pev_valid(data[1])) {
		ExecuteHamB(Ham_Touch, data[0], data[1]);
		ExecuteHamB(Ham_Touch, data[1], data[0]);

		emit_sound(data[0], CHAN_ITEM, "items/gunpickup2.wav", 1.0, 0.8, SND_SPAWNING, PITCH_NORM);
	}
}

stock change_skin(id, weapon, ent = 0)
{
	remove_task(id + TASK_DEPLOY);

	playerData[id][SKIN] = NONE;
	playerData[id][SUBMODEL] = 0;
	playerData[id][TEMP][WEAPON_ENT] = 0;

	if (!is_user_alive(id) || !weapon || weapon == CSW_HEGRENADE || weapon == CSW_SMOKEGRENADE || weapon == CSW_FLASHBANG || weapon == CSW_C4) return;

	#if !defined DISABLE_SUBMODELS
	set_pev(id, pev_viewmodel2, "");
	#endif

	static skin[skinsInfo];

	if (is_valid_ent(ent) && weapon != CSW_KNIFE && weapon != CSW_HEGRENADE && weapon != CSW_SMOKEGRENADE && weapon != CSW_FLASHBANG && weapon != CSW_C4) {
		new weaponOwner = entity_get_int(ent, FIELD_PLAYER), weaponSkin = entity_get_int(ent, FIELD_SKIN);

		if (weaponSkin > NONE && !skin_matches_weapon(weaponSkin, weapon)) {
			entity_set_int(ent, FIELD_PLAYER, 0);
			entity_set_int(ent, FIELD_SKIN, NONE);

			weaponOwner = 0;
			weaponSkin = NONE;
		}

		if (is_user_connected(weaponOwner) && !is_user_hltv(weaponOwner) && !is_user_bot(weaponOwner)) {
			playerData[id][TEMP][WEAPON_ENT] = ent;

			if (weaponSkin > NONE) {
				static weaponName[32];

				ArrayGetArray(skins, weaponSkin, skin);

				get_weaponname(weapon, weaponName, charsmax(weaponName));

				playerData[id][SKIN] = weaponSkin;
				playerData[id][SUBMODEL] = skin[SKIN_SUBMODEL];
			}

			#if !defined DISABLE_SUBMODELS
			if (task_exists(id + TASK_DEPLOY)) remove_task(id + TASK_DEPLOY);

			set_task(0.1, "deploy_weapon_switch", id + TASK_DEPLOY);
			#else
			deploy_weapon_switch(id);
			#endif

			return;
		} else if (weaponOwner > 0) {
			entity_set_int(ent, FIELD_PLAYER, 0);
			entity_set_int(ent, FIELD_SKIN, NONE);
		}
	}

	if (playerData[id][ACTIVE][weapon] > NONE) {
		ArrayGetArray(skins, playerData[id][ACTIVE][weapon], skin);

		playerData[id][SKIN] = playerData[id][ACTIVE][weapon];
		playerData[id][SUBMODEL] = skin[SKIN_SUBMODEL];
	}

	#if !defined DISABLE_SUBMODELS
	if (task_exists(id + TASK_DEPLOY)) remove_task(id + TASK_DEPLOY);

	set_task(0.1, "deploy_weapon_switch", id + TASK_DEPLOY);
	#else
	deploy_weapon_switch(id);
	#endif
}

public deploy_weapon_switch(id)
{
	#if !defined DISABLE_SUBMODELS
	id -= TASK_DEPLOY;
	#endif

	if (pev_valid(id) != VALID_PDATA || !is_user_alive(id)) return;

	static skin[skinsInfo], defaultSkin[128];

	new weapon = get_pdata_cbase(id, OFFSET_ACTIVE_ITEM, OFFSET_PLAYER_LINUX);

	if (!weapon || pev_valid(weapon) != VALID_PDATA) return;

	// Custom (Gl): CS 1.6 SendWeaponAnim salje body SA ORUZJA (weapon pev_body)
	// u SVC_WEAPONANIM, a ne body igraca. Zato mora i weapon entity da dobije
	// isti skin submodel, inace engine/client eventi vrate pogresan skin
	// (submodel 2) na inspect/fire animacijama.
	if (get_bit(id, force) && playerData[id][TEMP][BUY_SKIN] > NONE) {
		ArrayGetArray(skins, playerData[id][TEMP][BUY_SKIN], skin);

		set_pev(id, pev_viewmodel2, skin[SKIN_MODEL]);
		set_pev(id, pev_body, skin[SKIN_SUBMODEL]);
		set_pev(weapon, pev_body, skin[SKIN_SUBMODEL]);
	} else if (playerData[id][SKIN] > NONE) {
		ArrayGetArray(skins, playerData[id][SKIN], skin);

		set_pev(id, pev_viewmodel2, skin[SKIN_MODEL]);
		set_pev(id, pev_body, skin[SKIN_SUBMODEL]);
		set_pev(weapon, pev_body, skin[SKIN_SUBMODEL]);
	} else if (defaultSkins) {
		static weaponName[32];

		get_weaponname(playerData[id][TEMP][WEAPON], weaponName, charsmax(weaponName));

		#if !defined DISABLE_SUBMODELS
		formatex(defaultSkin, charsmax(defaultSkin), "models/%s/%s/v_%s_0.mdl", skinsPath, weaponName[7], weaponName[7]);
		#else
		formatex(defaultSkin, charsmax(defaultSkin), "models/%s/%s/v_%s.mdl", skinsPath, weaponName[7], weaponName[7]);
		#endif

		set_pev(id, pev_viewmodel2, defaultSkin);
		set_pev(id, pev_body, 0);
		set_pev(weapon, pev_body, 0);
	} else {
		static weaponName[32];

		get_weaponname(playerData[id][TEMP][WEAPON], weaponName, charsmax(weaponName));

		replace(weaponName, charsmax(weaponName), "mp5navy", "mp5");

		formatex(defaultSkin, charsmax(defaultSkin), "models/v_%s.mdl", weaponName[7]);

		set_pev(id, pev_viewmodel2, defaultSkin);
		set_pev(id, pev_body, 0);
		set_pev(weapon, pev_body, 0);
	}

	#if !defined DISABLE_SUBMODELS
	set_pdata_float(weapon, OFFSET_LAST_EVENT_CHECK, get_gametime() + 0.001, OFFSET_ITEM_LINUX);

	new submodel = get_bit(id, force) ? playerData[id][TEMP][BUY_SUBMODEL] : playerData[id][SUBMODEL];

	switch (weapon_entity(weapon)) {
		case CSW_USP, CSW_M4A1: send_weapon_animation(id, submodel, ANIMATION_IDLE);
		default: send_weapon_animation(id, submodel, get_weapon_draw_animation(weapon));
	}
	#endif
}

#if !defined DISABLE_SUBMODELS
stock send_weapon_animation(id, submodel, animation = ANIMATION_IDLE)
{
	static i, count, spectator, spectators[MAX_PLAYERS];

	if (!pev_valid(id) || !is_user_alive(id)) return;

	set_pev(id, pev_weaponanim, animation);

	message_begin(MSG_ONE, SVC_WEAPONANIM, _, id);
	write_byte(animation);
	write_byte(submodel);
	message_end();

	if (pev(id, pev_iuser1)) return;

	get_players(spectators, count, "bch");

	for (i = 0; i < count; i++) {
		spectator = spectators[i];

		if (!is_user_connected(spectator) || !pev_valid(spectator) || pev(spectator, pev_iuser1) != OBSERVER || pev(spectator, pev_iuser2) != id) continue;

		set_pev(spectator, pev_weaponanim, animation);

		message_begin(MSG_ONE_UNRELIABLE, SVC_WEAPONANIM, _, spectator);
		write_byte(animation);
		write_byte(submodel);
		message_end();
	}
}

stock get_weapon_draw_animation(entity, temp = NONE)
{
	static animation, weaponState;

	if (get_pdata_int(entity, OFFSET_SILENCER, OFFSET_ITEM_LINUX) & WPNSTATE_USP_SILENCED || get_pdata_int(entity, OFFSET_SILENCER, OFFSET_ITEM_LINUX) & WPNSTATE_M4A1_SILENCED) {
		weaponState = SILENCED;
	} else {
		weaponState = UNSILENCED;
	}

	new weapon = temp != NONE ? temp : weapon_entity(entity);

	switch (weapon) {
		case CSW_P228, CSW_XM1014, CSW_M3: animation = 6;
		case CSW_SCOUT, CSW_SG550, CSW_M249, CSW_G3SG1: animation = 4;
		case CSW_MAC10, CSW_AUG, CSW_UMP45, CSW_GALIL, CSW_FAMAS, CSW_MP5NAVY, CSW_TMP, CSW_SG552, CSW_AK47, CSW_P90: animation = 2;
		case CSW_ELITE: animation = 15;
		case CSW_FIVESEVEN, CSW_AWP, CSW_DEAGLE: animation = 5;
		case CSW_GLOCK18: animation = 8;
		case CSW_KNIFE, CSW_HEGRENADE, CSW_FLASHBANG, CSW_SMOKEGRENADE: animation = 3;
		case CSW_C4: animation = 1;
		case CSW_USP: {
			switch (weaponState) {
				case SILENCED: animation = 6;
				case UNSILENCED: animation = 14;
			}
		}
		case CSW_M4A1: {
			switch (weaponState) {
				case SILENCED: animation = 5;
				case UNSILENCED: animation = 12;
			}
		}
	}

	return animation;
}

stock emulate_primary_attack(ent)
{
	switch (weapon_entity(ent)) {
		case CSW_GLOCK18: weapon_shoot_info(ent, 5, "weapons/dryfire_pistol.wav", "weapons/glock18-2.wav", 0, WEAPONTYPE_GLOCK18);
		case CSW_AK47: weapon_shoot_info(ent, 3, "weapons/dryfire_rifle.wav", "weapons/ak47-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_AUG: weapon_shoot_info(ent, 3, "weapons/dryfire_rifle.wav", "weapons/aug-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_AWP: weapon_shoot_info(ent, 2, "weapons/dryfire_rifle.wav", "weapons/awp1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_DEAGLE: weapon_shoot_info(ent, 2, "weapons/dryfire_pistol.wav", "weapons/deagle-2.wav", 0, WEAPONTYPE_OTHER);
		case CSW_ELITE: weapon_shoot_info(ent, 12, "weapons/dryfire_pistol.wav", "weapons/elite_fire.wav", 0, WEAPONTYPE_ELITE);
		case CSW_FAMAS: weapon_shoot_info(ent, 3, "weapons/dryfire_rifle.wav", "weapons/famas-1.wav", 1, WEAPONTYPE_FAMAS);
		case CSW_FIVESEVEN: weapon_shoot_info(ent, 1, "weapons/dryfire_pistol.wav", "weapons/fiveseven-1.wav", 0, WEAPONTYPE_OTHER);
		case CSW_G3SG1: weapon_shoot_info(ent, 1, "weapons/dryfire_rifle.wav", "weapons/g3sg1-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_GALIL: weapon_shoot_info(ent, 5, "weapons/dryfire_rifle.wav", "weapons/galil-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_M3: weapon_shoot_info(ent, 2, "weapons/dryfire_rifle.wav", "weapons/m3-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_XM1014: weapon_shoot_info(ent, 2, "weapons/dryfire_rifle.wav", "weapons/xm1014-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_M4A1: weapon_shoot_info(ent, 10, "weapons/dryfire_rifle.wav", "weapons/m4a1_unsil-1.wav", 1, WEAPONTYPE_M4A1);
		case CSW_M249: weapon_shoot_info(ent, 2, "weapons/dryfire_rifle.wav", "weapons/m249-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_MAC10: weapon_shoot_info(ent, 3, "weapons/dryfire_rifle.wav", "weapons/mac10-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_MP5NAVY: weapon_shoot_info(ent, 3, "weapons/dryfire_rifle.wav", "weapons/mp5-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_P90: weapon_shoot_info(ent, 3, "weapons/dryfire_rifle.wav", "weapons/p90-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_P228: weapon_shoot_info(ent, 2, "weapons/dryfire_pistol.wav", "weapons/p228-1.wav", 0, WEAPONTYPE_OTHER);
		case CSW_SCOUT: weapon_shoot_info(ent, 1, "weapons/dryfire_rifle.wav", "weapons/scout_fire-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_SG550: weapon_shoot_info(ent, 1, "weapons/dryfire_rifle.wav", "weapons/sg550-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_SG552: weapon_shoot_info(ent, 4, "weapons/dryfire_rifle.wav", "weapons/sg552-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_TMP: weapon_shoot_info(ent, 5, "weapons/dryfire_rifle.wav", "weapons/tmp-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_UMP45: weapon_shoot_info(ent, 4, "weapons/dryfire_rifle.wav", "weapons/ump45-1.wav", 1, WEAPONTYPE_OTHER);
		case CSW_USP: weapon_shoot_info(ent, 11, "weapons/dryfire_pistol.wav", "weapons/usp_unsil-1.wav", 0, WEAPONTYPE_USP);
	}

	return HAM_IGNORED;
}

stock weapon_shoot_info(ent, animation, const soundEmpty[], const soundFire[], autoShoot, weaponType)
{
	new id, clip;

	if (pev_valid(ent) != VALID_PDATA) return HAM_IGNORED;

	id = get_pdata_cbase(ent, OFFSET_PLAYER, OFFSET_ITEM_LINUX);
	clip = get_pdata_int(ent, OFFSET_CLIP, OFFSET_ITEM_LINUX);

	if (!clip) {
		emit_sound(id, CHAN_AUTO, soundEmpty, 0.8, ATTN_NORM, 0, PITCH_NORM);

		set_pdata_float(ent, OFFSET_PRIMARY_ATTACK, 0.2, OFFSET_ITEM_LINUX);

		return HAM_SUPERCEDE;
	}

	if (get_pdata_int(ent, OFFSET_SHOTS_FIRED, OFFSET_ITEM_LINUX) && !autoShoot) return HAM_SUPERCEDE;

	switch (weaponType) {
		case WEAPONTYPE_ELITE: {
			if (get_pdata_int(ent, OFFSET_SILENCER, OFFSET_ITEM_LINUX) & WPNSTATE_ELITE_LEFT) {
				play_weapon_state(id, "weapons/elite_fire.wav", 6);
			}
		} case WEAPONTYPE_GLOCK18: {
			if (get_pdata_int(ent, OFFSET_SILENCER, OFFSET_ITEM_LINUX) & WPNSTATE_GLOCK18_BURST_MODE) {
				play_weapon_state(id, "weapons/glock18-1.wav", 4);
			}
		} case WEAPONTYPE_FAMAS: {
			if (get_pdata_int(ent, OFFSET_SILENCER, OFFSET_ITEM_LINUX) & WPNSTATE_FAMAS_BURST_MODE) {
				play_weapon_state(id, "weapons/famas-burst.wav", 4);
			}
		} case WEAPONTYPE_M4A1: {
			if (get_pdata_int(ent, OFFSET_SILENCER, OFFSET_ITEM_LINUX) & WPNSTATE_M4A1_SILENCED) {
				play_weapon_state(id, "weapons/m4a1-1.wav", 3);
			}
		} case WEAPONTYPE_USP: {
			if (get_pdata_int(ent, OFFSET_SILENCER, OFFSET_ITEM_LINUX) & WPNSTATE_USP_SILENCED) {
				play_weapon_state(id, "weapons/usp1.wav", 3);
			}
		}
	}

	if (!(get_pdata_int(ent, OFFSET_SILENCER, OFFSET_ITEM_LINUX))) {
		play_weapon_state(id, soundFire, animation);
	}

	eject_brass(id, ent);

	return HAM_IGNORED;
}

stock play_weapon_state(id, const soundFire[], animation)
{
	if (!is_user_alive(id)) return;

	emit_sound(id, CHAN_WEAPON, soundFire, VOL_NORM, ATTN_NORM, 0, PITCH_NORM);

	send_weapon_animation(id, get_bit(id, force) ? playerData[id][TEMP][BUY_SUBMODEL] : playerData[id][SUBMODEL], animation);
}

stock eject_brass(id, ent)
{
	static shellRifle, shotgunShell;

	if (!shellRifle || !shotgunShell) {
		shellRifle = engfunc(EngFunc_PrecacheModel, defaultShell);
		shotgunShell = engfunc(EngFunc_PrecacheModel, shotgunShell);
	}

	if (pev_valid(ent) != VALID_PDATA) return;

	switch (weapon_entity(ent)) {
		case CSW_M3, CSW_XM1014: set_pdata_int(ent, OFFSET_SHELL, shotgunShell, OFFSET_ITEM_LINUX);
		case CSW_ELITE: return;
		default: set_pdata_int(ent, OFFSET_SHELL, shellRifle, OFFSET_ITEM_LINUX);
	}

	if (task_exists(id + TASK_SHELL)) remove_task(id + TASK_SHELL);

	if (get_pdata_int(ent, OFFSET_SILENCER, OFFSET_ITEM_LINUX) & WPNSTATE_FAMAS_BURST_MODE || get_pdata_int(ent, OFFSET_SILENCER, OFFSET_ITEM_LINUX) & WPNSTATE_GLOCK18_BURST_MODE) {
		set_task(0.1, "eject_shell", id + TASK_SHELL);
	}

	eject_shell(id + TASK_SHELL);
}

public eject_shell(id)
{
	id -= TASK_SHELL;

	if (!is_user_alive(id) || pev_valid(id) != VALID_PDATA) return;

	set_pdata_float(id, OFFSET_EJECT, get_gametime(), OFFSET_PLAYER_LINUX);
}
#endif

stock bool:skin_matches_weapon(skinId, weapon)
{
	if (skinId <= NONE || skinId >= ArraySize(skins)) return false;

	static skin[skinsInfo];

	ArrayGetArray(skins, skinId, skin);

	return get_weapon_id(skin[SKIN_WEAPON_SHORT]) == weapon;
}

stock get_weapon_skin(id, weapon)
{
	if (!is_user_connected(id) || is_user_hltv(id) || is_user_bot(id) || weapon == CSW_HEGRENADE || weapon == CSW_SMOKEGRENADE || weapon == CSW_FLASHBANG || weapon == CSW_C4 || !weapon || weapon > CSW_P90) {
		return NONE;
	}

	if (playerData[id][ACTIVE][weapon] > NONE) {
		return playerData[id][ACTIVE][weapon];
	}

	return NONE;
}

