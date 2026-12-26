app [game] { gb: platform "../../../platforms/gaymboiii-roc/main.roc" }

import gb.Audio
import gb.Canvas
import gb.Color
import gb.Input
import gb.Save
import gb.Sprite

# ==============================================================================
# PUCK IT — Classic 16-Bit Retro Hockey (Roc wasm-canvas-v1 for GAYMBOIII)
# ==============================================================================
# Vertical scrolling top-down arcade hockey inspired by 16-bit sports broadcasts:
# - Pale sky-blue ice, dashed red center line + center logo, blue lines, faceoff
#   circles, shaded blue creases, tubular red/white mesh nets, rounded corners,
#   yellow kickplate, charcoal dasher boards, translucent glass, recessed benches
#   & penalty boxes, and animated stepped grandstands.
# - 6 retro teams with Home (dark) & Away (white) kits, 3 lines w/ stamina,
#   8-way skating with ice physics & skate spray, wrist/slap shots, tape-to-tape
#   passing & explosive one-timers, body checks & poke checks, manual goalie
#   toggle, interactive faceoffs, instant replay buffer, and flat broadcast HUD.

# ==============================================================================
# 1. CONSTANTS & TYPES
# ==============================================================================

screen_w : F32
screen_w = 384.0

screen_h : F32
screen_h = 240.0

world_h : F32
world_h = 656.0

rink_left : F32
rink_left = 38.0

rink_right : F32
rink_right = 346.0

rink_top : F32
rink_top = 48.0

rink_bottom : F32
rink_bottom = 608.0

rink_cx : F32
rink_cx = 192.0

rink_cy : F32
rink_cy = 328.0

corner_r : F32
corner_r = 44.0

top_goal_y : F32
top_goal_y = 96.0

bot_goal_y : F32
bot_goal_y = 560.0

top_blue_y : F32
top_blue_y = 228.0

bot_blue_y : F32
bot_blue_y = 428.0

goal_half_w : F32
goal_half_w = 22.0

net_depth : F32
net_depth = 18.0

crease_r : F32
crease_r = 24.0

Screen : [Menu, Faceoff, Playing, GoalCeleb, PeriodEnd, Pause, Replay, GameOver]

Role : [LW, C, RW, LD, RD, G]

Pose : [StrideA, StrideB, Windup, Celebrate, Fallen, GoalieStand, GoalieLunge]

RosterPlayer : {
    num : U32,
    name : Str,
}

KitSpec : {
    primary_hex : Str,
    dark_hex : Str,
    trim_hex : Str,
    helmet_hex : Str,
    pants_hex : Str,
}

TeamSpec : {
    id : U32,
    code : Str,
    name : Str,
    kit : U32,
    primary : U32,
    secondary : U32,
    accent : U32,
    spd_stat : U32,
    sht_stat : U32,
    chk_stat : U32,
    gk_stat : U32,
    c1 : RosterPlayer,
    w1 : RosterPlayer,
    d1 : RosterPlayer,
    g1 : RosterPlayer,
    c2 : RosterPlayer,
    w2 : RosterPlayer,
    d2 : RosterPlayer,
}

Skater : {
    id : U32, # 0..3 Home (3=G), 4..7 Away (7=G) — fast 3-on-3 + Goalies!
    team : U32, # 0 = Home (attacks UP), 1 = Away (attacks DOWN)
    role : Role,
    num : U32,
    name : Str,
    x : F32,
    y : F32,
    vx : F32,
    vy : F32,
    dir_x : F32,
    dir_y : F32,
    mass : F32, # relative body mass (~0.86..1.24) for speed x mass hit momentum!
    stride_phase : F32,
    stamina : F32, # 0.0..1.0
    knockdown_t : F32,
    check_cd : F32,
    poke_t : F32,
    spin_t : F32,
    windup_t : F32,
    shoot_anim_t : F32,
    one_timer_primed : Bool,
    lunge_t : F32,
    lunge_dir : F32,
    flash_t : F32,
    sub_pending : Bool,
}

Puck : {
    x : F32,
    y : F32,
    z : F32, # height above ice (> 1.2 = airborne saucer pass flying over defenders' sticks!)
    vx : F32,
    vy : F32,
    vz : F32,
    owner_id : I32, # -1 = loose
    last_touch_id : I32,
    last_team : I32,
    pickup_cd : F32,
    pass_target_id : I32,
    pass_timer : F32,
    pass_aim_x : F32,
    pass_aim_y : F32,
    shot_power : F32, # 0..1 for motion trail intensity
    is_one_timer_shot : Bool,
    icing_armed_team : I32, # -1 = none, 0 = Home shot/passed from behind red line, 1 = Away
    icing_origin_x : F32,
}

TrailPt : {
    x : F32,
    y : F32,
    life : F32,
}

Particle : {
    x : F32,
    y : F32,
    vx : F32,
    vy : F32,
    life : F32,
    max_life : F32,
    col : U32,
    size : F32,
}

ReplaySkater : {
    team : U32,
    x : F32,
    y : F32,
    dir_x : F32,
    dir_y : F32,
    pose_code : U32,
    is_goalie : Bool,
}

ReplayFrame : {
    cam_y : F32,
    px : F32,
    py : F32,
    skaters : List(ReplaySkater),
}

Stats : {
    home_sog : U32,
    away_sog : U32,
    home_hits : U32,
    away_hits : U32,
    home_fow : U32,
    away_fow : U32,
    home_pass : U32,
    away_pass : U32,
    home_1t : U32,
    away_1t : U32,
}

Model : {
    theme : Color.Theme,
    screen : Screen,
    return_screen : Screen,
    menu_row : U32, # 0=Home Team, 1=Away Team, 2=Period Len, 3=Difficulty, 4=Play
    home_team : U32,
    away_team : U32,
    period_mins : U32, # 2, 3, or 5
    difficulty : U32, # 0=Rookie, 1=Pro, 2=All-Star
    period : U32, # 1, 2, 3, 4(OT)
    clock_sec : F32,
    home_score : U32,
    away_score : U32,
    skaters : List(Skater),
    puck : Puck,
    controlled_id : U32, # 0..3 (3 = manual goalie)
    manual_goalie : Bool,
    cam_y : F32,
    shake_t : F32,
    shake_mag : F32,
    crowd_hype : F32,
    cheer_active : Bool, # Fans cheer continuously after a goal until the next puck drop!
    cheer_pulse_t : F32,
    goal_light_t : F32,
    goal_light_top : Bool,
    banner_title : Str,
    banner_sub : Str,
    banner_t : F32,
    banner_col : U32,
    faceoff_x : F32,
    faceoff_y : F32,
    faceoff_t : F32,
    faceoff_dropped : Bool,
    celeb_t : F32,
    celeb_team : U32,
    # Line change system (3 lines for Home)
    active_line : U32, # 0, 1, 2
    pending_line : U32,
    line_menu_open : Bool,
    line_menu_t : F32,
    line_stamina_0 : F32,
    line_stamina_1 : F32,
    line_stamina_2 : F32,
    # Input hold states
    a_hold_t : F32,
    b_hold_t : F32,
    pause_cursor : U32,
    # FX & Replay
    trail : List(TrailPt),
    particles : List(Particle),
    replay_buf : List(ReplayFrame),
    replay_rec_tick : U32,
    replay_idx : U32,
    replay_sub : F32,
    stats : Stats,
    # Persistent career stats
    career_wins : U32,
    career_losses : U32,
    career_goals : U32,
    save_dirty : Bool,
    tick : U32,
    rng : U32,
    prev_pad : Input.Pad,
}

empty_pad : Input.Pad
empty_pad = Input.decode_pad(0, 0, 0, 0, 0)

# ==============================================================================
# 2. GAME ENTRYPOINT & SAVE
# ==============================================================================

game = {
    sprites: hockey_sprites,
    audio: hockey_audio,
    init: init,
    update: update,
    render: render,
    live_audio: |_| Audio.none,
    save: save_model,
}

save_model : Model -> Str
save_model = |m|
    if m.save_dirty {
        Save.encode([
            Save.u32("wins", m.career_wins),
            Save.u32("losses", m.career_losses),
            Save.u32("goals", m.career_goals),
            Save.u32("home", m.home_team),
            Save.u32("away", m.away_team),
            Save.u32("diff", m.difficulty),
        ])
    } else {
        Save.none
    }

# ==============================================================================
# 3. ALL 32 TEAMS OF THE 2026-27 NHL SEASON, ROSTERS & 20 COLORWAY KITS
# ==============================================================================

team_count : U32
team_count = 32

kit_count : U32
kit_count = 20

kit_spec : U32 -> KitSpec
kit_spec = |k| {
    i = k % kit_count
    if i == 0 {
        # Royal Blue / White (TOR, TBL)
        { primary_hex: "#1448b8", dark_hex: "#0e3080", trim_hex: "#f4f8ff", helmet_hex: "#123fa0", pants_hex: "#0e2c74" }
    } else if i == 1 {
        # Habs Red / Royal Blue (MTL)
        { primary_hex: "#ce1e30", dark_hex: "#8e1422", trim_hex: "#1e4ca8", helmet_hex: "#b6182a", pants_hex: "#1a3c96" }
    } else if i == 2 {
        # Scarlet Red / White (DET)
        { primary_hex: "#d41a2a", dark_hex: "#90121c", trim_hex: "#f6f9ff", helmet_hex: "#bc1624", pants_hex: "#981420" }
    } else if i == 3 {
        # Black / Gold (BOS, PIT)
        { primary_hex: "#1a1d26", dark_hex: "#0f1118", trim_hex: "#f6be1c", helmet_hex: "#161820", pants_hex: "#12151c" }
    } else if i == 4 {
        # Red / Black (CHI, CAR, NJD)
        { primary_hex: "#cc182c", dark_hex: "#86101c", trim_hex: "#1a1d26", helmet_hex: "#181b24", pants_hex: "#161922" }
    } else if i == 5 {
        # Royal Blue / Orange (EDM, NYI)
        { primary_hex: "#163ea2", dark_hex: "#0e286e", trim_hex: "#f26818", helmet_hex: "#163ea2", pants_hex: "#123080" }
    } else if i == 6 {
        # Orange / Black (ANA, PHI)
        { primary_hex: "#f26018", dark_hex: "#a63c0e", trim_hex: "#181a22", helmet_hex: "#181a22", pants_hex: "#181a22" }
    } else if i == 7 {
        # Burgundy / Steel Blue (COL)
        { primary_hex: "#7a1e38", dark_hex: "#501224", trim_hex: "#3882c8", helmet_hex: "#66182e", pants_hex: "#1c3c68" }
    } else if i == 8 {
        # Victory Green / Black (DAL)
        { primary_hex: "#148448", dark_hex: "#0c5830", trim_hex: "#181c22", helmet_hex: "#12723e", pants_hex: "#141820" }
    } else if i == 9 {
        # Forest Green / Iron Red (MIN)
        { primary_hex: "#165234", dark_hex: "#0e3622", trim_hex: "#c42230", helmet_hex: "#14482c", pants_hex: "#103824" }
    } else if i == 10 {
        # Black / Silver (LAK)
        { primary_hex: "#1a1d26", dark_hex: "#0e1016", trim_hex: "#c4ccd8", helmet_hex: "#161820", pants_hex: "#14161e" }
    } else if i == 11 {
        # Steel Gray / Gold (VGK)
        { primary_hex: "#38404e", dark_hex: "#242a34", trim_hex: "#d8ae42", helmet_hex: "#2e3440", pants_hex: "#222630" }
    } else if i == 12 {
        # Gold / Navy (NSH)
        { primary_hex: "#f2b818", dark_hex: "#b4840e", trim_hex: "#14284e", helmet_hex: "#e2a814", pants_hex: "#122244" }
    } else if i == 13 {
        # Deep Teal / Ice (SJS, SEA)
        { primary_hex: "#0e7684", dark_hex: "#084c56", trim_hex: "#5ce0e8", helmet_hex: "#0c5e6a", pants_hex: "#141a24" }
    } else if i == 14 {
        # Navy / Red (CBJ, WSH, WPG, NYR)
        { primary_hex: "#14326e", dark_hex: "#0c204a", trim_hex: "#d42034", helmet_hex: "#122c60", pants_hex: "#10244e" }
    } else if i == 15 {
        # Mountain Blue / Rock Black (UTA Mammoth)
        { primary_hex: "#4694d4", dark_hex: "#2c6698", trim_hex: "#161a24", helmet_hex: "#161a24", pants_hex: "#161a24" }
    } else if i == 16 {
        # Red / Gold (CGY, FLA)
        { primary_hex: "#cc182e", dark_hex: "#8a1020", trim_hex: "#f6be20", helmet_hex: "#b81428", pants_hex: "#162448" }
    } else if i == 17 {
        # Royal Blue / Gold (BUF, STL)
        { primary_hex: "#1246b0", dark_hex: "#0c2e78", trim_hex: "#f6be1c", helmet_hex: "#12409e", pants_hex: "#102c6c" }
    } else if i == 18 {
        # Blue / Kelly Green (VAN)
        { primary_hex: "#1444a2", dark_hex: "#0c2c6e", trim_hex: "#188a48", helmet_hex: "#123a8c", pants_hex: "#0e2c68" }
    } else {
        # Black / Red (OTT)
        { primary_hex: "#181b24", dark_hex: "#0e1016", trim_hex: "#cc1c2c", helmet_hex: "#161922", pants_hex: "#161922" }
    }
}

mk_team : U32, Str, Str, U32, U32, U32, U32, U32, U32, U32, U32, RosterPlayer, RosterPlayer, RosterPlayer, RosterPlayer, RosterPlayer, RosterPlayer, RosterPlayer -> TeamSpec
mk_team = |id, code, name, kit, primary, secondary, accent, spd_stat, sht_stat, chk_stat, gk_stat, c1, w1, d1, g1, c2, w2, d2| {
    id, code, name, kit, primary, secondary, accent, spd_stat, sht_stat, chk_stat, gk_stat, c1, w1, d1, g1, c2, w2, d2,
}

rp : U32, Str -> RosterPlayer
rp = |num, name| { num, name }

team_spec : U32 -> TeamSpec
team_spec = |idx| {
    i = idx % team_count
    if i == 0 {
        mk_team(0, "ANA", "DUCKS", 6, Color.rgb(244, 102, 28), Color.rgb(246, 196, 62), Color.rgb(24, 28, 36), 4, 4, 4, 4, rp(91, "CARLSSON"), rp(61, "GAUTHIER"), rp(51, "ZELLWEGR"), rp(1, "DOSTAL"), rp(23, "MCTAVISH"), rp(19, "TERRY"), rp(34, "MINTYUKV"))
    } else if i == 1 {
        mk_team(1, "BOS", "BRUINS", 3, Color.rgb(28, 32, 42), Color.rgb(246, 192, 32), Color.rgb(255, 224, 96), 4, 4, 5, 5, rp(28, "LINDHOLM"), rp(88, "PASTA"), rp(73, "MCAVOY"), rp(1, "SWAYMAN"), rp(18, "ZACHA"), rp(39, "GEEKIE"), rp(27, "HAMPUS"))
    } else if i == 2 {
        mk_team(2, "BUF", "SABRES", 17, Color.rgb(18, 72, 184), Color.rgb(246, 192, 28), Color.rgb(248, 250, 255), 5, 4, 3, 4, rp(72, "THOMPSON"), rp(89, "TUCH"), rp(26, "DAHLIN"), rp(1, "UKKO-P"), rp(19, "KREBS"), rp(77, "PETERKA"), rp(25, "POWER"))
    } else if i == 3 {
        mk_team(3, "CAR", "HURRICANES", 4, Color.rgb(206, 24, 44), Color.rgb(24, 28, 36), Color.rgb(246, 250, 255), 5, 5, 4, 4, rp(20, "AHO"), rp(37, "SVECH"), rp(74, "SLAVIN"), rp(52, "KOCHETKV"), rp(24, "JARVIS"), rp(71, "HALL"), rp(21, "NIKISHIN"))
    } else if i == 4 {
        mk_team(4, "CBJ", "BLUE JACKETS", 14, Color.rgb(20, 48, 108), Color.rgb(206, 30, 52), Color.rgb(246, 250, 255), 4, 4, 4, 3, rp(19, "FANTILLI"), rp(86, "MARCHENK"), rp(8, "WERENSKI"), rp(90, "ELVIS"), rp(23, "MONAHAN"), rp(91, "JOHNSON"), rp(9, "PROVOROV"))
    } else if i == 5 {
        mk_team(5, "CGY", "FLAMES", 16, Color.rgb(208, 24, 46), Color.rgb(246, 192, 32), Color.rgb(248, 250, 255), 4, 4, 4, 4, rp(91, "KADRI"), rp(10, "HUBERDEU"), rp(52, "WEEGAR"), rp(32, "WOLF"), rp(11, "BACKLUND"), rp(27, "CORONATO"), rp(4, "ANDERSSN"))
    } else if i == 6 {
        mk_team(6, "CHI", "BLACKHAWKS", 4, Color.rgb(204, 28, 38), Color.rgb(246, 186, 36), Color.rgb(246, 248, 255), 5, 4, 3, 4, rp(98, "BEDARD"), rp(86, "TERAVAIN"), rp(72, "VLASIC"), rp(30, "KNIGHT"), rp(91, "NAZAR"), rp(59, "BERTUZZI"), rp(55, "LEVSHUNV"))
    } else if i == 7 {
        mk_team(7, "COL", "AVALANCHE", 7, Color.rgb(122, 30, 56), Color.rgb(52, 124, 196), Color.rgb(244, 248, 255), 5, 5, 4, 4, rp(29, "MACKINNN"), rp(88, "NECAS"), rp(8, "MAKAR"), rp(39, "BLACKWD"), rp(62, "LEHKONEN"), rp(13, "NICHUSH"), rp(7, "TOEWS"))
    } else if i == 8 {
        mk_team(8, "DAL", "STARS", 8, Color.rgb(20, 132, 72), Color.rgb(246, 250, 255), Color.rgb(24, 28, 36), 5, 5, 4, 5, rp(24, "HINTZ"), rp(96, "RANTANEN"), rp(4, "HEISKAN"), rp(29, "OETTINGR"), rp(53, "JOHNSTON"), rp(21, "ROBERTSN"), rp(55, "HARLEY"))
    } else if i == 9 {
        mk_team(9, "DET", "RED WINGS", 2, Color.rgb(214, 26, 40), Color.rgb(248, 250, 255), Color.rgb(255, 196, 196), 4, 5, 4, 4, rp(71, "LARKIN"), rp(23, "RAYMOND"), rp(53, "SEIDER"), rp(33, "TALBOT"), rp(92, "KASPER"), rp(93, "DEBRINCT"), rp(77, "EDVINSSN"))
    } else if i == 10 {
        mk_team(10, "EDM", "OILERS", 5, Color.rgb(22, 62, 162), Color.rgb(242, 108, 24), Color.rgb(255, 168, 72), 5, 5, 4, 4, rp(97, "MCDAVID"), rp(29, "DRAISAIT"), rp(2, "BOUCHARD"), rp(74, "SKINNER"), rp(93, "NUGENT-H"), rp(18, "HYMAN"), rp(25, "NURSE"))
    } else if i == 11 {
        mk_team(11, "FLA", "PANTHERS", 16, Color.rgb(198, 24, 48), Color.rgb(242, 192, 62), Color.rgb(20, 38, 78), 5, 5, 5, 5, rp(16, "BARKOV"), rp(19, "TKACHUK"), rp(42, "FORSLING"), rp(72, "BOBROVSK"), rp(9, "BENNETT"), rp(13, "REINHART"), rp(5, "EKBLAD"))
    } else if i == 12 {
        mk_team(12, "LAK", "KINGS", 10, Color.rgb(26, 30, 38), Color.rgb(194, 202, 214), Color.rgb(246, 250, 255), 4, 4, 5, 4, rp(55, "BYFIELD"), rp(9, "KEMPE"), rp(8, "DOUGHTY"), rp(35, "KUEMPER"), rp(11, "KOPITAR"), rp(22, "FIALA"), rp(92, "CLARKE"))
    } else if i == 13 {
        mk_team(13, "MIN", "WILD", 9, Color.rgb(22, 82, 52), Color.rgb(192, 34, 46), Color.rgb(244, 224, 178), 4, 5, 4, 5, rp(14, "ERIKSSON"), rp(97, "KAPRIZOV"), rp(7, "FABER"), rp(32, "GUSTAVSN"), rp(23, "ROSSI"), rp(12, "BOLDY"), rp(46, "SPURGEON"))
    } else if i == 14 {
        mk_team(14, "MTL", "CANADIENS", 1, Color.rgb(206, 30, 48), Color.rgb(246, 248, 255), Color.rgb(34, 82, 194), 5, 4, 4, 4, rp(14, "SUZUKI"), rp(13, "CAUFIELD"), rp(48, "HUTSON"), rp(35, "MONTEMBT"), rp(93, "DEMIDOV"), rp(20, "SLAFKOVS"), rp(21, "GUHLE"))
    } else if i == 15 {
        mk_team(15, "NJD", "DEVILS", 4, Color.rgb(204, 24, 40), Color.rgb(24, 28, 36), Color.rgb(246, 250, 255), 5, 5, 4, 4, rp(86, "HUGHES"), rp(63, "BRATT"), rp(43, "L.HUGHES"), rp(25, "MARKSTRM"), rp(13, "HISCHIER"), rp(28, "MEIER"), rp(7, "HAMILTON"))
    } else if i == 16 {
        mk_team(16, "NSH", "PREDATORS", 12, Color.rgb(242, 184, 24), Color.rgb(20, 40, 78), Color.rgb(255, 228, 108), 4, 4, 4, 5, rp(90, "OREILLY"), rp(9, "FORSBERG"), rp(59, "JOSI"), rp(74, "SAROS"), rp(91, "STAMKOS"), rp(81, "MARCHES"), rp(76, "SKJEI"))
    } else if i == 17 {
        mk_team(17, "NYI", "ISLANDERS", 5, Color.rgb(20, 82, 184), Color.rgb(242, 104, 28), Color.rgb(246, 250, 255), 4, 4, 4, 5, rp(13, "BARZAL"), rp(14, "HORVAT"), rp(8, "DOBSON"), rp(30, "SOROKIN"), rp(29, "NELSON"), rp(21, "PALMIERI"), rp(28, "ROMANOV"))
    } else if i == 18 {
        mk_team(18, "NYR", "RANGERS", 14, Color.rgb(20, 72, 178), Color.rgb(210, 30, 48), Color.rgb(246, 250, 255), 4, 5, 4, 5, rp(8, "MILLER"), rp(10, "PANARIN"), rp(23, "FOX"), rp(31, "SHESTERK"), rp(16, "TROCHECK"), rp(13, "LAFRENIR"), rp(79, "MILLER"))
    } else if i == 19 {
        mk_team(19, "OTT", "SENATORS", 19, Color.rgb(24, 28, 36), Color.rgb(204, 28, 44), Color.rgb(242, 192, 56), 5, 4, 5, 4, rp(18, "STUTZLE"), rp(7, "TKACHUK"), rp(85, "SANDERSN"), rp(35, "ULLMARK"), rp(24, "COZENS"), rp(19, "BATHERSN"), rp(72, "CHABOT"))
    } else if i == 20 {
        mk_team(20, "PHI", "FLYERS", 6, Color.rgb(242, 92, 24), Color.rgb(24, 28, 36), Color.rgb(248, 250, 255), 4, 4, 5, 4, rp(14, "COUTURIR"), rp(39, "MICHKOV"), rp(6, "SANHEIM"), rp(33, "ERSSON"), rp(11, "KONECNY"), rp(74, "TIPPETT"), rp(8, "YORK"))
    } else if i == 21 {
        mk_team(21, "PIT", "PENGUINS", 3, Color.rgb(26, 30, 38), Color.rgb(246, 190, 28), Color.rgb(255, 224, 96), 4, 5, 4, 4, rp(87, "CROSBY"), rp(67, "RAKELL"), rp(65, "KARLSSON"), rp(39, "NEDELJKV"), rp(71, "MALKIN"), rp(17, "RUST"), rp(58, "LETANG"))
    } else if i == 22 {
        mk_team(22, "SEA", "KRAKEN", 13, Color.rgb(16, 46, 68), Color.rgb(88, 212, 220), Color.rgb(228, 56, 68), 4, 4, 4, 4, rp(10, "BENIERS"), rp(19, "MCCANN"), rp(29, "DUNN"), rp(35, "DACCORD"), rp(51, "WRIGHT"), rp(24, "KAKKO"), rp(62, "MONTOUR"))
    } else if i == 23 {
        mk_team(23, "SJS", "SHARKS", 13, Color.rgb(12, 114, 128), Color.rgb(242, 128, 36), Color.rgb(24, 28, 36), 5, 4, 3, 4, rp(71, "CELEBRIN"), rp(2, "SMITH"), rp(38, "FERRARO"), rp(30, "ASKAROV"), rp(72, "EKLUND"), rp(73, "TOFFOLI"), rp(3, "MUKHAMAD"))
    } else if i == 24 {
        mk_team(24, "STL", "BLUES", 17, Color.rgb(18, 68, 164), Color.rgb(246, 190, 28), Color.rgb(248, 250, 255), 4, 4, 4, 4, rp(18, "THOMAS"), rp(25, "KYROU"), rp(55, "PARAYKO"), rp(50, "BINNINGT"), rp(81, "HOLLOWAY"), rp(89, "BUCHNEV"), rp(6, "BROBERG"))
    } else if i == 25 {
        mk_team(25, "TBL", "LIGHTNING", 0, Color.rgb(18, 68, 168), Color.rgb(244, 248, 255), Color.rgb(122, 186, 255), 5, 5, 4, 5, rp(21, "POINT"), rp(86, "KUCHEROV"), rp(77, "HEDMAN"), rp(88, "VASILEVS"), rp(71, "CIRELLI"), rp(59, "GUENTZEL"), rp(27, "MCDONAGH"))
    } else if i == 26 {
        mk_team(26, "TOR", "MAPLE LEAFS", 0, Color.rgb(20, 72, 184), Color.rgb(244, 248, 255), Color.rgb(122, 186, 255), 5, 5, 4, 4, rp(34, "MATTHEWS"), rp(88, "NYLANDER"), rp(44, "RIELLY"), rp(41, "STOLARZ"), rp(91, "TAVARES"), rp(23, "KNIES"), rp(8, "TANEV"))
    } else if i == 27 {
        mk_team(27, "UTA", "MAMMOTH", 15, Color.rgb(70, 148, 212), Color.rgb(246, 250, 255), Color.rgb(22, 26, 36), 5, 4, 4, 4, rp(92, "COOLEY"), rp(9, "KELLER"), rp(98, "SERGACHV"), rp(70, "VEJMELKA"), rp(27, "HAYTON"), rp(11, "GUENTHER"), rp(50, "DURZI"))
    } else if i == 28 {
        mk_team(28, "VAN", "CANUCKS", 18, Color.rgb(20, 68, 162), Color.rgb(24, 138, 72), Color.rgb(244, 248, 255), 5, 4, 4, 5, rp(40, "PETTERSS"), rp(74, "DEBRUSK"), rp(43, "Q.HUGHES"), rp(35, "DEMKO"), rp(72, "CHYTIL"), rp(8, "GARLAND"), rp(17, "HRONEK"))
    } else if i == 29 {
        mk_team(29, "VGK", "KNIGHTS", 11, Color.rgb(56, 64, 78), Color.rgb(216, 174, 66), Color.rgb(206, 36, 48), 5, 5, 5, 4, rp(9, "EICHEL"), rp(61, "STONE"), rp(27, "THEODORE"), rp(33, "HILL"), rp(48, "HERTL"), rp(16, "DOROFEYV"), rp(15, "HANIFIN"))
    } else if i == 30 {
        mk_team(30, "WPG", "JETS", 14, Color.rgb(20, 44, 88), Color.rgb(50, 120, 196), Color.rgb(210, 32, 48), 5, 5, 4, 5, rp(55, "SCHEIFEL"), rp(81, "CONNOR"), rp(44, "MORRISY"), rp(37, "HELLEYBK"), rp(13, "VILARDI"), rp(27, "EHLERS"), rp(4, "PIONK"))
    } else {
        mk_team(31, "WSH", "CAPITALS", 14, Color.rgb(204, 24, 46), Color.rgb(20, 40, 82), Color.rgb(246, 250, 255), 4, 5, 5, 4, rp(17, "STROME"), rp(8, "OVECHKIN"), rp(74, "CARLSON"), rp(48, "THOMPSON"), rp(80, "DUBOIS"), rp(43, "WILSON"), rp(6, "CHYCHRUN"))
    }
}

roster_player : U32, U32, Role -> RosterPlayer
roster_player = |team_id, line_idx, role| {
    sp = team_spec(team_id)
    l = line_idx % 3
    match role {
        G => sp.g1
        C =>
            if l == 0 {
                sp.c1
            } else if l == 1 {
                sp.c2
            } else {
                { num: 22, name: "${sp.code} C3" }
            }
        LW =>
            if l == 0 {
                sp.w1
            } else if l == 1 {
                sp.w2
            } else {
                { num: 15, name: "${sp.code} W3" }
            }
        RW =>
            if l == 0 {
                sp.w1
            } else if l == 1 {
                sp.w2
            } else {
                { num: 15, name: "${sp.code} W3" }
            }
        LD =>
            if l == 0 {
                sp.d1
            } else if l == 1 {
                sp.d2
            } else {
                { num: 4, name: "${sp.code} D3" }
            }
        RD =>
            if l == 0 {
                sp.d1
            } else if l == 1 {
                sp.d2
            } else {
                { num: 4, name: "${sp.code} D3" }
            }
    }
}

# ==============================================================================
# 4. PIXEL ART SPRITE SHEET (Chunky 16-Bit Skaters & Goalies for all 6 Teams)
# ==============================================================================
# Keys:
#   k = dark outline, h = helmet, w = white highlight/pads, f = face/skin
#   j = jersey base, d = jersey shade, t = trim/stripes, p = pants, s = skate steel

skater_stride_a : List(Str)
skater_stride_a = [
    "....kkkkkk....",
    "...khhwhhhk...",
    "...khhhhhhk...",
    "....kffffk....",
    "..kkjjjjjjkk..",
    ".kttjjwwjjttk.",
    ".kjjjjjjjjjjk.",
    ".kddttttttddk.",
    "..kkppppppkk..",
    "...kppppppk...",
    "..kttk..kttk..",
    "..kjjk...kjjk.",
    ".kkkk.....kkkk",
    ".kssk.....kssk",
]

skater_stride_b : List(Str)
skater_stride_b = [
    "....kkkkkk....",
    "...khhwhhhk...",
    "...khhhhhhk...",
    "....kffffk....",
    "..kkjjjjjjkk..",
    ".kttjjwwjjttk.",
    ".kjjjjjjjjjjk.",
    ".kddttttttddk.",
    "..kkppppppkk..",
    "...kppppppk...",
    "...kttk..kttk.",
    "..kjjk...kjjk.",
    "..kkkk...kkkk.",
    "..kssk...kssk.",
]

skater_windup : List(Str)
skater_windup = [
    "....kkkkkk....",
    "...khhwhhhk...",
    "...khhhhhhk...",
    "....kffffk....",
    ".kkkjjjjjjkk..",
    "ktttjjwwjjttk.",
    "kjjjjjjjjjddk.",
    ".kddttttttddk.",
    "..kkppppppkk..",
    "..kpppk.kpppk.",
    "..kttk...kttk.",
    ".kkkk.....kkkk",
    ".kssk.....kssk",
    "..............",
]

skater_celeb : List(Str)
skater_celeb = [
    ".kk........kk.",
    "kttk.kkkk.kttk",
    "kjjkkhwhhkjjk.",
    ".kjjkffffkjjk.",
    "..kkjjwwjjkk..",
    "...kjjjjjjk...",
    "...kttttttk...",
    "...kppppppk...",
    "...kppkkppk...",
    "...kttk.kttk..",
    "...kjjk.kjjk..",
    "..kkkk...kkkk.",
    "..kssk...kssk.",
    "..............",
]

skater_fallen : List(Str)
skater_fallen = [
    "................",
    "....kkkkk.......",
    "..kkjjjjjkk.kkk.",
    ".kttjjwwjjtkhwhk",
    "ksskpptttjjkfffk",
    ".kkkpptttddkhhh.",
    "....kjjjjjkk.kk.",
    ".....kkkkk......",
]

goalie_stand : List(Str)
goalie_stand = [
    "......kkkkkk......",
    ".....kwwwwwwk.....",
    ".....kwkkkkwk.....",
    "......kwwwwk......",
    "..kkkjjjjjjjjkkk..",
    ".kwwkjjwwwwjjkddk.",
    ".kwwkjjjjjjjjkddk.",
    ".kwwkddttttddkddk.",
    "..kkppppppppppkk..",
    "..kwwwwwkkwwwwwk..",
    "..kwtttwkkwtttwk..",
    "..kwwwwwkkwwwwwk..",
    "..kwtttwkkwtttwk..",
    "..kkkkkk..kkkkkk..",
    "..kssssk..kssssk..",
]

goalie_lunge : List(Str)
goalie_lunge = [
    "....................",
    "......kkkkkk........",
    ".....kwwwwwwk.......",
    ".....kwkkkkwk.......",
    "..kkkjjjjjjjjkkkk...",
    ".kwwkjjwwwwjjkdddk..",
    ".kwwkddttttddkdddk..",
    "kwwwwwwppppppwwwwwwk",
    "kwttttwppppppwttttwk",
    "kwwwwwwwwkkwwwwwwwwk",
    ".kkkkkkkk..kkkkkkkk.",
    "..kssssk....kssssk..",
]

kit_pal : U32, Bool -> List(Sprite.Swatch)
kit_pal = |kit_id, is_away| {
    ks = kit_spec(kit_id)
    if is_away {
        # Crisp white road jersey with team primary stripes, shoulders & socks
        [
            Sprite.swatch("j", "#f2f6fc"),
            Sprite.swatch("d", "#c8d4e4"),
            Sprite.swatch("t", ks.primary_hex),
            Sprite.swatch("h", ks.helmet_hex),
            Sprite.swatch("p", ks.pants_hex),
        ]
    } else {
        # Bold dark/primary home jersey with crisp contrast stripes
        [
            Sprite.swatch("j", ks.primary_hex),
            Sprite.swatch("d", ks.dark_hex),
            Sprite.swatch("t", ks.trim_hex),
            Sprite.swatch("h", ks.helmet_hex),
            Sprite.swatch("p", ks.pants_hex),
        ]
    }
}

kit_sprite_id : U32, Bool, Str -> Str
kit_sprite_id = |kit_id, is_away, pose_suffix| {
    side = if is_away { "a" } else { "h" }
    "k${U32.to_str(kit_id % kit_count)}_${side}_${pose_suffix}"
}

sprite_id : U32, Bool, Str -> Str
sprite_id = |team_id, is_away, pose_suffix| {
    sp = team_spec(team_id)
    kit_sprite_id(sp.kit, is_away, pose_suffix)
}

hockey_sprites : Sprite.Sheet
hockey_sprites = {
    base_pal = [
        Sprite.swatch("k", "#161a26"),
        Sprite.swatch("w", "#f8fbff"),
        Sprite.swatch("f", "#f2c49e"),
        Sprite.swatch("s", "#d2e4f4"),
    ]
    var $defs = []
    var $k = 0.U32
    while $k < kit_count {
        for is_away in [False, True] {
            pal = kit_pal($k, is_away)
            $defs = List.append($defs, Sprite.define_with_pal(kit_sprite_id($k, is_away, "sa"), skater_stride_a, pal))
            $defs = List.append($defs, Sprite.define_with_pal(kit_sprite_id($k, is_away, "sb"), skater_stride_b, pal))
            $defs = List.append($defs, Sprite.define_with_pal(kit_sprite_id($k, is_away, "wu"), skater_windup, pal))
            $defs = List.append($defs, Sprite.define_with_pal(kit_sprite_id($k, is_away, "cl"), skater_celeb, pal))
            $defs = List.append($defs, Sprite.define_with_pal(kit_sprite_id($k, is_away, "fl"), skater_fallen, pal))
            $defs = List.append($defs, Sprite.define_with_pal(kit_sprite_id($k, is_away, "gs"), goalie_stand, pal))
            $defs = List.append($defs, Sprite.define_with_pal(kit_sprite_id($k, is_away, "gl"), goalie_lunge, pal))
        }
        $k = $k + 1
    }
    Sprite.sheet(base_pal, $defs)
}

# ==============================================================================
# 5. CUSTOM RETRO HOCKEY AUDIO BANK (Arena Organ + Authentic Ice/Horn SFX)
# ==============================================================================

sfx_tone : Str, F32, F32, F32, F32, F32 -> Audio.SfxStep
sfx_tone = |w, f0, f1, d, v, dl| Audio.tone({ wave: w, freq0: f0, freq1: f1, dur: d, vol: v, delay: dl })

u32_to_i32 : U32 -> I32
u32_to_i32 = |x|
    match x.to_i32_try() {
        Ok(v) => v
        Err(_) => 0
    }

i32_to_u32 : I32 -> U32
i32_to_u32 = |x|
    if x < 0 {
        0
    } else {
        match x.to_u32_try() {
            Ok(v) => v
            Err(_) => 0
        }
    }

hockey_audio : Audio.Bank
hockey_audio = Audio.full_bank({
    songs: [
        # High-energy 140 BPM Euro-electro stadium rave anthem (Kernkraft-style!)
        # 64 x 16th-note steps (bpm=280 -> step=107ms), off-beat pumping octave bass + stadium synth chant
        Audio.song(
            "stadium_rave",
            280,
            [
                40, 0, 52, 0, 40, 0, 52, 0, 40, 0, 52, 0, 40, 0, 52, 0,
                40, 0, 52, 0, 40, 0, 52, 0, 43, 0, 55, 0, 43, 0, 55, 0,
                36, 0, 48, 0, 36, 0, 48, 0, 36, 0, 48, 0, 36, 0, 48, 0,
                38, 0, 50, 0, 38, 0, 50, 0, 35, 0, 47, 0, 35, 0, 47, 50,
            ],
            [
                76, 0, 76, 79, 0, 76, 0, 74, 76, 0, 79, 0, 83, 0, 79, 0,
                76, 0, 76, 79, 0, 76, 0, 74, 79, 0, 83, 0, 86, 0, 83, 0,
                84, 0, 84, 83, 0, 79, 0, 76, 79, 0, 83, 0, 84, 0, 83, 0,
                86, 0, 86, 83, 0, 81, 0, 79, 83, 0, 79, 0, 78, 0, 74, 0,
            ],
            4,
        ),
        # Explosive 144 BPM stadium goal chant ("OH-OH-OH-OH-OH!!") over driving techno bass
        Audio.song(
            "goal_chant",
            288,
            [
                40, 0, 52, 0, 40, 0, 52, 0, 36, 0, 48, 0, 38, 0, 50, 0,
                40, 0, 52, 0, 43, 0, 55, 0, 38, 0, 50, 0, 40, 52, 40, 52,
            ],
            [
                76, 76, 0, 79, 79, 0, 83, 83, 84, 84, 0, 83, 86, 86, 83, 0,
                76, 76, 0, 79, 83, 83, 0, 86, 88, 88, 0, 86, 83, 0, 88, 0,
            ],
            2,
        ),
        # Driving 138 BPM live on-ice stadium groove (punchy off-beat bass + spacious synth stabs)
        Audio.song(
            "ice_drive",
            276,
            [
                40, 0, 52, 0, 40, 0, 52, 0, 40, 0, 52, 0, 43, 0, 55, 0,
                36, 0, 48, 0, 36, 0, 48, 0, 38, 0, 50, 0, 35, 0, 47, 0,
            ],
            [
                76, 0, 0, 79, 0, 0, 76, 0, 0, 0, 74, 0, 79, 0, 0, 0,
                72, 0, 0, 76, 0, 0, 79, 0, 74, 0, 78, 0, 71, 0, 0, 0,
            ],
            4,
        ),
    ],
    sfx: [
        # Sharp referee pea-whistle trill
        Audio.sfx(
            "whistle",
            [
                sfx_tone("sine", 2650.0, 2820.0, 0.08, 0.22, 0.0),
                sfx_tone("sine", 2820.0, 2600.0, 0.08, 0.22, 0.07),
                sfx_tone("sine", 2620.0, 2850.0, 0.14, 0.24, 0.14),
            ],
        ),
        # Crisp wooden stick tap on puck (pass)
        Audio.sfx(
            "pass",
            [
                sfx_tone("triangle", 420.0, 140.0, 0.055, 0.28, 0.0),
                sfx_tone("noise", 2200.0, 800.0, 0.035, 0.14, 0.0),
            ],
        ),
        # Quick wrist shot snap
        Audio.sfx(
            "wrist_shot",
            [
                sfx_tone("sawtooth", 340.0, 110.0, 0.09, 0.30, 0.0),
                sfx_tone("noise", 2600.0, 700.0, 0.06, 0.20, 0.0),
            ],
        ),
        # Booming slap shot crack
        Audio.sfx(
            "slap_shot",
            [
                sfx_tone("square", 260.0, 65.0, 0.14, 0.36, 0.0),
                sfx_tone("noise", 3200.0, 420.0, 0.10, 0.30, 0.0),
            ],
        ),
        # Thunderous one-timer cannon!
        Audio.sfx(
            "one_timer",
            [
                sfx_tone("square", 380.0, 58.0, 0.18, 0.42, 0.0),
                sfx_tone("sawtooth", 190.0, 48.0, 0.18, 0.30, 0.01),
                sfx_tone("noise", 3600.0, 350.0, 0.12, 0.32, 0.0),
            ],
        ),
        # Metallic goalpost PING!
        Audio.sfx(
            "post",
            [
                sfx_tone("sine", 1480.0, 1460.0, 0.24, 0.34, 0.0),
                sfx_tone("triangle", 2240.0, 2180.0, 0.18, 0.20, 0.0),
            ],
        ),
        # Hollow dasher board thud
        Audio.sfx(
            "board_hit",
            [
                sfx_tone("triangle", 140.0, 52.0, 0.08, 0.26, 0.0),
                sfx_tone("noise", 900.0, 260.0, 0.05, 0.14, 0.0),
            ],
        ),
        # Heavy body check crunch + board rattle
        Audio.sfx(
            "body_check",
            [
                sfx_tone("square", 150.0, 42.0, 0.14, 0.38, 0.0),
                sfx_tone("noise", 1600.0, 220.0, 0.12, 0.34, 0.0),
            ],
        ),
        # Stick poke / hook clack
        Audio.sfx(
            "poke",
            [
                sfx_tone("triangle", 620.0, 260.0, 0.045, 0.22, 0.0),
            ],
        ),
        # Skate blade ice scrape
        Audio.sfx(
            "skate_scrape",
            [
                sfx_tone("noise", 3800.0, 1900.0, 0.055, 0.10, 0.0),
            ],
        ),
        # Goalie pad save thump
        Audio.sfx(
            "save",
            [
                sfx_tone("triangle", 200.0, 72.0, 0.10, 0.32, 0.0),
                sfx_tone("noise", 1100.0, 320.0, 0.07, 0.18, 0.0),
            ],
        ),
        # Iconic deep NHL arena goal horn (double brass blast!) + initial crowd eruption
        Audio.sfx(
            "goal_horn",
            [
                # Blast 1 (heavy 3-horn chord + low sub rumble)
                sfx_tone("sawtooth", 58.3, 57.6, 0.92, 0.30, 0.0),
                sfx_tone("sawtooth", 116.5, 115.0, 0.92, 0.42, 0.0),
                sfx_tone("sawtooth", 146.8, 145.4, 0.92, 0.34, 0.0),
                sfx_tone("square", 174.6, 173.2, 0.88, 0.22, 0.0),
                # Blast 2 (classic arena follow-up honk!)
                sfx_tone("sawtooth", 58.3, 57.4, 0.82, 0.28, 1.04),
                sfx_tone("sawtooth", 116.5, 114.6, 0.82, 0.40, 1.04),
                sfx_tone("sawtooth", 146.8, 145.0, 0.82, 0.32, 1.04),
                sfx_tone("square", 174.6, 172.8, 0.78, 0.20, 1.04),
                # Immediate arena roar swell
                sfx_tone("noise", 2200.0, 1300.0, 0.95, 0.24, 0.04),
            ],
        ),
        # Continuous arena crowd cheering roar (looped until puck drop!)
        Audio.sfx(
            "crowd_cheer",
            [
                sfx_tone("noise", 1900.0, 1450.0, 0.68, 0.20, 0.0),
                sfx_tone("noise", 1350.0, 2150.0, 0.58, 0.16, 0.22),
            ],
        ),
        # End of period arena buzzer
        Audio.sfx(
            "buzzer",
            [
                sfx_tone("sawtooth", 98.0, 96.0, 0.55, 0.36, 0.0),
                sfx_tone("square", 131.0, 129.0, 0.55, 0.24, 0.0),
            ],
        ),
    ],
    samples: [],
})

# ==============================================================================
# 6. MATH, RNG & GEOMETRY HELPERS
# ==============================================================================

clamp_f32 : F32, F32, F32 -> F32
clamp_f32 = |lo, hi, v|
    if v < lo { lo } else if v > hi { hi } else { v }

min_f32 : F32, F32 -> F32
min_f32 = |a, b| if a < b { a } else { b }

max_f32 : F32, F32 -> F32
max_f32 = |a, b| if a > b { a } else { b }

floor_i32 : F32 -> I32
floor_i32 = |x|
    if x >= 0.0 {
        match x.to_i32_try() {
            Ok(n) => n
            Err(_) => 0
        }
    } else {
        match (x - 0.9999).to_i32_try() {
            Ok(n) => n
            Err(_) => 0
        }
    }

round_u32 : F32 -> U32
round_u32 = |x|
    if x <= 0.0 {
        0
    } else {
        match (x + 0.5).to_u32_try() {
            Ok(n) => n
            Err(_) => 0
        }
    }

dist_sq : F32, F32, F32, F32 -> F32
dist_sq = |x1, y1, x2, y2| {
    dx = x2 - x1
    dy = y2 - y1
    dx * dx + dy * dy
}

dist : F32, F32, F32, F32 -> F32
dist = |x1, y1, x2, y2| dist_sq(x1, y1, x2, y2).sqrt()

# Overflow-safe Park-Miller LCG PRNG
next_rng : U32 -> U32
next_rng = |s| ((s % 44000) * 48271 + 12345) % 2147483647

rng_unit : U32 -> F32
rng_unit = |s| ((s // 256) % 10000).to_f32() / 10000.0

format_clock : F32 -> Str
format_clock = |secs| {
    total = round_u32(max_f32(0.0, secs))
    mins = total // 60
    rem = total % 60
    rem_s = if rem < 10 { "0${U32.to_str(rem)}" } else { U32.to_str(rem) }
    "${U32.to_str(mins)}:${rem_s}"
}

period_label : U32 -> Str
period_label = |p|
    if p == 1 {
        "1ST"
    } else if p == 2 {
        "2ND"
    } else if p == 3 {
        "3RD"
    } else {
        "OT"
    }

# Half-width inset of a rounded rink perimeter expanded outward by `pad` px
rink_bounds_at_y : F32, F32 -> { x0 : F32, w : F32 }
rink_bounds_at_y = |y, pad| {
    top_arc_y = rink_top + corner_r
    bot_arc_y = rink_bottom - corner_r
    rad = corner_r + pad
    if y < top_arc_y {
        dy = top_arc_y - y
        if dy >= rad {
            { x0: rink_cx, w: 0.0 }
        } else {
            ext = (rad * rad - dy * dy).sqrt()
            x0 = (rink_left + corner_r) - ext
            x1 = (rink_right - corner_r) + ext
            { x0: x0, w: x1 - x0 }
        }
    } else if y > bot_arc_y {
        dy = y - bot_arc_y
        if dy >= rad {
            { x0: rink_cx, w: 0.0 }
        } else {
            ext = (rad * rad - dy * dy).sqrt()
            x0 = (rink_left + corner_r) - ext
            x1 = (rink_right - corner_r) + ext
            { x0: x0, w: x1 - x0 }
        }
    } else {
        { x0: rink_left - pad, w: (rink_right - rink_left) + pad * 2.0 }
    }
}

# Half-width of the rink ice at a given world Y (accounts for rounded corners)
rink_inset_at_y : F32 -> F32
rink_inset_at_y = |y| {
    top_arc_y = rink_top + corner_r
    bot_arc_y = rink_bottom - corner_r
    if y < top_arc_y {
        dy = top_arc_y - y
        if dy >= corner_r {
            corner_r
        } else {
            corner_r - (corner_r * corner_r - dy * dy).sqrt()
        }
    } else if y > bot_arc_y {
        dy = y - bot_arc_y
        if dy >= corner_r {
            corner_r
        } else {
            corner_r - (corner_r * corner_r - dy * dy).sqrt()
        }
    } else {
        0.0
    }
}

# Confine a circle (skater or puck) inside the rounded-corner rink boards
collide_rink_boards : F32, F32, F32, F32, F32, F32 -> { x : F32, y : F32, vx : F32, vy : F32, hit : Bool }
collide_rink_boards = |x, y, vx, vy, rad, bounce| {
    var $nx = x
    var $ny = y
    var $nvx = vx
    var $nvy = vy
    var $hit = False

    # Straight walls first
    min_x = rink_left + rad
    max_x = rink_right - rad
    min_y = rink_top + rad
    max_y = rink_bottom - rad

    if $nx < min_x {
        $nx = min_x
        if $nvx < 0.0 {
            $nvx = (-$nvx) * bounce
            $hit = True
        }
    } else if $nx > max_x {
        $nx = max_x
        if $nvx > 0.0 {
            $nvx = (-$nvx) * bounce
            $hit = True
        }
    }

    if $ny < min_y {
        $ny = min_y
        if $nvy < 0.0 {
            $nvy = (-$nvy) * bounce
            $hit = True
        }
    } else if $ny > max_y {
        $ny = max_y
        if $nvy > 0.0 {
            $nvy = (-$nvy) * bounce
            $hit = True
        }
    }

    # Rounded corner circles
    inner_left = rink_left + corner_r
    inner_right = rink_right - corner_r
    inner_top = rink_top + corner_r
    inner_bot = rink_bottom - corner_r
    max_r = corner_r - rad

    in_left = $nx < inner_left
    in_right = $nx > inner_right
    in_top = $ny < inner_top
    in_bot = $ny > inner_bot

    if (in_left or in_right) and (in_top or in_bot) {
        cx = if in_left { inner_left } else { inner_right }
        cy = if in_top { inner_top } else { inner_bot }
        dx = $nx - cx
        dy = $ny - cy
        d = (dx * dx + dy * dy).sqrt()
        if d > max_r and d > 0.001 {
            ux = dx / d
            uy = dy / d
            $nx = cx + ux * max_r
            $ny = cy + uy * max_r
            vn = $nvx * ux + $nvy * uy
            if vn > 0.0 {
                $nvx = $nvx - (1.0 + bounce) * vn * ux
                $nvy = $nvy - (1.0 + bounce) * vn * uy
                $hit = True
            }
        }
    }

    { x: $nx, y: $ny, vx: $nvx, vy: $nvy, hit: $hit }
}

# Solid net cage collision (back and side bars; allows behind-the-net wrap-arounds!)
collide_net_box : F32, F32, F32, F32, F32, F32, Bool -> { x : F32, y : F32, vx : F32, vy : F32, hit_post : Bool, hit_net : Bool }
collide_net_box = |x, y, vx, vy, rad, bounce, is_top| {
    left_post = rink_cx - goal_half_w
    right_post = rink_cx + goal_half_w
    front_y = if is_top { top_goal_y } else { bot_goal_y }
    back_y = if is_top { top_goal_y - net_depth } else { bot_goal_y + net_depth }
    y_min = min_f32(front_y, back_y)
    y_max = max_f32(front_y, back_y)

    var $nx = x
    var $ny = y
    var $nvx = vx
    var $nvy = vy
    var $hit_post = False
    var $hit_net = False

    # Check the two front metal goalposts first!
    for post_x in [left_post, right_post] {
        dx = $nx - post_x
        dy = $ny - front_y
        d = (dx * dx + dy * dy).sqrt()
        min_d = rad + 2.5
        if d < min_d and d > 0.001 {
            ux = dx / d
            uy = dy / d
            $nx = post_x + ux * min_d
            $ny = front_y + uy * min_d
            vn = $nvx * ux + $nvy * uy
            if vn < 0.0 {
                $nvx = $nvx - (1.0 + bounce) * vn * ux
                $nvy = $nvy - (1.0 + bounce) * vn * uy
                $hit_post = True
            }
        }
    }

    # Outer box of the net (only blocks from outside: sides and back!)
    if $nx > left_post - rad and $nx < right_post + rad and $ny > y_min - rad and $ny < y_max + rad {
        # Compute penetration to left, right, back
        pen_l = $nx - (left_post - rad)
        pen_r = (right_post + rad) - $nx
        pen_back = if is_top { $ny - (y_min - rad) } else { (y_max + rad) - $ny }
        # Only push out if we're actually near back or sides (not coming through front mouth)
        coming_from_front = if is_top { $ny > front_y - 4.0 and $nx > left_post + 1.5 and $nx < right_post - 1.5 } else { $ny < front_y + 4.0 and $nx > left_post + 1.5 and $nx < right_post - 1.5 }
        if !coming_from_front {
            if pen_back <= pen_l and pen_back <= pen_r {
                $ny = if is_top { y_min - rad } else { y_max + rad }
                $nvy = (-$nvy) * 0.45
                $hit_net = True
            } else if pen_l < pen_r {
                $nx = left_post - rad
                if $nvx > 0.0 { $nvx = (-$nvx) * 0.55 }
                $hit_net = True
            } else {
                $nx = right_post + rad
                if $nvx < 0.0 { $nvx = (-$nvx) * 0.55 }
                $hit_net = True
            }
        }
    }

    { x: $nx, y: $ny, vx: $nvx, vy: $nvy, hit_post: $hit_post, hit_net: $hit_net }
}

# ==============================================================================
# 7. INITIALIZATION, ROSTER SPAWN & FACEOFF FORMATION
# ==============================================================================

role_for_slot : U32 -> Role
role_for_slot = |slot|
    if slot == 0 {
        C
    } else if slot == 1 {
        LW
    } else if slot == 2 {
        RD
    } else {
        G
    }

faceoff_pos : U32, Role, F32, F32 -> { x : F32, y : F32 }
faceoff_pos = |team, role, fx, fy| {
    # 3-on-3 + Goalies: C at dot, LW on left wing, RD trailing behind dot for crisp breakout!
    # Home (team 0) faces UP (stands below dot); Away (team 1) faces DOWN (stands above dot)
    s = if team == 0 { 1.0 } else { -1.0 }
    match role {
        G => { x: rink_cx, y: if team == 0 { bot_goal_y - 16.0 } else { top_goal_y + 16.0 } }
        C => { x: fx, y: fy + s * 13.0 }
        LW => { x: clamp_f32(rink_left + 28.0, rink_right - 28.0, fx - 54.0), y: clamp_f32(top_goal_y + 24.0, bot_goal_y - 24.0, fy + s * 20.0) }
        RW => { x: clamp_f32(rink_left + 28.0, rink_right - 28.0, fx + 54.0), y: clamp_f32(top_goal_y + 24.0, bot_goal_y - 24.0, fy + s * 20.0) }
        LD => { x: clamp_f32(rink_left + 32.0, rink_right - 32.0, fx - 24.0), y: clamp_f32(top_goal_y + 30.0, bot_goal_y - 30.0, fy + s * 48.0) }
        RD => { x: clamp_f32(rink_left + 32.0, rink_right - 32.0, fx + 22.0), y: clamp_f32(top_goal_y + 30.0, bot_goal_y - 30.0, fy + s * 48.0) }
    }
}

skater_mass : Role, U32 -> F32
skater_mass = |role, chk_stat| {
    base =
        match role {
            RD => 1.12
            LD => 1.12
            C => 1.00
            LW => 0.92
            RW => 0.92
            G => 1.18
        }
    base + (chk_stat.to_f32() - 3.0) * 0.055
}

# Convert physical collision momentum (speed x mass) into a hardware vibration duration in ms
momentum_rumble_ms : F32 -> U32
momentum_rumble_ms = |momentum|
    if momentum < 105.0 {
        0
    } else {
        # Linearly scales 105..300 momentum -> 45..260 ms haptic pulse!
        t = clamp_f32(0.0, 1.0, (momentum - 105.0) / 195.0)
        round_u32(45.0 + t * 215.0)
    }

build_skaters_for_faceoff : U32, U32, U32, F32, F32, F32 -> List(Skater)
build_skaters_for_faceoff = |home_team, away_team, home_line, home_stam, fx, fy| {
    var $list = []
    var $id = 0.U32
    while $id < 8 {
        team = if $id < 4 { 0 } else { 1 }
        slot = $id % 4
        role = role_for_slot(slot)
        tid = if team == 0 { home_team } else { away_team }
        sp_t = team_spec(tid)
        line = if team == 0 { home_line } else { 0 }
        pl = roster_player(tid, line, role)
        pos = faceoff_pos(team, role, fx, fy)
        stam = if team == 0 { home_stam } else { 0.92 }
        $list = List.append($list, {
            id: $id,
            team: team,
            role: role,
            num: pl.num,
            name: pl.name,
            x: pos.x,
            y: pos.y,
            vx: 0.0,
            vy: 0.0,
            dir_x: 0.0,
            dir_y: if team == 0 { -1.0 } else { 1.0 },
            mass: skater_mass(role, sp_t.chk_stat),
            stride_phase: 0.0,
            stamina: stam,
            knockdown_t: 0.0,
            check_cd: 0.0,
            poke_t: 0.0,
            spin_t: 0.0,
            windup_t: 0.0,
            shoot_anim_t: 0.0,
            one_timer_primed: False,
            lunge_t: 0.0,
            lunge_dir: 0.0,
            flash_t: 0.0,
            sub_pending: False,
        })
        $id = $id + 1
    }
    $list
}

zero_stats : Stats
zero_stats = {
    home_sog: 0,
    away_sog: 0,
    home_hits: 0,
    away_hits: 0,
    home_fow: 0,
    away_fow: 0,
    home_pass: 0,
    away_pass: 0,
    home_1t: 0,
    away_1t: 0,
}

empty_puck : F32, F32 -> Puck
empty_puck = |x, y| {
    x: x,
    y: y,
    z: 0.0,
    vx: 0.0,
    vy: 0.0,
    vz: 0.0,
    owner_id: -1,
    last_touch_id: -1,
    last_team: -1,
    pickup_cd: 0.0,
    pass_target_id: -1,
    pass_timer: 0.0,
    pass_aim_x: x,
    pass_aim_y: y,
    shot_power: 0.0,
    is_one_timer_shot: False,
    icing_armed_team: -1,
    icing_origin_x: x,
}

init : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> Model
init = |flags| {
    sd = Save.parse(flags.saved)
    saved_home = Save.get_u32(sd, "home", 26) % team_count
    saved_away_raw = Save.get_u32(sd, "away", 14) % team_count
    saved_away = if saved_away_raw == saved_home { (saved_home + 1) % team_count } else { saved_away_raw }
    saved_diff = Save.get_u32(sd, "diff", 1) % 3
    skaters = build_skaters_for_faceoff(saved_home, saved_away, 0, 1.0, rink_cx, rink_cy)
    {
        theme: flags.theme,
        screen: Menu,
        return_screen: Playing,
        menu_row: 4,
        home_team: saved_home,
        away_team: saved_away,
        period_mins: 2,
        difficulty: saved_diff,
        period: 1,
        clock_sec: 120.0,
        home_score: 0,
        away_score: 0,
        skaters: skaters,
        puck: empty_puck(rink_cx, rink_cy),
        controlled_id: 0,
        manual_goalie: False,
        cam_y: rink_cy - screen_h * 0.5,
        shake_t: 0.0,
        shake_mag: 0.0,
        crowd_hype: 0.0,
        cheer_active: False,
        cheer_pulse_t: 0.0,
        goal_light_t: 0.0,
        goal_light_top: True,
        banner_title: "",
        banner_sub: "",
        banner_t: 0.0,
        banner_col: Color.rgb(245, 200, 62),
        faceoff_x: rink_cx,
        faceoff_y: rink_cy,
        faceoff_t: 1.2,
        faceoff_dropped: False,
        celeb_t: 0.0,
        celeb_team: 0,
        active_line: 0,
        pending_line: 0,
        line_menu_open: False,
        line_menu_t: 0.0,
        line_stamina_0: 1.0,
        line_stamina_1: 1.0,
        line_stamina_2: 1.0,
        a_hold_t: 0.0,
        b_hold_t: 0.0,
        pause_cursor: 0,
        trail: [],
        particles: [],
        replay_buf: [],
        replay_rec_tick: 0,
        replay_idx: 0,
        replay_sub: 0.0,
        stats: zero_stats,
        career_wins: Save.get_u32(sd, "wins", 0),
        career_losses: Save.get_u32(sd, "losses", 0),
        career_goals: Save.get_u32(sd, "goals", 0),
        save_dirty: False,
        tick: 0,
        rng: if flags.seed == 0 { 19940614 } else { flags.seed },
        prev_pad: empty_pad,
    }
}

line_stamina : Model, U32 -> F32
line_stamina = |m, idx|
    if idx == 0 {
        m.line_stamina_0
    } else if idx == 1 {
        m.line_stamina_1
    } else {
        m.line_stamina_2
    }

start_new_match : Model -> Model
start_new_match = |m| {
    skaters = build_skaters_for_faceoff(m.home_team, m.away_team, 0, 1.0, rink_cx, rink_cy)
    {
        ..m,
        screen: Faceoff,
        period: 1,
        clock_sec: (m.period_mins * 60).to_f32(),
        home_score: 0,
        away_score: 0,
        skaters: skaters,
        puck: empty_puck(rink_cx, rink_cy),
        controlled_id: 0,
        manual_goalie: False,
        cam_y: rink_cy - screen_h * 0.5,
        shake_t: 0.0,
        shake_mag: 0.0,
        crowd_hype: 0.25,
        cheer_active: False,
        cheer_pulse_t: 0.0,
        goal_light_t: 0.0,
        banner_title: "1ST PERIOD FACEOFF",
        banner_sub: "TAP A OR B ON DROP!",
        banner_t: 1.6,
        banner_col: Color.rgb(72, 224, 255),
        faceoff_x: rink_cx,
        faceoff_y: rink_cy,
        faceoff_t: 1.15,
        faceoff_dropped: False,
        celeb_t: 0.0,
        active_line: 0,
        pending_line: 0,
        line_menu_open: False,
        line_menu_t: 0.0,
        line_stamina_0: 1.0,
        line_stamina_1: 1.0,
        line_stamina_2: 1.0,
        a_hold_t: 0.0,
        b_hold_t: 0.0,
        pause_cursor: 0,
        trail: [],
        particles: [],
        replay_buf: [],
        stats: zero_stats,
        save_dirty: True,
    }
}

setup_faceoff : Model, F32, F32, Str, Str, U32 -> Model
setup_faceoff = |m, fx, fy, title, sub, col| {
    # Apply any pending line change cleanly on the whistle!
    new_line = m.pending_line
    stam = line_stamina(m, new_line)
    skaters = build_skaters_for_faceoff(m.home_team, m.away_team, new_line, stam, fx, fy)
    {
        ..m,
        screen: Faceoff,
        active_line: new_line,
        skaters: skaters,
        puck: empty_puck(fx, fy),
        controlled_id: 0,
        manual_goalie: False,
        faceoff_x: fx,
        faceoff_y: fy,
        faceoff_t: 1.05,
        faceoff_dropped: False,
        banner_title: title,
        banner_sub: sub,
        banner_t: 1.4,
        banner_col: col,
        a_hold_t: 0.0,
        b_hold_t: 0.0,
        trail: [],
    }
}

# ==============================================================================
# 8. LIST & SKATER HELPERS
# ==============================================================================

get_skater : List(Skater), U32 -> Skater
get_skater = |skaters, idx|
    match List.get(skaters, idx.to_u64()) {
        Ok(s) => s
        Err(_) => {
            id: 0,
            team: 0,
            role: C,
            num: 99,
            name: "PLAYER",
            x: rink_cx,
            y: rink_cy,
            vx: 0.0,
            vy: 0.0,
            dir_x: 0.0,
            dir_y: -1.0,
            mass: 1.0,
            stride_phase: 0.0,
            stamina: 1.0,
            knockdown_t: 0.0,
            check_cd: 0.0,
            poke_t: 0.0,
            spin_t: 0.0,
            windup_t: 0.0,
            shoot_anim_t: 0.0,
            one_timer_primed: False,
            lunge_t: 0.0,
            lunge_dir: 0.0,
            flash_t: 0.0,
            sub_pending: False,
        }
    }

set_skater : List(Skater), U32, Skater -> List(Skater)
set_skater = |skaters, target_id, updated| {
    var $out = []
    for s in skaters {
        if s.id == target_id {
            $out = List.append($out, updated)
        } else {
            $out = List.append($out, s)
        }
    }
    $out
}

is_goalie : Role -> Bool
is_goalie = |r|
    match r {
        G => True
        _ => False
    }

skater_pose : Skater -> Pose
skater_pose = |s|
    if is_goalie(s.role) {
        if s.lunge_t > 0.0 { GoalieLunge } else { GoalieStand }
    } else if s.knockdown_t > 0.0 {
        Fallen
    } else if s.windup_t > 0.04 or s.one_timer_primed or s.shoot_anim_t > 0.0 {
        Windup
    } else {
        speed_sq = s.vx * s.vx + s.vy * s.vy
        if speed_sq > 140.0 and ((round_u32(s.stride_phase * 8.0) % 2) == 1) {
            StrideB
        } else {
            StrideA
        }
    }

pose_to_code : Pose -> U32
pose_to_code = |p|
    match p {
        StrideA => 0
        StrideB => 1
        Windup => 2
        Celebrate => 3
        Fallen => 4
        GoalieStand => 5
        GoalieLunge => 6
    }

code_to_suffix : U32 -> Str
code_to_suffix = |c|
    if c == 1 {
        "sb"
    } else if c == 2 {
        "wu"
    } else if c == 3 {
        "cl"
    } else if c == 4 {
        "fl"
    } else if c == 5 {
        "gs"
    } else if c == 6 {
        "gl"
    } else {
        "sa"
    }

find_closest_skater : List(Skater), U32, F32, F32, I32 -> U32
find_closest_skater = |skaters, team, tx, ty, exclude_id| {
    var $best_id = if team == 0 { 0 } else { 4 }
    var $best_d2 = 9999999.0
    for s in skaters {
        if s.team == team and !is_goalie(s.role) and u32_to_i32(s.id) != exclude_id {
            d2 = dist_sq(s.x, s.y, tx, ty)
            # Small penalty if knocked down so switch prefers upright skaters
            eff = if s.knockdown_t > 0.0 { d2 + 18000.0 } else { d2 }
            if eff < $best_d2 {
                $best_d2 = eff
                $best_id = s.id
            }
        }
    }
    $best_id
}

# Shared defense switch target: closest skater to puck, or next-closest if already controlling closest
next_switch_target : List(Skater), U32, F32, F32 -> U32
next_switch_target = |skaters, controlled_id, px, py| {
    closest = find_closest_skater(skaters, 0, px, py, -1)
    if closest != controlled_id {
        closest
    } else {
        find_closest_skater(skaters, 0, px, py, u32_to_i32(controlled_id))
    }
}

# Pick best pass target teammate in held aim direction
find_pass_target : List(Skater), Skater, F32, F32 -> I32
find_pass_target = |skaters, passer, aim_x, aim_y| {
    aim_len = (aim_x * aim_x + aim_y * aim_y).sqrt()
    has_aim = aim_len > 0.2
    ux = if has_aim { aim_x / aim_len } else { passer.dir_x }
    uy = if has_aim { aim_y / aim_len } else { passer.dir_y }

    var $best_id = -1.I32
    var $best_score = -999999.0
    for s in skaters {
        if s.team == passer.team and s.id != passer.id and !is_goalie(s.role) and s.knockdown_t <= 0.0 {
            dx = s.x - passer.x
            dy = s.y - passer.y
            d = (dx * dx + dy * dy).sqrt()
            if d > 16.0 and d < 320.0 {
                dot = (dx / d) * ux + (dy / d) * uy
                # Strongly reward alignment with aim direction, lightly penalize extreme distance
                score = dot * 220.0 - d * 0.35 + (if passer.team == 0 and dy < 0.0 { 22.0 } else if passer.team == 1 and dy > 0.0 { 22.0 } else { 0.0 })
                if score > $best_score {
                    $best_score = score
                    $best_id = u32_to_i32(s.id)
                }
            }
        }
    }
    $best_id
}

# Compute momentum-leading intercept point for a pass of speed `pass_spd` from passer to receiver
compute_pass_lead : Skater, Skater, F32 -> { x : F32, y : F32 }
compute_pass_lead = |passer, tgt, pass_spd| {
    spd = max_f32(140.0, pass_spd)
    d1 = dist(passer.x, passer.y, tgt.x, tgt.y)
    t1 = clamp_f32(0.05, 0.72, d1 / spd)
    lx1 = clamp_f32(rink_left + 20.0, rink_right - 20.0, tgt.x + tgt.vx * t1 * 0.78)
    ly1 = clamp_f32(rink_top + 22.0, rink_bottom - 22.0, tgt.y + tgt.vy * t1 * 0.78)
    d2 = dist(passer.x, passer.y, lx1, ly1)
    t2 = clamp_f32(0.05, 0.72, d2 / spd)
    lx2 = clamp_f32(rink_left + 20.0, rink_right - 20.0, tgt.x + tgt.vx * t2 * 0.78)
    ly2 = clamp_f32(rink_top + 22.0, rink_bottom - 22.0, tgt.y + tgt.vy * t2 * 0.78)
    # Keep inside rounded corners too
    inset = rink_inset_at_y(ly2)
    fx = clamp_f32(rink_left + inset + 16.0, rink_right - inset - 16.0, lx2)
    { x: fx, y: ly2 }
}

# Compute where a pass receiver should automagically skate to intercept an incoming puck cleanly
compute_puck_intercept : Skater, Puck -> { x : F32, y : F32 }
compute_puck_intercept = |sk, puck| {
    p_spd = (puck.vx * puck.vx + puck.vy * puck.vy).sqrt()
    if p_spd < 45.0 {
        { x: puck.x, y: puck.y }
    } else {
        d_now = dist(sk.x, sk.y, puck.x, puck.y)
        # Predict meeting point slightly ahead along the puck's live flight line
        t_meet = clamp_f32(0.0, 0.30, d_now / (p_spd + 135.0))
        proj_x = puck.x + puck.vx * t_meet
        proj_y = puck.y + puck.vy * t_meet
        # Blend smoothly with the initial momentum-lead aim spot when still far out
        w_aim = clamp_f32(0.0, 0.45, (d_now - 26.0) / 140.0)
        ix = proj_x * (1.0 - w_aim) + puck.pass_aim_x * w_aim
        iy = clamp_f32(rink_top + 18.0, rink_bottom - 18.0, proj_y * (1.0 - w_aim) + puck.pass_aim_y * w_aim)
        inset = rink_inset_at_y(iy)
        { x: clamp_f32(rink_left + inset + 14.0, rink_right - inset - 14.0, ix), y: iy }
    }
}

# Spawn ice-spray or hit sparks
add_spray : List(Particle), F32, F32, F32, F32, U32, U32 -> { list : List(Particle), rng : U32 }
add_spray = |particles, x, y, vx, vy, count, rng_in| {
    var $p = particles
    var $r = rng_in
    var $i = 0.U32
    while $i < count and List.len($p) < 48 {
        $r = next_rng($r)
        rx = (rng_unit($r) - 0.5) * 44.0
        $r = next_rng($r)
        ry = (rng_unit($r) - 0.5) * 44.0
        $p = List.append($p, {
            x: x,
            y: y,
            vx: vx + rx,
            vy: vy + ry,
            life: 0.28,
            max_life: 0.28,
            col: Color.rgb(248, 252, 255),
            size: 2.0,
        })
        $i = $i + 1
    }
    { list: $p, rng: $r }
}

add_hit_sparks : List(Particle), F32, F32, U32, U32 -> { list : List(Particle), rng : U32 }
add_hit_sparks = |particles, x, y, col, rng_in| {
    var $p = particles
    var $r = rng_in
    var $i = 0.U32
    while $i < 8 and List.len($p) < 56 {
        $r = next_rng($r)
        ang = rng_unit($r) * 6.28318
        $r = next_rng($r)
        spd = 38.0 + rng_unit($r) * 70.0
        c = if $i % 2 == 0 { col } else { Color.rgb(255, 246, 190) }
        $p = List.append($p, {
            x: x,
            y: y,
            vx: ang.cos() * spd,
            vy: ang.sin() * spd,
            life: 0.34,
            max_life: 0.34,
            col: c,
            size: 2.5,
        })
        $i = $i + 1
    }
    { list: $p, rng: $r }
}

queue_line_change : List(Skater), Bool -> List(Skater)
queue_line_change = |skaters, pending| {
    var $out = []
    for s in skaters {
        if s.team == 0 and !is_goalie(s.role) {
            $out = List.append($out, { ..s, sub_pending: pending })
        } else {
            $out = List.append($out, s)
        }
    }
    $out
}

any_sub_pending : List(Skater) -> Bool
any_sub_pending = |skaters| {
    var $any = False
    for s in skaters {
        if s.team == 0 and s.sub_pending {
            $any = True
        }
    }
    $any
}

record_replay_frame : Model -> List(ReplayFrame)
record_replay_frame = |m| {
    var $rsk = []
    for s in m.skaters {
        pose = if m.screen == GoalCeleb and s.team == m.celeb_team and !is_goalie(s.role) {
            Celebrate
        } else {
            skater_pose(s)
        }
        $rsk = List.append($rsk, {
            team: s.team,
            x: s.x,
            y: s.y,
            dir_x: s.dir_x,
            dir_y: s.dir_y,
            pose_code: pose_to_code(pose),
            is_goalie: is_goalie(s.role),
        })
    }
    snap = { cam_y: m.cam_y, px: m.puck.x, py: m.puck.y, skaters: $rsk }
    appended = List.append(m.replay_buf, snap)
    # Keep rolling window of last 64 snapshots (~3.2 seconds at 20Hz)
    if List.len(appended) > 64 {
        var $trimmed = []
        var $i = 1.U64
        while $i < List.len(appended) {
            match List.get(appended, $i) {
                Ok(fr) => { $trimmed = List.append($trimmed, fr) }
                Err(_) => {}
            }
            $i = $i + 1
        }
        $trimmed
    } else {
        appended
    }
}

# ==============================================================================
# 9. AI POSITIONING & DECISION TARGETS
# ==============================================================================

ai_home_target : Skater, Puck, Bool -> { x : F32, y : F32 }
ai_home_target = |s, puck, team_has_puck| {
    # Home (0) attacks UP (toward y=96); Away (1) attacks DOWN (toward y=560)
    atk_dir = if s.team == 0 { -1.0 } else { 1.0 }
    own_goal_y = if s.team == 0 { bot_goal_y } else { top_goal_y }

    # Lane X offsets
    lane_x =
        match s.role {
            LW => rink_cx - 72.0
            RW => rink_cx + 72.0
            C => rink_cx
            LD => rink_cx - 50.0
            RD => rink_cx + 50.0
            G => rink_cx
        }

    if team_has_puck {
        # Wide-open 3-on-3 offensive spacing! Teammates streak into opposite-side one-timer lanes
        # while holding the attacking blue line onside until the puck crosses!
        raw =
            match s.role {
                LW => {
                    tx = if puck.x > rink_cx { rink_cx - 66.0 } else { rink_cx + 52.0 }
                    ty = clamp_f32(top_goal_y + 22.0, bot_goal_y - 22.0, puck.y + atk_dir * 42.0)
                    { x: tx, y: ty }
                }
                RW => {
                    tx = if puck.x < rink_cx { rink_cx + 66.0 } else { rink_cx - 52.0 }
                    ty = clamp_f32(top_goal_y + 22.0, bot_goal_y - 22.0, puck.y + atk_dir * 42.0)
                    { x: tx, y: ty }
                }
                C => {
                    # Drive far-side slot / backdoor for explosive cross-ice one-timers!
                    tx = if puck.x < rink_cx { rink_cx + 62.0 } else { rink_cx - 62.0 }
                    ty = clamp_f32(top_goal_y + 26.0, bot_goal_y - 26.0, puck.y + atk_dir * 38.0)
                    { x: tx, y: ty }
                }
                LD => {
                    ty = clamp_f32(top_goal_y + 76.0, bot_goal_y - 76.0, puck.y - atk_dir * 58.0)
                    { x: rink_cx - 42.0, y: ty }
                }
                RD => {
                    # Trail cleanly in high slot / opposite point for bombs or quick backcheck!
                    tx = rink_cx + clamp_f32(-52.0, 52.0, (rink_cx - puck.x) * 0.45)
                    ty = clamp_f32(top_goal_y + 72.0, bot_goal_y - 72.0, puck.y - atk_dir * 54.0)
                    { x: tx, y: ty }
                }
                G => { x: rink_cx, y: own_goal_y + atk_dir * 16.0 }
            }
        # Hold the offensive blue line onside until the puck actually enters the zone!
        safe_y =
            if s.team == 0 and !is_goalie(s.role) and puck.y >= top_blue_y {
                max_f32(top_blue_y + 10.0, raw.y)
            } else if s.team == 1 and !is_goalie(s.role) and puck.y <= bot_blue_y {
                min_f32(bot_blue_y - 10.0, raw.y)
            } else {
                raw.y
            }
        { x: raw.x, y: safe_y }
    } else {
        # Crisp 3-on-3 defensive coverage: RD guards the middle slot, forwards cover wings!
        match s.role {
            LD => {
                ty = clamp_f32(top_goal_y + 28.0, bot_goal_y - 28.0, own_goal_y + atk_dir * 66.0 + (puck.y - own_goal_y) * 0.28)
                { x: clamp_f32(rink_left + 32.0, rink_right - 32.0, rink_cx + (puck.x - rink_cx) * 0.42), y: ty }
            }
            RD => {
                ty = clamp_f32(top_goal_y + 28.0, bot_goal_y - 28.0, own_goal_y + atk_dir * 66.0 + (puck.y - own_goal_y) * 0.28)
                { x: clamp_f32(rink_left + 32.0, rink_right - 32.0, rink_cx + (puck.x - rink_cx) * 0.42), y: ty }
            }
            _ => {
                ty = clamp_f32(top_goal_y + 34.0, bot_goal_y - 34.0, puck.y - atk_dir * 24.0)
                { x: clamp_f32(rink_left + 26.0, rink_right - 26.0, lane_x + (puck.x - rink_cx) * 0.34), y: ty }
            }
        }
    }
}

# ==============================================================================
# 10. MAIN UPDATE LOOP
# ==============================================================================

read_move_vec : Input.Pad -> { x : F32, y : F32 }
read_move_vec = |pad| {
    var $dx = (if pad.right { 1.0 } else { 0.0 }) - (if pad.left { 1.0 } else { 0.0 })
    var $dy = (if pad.down { 1.0 } else { 0.0 }) - (if pad.up { 1.0 } else { 0.0 })
    if $dx == 0.0 and $dy == 0.0 {
        if pad.lx.abs() > 0.22 { $dx = pad.lx }
        if pad.ly.abs() > 0.22 { $dy = pad.ly }
    }
    mag = ($dx * $dx + $dy * $dy).sqrt()
    if mag > 1.0 {
        { x: $dx / mag, y: $dy / mag }
    } else {
        { x: $dx, y: $dy }
    }
}

update : Model, Input.Pad, F32 -> { model : Model, sfx : List(Str), music : Str }
update = |m, pad, dt_ms| {
    dt = clamp_f32(0.004, 0.033, dt_ms / 1000.0)
    a_edge = pad.a and !m.prev_pad.a
    b_edge = pad.b and !m.prev_pad.b
    x_edge = pad.x and !m.prev_pad.x
    y_edge = pad.y and !m.prev_pad.y
    l_edge = pad.l and !m.prev_pad.l
    r_edge = pad.r and !m.prev_pad.r
    up_edge = pad.up and !m.prev_pad.up
    down_edge = pad.down and !m.prev_pad.down
    left_edge = pad.left and !m.prev_pad.left
    right_edge = pad.right and !m.prev_pad.right
    start_edge = pad.start and !m.prev_pad.start
    select_edge = pad.select and !m.prev_pad.select

    var $m = { ..m, tick: m.tick + 1, save_dirty: False }
    var $sfx = []

    # Decay common visual timers
    if $m.shake_t > 0.0 { $m = { ..$m, shake_t: max_f32(0.0, $m.shake_t - dt) } }
    if $m.crowd_hype > 0.0 { $m = { ..$m, crowd_hype: max_f32(0.0, $m.crowd_hype - dt * 0.28) } }
    if $m.goal_light_t > 0.0 { $m = { ..$m, goal_light_t: max_f32(0.0, $m.goal_light_t - dt) } }
    if $m.banner_t > 0.0 { $m = { ..$m, banner_t: max_f32(0.0, $m.banner_t - dt) } }

    # Sustained post-goal crowd cheering until the next puck drop!
    if $m.cheer_active and ($m.screen == GoalCeleb or $m.screen == Faceoff) {
        nc = $m.cheer_pulse_t - dt
        if nc <= 0.0 {
            $sfx = List.append($sfx, "crowd_cheer")
            $m = { ..$m, crowd_hype: 1.0, cheer_pulse_t: 0.66 }
        } else {
            $m = { ..$m, crowd_hype: 1.0, cheer_pulse_t: nc }
        }
    }

    # Update particles in all screens
    var $next_parts = []
    for pt in $m.particles {
        nl = pt.life - dt
        if nl > 0.0 {
            $next_parts = List.append($next_parts, {
                ..pt,
                x: pt.x + pt.vx * dt,
                y: pt.y + pt.vy * dt,
                vx: pt.vx * 0.92,
                vy: pt.vy * 0.92,
                life: nl,
            })
        }
    }
    $m = { ..$m, particles: $next_parts }

    match $m.screen {
        Menu => {
            if up_edge {
                $m = { ..$m, menu_row: if $m.menu_row == 0 { 4 } else { $m.menu_row - 1 } }
                $sfx = List.append($sfx, "ui_move")
            } else if down_edge {
                $m = { ..$m, menu_row: ($m.menu_row + 1) % 5 }
                $sfx = List.append($sfx, "ui_move")
            }

            if left_edge or right_edge or l_edge or r_edge {
                step_fwd = if r_edge { 5.U32 } else if l_edge { team_count - 5 } else if right_edge { 1.U32 } else { team_count - 1 }
                if $m.menu_row == 0 {
                    var $nh = ($m.home_team + step_fwd) % team_count
                    if $nh == $m.away_team { $nh = ($nh + (if right_edge or r_edge { 1 } else { team_count - 1 })) % team_count }
                    $m = { ..$m, home_team: $nh }
                    $sfx = List.append($sfx, "ui_tick")
                } else if $m.menu_row == 1 {
                    var $na = ($m.away_team + step_fwd) % team_count
                    if $na == $m.home_team { $na = ($na + (if right_edge or r_edge { 1 } else { team_count - 1 })) % team_count }
                    $m = { ..$m, away_team: $na }
                    $sfx = List.append($sfx, "ui_tick")
                } else if $m.menu_row == 2 and (left_edge or right_edge) {
                    np = if $m.period_mins == 2 {
                        if right_edge { 3 } else { 5 }
                    } else if $m.period_mins == 3 {
                        if right_edge { 5 } else { 2 }
                    } else {
                        if right_edge { 2 } else { 3 }
                    }
                    $m = { ..$m, period_mins: np }
                    $sfx = List.append($sfx, "ui_tick")
                } else if $m.menu_row == 3 and (left_edge or right_edge) {
                    nd = if right_edge { ($m.difficulty + 1) % 3 } else { ($m.difficulty + 2) % 3 }
                    $m = { ..$m, difficulty: nd }
                    $sfx = List.append($sfx, "ui_tick")
                }
            }

            if a_edge or start_edge {
                $m = start_new_match($m)
                $sfx = List.append($sfx, "whistle")
            }

            { model: { ..$m, prev_pad: pad }, sfx: $sfx, music: "stadium_rave" }
        }

        Pause => {
            if start_edge or b_edge {
                $m = { ..$m, screen: $m.return_screen }
                $sfx = List.append($sfx, "ui_back")
            } else if up_edge {
                $m = { ..$m, pause_cursor: if $m.pause_cursor == 0 { 3 } else { $m.pause_cursor - 1 } }
                $sfx = List.append($sfx, "ui_move")
            } else if down_edge {
                $m = { ..$m, pause_cursor: ($m.pause_cursor + 1) % 4 }
                $sfx = List.append($sfx, "ui_move")
            } else if a_edge {
                if $m.pause_cursor == 0 {
                    $m = { ..$m, screen: $m.return_screen }
                    $sfx = List.append($sfx, "ui_back")
                } else if $m.pause_cursor == 1 {
                    if List.len($m.replay_buf) > 4 {
                        $m = { ..$m, screen: Replay, replay_idx: 0, replay_sub: 0.0 }
                        $sfx = List.append($sfx, "ui_open")
                    } else {
                        $sfx = List.append($sfx, "ui_locked")
                    }
                } else if $m.pause_cursor == 2 {
                    $m = start_new_match($m)
                    $sfx = List.append($sfx, "whistle")
                } else {
                    $m = { ..$m, screen: Menu, menu_row: 4, cheer_active: False, cheer_pulse_t: 0.0 }
                    $sfx = List.append($sfx, "ui_back")
                }
            }
            { model: { ..$m, prev_pad: pad }, sfx: $sfx, music: "none" }
        }

        Replay => {
            if a_edge or b_edge or start_edge {
                $m = { ..$m, screen: $m.return_screen }
                $sfx = List.append($sfx, "ui_back")
            } else {
                # Advance slow-mo replay (~12 snapshots/sec vs 20Hz recorded = 0.6x slow-mo!)
                next_sub = $m.replay_sub + dt * 11.5
                if next_sub >= 1.0 {
                    ni = $m.replay_idx + 1
                    if ni.to_u64() >= List.len($m.replay_buf) {
                        $m = { ..$m, replay_idx: 0, replay_sub: 0.0 }
                    } else {
                        $m = { ..$m, replay_idx: ni, replay_sub: next_sub - 1.0 }
                    }
                } else {
                    $m = { ..$m, replay_sub: next_sub }
                }
            }
            { model: { ..$m, prev_pad: pad }, sfx: $sfx, music: "none" }
        }

        Faceoff => {
            if start_edge {
                $m = { ..$m, screen: Pause, return_screen: Faceoff, pause_cursor: 0 }
                $sfx = List.append($sfx, "ui_open")
            } else {
                # Smooth camera onto faceoff dot
                target_cam = clamp_f32(0.0, world_h - screen_h, $m.faceoff_y - screen_h * 0.5)
                $m = { ..$m, cam_y: $m.cam_y + (target_cam - $m.cam_y) * min_f32(1.0, dt * 8.0) }

                nt = $m.faceoff_t - dt
                $m = { ..$m, faceoff_t: nt }

                # Player can tap A or B in the final 0.35s drop window to win the draw!
                in_window = nt <= 0.35
                player_try = a_edge or b_edge

                if in_window and player_try {
                    # Human wins the faceoff cleanly back to LD/RD! Puck dropped -> silence goal cheer!
                    dir_x = if pad.right { 1.0 } else if pad.left { -1.0 } else { -0.35 }
                    p = $m.puck
                    st = $m.stats
                    $m = {
                        ..$m,
                        screen: Playing,
                        cheer_active: False,
                        cheer_pulse_t: 0.0,
                        puck: { ..p, vx: dir_x * 95.0, vy: 125.0, pickup_cd: 0.14, owner_id: -1, icing_armed_team: -1 },
                        stats: { ..st, home_fow: st.home_fow + 1 },
                        banner_title: "DRAW WON!",
                        banner_sub: "",
                        banner_t: 0.75,
                        banner_col: Color.rgb(68, 240, 148),
                    }
                    $sfx = List.append($sfx, "pass")
                } else if nt <= 0.0 {
                    # Puck drops! CPU chance based on difficulty — goal cheer ends on puck drop!
                    $m = { ..$m, rng: next_rng($m.rng) }
                    roll = rng_unit($m.rng)
                    cpu_thresh = if $m.difficulty == 0 { 0.35 } else if $m.difficulty == 1 { 0.55 } else { 0.72 }
                    p = $m.puck
                    st = $m.stats
                    if roll < cpu_thresh {
                        $m = {
                            ..$m,
                            screen: Playing,
                            cheer_active: False,
                            cheer_pulse_t: 0.0,
                            puck: { ..p, vx: (roll - 0.3) * 85.0, vy: -120.0, pickup_cd: 0.14, owner_id: -1, icing_armed_team: -1 },
                            stats: { ..st, away_fow: st.away_fow + 1 },
                        }
                    } else {
                        $m = {
                            ..$m,
                            screen: Playing,
                            cheer_active: False,
                            cheer_pulse_t: 0.0,
                            puck: { ..p, vx: (roll - 0.5) * 90.0, vy: 115.0, pickup_cd: 0.14, owner_id: -1, icing_armed_team: -1 },
                            stats: { ..st, home_fow: st.home_fow + 1 },
                        }
                    }
                    $sfx = List.append($sfx, "pass")
                }
            }
            { model: { ..$m, prev_pad: pad }, sfx: $sfx, music: if $m.cheer_active { "goal_chant" } else { "ice_drive" } }
        }

        GoalCeleb => {
            nt = $m.celeb_t - dt
            $m = { ..$m, celeb_t: nt, crowd_hype: max_f32($m.crowd_hype, 0.9) }

            # Celebratory skaters glide toward center/teammates with arms up
            var $next_sk = []
            for s in $m.skaters {
                if s.team == $m.celeb_team and !is_goalie(s.role) {
                    cx = rink_cx
                    cy = if $m.celeb_team == 0 { top_goal_y + 72.0 } else { bot_goal_y - 72.0 }
                    dx = cx - s.x
                    dy = cy - s.y
                    d = (dx * dx + dy * dy).sqrt()
                    nvx = if d > 28.0 { (dx / d) * 48.0 } else { s.vx * 0.92 }
                    nvy = if d > 28.0 { (dy / d) * 48.0 } else { s.vy * 0.92 }
                    $next_sk = List.append($next_sk, { ..s, x: s.x + nvx * dt, y: s.y + nvy * dt, vx: nvx, vy: nvy })
                } else {
                    $next_sk = List.append($next_sk, { ..s, vx: s.vx * 0.90, vy: s.vy * 0.90, x: s.x + s.vx * dt, y: s.y + s.vy * dt })
                }
            }
            $m = { ..$m, skaters: $next_sk }

            # Press Y during goal celebration to jump straight into Instant Replay!
            if y_edge and List.len($m.replay_buf) > 4 {
                $m = { ..$m, screen: Replay, return_screen: GoalCeleb, replay_idx: 0, replay_sub: 0.0 }
                $sfx = List.append($sfx, "ui_open")
            } else if nt <= 0.0 or a_edge or start_edge {
                # Sudden death OT ends immediately on goal!
                if $m.period >= 4 {
                    won = $m.home_score > $m.away_score
                    $m = {
                        ..$m,
                        screen: GameOver,
                        cheer_active: False,
                        cheer_pulse_t: 0.0,
                        career_wins: if won { $m.career_wins + 1 } else { $m.career_wins },
                        career_losses: if won { $m.career_losses } else { $m.career_losses + 1 },
                        save_dirty: True,
                    }
                    $sfx = List.append($sfx, "buzzer")
                } else {
                    $m = setup_faceoff($m, rink_cx, rink_cy, "CENTER ICE FACEOFF", "TAP A OR B ON DROP", Color.rgb(72, 224, 255))
                    $sfx = List.append($sfx, "whistle")
                }
            }
            { model: { ..$m, prev_pad: pad }, sfx: $sfx, music: "goal_chant" }
        }

        PeriodEnd => {
            if a_edge or start_edge {
                next_p = $m.period + 1
                is_ot = next_p >= 4
                title = if is_ot { "OVERTIME FACEOFF!" } else { "${period_label(next_p)} PERIOD FACEOFF" }
                sub = if is_ot { "NEXT GOAL WINS!" } else { "FRESH LINES ON ICE" }
                # Rest all lines between periods!
                rested = {
                    ..$m,
                    period: next_p,
                    clock_sec: if is_ot { 120.0 } else { ($m.period_mins * 60).to_f32() },
                    line_stamina_0: 1.0,
                    line_stamina_1: 1.0,
                    line_stamina_2: 1.0,
                }
                $m = setup_faceoff(rested, rink_cx, rink_cy, title, sub, Color.rgb(255, 214, 72))
                $sfx = List.append($sfx, "whistle")
            }
            { model: { ..$m, prev_pad: pad }, sfx: $sfx, music: "stadium_rave" }
        }

        GameOver => {
            if a_edge or start_edge {
                $m = start_new_match($m)
                $sfx = List.append($sfx, "whistle")
            } else if b_edge {
                $m = { ..$m, screen: Menu, menu_row: 4 }
                $sfx = List.append($sfx, "ui_back")
            }
            { model: { ..$m, prev_pad: pad }, sfx: $sfx, music: "stadium_rave" }
        }

        Playing => {
            if start_edge {
                $m = { ..$m, screen: Pause, return_screen: Playing, pause_cursor: 0 }
                $sfx = List.append($sfx, "ui_open")
                { model: { ..$m, prev_pad: pad }, sfx: $sfx, music: "none" }
            } else {
                res = update_playing($m, pad, dt, a_edge, b_edge, x_edge, y_edge, l_edge, r_edge, select_edge)
                { model: { ..res.model, prev_pad: pad }, sfx: List.concat($sfx, res.sfx), music: "ice_drive" }
            }
        }
    }
}

update_playing : Model, Input.Pad, F32, Bool, Bool, Bool, Bool, Bool, Bool, Bool -> { model : Model, sfx : List(Str) }
update_playing = |m_in, pad, dt, a_edge, b_edge, x_edge, y_edge, l_edge, r_edge, select_edge| {
    var $m = m_in
    var $sfx = []

    # ------------------------------------------------------------------
    # A. Period Clock & Line Change / Fatigue Overlay
    # ------------------------------------------------------------------
    new_clock = $m.clock_sec - dt
    if new_clock <= 0.0 {
        if $m.period < 3 {
            $sfx = List.append($sfx, "buzzer")
            {
                model: {
                    ..$m,
                    clock_sec: 0.0,
                    screen: PeriodEnd,
                    banner_title: "END OF ${period_label($m.period)}",
                    banner_sub: "PRESS A FOR NEXT PERIOD",
                    banner_t: 2.0,
                    banner_col: Color.rgb(255, 210, 72),
                },
                sfx: $sfx,
            }
        } else if $m.home_score == $m.away_score and $m.period == 3 {
            $sfx = List.append($sfx, "buzzer")
            {
                model: {
                    ..$m,
                    clock_sec: 0.0,
                    screen: PeriodEnd,
                    banner_title: "TIED! OVERTIME!",
                    banner_sub: "NEXT GOAL WINS",
                    banner_t: 2.0,
                    banner_col: Color.rgb(255, 92, 134),
                },
                sfx: $sfx,
            }
        } else {
            won = $m.home_score > $m.away_score
            $sfx = List.append($sfx, "buzzer")
            {
                model: {
                    ..$m,
                    clock_sec: 0.0,
                    screen: GameOver,
                    career_wins: if won { $m.career_wins + 1 } else { $m.career_wins },
                    career_losses: if won { $m.career_losses } else { $m.career_losses + 1 },
                    save_dirty: True,
                },
                sfx: $sfx,
            }
        }
    } else {
        $m = { ..$m, clock_sec: new_clock }

        # Line change overlay controls (L / R / SELECT) — queues skaters to swap at the Home Bench!
        if l_edge or r_edge or select_edge {
            if !$m.line_menu_open {
                $m = { ..$m, line_menu_open: True, line_menu_t: 3.4 }
                $sfx = List.append($sfx, "ui_open")
            } else {
                next_l = if l_edge { ($m.pending_line + 2) % 3 } else { ($m.pending_line + 1) % 3 }
                needs_sub = next_l != $m.active_line
                $m = {
                    ..$m,
                    pending_line: next_l,
                    line_menu_t: 2.8,
                    skaters: queue_line_change($m.skaters, needs_sub),
                }
                $sfx = List.append($sfx, "ui_tick")
            }
        } else if $m.line_menu_open {
            nt = $m.line_menu_t - dt
            $m = { ..$m, line_menu_t: max_f32(0.0, nt), line_menu_open: nt > 0.0 }
        }

        # Stamina drain for active Home line, recovery for benched lines
        drain = dt * (if pad.y { 0.075 } else { 0.018 })
        recov = dt * 0.085
        ls0 = clamp_f32(0.18, 1.0, if $m.active_line == 0 { $m.line_stamina_0 - drain } else { $m.line_stamina_0 + recov })
        ls1 = clamp_f32(0.18, 1.0, if $m.active_line == 1 { $m.line_stamina_1 - drain } else { $m.line_stamina_1 + recov })
        ls2 = clamp_f32(0.18, 1.0, if $m.active_line == 2 { $m.line_stamina_2 - drain } else { $m.line_stamina_2 + recov })
        $m = { ..$m, line_stamina_0: ls0, line_stamina_1: ls1, line_stamina_2: ls2 }
        active_stam = line_stamina($m, $m.active_line)

        # ------------------------------------------------------------------
        # B. Manual Goalie Toggle (X)
        # ------------------------------------------------------------------
        if x_edge {
            if $m.manual_goalie {
                near = find_closest_skater($m.skaters, 0, $m.puck.x, $m.puck.y, -1)
                $m = { ..$m, manual_goalie: False, controlled_id: near }
                $sfx = List.append($sfx, "ui_back")
            } else {
                $m = { ..$m, manual_goalie: True, controlled_id: 3 }
                $sfx = List.append($sfx, "ui_open")
            }
        }

        # Auto-assign controlled skater if a Home skater owns the puck
        if $m.puck.owner_id >= 0 and $m.puck.owner_id < 4 {
            oid = i32_to_u32($m.puck.owner_id)
            $m = { ..$m, controlled_id: oid, manual_goalie: oid == 3 }
        }

        # ------------------------------------------------------------------
        # C. Player Actions (Offense / Defense / One-Timer / Manual Goalie)
        # ------------------------------------------------------------------
        move = read_move_vec(pad)
        puck_owner = $m.puck.owner_id
        home_has_puck = puck_owner >= 0 and puck_owner < 4
        ctrl = get_skater($m.skaters, $m.controlled_id)

        # Track A/B button holds for wrist vs slap shot and flip pass
        a_released = !pad.a and $m.prev_pad.a
        b_released = !pad.b and $m.prev_pad.b
        prev_a_hold = $m.a_hold_t
        prev_b_hold = $m.b_hold_t
        $m = {
            ..$m,
            a_hold_t: if pad.a { min_f32(1.0, $m.a_hold_t + dt) } else { 0.0 },
            b_hold_t: if pad.b { min_f32(1.0, $m.b_hold_t + dt) } else { 0.0 },
        }

        # ONE-TIMER PRIMING: Holding/pressing A while a Home pass is in flight!
        if !home_has_puck and $m.puck.pass_target_id >= 0 and $m.puck.pass_target_id < 3 and $m.puck.pass_timer > 0.0 {
            tid = i32_to_u32($m.puck.pass_target_id)
            if pad.a {
                tgt = get_skater($m.skaters, tid)
                if !tgt.one_timer_primed {
                    $m = { ..$m, skaters: set_skater($m.skaters, tid, { ..tgt, one_timer_primed: True, windup_t: 0.25 }) }
                }
            }
        }

        # OFFENSE WITH PUCK
        if home_has_puck and ctrl.knockdown_t <= 0.0 {
            # Hold A to wind up slap shot
            if pad.a and !is_goalie(ctrl.role) {
                $m = { ..$m, skaters: set_skater($m.skaters, ctrl.id, { ..ctrl, windup_t: min_f32(0.7, ctrl.windup_t + dt) }) }
            }

            # Release A -> Charged Shot (scaled smoothly from quick wrist snap to blazing slap bomb!)
            if a_released {
                charge = clamp_f32(0.0, 1.0, prev_a_hold / 0.55)
                is_slap = charge >= 0.25
                power = 0.30 + charge * 0.70
                # Aim toward top net corners using D-pad left/right!
                aim_corner_x = rink_cx + move.x * (goal_half_w - 3.5)
                aim_y = if is_goalie(ctrl.role) { rink_cy } else { top_goal_y - 6.0 }
                dx = aim_corner_x - ctrl.x
                dy = aim_y - ctrl.y
                d = max_f32(1.0, (dx * dx + dy * dy).sqrt())
                sp = team_spec($m.home_team)
                shot_bonus = 1.0 + (sp.sht_stat.to_f32() - 3.0) * 0.05
                spd = (255.0 + charge * 185.0) * shot_bonus * (0.85 + active_stam * 0.15)
                svx = (dx / d) * spd
                svy = (dy / d) * spd
                arm_ice = if ctrl.y > rink_cy + 4.0 and svy < -30.0 { 0.I32 } else { -1.I32 }
                p = $m.puck
                st = $m.stats
                $m = {
                    ..$m,
                    puck: {
                        ..p,
                        x: ctrl.x + (dx / d) * 10.0,
                        y: ctrl.y + (dy / d) * 10.0,
                        vx: svx,
                        vy: svy,
                        owner_id: -1,
                        last_touch_id: u32_to_i32(ctrl.id),
                        last_team: 0,
                        pickup_cd: 0.18,
                        pass_target_id: -1,
                        pass_timer: 0.0,
                        shot_power: power,
                        is_one_timer_shot: False,
                        icing_armed_team: arm_ice,
                        icing_origin_x: ctrl.x,
                    },
                    skaters: set_skater($m.skaters, ctrl.id, { ..ctrl, windup_t: 0.0, shoot_anim_t: 0.24, dir_x: dx / d, dir_y: dy / d }),
                    stats: if !is_goalie(ctrl.role) and ctrl.y < bot_blue_y { { ..st, home_sog: st.home_sog + 1 } } else { st },
                    shake_t: if charge >= 0.65 { 0.12 } else { $m.shake_t },
                    shake_mag: if charge >= 0.65 { 2.4 } else { $m.shake_mag },
                }
                $sfx = List.append($sfx, if is_slap { "slap_shot" } else { "wrist_shot" })
            } else if b_released {
                # Charged Pass / Saucer Pass ("SAUCE") to teammate closest to held direction!
                # Charging B >= 55% lofts an airborne saucer pass that sails right over defenders' sticks!
                tgt_i = find_pass_target($m.skaters, ctrl, move.x, move.y)
                p_charge = clamp_f32(0.0, 1.0, prev_b_hold / 0.45)
                is_sauce = p_charge >= 0.55
                sauce_z = if is_sauce { 1.4 } else { 0.0 }
                sauce_vz = if is_sauce { 34.0 + p_charge * 18.0 } else { 0.0 }
                p = $m.puck
                if tgt_i >= 0 {
                    tgt = get_skater($m.skaters, i32_to_u32(tgt_i))
                    spd = 195.0 + p_charge * 145.0
                    # Factor receiver's live momentum & flight time to lead them cleanly into stride!
                    lead = compute_pass_lead(ctrl, tgt, spd)
                    dx = lead.x - ctrl.x
                    dy = lead.y - ctrl.y
                    d = max_f32(1.0, (dx * dx + dy * dy).sqrt())
                    pvx = (dx / d) * spd
                    pvy = (dy / d) * spd
                    arm_ice = if ctrl.y > rink_cy + 4.0 and pvy < -30.0 { 0.I32 } else { -1.I32 }
                    st = $m.stats
                    $m = {
                        ..$m,
                        puck: {
                            ..p,
                            x: ctrl.x + (dx / d) * 10.0,
                            y: ctrl.y + (dy / d) * 10.0,
                            z: sauce_z,
                            vx: pvx,
                            vy: pvy,
                            vz: sauce_vz,
                            owner_id: -1,
                            last_touch_id: u32_to_i32(ctrl.id),
                            last_team: 0,
                            pickup_cd: 0.14,
                            pass_target_id: tgt_i,
                            pass_timer: 1.15,
                            pass_aim_x: lead.x,
                            pass_aim_y: lead.y,
                            shot_power: 0.25 + p_charge * 0.55,
                            is_one_timer_shot: False,
                            icing_armed_team: arm_ice,
                            icing_origin_x: ctrl.x,
                        },
                        controlled_id: i32_to_u32(tgt_i),
                        manual_goalie: False,
                        skaters: set_skater($m.skaters, ctrl.id, { ..ctrl, windup_t: 0.0, shoot_anim_t: 0.16, dir_x: dx / d, dir_y: dy / d }),
                        stats: { ..st, home_pass: st.home_pass + 1 },
                    }
                    $sfx = List.append($sfx, "pass")
                } else {
                    # Dump / saucer flip puck up the boards scaled by charge
                    ux = if move.x.abs() + move.y.abs() > 0.2 { move.x } else { 0.0 }
                    uy = if move.x.abs() + move.y.abs() > 0.2 { move.y } else { -1.0 }
                    spd = 195.0 + p_charge * 135.0
                    dvx = ux * spd
                    dvy = uy * spd
                    arm_ice = if ctrl.y > rink_cy + 4.0 and dvy < -30.0 { 0.I32 } else { -1.I32 }
                    $m = {
                        ..$m,
                        puck: {
                            ..p,
                            z: sauce_z,
                            vx: dvx,
                            vy: dvy,
                            vz: sauce_vz,
                            owner_id: -1,
                            last_touch_id: u32_to_i32(ctrl.id),
                            last_team: 0,
                            pickup_cd: 0.18,
                            shot_power: 0.25 + p_charge * 0.50,
                            icing_armed_team: arm_ice,
                            icing_origin_x: ctrl.x,
                        },
                    }
                    $sfx = List.append($sfx, "pass")
                }
            } else if y_edge and !is_goalie(ctrl.role) and ctrl.spin_t <= 0.0 {
                # Protective spin-o-rama dodge when a defender is close!
                var $near_def = False
                for opp in $m.skaters {
                    if opp.team == 1 and dist_sq(ctrl.x, ctrl.y, opp.x, opp.y) < 34.0 * 34.0 {
                        $near_def = True
                    }
                }
                if $near_def {
                    $m = { ..$m, skaters: set_skater($m.skaters, ctrl.id, { ..ctrl, spin_t: 0.32 }) }
                    spr = add_spray($m.particles, ctrl.x, ctrl.y + 6.0, -ctrl.vx * 0.2, -ctrl.vy * 0.2, 5, $m.rng)
                    $m = { ..$m, particles: spr.list, rng: spr.rng }
                    $sfx = List.append($sfx, "skate_scrape")
                }
            }
        } else {
            # DEFENSE / LOOSE PUCK CONTROLS
            if b_edge and !$m.manual_goalie {
                # Switch active star to closest skater to puck (or next-closest if already closest)!
                near = next_switch_target($m.skaters, $m.controlled_id, $m.puck.x, $m.puck.y)
                if near != $m.controlled_id {
                    $m = { ..$m, controlled_id: near }
                    $sfx = List.append($sfx, "ui_tick")
                }
            }

            # Manual Goalie Lunge / Stack the Pads (A)
            if a_edge and $m.manual_goalie and ctrl.lunge_t <= 0.0 {
                ldir = if move.x < -0.15 { -1.0 } else if move.x > 0.15 { 1.0 } else if $m.puck.x < ctrl.x { -1.0 } else { 1.0 }
                $m = {
                    ..$m,
                    skaters: set_skater($m.skaters, 3, { ..ctrl, lunge_t: 0.36, lunge_dir: ldir, vx: ldir * 165.0 }),
                }
                $sfx = List.append($sfx, "save")
            }

            # Body Check (close) or Stick Poke / Hook (medium range) on A!
            if a_edge and !$m.manual_goalie and ctrl.knockdown_t <= 0.0 and ctrl.check_cd <= 0.0 {
                # Find nearest opponent skater
                var $opp_id = -1.I32
                var $opp_d = 999.0
                for opp in $m.skaters {
                    if opp.team == 1 and !is_goalie(opp.role) and opp.knockdown_t <= 0.0 {
                        d = dist(ctrl.x, ctrl.y, opp.x, opp.y)
                        if d < $opp_d {
                            $opp_d = d
                            $opp_id = u32_to_i32(opp.id)
                        }
                    }
                }

                if $opp_id >= 0 and $opp_d <= 30.0 {
                    # SHOULDER BODY CHECK — scaled by true physical momentum (speed x mass)!
                    opp = get_skater($m.skaters, i32_to_u32($opp_id))
                    dx = opp.x - ctrl.x
                    dy = opp.y - ctrl.y
                    d = max_f32(1.0, (dx * dx + dy * dy).sqrt())
                    ux = dx / d
                    uy = dy / d
                    rel_vx = (ctrl.vx + ux * 85.0) - opp.vx
                    rel_vy = (ctrl.vy + uy * 85.0) - opp.vy
                    rel_spd = (rel_vx * rel_vx + rel_vy * rel_vy).sqrt()
                    momentum = ctrl.mass * rel_spd
                    knock_impulse = clamp_f32(135.0, 265.0, momentum * 0.92 / max_f32(0.75, opp.mass))
                    knock_dur = clamp_f32(0.75, 1.45, 0.65 + (momentum / 280.0) * 0.80)
                    is_crushing = momentum >= 220.0
                    upd_ctrl = { ..ctrl, vx: ux * 155.0, vy: uy * 155.0, dir_x: ux, dir_y: uy, check_cd: 0.55 }
                    upd_opp = { ..opp, vx: ux * knock_impulse, vy: uy * knock_impulse, knockdown_t: knock_dur, flash_t: 0.22 }
                    sk1 = set_skater($m.skaters, ctrl.id, upd_ctrl)
                    sk2 = set_skater(sk1, opp.id, upd_opp)
                    sp = add_hit_sparks($m.particles, (ctrl.x + opp.x) * 0.5, (ctrl.y + opp.y) * 0.5, if is_crushing { Color.rgb(255, 128, 52) } else { Color.rgb(72, 232, 255) }, $m.rng)
                    st = $m.stats
                    p = $m.puck
                    new_puck =
                        if p.owner_id == u32_to_i32(opp.id) {
                            { ..p, owner_id: -1, pickup_cd: 0.26, vx: ux * 135.0 + 35.0, vy: uy * 135.0, shot_power: 0.30 }
                        } else {
                            p
                        }
                    hit_label = if is_crushing { "CRUSHING HIT!" } else { "BIG HIT!" }
                    hit_shake = clamp_f32(2.4, 5.5, 2.0 + (momentum / 260.0) * 3.2)
                    $m = {
                        ..$m,
                        skaters: sk2,
                        puck: new_puck,
                        particles: sp.list,
                        rng: sp.rng,
                        shake_t: if is_crushing { 0.26 } else { 0.18 },
                        shake_mag: hit_shake,
                        crowd_hype: min_f32(1.0, $m.crowd_hype + (if is_crushing { 0.65 } else { 0.42 })),
                        stats: { ..st, home_hits: st.home_hits + 1 },
                        banner_title: if $m.banner_t <= 0.1 { hit_label } else { $m.banner_title },
                        banner_sub: if $m.banner_t <= 0.1 { "#${U32.to_str(ctrl.num)} ${ctrl.name}" } else { $m.banner_sub },
                        banner_t: if $m.banner_t <= 0.1 { 0.90 } else { $m.banner_t },
                        banner_col: if $m.banner_t <= 0.1 { if is_crushing { Color.rgb(255, 86, 72) } else { Color.rgb(255, 162, 54) } } else { $m.banner_col },
                    }
                    $sfx = List.append($sfx, "body_check")
                    rms = momentum_rumble_ms(momentum)
                    if rms > 0 {
                        $sfx = List.append($sfx, Audio.rumble(rms))
                    }
                } else {
                    # STICK POKE / HOOK CHECK (reaches out to knock puck loose!)
                    dx = $m.puck.x - ctrl.x
                    dy = $m.puck.y - ctrl.y
                    d = max_f32(1.0, (dx * dx + dy * dy).sqrt())
                    ux = dx / d
                    uy = dy / d
                    upd_ctrl = { ..ctrl, poke_t: 0.22, check_cd: 0.35, dir_x: ux, dir_y: uy, vx: ctrl.vx + ux * 45.0, vy: ctrl.vy + uy * 45.0 }
                    var $np = $m.puck
                    if d <= 42.0 and $np.owner_id >= 4 {
                        $np = { ..$np, owner_id: -1, pickup_cd: 0.24, vx: ux * 115.0, vy: uy * 115.0 }
                        $sfx = List.append($sfx, "pass")
                    }
                    $m = { ..$m, skaters: set_skater($m.skaters, ctrl.id, upd_ctrl), puck: $np }
                    $sfx = List.append($sfx, "poke")
                }
            }
        }

        # ------------------------------------------------------------------
        # D. Update All 12 Skaters & Goalies (Physics + AI)
        # ------------------------------------------------------------------
        diff_scale = if $m.difficulty == 0 { 0.78 } else if $m.difficulty == 1 { 0.95 } else { 1.12 }
        home_sp = team_spec($m.home_team)
        away_sp = team_spec($m.away_team)
        # Determine which CPU skater is the primary puck chaser when Away doesn't own puck
        cpu_chaser = find_closest_skater($m.skaters, 1, $m.puck.x, $m.puck.y, -1)

        var $updated_skaters = []
        var $puck = $m.puck
        var $stats = $m.stats
        var $parts = $m.particles
        var $rng = $m.rng

        for s in $m.skaters {
            var $sk = {
                ..s,
                knockdown_t: max_f32(0.0, s.knockdown_t - dt),
                check_cd: max_f32(0.0, s.check_cd - dt),
                poke_t: max_f32(0.0, s.poke_t - dt),
                spin_t: max_f32(0.0, s.spin_t - dt),
                shoot_anim_t: max_f32(0.0, s.shoot_anim_t - dt),
                lunge_t: max_f32(0.0, s.lunge_t - dt),
                flash_t: max_f32(0.0, s.flash_t - dt),
                stamina: if s.team == 0 { active_stam } else { s.stamina },
            }

            if $sk.one_timer_primed and ($puck.pass_timer <= 0.0 or $puck.pass_target_id != u32_to_i32($sk.id)) {
                $sk = { ..$sk, one_timer_primed: False, windup_t: 0.0 }
            }

            if $sk.knockdown_t > 0.0 {
                # Sliding helplessly on the ice after a body check!
                $sk = { ..$sk, vx: $sk.vx * 0.94, vy: $sk.vy * 0.94 }
            } else if is_goalie($sk.role) {
                # GOALIE MOVEMENT (Manual for Home if toggled, otherwise smart crease AI)
                own_line_y = if $sk.team == 0 { bot_goal_y } else { top_goal_y }
                crease_front_y = if $sk.team == 0 { bot_goal_y - 24.0 } else { top_goal_y + 24.0 }
                min_gy = min_f32(own_line_y - 4.0, crease_front_y)
                max_gy = max_f32(own_line_y + 4.0, crease_front_y)

                if $sk.team == 0 and $m.manual_goalie {
                    if $sk.lunge_t > 0.0 {
                        $sk = { ..$sk, vx: $sk.vx * 0.92, vy: $sk.vy * 0.85 }
                    } else {
                        g_spd = 135.0
                        $sk = {
                            ..$sk,
                            vx: $sk.vx + (move.x * g_spd - $sk.vx) * min_f32(1.0, dt * 12.0),
                            vy: $sk.vy + (move.y * g_spd - $sk.vy) * min_f32(1.0, dt * 12.0),
                        }
                    }
                } else {
                    # AI Goalie tracks puck angle across crease
                    g_stat = if $sk.team == 0 { home_sp.gk_stat.to_f32() } else { away_sp.gk_stat.to_f32() }
                    track_x = clamp_f32(rink_cx - goal_half_w + 3.0, rink_cx + goal_half_w - 3.0, rink_cx + ($puck.x - rink_cx) * 0.28)
                    puck_near = ($puck.y - own_line_y).abs() < 150.0
                    track_y = if $sk.team == 0 {
                        if puck_near { bot_goal_y - 17.0 } else { bot_goal_y - 11.0 }
                    } else {
                        if puck_near { top_goal_y + 17.0 } else { top_goal_y + 11.0 }
                    }
                    g_speed = (84.0 + g_stat * 11.0) * (if $sk.team == 1 { diff_scale } else { 1.0 })
                    dx = track_x - $sk.x
                    dy = track_y - $sk.y
                    $sk = {
                        ..$sk,
                        vx: clamp_f32(-g_speed, g_speed, dx * 7.5),
                        vy: clamp_f32(-g_speed * 0.7, g_speed * 0.7, dy * 6.5),
                        dir_x: 0.0,
                        dir_y: if $sk.team == 0 { -1.0 } else { 1.0 },
                    }
                }

                # Clamp goalie near crease
                nx = clamp_f32(rink_cx - goal_half_w - 8.0, rink_cx + goal_half_w + 8.0, $sk.x + $sk.vx * dt)
                ny = clamp_f32(min_gy, max_gy, $sk.y + $sk.vy * dt)
                $sk = { ..$sk, x: nx, y: ny }
            } else if $sk.id == $m.controlled_id and !$m.manual_goalie {
                # HUMAN CONTROLLED SKATER (Responsive 8-way with ice glide + automagic pass-receive intercept!)
                stat_spd = 122.0 + home_sp.spd_stat.to_f32() * 6.0
                burst = if pad.y and $sk.stamina > 0.22 { 1.32 } else { 1.0 }
                wind_slow = if $sk.windup_t > 0.05 { 0.78 } else { 1.0 }
                max_spd = stat_spd * burst * wind_slow * (0.78 + $sk.stamina * 0.24)
                is_receiving_pass = $puck.owner_id < 0 and $puck.pass_target_id == u32_to_i32($sk.id) and $puck.pass_timer > 0.0

                if is_receiving_pass {
                    # Automagically carve straight onto the puck's momentum-led arrival spot!
                    ic = compute_puck_intercept($sk, $puck)
                    idx = ic.x - $sk.x
                    idy = ic.y - $sk.y
                    idist = (idx * idx + idy * idy).sqrt()
                    rec_spd = max_spd * 1.14
                    if idist > 3.5 {
                        ux = idx / idist
                        uy = idy / idist
                        # Allow light human nudge while keeping strong automagic puck tracking
                        des_vx = (ux * min_f32(rec_spd, idist * 6.5)) * 0.85 + (move.x * max_spd) * 0.15
                        des_vy = (uy * min_f32(rec_spd, idist * 6.5)) * 0.85 + (move.y * max_spd) * 0.15
                        $sk = {
                            ..$sk,
                            vx: $sk.vx + (des_vx - $sk.vx) * min_f32(1.0, dt * 11.0),
                            vy: $sk.vy + (des_vy - $sk.vy) * min_f32(1.0, dt * 11.0),
                            dir_x: ux,
                            dir_y: uy,
                        }
                    } else {
                        # Square up to face the incoming puck!
                        pdx = $puck.x - $sk.x
                        pdy = $puck.y - $sk.y
                        pd = max_f32(1.0, (pdx * pdx + pdy * pdy).sqrt())
                        $sk = { ..$sk, vx: $sk.vx * 0.86, vy: $sk.vy * 0.86, dir_x: pdx / pd, dir_y: pdy / pd }
                    }
                } else {
                    has_input = move.x.abs() + move.y.abs() > 0.15
                    if has_input {
                        accel = 520.0 * (if pad.y { 1.25 } else { 1.0 })
                        # Sharp edge cut check -> kick up ice spray!
                        cur_spd = ($sk.vx * $sk.vx + $sk.vy * $sk.vy).sqrt()
                        if cur_spd > 75.0 {
                            dot = ($sk.vx / cur_spd) * move.x + ($sk.vy / cur_spd) * move.y
                            if dot < -0.25 and ($m.tick % 4 == 0) {
                                spr = add_spray($parts, $sk.x, $sk.y + 6.0, -$sk.vx * 0.25, -$sk.vy * 0.25, 3, $rng)
                                $parts = spr.list
                                $rng = spr.rng
                                $sfx = List.append($sfx, "skate_scrape")
                            }
                        }
                        nvx = $sk.vx + move.x * accel * dt
                        nvy = $sk.vy + move.y * accel * dt
                        nmag = (nvx * nvx + nvy * nvy).sqrt()
                        if nmag > max_spd {
                            $sk = { ..$sk, vx: (nvx / nmag) * max_spd, vy: (nvy / nmag) * max_spd, dir_x: move.x, dir_y: move.y }
                        } else {
                            $sk = { ..$sk, vx: nvx, vy: nvy, dir_x: move.x, dir_y: move.y }
                        }
                    } else {
                        # Smooth icy glide friction
                        $sk = { ..$sk, vx: $sk.vx * 0.962, vy: $sk.vy * 0.962 }
                    }
                }
            } else {
                # AI SKATER (Teammates & CPU Opponents)
                is_owner = $puck.owner_id == u32_to_i32($sk.id)
                team_owns = if $sk.team == 0 { $puck.owner_id >= 0 and $puck.owner_id < 4 } else { $puck.owner_id >= 4 }
                sp_stat = if $sk.team == 0 { home_sp.spd_stat.to_f32() } else { away_sp.spd_stat.to_f32() }
                ai_max = (108.0 + sp_stat * 5.0) * (if $sk.team == 1 { diff_scale } else { 0.96 })

                if is_owner and $sk.team == 1 {
                    # CPU PUCK CARRIER AI: skate toward bottom net, pass, or shoot!
                    goal_d = dist($sk.x, $sk.y, rink_cx, bot_goal_y)
                    # Check if a Home defender is closing in
                    var $threat_d = 999.0
                    for h in $m.skaters {
                        if h.team == 0 and !is_goalie(h.role) and h.knockdown_t <= 0.0 {
                            hd = dist($sk.x, $sk.y, h.x, h.y)
                            if hd < $threat_d { $threat_d = hd }
                        }
                    }

                    $rng = next_rng($rng)
                    r_act = rng_unit($rng)
                    in_shoot_zone = $sk.y > bot_blue_y + 18.0 and $sk.y < bot_goal_y - 18.0 and goal_d < 150.0
                    shoot_prob = if $m.difficulty == 0 { 0.018 } else if $m.difficulty == 1 { 0.032 } else { 0.048 }

                    if in_shoot_zone and r_act < shoot_prob {
                        # CPU takes a shot on Home net!
                        $rng = next_rng($rng)
                        corner = (rng_unit($rng) - 0.5) * (goal_half_w * 1.7)
                        dx = (rink_cx + corner) - $sk.x
                        dy = (bot_goal_y + 6.0) - $sk.y
                        d = max_f32(1.0, (dx * dx + dy * dy).sqrt())
                        spd = (275.0 + away_sp.sht_stat.to_f32() * 14.0) * (0.9 + diff_scale * 0.1)
                        cvx = (dx / d) * spd
                        cvy = (dy / d) * spd
                        c_ice = if $sk.y < rink_cy - 4.0 and cvy > 30.0 { 1.I32 } else { -1.I32 }
                        $puck = {
                            ..$puck,
                            x: $sk.x + (dx / d) * 10.0,
                            y: $sk.y + (dy / d) * 10.0,
                            vx: cvx,
                            vy: cvy,
                            owner_id: -1,
                            last_touch_id: u32_to_i32($sk.id),
                            last_team: 1,
                            pickup_cd: 0.22,
                            pass_target_id: -1,
                            shot_power: 0.72,
                            is_one_timer_shot: False,
                            icing_armed_team: c_ice,
                            icing_origin_x: $sk.x,
                        }
                        $sk = { ..$sk, shoot_anim_t: 0.24, dir_x: dx / d, dir_y: dy / d }
                        $stats = { ..$stats, away_sog: $stats.away_sog + 1 }
                        $sfx = List.append($sfx, "slap_shot")
                    } else if $threat_d < 38.0 and r_act < 0.06 {
                        # CPU passes to open teammate!
                        tgt_i = find_pass_target($m.skaters, $sk, 0.0, 1.0)
                        if tgt_i >= 0 {
                            tgt = get_skater($m.skaters, i32_to_u32(tgt_i))
                            lead = compute_pass_lead($sk, tgt, 225.0)
                            dx = lead.x - $sk.x
                            dy = lead.y - $sk.y
                            d = max_f32(1.0, (dx * dx + dy * dy).sqrt())
                            cpvx = (dx / d) * 225.0
                            cpvy = (dy / d) * 225.0
                            cp_ice = if $sk.y < rink_cy - 4.0 and cpvy > 30.0 { 1.I32 } else { -1.I32 }
                            $puck = {
                                ..$puck,
                                x: $sk.x + (dx / d) * 10.0,
                                y: $sk.y + (dy / d) * 10.0,
                                z: 0.0,
                                vx: cpvx,
                                vy: cpvy,
                                vz: 0.0,
                                owner_id: -1,
                                last_touch_id: u32_to_i32($sk.id),
                                last_team: 1,
                                pickup_cd: 0.18,
                                pass_target_id: tgt_i,
                                pass_timer: 0.85,
                                pass_aim_x: lead.x,
                                pass_aim_y: lead.y,
                                shot_power: 0.35,
                                is_one_timer_shot: False,
                                icing_armed_team: cp_ice,
                                icing_origin_x: $sk.x,
                            }
                            $sk = { ..$sk, shoot_anim_t: 0.15 }
                            $stats = { ..$stats, away_pass: $stats.away_pass + 1 }
                            $sfx = List.append($sfx, "pass")
                        }
                    } else {
                        # Drive toward attacking slot with slight weave
                        weave = ($m.tick.to_f32() * 0.04 + $sk.id.to_f32()).sin() * 44.0
                        tx = clamp_f32(rink_left + 32.0, rink_right - 32.0, rink_cx + weave)
                        ty = bot_goal_y - 46.0
                        dx = tx - $sk.x
                        dy = ty - $sk.y
                        d = max_f32(1.0, (dx * dx + dy * dy).sqrt())
                        $sk = {
                            ..$sk,
                            vx: $sk.vx + ((dx / d) * ai_max - $sk.vx) * min_f32(1.0, dt * 5.0),
                            vy: $sk.vy + ((dy / d) * ai_max - $sk.vy) * min_f32(1.0, dt * 5.0),
                            dir_x: dx / d,
                            dir_y: dy / d,
                        }
                    }
                } else {
                    # Non-owner AI: chase puck if primary CPU chaser, else skate to formation lane
                    var $tx = rink_cx
                    var $ty = rink_cy
                    if $sk.team == 1 and $sk.id == cpu_chaser and !team_owns {
                        $tx = $puck.x
                        $ty = $puck.y
                    } else if $puck.owner_id < 0 and $puck.pass_target_id == u32_to_i32($sk.id) and $puck.pass_timer > 0.0 {
                        # Receiver automagically skates to intercept the momentum-led pass!
                        ic = compute_puck_intercept($sk, $puck)
                        $tx = ic.x
                        $ty = ic.y
                    } else if $sk.team == 0 and $sk.sub_pending and !is_owner {
                        # Skater queued for line change skates straight to the Home Bench door to swap!
                        $tx = rink_left + 10.0
                        $ty = 274.0
                    } else {
                        tpos = ai_home_target($sk, $puck, team_owns)
                        $tx = tpos.x
                        $ty = tpos.y
                    }

                    dx = $tx - $sk.x
                    dy = $ty - $sk.y
                    d = (dx * dx + dy * dy).sqrt()
                    if d > 8.0 {
                        des_spd = min_f32(ai_max, d * 3.8)
                        $sk = {
                            ..$sk,
                            vx: $sk.vx + ((dx / d) * des_spd - $sk.vx) * min_f32(1.0, dt * 5.2),
                            vy: $sk.vy + ((dy / d) * des_spd - $sk.vy) * min_f32(1.0, dt * 5.2),
                            dir_x: dx / d,
                            dir_y: dy / d,
                        }
                    } else {
                        $sk = { ..$sk, vx: $sk.vx * 0.90, vy: $sk.vy * 0.90 }
                    }

                    # CPU Body Check against Home puck carrier!
                    if $sk.team == 1 and $sk.check_cd <= 0.0 and $puck.owner_id >= 0 and $puck.owner_id < 3 {
                        carrier = get_skater($m.skaters, i32_to_u32($puck.owner_id))
                        cd = dist($sk.x, $sk.y, carrier.x, carrier.y)
                        chk_prob = if $m.difficulty == 0 { 0.012 } else if $m.difficulty == 1 { 0.025 } else { 0.045 }
                        $rng = next_rng($rng)
                        if cd < 22.0 and carrier.spin_t <= 0.0 and rng_unit($rng) < chk_prob {
                            # CPU delivers a momentum body check!
                            rel_spd = (($sk.vx - carrier.vx) * ($sk.vx - carrier.vx) + ($sk.vy - carrier.vy) * ($sk.vy - carrier.vy)).sqrt() + 70.0
                            cpu_mom = $sk.mass * rel_spd
                            $sk = { ..$sk, check_cd: 1.2 }
                            $puck = { ..$puck, owner_id: -1, pickup_cd: 0.28, vx: ($sk.dir_x) * 115.0, vy: ($sk.dir_y) * 115.0 }
                            $stats = { ..$stats, away_hits: $stats.away_hits + 1 }
                            $sfx = List.append($sfx, "body_check")
                            c_rms = momentum_rumble_ms(cpu_mom)
                            if c_rms > 0 {
                                $sfx = List.append($sfx, Audio.rumble(c_rms))
                            }
                            $m = { ..$m, shake_t: 0.18, shake_mag: clamp_f32(2.4, 4.8, cpu_mom / 55.0) }
                            sp = add_hit_sparks($parts, carrier.x, carrier.y, Color.rgb(255, 88, 102), $rng)
                            $parts = sp.list
                            $rng = sp.rng
                        }
                    }
                }
            }

            # Integrate skater position + collide with boards & nets
            if !is_goalie($sk.role) {
                spd_now = ($sk.vx * $sk.vx + $sk.vy * $sk.vy).sqrt()
                nx_raw = $sk.x + $sk.vx * dt
                ny_raw = $sk.y + $sk.vy * dt
                bcol = collide_rink_boards(nx_raw, ny_raw, $sk.vx, $sk.vy, 9.0, 0.35)
                if bcol.hit and $sk.knockdown_t > 0.0 and spd_now > 95.0 {
                    # Checked skater slammed into the dasher boards -> board crush rumble!
                    board_mom = $sk.mass * spd_now
                    b_rms = momentum_rumble_ms(board_mom)
                    $sfx = List.append($sfx, "board_hit")
                    if b_rms > 0 {
                        $sfx = List.append($sfx, Audio.rumble(b_rms))
                    }
                    $m = { ..$m, shake_t: max_f32($m.shake_t, 0.16), shake_mag: max_f32($m.shake_mag, 3.2), crowd_hype: min_f32(1.0, $m.crowd_hype + 0.3) }
                }
                ntop = collide_net_box(bcol.x, bcol.y, bcol.vx, bcol.vy, 9.0, 0.3, True)
                nbot = collide_net_box(ntop.x, ntop.y, ntop.vx, ntop.vy, 9.0, 0.3, False)
                $sk = {
                    ..$sk,
                    x: nbot.x,
                    y: nbot.y,
                    vx: nbot.vx,
                    vy: nbot.vy,
                    stride_phase: $sk.stride_phase + spd_now * dt * 0.016,
                }

                # Execute on-the-fly BENCH SWAP when a sub_pending Home skater reaches the Home Bench gate!
                if $sk.team == 0 and $sk.sub_pending and $puck.owner_id != u32_to_i32($sk.id) and $sk.x <= rink_left + 26.0 and $sk.y >= 232.0 and $sk.y <= 316.0 {
                    pl = roster_player($m.home_team, $m.pending_line, $sk.role)
                    fresh_stam = line_stamina($m, $m.pending_line)
                    $sk = {
                        ..$sk,
                        num: pl.num,
                        name: pl.name,
                        stamina: fresh_stam,
                        sub_pending: False,
                        x: rink_left + 15.0,
                        y: clamp_f32(246.0, 302.0, $sk.y),
                        vx: 92.0,
                        vy: 0.0,
                        dir_x: 1.0,
                        dir_y: 0.0,
                    }
                    spr = add_spray($parts, rink_left + 12.0, $sk.y + 4.0, 35.0, 0.0, 4, $rng)
                    $parts = spr.list
                    $rng = spr.rng
                    $sfx = List.append($sfx, "skate_scrape")
                }
            }

            $updated_skaters = List.append($updated_skaters, $sk)
        }

        # Once all 3 Home skaters have swapped at the bench, commit active_line = pending_line!
        if $m.active_line != $m.pending_line and !any_sub_pending($updated_skaters) {
            $m = { ..$m, active_line: $m.pending_line }
        }

        # Skater-skater separation + high-speed open-ice momentum (speed x mass) collisions!
        var $sep_skaters = []
        for s1 in $updated_skaters {
            var $ox = s1.x
            var $oy = s1.y
            var $ovx = s1.vx
            var $ovy = s1.vy
            var $okd = s1.knockdown_t
            var $ofl = s1.flash_t
            for s2 in $updated_skaters {
                if s1.id != s2.id and !is_goalie(s1.role) and !is_goalie(s2.role) {
                    dx = $ox - s2.x
                    dy = $oy - s2.y
                    d2 = dx * dx + dy * dy
                    if d2 < 196.0 and d2 > 0.01 {
                        d = d2.sqrt()
                        nx_c = dx / d
                        ny_c = dy / d
                        push = (14.0 - d) * 0.32
                        $ox = $ox + nx_c * push
                        $oy = $oy + ny_c * push

                        # Check high-speed opposing skater momentum collision!
                        if s1.team != s2.team and $okd <= 0.0 and s2.knockdown_t <= 0.0 and s1.spin_t <= 0.0 {
                            closing = (s2.vx - $ovx) * nx_c + (s2.vy - $ovy) * ny_c
                            if closing > 135.0 {
                                s2_mom = s2.mass * closing
                                s1_spd = ($ovx * $ovx + $ovy * $ovy).sqrt()
                                s2_spd = (s2.vx * s2.vx + s2.vy * s2.vy).sqrt()
                                if s2_mom >= 145.0 and (s2.mass * s2_spd) > (s1.mass * s1_spd * 1.12) {
                                    $ovx = nx_c * clamp_f32(130.0, 230.0, s2_mom * 0.85 / max_f32(0.75, s1.mass))
                                    $ovy = ny_c * clamp_f32(130.0, 230.0, s2_mom * 0.85 / max_f32(0.75, s1.mass))
                                    $okd = clamp_f32(0.65, 1.25, 0.55 + (s2_mom / 280.0) * 0.70)
                                    $ofl = 0.18
                                    if $puck.owner_id == u32_to_i32(s1.id) {
                                        $puck = { ..$puck, owner_id: -1, pickup_cd: 0.24, vx: nx_c * 120.0, vy: ny_c * 120.0 }
                                    }
                                    $sfx = List.append($sfx, "body_check")
                                    o_rms = momentum_rumble_ms(s2_mom)
                                    if o_rms > 0 {
                                        $sfx = List.append($sfx, Audio.rumble(o_rms))
                                    }
                                    $m = { ..$m, shake_t: max_f32($m.shake_t, 0.18), shake_mag: max_f32($m.shake_mag, 3.4), crowd_hype: min_f32(1.0, $m.crowd_hype + 0.35) }
                                    sp = add_hit_sparks($parts, ($ox + s2.x) * 0.5, ($oy + s2.y) * 0.5, Color.rgb(255, 198, 62), $rng)
                                    $parts = sp.list
                                    $rng = sp.rng
                                }
                            }
                        }
                    }
                }
            }
            $sep_skaters = List.append($sep_skaters, { ..s1, x: $ox, y: $oy, vx: $ovx, vy: $ovy, knockdown_t: $okd, flash_t: $ofl })
        }

        # ------------------------------------------------------------------
        # E. Puck Physics, Goalie Saves, Pickups, One-Timers, Offside, Icing & GOALS!
        # ------------------------------------------------------------------
        puck_prev_y = $puck.y
        $puck = {
            ..$puck,
            pickup_cd: max_f32(0.0, $puck.pickup_cd - dt),
            pass_timer: max_f32(0.0, $puck.pass_timer - dt),
        }

        var $scored_team = -1.I32
        var $goalie_froze = -1.I32
        var $icing_team = -1.I32

        if $puck.owner_id >= 0 {
            # Puck rides smoothly on the carrier's stick blade!
            carrier = get_skater($sep_skaters, i32_to_u32($puck.owner_id))
            if carrier.knockdown_t > 0.0 {
                $puck = { ..$puck, owner_id: -1, pickup_cd: 0.25, icing_armed_team: -1 }
            } else {
                stick_off = if is_goalie(carrier.role) { 9.0 } else { 10.5 }
                $puck = {
                    ..$puck,
                    x: carrier.x + carrier.dir_x * stick_off,
                    y: carrier.y + carrier.dir_y * stick_off,
                    z: 0.0,
                    vx: carrier.vx,
                    vy: carrier.vy,
                    vz: 0.0,
                    shot_power: 0.0,
                    icing_armed_team: -1,
                }
            }
        } else {
            # Free puck on the ice — sub-step 2x for crisp goal-line, icing & post collision!
            var $sub = 0.U32
            sub_dt = dt * 0.5
            while $sub < 2 and $scored_team < 0 and $icing_team < 0 and $puck.owner_id < 0 {
                old_y = $puck.y
                nx_p = $puck.x + $puck.vx * sub_dt
                ny_p = $puck.y + $puck.vy * sub_dt
                nz_p = max_f32(0.0, $puck.z + $puck.vz * sub_dt)
                nvz_p = if nz_p > 0.0 { $puck.vz - 125.0 * sub_dt } else { 0.0 }

                # Check GOAL LINE crossing strictly inside goalposts from front!
                in_mouth = nx_p > (rink_cx - goal_half_w + 2.5) and nx_p < (rink_cx + goal_half_w - 2.5)
                if in_mouth and old_y >= top_goal_y and ny_p < top_goal_y and $puck.vy < 0.0 {
                    $scored_team = 0 # Home scored in top net!
                    $puck = { ..$puck, x: nx_p, y: top_goal_y - 9.0, vx: $puck.vx * 0.15, vy: $puck.vy * 0.15, icing_armed_team: -1 }
                } else if in_mouth and old_y <= bot_goal_y and ny_p > bot_goal_y and $puck.vy > 0.0 {
                    $scored_team = 1 # Away scored in bottom net!
                    $puck = { ..$puck, x: nx_p, y: bot_goal_y + 9.0, vx: $puck.vx * 0.15, vy: $puck.vy * 0.15, icing_armed_team: -1 }
                } else if $puck.icing_armed_team == 0 and old_y >= top_goal_y and ny_p < top_goal_y and $puck.vy < 0.0 {
                    # Home launched puck from behind center red line across opposing goal line untouched -> ICING!
                    $icing_team = 0
                    $puck = { ..$puck, x: nx_p, y: ny_p, icing_armed_team: -1 }
                } else if $puck.icing_armed_team == 1 and old_y <= bot_goal_y and ny_p > bot_goal_y and $puck.vy > 0.0 {
                    # Away launched puck from behind center red line across Home goal line untouched -> ICING!
                    $icing_team = 1
                    $puck = { ..$puck, x: nx_p, y: ny_p, icing_armed_team: -1 }
                } else {
                    # Rink boards + net cage + goalposts
                    bc = collide_rink_boards(nx_p, ny_p, $puck.vx, $puck.vy, 3.0, 0.78)
                    if bc.hit and ($puck.vx * $puck.vx + $puck.vy * $puck.vy) > 9000.0 {
                        $sfx = List.append($sfx, "board_hit")
                    }
                    nt = collide_net_box(bc.x, bc.y, bc.vx, bc.vy, 3.0, 0.72, True)
                    nb = collide_net_box(nt.x, nt.y, nt.vx, nt.vy, 3.0, 0.72, False)
                    if nt.hit_post or nb.hit_post {
                        $sfx = List.append($sfx, "post")
                        $sfx = List.append($sfx, Audio.rumble(45))
                        $m = {
                            ..$m,
                            shake_t: 0.12,
                            shake_mag: 2.0,
                            banner_title: "OFF THE IRON!",
                            banner_sub: "",
                            banner_t: 0.85,
                            banner_col: Color.rgb(255, 224, 96),
                        }
                    } else if nt.hit_net or nb.hit_net {
                        $sfx = List.append($sfx, "board_hit")
                    }
                    # Ice friction (slightly less drag while airborne on a saucer pass!)
                    drag = if nz_p > 0.2 { 0.997 } else { 0.991 }
                    nvx_p = nb.vx * drag
                    nvy_p = nb.vy * drag
                    still_moving = (nvx_p * nvx_p + nvy_p * nvy_p) > 900.0
                    keep_icing = if (nt.hit_post or nb.hit_post or !still_moving) { -1.I32 } else { $puck.icing_armed_team }
                    $puck = {
                        ..$puck,
                        x: nb.x,
                        y: nb.y,
                        z: nz_p,
                        vx: nvx_p,
                        vy: nvy_p,
                        vz: nvz_p,
                        shot_power: max_f32(0.0, $puck.shot_power - sub_dt * 1.1),
                        icing_armed_team: keep_icing,
                    }
                }

                # Check Goalie Saves & Skater Pickups / One-Timers!
                if $scored_team < 0 and $icing_team < 0 {
                    p_spd = ($puck.vx * $puck.vx + $puck.vy * $puck.vy).sqrt()
                    for sk in $sep_skaters {
                        if $puck.owner_id < 0 and sk.knockdown_t <= 0.0 {
                            if is_goalie(sk.role) {
                                # Goalie save hitbox (wider when lunging/stacking the pads!)
                                save_rx = if sk.lunge_t > 0.0 { 16.0 } else { 11.5 }
                                save_ry = if sk.lunge_t > 0.0 { 10.0 } else { 9.5 }
                                dx = ($puck.x - sk.x).abs()
                                dy = ($puck.y - sk.y).abs()
                                coming_at_net = if sk.team == 0 { $puck.vy > 20.0 } else { $puck.vy < -20.0 }
                                if dx < save_rx and dy < save_ry and ($puck.pickup_cd <= 0.0 or coming_at_net) {
                                    # Check if blazing one-timer or corner snipe beats the goalie!
                                    g_stat = if sk.team == 0 { home_sp.gk_stat.to_f32() } else { away_sp.gk_stat.to_f32() }
                                    edge_factor = dx / save_rx
                                    $rng = next_rng($rng)
                                    # Slightly harder to save blistering one-timers tucked in the corners
                                    beat_chance = if $puck.is_one_timer_shot { 0.42 } else if p_spd > 340.0 and edge_factor > 0.65 { 0.28 } else { 0.06 }
                                    save_bonus = (g_stat - 3.0) * 0.04 + (if sk.lunge_t > 0.0 { 0.14 } else { 0.0 })
                                    if coming_at_net and rng_unit($rng) < max_f32(0.0, beat_chance - save_bonus) {
                                        # Puck squeaks past the goalie's pad!
                                        {}
                                    } else if p_spd < 155.0 and !(sk.team == 0 and $m.manual_goalie) {
                                        # Goalie catches/freezes slow shot -> defensive zone faceoff!
                                        if sk.team == 0 {
                                            # Home goalie catches & hands off immediately if manual or kicks out
                                            $puck = { ..$puck, owner_id: u32_to_i32(sk.id), last_touch_id: u32_to_i32(sk.id), last_team: 0, shot_power: 0.0, icing_armed_team: -1 }
                                            $sfx = List.append($sfx, "save")
                                        } else {
                                            $goalie_froze = u32_to_i32(sk.team)
                                            $puck = { ..$puck, icing_armed_team: -1 }
                                            $sfx = List.append($sfx, "save")
                                        }
                                    } else {
                                        # Kick rebound safely out toward the corner!
                                        kick_x = if $puck.x < rink_cx { -115.0 } else { 115.0 }
                                        kick_y = if sk.team == 0 { -135.0 } else { 135.0 }
                                        $puck = {
                                            ..$puck,
                                            vx: kick_x,
                                            vy: kick_y,
                                            pickup_cd: 0.16,
                                            last_touch_id: u32_to_i32(sk.id),
                                            last_team: u32_to_i32(sk.team),
                                            shot_power: 0.25,
                                            is_one_timer_shot: False,
                                            icing_armed_team: -1,
                                        }
                                        $sep_skaters = set_skater($sep_skaters, sk.id, { ..sk, lunge_t: 0.28, flash_t: 0.12 })
                                        $sfx = List.append($sfx, "save")
                                        if p_spd > 210.0 {
                                            $m = {
                                                ..$m,
                                                crowd_hype: min_f32(1.0, $m.crowd_hype + 0.35),
                                                banner_title: "GREAT SAVE!",
                                                banner_sub: "#${U32.to_str(sk.num)} ${sk.name}",
                                                banner_t: 0.95,
                                                banner_col: Color.rgb(88, 224, 255),
                                            }
                                        }
                                    }
                                }
                            } else {
                                # Skater pickup or ONE-TIMER release!
                                d = dist($puck.x, $puck.y, sk.x, sk.y)
                                is_pass_tgt = $puck.pass_target_id == u32_to_i32(sk.id) and $puck.pass_timer > 0.0
                                # Airborne saucer passes (z > 1.2) sail right over defenders' sticks!
                                sauced_over = $puck.z > 1.2 and !is_pass_tgt and u32_to_i32(sk.team) != $puck.last_team
                                reach = if is_pass_tgt { 17.0 } else { 12.0 }
                                can_grab = !sauced_over and ($puck.pickup_cd <= 0.0 or is_pass_tgt) and (p_spd < 345.0 or is_pass_tgt)
                                if d < reach and can_grab {
                                    if sk.one_timer_primed and sk.team == 0 {
                                        # EXPLOSIVE ONE-TIMER SHOT (works off saucer passes too!)
                                        aim_x = rink_cx + move.x * (goal_half_w - 3.0)
                                        dx = aim_x - sk.x
                                        dy = (top_goal_y - 8.0) - sk.y
                                        dm = max_f32(1.0, (dx * dx + dy * dy).sqrt())
                                        spd = 435.0
                                        ot_vy = (dy / dm) * spd
                                        ot_ice = if sk.y > rink_cy + 4.0 and ot_vy < -30.0 { 0.I32 } else { -1.I32 }
                                        $puck = {
                                            ..$puck,
                                            x: sk.x + (dx / dm) * 10.0,
                                            y: sk.y + (dy / dm) * 10.0,
                                            z: 0.0,
                                            vx: (dx / dm) * spd,
                                            vy: ot_vy,
                                            vz: 0.0,
                                            owner_id: -1,
                                            last_touch_id: u32_to_i32(sk.id),
                                            last_team: 0,
                                            pickup_cd: 0.20,
                                            pass_target_id: -1,
                                            pass_timer: 0.0,
                                            shot_power: 1.0,
                                            is_one_timer_shot: True,
                                            icing_armed_team: ot_ice,
                                            icing_origin_x: sk.x,
                                        }
                                        $sep_skaters = set_skater($sep_skaters, sk.id, { ..sk, one_timer_primed: False, windup_t: 0.0, shoot_anim_t: 0.30, flash_t: 0.18 })
                                        $stats = { ..$stats, home_sog: $stats.home_sog + 1, home_1t: $stats.home_1t + 1 }
                                        sp = add_hit_sparks($parts, sk.x, sk.y, Color.rgb(255, 224, 88), $rng)
                                        $parts = sp.list
                                        $rng = sp.rng
                                        $m = { ..$m, shake_t: 0.16, shake_mag: 3.0, crowd_hype: min_f32(1.0, $m.crowd_hype + 0.3) }
                                        $sfx = List.append($sfx, "one_timer")
                                    } else {
                                        # Clean possession pickup!
                                        $puck = {
                                            ..$puck,
                                            z: 0.0,
                                            vz: 0.0,
                                            owner_id: u32_to_i32(sk.id),
                                            last_touch_id: u32_to_i32(sk.id),
                                            last_team: u32_to_i32(sk.team),
                                            pass_target_id: -1,
                                            pass_timer: 0.0,
                                            shot_power: 0.0,
                                            is_one_timer_shot: False,
                                            icing_armed_team: -1,
                                        }
                                        if sk.team == 0 {
                                            $m = { ..$m, controlled_id: sk.id, manual_goalie: False }
                                        }
                                        $sfx = List.append($sfx, "pass")
                                    }
                                }
                            }
                        }
                    }
                }
                $sub = $sub + 1
            }
        }

        # Update puck motion trail for hard shots & passes
        var $next_trail = []
        for tp in $m.trail {
            nl = tp.life - dt
            if nl > 0.0 {
                $next_trail = List.append($next_trail, { ..tp, life: nl })
            }
        }
        p_spd2 = $puck.vx * $puck.vx + $puck.vy * $puck.vy
        if $puck.owner_id < 0 and p_spd2 > 22000.0 {
            $next_trail = List.append($next_trail, { x: $puck.x, y: $puck.y, life: if $puck.is_one_timer_shot { 0.24 } else { 0.15 } })
        }

        # Smooth vertical camera tracking puck (or blending to Home Goalie when manual_goalie is active!)
        look_y = clamp_f32(-32.0, 32.0, $puck.vy * 0.12)
        cam_focus_y =
            if $m.manual_goalie {
                bot_goal_y - 52.0
            } else {
                $puck.y + look_y
            }
        target_cam = clamp_f32(0.0, world_h - screen_h, cam_focus_y - screen_h * 0.5)
        new_cam = $m.cam_y + (target_cam - $m.cam_y) * min_f32(1.0, dt * 6.5)

        $m = {
            ..$m,
            skaters: $sep_skaters,
            puck: $puck,
            stats: $stats,
            particles: $parts,
            trail: $next_trail,
            rng: $rng,
            cam_y: new_cam,
        }

        # Record Replay Ring Buffer at 20Hz (every 3 frames)
        if ($m.replay_rec_tick % 3) == 0 {
            $m = { ..$m, replay_buf: record_replay_frame($m), replay_rec_tick: $m.replay_rec_tick + 1 }
        } else {
            $m = { ..$m, replay_rec_tick: $m.replay_rec_tick + 1 }
        }

        # Check OFFSIDE: attacking puck crosses offensive blue line while a teammate is already ahead!
        var $offside_team = -1.I32
        if $scored_team < 0 and $goalie_froze < 0 and $icing_team < 0 {
            home_entering = puck_prev_y >= top_blue_y and $puck.y < top_blue_y and (($puck.owner_id >= 0 and $puck.owner_id < 4) or ($puck.owner_id < 0 and $puck.last_team == 0))
            away_entering = puck_prev_y <= bot_blue_y and $puck.y > bot_blue_y and ($puck.owner_id >= 4 or ($puck.owner_id < 0 and $puck.last_team == 1))
            if home_entering {
                for osk in $sep_skaters {
                    is_carrier = u32_to_i32(osk.id) == $puck.owner_id or ($puck.owner_id < 0 and u32_to_i32(osk.id) == $puck.last_touch_id)
                    if osk.team == 0 and !is_goalie(osk.role) and !is_carrier and osk.y < top_blue_y - 6.0 {
                        $offside_team = 0
                    }
                }
            } else if away_entering {
                for osk in $sep_skaters {
                    is_carrier = u32_to_i32(osk.id) == $puck.owner_id or ($puck.owner_id < 0 and u32_to_i32(osk.id) == $puck.last_touch_id)
                    if osk.team == 1 and !is_goalie(osk.role) and !is_carrier and osk.y > bot_blue_y + 6.0 {
                        $offside_team = 1
                    }
                }
            }
        }

        # Handle Goal Scored!
        if $scored_team >= 0 {
            scorer_id = if $puck.last_touch_id >= 0 { i32_to_u32($puck.last_touch_id) } else if $scored_team == 0 { 0 } else { 4 }
            scorer = get_skater($sep_skaters, scorer_id)
            scorer_team_code = if $scored_team == 0 { home_sp.code } else { away_sp.code }
            tag = if $puck.is_one_timer_shot { " ONE-TIMER!" } else { "" }
            sub_txt = "${scorer_team_code} #${U32.to_str(scorer.num)} ${scorer.name}${tag}"
            $sfx = List.append($sfx, "goal_horn")
            $sfx = List.append($sfx, "crowd_cheer")
            $sfx = List.append($sfx, Audio.rumble(220))
            {
                model: {
                    ..$m,
                    screen: GoalCeleb,
                    celeb_t: 2.8,
                    celeb_team: i32_to_u32($scored_team),
                    home_score: if $scored_team == 0 { $m.home_score + 1 } else { $m.home_score },
                    away_score: if $scored_team == 1 { $m.away_score + 1 } else { $m.away_score },
                    career_goals: if $scored_team == 0 { $m.career_goals + 1 } else { $m.career_goals },
                    save_dirty: $scored_team == 0,
                    goal_light_t: 2.8,
                    goal_light_top: $scored_team == 0,
                    crowd_hype: 1.0,
                    cheer_active: True,
                    cheer_pulse_t: 0.72,
                    shake_t: 0.35,
                    shake_mag: 4.0,
                    banner_title: "GOAL!!",
                    banner_sub: sub_txt,
                    banner_t: 2.8,
                    banner_col: if $scored_team == 0 { Color.rgb(62, 236, 255) } else { Color.rgb(255, 88, 102) },
                },
                sfx: $sfx,
            }
        } else if $offside_team >= 0 {
            # Offside stoppage -> neutral-zone faceoff outside attacking blue line!
            fx = if $puck.x < rink_cx { 112.0 } else { 272.0 }
            fy = if $offside_team == 0 { 248.0 } else { 408.0 }
            $sfx = List.append($sfx, "whistle")
            {
                model: setup_faceoff({ ..$m, cheer_active: False, cheer_pulse_t: 0.0 }, fx, fy, "OFFSIDE!", "NEUTRAL ZONE FACEOFF", Color.rgb(255, 174, 56)),
                sfx: $sfx,
            }
        } else if $icing_team >= 0 {
            # Icing stoppage -> defensive-zone faceoff (offending team cannot change lines!)
            fx = if $puck.icing_origin_x < rink_cx { 112.0 } else { 272.0 }
            fy = if $icing_team == 0 { 504.0 } else { 152.0 }
            m_ice = if $icing_team == 0 {
                { ..$m, pending_line: $m.active_line, cheer_active: False, cheer_pulse_t: 0.0 }
            } else {
                { ..$m, cheer_active: False, cheer_pulse_t: 0.0 }
            }
            ice_sub = if $icing_team == 0 { "DEFENSIVE ZONE - NO CHANGE" } else { "OFFENSIVE ZONE FACEOFF" }
            $sfx = List.append($sfx, "whistle")
            {
                model: setup_faceoff(m_ice, fx, fy, "ICING!", ice_sub, Color.rgb(255, 114, 72)),
                sfx: $sfx,
            }
        } else if $goalie_froze >= 0 {
            # Goalie froze puck -> end-zone faceoff!
            fx = if $puck.x < rink_cx { 112.0 } else { 272.0 }
            fy = if $goalie_froze == 1 { 152.0 } else { 504.0 }
            $sfx = List.append($sfx, "whistle")
            {
                model: setup_faceoff({ ..$m, cheer_active: False, cheer_pulse_t: 0.0 }, fx, fy, "PUCK FROZEN!", "ZONE FACEOFF", Color.rgb(255, 214, 72)),
                sfx: $sfx,
            }
        } else {
            { model: $m, sfx: $sfx }
        }
    }
}

# ==============================================================================
# 11. RENDER PIPELINE (16-Bit Broadcast Arena, Sprites, Glass & HUD)
# ==============================================================================

render : Model -> List(Canvas.Draw)
render = |m|
    match m.screen {
        Menu => render_menu(m)
        Pause => render_pause_overlay(render_arena_world(m, False), m)
        Replay => render_replay(m)
        PeriodEnd => render_period_end(render_arena_world(m, False), m)
        GameOver => render_game_over(render_arena_world(m, False), m)
        _ => render_hud(render_arena_world(m, False), m)
    }

# Helper to draw a beveled 16-bit dark broadcast box
draw_bevel_box : List(Canvas.Draw), F32, F32, F32, F32, U32, U32 -> List(Canvas.Draw)
draw_bevel_box = |acc, x, y, w, h, bg, accent| {
    var $d = acc
    $d = List.append($d, Canvas.rect(x, y, w, h, bg))
    $d = List.append($d, Canvas.rect(x, y, w, 1.0, Color.rgb(92, 106, 134)))
    $d = List.append($d, Canvas.rect(x, y, 1.0, h, Color.rgb(92, 106, 134)))
    $d = List.append($d, Canvas.rect(x, y + h - 1.0, w, 1.0, Color.rgb(8, 10, 16)))
    $d = List.append($d, Canvas.rect(x + w - 1.0, y, 1.0, h, Color.rgb(8, 10, 16)))
    $d = List.append($d, Canvas.rect(x + 1.0, y + 1.0, w - 2.0, 2.0, accent))
    $d
}

# Crisp 5-point-feel star decal drawn on the ice beneath active players
draw_ice_star : List(Canvas.Draw), F32, F32, U32, U32, Bool -> List(Canvas.Draw)
draw_ice_star = |acc, cx, cy, col, rim, filled| {
    var $d = acc
    if filled {
        $d = List.append($d, Canvas.circle(cx, cy, 8.5, rim, False))
        $d = List.append($d, Canvas.line(cx, cy - 8.0, cx, cy + 8.0, 2.0, col))
        $d = List.append($d, Canvas.line(cx - 8.0, cy, cx + 8.0, cy, 2.0, col))
        $d = List.append($d, Canvas.line(cx - 6.0, cy - 5.5, cx + 6.0, cy + 5.5, 1.5, col))
        $d = List.append($d, Canvas.line(cx + 6.0, cy - 5.5, cx - 6.0, cy + 5.5, 1.5, col))
        $d = List.append($d, Canvas.circle(cx, cy, 3.0, col, True))
    } else {
        $d = List.append($d, Canvas.circle(cx, cy, 8.0, col, False))
        $d = List.append($d, Canvas.line(cx, cy - 7.0, cx, cy + 7.0, 1.0, col))
        $d = List.append($d, Canvas.line(cx - 7.0, cy, cx + 7.0, cy, 1.0, col))
    }
    $d
}

# Crisp floating Shot / Pass charge-up power meter above the puck carrier!
draw_charge_bar : List(Canvas.Draw), F32, F32, F32, Bool, U32 -> List(Canvas.Draw)
draw_charge_bar = |acc, cx, cy, charge, is_shot, tick| {
    var $d = acc
    c = clamp_f32(0.06, 1.0, charge)
    bw = 28.0
    bh = 6.0
    bx = cx - bw * 0.5
    by = cy - 19.0
    if by >= 2.0 and by <= screen_h - 10.0 {
        is_max = c >= 0.92
        bdr_col = if is_max and ((tick // 3) % 2 == 0) { Color.rgb(255, 250, 200) } else { Color.rgb(12, 16, 28) }
        fill_col =
            if is_shot {
                # Matches physical RED A button -> bright orange -> hot crimson at MAX!
                if c < 0.45 {
                    Color.btn_a
                } else if c < 0.82 {
                    Color.rgb(255, 146, 52)
                } else {
                    Color.rgb(255, 236, 92)
                }
            } else {
                # Matches physical YELLOW B button -> bright gold -> white-gold at MAX!
                if c < 0.50 {
                    Color.btn_b
                } else if c < 0.85 {
                    Color.rgb(255, 244, 128)
                } else {
                    Color.rgb(255, 252, 208)
                }
            }
        # Small physical button cap ("A" red for shot, "B" yellow for pass) beside bar!
        $d = Canvas.btn_cap($d, bx - 12.0, by - 2.0, if is_shot { BtnA } else { BtnB })
        # Show "SAUCE!" cue once pass charge enters airborne saucer zone (>= 55%)!
        if !is_shot and c >= 0.55 {
            $d = List.append($d, Canvas.text("SAUCE!", cx, by - 8.0, Color.rgb(168, 120, 12), Center, 1))
        }
        # Outer dark border & track
        $d = List.append($d, Canvas.rect(bx - 1.0, by - 1.0, bw + 2.0, bh + 2.0, bdr_col))
        $d = List.append($d, Canvas.rect(bx, by, bw, bh, Color.rgb(28, 34, 50)))
        # Charged fill + bright specular top highlight
        fw = bw * c
        $d = List.append($d, Canvas.rect(bx, by, fw, bh, fill_col))
        $d = List.append($d, Canvas.rect(bx, by, fw, 1.5, Color.rgb(255, 255, 255)))
    }
    $d
}

# Directional pass-lane / switch-target indicator drawn flat on the ice
draw_target_guide : List(Canvas.Draw), F32, F32, F32, F32, U32, U32, U32, Bool, F32 -> List(Canvas.Draw)
draw_target_guide = |acc, fx, fy, tx, ty, col, dark_col, tick, is_pass, charge| {
    var $d = acc
    dx = tx - fx
    dy = ty - fy
    len = (dx * dx + dy * dy).sqrt()

    if len > 20.0 {
        ux = dx / len
        uy = dy / len
        # Perpendicular vector for arrowhead wings
        px = -uy
        py = ux

        if is_pass {
            # Marching dashed passing lane line + arrowhead in physical B-button Yellow (with dark gold edge for crisp ice contrast!)
            $d = List.append($d, Canvas.alpha(0.78 + charge * 0.22))
            line_w = 2.0 + charge * 1.2
            phase = ((tick % 12).to_f32() / 12.0) * 10.0
            var $dist_s = 13.0 + phase
            end_s = len - 13.0
            while $dist_s < end_s {
                seg_e = min_f32(end_s, $dist_s + 5.0)
                if seg_e > $dist_s + 1.0 {
                    $d = List.append($d, Canvas.line(fx + ux * $dist_s, fy + uy * $dist_s, fx + ux * seg_e, fy + uy * seg_e, line_w + 1.5, dark_col))
                    $d = List.append($d, Canvas.line(fx + ux * $dist_s, fy + uy * $dist_s, fx + ux * seg_e, fy + uy * seg_e, line_w, col))
                }
                $dist_s = $dist_s + 10.0
            }
            # Crisp directional arrowhead near receiver (or edge of screen if offscreen)
            tip_dist = min_f32(len - 11.0, 96.0)
            ax = fx + ux * tip_dist
            ay = fy + uy * tip_dist
            $d = List.append($d, Canvas.alpha(0.96))
            $d = List.append($d, Canvas.line(ax, ay, ax - ux * 6.0 + px * 4.5, ay - uy * 6.0 + py * 4.5, 3.0, dark_col))
            $d = List.append($d, Canvas.line(ax, ay, ax - ux * 6.0 - px * 4.5, ay - uy * 6.0 - py * 4.5, 3.0, dark_col))
            $d = List.append($d, Canvas.line(ax, ay, ax - ux * 6.0 + px * 4.5, ay - uy * 6.0 + py * 4.5, 1.5, col))
            $d = List.append($d, Canvas.line(ax, ay, ax - ux * 6.0 - px * 4.5, ay - uy * 6.0 - py * 4.5, 1.5, col))
            $d = List.append($d, Canvas.alpha(1.0))
        } else {
            # Compact directional pointer chevron near active skater pointing toward next switch target
            $d = List.append($d, Canvas.alpha(0.75))
            ax = fx + ux * 16.0
            ay = fy + uy * 16.0
            $d = List.append($d, Canvas.line(ax, ay, ax - ux * 4.5 + px * 3.5, ay - uy * 4.5 + py * 3.5, 1.5, dark_col))
            $d = List.append($d, Canvas.line(ax, ay, ax - ux * 4.5 - px * 3.5, ay - uy * 4.5 - py * 3.5, 1.5, dark_col))
            $d = List.append($d, Canvas.alpha(1.0))
        }
    }

    # Target skater on-ice ring + canonical YELLOW [B] button cap (or clamped edge chevron if off-screen!)
    pulse = if (tick // 10) % 2 == 0 { 9.5 } else { 8.0 }
    if ty >= 12.0 and ty <= screen_h - 14.0 {
        $d = List.append($d, Canvas.circle(tx, ty, pulse, dark_col, False))
        $d = List.append($d, Canvas.circle(tx, ty, pulse - 1.0, col, False))
        # Tiny corner reticle ticks around target ring
        $d = List.append($d, Canvas.line(tx - pulse - 2.0, ty, tx - pulse + 1.0, ty, 1.5, dark_col))
        $d = List.append($d, Canvas.line(tx + pulse - 1.0, ty, tx + pulse + 2.0, ty, 1.5, dark_col))
        # Canonical GAYMBOIII physical Yellow B button cap below target ring
        $d = Canvas.btn_cap($d, tx - 5.5, ty + 8.0, BtnB)
    } else {
        # Off-screen teammate indicator clamped cleanly inside top or bottom ice edge!
        ey = if ty < 12.0 { 12.0 } else { screen_h - 16.0 }
        ex = clamp_f32(rink_left + 14.0, rink_right - 14.0, tx)
        dir_y = if ty < 12.0 { -1.0 } else { 1.0 }
        $d = List.append($d, Canvas.line(ex, ey + dir_y * 5.0, ex - 5.0, ey, 2.0, dark_col))
        $d = List.append($d, Canvas.line(ex, ey + dir_y * 5.0, ex + 5.0, ey, 2.0, dark_col))
        $d = Canvas.btn_cap($d, ex - 5.5, ey - dir_y * 8.0 - 4.0, BtnB)
    }
    $d
}

draw_net : List(Canvas.Draw), F32, Bool, Bool, U32 -> List(Canvas.Draw)
draw_net = |acc, cam_y, is_top, light_on, tick| {
    var $d = acc
    left_x = rink_cx - goal_half_w
    w = goal_half_w * 2.0
    front_y = (if is_top { top_goal_y } else { bot_goal_y }) - cam_y
    net_y = if is_top { front_y - net_depth } else { front_y }

    if net_y + net_depth >= -10.0 and net_y <= screen_h + 10.0 {
        # Mesh backing tint
        $d = List.append($d, Canvas.alpha(0.68))
        $d = List.append($d, Canvas.rect(left_x + 2.0, net_y + 1.0, w - 4.0, net_depth - 2.0, Color.rgb(184, 206, 224)))
        $d = List.append($d, Canvas.alpha(1.0))

        # Crisp white diamond/grid netting
        var $nx = left_x + 5.0
        while $nx < left_x + w - 3.0 {
            $d = List.append($d, Canvas.line($nx, net_y + 2.0, $nx, net_y + net_depth - 2.0, 1.0, Color.rgb(242, 248, 255)))
            $nx = $nx + 5.0
        }
        var $ny = net_y + 4.0
        while $ny < net_y + net_depth - 1.0 {
            $d = List.append($d, Canvas.line(left_x + 2.0, $ny, left_x + w - 2.0, $ny, 1.0, Color.rgb(236, 244, 252)))
            $ny = $ny + 4.0
        }

        # Tubular red steel frame (crossbar, back bar, and posts)
        post_col = Color.rgb(212, 30, 44)
        post_hi = Color.rgb(252, 128, 138)
        back_bar_y = if is_top { net_y } else { net_y + net_depth - 2.0 }
        $d = List.append($d, Canvas.rect(left_x, back_bar_y, w, 2.5, post_col))
        $d = List.append($d, Canvas.rect(left_x, net_y, 2.5, net_depth, post_col))
        $d = List.append($d, Canvas.rect(left_x + w - 2.5, net_y, 2.5, net_depth, post_col))
        # Front crossbar highlight
        $d = List.append($d, Canvas.rect(left_x, front_y - 1.0, w, 2.0, post_col))
        $d = List.append($d, Canvas.rect(left_x + 1.0, front_y - 1.0, w - 2.0, 1.0, post_hi))

        # Goal judge lamp behind the end glass!
        lamp_y = if is_top { (rink_top - 10.0) - cam_y } else { (rink_bottom + 10.0) - cam_y }
        if light_on and ((tick // 4) % 2 == 0) {
            $d = List.append($d, Canvas.circle(rink_cx, lamp_y, 7.0, Color.rgba(255, 48, 52, 140), True))
            $d = List.append($d, Canvas.circle(rink_cx, lamp_y, 3.5, Color.rgb(255, 72, 68), True))
            $d = List.append($d, Canvas.circle(rink_cx, lamp_y, 1.5, Color.rgb(255, 240, 200), True))
        } else {
            $d = List.append($d, Canvas.circle(rink_cx, lamp_y, 3.0, Color.rgb(72, 24, 30), True))
        }
    }
    $d
}

draw_skater_with_stick : List(Canvas.Draw), U32, Bool, F32, F32, F32, F32, U32, Bool, Bool, F32, F32 -> List(Canvas.Draw)
draw_skater_with_stick = |acc, team_id, is_away, sx, sy, dx, dy, pose_code, is_gk, flash, windup_t, poke_t| {
    var $d = acc
    if sy < -22.0 or sy > screen_h + 22.0 {
        $d
    } else {
        # Crisp ice drop shadow
        $d = List.append($d, Canvas.alpha(0.32))
        $d = List.append($d, Canvas.rect(sx - 6.0, sy + 5.0, 12.0, 3.0, Color.rgb(64, 96, 128)))
        $d = List.append($d, Canvas.alpha(1.0))

        # Draw wooden hockey stick & taped blade dynamically!
        if pose_code != 4 {
            # Not fallen
            flip_s = dx < -0.15
            hand_x = sx + (if flip_s { -4.0 } else { 4.0 })
            hand_y = sy - 1.0
            if pose_code == 3 {
                # Celebration stick raised high!
                $d = List.append($d, Canvas.line(hand_x, hand_y - 3.0, hand_x + (if flip_s { -5.0 } else { 5.0 }), sy - 15.0, 1.5, Color.rgb(132, 86, 44)))
                $d = List.append($d, Canvas.line(hand_x + (if flip_s { -5.0 } else { 5.0 }), sy - 15.0, hand_x + (if flip_s { -9.0 } else { 9.0 }), sy - 16.0, 2.0, Color.rgb(22, 26, 34)))
            } else if windup_t > 0.05 {
                # Slap shot / one-timer windup pulled back high!
                bx = sx - dx * 9.0
                by = sy - 11.0
                $d = List.append($d, Canvas.line(hand_x, hand_y, bx, by, 1.5, Color.rgb(142, 94, 48)))
                $d = List.append($d, Canvas.line(bx, by, bx - dx * 4.0, by - 2.0, 2.0, Color.rgb(20, 22, 30)))
            } else {
                reach = if is_gk { 10.0 } else if poke_t > 0.0 { 16.5 } else { 11.0 }
                bx = sx + dx * reach
                by = sy + dy * reach + 3.0
                $d = List.append($d, Canvas.line(hand_x, hand_y, bx, by, 1.5, Color.rgb(138, 90, 44)))
                blade_x = bx + (if dx >= 0.0 { 3.5 } else { -3.5 })
                $d = List.append($d, Canvas.line(bx, by, blade_x, by + 1.0, 2.0, Color.rgb(22, 24, 32)))
            }
        }

        spr_name = sprite_id(team_id, is_away, code_to_suffix(pose_code))
        flip = dx < -0.15
        $d = List.append($d, Canvas.sprite(spr_name, sx, sy, Center, flip, flash, 1.0))
        $d
    }
}

# Render the full 16-bit arena, ice, markings, benches, crowd, skaters, nets, puck & glass
render_arena_world : Model, Bool -> List(Canvas.Draw)
render_arena_world = |m, is_replay| {
    # Camera + hit/board shake offset
    sh_x = if m.shake_t > 0.0 { ((m.tick.to_f32() * 2.7).sin()) * m.shake_mag } else { 0.0 }
    sh_y = if m.shake_t > 0.0 { ((m.tick.to_f32() * 3.3).cos()) * m.shake_mag } else { 0.0 }
    base_cam_y =
        if is_replay {
            match List.get(m.replay_buf, m.replay_idx.to_u64()) {
                Ok(rf) => rf.cam_y
                Err(_) => m.cam_y
            }
        } else {
            m.cam_y
        }
    cam_y = clamp_f32(0.0, world_h - screen_h, base_cam_y + sh_y)

    home_sp = team_spec(m.home_team)
    away_sp = team_spec(m.away_team)

    var $d = []

    # ------------------------------------------------------------------
    # 1. Exterior Stepped Dark Grandstands & Animated Spectators
    # ------------------------------------------------------------------
    $d = List.append($d, Canvas.rect(0.0, 0.0, screen_w, screen_h, Color.rgb(16, 20, 30)))

    # Stepped aisle bands along left/right/top/bottom stands
    $d = List.append($d, Canvas.rect(0.0, 0.0, 30.0, screen_h, Color.rgb(22, 27, 40)))
    $d = List.append($d, Canvas.rect(10.0, 0.0, 2.0, screen_h, Color.rgb(12, 15, 24)))
    $d = List.append($d, Canvas.rect(20.0, 0.0, 2.0, screen_h, Color.rgb(12, 15, 24)))
    $d = List.append($d, Canvas.rect(354.0, 0.0, 30.0, screen_h, Color.rgb(22, 27, 40)))
    $d = List.append($d, Canvas.rect(362.0, 0.0, 2.0, screen_h, Color.rgb(12, 15, 24)))
    $d = List.append($d, Canvas.rect(372.0, 0.0, 2.0, screen_h, Color.rgb(12, 15, 24)))

    # Animated Spectator Clusters (reds, blues, golds, whites, darks)
    crowd_cols = [
        Color.rgb(218, 44, 58),
        Color.rgb(42, 112, 226),
        Color.rgb(246, 204, 62),
        Color.rgb(232, 240, 250),
        Color.rgb(52, 62, 82),
        home_sp.primary,
        away_sp.primary,
    ]
    hype_amp = if m.cheer_active { 2.5 } else if m.crowd_hype > 0.35 { 1.5 } else { 0.0 }
    cheer_div = if m.cheer_active { 3.U32 } else { 4.U32 }
    start_row = (floor_i32(cam_y) // 10) * 10
    var $wy = start_row.to_f32()
    while $wy < cam_y + screen_h + 12.0 {
        sy = $wy - cam_y
        row_i = round_u32(max_f32(0.0, $wy)) // 10
        # Left & Right side spectators (skip recessed bench & penalty box cutouts!)
        in_left_bench = $wy >= 232.0 and $wy <= 424.0
        in_right_box = $wy >= 246.0 and $wy <= 410.0

        if !in_left_bench {
            for col_x in [4.0, 14.0, 24.0] {
                ci = (row_i * 7 + round_u32(col_x) * 3) % 7
                hop = if hype_amp > 0.0 and ((m.tick // cheer_div + ci) % 2 == 0) { -hype_amp } else { 0.0 }
                col = match List.get(crowd_cols, ci.to_u64()) {
                    Ok(c) => c
                    Err(_) => Color.rgb(220, 220, 230)
                }
                $d = List.append($d, Canvas.rect(col_x, sy + hop, 4.0, 4.0, col))
                $d = List.append($d, Canvas.rect(col_x + 1.0, sy + hop - 2.0, 2.0, 2.0, Color.rgb(238, 198, 166)))
            }
        }
        if !in_right_box {
            for col_x in [356.0, 366.0, 376.0] {
                ci = (row_i * 11 + round_u32(col_x) * 5) % 7
                hop = if hype_amp > 0.0 and ((m.tick // cheer_div + ci) % 2 == 0) { -hype_amp } else { 0.0 }
                col = match List.get(crowd_cols, ci.to_u64()) {
                    Ok(c) => c
                    Err(_) => Color.rgb(220, 220, 230)
                }
                $d = List.append($d, Canvas.rect(col_x, sy + hop, 4.0, 4.0, col))
                $d = List.append($d, Canvas.rect(col_x + 1.0, sy + hop - 2.0, 2.0, 2.0, Color.rgb(238, 198, 166)))
            }
        }
        # Top & Bottom endzone stands
        if $wy < rink_top - 10.0 or $wy > rink_bottom + 14.0 {
            var $cx = 42.0
            while $cx < 342.0 {
                ci = (row_i * 5 + round_u32($cx) * 3) % 7
                hop = if hype_amp > 0.0 and ((m.tick // cheer_div + ci) % 2 == 0) { -hype_amp } else { 0.0 }
                col = match List.get(crowd_cols, ci.to_u64()) {
                    Ok(c) => c
                    Err(_) => Color.rgb(220, 220, 230)
                }
                $d = List.append($d, Canvas.rect($cx, sy + hop, 5.0, 4.0, col))
                $d = List.append($d, Canvas.rect($cx + 1.0, sy + hop - 2.0, 3.0, 2.0, Color.rgb(238, 198, 166)))
                $cx = $cx + 10.0
            }
        }
        $wy = $wy + 10.0
    }

    # ------------------------------------------------------------------
    # 2. Recessed Player Benches (Left) & Penalty / Official Boxes (Right)
    # ------------------------------------------------------------------
    # Home Bench (left upper-mid: y=236..312)
    hb_y = 236.0 - cam_y
    if hb_y + 76.0 > 0.0 and hb_y < screen_h {
        $d = List.append($d, Canvas.rect(12.0, hb_y, 22.0, 76.0, Color.rgb(28, 34, 48)))
        $d = List.append($d, Canvas.rect(14.0, hb_y + 2.0, 6.0, 72.0, Color.rgb(112, 78, 46)))
        var $bi = 0.U32
        while $bi < 3 {
            py = hb_y + 14.0 + $bi.to_f32() * 21.0
            bob = if (m.tick // 20 + $bi) % 2 == 0 { 0.0 } else { 1.0 }
            $d = List.append($d, Canvas.rect(17.0 + bob, py, 8.0, 9.0, home_sp.primary))
            $d = List.append($d, Canvas.rect(19.0 + bob, py - 3.0, 5.0, 4.0, Color.rgb(242, 200, 168)))
            $d = List.append($d, Canvas.rect(19.0 + bob, py - 4.0, 5.0, 2.0, home_sp.primary))
            $bi = $bi + 1
        }
        # Open-gate glowing marker when Home skaters are queued to swap at the bench!
        if !is_replay and any_sub_pending(m.skaters) {
            gate_col = if (m.tick // 8) % 2 == 0 { Color.rgb(84, 234, 116) } else { Color.rgb(255, 224, 68) }
            $d = List.append($d, Canvas.rect(rink_left - 2.0, hb_y + 12.0, 4.0, 52.0, gate_col))
            $d = List.append($d, Canvas.text("SUB", rink_left + 12.0, hb_y + 34.0, Color.rgb(18, 118, 68), Center, 1))
        }
    }
    # Away Bench (left lower-mid: y=344..420)
    ab_y = 344.0 - cam_y
    if ab_y + 76.0 > 0.0 and ab_y < screen_h {
        $d = List.append($d, Canvas.rect(12.0, ab_y, 22.0, 76.0, Color.rgb(28, 34, 48)))
        $d = List.append($d, Canvas.rect(14.0, ab_y + 2.0, 6.0, 72.0, Color.rgb(112, 78, 46)))
        var $bi = 0.U32
        while $bi < 3 {
            py = ab_y + 14.0 + $bi.to_f32() * 21.0
            bob = if (m.tick // 22 + $bi) % 2 == 0 { 0.0 } else { 1.0 }
            $d = List.append($d, Canvas.rect(17.0 + bob, py, 8.0, 9.0, Color.rgb(242, 246, 252)))
            $d = List.append($d, Canvas.rect(17.0 + bob, py + 4.0, 8.0, 2.0, away_sp.primary))
            $d = List.append($d, Canvas.rect(19.0 + bob, py - 3.0, 5.0, 4.0, Color.rgb(242, 200, 168)))
            $d = List.append($d, Canvas.rect(19.0 + bob, py - 4.0, 5.0, 2.0, away_sp.primary))
            $bi = $bi + 1
        }
        # Open-gate glowing marker when Home skaters are queued to swap at the bench!
        if !is_replay and any_sub_pending(m.skaters) {
            gate_col = if (m.tick // 8) % 2 == 0 { Color.rgb(84, 234, 116) } else { Color.rgb(255, 224, 68) }
            $d = List.append($d, Canvas.rect(rink_left - 2.0, hb_y + 12.0, 4.0, 52.0, gate_col))
            $d = List.append($d, Canvas.text("SUB", rink_left + 12.0, hb_y + 34.0, Color.rgb(18, 118, 68), Center, 1))
        }
    }
    # Right side Penalty Boxes & Official Scorekeeper Box
    pb1_y = 250.0 - cam_y
    if pb1_y + 160.0 > 0.0 and pb1_y < screen_h {
        # Upper Penalty Box
        $d = List.append($d, Canvas.rect(350.0, pb1_y, 22.0, 44.0, Color.rgb(28, 34, 48)))
        $d = List.append($d, Canvas.rect(364.0, pb1_y + 3.0, 5.0, 38.0, Color.rgb(108, 74, 44)))
        # Center Timekeeper/Official Box
        $d = List.append($d, Canvas.rect(350.0, pb1_y + 54.0, 22.0, 48.0, Color.rgb(34, 40, 56)))
        $d = List.append($d, Canvas.rect(357.0, pb1_y + 72.0, 8.0, 10.0, Color.rgb(236, 240, 248)))
        $d = List.append($d, Canvas.rect(359.0, pb1_y + 72.0, 2.0, 10.0, Color.rgb(24, 28, 38)))
        $d = List.append($d, Canvas.rect(363.0, pb1_y + 72.0, 2.0, 10.0, Color.rgb(24, 28, 38)))
        $d = List.append($d, Canvas.rect(359.0, pb1_y + 68.0, 5.0, 4.0, Color.rgb(242, 200, 168)))
        # Lower Penalty Box
        $d = List.append($d, Canvas.rect(350.0, pb1_y + 112.0, 22.0, 44.0, Color.rgb(28, 34, 48)))
        $d = List.append($d, Canvas.rect(364.0, pb1_y + 115.0, 5.0, 38.0, Color.rgb(108, 74, 44)))
    }

    # ------------------------------------------------------------------
    # 3. Rounded Rink Dasher Boards, Yellow Kickplate & Pale Sky-Blue Ice
    # ------------------------------------------------------------------
    board_col = Color.rgb(46, 54, 70)
    board_cap = Color.rgb(88, 100, 122)
    kick_col = Color.rgb(242, 212, 86)
    ice_col = Color.rgb(206, 232, 248)
    ice_sheen = Color.rgb(214, 238, 252)

    # Draw straight mid-rink section fast in single rects!
    mid_top_y = max_f32(0.0, (rink_top + corner_r) - cam_y)
    mid_bot_y = min_f32(screen_h, (rink_bottom - corner_r) - cam_y)
    if mid_bot_y > mid_top_y {
        mh = mid_bot_y - mid_top_y
        $d = List.append($d, Canvas.rect(rink_left - 8.0 + sh_x, mid_top_y, (rink_right - rink_left) + 16.0, mh, board_col))
        $d = List.append($d, Canvas.rect(rink_left - 8.0 + sh_x, mid_top_y, 2.0, mh, board_cap))
        $d = List.append($d, Canvas.rect(rink_right + 6.0 + sh_x, mid_top_y, 2.0, mh, board_cap))
        $d = List.append($d, Canvas.rect(rink_left - 2.0 + sh_x, mid_top_y, (rink_right - rink_left) + 4.0, mh, kick_col))
        $d = List.append($d, Canvas.rect(rink_left + sh_x, mid_top_y, rink_right - rink_left, mh, ice_col))
    }

    # Draw top & bottom rounded corner regions scanline-by-scanline (2px steps for fast 60FPS!)
    for is_top_end in [True, False] {
        y0 = if is_top_end { rink_top - 8.0 } else { rink_bottom - corner_r }
        y1 = if is_top_end { rink_top + corner_r } else { rink_bottom + 8.0 }
        vis_y0 = max_f32(y0, cam_y - 2.0)
        vis_y1 = min_f32(y1, cam_y + screen_h + 2.0)
        var $yy = vis_y0
        while $yy < vis_y1 {
            sy = $yy - cam_y
            # Concentric rounded corner arcs for boards (+8), kickplate (+2), and ice (+0)!
            bb = rink_bounds_at_y($yy, 8.0)
            if bb.w > 4.0 {
                $d = List.append($d, Canvas.rect(bb.x0 + sh_x, sy, bb.w, 2.5, board_col))
            }
            if $yy >= rink_top - 2.0 and $yy <= rink_bottom + 2.0 {
                kb = rink_bounds_at_y($yy, 2.0)
                if kb.w > 2.0 {
                    $d = List.append($d, Canvas.rect(kb.x0 + sh_x, sy, kb.w, 2.5, kick_col))
                }
            }
            if $yy >= rink_top and $yy <= rink_bottom {
                ib = rink_bounds_at_y($yy, 0.0)
                if ib.w > 0.0 {
                    $d = List.append($d, Canvas.rect(ib.x0 + sh_x, sy, ib.w, 2.5, ice_col))
                }
            }
            $yy = $yy + 2.0
        }
    }

    # Subtle horizontal Zamboni sheen bands on ice
    var $band_y = rink_top + 20.0
    while $band_y < rink_bottom - 16.0 {
        sy = $band_y - cam_y
        if sy > -12.0 and sy < screen_h {
            ii = rink_inset_at_y($band_y)
            $d = List.append($d, Canvas.rect(rink_left + ii + 2.0 + sh_x, sy, (rink_right - rink_left) - ii * 2.0 - 4.0, 8.0, ice_sheen))
        }
        $band_y = $band_y + 24.0
    }

    # ------------------------------------------------------------------
    # 4. Painted Flat Ice Markings (Lines, Center Logo, Circles & Creases)
    # ------------------------------------------------------------------
    red_line = Color.rgb(206, 36, 52)
    blue_line = Color.rgb(34, 86, 206)
    crease_fill = Color.rgb(150, 204, 242)

    # Goal lines (top & bottom)
    for gy in [top_goal_y, bot_goal_y] {
        sy = gy - cam_y
        if sy >= -4.0 and sy <= screen_h + 4.0 {
            ii = rink_inset_at_y(gy)
            $d = List.append($d, Canvas.rect(rink_left + ii + sh_x, sy - 1.0, (rink_right - rink_left) - ii * 2.0, 2.0, red_line))
        }
    }

    # Blue lines (crisp royal-blue 4px stripes)
    for by in [top_blue_y, bot_blue_y] {
        sy = by - cam_y
        if sy >= -6.0 and sy <= screen_h + 6.0 {
            $d = List.append($d, Canvas.rect(rink_left + sh_x, sy - 2.0, rink_right - rink_left, 4.0, blue_line))
        }
    }

    # Dashed Red-and-White Center Line + Center Ice Team Logo!
    cy_s = rink_cy - cam_y
    if cy_s >= -36.0 and cy_s <= screen_h + 36.0 {
        $d = List.append($d, Canvas.rect(rink_left + sh_x, cy_s - 2.0, rink_right - rink_left, 4.0, red_line))
        var $dx_dash = rink_left + 6.0
        while $dx_dash < rink_right - 6.0 {
            $d = List.append($d, Canvas.rect($dx_dash + sh_x, cy_s - 1.0, 6.0, 2.0, Color.rgb(246, 250, 255)))
            $dx_dash = $dx_dash + 14.0
        }
        # Center ice circle & Home Team crest emblem!
        $d = List.append($d, Canvas.circle(rink_cx + sh_x, cy_s, 30.0, blue_line, False))
        $d = List.append($d, Canvas.circle(rink_cx + sh_x, cy_s, 29.0, blue_line, False))
        $d = List.append($d, Canvas.alpha(0.28))
        $d = List.append($d, Canvas.circle(rink_cx + sh_x, cy_s, 21.0, home_sp.primary, True))
        $d = List.append($d, Canvas.alpha(0.55))
        $d = List.append($d, Canvas.circle(rink_cx + sh_x, cy_s, 14.0, home_sp.secondary, False))
        $d = List.append($d, Canvas.text(home_sp.code, rink_cx + sh_x, cy_s - 3.0, home_sp.primary, Center, 1))
        $d = List.append($d, Canvas.alpha(1.0))
        $d = List.append($d, Canvas.circle(rink_cx + sh_x, cy_s, 3.0, blue_line, True))
    }

    # 4 End-Zone Faceoff Circles with Crimson Rings, Hash Marks & Cross Dots
    for fc in [
        { x: 112.0, y: 152.0 },
        { x: 272.0, y: 152.0 },
        { x: 112.0, y: 504.0 },
        { x: 272.0, y: 504.0 },
    ] {
        sy = fc.y - cam_y
        if sy >= -32.0 and sy <= screen_h + 32.0 {
            fx = fc.x + sh_x
            $d = List.append($d, Canvas.circle(fx, sy, 26.0, red_line, False))
            # Outer hash marks
            $d = List.append($d, Canvas.rect(fx - 31.0, sy - 6.0, 5.0, 2.0, red_line))
            $d = List.append($d, Canvas.rect(fx - 31.0, sy + 4.0, 5.0, 2.0, red_line))
            $d = List.append($d, Canvas.rect(fx + 26.0, sy - 6.0, 5.0, 2.0, red_line))
            $d = List.append($d, Canvas.rect(fx + 26.0, sy + 4.0, 5.0, 2.0, red_line))
            # Faceoff dot + cross ticks
            $d = List.append($d, Canvas.circle(fx, sy, 2.5, red_line, True))
            $d = List.append($d, Canvas.rect(fx - 6.0, sy - 1.0, 2.0, 2.0, red_line))
            $d = List.append($d, Canvas.rect(fx + 4.0, sy - 1.0, 2.0, 2.0, red_line))
        }
    }

    # 4 Neutral Zone Faceoff Dots
    for nd in [
        { x: 112.0, y: 248.0 },
        { x: 272.0, y: 248.0 },
        { x: 112.0, y: 408.0 },
        { x: 272.0, y: 408.0 },
    ] {
        sy = nd.y - cam_y
        if sy >= -6.0 and sy <= screen_h + 6.0 {
            $d = List.append($d, Canvas.circle(nd.x + sh_x, sy, 2.5, red_line, True))
        }
    }

    # Shaded Light-Blue D-Shaped Goal Creases outlined in Red
    top_cr_y = top_goal_y - cam_y
    if top_cr_y >= -30.0 and top_cr_y <= screen_h + 30.0 {
        var $dy = 1.0
        while $dy <= crease_r {
            hw = (crease_r * crease_r - $dy * $dy).sqrt()
            $d = List.append($d, Canvas.rect(rink_cx - hw + sh_x, top_cr_y + $dy, hw * 2.0, 1.5, crease_fill))
            $d = List.append($d, Canvas.rect(rink_cx - hw + sh_x, top_cr_y + $dy, 1.5, 1.5, red_line))
            $d = List.append($d, Canvas.rect(rink_cx + hw - 1.5 + sh_x, top_cr_y + $dy, 1.5, 1.5, red_line))
            $dy = $dy + 1.5
        }
        $d = List.append($d, Canvas.rect(rink_cx - 8.0 + sh_x, top_cr_y + crease_r - 1.0, 16.0, 1.5, red_line))
    }
    bot_cr_y = bot_goal_y - cam_y
    if bot_cr_y >= -30.0 and bot_cr_y <= screen_h + 30.0 {
        var $dy = 1.0
        while $dy <= crease_r {
            hw = (crease_r * crease_r - $dy * $dy).sqrt()
            $d = List.append($d, Canvas.rect(rink_cx - hw + sh_x, bot_cr_y - $dy, hw * 2.0, 1.5, crease_fill))
            $d = List.append($d, Canvas.rect(rink_cx - hw + sh_x, bot_cr_y - $dy, 1.5, 1.5, red_line))
            $d = List.append($d, Canvas.rect(rink_cx + hw - 1.5 + sh_x, bot_cr_y - $dy, 1.5, 1.5, red_line))
            $dy = $dy + 1.5
        }
        $d = List.append($d, Canvas.rect(rink_cx - 8.0 + sh_x, bot_cr_y - crease_r, 16.0, 1.5, red_line))
    }

    # ------------------------------------------------------------------
    # 5. Top Net (drawn before players in front of it, after behind-net players)
    # ------------------------------------------------------------------
    $d = draw_net($d, cam_y, True, m.goal_light_t > 0.0 and m.goal_light_top, m.tick)

    # ------------------------------------------------------------------
    # 6. On-Ice Star Decals & Jersey Numbers Under Active Players
    # ------------------------------------------------------------------
    if !is_replay {
        # Active Human Skater / Manual Goalie Star Decal
        ctrl = get_skater(m.skaters, m.controlled_id)
        csx = ctrl.x + sh_x
        csy = ctrl.y - cam_y + 4.0
        if csy >= -16.0 and csy <= screen_h + 16.0 {
            star_col =
                if m.manual_goalie {
                    Color.rgb(255, 214, 62)
                } else if ctrl.windup_t > 0.08 or ctrl.one_timer_primed {
                    Color.rgb(255, 92, 146)
                } else {
                    Color.rgb(34, 238, 255)
                }
            star_rim = if m.manual_goalie { Color.rgb(176, 124, 14) } else { Color.rgb(16, 120, 168) }
            $d = draw_ice_star($d, csx, csy, star_col, star_rim, True)
            # Small jersey number tag beneath controlled skater!
            $d = List.append($d, Canvas.text(U32.to_str(ctrl.num), csx, csy + 8.0, Color.rgb(16, 26, 44), Center, 1))
        }

        # Live Pass Target (Offense) or Player-Switch Target (Defense) Directional Indicator!
        if m.screen == Playing {
            home_owns = m.puck.owner_id >= 0 and m.puck.owner_id < 4
            if home_owns and ctrl.knockdown_t <= 0.0 {
                aim = read_move_vec(m.prev_pad)
                tgt_i = find_pass_target(m.skaters, ctrl, aim.x, aim.y)
                if tgt_i >= 0 {
                    ptgt = get_skater(m.skaters, i32_to_u32(tgt_i))
                    p_charge = clamp_f32(0.0, 1.0, m.b_hold_t / 0.45)
                    # Lead-passing is implied under the hood — show target directly on teammate!
                    $d = draw_target_guide(
                        $d,
                        csx,
                        csy,
                        ptgt.x + sh_x,
                        ptgt.y - cam_y + 4.0,
                        Color.btn_b,
                        Color.rgb(168, 120, 12),
                        m.tick,
                        True,
                        p_charge,
                    )
                }
            } else if !home_owns and !m.manual_goalie and !(m.puck.pass_target_id >= 0 and m.puck.pass_target_id < 3 and m.puck.pass_timer > 0.0) {
                sw_id = next_switch_target(m.skaters, m.controlled_id, m.puck.x, m.puck.y)
                if sw_id != m.controlled_id {
                    sw = get_skater(m.skaters, sw_id)
                    $d = draw_target_guide(
                        $d,
                        csx,
                        csy,
                        sw.x + sh_x,
                        sw.y - cam_y + 4.0,
                        Color.btn_b,
                        Color.rgb(168, 120, 12),
                        m.tick,
                        False,
                        0.0,
                    )
                }
            }
        }

        # Primed One-Timer receiver star (Yellow B in-flight, Red A when one-timer primed!)
        if m.puck.pass_target_id >= 0 and m.puck.pass_target_id < 3 and m.puck.pass_timer > 0.0 {
            rec = get_skater(m.skaters, i32_to_u32(m.puck.pass_target_id))
            if rec.id != m.controlled_id {
                rsy = rec.y - cam_y + 4.0
                rcol = if rec.one_timer_primed { Color.btn_a } else { Color.btn_b }
                rrim = if rec.one_timer_primed { Color.rgb(156, 26, 36) } else { Color.rgb(168, 120, 12) }
                $d = draw_ice_star($d, rec.x + sh_x, rsy, rcol, rrim, rec.one_timer_primed)
            }
        }

        # Subtle crimson outline star under CPU puck carrier (or nearest defender)
        cpu_star_id = if m.puck.owner_id >= 4 { i32_to_u32(m.puck.owner_id) } else { find_closest_skater(m.skaters, 1, m.puck.x, m.puck.y, -1) }
        csk = get_skater(m.skaters, cpu_star_id)
        $d = draw_ice_star($d, csk.x + sh_x, csk.y - cam_y + 4.0, Color.rgb(232, 62, 82), Color.rgb(156, 24, 40), False)
    }

    # ------------------------------------------------------------------
    # 7. Skaters & Goalies (Live or Replay Snapshot)
    # ------------------------------------------------------------------
    if is_replay {
        match List.get(m.replay_buf, m.replay_idx.to_u64()) {
            Ok(rf) => {
                for rs in rf.skaters {
                    tid = if rs.team == 0 { m.home_team } else { m.away_team }
                    $d = draw_skater_with_stick($d, tid, rs.team == 1, rs.x + sh_x, rs.y - cam_y, rs.dir_x, rs.dir_y, rs.pose_code, rs.is_goalie, False, 0.0, 0.0)
                }
            }
            Err(_) => {}
        }
    } else {
        for sk in m.skaters {
            tid = if sk.team == 0 { m.home_team } else { m.away_team }
            pose = if m.screen == GoalCeleb and sk.team == m.celeb_team and !is_goalie(sk.role) {
                Celebrate
            } else {
                skater_pose(sk)
            }
            $d = draw_skater_with_stick($d, tid, sk.team == 1, sk.x + sh_x, sk.y - cam_y, sk.dir_x, sk.dir_y, pose_to_code(pose), is_goalie(sk.role), sk.flash_t > 0.0, sk.windup_t, sk.poke_t)
            if sk.sub_pending and sk.team == 0 and m.screen == Playing {
                $d = List.append($d, Canvas.text("SUB", sk.x + sh_x, sk.y - cam_y - 16.0, Color.rgb(18, 118, 68), Center, 1))
            }
        }

        # Live Shot (A) or Pass (B) Charge-Up Meter floating cleanly above puck carrier!
        if m.screen == Playing and m.puck.owner_id >= 0 and m.puck.owner_id < 4 {
            carrier = get_skater(m.skaters, i32_to_u32(m.puck.owner_id))
            if m.a_hold_t > 0.02 {
                $d = draw_charge_bar($d, carrier.x + sh_x, carrier.y - cam_y, m.a_hold_t / 0.55, True, m.tick)
            } else if m.b_hold_t > 0.02 {
                $d = draw_charge_bar($d, carrier.x + sh_x, carrier.y - cam_y, m.b_hold_t / 0.45, False, m.tick)
            }
        }
    }

    # ------------------------------------------------------------------
    # 8. Puck, Shadow & Hard-Shot Motion Trail
    # ------------------------------------------------------------------
    if !is_replay {
        for tp in m.trail {
            a = clamp_f32(0.08, 0.45, tp.life * 2.2)
            $d = List.append($d, Canvas.alpha(a))
            $d = List.append($d, Canvas.circle(tp.x + sh_x, tp.y - cam_y, 2.2, Color.rgb(24, 34, 52), True))
        }
        $d = List.append($d, Canvas.alpha(1.0))
    }

    puck_x =
        if is_replay {
            match List.get(m.replay_buf, m.replay_idx.to_u64()) {
                Ok(rf) => rf.px
                Err(_) => m.puck.x
            }
        } else {
            m.puck.x
        }
    puck_y =
        if is_replay {
            match List.get(m.replay_buf, m.replay_idx.to_u64()) {
                Ok(rf) => rf.py
                Err(_) => m.puck.y
            }
        } else {
            m.puck.y
        }
    puck_z = if is_replay { 0.0 } else { m.puck.z }
    psy = puck_y - cam_y
    if psy >= -14.0 and psy <= screen_h + 10.0 {
        # Shadow stays flat on ice while airborne saucer pass arcs visibly above it!
        shad_a = clamp_f32(0.18, 0.36, 0.35 - puck_z * 0.018)
        $d = List.append($d, Canvas.alpha(shad_a))
        $d = List.append($d, Canvas.circle(puck_x + 1.0 + sh_x, psy + 1.5 + puck_z * 0.15, 2.8, Color.rgb(30, 50, 74), True))
        $d = List.append($d, Canvas.alpha(1.0))
        p_rad = 2.6 + min_f32(1.0, puck_z * 0.10)
        p_draw_y = psy - puck_z
        $d = List.append($d, Canvas.circle(puck_x + sh_x, p_draw_y, p_rad, Color.rgb(12, 14, 20), True))
        $d = List.append($d, Canvas.rect(puck_x - 1.0 + sh_x, p_draw_y - 1.5, 1.5, 1.0, if puck_z > 1.2 { Color.btn_b } else { Color.rgb(92, 102, 122) }))
    }

    # ------------------------------------------------------------------
    # 9. Bottom Net & Ice Spray / Hit Particles
    # ------------------------------------------------------------------
    $d = draw_net($d, cam_y, False, m.goal_light_t > 0.0 and !m.goal_light_top, m.tick)

    for pt in m.particles {
        py = pt.y - cam_y
        if py >= -4.0 and py <= screen_h + 4.0 {
            a = clamp_f32(0.1, 1.0, pt.life / pt.max_life)
            $d = List.append($d, Canvas.alpha(a))
            $d = List.append($d, Canvas.rect(pt.x + sh_x, py, pt.size, pt.size, pt.col))
        }
    }
    $d = List.append($d, Canvas.alpha(1.0))

    # ------------------------------------------------------------------
    # 10. See-Through Glass Barrier & Dark Stanchions along Side Boards
    # ------------------------------------------------------------------
    $d = List.append($d, Canvas.alpha(0.28))
    $d = List.append($d, Canvas.rect(rink_left - 8.0 + sh_x, 0.0, 3.0, screen_h, Color.rgb(176, 224, 250)))
    $d = List.append($d, Canvas.rect(rink_right + 5.0 + sh_x, 0.0, 3.0, screen_h, Color.rgb(176, 224, 250)))
    $d = List.append($d, Canvas.alpha(0.75))
    var $st_y = ((floor_i32(cam_y) // 36) * 36).to_f32()
    while $st_y < cam_y + screen_h + 36.0 {
        if $st_y > rink_top + corner_r and $st_y < rink_bottom - corner_r {
            ssy = $st_y - cam_y
            $d = List.append($d, Canvas.rect(rink_left - 9.0 + sh_x, ssy, 5.0, 2.0, Color.rgb(34, 42, 58)))
            $d = List.append($d, Canvas.rect(rink_right + 4.0 + sh_x, ssy, 5.0, 2.0, Color.rgb(34, 42, 58)))
        }
        $st_y = $st_y + 36.0
    }
    $d = List.append($d, Canvas.alpha(1.0))

    $d
}

# ==============================================================================
# 12. BROADCAST HUD, LINE CHANGE OVERLAY, MENUS, PAUSE & REPLAY
# ==============================================================================

render_hud : List(Canvas.Draw), Model -> List(Canvas.Draw)
render_hud = |acc, m| {
    var $d = acc
    home_sp = team_spec(m.home_team)
    away_sp = team_spec(m.away_team)

    # 1. Temporary Top-Center Event Banner (never blocks goal mouth!)
    if m.banner_t > 0.0 and !Str.is_empty(m.banner_title) {
        bw = 214.0
        bx = (screen_w - bw) * 0.5
        bh = if Str.is_empty(m.banner_sub) { 18.0 } else { 27.0 }
        $d = draw_bevel_box($d, bx, 6.0, bw, bh, Color.rgb(14, 18, 30), m.banner_col)
        $d = List.append($d, Canvas.text(m.banner_title, rink_cx, 11.0, m.banner_col, Center, 1))
        if !Str.is_empty(m.banner_sub) {
            $d = List.append($d, Canvas.text(m.banner_sub, rink_cx, 21.0, Color.rgb(242, 246, 255), Center, 1))
        }
    }

    # Goal Celebration quick replay hint pill with canonical Y (Green) & A (Red) button caps
    if m.screen == GoalCeleb and List.len(m.replay_buf) > 4 {
        $d = List.append($d, Canvas.rect(114.0, 35.0, 156.0, 13.0, Color.rgba(14, 18, 30, 220)))
        $d = Canvas.btn_prompt($d, 120.0, 37.0, BtnY, "REPLAY", Color.rgb(246, 250, 255))
        $d = Canvas.btn_prompt($d, 198.0, 37.0, BtnA, "FACEOFF", Color.rgb(246, 250, 255))
    }

    # Faceoff prompt right above center/dot when ready (canonical Red A cap!)
    if m.screen == Faceoff and m.faceoff_t <= 0.42 {
        $d = List.append($d, Canvas.rect(148.0, 37.0, 88.0, 13.0, Color.rgb(186, 28, 42)))
        $d = Canvas.btn_cap($d, 154.0, 39.0, BtnA)
        $d = List.append($d, Canvas.text("DROP!!", 170.0, 40.0, Color.rgb(255, 248, 212), Left, 1))
    }

    # 2. Compact Line Change / Fatigue Overlay (horizontal green->red stamina bars)
    if m.line_menu_open {
        lx = 108.0
        ly = 178.0
        lw = 168.0
        lh = 56.0
        $d = draw_bevel_box($d, lx, ly, lw, lh, Color.rgb(14, 18, 30), Color.rgb(72, 224, 255))
        hdr = if m.pending_line != m.active_line { "BENCH CHANGE -> L${U32.to_str(m.pending_line + 1)}" } else { "LINE CHANGE  [L/R]" }
        $d = List.append($d, Canvas.text(hdr, rink_cx, ly + 5.0, Color.rgb(186, 212, 240), Center, 1))
        var $li = 0.U32
        while $li < 3 {
            ry = ly + 17.0 + $li.to_f32() * 12.0
            stam = line_stamina(m, $li)
            is_act = m.active_line == $li
            is_pend = m.pending_line == $li and m.pending_line != m.active_line
            lbl_col = if is_pend { Color.rgb(84, 234, 116) } else if is_act { Color.rgb(255, 224, 72) } else { Color.rgb(182, 194, 214) }
            prefix = if is_pend { "*" } else if is_act { ">" } else { " " }
            $d = List.append($d, Canvas.text("${prefix}L${U32.to_str($li + 1)}", lx + 8.0, ry, lbl_col, Left, 1))
            # Stamina bar background
            bx = lx + 34.0
            bw = 122.0
            $d = List.append($d, Canvas.rect(bx, ry + 1.0, bw, 6.0, Color.rgb(30, 36, 50)))
            fill_w = bw * clamp_f32(0.05, 1.0, stam)
            bar_col =
                if stam > 0.65 {
                    Color.rgb(66, 228, 126)
                } else if stam > 0.38 {
                    Color.rgb(246, 202, 54)
                } else {
                    Color.rgb(236, 62, 74)
                }
            $d = List.append($d, Canvas.rect(bx, ry + 1.0, fill_w, 6.0, bar_col))
            $li = $li + 1
        }
    }

    # 3. Bottom-Left CLOCK BOX (dark beveled box with emblem + period + time)
    $d = draw_bevel_box($d, 6.0, 212.0, 96.0, 22.0, Color.rgb(14, 18, 30), Color.rgb(72, 168, 242))
    # Small puck/shield emblem
    $d = List.append($d, Canvas.circle(17.0, 224.0, 4.5, Color.rgb(246, 202, 58), True))
    $d = List.append($d, Canvas.circle(17.0, 224.0, 2.5, Color.rgb(18, 22, 34), True))
    clock_txt = "${period_label(m.period)} ${format_clock(m.clock_sec)}"
    $d = List.append($d, Canvas.text(clock_txt, 26.0, 220.0, Color.rgb(246, 250, 255), Left, 1))

    # Manual Goalie badge above clock when active (canonical Blue X button cap!)
    if m.manual_goalie {
        $d = List.append($d, Canvas.rect(6.0, 196.0, 74.0, 13.0, Color.rgb(22, 46, 86)))
        $d = List.append($d, Canvas.rect(6.0, 196.0, 74.0, 1.0, Color.btn_x))
        $d = Canvas.btn_prompt($d, 10.0, 198.0, BtnX, "GOALIE", Color.rgb(244, 248, 255))
    }

    # 4. Bottom-Right SCORE BOX (matching beveled box with 3-letter team codes & scores)
    $d = draw_bevel_box($d, 268.0, 212.0, 110.0, 22.0, Color.rgb(14, 18, 30), Color.rgb(242, 204, 66))
    # Home block
    $d = List.append($d, Canvas.rect(272.0, 218.0, 3.0, 12.0, home_sp.primary))
    $d = List.append($d, Canvas.text(home_sp.code, 278.0, 220.0, Color.rgb(232, 240, 255), Left, 1))
    $d = List.append($d, Canvas.text(U32.to_str(m.home_score), 316.0, 220.0, Color.rgb(255, 224, 72), Right, 1))
    # Divider
    $d = List.append($d, Canvas.rect(321.0, 217.0, 1.0, 13.0, Color.rgb(66, 78, 102)))
    # Away block
    $d = List.append($d, Canvas.rect(326.0, 218.0, 3.0, 12.0, away_sp.primary))
    $d = List.append($d, Canvas.text(away_sp.code, 332.0, 220.0, Color.rgb(232, 240, 255), Left, 1))
    $d = List.append($d, Canvas.text(U32.to_str(m.away_score), 372.0, 220.0, Color.rgb(255, 224, 72), Right, 1))

    $d
}

render_replay : Model -> List(Canvas.Draw)
render_replay = |m| {
    var $d = render_arena_world(m, True)
    # Flashing retro broadcast REPLAY badge
    $d = draw_bevel_box($d, 8.0, 8.0, 112.0, 18.0, Color.rgb(14, 18, 30), Color.rgb(236, 48, 62))
    if (m.tick // 12) % 2 == 0 {
        $d = List.append($d, Canvas.circle(18.0, 17.0, 3.0, Color.rgb(255, 56, 68), True))
    }
    $d = List.append($d, Canvas.text("INSTANT REPLAY", 26.0, 14.0, Color.rgb(248, 250, 255), Left, 1))
    $d = List.append($d, Canvas.rect(112.0, 219.0, 160.0, 15.0, Color.rgba(14, 18, 30, 224)))
    $d = List.append($d, Canvas.text("SLOW-MO", 120.0, 223.0, Color.rgb(255, 224, 96), Left, 1))
    $d = Canvas.btn_cap($d, 174.0, 222.0, BtnA)
    $d = Canvas.btn_prompt($d, 188.0, 222.0, BtnB, "EXIT", Color.rgb(246, 250, 255))
    $d
}

render_pause_overlay : List(Canvas.Draw), Model -> List(Canvas.Draw)
render_pause_overlay = |acc, m| {
    var $d = acc
    home_sp = team_spec(m.home_team)
    away_sp = team_spec(m.away_team)

    # Dim live ice
    $d = List.append($d, Canvas.alpha(0.76))
    $d = List.append($d, Canvas.rect(0.0, 0.0, screen_w, screen_h, Color.rgb(10, 14, 24)))
    $d = List.append($d, Canvas.alpha(1.0))

    # Flat dark broadcast scoreboard & stats panel
    $d = draw_bevel_box($d, 36.0, 16.0, 312.0, 208.0, Color.rgb(16, 20, 34), Color.rgb(72, 184, 255))
    $d = List.append($d, Canvas.text("GAME PAUSED  -  ${period_label(m.period)} ${format_clock(m.clock_sec)}", rink_cx, 24.0, Color.rgb(255, 224, 72), Center, 1))

    # Score header row
    $d = List.append($d, Canvas.rect(52.0, 38.0, 280.0, 24.0, Color.rgb(24, 30, 48)))
    $d = List.append($d, Canvas.rect(56.0, 42.0, 5.0, 16.0, home_sp.primary))
    $d = List.append($d, Canvas.text("${home_sp.code}  ${U32.to_str(m.home_score)}", 68.0, 45.0, Color.rgb(248, 250, 255), Left, 2))
    $d = List.append($d, Canvas.text("VS", rink_cx, 48.0, Color.rgb(142, 160, 192), Center, 1))
    $d = List.append($d, Canvas.rect(323.0, 42.0, 5.0, 16.0, away_sp.primary))
    $d = List.append($d, Canvas.text("${U32.to_str(m.away_score)}  ${away_sp.code}", 316.0, 45.0, Color.rgb(248, 250, 255), Right, 2))

    # Stats table
    stat_rows = [
        { label: "SHOTS ON GOAL", h: m.stats.home_sog, a: m.stats.away_sog },
        { label: "BODY CHECKS", h: m.stats.home_hits, a: m.stats.away_hits },
        { label: "FACEOFFS WON", h: m.stats.home_fow, a: m.stats.away_fow },
        { label: "PASSES", h: m.stats.home_pass, a: m.stats.away_pass },
        { label: "ONE-TIMERS", h: m.stats.home_1t, a: m.stats.away_1t },
    ]
    var $ry = 70.0
    for sr in stat_rows {
        $d = List.append($d, Canvas.text(U32.to_str(sr.h), 96.0, $ry, Color.rgb(96, 232, 255), Right, 1))
        $d = List.append($d, Canvas.text(sr.label, rink_cx, $ry, Color.rgb(186, 198, 222), Center, 1))
        $d = List.append($d, Canvas.text(U32.to_str(sr.a), 288.0, $ry, Color.rgb(255, 118, 132), Left, 1))
        $ry = $ry + 12.0
    }

    $d = List.append($d, Canvas.rect(52.0, 134.0, 280.0, 1.0, Color.rgb(52, 62, 86)))

    # Menu Actions (left) + Physical RG35XX Pro 4-Button Diamond Legend (right)
    opts = ["RESUME GAME", "INSTANT REPLAY", "RESTART MATCH", "TEAM SELECT"]
    var $oi = 0.U32
    for opt in opts {
        oy = 142.0 + $oi.to_f32() * 16.0
        sel = m.pause_cursor == $oi
        if sel {
            $d = List.append($d, Canvas.rect(52.0, oy - 2.0, 144.0, 13.0, Color.rgb(34, 62, 118)))
            $d = List.append($d, Canvas.text("* ${opt} *", 124.0, oy + 1.0, Color.rgb(255, 224, 72), Center, 1))
        } else {
            $d = List.append($d, Canvas.text(opt, 124.0, oy + 1.0, Color.rgb(206, 214, 232), Center, 1))
        }
        $oi = $oi + 1
    }

    # Physical RG35XX Pro Face-Button Diamond (X=Up/Blue, A=Right/Red, B=Down/Yellow, Y=Left/Green)
    dcx = 266.0
    dcy = 172.0
    $d = List.append($d, Canvas.text("GOALIE", dcx, dcy - 27.0, Color.btn_x, Center, 1))
    $d = Canvas.btn_cap($d, dcx - 5.5, dcy - 18.0, BtnX)
    $d = List.append($d, Canvas.text("BURST", dcx - 21.0, dcy - 3.0, Color.btn_y, Right, 1))
    $d = Canvas.btn_cap($d, dcx - 19.0, dcy - 4.5, BtnY)
    $d = Canvas.btn_cap($d, dcx + 8.0, dcy - 4.5, BtnA)
    $d = List.append($d, Canvas.text("SHOT", dcx + 21.0, dcy - 3.0, Color.btn_a, Left, 1))
    $d = Canvas.btn_cap($d, dcx - 5.5, dcy + 9.0, BtnB)
    $d = List.append($d, Canvas.text("PASS/SW", dcx, dcy + 20.0, Color.btn_b, Center, 1))
    $d = List.append($d, Canvas.text("L/R: LINES", 124.0, 209.0, Color.rgb(126, 146, 178), Center, 1))
    $d
}

render_period_end : List(Canvas.Draw), Model -> List(Canvas.Draw)
render_period_end = |acc, m| {
    var $d = acc
    home_sp = team_spec(m.home_team)
    away_sp = team_spec(m.away_team)
    $d = List.append($d, Canvas.alpha(0.72))
    $d = List.append($d, Canvas.rect(0.0, 0.0, screen_w, screen_h, Color.rgb(10, 14, 24)))
    $d = List.append($d, Canvas.alpha(1.0))

    $d = draw_bevel_box($d, 64.0, 56.0, 256.0, 128.0, Color.rgb(16, 20, 34), Color.rgb(255, 214, 72))
    title = if m.period >= 3 and m.home_score == m.away_score { "OVERTIME NEXT!" } else { "END OF ${period_label(m.period)} PERIOD" }
    $d = List.append($d, Canvas.text(title, rink_cx, 68.0, Color.rgb(255, 224, 72), Center, 1))
    $d = List.append($d, Canvas.text("${home_sp.code} ${U32.to_str(m.home_score)}  -  ${U32.to_str(m.away_score)} ${away_sp.code}", rink_cx, 92.0, Color.rgb(248, 250, 255), Center, 2))
    $d = List.append($d, Canvas.text("SOG: ${U32.to_str(m.stats.home_sog)} - ${U32.to_str(m.stats.away_sog)}   HITS: ${U32.to_str(m.stats.home_hits)} - ${U32.to_str(m.stats.away_hits)}", rink_cx, 124.0, Color.rgb(176, 196, 224), Center, 1))
    $d = List.append($d, Canvas.text("ALL LINES RESTED TO 100%", rink_cx, 142.0, Color.rgb(72, 238, 148), Center, 1))
    $d = Canvas.btn_prompt($d, 134.0, 162.0, BtnA, "DROP PUCK", Color.rgb(255, 246, 188))
    $d
}

render_game_over : List(Canvas.Draw), Model -> List(Canvas.Draw)
render_game_over = |acc, m| {
    var $d = acc
    home_sp = team_spec(m.home_team)
    away_sp = team_spec(m.away_team)
    won = m.home_score > m.away_score

    $d = List.append($d, Canvas.alpha(0.78))
    $d = List.append($d, Canvas.rect(0.0, 0.0, screen_w, screen_h, Color.rgb(10, 14, 24)))
    $d = List.append($d, Canvas.alpha(1.0))

    accent = if won { Color.rgb(72, 238, 148) } else { Color.rgb(255, 88, 102) }
    $d = draw_bevel_box($d, 54.0, 38.0, 276.0, 164.0, Color.rgb(16, 20, 34), accent)
    $d = List.append($d, Canvas.text(if won { "FINAL - VICTORY!!" } else { "FINAL SCORE" }, rink_cx, 50.0, accent, Center, 2))
    $d = List.append($d, Canvas.text("${home_sp.code} ${U32.to_str(m.home_score)}  -  ${U32.to_str(m.away_score)} ${away_sp.code}", rink_cx, 82.0, Color.rgb(248, 250, 255), Center, 2))
    $d = List.append($d, Canvas.text("SOG ${U32.to_str(m.stats.home_sog)}-${U32.to_str(m.stats.away_sog)}   HITS ${U32.to_str(m.stats.home_hits)}-${U32.to_str(m.stats.away_hits)}   1T ${U32.to_str(m.stats.home_1t)}", rink_cx, 114.0, Color.rgb(186, 204, 232), Center, 1))
    $d = List.append($d, Canvas.text("CAREER: ${U32.to_str(m.career_wins)}W - ${U32.to_str(m.career_losses)}L  (${U32.to_str(m.career_goals)} GOALS)", rink_cx, 134.0, Color.rgb(255, 224, 72), Center, 1))
    $d = Canvas.btn_prompt($d, 102.0, 172.0, BtnA, "REMATCH", Color.rgb(240, 246, 255))
    $d = Canvas.btn_prompt($d, 198.0, 172.0, BtnB, "TEAM SELECT", Color.rgb(240, 246, 255))
    $d
}

draw_rating_bars : List(Canvas.Draw), F32, F32, Str, U32, U32 -> List(Canvas.Draw)
draw_rating_bars = |acc, x, y, lbl, val, col| {
    var $d = acc
    $d = List.append($d, Canvas.text(lbl, x, y, Color.rgb(162, 178, 206), Left, 1))
    var $i = 0.U32
    while $i < 5 {
        c = if $i < val { col } else { Color.rgb(34, 42, 58) }
        $d = List.append($d, Canvas.rect(x + 24.0 + $i.to_f32() * 9.0, y + 1.0, 7.0, 5.0, c))
        $i = $i + 1
    }
    $d
}

render_menu : Model -> List(Canvas.Draw)
render_menu = |m| {
    home_sp = team_spec(m.home_team)
    away_sp = team_spec(m.away_team)
    diff_lbl = if m.difficulty == 0 { "ROOKIE" } else if m.difficulty == 1 { "PRO" } else { "ALL-STAR" }

    var $d = []

    # Clean dark retro broadcast backdrop with subtle pale-blue ice accent band
    $d = List.append($d, Canvas.rect(0.0, 0.0, screen_w, screen_h, Color.rgb(12, 16, 28)))
    $d = List.append($d, Canvas.rect(0.0, 0.0, screen_w, 42.0, Color.rgb(18, 26, 46)))
    $d = List.append($d, Canvas.rect(0.0, 42.0, screen_w, 2.0, Color.rgb(206, 36, 52)))
    $d = List.append($d, Canvas.rect(0.0, 44.0, screen_w, 2.0, Color.rgb(34, 86, 206)))

    # Title Banner: PUCK IT with bright star markers
    $d = draw_ice_star($d, 96.0, 20.0, Color.rgb(54, 232, 255), Color.rgb(20, 118, 168), True)
    $d = draw_ice_star($d, 288.0, 20.0, Color.rgb(255, 214, 66), Color.rgb(176, 120, 16), True)
    $d = List.append($d, Canvas.text("PUCK IT", rink_cx, 9.0, Color.rgb(248, 252, 255), Center, 2))
    $d = List.append($d, Canvas.text("2026-27 NHL 3-ON-3 HOCKEY", rink_cx, 28.0, Color.rgb(138, 214, 252), Center, 1))

    # Home Team Card (Left)
    h_border = if m.menu_row == 0 { Color.rgb(56, 236, 255) } else { home_sp.primary }
    $d = draw_bevel_box($d, 14.0, 52.0, 170.0, 88.0, Color.rgb(18, 24, 40), h_border)
    h_tag = if m.menu_row == 0 { "< HOME ${U32.to_str(m.home_team + 1)}/32 >" } else { "HOME ${U32.to_str(m.home_team + 1)}/32" }
    $d = List.append($d, Canvas.text(h_tag, 99.0, 58.0, if m.menu_row == 0 { Color.rgb(56, 236, 255) } else { Color.rgb(166, 184, 212) }, Center, 1))
    # Mini ice patch + skater sprite preview
    $d = List.append($d, Canvas.rect(24.0, 72.0, 42.0, 44.0, Color.rgb(206, 232, 248)))
    $d = draw_ice_star($d, 45.0, 102.0, Color.rgb(34, 238, 255), Color.rgb(16, 120, 168), True)
    $d = List.append($d, Canvas.sprite(sprite_id(m.home_team, False, "sa"), 45.0, 92.0, Center, False, False, 1.5))
    $d = List.append($d, Canvas.text(home_sp.code, 76.0, 70.0, Color.rgb(255, 224, 72), Left, 2))
    $d = List.append($d, Canvas.text(home_sp.name, 76.0, 86.0, Color.rgb(188, 212, 244), Left, 1))
    $d = draw_rating_bars($d, 76.0, 96.0, "SPD", home_sp.spd_stat, Color.rgb(66, 232, 255))
    $d = draw_rating_bars($d, 76.0, 105.0, "SHT", home_sp.sht_stat, Color.rgb(255, 198, 62))
    $d = draw_rating_bars($d, 76.0, 114.0, "CHK", home_sp.chk_stat, Color.rgb(255, 96, 116))
    $d = draw_rating_bars($d, 76.0, 123.0, "G  ", home_sp.gk_stat, Color.rgb(82, 236, 148))

    # Away Team Card (Right)
    a_border = if m.menu_row == 1 { Color.rgb(255, 96, 118) } else { away_sp.primary }
    $d = draw_bevel_box($d, 200.0, 52.0, 170.0, 88.0, Color.rgb(18, 24, 40), a_border)
    a_tag = if m.menu_row == 1 { "< AWAY ${U32.to_str(m.away_team + 1)}/32 >" } else { "AWAY ${U32.to_str(m.away_team + 1)}/32" }
    $d = List.append($d, Canvas.text(a_tag, 285.0, 58.0, if m.menu_row == 1 { Color.rgb(255, 116, 134) } else { Color.rgb(166, 184, 212) }, Center, 1))
    $d = List.append($d, Canvas.rect(210.0, 72.0, 42.0, 44.0, Color.rgb(206, 232, 248)))
    $d = draw_ice_star($d, 231.0, 102.0, Color.rgb(232, 62, 82), Color.rgb(156, 24, 40), False)
    $d = List.append($d, Canvas.sprite(sprite_id(m.away_team, True, "sa"), 231.0, 92.0, Center, True, False, 1.5))
    $d = List.append($d, Canvas.text(away_sp.code, 262.0, 70.0, Color.rgb(255, 224, 72), Left, 2))
    $d = List.append($d, Canvas.text(away_sp.name, 262.0, 86.0, Color.rgb(188, 212, 244), Left, 1))
    $d = draw_rating_bars($d, 262.0, 96.0, "SPD", away_sp.spd_stat, Color.rgb(66, 232, 255))
    $d = draw_rating_bars($d, 262.0, 105.0, "SHT", away_sp.sht_stat, Color.rgb(255, 198, 62))
    $d = draw_rating_bars($d, 262.0, 114.0, "CHK", away_sp.chk_stat, Color.rgb(255, 96, 116))
    $d = draw_rating_bars($d, 262.0, 123.0, "G  ", away_sp.gk_stat, Color.rgb(82, 236, 148))

    # Match Options Panel (Period Length, Difficulty, Drop Puck!)
    $d = draw_bevel_box($d, 14.0, 146.0, 356.0, 72.0, Color.rgb(16, 22, 36), Color.rgb(62, 84, 124))

    # Row 2: Period Length
    r2_sel = m.menu_row == 2
    if r2_sel { $d = List.append($d, Canvas.rect(24.0, 152.0, 336.0, 13.0, Color.rgb(30, 54, 102))) }
    $d = List.append($d, Canvas.text("PERIOD LENGTH", 34.0, 155.0, if r2_sel { Color.rgb(255, 224, 72) } else { Color.rgb(186, 198, 220) }, Left, 1))
    $d = List.append($d, Canvas.text("< ${U32.to_str(m.period_mins)}:00 >", 346.0, 155.0, Color.rgb(248, 250, 255), Right, 1))

    # Row 3: Difficulty
    r3_sel = m.menu_row == 3
    if r3_sel { $d = List.append($d, Canvas.rect(24.0, 168.0, 336.0, 13.0, Color.rgb(30, 54, 102))) }
    $d = List.append($d, Canvas.text("CPU DIFFICULTY", 34.0, 171.0, if r3_sel { Color.rgb(255, 224, 72) } else { Color.rgb(186, 198, 220) }, Left, 1))
    $d = List.append($d, Canvas.text("< ${diff_lbl} >", 346.0, 171.0, Color.rgb(248, 250, 255), Right, 1))

    # Row 4: DROP PUCK! Button
    r4_sel = m.menu_row == 4
    btn_bg = if r4_sel { Color.rgb(26, 128, 86) } else { Color.rgb(28, 36, 56) }
    $d = List.append($d, Canvas.rect(96.0, 187.0, 192.0, 22.0, btn_bg))
    $d = List.append($d, Canvas.rect(96.0, 187.0, 192.0, 2.0, if r4_sel { Color.rgb(92, 255, 168) } else { Color.rgb(66, 80, 108) }))
    $d = List.append($d, Canvas.text(if r4_sel { "* DROP PUCK! *" } else { "DROP PUCK!" }, rink_cx, 194.0, Color.rgb(255, 250, 224), Center, 1))

    # Footer Controls Bar using canonical physical RG35XX Pro button caps (X=Blue, Y=Green, B=Yellow, A=Red)
    $d = List.append($d, Canvas.rect(0.0, 221.0, screen_w, 19.0, Color.rgb(16, 22, 36)))
    $d = List.append($d, Canvas.rect(0.0, 221.0, screen_w, 1.0, Color.rgb(44, 58, 86)))
    $d = Canvas.btn_prompt($d, 8.0, 226.0, BtnA, "SHOT/HIT", Color.rgb(220, 228, 242))
    $d = Canvas.btn_prompt($d, 78.0, 226.0, BtnB, "PASS/SW", Color.rgb(220, 228, 242))
    $d = Canvas.btn_prompt($d, 144.0, 226.0, BtnY, "BURST", Color.rgb(220, 228, 242))
    $d = Canvas.btn_prompt($d, 198.0, 226.0, BtnX, "GOALIE", Color.rgb(220, 228, 242))
    $d = List.append($d, Canvas.text("L/R:LINES", 376.0, 227.0, Color.rgb(138, 162, 196), Right, 1))

    $d
}
