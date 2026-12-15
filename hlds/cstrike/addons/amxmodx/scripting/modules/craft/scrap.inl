// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

// csgo_craft — Scrap Module
// Scrapping menu and crafting list.

// ---------- Helperi ----------
stock scrap_cost(rarity)
{
    if (rarity == RARITY_UNCOMMON) return 4;
    if (rarity == RARITY_RARE) return 8;
    if (rarity == RARITY_MYTHICAL) return 16;
    if (rarity == RARITY_LEGENDARY) return 32;
    if (rarity == RARITY_ANCIENT) return 48;
    if (rarity == RARITY_EXCEEDINGLY_RARE) return 80;
    if (rarity == RARITY_IMMORTAL) return 160;

    return 2;   // common
}

stock rarity_name(rarity, output[], len)
{
    switch (rarity)
    {
        case RARITY_UNCOMMON: formatex(output, len, "Uncommon");
        case RARITY_RARE: formatex(output, len, "Rare");
        case RARITY_MYTHICAL: formatex(output, len, "Mythical");
        case RARITY_LEGENDARY: formatex(output, len, "Legendary");
        case RARITY_ANCIENT: formatex(output, len, "Ancient");
        case RARITY_EXCEEDINGLY_RARE: formatex(output, len, "Exceedingly Rare");
        case RARITY_IMMORTAL: formatex(output, len, "Immortal");
        default: formatex(output, len, "Common");
    }
}

stock next_rarity(rarity)
{
    if (rarity == RARITY_IMMORTAL || rarity == RARITY_EXCEEDINGLY_RARE) return RARITY_IMMORTAL;

    return rarity + 1;
}

// ---------- Meniji ----------
public cmd_craft(id)
{
    if (!craftEnabled || !is_user_connected(id) || !csgo_check_account(id)) return PLUGIN_HANDLED;

    show_craft_main(id);
    return PLUGIN_HANDLED;
}

show_craft_main(id)
{
    new title[64];

    formatex(title, charsmax(title), "CS:GO Craft\nScraps: %d", playerData[id][SCRAPS]);
    new menu = menu_create(title, "craft_main_handle");

    menu_additem(menu, "\wRastavi skin \y(dobijas scrapove)", "0");
    menu_additem(menu, "\wIskraftuj skin \y(trosis scrapove)", "1");
    menu_additem(menu, "\wTrade-Up ugovor \y(10 -> 1)", "2");

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_display(id, menu);
}

public craft_main_handle(id, menu, item)
{
    if (item == MENU_EXIT) { menu_destroy(menu); return PLUGIN_HANDLED; }

    new data[4], name[64], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    new choice = str_to_num(data);

    switch (choice)
    {
        case 0: show_scrap_list(id);
        case 1: show_craft_list(id);
        case 2: cmd_tradeup(id);
    }

    return PLUGIN_HANDLED;
}

// ---------- SCRAP (rastavljanje skinova) ----------
show_scrap_list(id)
{
    // ucitavamo inventar iz csgo_skins (read-only tabela csgo_core-a)
    new queryData[256], tempId[2];

    tempId[0] = id;
    tempId[1] = playerSession[id];

    switch (saveType) {
        case SAVE_NAME: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE name = ^"%s^";", playerSafeName[id]);
        case SAVE_STEAM_ID: formatex(queryData, charsmax(queryData), "SELECT * FROM `csgo_skins` WHERE steamid = ^"%s^";", playerSteamId[id]);
    }

    playerData[id][IN_MENU] = true;

    SQL_ThreadQuery(sql, "scrap_list_sql", queryData, tempId, sizeof(tempId));
}

public scrap_list_sql(failState, Handle:query, error[], errorNum, tempId[], dataSize)
{
    new id = tempId[0];

    if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id) || tempId[1] != playerSession[id]) return;

    if (failState) { log_to_file("csgo-error.log", "[CS:GO Craft] SQL Error: %s (%d)", error, errorNum); return; }

    new weaponCol[35], skinCol[64], title[64], menu;

    formatex(title, charsmax(title), "Rastavi skin — Scraps: %d", playerData[id][SCRAPS]);
    menu = menu_create(title, "scrap_list_handle");

    new bool:any = false;

    while (SQL_MoreResults(query))
    {
        SQL_ReadResult(query, SQL_FieldNameToNum(query, "skin"), skinCol, charsmax(skinCol));
        SQL_ReadResult(query, SQL_FieldNameToNum(query, "weapon"), weaponCol, charsmax(weaponCol));

        // ACTIVE redovi nisu inventar
        if (containi(weaponCol, "ACTIVE") > -1) { SQL_NextRow(query); continue; }

        // Koristi core API za pronalazenje skin indeksa i rariteta
        new skinId = csgo_find_skin(weaponCol, skinCol);
        if (skinId < 0) { SQL_NextRow(query); continue; }

        new rarity = csgo_get_skin_rarity(skinId);
        if (rarity <= 0) { SQL_NextRow(query); continue; }

        new rarityTxt[24], displayData[128], itemData[128];

        rarity_name(rarity, rarityTxt, charsmax(rarityTxt));

        // display: naziv + raritet + cena u scrapu; data: "skin|weapon"
        formatex(displayData, charsmax(displayData), "%s \r[%s] \w-> %d scrap", skinCol, rarityTxt, scrap_cost(rarity));
        formatex(itemData, charsmax(itemData), "%s|%s", skinCol, weaponCol);

        menu_additem(menu, displayData, itemData);

        any = true;

        SQL_NextRow(query);
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);

    if (!any)
        client_print_color(id, print_chat, "%s Nemas skinova za rastavljanje.", CHAT_PREFIX);

    menu_display(id, menu);
}

public scrap_list_handle(id, menu, item)
{
    if (item == MENU_EXIT) { menu_destroy(menu); return PLUGIN_HANDLED; }

    new data[128], name[96], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    // data = "skin|weapon"
    new skinName[64], weapon[35], pos;

    pos = contain(data, "|");

    if (pos < 0) return PLUGIN_HANDLED;

    copy(skinName, charsmax(skinName), data);
    skinName[pos] = EOS;
    copy(weapon, charsmax(weapon), data[pos + 1]);

    // Koristi core API za pronalazenje skin indeksa
    new skinId = csgo_find_skin(weapon, skinName);
    if (skinId < 0)
    {
        client_print_color(id, print_chat, "%s Skin nije prepoznat.", CHAT_PREFIX);
        return PLUGIN_HANDLED;
    }

    // Dohvati raritet iz core-a
    new rarity = csgo_get_skin_rarity(skinId);

    if (rarity <= 0)
    {
        client_print_color(id, print_chat, "%s Skin nije prepoznat.", CHAT_PREFIX);
        return PLUGIN_HANDLED;
    }

    // obavesti + izvrsi - proveri da li je skin uklonjen pre nego dodas scrapove
    new cost = scrap_cost(rarity);
    if (!csgo_remove_skin(id, skinId)) {
        client_print_color(id, print_chat, "%s Skin nije uklonjen.", CHAT_PREFIX);
        return PLUGIN_HANDLED;
    }
    _csgo_add_scrap(id, cost);

    client_print_color(id, print_chat, "%s Rastavljen ^3%s^1 za ^3%d^1 scrapova (ukupno: %d).",
        CHAT_PREFIX, skinName, cost, playerData[id][SCRAPS]);

    return PLUGIN_HANDLED;
}

// ---------- CRAFT (skapljanje skinova) ----------
show_craft_list(id)
{
    new menuData[256], title[64], menu;

    formatex(title, charsmax(title), "Iskraftuj skin — Scraps: %d", playerData[id][SCRAPS]);
    menu = menu_create(title, "craft_list_handle");

    new skin[skinConfigInfo], rarityTxt[24];

    for (new i = 0; i < ArraySize(skinConfigs); i++)
    {
        ArrayGetArray(skinConfigs, i, skin);

        if (skin[SC_RARITY] == RARITY_IMMORTAL) continue;   // nozevi/rukavice se ne krefetuju

        rarity_name(skin[SC_RARITY], rarityTxt, charsmax(rarityTxt));

        formatex(menuData, charsmax(menuData), "%s \r[%s] \w- %d scrap", skin[SC_NAME], rarityTxt, scrap_cost(skin[SC_RARITY]) * 4);

        new num[12];
        num_to_str(i, num, charsmax(num));

        menu_additem(menu, menuData, num);
    }

    menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
    menu_display(id, menu);
}

public craft_list_handle(id, menu, item)
{
    if (item == MENU_EXIT) { menu_destroy(menu); return PLUGIN_HANDLED; }

    new data[12], name[96], access, callback;

    menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
    menu_destroy(menu);

    new configId = str_to_num(data);
    new skin[skinConfigInfo];

    if (configId < 0 || configId >= ArraySize(skinConfigs)) return PLUGIN_HANDLED;

    ArrayGetArray(skinConfigs, configId, skin);

    new cost = scrap_cost(skin[SC_RARITY]) * 4;

    if (playerData[id][SCRAPS] < cost)
    {
        client_print_color(id, print_chat, "%s Nemas dovoljno scrapova (treba %d, imas %d).", CHAT_PREFIX, cost, playerData[id][SCRAPS]);
        return PLUGIN_HANDLED;
    }

    // Mapiraj skinConfigs index -> core skins index preko native-a
    new coreSkinId = csgo_find_skin(skin[SC_WEAPON], skin[SC_NAME]);
    if (coreSkinId < 0) {
        log_to_file("csgo-craft.log", "[NOT FOUND] craft: weapon='%s' skin='%s' configId=%d", skin[SC_WEAPON], skin[SC_NAME], configId);
        client_print_color(id, print_chat, "%s Skin nije prepoznat u core-u.", CHAT_PREFIX);
        return PLUGIN_HANDLED;
    }

    playerData[id][SCRAPS] -= cost;
    save_scraps(id);

    // Custom (Gl): ako core odbije dodelu (npr. multiple skins off ili
    // skinovi jos nisu ucitani), vrati scrapove. Ranije je igrac gubio scrap.
    if (!csgo_give_skin(id, coreSkinId)) {
        playerData[id][SCRAPS] += cost;
        save_scraps(id);

        client_print_color(id, print_chat, "%s Skin nije mogao biti dodat u inventar - scrapovi su vraceni.", CHAT_PREFIX);

        return PLUGIN_HANDLED;
    }

    // Test: provera indeksa skinova (privremeno)
    new coreSkinName[64];
    csgo_get_skin_name(id, coreSkinId, coreSkinName, charsmax(coreSkinName));
    if (!equal(coreSkinName, skin[SC_NAME]))
        log_to_file("csgo-craft.log", "[INDEX MISMATCH] craft: skinConfigs[%d]=%s vs core=%s", configId, skin[SC_NAME], coreSkinName);

    client_print_color(id, print_chat, "%s Iskraftovan ^3%s^1 za ^3%d^1 scrapova (ostalo: %d).",
        CHAT_PREFIX, skin[SC_NAME], cost, playerData[id][SCRAPS]);

    return PLUGIN_HANDLED;
}
