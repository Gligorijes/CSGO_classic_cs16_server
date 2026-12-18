#if defined _csgomod_included
  #endinput
#endif
#define _csgomod_included

#if !defined client_print_color || !defined MAX_NAME_LENGTH
    #error THIS VERSION IS NOT SUPPORTED! PLEASE USE AMXX 1.8.3+!
#endif

#define VERSION	"2.5.12"
#define CHAT_PREFIX "^4[CS:GO]^1"
#define CONSOLE_PREFIX "[CS:GO]"

// Currency display constant - all modules use this
#define CURRENCY_SYMBOL "EUR"

#define get_bit(%2,%1) (%1 & (1<<(%2&31)))
#define set_bit(%2,%1) (%1 |= (1<<(%2&31)))
#define rem_bit(%2,%1) (%1 &= ~(1 <<(%2&31)))

#define OFFSET_ITEM_LINUX  4
#define OFFSET_PLAYER_LINUX  5
#define OFFSET_LAST_EVENT_CHECK 38
#define OFFSET_PLAYER 41
#define OFFSET_NEXT 42
#define OFFSET_ID 43
#define OFFSET_EMPTY_SOUND 44
#define OFFSET_PRIMARY_ATTACK 46
#define OFFSET_SECONDARY_ATTACK 47
#define OFFSET_WEAPON_IDLE 48
#define OFFSET_CLIP 51
#define OFFSET_CLIENT_CLIP 52
#define OFFSET_SHELL 57
#define OFFSET_SHOTS_FIRED 64
#define OFFSET_SILENCER 74
#define OFFSET_EJECT 111
#define OFFSET_MENU 205
#define OFFSET_BUTTON_PRESSED 246
#define OFFSET_ITEM_SLOT 367
#define OFFSET_ACTIVE_ITEM 373
#define OFFSET_AMMO 376
#define OFFSET_C4 385

#define VALID_PDATA 2

#define SAVE_NAME 0
#define SAVE_STEAM_ID 1

#define weapon_entity(%0) (get_pdata_int(%0, OFFSET_ID, OFFSET_ITEM_LINUX))

/**
 * Checks if player is logged in his account.
 *
 * @note Account menu will be diplayed for player if not logged in.
 *
 * @param id        Player index
 *
 * @return          1 if player is logged in, 0 otherwise
 */
native csgo_check_account(id);

/**
 * Returns account balance (euro) for player.
 *
 * @param id        Player index
 *
 * @return          Account balance (Float)
 */
native Float:csgo_get_money(id);

/**
 * Adds value to player's account balance.
 *
 * @param id        Player index
 * @param money     Value to add (Float)
 *
 * @noreturn
 */
native csgo_add_money(id, Float:money);

/**
 * Sets player's account balance to given value.
 *
 * @param id        Player index
 * @param money     Value to set (Float)
 *
 * @noreturn
 */
native csgo_set_money(id, Float:money);

/**
 * Returns id of current player operation.
 *
 * @param id        Player index
 *
 * @return          Opration index or -1 if none
 */
native csgo_get_user_operation(id);

/**
 * Retrieves status text of current player operation.
 *
 * @note Format: "x/x (x.x%)" or command info if none.
 *
 * @param id        Player index
 * @param data      Buffer to copy text to
 * @param lenth     Maximum buffer size
 *
 * @noreturn
 */
native csgo_get_user_operation_text(id, data[], legth);

/**
 * Returns progress of current player operation.
 *
 * @param id        Player index
 *
 * @return          Progress or -1 if none
 */
native csgo_get_user_operation_progress(id);

/**
 * Returns total number of units required to complete current player operation.
 *
 * @param id        Player index
 *
 * @return          Total units or -1 if none
 */
native csgo_get_user_operation_need(id);

/**
 * Returns player buymenu type.
 *
 * @param id        Player index
 *
 * @return          0 if new 1 if standard
 */
native csgo_get_menu(id);

/**
 * Checks if player has visible hud.
 *
 * @param id        Player index
 *
 * @return          1 if player has visible hud 0 otherwise
 */
native csgo_get_hud(id);

/**
 * Returns player skin id for current weapon.
 *
 * @param id        Player index
 *
 * @return          Skin index -1 if none
 */
native csgo_get_skin(id);

/**
 * Returns player skin id for given weapon.
 *
 * @param id        Player index
 * @param weapon    Weapon index
 *
 * @return          Skin index -1 if none
 */
native csgo_get_weapon_skin(id, weapon);

/**
 * Retrieves name of skin with given id.
 *
 * @param id        Player index (for multilang purpose)
 * @param skin      Skin index
 * @param data      Buffer to copy text to
 * @param lenth     Maximum buffer size
 *
 * @noreturn
 */
native csgo_get_skin_name(id, skin, data[], length);

/**
 * Retrieves name of skin for current player weapon.
 *
 * @param id        Player index
 * @param data      Buffer to copy text to
 * @param lenth     Maximum buffer size
 *
 * @noreturn
 */
native csgo_get_current_skin_name(id, data[], length);

/**
 * Gives player a random skin.
 *
 * @param id        Player index
 *
 * @noreturn
 */
native csgo_give_random_skin(id);

/**
 * Retrieves player clan id.
 *
 * @param id        Player index
 *
 * @return          Clan index or 0 if none
 */
native csgo_get_user_clan(id);

/**
 * Retrieves clan name for given player.
 *
 * @param clan      Player index
 * @param data      Buffer to copy name to
 * @param lenth     Maximum buffer size
 *
 * @noreturn
 */
native csgo_get_user_clan_name(id, data[], length);

/**
 * Retrieves clan name for given clan id.
 *
 * @param clan      Clan index
 * @param data      Buffer to copy name to
 * @param lenth     Maximum buffer size
 *
 * @noreturn
 */
native csgo_get_clan_name(clan, data[], length);

/**
 * Retrieves members count for clan with given id.
 *
 * @param id        Clan index
 *
 * @return          Members count
 */
native csgo_get_clan_members(clan);

/**
 * Retrieves player rank id.
 *
 * @param id        Player index
 *
 * @return          Rank index
 */
native csgo_get_rank(id);

/**
 * Retrieves rank name for given rank id.
 *
 * @param rank      Rank index
 * @param data      Buffer to copy name to
 * @param lenth     Maximum buffer size
 *
 * @noreturn
 */
native csgo_get_rank_name(rank, data[], length);

/**
 * Retrieves current player rank name.
 *
 * @param id        Player index
 * @param data      Buffer to copy name to
 * @param lenth     Maximum buffer size
 *
 * @noreturn
 */
native csgo_get_current_rank_name(id, data[], length);

/**
 * Checks if the player's currently equipped skin is a StatTrak(TM) version.
 * StatTrak skins are rare drops (csgo_stattrak_chance, default 10%) and their
 * kill counter is only shown for them.
 *
 * @param id        Player index
 *
 * @return          1 if the equipped skin is StatTrak, 0 otherwise
 */
native csgo_is_skin_stattrak(id);

/**
 * Returns the StatTrak kill count for the player's currently equipped skin.
 * Only works if the equipped skin is a StatTrak variant (10% rare drop).
 *
 * @param id        Player index
 *
 * @return          Kill count for the equipped StatTrak skin, or -1 if not StatTrak
 */
native csgo_get_equipped_stattrak(id);

/**
 * Gives the player a specific skin by its id (used by cases, crafting, trade).
 *
 * @param id        Player index
 * @param skinId    Skin index
 *
 * @return          1 on success, 0 otherwise
 */
native csgo_give_skin(id, skinId);

/**
 * Removes one copy of a skin from the player's inventory.
 *
 * @param id        Player index
 * @param skinId    Skin index
 *
 * @return          1 on success, 0 if the player doesn't own the skin
 */
native csgo_remove_skin(id, skinId);

/**
 * Marks the (weapon, skin) pair as a StatTrak(TM) version for the player.
 *
 * @param id        Player index
 * @param skinId    Skin index
 *
 * @return          1 on success, 0 otherwise
 */
native csgo_mark_skin_stattrak(id, skinId);

/**
 * Returns the number of skins the player owns.
 *
 * @param id        Player index
 *
 * @return          Owned skin count
 */
native csgo_get_owned_skin_count(id);

/**
 * Returns the count of a specific skin the player owns.
 *
 * @param id        Player index
 * @param skinId    Skin index
 *
 * @return          Count of that skin (0 if not owned)
 */
native csgo_get_skin_count(id, skinId);

/**
 * Equips a skin for the player (removes old active skin for that weapon, sets new one).
 *
 * @param id        Player index
 * @param skinId    Skin index
 *
 * @return          1 on success, 0 otherwise
 */
native csgo_equip_skin(id, skinId);

/**
 * Applies a session-only default knife skin (team default). The skin is NOT
 * added to the player's inventory, is NOT written to the database and cannot
 * be sold, traded or crafted. It is overwritten as soon as the player equips
 * an owned knife (csgo_equip_skin) or changes team.
 *
 * @param id        Player index
 * @param skinId    Skin index (must be a KNIFE skin)
 *
 * @return          1 if applied (or already active), 0 if data is not loaded yet
 */
native csgo_apply_default_knife(id, skinId);

/**
 * Atomically commits a player-to-player trade.
 *
 * All inventory and money changes are applied in a single SQL transaction on
 * the shared synchronous connection, guarded by a UNIQUE idempotency key in
 * csgo_trade_ledger. On any failure the transaction is rolled back and the
 * in-memory inventories/money are left untouched.
 *
 * @param initiator     Initiator player index
 * @param target        Target player index
 * @param initSteam     Initiator SteamID (must match loaded data)
 * @param targetSteam   Target SteamID (must match loaded data)
 * @param initName      Initiator name (for newly inserted skin rows)
 * @param targetName    Target name
 * @param initSkins     Comma separated core skin IDs offered by initiator
 * @param targetSkins   Comma separated core skin IDs offered by target
 * @param initEuro      Euro offered by initiator
 * @param targetEuro    Euro offered by target
 * @param tradeKey      Unique idempotency key (e.g. "steamA|steamB|time|rand")
 * @param error         Output buffer for the failure reason
 * @param errorLen      Size of the error buffer
 *
 * @return              1 on success, 0 on failure
 */
native csgo_trade_commit(initiator, target, const initSteam[], const targetSteam[], const initName[], const targetName[],
	const initSkins[], const targetSkins[], Float:initEuro, Float:targetEuro, const tradeKey[], error[], errorLen);

/**
 * Returns the player's scrap count (for crafting).
 *
 * @param id        Player index
 *
 * @return          Scrap count
 */
native csgo_get_scrap(id);

/**
 * Adds scrap currency to player.
 *
 * @param id        Player index
 * @param amount    Amount to add
 *
 * @return          New scrap amount
 */
native csgo_add_scrap(id, amount);

/**
 * Adds XP directly (missions/rewards; bypasses reward gate).
 *
 * @param id        Player index
 * @param amount    XP amount
 *
 * @return          Added amount (0 on failure)
 */
native csgo_add_xp(id, amount);

/**
 * Returns the player's case tokens (from level up rewards).
 *
 * @param id        Player index
 *
 * @return          Case token count
 */
native csgo_get_case_tokens(id);

/**
 * Gives the player N cases of a type (rewards: MVP, daily, level up).
 *
 * @param id        Player index
 * @param caseType  Case type index
 * @param count     Number of cases
 *
 * @return          Count given
 */
native csgo_give_case(id, caseType, count);

/**
 * Checks if player has VIP account.
 *
 * @param id        Player index
 *
 * @return          1 if player is VIP 0 otherwise
 */
native csgo_get_user_vip(id);

/**
 * Checks if player has SVIP account.
 *
 * @param id        Player index
 *
 * @return          1 if player is SVIP 0 otherwise
 */
native csgo_get_user_svip(id);

/**
 * Checks if player has zeus.
 *
 * @param id        Player index
 *
 * @return          1 if player has zeus 0 otherwise
 */
native csgo_get_user_zeus(id);

/**
 * Direct server-side Zeus purchase (same rules/cena kao /zeus).
 *
 * @param id        Player index
 * @param silent    If true, ne stampa poruku o uspehu
 *
 * @return          1 if bought, 0 otherwise
 */
native csgo_buy_zeus(id, bool:silent = false);

/**
 * Checks if player has molotov.
 *
 * @param id        Player index
 *
 * @return          1 if player has molotov 0 otherwise
 */
native csgo_get_user_molotov(id);

/**
 * Checks if the player's currently selected throwable in the combined
 * HE/Molotov slot is Molotov (affects HUD manifest / viewmodel).
 *
 * @param id        Player index
 *
 * @return          1 if Molotov is selected, 0 otherwise
 */
native csgo_is_molotov_selected(id);

/**
 * Direct server-side Molotov purchase (same rules/cena kao /molotov).
 *
 * @param id        Player index
 * @param silent    If true, ne stampa poruku o uspehu
 *
 * @return          1 if bought, 0 otherwise
 */
native csgo_buy_molotov(id, bool:silent = false);

/**
 * Direct server-side HE grenade purchase koja radi i kada igrac vec ima
 * Molotov (kombinovani weapon_hegrenade slot, do 4 granate ukupno).
 *
 * @param id        Player index
 * @param silent    If true, ne stampa poruku o uspehu
 *
 * @return          1 if bought, 0 otherwise
 */
native csgo_buy_hegrenade(id, bool:silent = false);

/**
 * Checks if player count meets the required number
 * after the filtering is done by csgo_min_player_filter
 *
 * @return          true if conditions are met, false otherwise
 */
native csgo_get_min_players();

/**
 * Checks if rewards can be given to player.
 * Returns 0 if: bot, not in CLASSIC mode, knife round, warmup, or not enough players.
 *
 * @param id        Player index
 *
 * @return          1 if rewards allowed, 0 otherwise
 */
native csgo_can_reward(id);

/**
 * Finds skin index by weapon short name and skin name.
 * Uses core's skins array (single source of truth).
 *
 * @param weapon    Weapon short name (e.g., "AK47", "M4A1", "KNIFE")
 * @param name      Skin name
 *
 * @return          Skin index (0 to N-1) or -1 if not found
 */
native csgo_find_skin(const weapon[], const name[]);

/**
 * Gets skin rarity by skin index (from core's skins array).
 *
 * @param skinId    Skin index
 *
 * @return          Rarity (1=Common ... 8=Immortal) or 0 if invalid
 */
native csgo_get_skin_rarity(skinId);

/**
 * Returns player's ELO rating (default 100.0 while unloaded).
 *
 * @param id        Player index
 *
 * @return          ELO rating (Float)
 */
native Float:csgo_get_elo(id);

/**
 * Adjusts player's ELO rating (delta can be negative, clamps to >= 1.0).
 * Returns 1 if applied, 0 if player data is not loaded.
 *
 * @param id        Player index
 * @param delta     ELO delta (Float)
 *
 * @return          1 on success, 0 otherwise
 */
native csgo_adjust_elo(id, Float:delta);

/**
 * Sets player's ELO rating (clamps to >= 1.0).
 * Returns 1 if applied, 0 if player data is not loaded.
 *
 * @param id        Player index
 * @param value     New ELO value (Float)
 *
 * @return          1 on success, 0 otherwise
 */
native csgo_set_elo(id, Float:value);

/**
 * Multiforward called when player has logged in.
 *
 * @param id        Player index
 *
 * @noreturn
 */
forward csgo_user_login(id);

/**
 * Multiforward called when a player is registering.
 *
 * @param id        Player index
 *
 * @noreturn
 */
forward csgo_user_register(id);

/**
 * Multiforward called when a player is assisting other player.
 *
 * @param killer        Killer index
 * @param victim        Victim index
 *
 * @noreturn
 */
forward csgo_user_assist(killer, victim);

/**
 * Multiforward called on data reset.
 *
 * @noreturn
 */
forward csgo_reset_data();

stock mysql_escape_string(const source[], dest[], length)
{
	copy(dest, length, source);

	replace_all(dest, length, "\\", "\\\\");
	replace_all(dest, length, "\0", "\\0");
	replace_all(dest, length, "\n", "\\n");
	replace_all(dest, length, "\r", "\\r");
	replace_all(dest, length, "\x1a", "\Z");
	replace_all(dest, length, "'", "\'");
	replace_all(dest, length, "`", "\`");
	replace_all(dest, length, "^"", "\^"");
}

stock cmd_execute(id, const text[], any:...)
{
	if (!is_user_connected(id)) return;

	#pragma unused text

	new message[256];

	format_args(message, charsmax(message), 1);

	message_begin(id == 0 ? MSG_ALL : MSG_ONE, SVC_DIRECTOR, _, id);
	write_byte(strlen(message) + 2);
	write_byte(10);
	write_string(message);
	message_end();

	engclient_cmd(id, message);
}
