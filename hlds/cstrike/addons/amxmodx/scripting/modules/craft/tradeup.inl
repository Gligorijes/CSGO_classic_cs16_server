// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_craft — Trade-Up Module
// Trade-up contract menu and handlers.

// ---------- TRADE-UP ----------
public cmd_tradeup(id)
{
    if (!craftEnabled || !is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

    g_tradeCount[id] = 0;
    g_tradeWeapon[id] = "";

    new title[64];

    formatex(title, charsmax(title), "Trade-Up — dodaj 10 skinova istog rariteta\nDodato: %d / %d", g_tradeCount[id], TRADEUP_INPUTS);

    new menu = menu_create(title, "tradeup_weapon_handle");

    // ponudjujemo sve oruzja iz config mape
    new weaponShort[16];

    new skin[skinConfigInfo];

    for (new i = 0; i < ArraySize(skinConfigs); i++)
    {
        ArrayGetArray(skinConfigs, i, skin);

        copy(weaponShort, charsmax(weaponShort), skin[SC_WEAPON]);

        // jedinstveno po imenu oruzja
        new bool:dup = false;

        for (new j = 0; j < i; j++)
        {
            new prev[skinConfigInfo];

            ArrayGetArray(skinConfigs, j, prev);

            if (equal(weaponShort, prev[SC_WEAPON])) { dup = true; break; }
        }

        if (dup) continue;

        new num[12];

        num_to_str(i, num, charsmax(num));
        menu_additem(menu, weaponShort, num);
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_display(id, menu);

    return PLUGIN_HANDLED;
}

public tradeup_weapon_handle(id, menu, item)
{
    if (item == MENU_EXIT) { menu_destroy(menu); return PLUGIN_HANDLED; }

    new data[12], name[64], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    copy(g_tradeWeapon[id], charsmax(g_tradeWeapon[]), name);

    show_tradeup_skins(id, str_to_num(data));

    return PLUGIN_HANDLED;
}

show_tradeup_skins(id, firstSkinId)
{
    new title[96], menu;

    formatex(title, charsmax(title), "Trade-Up %s — %d/%d\nIzaberi skinove istog rariteta", g_tradeWeapon[id], g_tradeCount[id], TRADEUP_INPUTS);
    menu = menu_create(title, "tradeup_skins_handle");

    // prikazujemo skinove tog oruzja iz config mape
    new skin[skinConfigInfo], rarityTxt[24], displayData[128];

    for (new i = firstSkinId; i < ArraySize(skinConfigs); i++)
    {
        ArrayGetArray(skinConfigs, i, skin);

        if (!equali(skin[SC_WEAPON], g_tradeWeapon[id])) continue;

        rarity_name(skin[SC_RARITY], rarityTxt, charsmax(rarityTxt));

        new chosen = is_trade_input(id, i);

        formatex(displayData, charsmax(displayData), "%s \r[%s]%s", skin[SC_NAME], rarityTxt, chosen ? " \w[DODATO]" : "");

        new num[12];

        num_to_str(i, num, charsmax(num));
        menu_additem(menu, displayData, num);
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_display(id, menu);
}

stock bool:is_trade_input(id, coreSkinId)
{
    for (new i = 0; i < g_tradeCount[id]; i++)
        if (g_tradeInputs[id][i] == coreSkinId) return true;

    return false;
}

public tradeup_skins_handle(id, menu, item)
{
    if (item == MENU_EXIT) { menu_destroy(menu); return PLUGIN_HANDLED; }

    new data[12], name[96], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    new configId = str_to_num(data);
    new skin[skinConfigInfo];

    if (configId < 0 || configId >= ArraySize(skinConfigs)) return PLUGIN_HANDLED;

    ArrayGetArray(skinConfigs, configId, skin);

    // Mapiraj na core skin index
    new coreSkinId = csgo_find_skin(skin[SC_WEAPON], skin[SC_NAME]);
    if (coreSkinId < 0) {
        log_to_file("csgo-craft.log", "[NOT FOUND] tradeup: weapon='%s' skin='%s' configId=%d", skin[SC_WEAPON], skin[SC_NAME], configId);
        client_print_color(id, print_chat, "%s Skin nije prepoznat u core-u.", CHAT_PREFIX);
        return PLUGIN_HANDLED;
    }

    // vec dodat? ukloni
    for (new i = 0; i < g_tradeCount[id]; i++)
    {
        if (g_tradeInputs[id][i] == coreSkinId)
        {
            for (new j = i; j < g_tradeCount[id] - 1; j++)
                g_tradeInputs[id][j] = g_tradeInputs[id][j + 1];

            g_tradeCount[id]--;

            show_tradeup_skins(id, first_skin_of_weapon(g_tradeWeapon[id]));
            return PLUGIN_HANDLED;
        }
    }

    if (g_tradeCount[id] >= TRADEUP_INPUTS)
    {
        client_print_color(id, print_chat, "%s Vec imas %d skinova — potvrdi ili ukloni.", CHAT_PREFIX, TRADEUP_INPUTS);
        return PLUGIN_HANDLED;
    }

    // vlasnistvo se proverava SQL-om u execute sklopu; ovde samo dodajemo
    g_tradeInputs[id][g_tradeCount[id]] = coreSkinId;
    g_tradeCount[id]++;

    if (g_tradeCount[id] >= TRADEUP_INPUTS)
    {
        // pun set — izvrsi odmah
        execute_tradeup(id);
        return PLUGIN_HANDLED;
    }

    show_tradeup_skins(id, first_skin_of_weapon(g_tradeWeapon[id]));

    return PLUGIN_HANDLED;
}

// Vraca prvi core skin index za dato oruzje
stock first_skin_of_weapon(const weapon[])
{
    new skin[skinConfigInfo];

    for (new i = 0; i < ArraySize(skinConfigs); i++)
    {
        ArrayGetArray(skinConfigs, i, skin);

        if (equali(skin[SC_WEAPON], weapon)) {
            new coreId = csgo_find_skin(skin[SC_WEAPON], skin[SC_NAME]);
            if (coreId >= 0) return coreId;
        }
    }

    return -1;
}

execute_tradeup(id)
{
    // 1) svi unosi moraju biti istog rariteta
    new skin[skinConfigInfo], inputRarity = -1;

    for (new i = 0; i < TRADEUP_INPUTS; i++)
    {
        if (g_tradeInputs[id][i] < 0 || g_tradeInputs[id][i] >= ArraySize(skinConfigs))
        {
            client_print_color(id, print_chat, "%s Trade-up neuspesan (nevazeci skin).", CHAT_PREFIX);
            g_tradeCount[id] = 0;
            return;
        }

        ArrayGetArray(skinConfigs, g_tradeInputs[id][i], skin);

        if (inputRarity < 0) inputRarity = skin[SC_RARITY];

        if (skin[SC_RARITY] != inputRarity)
        {
            client_print_color(id, print_chat, "%s Svi skinovi moraju biti istog rariteta!", CHAT_PREFIX);
            g_tradeCount[id] = 0;
            return;
        }
    }

    // nozevi/rukavice (Immortal) ne ulaze
    if (inputRarity == RARITY_IMMORTAL)
    {
        client_print_color(id, print_chat, "%s Immortal skinovi ne ulaze u trade-up.", CHAT_PREFIX);
        g_tradeCount[id] = 0;
        return;
    }

    // 2) Prvo izaberi izlazni skin i proveri da postoji
    new targetRarity = next_rarity(inputRarity);

    new candidates[64], count = 0;

    for (new i = 0; i < ArraySize(skinConfigs) && count < 64; i++)
    {
        ArrayGetArray(skinConfigs, i, skin);

        if (skin[SC_RARITY] == targetRarity && !equali(skin[SC_WEAPON], "KNIFE"))
            candidates[count++] = i;
    }

    if (!count)
    {
        client_print_color(id, print_chat, "%s Nema ciljnih skinova za trade-up.", CHAT_PREFIX);
        g_tradeCount[id] = 0;
        return;
    }

    new outId = candidates[random(count)];
    ArrayGetArray(skinConfigs, outId, skin);

    // 3) Za svaki ulazni skin prebroj koliko treba i proveri csgo_get_skin_count
    // Custom (Gl) fix: needed[128] je bio premali — core skin ID-evi idu do
    // ~1200. Koristi pun kapacitet skin mape i odbij invalidne ID-eve.
    static needed[MAX_SKIN_MAP]; // skinId -> count needed (static: van stack-a)
    for (new i = 0; i < MAX_SKIN_MAP; i++) needed[i] = 0;

    for (new i = 0; i < TRADEUP_INPUTS; i++)
    {
        new skinId = g_tradeInputs[id][i];

        if (skinId < 0 || skinId >= MAX_SKIN_MAP)
        {
            client_print_color(id, print_chat, "%s Neispravan skin u trade-up-u.", CHAT_PREFIX);
            g_tradeCount[id] = 0;
            return;
        }

        needed[skinId]++;
    }

    // Proveri vlasnistvo pre bilo kakvog uklanjanja
    for (new i = 0; i < TRADEUP_INPUTS; i++)
    {
        new skinId = g_tradeInputs[id][i];
        if (csgo_get_skin_count(id, skinId) < needed[skinId])
        {
            client_print_color(id, print_chat, "%s Nemas dovoljno kopija skinova za trade-up.", CHAT_PREFIX);
            g_tradeCount[id] = 0;
            return;
        }
    }

    // 4) Tek sad ukloni ulaze i daj izlaz. Ako bilo koje uklanjanje padne,
    // vrati sve vec uklonjene kopije (niko ne sme da izgubi skin zbog
    // polovicnog trade-up-a).
    new removed[TRADEUP_INPUTS], removedCount = 0;

    for (new i = 0; i < TRADEUP_INPUTS; i++)
    {
        if (!csgo_remove_skin(id, g_tradeInputs[id][i]))
        {
            for (new j = 0; j < removedCount; j++) csgo_give_skin(id, removed[j]);

            client_print_color(id, print_chat, "%s Greska pri uklanjanju skinova — trade-up otkazan.", CHAT_PREFIX);
            g_tradeCount[id] = 0;
            return;
        }

        removed[removedCount++] = g_tradeInputs[id][i];
    }

    if (!csgo_give_skin(id, outId))
    {
        // Izlaz nije mogao da se dodeli (npr. multiple skins off) — vrati ulaze.
        for (new j = 0; j < removedCount; j++) csgo_give_skin(id, removed[j]);

        client_print_color(id, print_chat, "%s Ne mozes da primis izlazni skin — trade-up otkazan.", CHAT_PREFIX);
        g_tradeCount[id] = 0;
        return;
    }

    // Test: provera indeksa skinova (privremeno)
    new coreSkinName[64];
    csgo_get_skin_name(id, outId, coreSkinName, charsmax(coreSkinName));
    if (!equal(coreSkinName, skin[SC_NAME]))
        log_to_file("csgo-craft.log", "[INDEX MISMATCH] tradeup: skinConfigs[%d]=%s vs core=%s", outId, skin[SC_NAME], coreSkinName);

    // StatTrak: 10% sansa (provera da li su svi ulazi bili ST - za sad jednostavan roll)
    if (random_num(1, 100) <= 10)
        csgo_mark_skin_stattrak(id, outId);

    new rarityTxt[24];
    rarity_name(targetRarity, rarityTxt, charsmax(rarityTxt));

    client_print_color(id, print_chat, "%s TRADE-UP: ^3%s^1 \r[%s]^1",
        CHAT_PREFIX, skin[SC_NAME], rarityTxt);

    log_to_file("csgo-craft.log", "Trade-up: igrac %s napravio %s (%s)", playerName[id], skin[SC_NAME], rarityTxt);

    g_tradeCount[id] = 0;
}

// ---------- Round end sacuvaj ----------
public ev_round_end()
{
    for (new i = 1; i <= MAX_PLAYERS; i++)
    {
        if (!is_user_connected(i) || is_user_bot(i)) continue;

        if (playerData[i][LOADED]) save_scraps(i);
    }

    return PLUGIN_CONTINUE;
}

public client_disconnected(id)
{
    remove_task(id);

    if (playerData[id][LOADED] && is_user_connected(id) == 0) save_scraps(id);
}
