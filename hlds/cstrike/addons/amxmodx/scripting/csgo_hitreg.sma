// ===========================================================================
// Project owner: Gligorije (STEAM_0:1:609052070)
// CS:GO Classic 1.6 custom server build
// Original upstream authors/credits are preserved below and in register_plugin().
// ===========================================================================

#include <amxmodx>
#include <fakemeta>
#include <hamsandwich>

#define PLUGIN "CS:GO Hit Registration"
#define VERSION "2.2"
#define AUTHOR "Gligorije (custom)"

#define TASK_HITREG_NET 7300

new const g_userInfoKeys[][] = { "cl_lc", "cl_lw" };

new g_pEnabled;
new g_pAutoConfig;
new g_pExInterp;
new g_pHint;
new g_pFpsAuto;

new bool:g_bHinted[MAX_PLAYERS + 1];

public plugin_init()
{
    register_plugin(PLUGIN, VERSION, AUTHOR);

    g_pEnabled = register_cvar("csgo_hitreg_enabled", "1");
    g_pAutoConfig = register_cvar("csgo_hitreg_autoconfig", "1");
    g_pExInterp = register_cvar("csgo_hitreg_ex_interp", "0.01");
    g_pHint = register_cvar("csgo_hitreg_hint", "1");
    // UX: automatski podesi FPS na join-u (gl_vsync 0, fps_override 1, fps_max 999).
    // Ne forsira fps_max 101 - samo otkljucava pun FPS bez vsync-a. Cvar = 0 iskljucuje.
    g_pFpsAuto = register_cvar("csgo_hitreg_fps_autoconfig", "1");

    register_clcmd("say /hitreg", "CmdHitreg", 0, "- prikaz hitreg podesavanja");
    register_clcmd("say_team /hitreg", "CmdHitreg", 0, "- prikaz hitreg podesavanja");
    register_clcmd("hitreg", "CmdHitreg", 0, "- prikaz hitreg podesavanja");
    register_clcmd("csgo_hitreg_status", "CmdHitreg", 0, "- ispis hitreg podesavanja");
    register_clcmd("say /fps", "CmdFps", 0, "- iskljuci klijentski vsync i podesi FPS (opciono)");
    register_clcmd("say_team /fps", "CmdFps");

    // Lag kompenzacija u ReHLDS zahteva cl_lc=1 i cl_lw=1 kod klijenta.
    register_forward(FM_ClientUserInfoChanged, "FwdClientUserInfoChanged", 0);

    RegisterHam(Ham_Spawn, "player", "HamPlayerSpawnPost", 1);

    server_print("[CS:GO Hitreg] v%s init (ReHLDS unlag + klijentski net sync)", VERSION);
}

public plugin_cfg()
{
    new unlag[8], samples[8], maxunlag[8], clampInterp[8], maxUpd[8], maxRate[8];

    get_cvar_string("sv_unlag", unlag, charsmax(unlag));
    get_cvar_string("sv_unlagsamples", samples, charsmax(samples));
    get_cvar_string("sv_maxunlag", maxunlag, charsmax(maxunlag));
    get_cvar_string("sv_rehlds_movecmd_clamp_interp", clampInterp, charsmax(clampInterp));
    get_cvar_string("sv_maxupdaterate", maxUpd, charsmax(maxUpd));
    get_cvar_string("sv_maxrate", maxRate, charsmax(maxRate));

    server_print("[CS:GO Hitreg] unlag=%s samples=%s maxunlag=%s interp_clamp=%s maxupdaterate=%s maxrate=%s",
        unlag, samples, maxunlag, clampInterp, maxUpd, maxRate);

    if (!get_pcvar_num(g_pAutoConfig))
        server_print("[CS:GO Hitreg] autoconfig je OFF - igraci mogu rucno preko say /hitreg.");
}

public client_putinserver(id)
{
    g_bHinted[id] = false;

    if (is_user_bot(id) || is_user_hltv(id))
        return;

    set_task(0.8, "TaskApplyClientNet", id + TASK_HITREG_NET);
}

public client_disconnected(id)
{
    g_bHinted[id] = false;
    remove_task(id + TASK_HITREG_NET);
}

public TaskApplyClientNet(taskid)
{
    new id = taskid - TASK_HITREG_NET;

    if (id < 1 || id > MAX_PLAYERS)
        return;

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return;

    if (!get_pcvar_num(g_pEnabled))
        return;

    ApplyClientNet(id);
    ApplyClientFps(id);

    if (get_pcvar_num(g_pHint) && !g_bHinted[id])
    {
        g_bHinted[id] = true;

        if (get_pcvar_num(g_pAutoConfig))
        {
            client_print_color(id, print_chat, "^4[Hitreg]^1 Auto: mreza (rate 100000, updaterate 101, cmdrate 101, ex_interp 0.01, cl_lc/cl_lw 1) + FPS (gl_vsync 0, fps_max 999). Detalji: ^3/hitreg");
        }
        else
        {
            client_print_color(id, print_chat, "^4[Hitreg]^1 Za najbolju registraciju metaka ukucaj ^3/hitreg^1 za preporucena podesavanja.");
        }
    }
}

public HamPlayerSpawnPost(id)
{
    if (!get_pcvar_num(g_pEnabled) || !get_pcvar_num(g_pAutoConfig))
        return HAM_IGNORED;

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return HAM_IGNORED;

    ApplyClientNet(id);

    return HAM_IGNORED;
}

ApplyClientNet(id)
{
    if (!get_pcvar_num(g_pAutoConfig))
        return;

    new maxRate = floatround(get_cvar_float("sv_maxrate"));

    if (maxRate < 25000)
        maxRate = 100000;

    // GoldSrc 1.6: 101 Hz snapshots/cmdrate je stabilan standard; iznad 101
    // (npr. 102+) ume da pravi hitreg/movement glitcheve na klijentu.
    new maxUpdate = floatround(get_cvar_float("sv_maxupdaterate"));

    if (maxUpdate < 60 || maxUpdate > 101)
        maxUpdate = 101;

    // GoldSrc 1.6 nema sv_maxcmdrate cvar (server.cfg vrednost je inertna),
    // pa koristimo preporuceni 101 kao default ako cvar ne postoji.
    new maxCmd = floatround(get_cvar_float("sv_maxcmdrate"));

    if (maxCmd < 60 || maxCmd > 101)
        maxCmd = 101;

    new Float:interp = get_pcvar_float(g_pExInterp);

    if (interp < 0.01)
        interp = 0.01;
    else if (interp > 0.1)
        interp = 0.1;

    client_cmd(id, "rate %d", maxRate);
    client_cmd(id, "cl_updaterate %d", maxUpdate);
    client_cmd(id, "cl_cmdrate %d", maxCmd);
    client_cmd(id, "ex_interp %.3f", interp);
    client_cmd(id, "cl_lc 1");
    client_cmd(id, "cl_lw 1");
}

// UX: bez vsync-a i sa fps_max 999 igrac odmah dobija pun FPS (bez rucnog /fps).
ApplyClientFps(id)
{
    if (!get_pcvar_num(g_pFpsAuto))
        return;

    client_cmd(id, "gl_vsync 0");
    client_cmd(id, "fps_override 1");
    client_cmd(id, "fps_max 999");
}

public FwdClientUserInfoChanged(id)
{
    if (!get_pcvar_num(g_pEnabled) || id < 1 || id > MAX_PLAYERS)
        return FMRES_IGNORED;

    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return FMRES_IGNORED;

    static value[8];

    for (new i = 0; i < sizeof(g_userInfoKeys); i++)
    {
        // Postavi samo ako klijent eksplicitno posalje drugu vrednost (0);
        // klijentski cl_lc/cl_lw 1 komande postavljaju kljuc na join-u.
        if (get_user_info(id, g_userInfoKeys[i], value, charsmax(value)) && !equal(value, "1"))
        {
            set_user_info(id, g_userInfoKeys[i], "1");
            return FMRES_SUPERCEDE;
        }
    }

    return FMRES_IGNORED;
}

// Opciono, samo na zahtev igraca (nista se ne forsira na join/spawn):
// gl_vsync 1 u CS 1.6 zakucava FPS na osvezavanje monitora, pa pri puno
// botova/efekata FPS padne na ~110. Ovo vraca pun FPS bez vsync-a.
public CmdFps(id)
{
    if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
        return PLUGIN_HANDLED;

    client_cmd(id, "gl_vsync 0");
    client_cmd(id, "fps_override 1");
    client_cmd(id, "fps_max 999");
    client_cmd(id, "cl_showfps 1");

    client_print_color(id, print_chat, "^4[Hitreg]^1 FPS podesavanja: ^3gl_vsync 0^1, ^3fps_override 1^1, ^3fps_max 999^1, ^3cl_showfps 1^1.");
    client_print_color(id, print_chat, "^4[Hitreg]^1 Ako je FPS i dalje nestabilan, probaj u konzoli ^3fps_max 300^1. Mreza ostaje na /hitreg.");

    return PLUGIN_HANDLED;
}

public CmdHitreg(id)
{
    new maxRate = floatround(get_cvar_float("sv_maxrate"));
    if (maxRate < 25000) maxRate = 100000;

    new maxUpdate = floatround(get_cvar_float("sv_maxupdaterate"));
    if (maxUpdate < 60 || maxUpdate > 101) maxUpdate = 101;

    new maxCmd = floatround(get_cvar_float("sv_maxcmdrate"));
    if (maxCmd < 60 || maxCmd > 101) maxCmd = 101;

    new Float:interp = get_pcvar_float(g_pExInterp);
    if (interp < 0.01) interp = 0.01;
    else if (interp > 0.1) interp = 0.1;

    if (id < 1)
    {
        new unlag[8], samples[8], maxunlag[8], unlagpush[8], clampInterp[8], forceHit[8], randSeed[8];
        get_cvar_string("sv_unlag", unlag, charsmax(unlag));
        get_cvar_string("sv_unlagsamples", samples, charsmax(samples));
        get_cvar_string("sv_maxunlag", maxunlag, charsmax(maxunlag));
        get_cvar_string("sv_unlagpush", unlagpush, charsmax(unlagpush));
        get_cvar_string("sv_rehlds_movecmd_clamp_interp", clampInterp, charsmax(clampInterp));
        get_cvar_string("sv_force_ent_intersection", forceHit, charsmax(forceHit));
        get_cvar_string("sv_usercmd_custom_random_seed", randSeed, charsmax(randSeed));

        server_print("[Hitreg] server: sv_unlag=%s samples=%s maxunlag=%s push=%s clamp_interp=%s force_ent_intersection=%s random_seed=%s",
            unlag, samples, maxunlag, unlagpush, clampInterp, forceHit, randSeed);
        server_print("[Hitreg] klijentski predlog: rate %d; cl_updaterate %d; cl_cmdrate %d; ex_interp %.3f; cl_lc 1; cl_lw 1",
            maxRate, maxUpdate, maxCmd, interp);

        return PLUGIN_HANDLED;
    }

    client_print_color(id, print_chat, "^4[Hitreg]^1 Server: ReHLDS unlag + %dHz snapshots (interp clamp ON, tick 1000, WYSIWYG spread).", maxUpdate);
    client_print_color(id, print_chat, "^4[Hitreg]^1 Optimalno (auto): rate %d; cl_updaterate %d; cl_cmdrate %d; ex_interp %.3f.", maxRate, maxUpdate, maxCmd, interp);
    client_print_color(id, print_chat, "^4[Hitreg]^1 FPS auto: gl_vsync 0, fps_override 1, fps_max 999 (cvar csgo_hitreg_fps_autoconfig).");
    client_print_color(id, print_chat, "^4[Hitreg]^1 Rucno u konzoli (~): rate %d; cl_updaterate %d; cl_cmdrate %d; ex_interp %.3f; cl_lc 1; cl_lw 1", maxRate, maxUpdate, maxCmd, interp);
    client_print_color(id, print_chat, "^4[Hitreg]^1 Za FPS boost (iskljucuje vsync): ^3/fps");

    return PLUGIN_HANDLED;
}
