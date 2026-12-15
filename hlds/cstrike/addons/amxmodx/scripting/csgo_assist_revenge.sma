// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <hamsandwich>
#include <cstrike>
#include <engine>
#include <fun>
#include <csgomod>

#define PLUGIN	"CS:GO Assist and Revenge"
#define AUTHOR	"O'Zone"

native csgo_add_kill(id);

new playerRevenge[MAX_PLAYERS + 1], playerDamage[MAX_PLAYERS + 1][MAX_PLAYERS + 1];

new assistEnabled, revengeEnabled, assistDamage, Float:assistReward, Float:revengeReward, ForwardResult, assistForward;

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	bind_pcvar_num(create_cvar("csgo_assist_enabled", "1"), assistEnabled);
	bind_pcvar_num(create_cvar("csgo_revenge_enabled", "1"), revengeEnabled);
	bind_pcvar_num(create_cvar("csgo_assist_min_damage", "60"), assistDamage);
	bind_pcvar_float(create_cvar("csgo_assist_reward", "0.15"), assistReward);
	bind_pcvar_float(create_cvar("csgo_revenge_reward", "0.15"), revengeReward);

	register_event("Damage", "player_damage", "be", "2!0", "3=0", "4!0");
	register_event("DeathMsg", "player_die", "ae");
	register_logevent("round_start", 2, "0=World triggered", "1=Round_Start");

	RegisterHam(Ham_Spawn, "player", "player_spawn", 1);

	assistForward = CreateMultiForward("csgo_user_assist", ET_IGNORE, FP_CELL, FP_CELL );
}

public client_putinserver(id)
{
	playerRevenge[id] = 0;

	for (new i = 1; i <= MAX_PLAYERS; i++) {
		playerDamage[id][i] = 0;
		playerDamage[i][id] = 0;   // Custom (Gl): i kolona — slot reuse, stara steta
	}
}

public round_start()
{
	// Custom (Gl): revenge obecanje ne sme da preživi rundu
	for (new i = 1; i <= MAX_PLAYERS; i++) playerRevenge[i] = 0;

	return PLUGIN_CONTINUE;
}

public player_spawn(id)
{
	if (!is_user_alive(id)) return HAM_IGNORED;

	for (new i = 1; i <= MAX_PLAYERS; i++) playerDamage[id][i] = 0;

	return HAM_IGNORED;
}

public player_damage(victim)
{
	if (!assistEnabled) return PLUGIN_CONTINUE;

	new attacker = get_user_attacker(victim);

	if (!is_user_connected(attacker) || is_user_bot(attacker) || is_user_bot(victim)) return PLUGIN_CONTINUE;

	playerDamage[attacker][victim] += read_data(2);

	return PLUGIN_CONTINUE;
}

public player_die()
{
	if (!assistEnabled) return PLUGIN_CONTINUE;

	static msgMoney;

	if (!msgMoney) msgMoney = get_user_msgid("Money");

	new victim = read_data(2), killer = read_data(1);

	playerRevenge[victim] = killer;

	// Custom (Gl): botovi nemaju naloge/novac — assист/revenge samo za prave igrače
	if (is_user_connected(killer) && killer != victim && get_user_team(victim) != get_user_team(killer)
		&& !is_user_bot(killer) && !is_user_bot(victim)) {
		if (playerRevenge[killer] == victim && revengeEnabled) {
			playerRevenge[killer] = 0;

			new money = min(cs_get_user_money(killer) + 300, 16000);

			cs_set_user_money(killer, money);

			if (is_user_alive(killer)) {
				message_begin(MSG_ONE_UNRELIABLE, msgMoney, _, killer);
				write_long(money);
				write_byte(1);
				message_end();
			}

			new victimName[32];

			get_user_name(victim, victimName, charsmax(victimName));

			client_print_color(killer, victim, "%s %L", CHAT_PREFIX, killer, "CSGO_REVENGE_CHAT", victimName);

			csgo_add_money(killer, revengeReward);
			// Custom (Gl): uklonjeni set_user_frags (lomi scoreboard),
			// no-op cs_set_user_deaths i csgo_add_kill (dvostruko brojanje u ranku).
		}

		new assistant = 0, damage = 0;

		for (new i = 1; i <= MAX_PLAYERS; i++) {
			if (i != killer && is_user_connected(i) && !is_user_bot(i) && get_user_team(i) == get_user_team(killer) && playerDamage[i][victim] >= assistDamage && playerDamage[i][victim] > damage) {
				assistant = i;
				damage = playerDamage[i][victim];
			}

			playerDamage[i][victim] = 0;
		}

		// Custom (Gl): off-by-one — sken bira >= a nagrada je tražila > (60 dmg = nema nagrade)
		if (assistant > 0 && damage >= assistDamage) {
			ExecuteForward(assistForward, ForwardResult, assistant, victim);

			new money = min(cs_get_user_money(assistant) + 300, 16000);

			cs_set_user_money(assistant, money);

			if (is_user_alive(assistant)) {
				message_begin(MSG_ONE_UNRELIABLE, msgMoney, _, assistant);
				write_long(money);
				write_byte(1);
				message_end();
			}

			new killerName[32], assistantName[32], victimName[32];

			get_user_name(killer, killerName, charsmax(killerName));
			get_user_name(assistant, assistantName, charsmax(assistantName));
			get_user_name(victim, victimName, charsmax(victimName));

			for (new i = 1; i <= MAX_PLAYERS; i++) {
				if (!is_user_connected(i) || is_user_hltv(i) || is_user_bot(i)) continue;

				set_hudmessage(255, 155, 0, 0.6, 0.2, 0, 0.0, 1.0, 0.3, 1.0, -1);
				show_hudmessage(i, "%L", i, "CSGO_ASSIST_HUD", assistantName, killerName, victimName);
			}

			client_print_color(assistant, victim, "%s %L", CHAT_PREFIX, assistant, "CSGO_ASSIST_CHAT", killerName, victimName);

			csgo_add_money(assistant, assistReward);
			// Custom (Gl): bez csgo_add_kill — pravi kill je vec brojan u rank sistemu.
		}
	}

	return PLUGIN_CONTINUE;
}
