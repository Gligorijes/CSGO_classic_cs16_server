// csgo_craft — Config Module
// Skin config loading and SQL init.

public load_skins_config()
{
    new file[128], lineData[256], tempValue[5][128], skin[skinConfigInfo], section[32];

    get_localinfo("amxx_configsdir", file, charsmax(file));
    format(file, charsmax(file), "%s/csgo_skins.ini", file);

    if (!file_exists(file))
    {
        log_to_file("csgo-error.log", "[CS:GO Craft] Nema csgo_skins.ini!");
        return;
    }

    new fileOpen = fopen(file, "r");

    while (!feof(fileOpen))
    {
        fgets(fileOpen, lineData, charsmax(lineData));
        trim(lineData);

        if (lineData[0] == ';' || lineData[0] == '^0' || lineData[0] == '/' || lineData[0] == EOS) continue;

        // [SEKCIJA - cena] = oruzje; parse uzima samo prvi token, pa se
        // " - 500.0]" suffix (i eventualni ]) ne lepi na ime oruzja.
        if (lineData[0] == '[')
        {
            parse(lineData[1], section, charsmax(section));

            continue;
        }

        // SKINS_PATHS= direktiva — nije skin
        if (containi(lineData, "SKINS_PATHS") > -1) continue;

        parse(lineData, tempValue[0], charsmax(tempValue[]), tempValue[1], charsmax(tempValue[]), tempValue[2], charsmax(tempValue[]),
            tempValue[3], charsmax(tempValue[]), tempValue[4], charsmax(tempValue[]));

        formatex(skin[SC_NAME], charsmax(skin[SC_NAME]), tempValue[0]);
        copy(skin[SC_WEAPON], charsmax(skin[SC_WEAPON]), section);
        skin[SC_RARITY] = str_to_num(tempValue[4]);

        // knife tier nikad ispod Exceedingly Rare
        if (equal(skin[SC_WEAPON], "KNIFE") && skin[SC_RARITY] < RARITY_EXCEEDINGLY_RARE)
            skin[SC_RARITY] = RARITY_EXCEEDINGLY_RARE;

        ArrayPushArray(skinConfigs, skin);
    }

    fclose(fileOpen);

    log_amx("[CS:GO Craft] Ucitano %i skinova (rarity mapa).", ArraySize(skinConfigs));
}

public sql_init()
{
	// Custom (Gl): koristi deljeni csgo_data.inc sloj (cd_sql_init)
	new queryData[192];

	formatex(queryData, charsmax(queryData), "CREATE TABLE IF NOT EXISTS `csgo_scraps` (name VARCHAR(64), steamid VARCHAR(35), scraps INT NOT NULL DEFAULT 0, PRIMARY KEY(steamid));");

	if (!cd_sql_init(sql, queryData, "[CS:GO Craft]")) {
		sqlConnected = false;

		set_task(2.0, "sql_init");

		return;
	}

	sqlConnected = true;
}

