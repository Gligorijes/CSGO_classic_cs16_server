// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <sqlx>
#include <csgo_db>
#include <fakemeta>
#include <hamsandwich>
#include <fun>
#include <csgomod>

#define PLUGIN	"CS:GO Accounts"
#define AUTHOR	"O'Zone"

#define TASK_PASSWORD   1945
#define TASK_LOAD       2491

// Custom (Gl): salted, iterated SHA-256 password format:
//   sha256$<iterations>$<salt>$<hex digest>
// Legacy MD5 (32 hex) and legacy plaintext rows are still accepted ONCE and
// migrated to the new format on a successful login.
// Custom (Gl): Increased from 1200 to 10000 for better security (Pawn performance limit)
// Custom (Gl): Salt uses random_num (not crypto-secure) - AMXX limitation
#define PASSWORD_ITERATIONS 10000
#define PASSWORD_MAX_ITER   50000

enum _:playerInfo { STATUS, FAILS, PASSWORD[192], TEMP_PASSWORD[32], NAME[32], SAFE_NAME[64], STEAM_ID[35] };
enum _:status { NOT_REGISTERED, NOT_LOGGED, LOGGED, GUEST };
enum _:queries { UPDATE, INSERT, DELETE };

new const commandAccount[][] = { "say /haslo", "say_team /haslo", "say /password", "say_team /password",
	"say /konto", "say_team /konto", "say /account", "say_team /account", "konto" };

new playerData[MAX_PLAYERS + 1][playerInfo], setinfo[16], Handle:sql, bool:sqlConnected, dataLoaded, saveType,
	autoLogin, accountsEnabled, loginMaxTime, passwordMaxFails, passwordMinLength, blockMovement, steamAutoLogin, forwardResult, loginForward, registerForward;
new Float:g_lastLoginNotice[MAX_PLAYERS + 1];

// Custom (Gl): generacija sesije po slotu — stari async account callbackovi
// ne smeju da upisu status u slot koji je u medjuvremenu preuzeo drugi igrac.
new playerSession[MAX_PLAYERS + 1];

public plugin_init()
{
	register_plugin(PLUGIN, VERSION, AUTHOR);

	for (new i; i < sizeof commandAccount; i++) register_clcmd(commandAccount[i], "account_menu");

	bind_pcvar_num(get_cvar_pointer("csgo_save_type"), saveType);
	bind_pcvar_num(create_cvar("csgo_accounts_enabled", "1"), accountsEnabled);
	bind_pcvar_num(create_cvar("csgo_accounts_login_max_time", "60"), loginMaxTime);
	bind_pcvar_num(create_cvar("csgo_accounts_password_max_fails", "3"), passwordMaxFails);
	bind_pcvar_num(create_cvar("csgo_accounts_password_min_length", "5"), passwordMinLength);
	bind_pcvar_num(create_cvar("csgo_accounts_block_movement", "1"), blockMovement);
	bind_pcvar_string(create_cvar("csgo_accounts_setinfo", "csgopass"), setinfo, charsmax(setinfo));
	// Custom (Gl): Steam auto-login bypass je ISKLJUCEN po defaultu; lozinka
	// je obavezna. Cvar ostaje radi kompatibilnosti starih configa.
	bind_pcvar_num(create_cvar("csgo_accounts_steam_autologin", "0"), steamAutoLogin);

	register_clcmd("ENTER_YOUR_PASSWORD", "login_account");
	register_clcmd("ENTER_SELECTED_PASSWORD", "register_step_one");
	register_clcmd("REPEAT_SELECTED_PASSWORD", "register_step_two");
	register_clcmd("ENTER_CURRENT_PASSWORD", "change_step_one");
	register_clcmd("ENTER_NEW_PASSWORD", "change_step_two");
	register_clcmd("REPEAT_NEW_PASSWORD", "change_step_three");
	register_clcmd("ENTER_YOUR_CURRENT_PASSWORD", "delete_account");

	RegisterHam(Ham_Spawn, "player", "player_spawn", 1);
	RegisterHam(Ham_CS_Player_ResetMaxSpeed, "player", "block_movement", 1);

	loginForward = CreateMultiForward("csgo_user_login", ET_IGNORE, FP_CELL);
	registerForward = CreateMultiForward("csgo_user_register", ET_IGNORE, FP_CELL);
}

public plugin_natives()
	register_native("csgo_check_account", "_csgo_check_account", 1);


#include "modules/accounts/crypto.inl"
#include "modules/accounts/auth.inl"
#include "modules/accounts/persistence.inl"
