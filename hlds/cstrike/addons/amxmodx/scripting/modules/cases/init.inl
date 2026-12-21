// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_cases — Init Module
// Precache, SQL init, plugin end and connect hooks.

public plugin_precache()
{
	skins = ArrayCreate(skinsInfo);

	new file[128], skin[skinsInfo], lineData[256], tempValue[5][128], bool:error, sectionWeapon[32];

	get_localinfo("amxx_configsdir", file, charsmax(file));
	format(file, charsmax(file), "%s/csgo_skins.ini", file);

	if (!file_exists(file)) set_fail_state("[CS:GO] No skins configuration file csgo_skins.ini!");

	new fileOpen = fopen(file, "r");

	while (!feof(fileOpen)) {
		fgets(fileOpen, lineData, charsmax(lineData)); trim(lineData);

		// Custom (Gl): section header [WEAPON - price] nosi oruzje za sve skinove ispod njega.
		if (lineData[0] == '[') {
			copy(sectionWeapon, charsmax(sectionWeapon), lineData[1]);
			new close = contain(sectionWeapon, "]");
			if (close != -1) sectionWeapon[close] = EOS;
			new dash = contain(sectionWeapon, " - ");
			if (dash != -1) sectionWeapon[dash] = EOS;
			continue;
		}

		if (lineData[0] == ';' || lineData[0] == '^0' || lineData[0] == '/' || lineData[0] == EOS) continue;

		if (containi(lineData, "SKINS_PATHS") > -1) continue;

		parse(lineData, tempValue[0], charsmax(tempValue[]), tempValue[1], charsmax(tempValue[]), tempValue[2], charsmax(tempValue[]),
			tempValue[3], charsmax(tempValue[]), tempValue[4], charsmax(tempValue[]));

		formatex(skin[SKIN_NAME], charsmax(skin[SKIN_NAME]), tempValue[0]);
		formatex(skin[SKIN_MODEL], charsmax(skin[SKIN_MODEL]), tempValue[1]);
		formatex(skin[SKIN_WEAPON], charsmax(skin[SKIN_WEAPON]), sectionWeapon);

		skin[SKIN_SUBMODEL] = str_to_num(tempValue[2]);
		skin[SKIN_PRICE] = str_to_num(tempValue[3]);
		skin[SKIN_RARITY] = str_to_num(tempValue[4]);

		if (!file_exists(skin[SKIN_MODEL])) {
			log_to_file("csgo-error.log", "[CS:GO] The file %s containing the skin %s does not exist!", skin[SKIN_MODEL], skin[SKIN_NAME]);

			error = true;
		}

		ArrayPushArray(skins, skin);
	}

	fclose(fileOpen);

	if (error) set_fail_state("[CS:GO] Not all the skins were loaded. Check the error logs!");

	if (!ArraySize(skins)) set_fail_state("[CS:GO] No skin has been loaded. Check the configuration file csgo_skins.ini!");

	log_amx("Loaded %i skins for cases.", ArraySize(skins));

	for (new i = 1; i <= MAX_PLAYERS; i++) playerSkins[i] = ArrayCreate(64);
}

public plugin_cfg()
{
	// Custom (Gl): DB init se ponavlja dok shared konekcija ne proradi.
	set_task(0.1, "sql_init");
}

public sql_init()
{
	new error[256];

	// Custom (Gl): zajednicki DB sloj (csgo_db.amxx) — handleovi su vlasnistvo csgo_db.
	sql = csgo_db_sql();

	new Handle:connectHandle = csgo_db_connection();

	if (connectHandle == Empty_Handle) {
		log_to_file("csgo-error.log", "[CS:GO Cases] Init SQL Error: shared connection unavailable (pogledaj [CS:GO DB] u logu)");

		set_task(2.0, "sql_init");

		return;
	}

	new queryData[256], bool:hasError;

	// Custom (Gl) fix: `keys` je rezervisana rec u MariaDB — mora pod backtick-ovima.
	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_case_inventory` (`name` VARCHAR(64), `steamid` VARCHAR(35), `case_type` INT NOT NULL DEFAULT 0, `cases` INT NOT NULL DEFAULT 0, `keys` INT NOT NULL DEFAULT 0, PRIMARY KEY(`steamid`, `case_type`));");

	new Handle:query = SQL_PrepareQuery(connectHandle, queryData);

	if (query == Empty_Handle) {
		log_to_file("csgo-error.log", "[CS:GO Cases] Init SQL Error: could not prepare table query");

		set_task(2.0, "sql_init");

		return;
	}

	if (!SQL_Execute(query)) {
		SQL_QueryError(query, error, charsmax(error));

		log_to_file("csgo-error.log", "[CS:GO Cases] Init SQL Error: %s", error);

		hasError = true;
	}

	SQL_FreeHandle(query);

	if (!hasError) {
		// LAN balance 2026-12-21: spoj sve stare tipove kutije (0,1,2) u univerzalni tip 0.
		// Stari CS:GO Weapon/Bravo/Chroma case i kljucevi se sabiraju u jedan CS:GO Case + key.
		new const migrationSql[3][] = {
			"INSERT IGNORE INTO `csgo_case_inventory` (`name`, `steamid`, `case_type`, `cases`, `keys`) SELECT `name`, `steamid`, 0, 0, 0 FROM `csgo_case_inventory` WHERE `case_type` <> 0 GROUP BY `steamid`, `name`;",
			"UPDATE `csgo_case_inventory` d JOIN (SELECT `steamid`, SUM(`cases`) AS c, SUM(`keys`) AS k FROM `csgo_case_inventory` WHERE `case_type` IN (0,1,2) GROUP BY `steamid`) s ON d.`steamid` = s.`steamid` SET d.`cases` = s.c, d.`keys` = s.k WHERE d.`case_type` = 0;",
			"DELETE FROM `csgo_case_inventory` WHERE `case_type` <> 0;"
		};

		for (new mi = 0; mi < sizeof migrationSql; mi++) {
			new Handle:migQuery = SQL_PrepareQuery(connectHandle, migrationSql[mi]);

			if (migQuery == Empty_Handle) {
				log_to_file("csgo-error.log", "[CS:GO Cases] Migration prepare failed (step %d)", mi);
				continue;
			}

			if (!SQL_Execute(migQuery)) {
				SQL_QueryError(migQuery, error, charsmax(error));
				log_to_file("csgo-error.log", "[CS:GO Cases] Migration failed (step %d): %s", mi, error);
			}

			SQL_FreeHandle(migQuery);
		}

		sqlConnected = true;
	} else {
		set_task(2.0, "sql_init");
	}
}

public plugin_end()
{
	ArrayDestroy(skins);

	for (new i = 1; i <= MAX_PLAYERS; i++) ArrayDestroy(playerSkins[i]);
}

public client_putinserver(id)
{
	// Custom (Gl): nova generacija sesije — stari async load se odbacuje.
	playerSession[id]++;

	for (new i = 0; i < sizeof caseTypes; i++) {
		playerData[id][PCASE_CASE][i] = 0;
		playerData[id][PCASE_KEY][i] = 0;
	}

	if (is_user_hltv(id) || is_user_bot(id)) return;

	get_user_authid(id, playerSteamId[id], charsmax(playerSteamId[]));
	get_user_name(id, playerName[id], charsmax(playerName[]));

	// Custom (Gl): escaped kopija za SQL; playerName ostaje za prikaz/log.
	mysql_escape_string(playerName[id], playerSafeName[id], charsmax(playerSafeName[]));

	ArrayClear(playerSkins[id]);

	set_task(0.1, "load_inventory", id + TASK_LOAD);
	set_task(0.1, "load_owned_skins", id + TASK_SKINS);
}

public client_disconnected(id)
{
	remove_task(id + TASK_LOAD);
	remove_task(id + TASK_SKINS);

	for (new i = 0; i < sizeof caseTypes; i++) {
		playerData[id][PCASE_CASE][i] = 0;
		playerData[id][PCASE_KEY][i] = 0;
	}

	ArrayClear(playerSkins[id]);
}

