// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// ===========================================================================
//
// WIP fix za "prelamanje" skinova na akcijama (inspect / fire / reload / deploy).
//
// Kako modeli rade:
//  - MC high-detail viewmodeli imaju skinove kao body submodele (BP0 Weapon/Skins).
//  - Koji skin klijent crta zavisi od body bajta u SVC_WEAPONANIM(anim, body).
//  - csgo_core stavlja skin submodel na PLAYER pev_body (i sada i na weapon
//    pev_body), ali CS 1.6 klijent na pojedinim animacijama ipak prikaze
//    submodel 2 (AK Nightwish, Butterfly Gamma Doppler, AWP Wildfire).
//
// Nalazi (testirano uz screenshotove i logove):
//  1) INSPECT / DEPLOY / IDLE / KNIFE: post-hook na
//     Ham_CS_Weapon_SendWeaponAnim koji ODLOZENO (set_task) ponovo posalje
//     SVC_WEAPONANIM(anim, pev_body) resava problem (prvi inspect je ranije
//     uvek pokazao Nightwish, sada ostaje Bloodsport).
//     Poruka poslata odmah u hooku ne vazi - engine posalje svoju posle nje.
//  2) FIRE (AWP, AK, ...): server ne salje SVC za fire anim (mp.dll AWPFire
//     ne zove SendWeaponAnim; csgo_core salje SVC iz pre-hooka
//     play_weapon_state), ali klijentski event (EV_Fire*) lokalnom igracu
//     upise body=2. Poruka poslata u post-hooku PrimaryAttack (odmah) je
//     i dalje pregasena -> treba resend POSLE klijentskog eventa.
//     U testu je set_task(0.04) stvarno izvrsen ~0.18s kasnije i tada je
//     AWP fire prikazao Medusa umesto Wildfire, ali je animacija restartovana
//     i za brzu paljbu je kasno -> ovo je jos WIP.
//
// Plugin mora da se ucitava POSLE csgo_core (na kraju plugins.ini).

#include <amxmodx>
#include <cstrike>
#include <fakemeta>
#include <hamsandwich>
#include <csgomod>

#define PLUGIN	"CS:GO Skin Anim Fix"
#define VERSION	"1.1-wip"
#define AUTHOR	"CS:GO Classic"

// Kasnjenje za animacije koje idu preko engine SendWeaponAnim
// (deploy, idle, reload, knife slash, inspect...).
#define ANIM_FIX_DELAY	0.03

#define TASK_ANIM_FIX	5000
#define TASK_FIRE_FIX	6000

// Oruzja ciji viewmodel modeli imaju skinove kao body submodele
// (bez C4 i granata - oni nemaju skin submodele).
new const skinWeapons[][] = {
	"weapon_p228", "weapon_scout", "weapon_xm1014", "weapon_mac10", "weapon_aug", "weapon_elite",
	"weapon_fiveseven", "weapon_ump45", "weapon_sg550", "weapon_galil", "weapon_famas", "weapon_usp",
	"weapon_glock18", "weapon_awp", "weapon_mp5navy", "weapon_m249", "weapon_m3", "weapon_m4a1",
	"weapon_tmp", "weapon_g3sg1", "weapon_deagle", "weapon_sg552", "weapon_ak47", "weapon_knife",
	"weapon_p90"
};

#define WPNSTATE_USP_SILENCED		(1<<0)
#define WPNSTATE_GLOCK18_BURST_MODE	(1<<1)
#define WPNSTATE_M4A1_SILENCED		(1<<2)
#define WPNSTATE_ELITE_LEFT			(1<<3)
#define WPNSTATE_FAMAS_BURST_MODE	(1<<4)

// Animation index koji csgo_core salje pri pucanju (play_weapon_state).
new const fireAnims[CSW_P90 + 1] = {
	0,		// 0  none
	2,		// 1  p228
	0,		// 2  (unused glock)
	1,		// 3  scout
	0,		// 4  hegrenade
	2,		// 5  xm1014
	0,		// 6  c4
	3,		// 7  mac10
	3,		// 8  aug
	0,		// 9  smokegrenade
	12,		// 10 elite
	1,		// 11 fiveseven
	4,		// 12 ump45
	1,		// 13 sg550
	5,		// 14 galil
	3,		// 15 famas
	11,		// 16 usp
	5,		// 17 glock18
	2,		// 18 awp
	3,		// 19 mp5navy
	2,		// 20 m249
	2,		// 21 m3
	10,		// 22 m4a1
	5,		// 23 tmp
	1,		// 24 g3sg1
	0,		// 25 flashbang
	2,		// 26 deagle
	4,		// 27 sg552
	3,		// 28 ak47
	0,		// 29 knife
	3		// 30 p90
};

new g_fixAnim[33], g_fixBody[33];
new g_fireAnim[33], g_fireBody[33];

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	for (new i; i < sizeof skinWeapons; i++) {
		RegisterHam(Ham_CS_Weapon_SendWeaponAnim, skinWeapons[i], "skin_send_weapon_anim_post", 1);

		if (!equal(skinWeapons[i], "weapon_knife")) {
			RegisterHam(Ham_Weapon_PrimaryAttack, skinWeapons[i], "skin_primary_attack_pre");
		}
	}
}

// Odlozeni SVC za animacije koje idu preko engine SendWeaponAnim
// (deploy, idle, reload, knife slash, inspect...).
public anim_fix_resend(taskid)
{
	new id = taskid - TASK_ANIM_FIX;

	if (!is_user_connected(id) || !is_user_alive(id)) return;

	message_begin(MSG_ONE, SVC_WEAPONANIM, _, id);
	write_byte(g_fixAnim[id]);
	write_byte(g_fixBody[id]);
	message_end();
}

// Odlozeni SVC za pucanje (WIP): klijentski event lokalnom igracu upise
// body=2, pa ovim vracamo pravi skin submodel uz istu fire animaciju.
public fire_fix_resend(taskid)
{
	new id = taskid - TASK_FIRE_FIX;

	if (!is_user_connected(id) || !is_user_alive(id)) return;

	message_begin(MSG_ONE, SVC_WEAPONANIM, _, id);
	write_byte(g_fireAnim[id]);
	write_byte(g_fireBody[id]);
	message_end();
}

public skin_send_weapon_anim_post(weapon, animation, skipLocal)
{
	if (pev_valid(weapon) != VALID_PDATA) return HAM_IGNORED;

	new id = get_pdata_cbase(weapon, OFFSET_PLAYER, OFFSET_ITEM_LINUX);

	if (!pev_valid(id) || !is_user_alive(id)) return HAM_IGNORED;

	// Zeus ima svoj viewmodel (bez skin submodela), ne diraj njegov body.
	if (weapon_entity(weapon) == CSW_P228 && csgo_get_user_zeus(id)) return HAM_IGNORED;

	g_fixAnim[id] = animation;
	g_fixBody[id] = pev(id, pev_body);
	set_task(ANIM_FIX_DELAY, "anim_fix_resend", id + TASK_ANIM_FIX);

	return HAM_IGNORED;
}

public skin_primary_attack_pre(ent)
{
	if (pev_valid(ent) != VALID_PDATA) return HAM_IGNORED;

	new id = get_pdata_cbase(ent, OFFSET_PLAYER, OFFSET_ITEM_LINUX);

	if (!pev_valid(id) || !is_user_alive(id)) return HAM_IGNORED;

	new weapon = weapon_entity(ent);

	if (weapon <= 0 || weapon > CSW_P90) return HAM_IGNORED;

	if (weapon == CSW_P228 && csgo_get_user_zeus(id)) return HAM_IGNORED;

	// Ista logika kao csgo_core weapon_shoot_info (burst/silenced varijante).
	new wpnState = get_pdata_int(ent, OFFSET_SILENCER, OFFSET_ITEM_LINUX), anim;

	switch (weapon) {
		case CSW_ELITE: anim = (wpnState & WPNSTATE_ELITE_LEFT) ? 6 : 12;
		case CSW_GLOCK18: anim = (wpnState & WPNSTATE_GLOCK18_BURST_MODE) ? 4 : 5;
		case CSW_FAMAS: anim = (wpnState & WPNSTATE_FAMAS_BURST_MODE) ? 4 : 3;
		case CSW_M4A1: anim = (wpnState & WPNSTATE_M4A1_SILENCED) ? 3 : 10;
		case CSW_USP: anim = (wpnState & WPNSTATE_USP_SILENCED) ? 3 : 11;
		default: anim = fireAnims[weapon];
	}

	if (!anim) return HAM_IGNORED;

	g_fireAnim[id] = anim;
	g_fireBody[id] = pev(id, pev_body);
	set_task(ANIM_FIX_DELAY, "fire_fix_resend", id + TASK_FIRE_FIX);

	return HAM_IGNORED;
}
