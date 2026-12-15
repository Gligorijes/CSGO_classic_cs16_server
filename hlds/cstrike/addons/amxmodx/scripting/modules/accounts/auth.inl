// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_accounts — Authentication / Menu Module
// Connect hooks, account menu, login, registration, password change.

public plugin_cfg()
	set_task(0.1, "sql_init");

public csgo_reset_data()
{
	for (new i = 1; i <= MAX_PLAYERS; i++) {
		rem_bit(i, dataLoaded);

		playerData[i][STATUS] = NOT_REGISTERED;
	}

	sqlConnected = false;

	// Custom (Gl): reset = obrisi redove, ne dropuj tabelu. `csgo` DB
	// korisnik nema DROP privilegiju.
	new tempData[64];

	formatex(tempData, charsmax(tempData), "DELETE FROM `csgo_accounts`;");

	SQL_ThreadQuery(sql, "ignore_handle", tempData);
}

public client_connect(id)
{
	// Custom (Gl): nova generacija sesije; stari async callbackovi za ovaj
	// slot se odbacuju.
	playerSession[id]++;

	playerData[id][PASSWORD] = "";
	playerData[id][STATUS] = NOT_REGISTERED;
	playerData[id][FAILS] = 0;

	rem_bit(id, dataLoaded);
	rem_bit(id, autoLogin);

	g_lastLoginNotice[id] = 0.0;

	if (is_user_bot(id) || is_user_hltv(id) || !accountsEnabled) return;

	get_user_authid(id, playerData[id][STEAM_ID], charsmax(playerData[][STEAM_ID]));
	get_user_name(id, playerData[id][NAME], charsmax(playerData[][NAME]));

	mysql_escape_string(playerData[id][NAME], playerData[id][SAFE_NAME], charsmax(playerData[][SAFE_NAME]));

	set_task(0.1, "load_account", id + TASK_LOAD);
}

public client_disconnected(id)
{
	remove_task(id + TASK_PASSWORD);
	remove_task(id + TASK_LOAD);
	remove_task(id);
}

// Custom (Gl): Steam klijent se autorizuje TEK posle client_connect, pa je
// tada authid jos "STEAM_ID_PENDING". Bez ovoga auto-login nikad ne radi jer
// se SQL upit zavrsi pre nego sto Steam potvrdi identitet. Kada autorizacija
// stigne, ponovo ucitavamo nalog sa pravim SteamID-om.
public client_authorized(id)
{
	if (!accountsEnabled || is_user_bot(id) || is_user_hltv(id)) return;

	get_user_authid(id, playerData[id][STEAM_ID], charsmax(playerData[][STEAM_ID]));
	get_user_name(id, playerData[id][NAME], charsmax(playerData[][NAME]));
	mysql_escape_string(playerData[id][NAME], playerData[id][SAFE_NAME], charsmax(playerData[][SAFE_NAME]));

	// Vec ucitan i prijavljen (npr. brza LAN autorizacija) - ne diraj.
	if (get_bit(id, dataLoaded) && playerData[id][STATUS] >= LOGGED) return;

	// Odbaci eventualni async rezultat upita poslatog sa STEAM_ID_PENDING.
	playerSession[id]++;
	rem_bit(id, dataLoaded);
	remove_task(id + TASK_LOAD);
	set_task(0.1, "load_account", id + TASK_LOAD);
}

public player_spawn(id)
{
	if (!accountsEnabled || !is_user_alive(id) || playerData[id][STATUS] >= LOGGED) return;

	// Custom (Gl): dok Steam jos nije potvrdio identitet (STEAM_ID_PENDING),
	// ne otvaraj login meni. client_authorized ce odraditi auto-login sa
	// pravim SteamID-om, pa nema potrebe da igrac vidi "niste prijavljeni".
	if (steamAutoLogin) {
		new auth[35];

		get_user_authid(id, auth, charsmax(auth));

		if (equali(auth, "STEAM_ID_PENDING")) return;
	}

	account_menu(id);
}

public kick_player(id)
{
	id -= TASK_PASSWORD;

	if (!is_user_connected(id)) return;

	new info[64];

	formatex(info, charsmax(info), "%L", id, "CSGO_ACCOUNTS_TIMEOUT", loginMaxTime);

	server_cmd("kick #%d ^"%s^"", get_user_userid(id), info);
}

public block_movement(id)
{
	if (!accountsEnabled || !blockMovement || !is_user_alive(id) || is_user_bot(id) || playerData[id][STATUS] >= LOGGED) return HAM_IGNORED;

	set_user_maxspeed(id, 0.1);

	return HAM_IGNORED;
}

public account_menu(id)
{
	if (!accountsEnabled || !is_user_connected(id)) return PLUGIN_HANDLED;

	if (!get_bit(id, dataLoaded)) {
		remove_task(id);

		set_task(1.0, "account_menu", id);

		return PLUGIN_HANDLED;
	}

	if (playerData[id][STATUS] <= NOT_LOGGED && !task_exists(id + TASK_PASSWORD)) {
		set_task(float(loginMaxTime), "kick_player", id + TASK_PASSWORD);
	}

	new menuData[256], title[128];

	switch (playerData[id][STATUS]) {
		case NOT_REGISTERED: formatex(title, charsmax(title), "%L", id, "CSGO_ACCOUNTS_STATUS_NOT_REGISTERED");
		case NOT_LOGGED: formatex(title, charsmax(title), "%L", id, "CSGO_ACCOUNTS_STATUS_NOT_LOGGED_IN");
		case LOGGED: formatex(title, charsmax(title), "%L", id, "CSGO_ACCOUNTS_STATUS_LOGGED_IN");
		case GUEST: formatex(title, charsmax(title), "%L", id, "CSGO_ACCOUNTS_STATUS_GUEST");
	}

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_ACCOUNTS_MENU_TITLE", playerData[id][NAME], title);

	if ((playerData[id][STATUS] == NOT_LOGGED || playerData[id][STATUS] == LOGGED) && !get_bit(id, autoLogin)) {
		format(menuData, charsmax(menuData), "%L", id, "CSGO_ACCOUNTS_MENU_INFO", menuData, setinfo);
	}

	new menu = menu_create(menuData, "account_menu_handle"), callback = menu_makecallback("account_menu_callback");

	formatex(title, charsmax(title), "%L", id, "CSGO_ACCOUNTS_LOGIN");
	menu_additem(menu, title, _, _, callback);

	formatex(title, charsmax(title), "%L", id, "CSGO_ACCOUNTS_REGISTRATION");
	menu_additem(menu, title, _, _, callback);

	formatex(title, charsmax(title), "%L", id, "CSGO_ACCOUNTS_PASSWORD_CHANGE");
	menu_additem(menu, title, _, _, callback);

	formatex(title, charsmax(title), "%L", id, "CSGO_ACCOUNTS_DELETE");
	menu_additem(menu, title, _, _, callback);

	formatex(title, charsmax(title), "%L", id, "CSGO_ACCOUNTS_LOGIN_GUEST");
	menu_additem(menu, title, _, _, callback);

	if (playerData[id][STATUS] >= LOGGED) {
		formatex(title, charsmax(title), "%L", id, "CSGO_MENU_EXIT");

		menu_setprop(menu, MPROP_EXITNAME, title);
	} else {
		menu_setprop(menu, MPROP_EXIT, MEXIT_NEVER);
	}

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public account_menu_callback(id, menu, item)
{
	switch (item) {
		case 0: return playerData[id][STATUS] == NOT_LOGGED ? ITEM_ENABLED : ITEM_DISABLED;
		case 1: return (playerData[id][STATUS] == NOT_REGISTERED || playerData[id][STATUS] == GUEST) ? ITEM_ENABLED : ITEM_DISABLED;
		case 2, 3: return playerData[id][STATUS] == LOGGED ? ITEM_ENABLED : ITEM_DISABLED;
		case 4: return playerData[id][STATUS] == NOT_REGISTERED ? ITEM_ENABLED : ITEM_DISABLED;
	}

	return ITEM_ENABLED;
}

public account_menu_handle(id, menu, item)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	switch (item) {
		case 0: {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_LOGIN_PASSWORD");

			set_hudmessage(255, 128, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
			show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_LOGIN_PASSWORD");

			client_cmd(id, "messagemode ENTER_YOUR_PASSWORD");
		} case 1: {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_SELECT_PASSWORD");

			set_hudmessage(255, 128, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
			show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_LOGIN_PASSWORD");

			client_cmd(id, "messagemode ENTER_SELECTED_PASSWORD");

			remove_task(id + TASK_PASSWORD);
		} case 2: {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_ENTER_CURRENT_PASSWORD");

			set_hudmessage(255, 128, 0, 0.22, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
			show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_ENTER_CURRENT_PASSWORD");

			client_cmd(id, "messagemode ENTER_CURRENT_PASSWORD");
		} case 3: {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_ENTER_CURRENT_PASSWORD");

			set_hudmessage(255, 128, 0, 0.22, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
			show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_ENTER_CURRENT_PASSWORD");

			client_cmd(id, "messagemode ENTER_YOUR_CURRENT_PASSWORD");
		} case 4: {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_REGISTER_TO");

			set_hudmessage(0, 255, 0, -1.0, 0.9, 0, 0.0, 3.5, 0.0, 0.0);
			show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_REGISTER_TO");

			remove_task(id + TASK_PASSWORD);

			playerData[id][STATUS] = GUEST;

			if (is_user_alive(id)) {
				ExecuteHamB(Ham_CS_Player_ResetMaxSpeed, id);
			}

			ExecuteForward(loginForward, forwardResult, id);
		}
	}

	menu_destroy(menu);

	return PLUGIN_HANDLED;
}

public login_account(id)
{
	if (!accountsEnabled || playerData[id][STATUS] != NOT_LOGGED || !get_bit(id, dataLoaded)) return PLUGIN_HANDLED;

	new password[64];

	read_args(password, charsmax(password));

	remove_quotes(password);

	// VerifyPassword podrzava novi sha256 format + legacy MD5/plaintext i
	// automatski migrira legacy red na salted hash.
	new match = VerifyPassword(id, password);

	if (!match) {
		if (++playerData[id][FAILS] >= passwordMaxFails) {
			new info[64];

			formatex(info, charsmax(info), "%L", id, "CSGO_ACCOUNTS_INVALID_PASSWORD");

			server_cmd("kick #%d ^"%s^"", get_user_userid(id), info);

			return PLUGIN_HANDLED;
		}

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_WRONG_PASSWORD", playerData[id][FAILS], passwordMaxFails);

		set_hudmessage(255, 0, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);

		show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_WRONG_PASSWORD");

		account_menu(id);

		return PLUGIN_HANDLED;
	}

	playerData[id][STATUS] = LOGGED;
	playerData[id][FAILS] = 0;

	remove_task(id + TASK_PASSWORD);

	if (is_user_alive(id)) {
		ExecuteHamB(Ham_CS_Player_ResetMaxSpeed, id);
	}

	ExecuteForward(loginForward, forwardResult, id);

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_LOGIN_SUCCESS");

	set_hudmessage(0, 255, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
	show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_LOGIN_SUCCESS");

	return PLUGIN_HANDLED;
}

public register_step_one(id)
{
	if (!accountsEnabled || (playerData[id][STATUS] != NOT_REGISTERED && playerData[id][STATUS] != GUEST) || !get_bit(id, dataLoaded)) return PLUGIN_HANDLED;

	new password[32];

	read_args(password, charsmax(password));
	remove_quotes(password);

	if (strlen(password) < passwordMinLength) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_MIN_LENGTH", passwordMinLength);

		set_hudmessage(255, 0, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
		show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_MIN_LENGTH", passwordMinLength);

		account_menu(id);

		return PLUGIN_HANDLED;
	}

	copy(playerData[id][TEMP_PASSWORD], charsmax(playerData[][TEMP_PASSWORD]), password);

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_REPEAT_PASSWORD");

	set_hudmessage(255, 128, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
	show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_REPEAT_PASSWORD");

	client_cmd(id, "messagemode REPEAT_SELECTED_PASSWORD");

	return PLUGIN_HANDLED;
}

public register_step_two(id)
{
	if (!accountsEnabled || (playerData[id][STATUS] != NOT_REGISTERED && playerData[id][STATUS] != GUEST) || !get_bit(id, dataLoaded)) return PLUGIN_HANDLED;

	new password[32];

	read_args(password, charsmax(password));
	remove_quotes(password);

	if (!equal(password, playerData[id][TEMP_PASSWORD])) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_PASSWORD_DIFFER");

		set_hudmessage(255, 0, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
		show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_PASSWORD_DIFFER");

		account_menu(id);

		return PLUGIN_HANDLED;
	}

	new menuData[192], title[64];

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_ACCOUNTS_REGISTER_CONFIRM_TITLE", playerData[id][NAME], playerData[id][TEMP_PASSWORD]);

	new menu = menu_create(menuData, "register_confirmation_handle");

	formatex(title, charsmax(title), "%L", id, "CSGO_ACCOUNTS_REGISTER_CONFIRM");
	menu_additem(menu, title);

	formatex(title, charsmax(title), "%L", id, "CSGO_ACCOUNTS_REGISTER_CHANGE_PASSWORD");
	menu_additem(menu, title);

	formatex(title, charsmax(title), "%L", id, "CSGO_ACCOUNTS_REGISTER_CANCEL");
	menu_additem(menu, title);

	menu_setprop(menu, MPROP_EXIT, MEXIT_NEVER);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public register_confirmation_handle(id, menu, item)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	if (item == MENU_EXIT) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	menu_destroy(menu);

	switch (item) {
		case 0: {
			// Custom (Gl): salted iterated SHA-256 (bilo je plaintext/MD5)
			password_hash(playerData[id][TEMP_PASSWORD], playerData[id][PASSWORD], charsmax(playerData[][PASSWORD]));

			playerData[id][STATUS] = LOGGED;

			account_query(id, INSERT);

			if (is_user_alive(id)) {
				ExecuteHamB(Ham_CS_Player_ResetMaxSpeed, id);
			}

			ExecuteForward(registerForward, forwardResult, id);

			set_hudmessage(0, 255, 0, -1.0, 0.9, 0, 0.0, 3.5, 0.0, 0.0);
			show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_REGISTER_SUCCESS");

			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_REGISTER_SUCCESS");
			// Custom (Gl): lozinka se vise NE upisuje u setinfo/writecfg;
			// igrac je mora zapamtiti i uneti pri svakoj konekciji.
			client_print_color(id, id, "%s Remember your password - it is no longer stored on your client.", CHAT_PREFIX);
		} case 1: {
			client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_REGISTER_STARTED");

			set_hudmessage(255, 128, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
			show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_REGISTER_STARTED");

			client_cmd(id, "messagemode ENTER_SELECTED_PASSWORD");
		} case 2: {
			account_menu(id);
		}
	}

	return PLUGIN_HANDLED;
}

public change_step_one(id)
{
	if (!accountsEnabled || playerData[id][STATUS] != LOGGED || !get_bit(id, dataLoaded)) return PLUGIN_HANDLED;

	new password[32];

	read_args(password, charsmax(password));
	remove_quotes(password);

	if (!VerifyPassword(id, password)) {
		if (++playerData[id][FAILS] >= passwordMaxFails) {
			new info[64];

			formatex(info, charsmax(info), "%L", id, "CSGO_ACCOUNTS_INVALID_PASSWORD");

			server_cmd("kick #%d ^"%s^"", get_user_userid(id), info);

			return PLUGIN_HANDLED;
		}

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_WRONG_PASSWORD", playerData[id][FAILS], passwordMaxFails);

		set_hudmessage(255, 0, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
		show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_WRONG_PASSWORD");

		account_menu(id);

		return PLUGIN_HANDLED;
	}

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_ENTER_NEW_PASSWORD");

	set_hudmessage(255, 128, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
	show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_ENTER_NEW_PASSWORD");

	client_cmd(id, "messagemode ENTER_NEW_PASSWORD");

	return PLUGIN_HANDLED;
}

public change_step_two(id)
{
	if (!accountsEnabled || playerData[id][STATUS] != LOGGED || !get_bit(id, dataLoaded)) return PLUGIN_HANDLED;

	new password[32];

	read_args(password, charsmax(password));
	remove_quotes(password);

	if (VerifyPassword(id, password, false)) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_NEW_MATCHES_OLD");

		set_hudmessage(255, 0, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
		show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_NEW_MATCHES_OLD");

		account_menu(id);

		return PLUGIN_HANDLED;
	}

	if (strlen(password) < passwordMinLength) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_NEW_MIN_LENGTH", passwordMinLength);

		set_hudmessage(255, 0, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
		show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_NEW_MIN_LENGTH", passwordMinLength);

		account_menu(id);

		return PLUGIN_HANDLED;
	}

	copy(playerData[id][TEMP_PASSWORD], charsmax(playerData[][TEMP_PASSWORD]), password);

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_REPEAT_NEW_PASSWORD");

	set_hudmessage(255, 128, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
	show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_REPEAT_NEW_PASSWORD");

	client_cmd(id, "messagemode REPEAT_NEW_PASSWORD");

	return PLUGIN_HANDLED;
}

public change_step_three(id)
{
	if (!accountsEnabled || playerData[id][STATUS] != LOGGED || !get_bit(id, dataLoaded)) return PLUGIN_HANDLED;

	new password[32];

	read_args(password, charsmax(password));
	remove_quotes(password);

	if (!equal(password, playerData[id][TEMP_PASSWORD])) {
		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_PASSWORD_DIFFER");

		set_hudmessage(255, 0, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
		show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_PASSWORD_DIFFER");

		account_menu(id);

		return PLUGIN_HANDLED;
	}

	// Custom (Gl): salted iterated SHA-256 nova lozinka.
	password_hash(password, playerData[id][PASSWORD], charsmax(playerData[][PASSWORD]));

	account_query(id, UPDATE);

	set_hudmessage(0, 255, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
	show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_PASSWORD_CHANGE_SUCCESS");

	client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_PASSWORD_CHANGE_SUCCESS");
	// Custom (Gl): nema vise plaintext lozinke u setinfo/config.cfg.
	client_print_color(id, id, "%s Remember your new password - it is not stored on your client.", CHAT_PREFIX);

	return PLUGIN_HANDLED;
}

public delete_account(id)
{
	if (!accountsEnabled || playerData[id][STATUS] != LOGGED || !get_bit(id, dataLoaded)) return PLUGIN_HANDLED;

	new password[32];

	read_args(password, charsmax(password));
	remove_quotes(password);

	if (!VerifyPassword(id, password)) {
		if (++playerData[id][FAILS] >= passwordMaxFails) {
			new info[64];

			formatex(info, charsmax(info), "%L", id, "CSGO_ACCOUNTS_INVALID_PASSWORD");

			server_cmd("kick #%d ^"%s^"", get_user_userid(id), info);

			return PLUGIN_HANDLED;
		}

		client_print_color(id, id, "%s %L", CHAT_PREFIX, id, "CSGO_ACCOUNTS_WRONG_PASSWORD", playerData[id][FAILS], passwordMaxFails);

		set_hudmessage(255, 0, 0, 0.24, 0.07, 0, 0.0, 3.5, 0.0, 0.0);
		show_hudmessage(id, "%L", id, "CSGO_ACCOUNTS_HUD_WRONG_PASSWORD");

		account_menu(id);

		return PLUGIN_HANDLED;
	}

	new menuData[128], title[32];

	formatex(menuData, charsmax(menuData), "%L", id, "CSGO_ACCOUNTS_DELETE");

	new menu = menu_create(menuData, "delete_account_handle");

	formatex(title, charsmax(title), "\r%L", id, "CSGO_MENU_YES");
	menu_additem(menu, title);

	formatex(title, charsmax(title), "\w%L", id, "CSGO_MENU_NO");
	menu_additem(menu, title);

	formatex(title, charsmax(title), "%L", id, "CSGO_MENU_EXIT");
	menu_setprop(menu, MPROP_EXITNAME, title);

	menu_display(id, menu);

	return PLUGIN_HANDLED;
}

public delete_account_handle(id, menu, item)
{
	if (!is_user_connected(id)) return PLUGIN_HANDLED;

	if (item == MENU_EXIT || item) {
		menu_destroy(menu);

		return PLUGIN_HANDLED;
	}

	menu_destroy(menu);

	account_query(id, DELETE);

	new info[128];

	console_print(id, "==================================");
	console_print(id, "==========%L==========", id, "CSGO_ACCOUNTS_CONSOLE_TITLE");
	console_print(id, "              %L", id, "CSGO_ACCOUNTS_CONSOLE_INFO", playerData[id][NAME]);
	console_print(id, "==================================");

	formatex(info, charsmax(info), "%L", id, "CSGO_ACCOUNTS_DELETED");

	server_cmd("kick #%d ^"%s^"", get_user_userid(id), info);

	return PLUGIN_CONTINUE;
}

