// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_trade — Skin Map Module
// Maps (weapon, skin name) to the same skin index csgo_core uses.

// Loads the (weapon, skin name) -> skin id map from the csgo_skins.ini file.
// The order of the skin lines in the ini is the same order the core plugin
// pushes skins into its array, so the index used here matches the skin id.
stock load_skin_map()
{
	new file[128], lineData[512], weapon[32], shortWeapon[32], skinName[64], temp[128];

	get_localinfo("amxx_configsdir", file, charsmax(file));
	format(file, charsmax(file), "%s/csgo_skins.ini", file);

	if (!file_exists(file)) {
		log_to_file("csgo-error.log", "[CS:GO Trade] No skins configuration file csgo_skins.ini!");

		return;
	}

	new fileOpen = fopen(file, "r");

	skinMapCount = 0;

	while (!feof(fileOpen)) {
		fgets(fileOpen, lineData, charsmax(lineData));
		trim(lineData);

		if (!lineData[0] || lineData[0] == ';' || lineData[0] == '^0' || lineData[0] == '/') continue;

		if (lineData[0] == '[') {
			replace_all(lineData, charsmax(lineData), "[", "");
			replace_all(lineData, charsmax(lineData), "]", "");

			split(lineData, weapon, charsmax(weapon), temp, charsmax(temp), " - ");
			replace_all(weapon, charsmax(weapon), "_", " ");

			if (containi(weapon, "KNIFE") != -1) copy(shortWeapon, charsmax(shortWeapon), "KNIFE");
			else if (containi(weapon, "M4A4") != -1) copy(shortWeapon, charsmax(shortWeapon), "M4A1");
			else copy(shortWeapon, charsmax(shortWeapon), weapon);

			continue;
		}

		if (containi(lineData, "SKINS_PATHS") != -1) continue;

		// Skin line - the first quoted token is the skin name
		new start = -1, endPos = -1;

		for (new i = 0; lineData[i]; i++) {
			if (lineData[i] != '"') continue;

			if (start == -1) start = i + 1;
			else {
				endPos = i;
				break;
			}
		}

		if (start == -1 || endPos == -1) continue;

		new nameLength = endPos - start;

		if (nameLength <= 0 || nameLength >= charsmax(skinName)) continue;

		copy(skinName, nameLength + 1, lineData[start]);

		if (skinMapCount >= MAX_SKIN_MAP) {
			log_to_file("csgo-error.log", "[CS:GO Trade] Skin map limit (%d) reached, some skins may be untradeable!", MAX_SKIN_MAP);

			break;
		}

		copy(skinMapName[skinMapCount], charsmax(skinMapName[]), skinName);
		copy(skinMapWeapon[skinMapCount], charsmax(skinMapWeapon[]), shortWeapon);
		skinMapCount++;
	}

	fclose(fileOpen);

	log_amx("Trade: loaded %i skins for trading.", skinMapCount);
}

stock find_skin_id(const weapon[], const name[])
{
	for (new i = 0; i < skinMapCount; i++) {
		if (equali(name, skinMapName[i]) && equali(weapon, skinMapWeapon[i])) return i;
	}

	return SKIN_INVALID;
}

stock get_skin_info(skinId, name[], nameLength, weapon[], weaponLength)
{
	if (skinId < 0 || skinId >= skinMapCount) {
		formatex(name, nameLength, "Unknown");
		formatex(weapon, weaponLength, "Unknown");

		return;
	}

	copy(name, nameLength, skinMapName[skinId]);
	copy(weapon, weaponLength, skinMapWeapon[skinId]);
}
