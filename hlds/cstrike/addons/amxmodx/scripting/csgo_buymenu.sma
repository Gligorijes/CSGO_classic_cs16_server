// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================
// CS:GO Buy Menu v2:
//   - cist CS:GO-style meni na srpskom (kategorije, cene, balance, buy timer)
//   - pamti prethodnu kupovinu po igracu i nudi Rebuy (dugme + /rebuy)
//   - kupovina je iskljucena u DM/Retakes rezimu (tamo vazi loadout sistema)
// ===========================================================================

#include <amxmodx>
#include <cstrike>
#include <fakemeta>
#include <csgomod>

#define PLUGIN	"CS:GO Buy Menu"
#define AUTHOR	"O'Zone"
#undef VERSION
#define VERSION	"2.0"

#define CSW_NIGHTVISION 0
#define CSW_DEFUSEKIT 2
#define CSW_SHIELD 33
#define CSW_MOLOTOV 34
#define CSW_ZEUS 35

#define MAX_REBUY 8
#define MAX_BUY_CSW 35

new const weaponCommands[][] = { "nvgs", "p228", "defuser", "scout", "hegren", "xm1014", "", "mac10", "aug", "sgren",
	"elites", "fn57", "ump45", "sg550", "galil", "famas", "usp", "glock", "awp", "mp5", "m249", "m3", "m4a1", "tmp",
	"g3sg1", "flash", "deagle", "sg552", "ak47", "", "p90", "vest", "vesthelm", "shield", "molotov", "zeus"
};

new Float:cvarBuyTime, Float:roundStartTime;
new mapBuyBlock;

// Prethodna kupovina (rebuy) i kupovina u tekucem krugu
new g_iLastBuy[MAX_PLAYERS + 1][MAX_REBUY];
new g_iLastBuyCount[MAX_PLAYERS + 1];
new g_iCurBuy[MAX_PLAYERS + 1][MAX_REBUY];
new g_iCurBuyCount[MAX_PLAYERS + 1];

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	bind_pcvar_float(get_cvar_pointer("mp_buytime"), cvarBuyTime);

	register_clcmd("buy", "clcmd_buy");
	register_clcmd("shop", "clcmd_buy");
	register_clcmd("client_buy_open", "clcmd_client_buy_open");
	register_clcmd("buyequip", "clcmd_buyequip");
	register_clcmd("rebuy", "CmdRebuy");

	register_clcmd("say /buy", "CmdSayBuy");
	register_clcmd("say_team /buy", "CmdSayBuy");
	register_clcmd("say /shop", "CmdSayBuy");
	register_clcmd("say_team /shop", "CmdSayBuy");
	register_clcmd("say /kup", "CmdSayBuy");
	register_clcmd("say_team /kup", "CmdSayBuy");
	register_clcmd("say /rebuy", "CmdRebuy");
	register_clcmd("say_team /rebuy", "CmdRebuy");
	register_clcmd("say /ponovi", "CmdRebuy");
	register_clcmd("say_team /ponovi", "CmdRebuy");
	register_clcmd("say /kupovina", "CmdSayBuy");
	register_clcmd("say_team /kupovina", "CmdSayBuy");

	register_logevent("EvRoundStart", 2, "0=World triggered", "1=Round_Start");
	register_event("HLTV", "round_start", "a", "1=0", "2=0");

	register_forward(FM_KeyValue, "key_value", 1);
}

public key_value(ent, keyValueId)
{
	if (pev_valid(ent)) {
		new className[32], keyName[32], keyValue[32];

		get_kvd(keyValueId, KV_ClassName, className, charsmax(className));
		get_kvd(keyValueId, KV_KeyName, keyName, charsmax(keyName));
		get_kvd(keyValueId, KV_Value, keyValue, charsmax(keyValue));

		if (equali(className, "info_map_parameters") && equali(keyName, "buying")) {
			if (str_to_num(keyValue) != 0) mapBuyBlock = str_to_num(keyValue);
		}
	}

	return FMRES_IGNORED;
}

public round_start()
	roundStartTime = get_gametime();

public EvRoundStart()
{
	// Sacuvaj kupovinu iz prethodne runde (samo ako je igrac nesto kupio);
	// prazna runda ne brise poslednji loadout za Rebuy.
	for (new i = 1; i <= MAX_PLAYERS; i++)
	{
		if (g_iCurBuyCount[i] > 0)
		{
			g_iLastBuyCount[i] = g_iCurBuyCount[i];

			for (new k = 0; k < g_iCurBuyCount[i]; k++)
				g_iLastBuy[i][k] = g_iCurBuy[i][k];
		}

		g_iCurBuyCount[i] = 0;
	}
}

public clcmd_client_buy_open(id)
{
	if (!is_user_connected(id) || !pev_valid(id) || !is_user_alive(id))
		return PLUGIN_CONTINUE;

	static msgBuyClose;

	if (!msgBuyClose) msgBuyClose = get_user_msgid("BuyClose");

	message_begin(MSG_ONE, msgBuyClose, _, id);
	message_end();

	return clcmd_buy(id);
}

public CmdSayBuy(id)
{
	return clcmd_buy(id);
}

public clcmd_buy(id)
{
	if (!is_user_connected(id))
		return PLUGIN_HANDLED;

	if (!can_buy(id))
		return PLUGIN_HANDLED;

	ShowBuyMain(id);
	return PLUGIN_HANDLED;
}

public clcmd_buyequip(id)
{
	if (!is_user_connected(id))
		return PLUGIN_HANDLED;

	if (!can_buy(id))
		return PLUGIN_HANDLED;

	ShowEquipMenu(id);
	return PLUGIN_HANDLED;
}

public CmdRebuy(id)
{
	if (!is_user_connected(id))
		return PLUGIN_HANDLED;

	DoRebuy(id);
	return PLUGIN_HANDLED;
}

// ---------- Cene / nazivi / kategorije ----------

GetItemPrice(id, csw)
{
	#pragma unused id
	switch (csw)
	{
		case CSW_GLOCK18: return 400;
		case CSW_USP: return 500;
		case CSW_P228: return 600;
		case CSW_DEAGLE: return 650;
		case CSW_ELITE: return 800;
		case CSW_FIVESEVEN: return 750;
		case CSW_M3: return 1700;
		case CSW_XM1014: return 3000;
		case CSW_MAC10: return 1400;
		case CSW_TMP: return 1250;
		case CSW_MP5NAVY: return 1500;
		case CSW_UMP45: return 1700;
		case CSW_P90: return 2350;
		case CSW_GALIL: return 2000;
		case CSW_AK47: return 2500;
		case CSW_SCOUT: return 2750;
		case CSW_SG552: return 3500;
		case CSW_AWP: return 4750;
		case CSW_G3SG1: return 5000;
		case CSW_FAMAS: return 2250;
		case CSW_M4A1: return 3100;
		case CSW_AUG: return 3500;
		case CSW_SG550: return 4200;
		case CSW_M249: return 5750;
		case CSW_VEST: return 650;
		case CSW_VESTHELM: return 1000;
		case CSW_HEGRENADE: return 300;
		case CSW_FLASHBANG: return 200;
		case CSW_SMOKEGRENADE: return 300;
		case CSW_DEFUSEKIT: return 200;
		case CSW_MOLOTOV:
			return (cvar_exists("csgo_molotov_price") && get_cvar_num("csgo_molotov_price") > 0) ? get_cvar_num("csgo_molotov_price") : 500;
		case CSW_ZEUS:
			return (cvar_exists("csgo_zeus_price") && get_cvar_num("csgo_zeus_price") > 0) ? get_cvar_num("csgo_zeus_price") : 300;
	}

	return 0;
}

GetWeaponName(csw, buf[], len)
{
	switch (csw)
	{
		case CSW_GLOCK18: copy(buf, len, "Glock-18");
		case CSW_USP: copy(buf, len, "USP");
		case CSW_P228: copy(buf, len, "P228");
		case CSW_DEAGLE: copy(buf, len, "Deagle");
		case CSW_ELITE: copy(buf, len, "Dual Elites");
		case CSW_FIVESEVEN: copy(buf, len, "Five-SeveN");
		case CSW_M3: copy(buf, len, "M3 Super 90");
		case CSW_XM1014: copy(buf, len, "XM1014");
		case CSW_MAC10: copy(buf, len, "MAC-10");
		case CSW_TMP: copy(buf, len, "TMP");
		case CSW_MP5NAVY: copy(buf, len, "MP5 Navy");
		case CSW_UMP45: copy(buf, len, "UMP-45");
		case CSW_P90: copy(buf, len, "P90");
		case CSW_GALIL: copy(buf, len, "Galil");
		case CSW_AK47: copy(buf, len, "AK-47");
		case CSW_SCOUT: copy(buf, len, "Scout");
		case CSW_SG552: copy(buf, len, "SG 552");
		case CSW_AWP: copy(buf, len, "AWP");
		case CSW_G3SG1: copy(buf, len, "G3SG1");
		case CSW_FAMAS: copy(buf, len, "FAMAS");
		case CSW_M4A1: copy(buf, len, "M4A1");
		case CSW_AUG: copy(buf, len, "AUG");
		case CSW_SG550: copy(buf, len, "SG 550");
		case CSW_M249: copy(buf, len, "M249");
		case CSW_VEST: copy(buf, len, "Kevlar");
		case CSW_VESTHELM: copy(buf, len, "Kevlar + kaciga");
		case CSW_HEGRENADE: copy(buf, len, "HE granata");
		case CSW_FLASHBANG: copy(buf, len, "Flashbang");
		case CSW_SMOKEGRENADE: copy(buf, len, "Smoke granata");
		case CSW_DEFUSEKIT: copy(buf, len, "Defuse kit");
		case CSW_MOLOTOV: copy(buf, len, "Molotov");
		case CSW_ZEUS: copy(buf, len, "Zeus");
		default: copy(buf, len, "Predmet");
	}
}

bool:IsPrimaryCsw(csw)
{
	switch (csw)
	{
		case CSW_M3, CSW_XM1014, CSW_MAC10, CSW_TMP, CSW_MP5NAVY, CSW_UMP45, CSW_P90,
			CSW_GALIL, CSW_AK47, CSW_SCOUT, CSW_SG552, CSW_AWP, CSW_G3SG1,
			CSW_FAMAS, CSW_M4A1, CSW_AUG, CSW_SG550, CSW_M249:
			return true;
	}

	return false;
}

bool:IsSecondaryCsw(csw)
{
	switch (csw)
	{
		case CSW_GLOCK18, CSW_USP, CSW_P228, CSW_DEAGLE, CSW_ELITE, CSW_FIVESEVEN:
			return true;
	}

	return false;
}

RemoveCurBuyCode(id, code)
{
	for (new i = 0; i < g_iCurBuyCount[id]; i++)
	{
		if (g_iCurBuy[id][i] != code)
			continue;

		for (new j = i; j < g_iCurBuyCount[id] - 1; j++)
			g_iCurBuy[id][j] = g_iCurBuy[id][j + 1];

		g_iCurBuyCount[id]--;
		return;
	}
}

RemoveCurBuyCategory(id, csw)
{
	for (new i = g_iCurBuyCount[id] - 1; i >= 0; i--)
	{
		new code = g_iCurBuy[id][i];

		if (code <= 0)
			continue;

		if ((IsPrimaryCsw(csw) && IsPrimaryCsw(code)) || (IsSecondaryCsw(csw) && IsSecondaryCsw(code)))
		{
			for (new j = i; j < g_iCurBuyCount[id] - 1; j++)
				g_iCurBuy[id][j] = g_iCurBuy[id][j + 1];

			g_iCurBuyCount[id]--;
		}
	}
}

RecordCurrentBuy(id, code)
{
	if (code > 0)
	{
		if (code == CSW_VESTHELM)
			RemoveCurBuyCode(id, CSW_VEST);
		else if (code == CSW_VEST)
			RemoveCurBuyCode(id, CSW_VESTHELM);

		RemoveCurBuyCode(id, code);

		if (IsPrimaryCsw(code) || IsSecondaryCsw(code))
			RemoveCurBuyCategory(id, code);
	}
	else
	{
		RemoveCurBuyCode(id, code);
	}

	if (g_iCurBuyCount[id] >= MAX_REBUY)
	{
		for (new i = 0; i < MAX_REBUY - 1; i++)
			g_iCurBuy[id][i] = g_iCurBuy[id][i + 1];

		g_iCurBuyCount[id] = MAX_REBUY - 1;
	}

	g_iCurBuy[id][g_iCurBuyCount[id]++] = code;
}

GetBuyListTotal(id, list[], count)
{
	new total = 0;

	for (new i = 0; i < count; i++)
	{
		if (list[i] > 0)
			total += GetItemPrice(id, list[i]);
	}

	return total;
}

GetRemainingBuyTime()
{
	if (cvarBuyTime == -1.0)
		return -1;

	new Float:left = (roundStartTime + cvarBuyTime * 60.0) - get_gametime();

	if (left <= 0.0)
		return 0;

	return floatround(left, floatround_ceil);
}

// ---------- Meniji ----------

ShowBuyMain(id)
{
	if (!is_user_connected(id))
		return;

	new money = cs_get_user_money(id);
	new remain = GetRemainingBuyTime();
	new title[192];
	new text[128];

	if (remain > 0)
	{
		formatex(title, charsmax(title),
			"\yCS:GO Kupovina^n\dNovac: \y$%d \d| \wPreostalo: \y%d s^n\dIzaberi kategoriju:",
			money, remain);
	}
	else
	{
		formatex(title, charsmax(title),
			"\yCS:GO Kupovina^n\dNovac: \y$%d \d| \wKupovina je zatvorena^n\dIzaberi kategoriju:",
			money);
	}

	new menu = menu_create(title, "BuyMainHandler");

	if (g_iLastBuyCount[id] > 0)
		formatex(text, charsmax(text), "\wBrza kupovina (Rebuy) \y$%d", GetBuyListTotal(id, g_iLastBuy[id], g_iLastBuyCount[id]));
	else
		copy(text, charsmax(text), "\dBrza kupovina (nema prethodne kupovine)");

	menu_additem(menu, text, "rebuy");
	menu_additem(menu, "\wPistolji \d(sekundarno oruzje)", "pistol");
	menu_additem(menu, "\wSacmarice", "shotgun");
	menu_additem(menu, "\wSMG \d(sub-machine guns)", "smg");
	menu_additem(menu, "\wPuske \d(ukljucujuci snajpere i M249)", "rifle");
	menu_additem(menu, "\wOprema \d(keramic, granate, defuse, zeus)", "equip");
	menu_additem(menu, "\wMunicija \d(primarna / sekundarna)", "ammo");

	menu_setprop(menu, MPROP_PERPAGE, 0);
	menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
	menu_setprop(menu, MPROP_EXITNAME, "Zatvori");
	menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
	menu_display(id, menu);
}

public BuyMainHandler(id, menu, item)
{
	if (item == MENU_EXIT)
	{
		menu_destroy(menu);
		return PLUGIN_HANDLED;
	}

	new data[16], name[64], access, callback;
	menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
	menu_destroy(menu);

	if (!is_user_connected(id))
		return PLUGIN_HANDLED;

	if (equal(data, "rebuy"))
	{
		DoRebuy(id);
		return PLUGIN_HANDLED;
	}

	if (!can_buy(id))
		return PLUGIN_HANDLED;

	if (equal(data, "pistol"))
		ShowWeaponList(id, 1);
	else if (equal(data, "shotgun"))
		ShowWeaponList(id, 2);
	else if (equal(data, "smg"))
		ShowWeaponList(id, 3);
	else if (equal(data, "rifle"))
		ShowWeaponList(id, 4);
	else if (equal(data, "equip"))
		ShowEquipMenu(id);
	else if (equal(data, "ammo"))
		ShowAmmoMenu(id);

	return PLUGIN_HANDLED;
}

AddWeaponItem(menu, id, csw)
{
	new name[32], text[160], data[8], skinName[64];

	GetWeaponName(csw, name, charsmax(name));
	num_to_str(csw, data, charsmax(data));

	new skin = csgo_get_weapon_skin(id, csw);

	if (skin > -1)
	{
		csgo_get_skin_name(id, skin, skinName, charsmax(skinName));
		formatex(text, charsmax(text), "\w%s \y$%d \r[%s]", name, GetItemPrice(id, csw), skinName);
	}
	else
	{
		formatex(text, charsmax(text), "\w%s \y$%d", name, GetItemPrice(id, csw));
	}

	menu_additem(menu, text, data);
}

ShowWeaponList(id, category)
{
	new title[96];

	switch (category)
	{
		case 1: copy(title, charsmax(title), "\yCS:GO Kupovina \d- \wPistolji");
		case 2: copy(title, charsmax(title), "\yCS:GO Kupovina \d- \wSacmarice");
		case 3: copy(title, charsmax(title), "\yCS:GO Kupovina \d- \wSMG");
		default: copy(title, charsmax(title), "\yCS:GO Kupovina \d- \wPuske");
	}

	new menu = menu_create(title, "BuyCategoryHandler");
	new CsTeams:team = cs_get_user_team(id);

	switch (category)
	{
		case 1:
		{
			if (team == CS_TEAM_T)
			{
				AddWeaponItem(menu, id, CSW_GLOCK18);
				AddWeaponItem(menu, id, CSW_P228);
				AddWeaponItem(menu, id, CSW_DEAGLE);
				AddWeaponItem(menu, id, CSW_ELITE);
			}
			else
			{
				AddWeaponItem(menu, id, CSW_USP);
				AddWeaponItem(menu, id, CSW_P228);
				AddWeaponItem(menu, id, CSW_DEAGLE);
				AddWeaponItem(menu, id, CSW_FIVESEVEN);
			}
		}
		case 2:
		{
			AddWeaponItem(menu, id, CSW_M3);
			AddWeaponItem(menu, id, CSW_XM1014);
		}
		case 3:
		{
			if (team == CS_TEAM_T)
				AddWeaponItem(menu, id, CSW_MAC10);
			else
				AddWeaponItem(menu, id, CSW_TMP);

			AddWeaponItem(menu, id, CSW_MP5NAVY);
			AddWeaponItem(menu, id, CSW_UMP45);
			AddWeaponItem(menu, id, CSW_P90);
		}
		default:
		{
			if (team == CS_TEAM_T)
			{
				AddWeaponItem(menu, id, CSW_GALIL);
				AddWeaponItem(menu, id, CSW_AK47);
				AddWeaponItem(menu, id, CSW_SCOUT);
				AddWeaponItem(menu, id, CSW_SG552);
				AddWeaponItem(menu, id, CSW_AWP);
				AddWeaponItem(menu, id, CSW_G3SG1);
			}
			else
			{
				AddWeaponItem(menu, id, CSW_FAMAS);
				AddWeaponItem(menu, id, CSW_SCOUT);
				AddWeaponItem(menu, id, CSW_M4A1);
				AddWeaponItem(menu, id, CSW_AUG);
				AddWeaponItem(menu, id, CSW_AWP);
				AddWeaponItem(menu, id, CSW_SG550);
			}

			AddWeaponItem(menu, id, CSW_M249);
		}
	}

	menu_setprop(menu, MPROP_PERPAGE, 0);
	menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
	menu_setprop(menu, MPROP_EXITNAME, "Nazad");
	menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
	menu_display(id, menu);
}

ShowEquipMenu(id)
{
	new menu = menu_create("\yCS:GO Kupovina \d- \wOprema", "BuyCategoryHandler");
	new CsTeams:team = cs_get_user_team(id);

	AddWeaponItem(menu, id, CSW_VEST);
	AddWeaponItem(menu, id, CSW_VESTHELM);
	AddWeaponItem(menu, id, CSW_HEGRENADE);
	AddWeaponItem(menu, id, CSW_FLASHBANG);
	AddWeaponItem(menu, id, CSW_SMOKEGRENADE);

	if (cvar_exists("csgo_molotov_enabled") && get_cvar_num("csgo_molotov_enabled"))
		AddWeaponItem(menu, id, CSW_MOLOTOV);

	if (team == CS_TEAM_CT)
		AddWeaponItem(menu, id, CSW_DEFUSEKIT);

	if (cvar_exists("csgo_zeus_enabled") && get_cvar_num("csgo_zeus_enabled"))
		AddWeaponItem(menu, id, CSW_ZEUS);

	menu_setprop(menu, MPROP_PERPAGE, 0);
	menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
	menu_setprop(menu, MPROP_EXITNAME, "Nazad");
	menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
	menu_display(id, menu);
}

ShowAmmoMenu(id)
{
	new menu = menu_create("\yCS:GO Kupovina \d- \wMunicija", "BuyAmmoHandler");

	menu_additem(menu, "\wMunicija za primarno oruzje", "primammo");
	menu_additem(menu, "\wMunicija za sekundarno oruzje", "secammo");

	menu_setprop(menu, MPROP_PERPAGE, 0);
	menu_setprop(menu, MPROP_EXIT, MEXIT_ALL);
	menu_setprop(menu, MPROP_EXITNAME, "Nazad");
	menu_setprop(menu, MPROP_NUMBER_COLOR, "\w");
	menu_display(id, menu);
}

public BuyCategoryHandler(id, menu, item)
{
	if (item == MENU_EXIT)
	{
		menu_destroy(menu);

		if (is_user_connected(id))
			ShowBuyMain(id);

		return PLUGIN_HANDLED;
	}

	new data[8], name[64], access, callback;
	menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
	menu_destroy(menu);

	if (!is_user_connected(id) || !can_buy(id))
		return PLUGIN_HANDLED;

	new csw = str_to_num(data);

	if (csw <= 0 || csw > MAX_BUY_CSW || !weaponCommands[csw][0])
		return PLUGIN_HANDLED;

	TryPurchase(id, csw);
	return PLUGIN_HANDLED;
}

public BuyAmmoHandler(id, menu, item)
{
	if (item == MENU_EXIT)
	{
		menu_destroy(menu);

		if (is_user_connected(id))
			ShowBuyMain(id);

		return PLUGIN_HANDLED;
	}

	new data[16], name[64], access, callback;
	menu_item_getinfo(menu, item, access, data, charsmax(data), name, charsmax(name), callback);
	menu_destroy(menu);

	if (!is_user_connected(id) || !can_buy(id))
		return PLUGIN_HANDLED;

	if (equal(data, "primammo"))
	{
		engclient_cmd(id, "primammo");
		RecordCurrentBuy(id, -1);
		client_print_color(id, print_chat, "^4[CS:GO]^1 Municija za primarno oruzje dopunjena.");
	}
	else if (equal(data, "secammo"))
	{
		engclient_cmd(id, "secammo");
		RecordCurrentBuy(id, -2);
		client_print_color(id, print_chat, "^4[CS:GO]^1 Municija za sekundarno oruzje dopunjena.");
	}

	return PLUGIN_HANDLED;
}

TryPurchase(id, csw)
{
	new price = GetItemPrice(id, csw);
	new money = cs_get_user_money(id);

	if (price > 0 && money < price)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Nemas dovoljno novca: potrebno ^3$%d^1, imas ^3$%d^1.", price, money);
		return;
	}

	// HE/Molotov/Zeus kupujemo direktno preko njihovih plugina (native).
	// Engine buy komande ne mogu da ih kupe kada vec postoji weapon_hegrenade
	// (Molotov) ili weapon_p228 entitet, a engclient_cmd ne stize do njihovih
	// register_clcmd handlera na svim klijentima.
	switch (csw)
	{
		case CSW_HEGRENADE:
		{
			if (csgo_buy_hegrenade(id, false))
				RecordCurrentBuy(id, csw);

			return;
		}
		case CSW_MOLOTOV:
		{
			if (csgo_buy_molotov(id, false))
				RecordCurrentBuy(id, csw);

			return;
		}
		case CSW_ZEUS:
		{
			if (csgo_buy_zeus(id, false))
				RecordCurrentBuy(id, csw);

			return;
		}
	}

	engclient_cmd(id, weaponCommands[csw]);
	RecordCurrentBuy(id, csw);

	new name[32];
	GetWeaponName(csw, name, charsmax(name));
	client_print_color(id, print_chat, "^4[CS:GO]^1 Kupljeno: ^3%s^1 ($%d).", name, price);
}

DoRebuy(id)
{
	if (!is_user_connected(id))
		return;

	if (!can_buy(id))
		return;

	if (g_iLastBuyCount[id] <= 0)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Nemas prethodnu kupovinu za Rebuy.");
		return;
	}

	if (!cs_get_user_buyzone(id))
		return;

	new total = GetBuyListTotal(id, g_iLastBuy[id], g_iLastBuyCount[id]);
	new money = cs_get_user_money(id);

	if (total > money)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Nemas dovoljno novca za Rebuy: potrebno ^3$%d^1, imas ^3$%d^1.", total, money);
		return;
	}

	new done = 0;

	for (new i = 0; i < g_iLastBuyCount[id]; i++)
	{
		new code = g_iLastBuy[id][i];

		if (code == -1)
		{
			engclient_cmd(id, "primammo");
			RecordCurrentBuy(id, -1);
			done++;
		}
		else if (code == -2)
		{
			engclient_cmd(id, "secammo");
			RecordCurrentBuy(id, -2);
			done++;
		}
		else if (code == CSW_HEGRENADE)
		{
			if (csgo_buy_hegrenade(id, true))
			{
				RecordCurrentBuy(id, code);
				done++;
			}
		}
		else if (code == CSW_MOLOTOV)
		{
			if (csgo_buy_molotov(id, true))
			{
				RecordCurrentBuy(id, code);
				done++;
			}
		}
		else if (code == CSW_ZEUS)
		{
			if (csgo_buy_zeus(id, true))
			{
				RecordCurrentBuy(id, code);
				done++;
			}
		}
		else if (code > 0 && code <= MAX_BUY_CSW && weaponCommands[code][0])
		{
			engclient_cmd(id, weaponCommands[code]);
			RecordCurrentBuy(id, code);
			done++;
		}
	}

	if (done > 0)
		client_print_color(id, print_chat, "^4[CS:GO]^1 Rebuy: ponovljeno ^3%d^1 stavki ($%d).", done, total);
	else
		client_print_color(id, print_chat, "^4[CS:GO]^1 Rebuy nije imao sta da ponovi.");
}

// ---------- Uslovi za kupovinu ----------

stock bool:can_buy(id)
{
	if (!is_user_connected(id) || !pev_valid(id) || !is_user_alive(id))
		return false;

	new mode = get_cvar_num("csgo_mode");

	if (mode == 2)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Retakes: kupovina je iskljucena - loadout dobijas automatski.");
		return false;
	}

	if (mode == 1)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 DeathMatch: kupovina je iskljucena - oruzje biras preko ^3/dm^1.");
		return false;
	}

	if (get_cvar_num("csgo_round_knife_active") || get_cvar_num("csgo_match_warmup_active"))
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Kupovina je trenutno iskljucena.");
		return false;
	}

	if (!cs_get_user_buyzone(id))
		return false;

	if (cvarBuyTime != -1.0 && !(get_gametime() < roundStartTime + cvarBuyTime * 60.0))
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Vreme za kupovinu je isteklo.");
		return false;
	}

	if ((mapBuyBlock == 1 && cs_get_user_team(id) == CS_TEAM_CT) ||
		(mapBuyBlock == 2 && cs_get_user_team(id) == CS_TEAM_T) ||
		mapBuyBlock == 3)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Na ovoj mapi tvoj tim ne moze da kupuje.");
		return false;
	}

	return true;
}
