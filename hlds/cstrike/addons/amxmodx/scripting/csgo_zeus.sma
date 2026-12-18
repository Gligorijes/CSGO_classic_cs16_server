// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta_util>
#include <hamsandwich>
#include <fun>
#include <engine>
#include <cstrike>
#include <csgomod>

#define PLUGIN  "CS:GO Zeus"
#define AUTHOR  "wopox1337 & O'Zone"

#define ZEUS_DISTANCE 230

enum { ViewModel, PlayerModel, WorldModel }
new const models[][] = {
	"models/csgo_hd/zeus/v_zeus.mdl",
	"models/csgo_hd/zeus/p_zeus.mdl",
	"models/csgo_hd/zeus/w_zeus.mdl"
}

enum { Deploy, Hit, Shoot }
new const sounds[][] = {
	"weapons/zeus_deploy.wav",
	"weapons/zeus_hit.wav",
	"weapons/zeus_hitwall.wav"
}

new const zeusWeaponName[] = "weapon_p228";
new const beamSprite[] = "sprites/laserbeam.spr";
new const worldModel[] = "models/w_p228.mdl";

new const commandBuy[][] = { "say /zeus", "say_team /zeus", "say /z", "say_team /z", "zeus" };

new Float:gameTime, zeus, zeusEnabled, zeusPrice, mapBuyBlock, boltSprite;

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	for (new i; i < sizeof commandBuy; i++) register_clcmd(commandBuy[i], "buy_zeus");

	bind_pcvar_num(create_cvar("csgo_zeus_enabled", "1"), zeusEnabled);
	bind_pcvar_num(create_cvar("csgo_zeus_price", "300"), zeusPrice);

	RegisterHam(Ham_Item_AttachToPlayer, zeusWeaponName, "weapon_attach_to_player", 1);
	RegisterHam(Ham_Item_Deploy, zeusWeaponName, "weapon_item_deploy", 1);
	RegisterHam(Ham_Weapon_PrimaryAttack, zeusWeaponName, "weapon_primary_attack", 0);
	RegisterHam(Ham_CS_Item_CanDrop, zeusWeaponName, "weapon_item_can_drop", 0);

	register_forward(FM_SetModel, "set_model", 0);
	register_forward(FM_KeyValue, "key_value", 1);

	register_event("DeathMsg", "event_deathmsg", "a", "2>0");
	register_event("HLTV", "event_new_round", "a", "1=0", "2=0");
}

public plugin_natives()
{
	register_native("csgo_get_user_zeus", "_csgo_get_user_zeus", 1);
	register_native("csgo_buy_zeus", "_csgo_buy_zeus", 1);
}

public plugin_precache()
{
	// Custom (Gl): laserbeam.spr ne postoji u ovom buildu; fallback da se
	// ne salje model index 0.
	if (file_exists(beamSprite))
		boltSprite = precache_model(beamSprite);
	else
		boltSprite = precache_model("sprites/flame.spr");

	precache_sound("items/9mmclip1.wav");

	new i, bWasFail;

	for (i = 0; i < sizeof models; i++) {
		if (file_exists(models[i])) precache_model(models[i]);
		else {
			log_amx("[CS:GO] Zeus file '%s' not exist. Skipped!", models[i]);

			bWasFail = true;
		}
	}

	new szFile[64];

	for (i = 0; i < sizeof sounds; i++) {
		formatex(szFile, charsmax(szFile), "sound\%s", sounds[i]);

		if (file_exists(szFile)) precache_sound(sounds[i]);
		else {
			log_amx("[CS:GO] Zeus file '%s' not exist. Skipped!", sounds[i]);

			bWasFail = true;
		}
	}

	if (bWasFail) set_fail_state("[CS:GO] Not all zeus files were precached. Check logs!");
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

public client_putinserver(id)
	rem_bit(id, zeus);

public client_disconnected(id)
	rem_bit(id, zeus);

stock PurchaseZeus(id, bool:silent = false)
{
	if (!zeusEnabled || !is_user_connected(id) || !pev_valid(id) || !is_user_alive(id))
		return 0;

	if (get_cvar_num("csgo_mode") != 0)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Kupovina Zeusa je dostupna samo u Classic rezimu.");
		return 0;
	}

	if (get_cvar_num("csgo_match_warmup_active") || get_cvar_num("csgo_round_knife_active"))
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Kupovina je trenutno iskljucena.");
		return 0;
	}

	if (!cs_get_user_buyzone(id))
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Moras biti u buy zoni.");
		return 0;
	}

	new Float:cvarBuyTime = get_cvar_float("mp_buytime");

	if (cvarBuyTime != -1.0 && !(get_gametime() < gameTime + cvarBuyTime * 60.0))
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Vreme za kupovinu je isteklo.");
		return 0;
	}

	if ((mapBuyBlock == 1 && cs_get_user_team(id) == CS_TEAM_CT) ||
		(mapBuyBlock == 2 && cs_get_user_team(id) == CS_TEAM_T) ||
		mapBuyBlock == 3)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Na ovoj mapi tvoj tim ne moze da kupuje.");
		return 0;
	}

	if (get_bit(id, zeus) && user_has_weapon(id, CSW_P228))
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Vec imas Zeus.");
		return 0;
	}

	// Stale bit bez entiteta (npr. posle stripa) ne sme da blokira kupovinu.
	rem_bit(id, zeus);

	new money = cs_get_user_money(id);

	if (money < zeusPrice)
	{
		client_print_color(id, print_chat, "^4[CS:GO]^1 Nemas dovoljno novca: potrebno ^3$%d^1, imas ^3$%d^1.", zeusPrice, money);
		return 0;
	}

	// Zeus deli weapon_p228 entitet sa P228 pistoljem; ako igrac vec ima
	// P228, zameni ga Zeusom da ne bi ostao zaglavljen obican P228.
	if (user_has_weapon(id, CSW_P228))
		ham_strip_weapon(id, zeusWeaponName);

	cs_set_user_money(id, money - zeusPrice, 1);

	set_bit(id, zeus);

	fm_give_item(id, zeusWeaponName);

	emit_sound(id, CHAN_AUTO, "items/9mmclip1.wav", VOL_NORM, ATTN_NORM, 0, PITCH_NORM);

	if (!silent)
		client_print_color(id, print_chat, "^4[CS:GO]^1 Kupljeno: ^3Zeus^1 ($%d).", zeusPrice);

	return 1;
}

public buy_zeus(id)
{
	PurchaseZeus(id, false);
	return PLUGIN_HANDLED;
}

public event_deathmsg()
	rem_bit(read_data(2), zeus);

public event_new_round()
{
	// HLTV (pocetak nove runde): ocisti zeus pre spawna da igrac koji je
	// preziveo rundu ne bi dobijao besplatan Zeus svake runde.
	gameTime = get_gametime();

	for (new i = 1; i <= MAX_PLAYERS; i++)
		rem_bit(i, zeus);

	return PLUGIN_CONTINUE;
}

public weapon_attach_to_player(weapon, id)
{
	if (!zeusEnabled || pev_valid(weapon) != VALID_PDATA || pev_valid(id) != VALID_PDATA || !get_bit(id, zeus) || get_pdata_float(weapon, OFFSET_EMPTY_SOUND, OFFSET_ITEM_LINUX)) return;

	set_pdata_int(weapon, OFFSET_CLIP, 1, OFFSET_ITEM_LINUX);
	set_pdata_int(id, OFFSET_CLIENT_CLIP, 0, OFFSET_PLAYER_LINUX);
}

public weapon_item_deploy(weapon)
{
	if (pev_valid(weapon) != VALID_PDATA) return HAM_IGNORED;

	new id = get_pdata_cbase(weapon, OFFSET_PLAYER, OFFSET_ITEM_LINUX);

	if (!zeusEnabled || !pev_valid(id) || !is_user_alive(id) || !get_bit(id, zeus)) return HAM_IGNORED;

	set_pev(id, pev_viewmodel2, models[ViewModel]);
	set_pev(id, pev_weaponmodel2, models[PlayerModel]);

	send_weapon_animation(id, 3);
	emit_sound(weapon, CHAN_WEAPON, sounds[Deploy], VOL_NORM, ATTN_NORM, 0, PITCH_NORM);

	return HAM_IGNORED;
}

public weapon_primary_attack(weapon)
{
	if (pev_valid(weapon) != VALID_PDATA) return HAM_IGNORED;

	new id = get_pdata_cbase(weapon, OFFSET_PLAYER, OFFSET_ITEM_LINUX);

	if (!zeusEnabled || !pev_valid(id) || !is_user_alive(id) || !get_bit(id, zeus)) return HAM_IGNORED;

	rem_bit(id, zeus);

	static any:targetOrigin[3], Float:origin[3], Float:velocity[3], Float:vector[3], end[3];

	new target, body, Float:distance = get_user_aiming(id, target, body);

	entity_get_vector(id, EV_VEC_origin, origin);
	VelocityByAim(id, ZEUS_DISTANCE, velocity);

	xs_vec_add(origin, velocity, vector);
	FVecIVec(origin, end);
	FVecIVec(vector, targetOrigin);

	new bool:blocked;

	if (is_user_alive(target) && distance <= ZEUS_DISTANCE) {
		get_user_origin(target, targetOrigin, 0);

		// Custom (Gl): bez provere zida je zeus pogadjao kroz zidove/vrata
		// (get_user_aiming je čista geometrija, bez trace-a).
		static Float:targetOriginF[3];

		IVecFVec(targetOrigin, targetOriginF);

		engfunc(EngFunc_TraceLine, origin, targetOriginF, IGNORE_MONSTERS, id, 0);

		static Float:fraction;

		get_tr2(0, TR_flFraction, fraction);

		if (fraction < 1.0) {
			// zid između — prazan hit
			emit_sound(id, CHAN_WEAPON, sounds[Shoot], VOL_NORM, ATTN_NORM, 0, PITCH_NORM);

			blocked = true;
		}

		if (!blocked && get_user_team(id) != get_user_team(target)) {
			ExecuteHamB(Ham_TakeDamage, target, 0, id, 999.0, DMG_SHOCK);
		}

		if (!blocked)
			emit_sound(id, CHAN_WEAPON, sounds[Hit], VOL_NORM, ATTN_NORM, 0, PITCH_NORM);
	} else {
		emit_sound(id, CHAN_WEAPON, sounds[Shoot], VOL_NORM, ATTN_NORM, 0, PITCH_NORM);
	}

	create_thunder2(id, targetOrigin);
	create_light(end);
	send_weapon_animation(id, 2);

	ham_strip_weapon(id, zeusWeaponName);

	return HAM_SUPERCEDE;
}

public weapon_item_can_drop(weapon)
{
	if (pev_valid(weapon) != VALID_PDATA) return HAM_IGNORED;

	new id = get_pdata_cbase(weapon, OFFSET_PLAYER, OFFSET_ITEM_LINUX);

	if (!zeusEnabled || !pev_valid(id) || !is_user_alive(id) || !get_bit(id, zeus)) return HAM_IGNORED;

	SetHamReturnInteger(false);

	return HAM_SUPERCEDE;
}

public set_model(ent, model[])
{
	if (!pev_valid(ent) || !zeusEnabled) return FMRES_IGNORED;

	new id = entity_get_edict(ent, EV_ENT_owner);

	if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id) || !get_bit(id, zeus)) return HAM_IGNORED;

	if (equali(model, worldModel)) {
		static className[8];

		pev(ent, pev_classname, className, charsmax(className));

		if (className[0] == 'w' && className[6] == 'b') {
			engfunc(EngFunc_SetModel, ent, models[WorldModel]);

			return FMRES_SUPERCEDE;
		}
	}

	return FMRES_IGNORED;
}

public _csgo_get_user_zeus(id)
	return (id >= 1 && id <= MAX_PLAYERS && get_bit(id, zeus)) ? 1 : 0;

public _csgo_buy_zeus(id, silent)
	return PurchaseZeus(id, silent != 0) ? 1 : 0;

stock send_weapon_animation(const id, const animation)
{
	set_pev(id, pev_weaponanim, animation);

	message_begin(MSG_ONE_UNRELIABLE, SVC_WEAPONANIM, _, id);
	write_byte(animation);
	write_byte(0);
	message_end();
}

stock create_thunder(start[3], end[3])
{
	message_begin(MSG_BROADCAST, SVC_TEMPENTITY);
	write_byte(TE_BEAMPOINTS);
	write_coord(start[0]);
	write_coord(start[1]);
	write_coord(start[2]);
	write_coord(end[0]);
	write_coord(end[1]);
	write_coord(end[2]);
	write_short(boltSprite);
	write_byte(1);
	write_byte(5);
	write_byte(7);
	write_byte(20);
	write_byte(30);
	write_byte(135);
	write_byte(206);
	write_byte(250);
	write_byte(255);
	write_byte(145);
	message_end();
}

stock create_thunder2(start, end[3])
{
	message_begin(MSG_BROADCAST, SVC_TEMPENTITY);
	write_byte(TE_BEAMENTPOINT);
	write_short(start | 0x1000);
	write_coord(end[0]);
	write_coord(end[1]);
	write_coord(end[2]);
	write_short(boltSprite);
	write_byte(1);
	write_byte(30);
	write_byte(5);
	write_byte(2);
	write_byte(20);
	write_byte(135);
	write_byte(206);
	write_byte(250);
	write_byte(200);
	write_byte(200);
	message_end()
}

stock create_light(origin[3])
{
	message_begin(MSG_BROADCAST, SVC_TEMPENTITY);
	write_byte(TE_DLIGHT);
	write_coord(origin[0]);
	write_coord(origin[1]);
	write_coord(origin[2]);
	write_byte(50);
	write_byte(135);
	write_byte(206);
	write_byte(250);
	write_byte(3);
	write_byte(120);
	message_end();
}

stock ham_strip_weapon(id, const weapon[])
{
	if (!equal(weapon, "weapon_", 7)) return 0;

	new weaponId = get_weaponid(weapon);

	if (!weaponId) return 0;

	new ent;

	while ((ent = engfunc(EngFunc_FindEntityByString, ent, "classname", weapon)) && pev(ent, pev_owner) != id) {}

	if (!ent) return 0;

	if (get_user_weapon(id) == weaponId) ExecuteHamB(Ham_Weapon_RetireWeapon, ent);

	if (!ExecuteHamB(Ham_RemovePlayerItem, id, ent)) return 0;

	ExecuteHamB(Ham_Item_Kill, ent);

	set_pev(id, pev_weapons, pev(id, pev_weapons) & ~(1 << weaponId));

	return 1;
}