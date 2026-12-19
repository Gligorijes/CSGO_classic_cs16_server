// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta_util>
#include <cstrike>
#include <engine>
#include <hamsandwich>
#include <fun>
#include <csgomod>

#define PLUGIN	"CS:GO Molotov"
#define AUTHOR	"DynamicBits & O'Zone"

#define ENT_FIRE		pev_iuser3
#define THINK_COUNT		pev_iuser4
#define FIRE_DAMAGE_TICK	0.1

enum { ViewModel, PlayerModel, WorldModel, WorldModelBroken }
new const models[][] = {
	"models/csgo_hd/molotov/v_molotov.mdl",
	"models/csgo_hd/molotov/p_molotov.mdl",
	"models/csgo_hd/molotov/w_molotov.mdl",
	"models/csgo_hd/molotov/w_broken_molotov.mdl"
};

enum { Fire, Explode, Extinguish }
new const sounds[][] = {
	"weapons/molotov_fire.wav",
	"weapons/molotov_explode.wav",
	"weapons/molotov_extinguish.wav",
	"weapons/molotov_pinpull.wav",
	"weapons/molotov_throw.wav",
	"weapons/molotov_draw.wav",
};

new const molotovWeaponName[] = "weapon_hegrenade", molotovClassName[] = "molotov", molotovFireClassName[] = "molotov_fire";

new const commandBuy[][] = { "say /molotov", "say_team /molotov", "say /m", "say_team /m", "molotov" };

#define AMMOID_HEGRENADE 12
#define HE_PRICE 300
#define TASK_GRENADE_VIEW 8615

new const heViewModel[] = "models/csgo_hd/nades/v_he.mdl";
new const hePlayerModel[] = "models/p_hegrenade.mdl";

new molotovEnabled, molotovPrice, mapBuyBlock, fireSprite, smokeSprite[2],
	Float:molotovRadius, Float:molotovFireTime, Float:molotovFireDamage, Float:gameTime;
new Float:fireDamageTime[MAX_PLAYERS + 1];

// Kombinovani HE + Molotov slot (oba koriste weapon_hegrenade entitet).
// Engine dozvoljava samo jedan entitet po classname-u, pa ammo broj (1 ili 2)
// cuva koliko ih igrac jos ima, a ove zastavice cuvaju koji je koji.
new bool:g_bHasMolotov[MAX_PLAYERS + 1];
new bool:g_bHasHE[MAX_PLAYERS + 1];
new bool:g_bSelectMolotov[MAX_PLAYERS + 1];
new bool:g_bThrowMolotov[MAX_PLAYERS + 1];
new bool:g_bThrowIntent[MAX_PLAYERS + 1];
new bool:g_bLastThrowMolotov[MAX_PLAYERS + 1];
new g_iLastButtons[MAX_PLAYERS + 1];
new g_fwdSelectedChanged;

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	g_fwdSelectedChanged = CreateMultiForward("csgo_molotov_selected_changed", ET_IGNORE, FP_CELL);

	for (new i; i < sizeof commandBuy; i++) register_clcmd(commandBuy[i], "buy_molotov");

	bind_pcvar_num(create_cvar("csgo_molotov_enabled", "1"), molotovEnabled);
	bind_pcvar_num(create_cvar("csgo_molotov_price", "500"), molotovPrice);
	bind_pcvar_float(create_cvar("csgo_molotov_radius", "150.0"), molotovRadius);
	bind_pcvar_float(create_cvar("csgo_molotov_firetime", "7.0"), molotovFireTime);
	bind_pcvar_float(create_cvar("csgo_molotov_firedamage", "3.0"), molotovFireDamage);

	register_event("DeathMsg", "event_deathmsg", "a", "2>0");
	register_event("HLTV", "event_new_round", "a", "1=0", "2=0");
	register_logevent("event_round_end", 2, "0=World triggered", "1=Round_End");

	register_think(molotovClassName, "think_molotov");

	RegisterHam(Ham_Item_Deploy, molotovWeaponName, "molotov_deploy_model", 1);
	RegisterHam(Ham_Weapon_PrimaryAttack, molotovWeaponName, "molotov_primary_attack", 0);

	register_forward(FM_EmitSound, "sound_emit");
	register_forward(FM_KeyValue, "key_value", 1);
	register_forward(FM_SetModel, "set_model", 0);
	register_forward(FM_CmdStart, "FwdCmdStart", 0);
}

public plugin_natives()
{
	register_native("csgo_get_user_molotov", "_csgo_get_user_molotov", 1);
	register_native("csgo_is_molotov_selected", "_csgo_is_molotov_selected", 1);
	register_native("csgo_was_molotov_throw", "_csgo_was_molotov_throw", 1);
	register_native("csgo_buy_molotov", "_csgo_buy_molotov", 1);
	register_native("csgo_buy_hegrenade", "_csgo_buy_hegrenade", 1);
}

stock NotifyMolotovSelectedChanged(id)
{
	if (g_fwdSelectedChanged != INVALID_HANDLE)
	{
		new ret;
		ExecuteForward(g_fwdSelectedChanged, ret, id);
	}
}

public plugin_precache()
{
	fireSprite = precache_model("sprites/flame.spr");
	smokeSprite[0] = precache_model("sprites/black_smoke3.spr");

	// Custom (Gl): steam1.spr ne postoji u ovom buildu; fallback na black
	// smoke da se ne salje model index 0.
	if (file_exists("sprites/steam1.spr"))
		smokeSprite[1] = precache_model("sprites/steam1.spr");
	else
		smokeSprite[1] = smokeSprite[0];

	precache_sound("items/9mmclip1.wav");

	new i, failed;

	for (i = 0; i < sizeof models; i++) {
		if (file_exists(models[i])) precache_model(models[i]);
		else
		{
			log_amx("[CS:GO] Molotov file '%s' not exist. Skipped!", models[i]);

			failed = true;
		}
	}

	new filePath[64];

	for (i = 0; i < sizeof sounds; i++) {
		formatex(filePath, charsmax(filePath), "sound\%s", sounds[i]);

		if (file_exists(filePath)) precache_sound(sounds[i]);
		else {
			log_amx("[CS:GO] Molotov file '%s' not exist. Skipped!", sounds[i]);

			failed = true;
		}
	}

	if (failed) set_fail_state("[CS:GO] Not all molotov files were precached. Check logs!");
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
}

stock GetHEGrenadeAmmo(id)
	return get_pdata_int(id, OFFSET_AMMO + AMMOID_HEGRENADE, OFFSET_PLAYER_LINUX);

stock SetHEGrenadeAmmo(id, amount)
	set_pdata_int(id, OFFSET_AMMO + AMMOID_HEGRENADE, amount, OFFSET_PLAYER_LINUX);

stock bool:IsMolotovSelected(id)
{
	if (!g_bHasMolotov[id])
		return false;

	if (!g_bHasHE[id])
		return true;

	return g_bSelectMolotov[id];
}

stock ApplyGrenadeViewModel(id)
{
	if (IsMolotovSelected(id))
	{
		set_pev(id, pev_viewmodel2, models[ViewModel]);
		set_pev(id, pev_weaponmodel2, models[PlayerModel]);
	}
	else
	{
		set_pev(id, pev_viewmodel2, heViewModel);
		set_pev(id, pev_weaponmodel2, hePlayerModel);
	}
}

stock RefreshActiveGrenadeView(id)
{
	if (!is_user_alive(id))
		return;

	new ent = get_pdata_cbase(id, OFFSET_ACTIVE_ITEM, OFFSET_PLAYER_LINUX);

	if (ent <= 0 || !pev_valid(ent) || weapon_entity(ent) != CSW_HEGRENADE)
		return;

	ApplyGrenadeViewModel(id);
}

stock SyncNadeState(id)
{
	if (!is_user_connected(id) || !pev_valid(id) || !is_user_alive(id))
		return;

	new hasEntity = user_has_weapon(id, CSW_HEGRENADE);
	new ammo = GetHEGrenadeAmmo(id);

	if (!hasEntity || ammo <= 0)
	{
		g_bHasMolotov[id] = false;
		g_bHasHE[id] = false;
		g_bSelectMolotov[id] = false;
		g_bThrowMolotov[id] = false;
		g_bThrowIntent[id] = false;
		return;
	}

	// Spoljno dobijen HE (VIP, pickup, bot autobuy) nije prosao kroz nase
	// buy funkcije - prepoznaj ga kao HE.
	if (!g_bHasMolotov[id] && !g_bHasHE[id])
	{
		g_bHasHE[id] = true;
		g_bSelectMolotov[id] = false;
	}

	// Ako se broj ammo-a i zastavice razisli, zadrzi tip koji je selektovan.
	if (ammo == 1 && g_bHasMolotov[id] && g_bHasHE[id])
	{
		if (g_bSelectMolotov[id])
			g_bHasHE[id] = false;
		else
			g_bHasMolotov[id] = false;
	}

	if (g_bSelectMolotov[id] && !g_bHasMolotov[id])
		g_bSelectMolotov[id] = false;

	if (!g_bSelectMolotov[id] && !g_bHasHE[id] && g_bHasMolotov[id])
		g_bSelectMolotov[id] = true;
}

stock bool:CanBuyNade(id)
{
	if (!is_user_connected(id) || !pev_valid(id) || !is_user_alive(id))
		return false;

	if (get_cvar_num("csgo_mode") != 0)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Kupovina granata je dostupna samo u Classic rezimu.");
		return false;
	}

	if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Kupovina je trenutno iskljucena.");
		return false;
	}

	if (!cs_get_user_buyzone(id))
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Moras biti u buy zoni.");
		return false;
	}

	new Float:cvarBuyTime = get_cvar_float("mp_buytime");

	if (cvarBuyTime != -1.0 && !(get_gametime() < gameTime + cvarBuyTime * 60.0))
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

stock PurchaseMolotov(id, bool:silent = false)
{
	if (!molotovEnabled)
		return 0;

	if (!CanBuyNade(id))
		return 0;

	SyncNadeState(id);

	if (g_bHasMolotov[id])
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Vec imas Molotov.");
		return 0;
	}

	new money = cs_get_user_money(id);
	new price = molotovPrice;

	if (money < price)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Nemas dovoljno novca: potrebno ^3$%d^1, imas ^3$%d^1.", price, money);
		return 0;
	}

	cs_set_user_money(id, money - price, 1);

	// Ako vec ima HE entitet, samo povecaj ammo sa 1 na 2.
	if (g_bHasHE[id] && user_has_weapon(id, CSW_HEGRENADE))
	{
		g_bHasMolotov[id] = true;
		SetHEGrenadeAmmo(id, 2);
	}
	else
	{
		// Zastavice postavi PRE give_item: Deploy hook moze da se izvrsi
		// sinhrono tokom dodavanja oruzja i inace bi Molotov prepoznao kao HE.
		g_bHasHE[id] = false;
		g_bHasMolotov[id] = true;
		g_bSelectMolotov[id] = true;

		give_item(id, molotovWeaponName);
		SetHEGrenadeAmmo(id, 1);
	}

	// Ako je ranije imao samo HE, zadrzi HE kao izabran (R menja na Molotov);
	// ako je kupio Molotov prvi, on je automatski izabran.
	if (!g_bHasHE[id])
		g_bSelectMolotov[id] = true;

	RefreshActiveGrenadeView(id);
	NotifyMolotovSelectedChanged(id);
	emit_sound(id, CHAN_AUTO, "items/9mmclip1.wav", VOL_NORM, ATTN_NORM, 0, PITCH_NORM);

	if (!silent)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Kupljeno: ^3Molotov^1 ($%d).", price);

		if (g_bHasHE[id])
			client_print_color(id, print_chat, "^4[CS:GO]^1 Imas HE i Molotov - dok drzis granatu pritisni ^3R^1 da zamenis.");
		else
			client_print_color(id, print_chat, "^4[CS:GO]^1 Savet: dok drzis granatu, ^3R^1 menja HE/Molotov ako imas oba.");
	}

	return 1;
}

stock PurchaseHE(id, bool:silent = false)
{
	if (!CanBuyNade(id))
		return 0;

	SyncNadeState(id);

	if (g_bHasHE[id])
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Vec imas HE granatu.");
		return 0;
	}

	new money = cs_get_user_money(id);
	new price = HE_PRICE;

	if (money < price)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Nemas dovoljno novca: potrebno ^3$%d^1, imas ^3$%d^1.", price, money);
		return 0;
	}

	cs_set_user_money(id, money - price, 1);

	if (g_bHasMolotov[id] && user_has_weapon(id, CSW_HEGRENADE))
	{
		g_bHasHE[id] = true;
		SetHEGrenadeAmmo(id, 2);
	}
	else
	{
		// Zastavice pre give_item (isti razlog kao kod Molotova).
		g_bHasMolotov[id] = false;
		g_bHasHE[id] = true;
		g_bSelectMolotov[id] = false;

		give_item(id, molotovWeaponName);
		SetHEGrenadeAmmo(id, 1);
	}

	g_bHasHE[id] = true;

	if (!g_bHasMolotov[id])
		g_bSelectMolotov[id] = false;

	RefreshActiveGrenadeView(id);
	NotifyMolotovSelectedChanged(id);
	emit_sound(id, CHAN_AUTO, "items/9mmclip1.wav", VOL_NORM, ATTN_NORM, 0, PITCH_NORM);

	if (!silent)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Kupljeno: ^3HE granata^1 ($%d).", price);

		if (g_bHasMolotov[id])
			client_print_color(id, print_chat, "^4[CS:GO]^1 Imas HE i Molotov - dok drzis granatu pritisni ^3R^1 da zamenis.");
	}

	return 1;
}

public client_putinserver(id)
{
	g_bHasMolotov[id] = false;
	g_bHasHE[id] = false;
	g_bSelectMolotov[id] = false;
	g_bThrowMolotov[id] = false;
	g_bThrowIntent[id] = false;
	g_iLastButtons[id] = 0;
	remove_task(id + TASK_GRENADE_VIEW);
}

public client_disconnected(id)
{
	g_bHasMolotov[id] = false;
	g_bHasHE[id] = false;
	g_bSelectMolotov[id] = false;
	g_bThrowMolotov[id] = false;
	g_bThrowIntent[id] = false;
	g_iLastButtons[id] = 0;
	remove_task(id + TASK_GRENADE_VIEW);

	remove_molotovs(id);
	remove_fires(id);

	fireDamageTime[id] = 0.0;
}

public buy_molotov(id)
{
	PurchaseMolotov(id, false);
	return PLUGIN_HANDLED;
}

public event_deathmsg()
{
	new victim = read_data(2);

	if (victim >= 1 && victim <= MAX_PLAYERS)
	{
		g_bHasMolotov[victim] = false;
		g_bHasHE[victim] = false;
		g_bSelectMolotov[victim] = false;
		g_bThrowMolotov[victim] = false;
		g_bThrowIntent[victim] = false;
		remove_task(victim + TASK_GRENADE_VIEW);
	}
}

public event_new_round()
{
	gameTime = get_gametime();

	for (new i = 1; i <= MAX_PLAYERS; i++)
	{
		g_bHasMolotov[i] = false;
		g_bHasHE[i] = false;
		g_bSelectMolotov[i] = false;
		g_bThrowMolotov[i] = false;
		g_bThrowIntent[i] = false;
		remove_task(i + TASK_GRENADE_VIEW);
	}

	if (!molotovEnabled) return PLUGIN_CONTINUE;

	remove_molotovs();
	remove_fires();

	return PLUGIN_CONTINUE;
}

public event_round_end()
{
	remove_molotovs();
	remove_fires();

	for (new i; i <= MAX_PLAYERS; i++) fireDamageTime[i] = 0.0;

	return PLUGIN_CONTINUE;
}

public plugin_end()
{
	remove_molotovs();
	remove_fires();
}

public molotov_deploy_model(weapon)
{
	if (pev_valid(weapon) != VALID_PDATA) return HAM_IGNORED;

	new id = get_pdata_cbase(weapon, OFFSET_PLAYER, OFFSET_ITEM_LINUX);

	if (!pev_valid(id) || !is_user_alive(id)) return HAM_IGNORED;

	SyncNadeState(id);
	ApplyGrenadeViewModel(id);

	return HAM_IGNORED;
}

// Zapamti koji se tip granate (HE ili Molotov) trenutno baca. Engine
// weapon_hegrenade entitet je zajednicki za oba tipa.
public molotov_primary_attack(weapon)
{
	if (pev_valid(weapon) != VALID_PDATA) return HAM_IGNORED;

	new id = get_pdata_cbase(weapon, OFFSET_PLAYER, OFFSET_ITEM_LINUX);

	if (!pev_valid(id) || !is_user_alive(id)) return HAM_IGNORED;

	SyncNadeState(id);

	if (GetHEGrenadeAmmo(id) <= 0)
	{
		g_bThrowMolotov[id] = false;
		return HAM_IGNORED;
	}

	g_bThrowMolotov[id] = IsMolotovSelected(id);
	g_bThrowIntent[id] = true;

	return HAM_IGNORED;
}

// Toggle HE <-> Molotov dok igrac drzi granatu i ima oba tipa (R / reload).
public FwdCmdStart(id, uc_handle, seed)
{
	new buttons = get_uc(uc_handle, UC_Buttons);
	new oldButtons = g_iLastButtons[id];
	g_iLastButtons[id] = buttons;

	if (!(buttons & IN_RELOAD) || (oldButtons & IN_RELOAD))
		return FMRES_IGNORED;

	if (!is_user_alive(id))
		return FMRES_IGNORED;

	SyncNadeState(id);

	if (!g_bHasMolotov[id] || !g_bHasHE[id])
		return FMRES_IGNORED;

	new ent = get_pdata_cbase(id, OFFSET_ACTIVE_ITEM, OFFSET_PLAYER_LINUX);

	if (ent <= 0 || !pev_valid(ent) || weapon_entity(ent) != CSW_HEGRENADE)
		return FMRES_IGNORED;

	g_bSelectMolotov[id] = !g_bSelectMolotov[id];

	ApplyGrenadeViewModel(id);
	NotifyMolotovSelectedChanged(id);

	client_print_color(id, print_chat, "^4[CS:GO]^1 Izabrana granata: ^3%s^1 (R za zamenu).",
		g_bSelectMolotov[id] ? "Molotov" : "HE");

	return FMRES_IGNORED;
}

public TaskRefreshGrenadeView(taskid)
{
	new id = taskid - TASK_GRENADE_VIEW;

	if (!is_user_alive(id))
		return;

	SyncNadeState(id);
	RefreshActiveGrenadeView(id);
	NotifyMolotovSelectedChanged(id);
}

public set_model(ent, model[])
{
	if (!pev_valid(ent)) return FMRES_IGNORED;

	static className[9];

	pev(ent, pev_classname, className, charsmax(className));

	if (!equal(className, "grenade") || containi(model, "hegrenade") == -1) return FMRES_IGNORED;

	new id = pev(ent, pev_owner);

	if (!is_user_connected(id) || !pev_valid(id)) return FMRES_IGNORED;

	// Ako Hook PrimaryAttack nije stigao (npr. direktan execute), padni na
	// trenutno selektovani tip.
	new bool:throwMolotov = molotovEnabled && (g_bThrowIntent[id] ? g_bThrowMolotov[id] : IsMolotovSelected(id));
	g_bThrowIntent[id] = false;
	g_bLastThrowMolotov[id] = throwMolotov;

	// HE granata (ili spoljni throw bez naseg molotov stanja): samo skini HE.
	if (!throwMolotov)
	{
		if (g_bHasHE[id])
		{
			g_bHasHE[id] = false;

			if (g_bHasMolotov[id])
			{
				g_bSelectMolotov[id] = true;
				set_task(0.75, "TaskRefreshGrenadeView", id + TASK_GRENADE_VIEW);
			}
			else
			{
				g_bSelectMolotov[id] = false;
			}
		}

		return FMRES_IGNORED;
	}

	// Bacen je Molotov: skini ga iz inventara i pretvori letecu granatu.
	g_bThrowMolotov[id] = false;
	g_bHasMolotov[id] = false;

	if (g_bHasHE[id])
	{
		g_bSelectMolotov[id] = false;
		set_task(0.75, "TaskRefreshGrenadeView", id + TASK_GRENADE_VIEW);
	}
	else
	{
		g_bSelectMolotov[id] = false;
	}

	set_pev(ent, pev_dmgtime, 9999.0);
	set_pev(ent, pev_team, get_user_team(id));

	engfunc(EngFunc_SetModel, ent, models[WorldModel]);

	return FMRES_SUPERCEDE;
}

public sound_emit(ent, channel, sample[])
{
	if (!equal(sample[8], "he_bounce", 9) || !pev_valid(ent)) return FMRES_IGNORED;

	static modelName[64];

	pev(ent, pev_model, modelName, charsmax(modelName));

	if (contain(modelName, models[WorldModel]) != -1) {
		emit_sound(ent, CHAN_AUTO, "debris/glass2.wav", VOL_NORM, ATTN_STATIC, 0, PITCH_LOW);

		set_pev(ent, pev_velocity, {0.0, 0.0, 0.0});

		molotov_explode(ent);

		return FMRES_SUPERCEDE;
	}

	if (contain(modelName, models[WorldModelBroken]) != -1) {
		return FMRES_SUPERCEDE;
	}

	return FMRES_IGNORED;
}

stock molotov_explode(entMolotov)
{
	new owner = pev(entMolotov, pev_owner);

	if (!pev_valid(owner)) return;

	new Float:origin[3];

	pev(entMolotov, pev_origin, origin);

	new entFire = engfunc(EngFunc_CreateNamedEntity, engfunc(EngFunc_AllocString, "info_target"));

	set_pev(entFire, pev_classname, molotovFireClassName);
	set_pev(entFire, pev_owner, owner);
	set_pev(entFire, pev_origin, origin);
	set_pev(entFire, pev_nextthink, get_gametime() + 0.1);

	engfunc(EngFunc_SetModel, entMolotov, models[WorldModelBroken]);
	entity_set_int(entMolotov, EV_INT_solid, SOLID_NOT);

	set_pev(entMolotov, pev_classname, molotovClassName);
	set_pev(entMolotov, pev_nextthink, get_gametime() + 0.1);
	set_pev(entMolotov, ENT_FIRE, entFire);
	set_pev(entMolotov, THINK_COUNT, floatround(molotovFireTime / 0.1, floatround_floor) - 1);

	if (extinguish_molotov(entMolotov)) return;

	emit_sound(entMolotov, CHAN_AUTO, sounds[Explode], VOL_NORM, ATTN_NORM, 0, PITCH_NORM);
}

public think_molotov(entMolotov)
{
	new entFire = pev(entMolotov, ENT_FIRE), owner = pev(entMolotov, pev_owner);

	if (!pev_valid(entMolotov) || !pev_valid(entFire) || !pev_valid(owner) || !is_user_connected(owner) || extinguish_molotov(entMolotov)) {
		fire_stop(entMolotov);

		return;
	}

	set_pev(entMolotov, THINK_COUNT, pev(entMolotov, THINK_COUNT) - 1);
	set_pev(entMolotov, pev_nextthink, get_gametime() + 0.1);
	set_pev(entFire, pev_nextthink, get_gametime() + 0.1);

	if (!pev(entMolotov, THINK_COUNT)) {
		fire_stop(entMolotov);

		return;
	}

	if (pev(entMolotov, THINK_COUNT) % 10 == 0) {
		emit_sound(entMolotov, CHAN_AUTO, sounds[Fire], VOL_NORM, ATTN_NORM, 0, PITCH_NORM);
	}

	new Float:origin[3];

	pev(entMolotov, pev_origin, origin);

	random_fire(origin, entFire);

	radius_damage2(pev(entMolotov, pev_owner), pev(entMolotov, pev_team), origin, molotovFireDamage, molotovRadius);
}

public fire_stop(entMolotov)
{
	if (pev_valid(entMolotov)) {
		new entFire = pev(entMolotov, ENT_FIRE);

		if (pev_valid(entFire)) {
			set_pev(entFire, pev_owner, 0);
			set_pev(entFire, pev_flags, pev(entFire, pev_flags) | FL_KILLME);
		}

		set_pev(entMolotov, pev_owner, 0);
		set_pev(entMolotov, pev_flags, pev(entMolotov, pev_flags) | FL_KILLME);
	}
}

stock radius_damage2(attacker, team, Float:origin[3], Float:damage, Float:range)
{
	new Float:tickTime = get_gametime(), Float:tempOrigin[3], Float:distance, Float:tempDamange;

	for (new i = 1; i <= MAX_PLAYERS; i++) {
		// Custom (Gl): koristi TRENUTNI tim napadača (igrac je možda promenio
		// tim od bacanja) — store-ovani `team` je zastareo.
		if (!is_user_alive(i) || (attacker != i && get_user_team(attacker) == get_user_team(i))) continue;

		pev(i, pev_origin, tempOrigin);

		distance = get_distance_f(origin, tempOrigin);

		if (distance > range) continue;

		if (tickTime - fireDamageTime[i] < FIRE_DAMAGE_TICK) continue;

		fireDamageTime[i] = tickTime;

		tempDamange = damage;

		if (pev(i, pev_health) <= tempDamange) kill(attacker, i, team);
		else fm_fakedamage(i, molotovClassName, tempDamange, DMG_BURN);
	}
}

stock extinguish_molotov(entMolotov)
{
	new entFire = pev(entMolotov, ENT_FIRE), owner = pev(entMolotov, pev_owner);

	if (!pev_valid(entMolotov) || !pev_valid(entFire) || !pev_valid(owner) || !is_user_connected(owner)) {
		fire_stop(entMolotov);

		return true;
	}

	static entList[16];

	new foundGrenades = find_sphere_class(entMolotov, "grenade", molotovRadius * 0.75, entList, charsmax(entList));

	for (new i = 0; i < foundGrenades; i++) {
		new entSmoke = entList[i];

		if (!pev_valid(entSmoke) || !grenade_is_smoke(entSmoke)) continue;

		new Float:velocity[3], Float:origin[3], Float:dmgTime;

		velocity[0] = 0.0;
		velocity[1] = 0.0;
		velocity[2] = 0.0;

		entity_set_vector(entSmoke, EV_VEC_velocity, velocity);
		entity_get_vector(entSmoke, EV_VEC_origin, origin);

		origin[2] -= distance_to_floor(origin);

		entity_set_origin(entSmoke, origin);

		pev(entSmoke, pev_dmgtime, dmgTime);

		set_pev(entSmoke, pev_dmgtime, floatmax(0.0, dmgTime - 3.0));
		set_pev(entSmoke, pev_velocity, {0.0, 0.0, 0.0});

		emit_sound(entSmoke, CHAN_AUTO, sounds[Extinguish], VOL_NORM, ATTN_NORM, 0, PITCH_NORM);

		fire_stop(entMolotov);

		return true;
	}

	return false;
}

stock random_fire(Float:temp[3], ent)
{
	new range, origin[3], source[3], counter, i;

	FVecIVec(temp, source);

	range = floatround(molotovRadius);

	for (i = 1; i <= 5; i++) {
		counter = 1;

		origin[0] = source[0] + random_num(-range, range);
		origin[1] = source[1] + random_num(-range, range);
		origin[2] = source[2];
		origin[2] = ground_z(origin, ent);

		while (get_distance(origin, source) > range) {
			origin[0] = source[0] + random_num(-range, range);
			origin[1] = source[1] + random_num(-range, range);
			origin[2] = source[2];

			if (++counter >= 10) origin[2] = ground_z(origin, ent, 1);
			else origin[2] = ground_z(origin, ent);
		}

		new random = random_num(5, 15);

		message_begin(MSG_BROADCAST, SVC_TEMPENTITY);
		write_byte(TE_SPRITE);
		write_coord(origin[0]);
		write_coord(origin[1]);
		write_coord(origin[2] + random * 5);
		write_short(fireSprite);
		write_byte(random);
		write_byte(100);
		message_end();
	}

	message_begin(MSG_BROADCAST, SVC_TEMPENTITY);
	write_byte(TE_SMOKE);
	write_coord(origin[0]);
	write_coord(origin[1]);
	write_coord(origin[2] + 120);
	write_short(smokeSprite[random_num(0, 1)]);
	write_byte(random_num(10, 30));
	write_byte(random_num(10, 20));
	message_end();
}

stock kill(killer, victim, team)
{
	if (!pev_valid(killer) || !pev_valid(victim) || !is_user_connected(killer) || !is_user_alive(victim)) return;

	static msgDeathMsg;

	if (!msgDeathMsg) msgDeathMsg = get_user_msgid("DeathMsg");

	message_begin(MSG_ALL, msgDeathMsg, {0,0,0}, 0);
	write_byte(killer);
	write_byte(victim);
	write_byte(0);
	write_string(molotovClassName);
	message_end();

	new msgBlock = get_msg_block(msgDeathMsg);

	set_msg_block(msgDeathMsg, BLOCK_ONCE);

	new killerFrags = get_user_frags(killer),
		victimFrags = get_user_frags(victim);

	if (killer != victim) fm_set_user_frags(victim, victimFrags + 1);

	if (team != get_user_team(victim)) killerFrags++;
	else killerFrags--;

	fm_set_user_frags(killer, killerFrags);

	user_kill(victim, 0);
	set_msg_block(msgDeathMsg, msgBlock);

	new victimName[32], victimAuth[35], victimTeam[32];

	get_user_name(victim, victimName, charsmax(victimName));
	get_user_authid(victim, victimAuth, charsmax(victimAuth));
	get_user_team(victim, victimTeam, charsmax(victimTeam));

	if (killer == victim) {
		log_message("^"%s<%d><%s><%s>^" committed suicide with ^"molotov^"", victimName, get_user_userid(victim), victimAuth, victimTeam);
	} else if (is_user_connected(killer)) {
		new killerName[32], killerAuth[35], killerTeam[32];

		get_user_name(killer, killerName, charsmax(killerName));
		get_user_authid(killer, killerAuth, charsmax(killerAuth));
		get_user_team(killer, killerTeam, charsmax(killerTeam));

		log_message("^"%s<%d><%s><%s>^" killed ^"%s<%d><%s><%s>^" with ^"molotov^"", killerName, get_user_userid(killer), killerAuth, killerTeam, victimName, get_user_userid(victim), victimAuth, victimTeam);
	}

	if (killer != victim) {
		new money = cs_get_user_money(killer) + 300;

		cs_set_user_money(killer, money > 16000 ? 16000 : money);
	}

	static msgScoreInfo;

	if (!msgScoreInfo) msgScoreInfo = get_user_msgid("ScoreInfo");

	message_begin(MSG_ALL, msgScoreInfo);
	write_byte(killer);
	write_short(killerFrags);
	write_short(get_user_deaths(killer));
	write_short(0);
	write_short(team);
	message_end();
}

stock ground_z(origin[3], ent, skip = 0, recursion = 0)
{
	origin[2] += random_num(5, 80);

	if (!pev_valid(ent)) return origin[2];

	new Float:tempOrigin[3];

	IVecFVec(origin, tempOrigin);
	set_pev(ent, pev_origin, tempOrigin);
	engfunc(EngFunc_DropToFloor, ent);

	if (!skip && !engfunc(EngFunc_EntIsOnFloor, ent)) {
		if (recursion >= 10) skip = 1;

		return ground_z(origin, ent, skip, ++recursion);
	}

	pev(ent, pev_origin, tempOrigin);

	return floatround(tempOrigin[2]);
}

stock grenade_is_smoke(ent)
{
	if (!pev_valid(ent)) return false;

	new entModel[64];

	pev(ent, pev_model, entModel, charsmax(entModel));

	if (contain(entModel, "smokegrenade") != -1) return true;

	return false;
}

stock remove_molotovs(id = 0)
{
	new ent = find_ent_by_class(0, molotovClassName);

	while (ent > 0) {
		if (!id || (id && pev(ent, pev_owner) == id)) {
			fire_stop(ent);
		}

		ent = find_ent_by_class(ent, molotovClassName);
	}
}

stock remove_fires(id = 0)
{
	new ent = find_ent_by_class(0, molotovFireClassName), entList[32], entCount;

	while (ent > 0 && entCount < sizeof entList) {
		if (pev_valid(ent) && (!id || (id && pev(ent, pev_owner) == id))) entList[entCount++] = ent;

		ent = find_ent_by_class(ent, molotovFireClassName);
	}

	for (new i = 0; i < entCount; i++) {
		if (pev_valid(entList[i])) {
			set_pev(entList[i], pev_owner, 0);
			set_pev(entList[i], pev_nextthink, 0.0);

			remove_entity(entList[i]);
		}
	}
}

stock Float:distance_to_floor(Float:start[3], ignoremonsters = 1)
{
	new Float:dest[3], Float:end[3];

	dest[0] = start[0];
	dest[1] = start[1];
	dest[2] = -8191.0;

	engfunc(EngFunc_TraceLine, start, dest, ignoremonsters, 0, 0);
	get_tr2(0, TR_vecEndPos, end);

	new Float:ret = start[2] - end[2];

	return ret > 0 ? ret : 0.0;
}


public _csgo_get_user_molotov(id)
	return (id >= 1 && id <= MAX_PLAYERS && g_bHasMolotov[id]) ? 1 : 0;

public _csgo_is_molotov_selected(id)
	return (id >= 1 && id <= MAX_PLAYERS && IsMolotovSelected(id)) ? 1 : 0;

// Za callout forward (grenade_throw): vraca 1 ako je ovaj throw Molotov.
// radi i ako forward stigne pre i posle FM_SetModel hooka.
public _csgo_was_molotov_throw(id)
{
	if (id < 1 || id > MAX_PLAYERS)
		return 0;

	if (g_bThrowIntent[id])
		return g_bThrowMolotov[id] ? 1 : 0;

	return g_bLastThrowMolotov[id] ? 1 : 0;
}

public _csgo_buy_molotov(id, silent)
	return PurchaseMolotov(id, silent != 0) ? 1 : 0;

public _csgo_buy_hegrenade(id, silent)
	return PurchaseHE(id, silent != 0) ? 1 : 0;