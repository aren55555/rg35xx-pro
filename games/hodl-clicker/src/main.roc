app [game] { gb: platform "../../../platforms/gaymboiii-roc/main.roc" }

import gb.Audio
import gb.Canvas
import gb.Color
import gb.Input
import gb.Save
import gb.Sprite

# GAYMBOIII HODL Clicker (Roc wasm-canvas-v1)
# Absurdist Bitcoin-meme Cookie Clicker:
#   - A / Y         : Mine Bitcoin (mashable anytime!) / Start on title screen
#   - UP / DOWN     : Scroll active right-hand tab (Miners, Upgrades, Fork/Trophies)
#   - B             : Buy highlighted Miner or Upgrade / Confirm Hard Fork
#   - L / R / L-R   : Switch right-hand tabs (MINERS / UPGR / FORK)
#   - X             : Catch Golden Meme Drop (or post a Hype Tweet!)
#   - SELECT        : Cycle buy quantity (x1 / x10 / MAX)
#   - START         : Toggle chiptune music

pi : F32
pi = 3.14159265

# Physical RG35XX Pro face-button ink colors
col_btn_x : U32
col_btn_x = Color.rgb(96, 162, 255)

col_btn_y : U32
col_btn_y = Color.rgb(84, 234, 116)

col_btn_a : U32
col_btn_a = Color.rgb(255, 86, 86)

col_btn_b : U32
col_btn_b = Color.rgb(255, 224, 68)

col_gold : U32
col_gold = Color.rgb(247, 147, 26)

col_gold_bright : U32
col_gold_bright = Color.rgb(255, 209, 71)

col_green : U32
col_green = Color.rgb(34, 229, 132)

col_red : U32
col_red = Color.rgb(255, 59, 92)

col_cyan : U32
col_cyan = Color.rgb(59, 232, 255)

col_purple : U32
col_purple = Color.rgb(184, 107, 255)

col_cream : U32
col_cream = Color.rgb(255, 253, 245)

col_cap_rim : U32
col_cap_rim = Color.rgb(94, 98, 112)

col_cap_fill : U32
col_cap_fill = Color.rgb(18, 19, 24)

col_dark_ink : U32
col_dark_ink = Color.rgb(18, 12, 28)

col_buy_ink : U32
col_buy_ink = Color.rgb(10, 28, 18)

# Types

Phase : [Title, Playing]

RightTab : [TabMiners, TabUpgrades, TabFork]

BuyMode : [Buy1, Buy10, BuyMax]

BuffKind : [BuffBullRun, BuffPumpClick, BuffHalvingFrenzy, BuffBoughtDip]

ActiveBuff : {
    kind : BuffKind,
    label : Str,
    remaining : F32,
    duration : F32,
}

OptBuff : [SomeBuff(ActiveBuff), NoBuff]

GoldenMeme : {
    x : F32,
    y : F32,
    remaining : F32,
    duration : F32,
    label : Str,
    variant : I32,
}

OptMeme : [SomeMeme(GoldenMeme), NoMeme]

FloatText : {
    text : Str,
    x : F32,
    y : F32,
    vy : F32,
    color : U32,
    life : F32,
    max_life : F32,
}

Spark : {
    x : F32,
    y : F32,
    vx : F32,
    vy : F32,
    color : U32,
    life : F32,
}

Toast : {
    title : Str,
    subtitle : Str,
    color : U32,
    remaining : F32,
}

OptToast : [SomeToast(Toast), NoToast]

GeneratorDef : {
    id : I32,
    name : Str,
    short_name : Str,
    sprite : Str,
    base_cost : F64,
    base_cps : F64,
    blurb : Str,
}

UpgradeEffect : [
    ClickMult(F64),
    ClickMultAndCpsPct(F64, F64),
    GenMult(I32, F64),
    GlobalCpsMult(F64),
    MemeBoost,
]

UpgradeUnlock : [
    UnlockAlways,
    UnlockTotalClicks(I32),
    UnlockLifetimeBtc(F64),
    UnlockGenOwned(I32, I32),
    UnlockMemesCaught(I32),
]

UpgradeDef : {
    id : I32,
    name : Str,
    desc : Str,
    blurb : Str,
    cost : F64,
    sprite : Str,
    effect : UpgradeEffect,
    unlock : UpgradeUnlock,
}

TrophyDef : {
    id : I32,
    name : Str,
    subtitle : Str,
}

Palette : {
    bg : U32,
    header_bg : U32,
    header_border : U32,
    ticker_bg : U32,
    panel_bg : U32,
    panel_alt : U32,
    panel_border : U32,
    row_bg : U32,
    row_sel_bg : U32,
    row_sel_border : U32,
    accent : U32,
    accent_bright : U32,
    gold : U32,
    gold_bright : U32,
    green : U32,
    red : U32,
    text_primary : U32,
    text_muted : U32,
    footer_bg : U32,
}

Model : {
    phase : Phase,
    theme : Color.Theme,
    rng : U64,
    time : F32,
    btc : F64,
    run_btc : F64,
    lifetime_btc : F64,
    total_clicks : I32,
    memes_caught : I32,
    owned : List(I32),
    bought_upgrades : U32,
    unlocked_trophies : U32,
    fork_count : I32,
    fork_chips : I32,
    fork_confirm_timer : F32,
    tab : RightTab,
    miner_cursor : I32,
    upgrade_cursor : I32,
    trophy_cursor : I32,
    buy_mode : BuyMode,
    coin_squish : F32,
    coin_flash : F32,
    fomo_heat : F32,
    buff : OptBuff,
    fake_rug_timer : F32,
    golden_meme : OptMeme,
    next_meme_timer : F32,
    floaters : List(FloatText),
    sparks : List(Spark),
    toast : OptToast,
    ticker_idx : I32,
    ticker_scroll : F32,
    candles : List(F32),
    candle_timer : F32,
    music_on : Bool,
    pad : Input.Pad,
    prev_pad : Input.Pad,
    repeat_dir : I32,
    repeat_timer : F32,
}

empty_pad : Input.Pad
empty_pad = Input.decode_pad(0, 0, 0, 0, 0)

# Audio Bank (2 chiptune tracks + 9 custom SFX)

audio_bank : Audio.Bank
audio_bank = Audio.full_bank({
    songs: [
        Audio.song(
            "hodl_beat",
            136,
            [
                48, 0, 55, 0, 48, 0, 55, 0,
                45, 0, 52, 0, 45, 0, 52, 0,
                41, 0, 48, 0, 41, 0, 48, 0,
                43, 0, 50, 0, 43, 47, 50, 0,
            ],
            [
                72, 0, 76, 79, 0, 76, 79, 84,
                81, 0, 79, 76, 0, 72, 76, 0,
                77, 0, 81, 84, 0, 81, 79, 77,
                79, 0, 74, 71, 74, 0, 79, 0,
            ],
            2,
        ),
        Audio.song(
            "bull_run",
            168,
            [
                48, 48, 60, 48, 55, 48, 60, 55,
                53, 53, 65, 53, 60, 53, 65, 60,
                55, 55, 67, 55, 62, 55, 67, 62,
                48, 52, 55, 60, 64, 67, 72, 0,
            ],
            [
                84, 0, 88, 91, 96, 0, 91, 88,
                89, 0, 93, 96, 0, 93, 91, 89,
                91, 0, 95, 98, 103, 0, 98, 95,
                96, 91, 96, 100, 103, 0, 96, 0,
            ],
            1,
        ),
    ],
    samples: [],
    sfx: [
        Audio.sfx("btc_click", [
            Audio.tone({ wave: "square", freq0: 680.0, freq1: 1180.0, dur: 0.055, vol: 0.14, delay: 0.0 }),
        ]),
        Audio.sfx("btc_crit", [
            Audio.arp({ wave: "square", notes: [84, 88, 91, 96], gap: 0.032, dur: 0.06, vol: 0.16, delay: 0.0 }),
        ]),
        Audio.sfx("btc_buy", [
            Audio.arp({ wave: "square", notes: [72, 79, 84], gap: 0.045, dur: 0.08, vol: 0.16, delay: 0.0 }),
        ]),
        Audio.sfx("btc_upgrade", [
            Audio.arp({ wave: "square", notes: [72, 76, 79, 84, 88], gap: 0.05, dur: 0.1, vol: 0.18, delay: 0.0 }),
        ]),
        Audio.sfx("meme_spawn", [
            Audio.arp({ wave: "triangle", notes: [79, 84, 91, 96], gap: 0.055, dur: 0.09, vol: 0.22, delay: 0.0 }),
        ]),
        Audio.sfx("meme_catch", [
            Audio.arp({ wave: "square", notes: [72, 76, 79, 83, 84, 91], gap: 0.045, dur: 0.11, vol: 0.2, delay: 0.0 }),
        ]),
        Audio.sfx("rug_jk", [
            Audio.tone({ wave: "sawtooth", freq0: 520.0, freq1: 130.0, dur: 0.22, vol: 0.18, delay: 0.0 }),
            Audio.tone({ wave: "square", freq0: 330.0, freq1: 1320.0, dur: 0.18, vol: 0.18, delay: 0.24 }),
        ]),
        Audio.sfx("fork_boom", [
            Audio.tone({ wave: "noise", freq0: 1800.0, freq1: 240.0, dur: 0.28, vol: 0.24, delay: 0.0 }),
            Audio.arp({ wave: "square", notes: [60, 67, 72, 79, 84, 91, 96], gap: 0.055, dur: 0.14, vol: 0.2, delay: 0.08 }),
        ]),
        Audio.sfx("trophy", [
            Audio.arp({ wave: "triangle", notes: [76, 79, 84, 88], gap: 0.06, dur: 0.12, vol: 0.22, delay: 0.0 }),
        ]),
    ],
})

# Pixel Sprite Sheet (16 sprites)

sprite_sheet : Sprite.Sheet
sprite_sheet = Sprite.sheet(
    [
        Sprite.swatch("k", "#120c1c"),
        Sprite.swatch("w", "#fffdf5"),
        Sprite.swatch("g", "#f7931a"),
        Sprite.swatch("y", "#ffd147"),
        Sprite.swatch("o", "#c7680b"),
        Sprite.swatch("d", "#7a3904"),
        Sprite.swatch("e", "#22e584"),
        Sprite.swatch("r", "#ff3b5c"),
        Sprite.swatch("c", "#3be8ff"),
        Sprite.swatch("p", "#b86bff"),
        Sprite.swatch("s", "#9aa4b8"),
        Sprite.swatch("m", "#58637a"),
        Sprite.swatch("b", "#3a78ff"),
        Sprite.swatch("t", "#e0a96d"),
        Sprite.swatch("v", "#4c2266"),
    ],
    [
        Sprite.define("btc_coin", [
            "........kkkkkkkk........", "......kkddddddddkk......", "....kkddyyyyyyyyddkk....", "...kdyyywwwwyyyyggddk...",
            "..kdyywwggggggggggoodk..", "..kdywgggggwwggwwggodk..", ".kdywggggggwwggwwgggodk.", ".kdyggwwwwwwwwwwwwggodk.",
            "kdyggggwwwwwwwwwwwwggodk", "kdygggggwwwgggggwwwggodk", "kdygggggwwwgggggwwwggodk", "kdygggggwwwwwwwwwwggoodk",
            "kdygggggwwwwwwwwwwwgoodk", "kdygggggwwwgggggwwwgoodk", "kdygggggwwwgggggwwwgoodk", "kdyggggwwwwwwwwwwwwgoodk",
            ".kdyggwwwwwwwwwwwwgoodk.", ".kdygggggggwwggwwggoodk.", "..kdyggggggwwggwwgoodk..", "..kdoggggggggggggooodk..",
            "...kdgooggggggggooodk...", "....kkddooooooooddkk....", "......kkddddddddkk......", "........kkkkkkkk........",
        ]),
        Sprite.define("btc_mini", [
            "..kkkk..", ".kyyygk.", "kywwggok", "kgwwwgok", "kgwwggok", "kgwwwgok", ".kgoook.", "..kkkk..",
        ]),
        Sprite.define("gen_cursor", [
            ".kk.......", ".kwk......", ".kwwk.....", ".kwwwk....", ".kwwwwk...",
            ".kwwwwwk..", ".kwwwkkkk.", ".kwkwwk...", ".kk.kwwk..", ".....kk...",
        ]),
        Sprite.define("gen_laptop", [
            "..r..y..r.", ".ryr.ryr..", ".kkkkkkkk.", ".kbbbbbbk.", ".kbccccbk.",
            ".kbeeeebk.", ".kkkkkkkk.", "kssssssssk", "kmmmmmmmmk", "kkkkkkkkkk",
        ]),
        Sprite.define("gen_pizza", [
            ".kkkkkkkk.", "kttttttttk", ".kgyyyygk.", ".kgrryggk.", "..kgyyyk..",
            "..kgyrgk..", "...kgyk...", "...krgk...", "....kk....", "..........",
        ]),
        Sprite.define("gen_gpu", [
            "kkkkkkkkkk", "kmmmmmmmmk", "kmckkmckmk", "kmckkmckmk", "kmeemmeemk",
            "kmckkmckmk", "kmckkmckmk", "kmmmmmmmmk", "kkggkggkkk", "..kk.kk...",
        ]),
        Sprite.define("gen_mic", [
            "...kkkk...", "..kssssk..", "..ksppsk..", "..kssssk..", "..ksppsk..",
            "..kmmmmk..", ".k.kkkk.k.", "..kkmmkk..", "....mm....", "..kkkkkk..",
        ]),
        Sprite.define("gen_boat", [
            "....kwk...", "....kwwk..", "....kwwwk.", "....k...k.", ".kttkkkkk.",
            "kttttttttk", ".kootttok.", "bbkbbbbkbb", "bccbbbccbb", "bbbbbbbbbb",
        ]),
        Sprite.define("gen_volcano", [
            "...ryyr...", "..rgyygr..", "...krrk...", "..kvrrvk..", "..kvggvk..",
            ".kvvrrvvk.", ".kvvvvvvk.", "kvvvvvvvvk", "kvvvksvvvk", "kkkkkkkkkk",
        ]),
        Sprite.define("gen_laser", [
            "..kkkkkk..", ".kppppppk.", "kppppppppk", "rrrrrprrrr", "ryyyrpryyw",
            "rrrrrprrrr", "kppppppppk", ".kpwwwwpk.", "..kppppk..", "...kkkk...",
        ]),
        Sprite.define("gen_lambo", [
            "..........", "..........", "...kkkkk..", "..kccccck.", ".keeeeeeek",
            "ryeeeeeeek", "keeeeeeeee", ".kskkkskk.", "..k...k...", "..........",
        ]),
        Sprite.define("gen_ghost", [
            "..kkkkkk..", ".kppppppk.", "kpkkkkkkpk", "kpkckkckpk", "kpkkkkkkpk",
            "kppggggppk", "kppgwwgppk", "kppppppppk", "kp.kppk.pk", "k...kk...k",
        ]),
        Sprite.define("golden_meme", [
            "......ww......", "....kkwwkk....", "..kkyyyyyykk..", ".kyywwwwwwyyk.",
            ".kywggggggwyk.", "kywggkggkggwyk", "kywggggggggwyk", "kywggrrrrggwyk",
            "kywggyyyyggwyk", ".kywggggggwyk.", ".kyyggggggyyk.", "..kkooooookk..",
            "....kkkkkk....", "......ww......",
        ]),
        Sprite.define("rocket", [
            "....kk....", "...krrk...", "..kwwwwk..", "..kwccwk..", "..kwwwwk..",
            ".krwwwwrk.", "krkwwwwkrk", "kk.kmmk.kk", "...ryyr...", "....rr....",
        ]),
        Sprite.define("trophy_gold", [
            ".kkkkkkkk.", "kgyyyyyygk", "kgkwwwwkgk", ".kgyyyygk.", "..kgyygk..",
            "...kggk...", "...kggk...", "..kggggk..", ".kddddddk.", ".kkkkkkkk.",
        ]),
        Sprite.define("trophy_lock", [
            ".kkkkkkkk.", "kmmmmmmmmk", "kmksssskmk", ".kmmmmmmk.", "..kmmmmk..",
            "...kmmk...", "...kmmk...", "..kmmmmk..", ".kmmmmmmk.", ".kkkkkkkk.",
        ]),
    ],
)

game = {
    sprites: sprite_sheet,
    audio: audio_bank,
    init: init,
    update: update,
    render: render,
    live_audio: |_| Audio.none,
    save: save_state,
}

save_state : Model -> Str
save_state = |m|
    if m.total_clicks == 0 and m.lifetime_btc <= 0.0 and m.fork_count == 0 {
        Save.none
    } else {
        Save.encode([
            Save.f64("btc", m.btc),
            Save.f64("run_btc", m.run_btc),
            Save.f64("lifetime_btc", m.lifetime_btc),
            Save.i32("total_clicks", m.total_clicks),
            Save.i32("memes_caught", m.memes_caught),
            Save.i32_list("owned", m.owned),
            Save.u32("bought_upgrades", m.bought_upgrades),
            Save.u32("unlocked_trophies", m.unlocked_trophies),
            Save.i32("fork_count", m.fork_count),
            Save.i32("fork_chips", m.fork_chips),
            Save.bool("music_on", m.music_on),
        ])
    }

# Content Catalog (10 Generators, 18 Upgrades, 12 Trophies, News Headlines, Chains)

generators : List(GeneratorDef)
generators = [
    { id: 0, name: "PAPER HANDS", short_name: "PAPER", sprite: "gen_cursor", base_cost: 15.0, base_cps: 0.2, blurb: "TAPS A FOR YOU. PANICS AT -1%." },
    { id: 1, name: "MOM'S LAPTOP", short_name: "LAPTOP", sprite: "gen_laptop", base_cost: 100.0, base_cps: 1.5, blurb: "FAN SOUNDS LIKE A BOEING 747." },
    { id: 2, name: "PIZZA GUY", short_name: "PIZZA", sprite: "gen_pizza", base_cost: 1100.0, base_cps: 10.0, blurb: "TRADED 2 PIES FOR 10K BTC." },
    { id: 3, name: "GPU SAUNA", short_name: "GPUS", sprite: "gen_gpu", base_cost: 12000.0, base_cps: 55.0, blurb: "47 RTX CARDS IN A STUDIO APT." },
    { id: 4, name: "SHILL PODCAST", short_name: "PODCAST", sprite: "gen_mic", base_cost: 130000.0, base_cps: 280.0, blurb: "BRO TRUST ME ZOOM OUT." },
    { id: 5, name: "BOAT ACCIDENT", short_name: "BOAT", sprite: "gen_boat", base_cost: 1400000.0, base_cps: 1500.0, blurb: "OOPS DROPPED MY LEDGER." },
    { id: 6, name: "VOLCANO RIG", short_name: "VOLCANO", sprite: "gen_volcano", base_cost: 20000000.0, base_cps: 8200.0, blurb: "POWERED BY LAVA AND COPIUM." },
    { id: 7, name: "LASER EYES", short_name: "LASERS", sprite: "gen_laser", base_cost: 330000000.0, base_cps: 46000.0, blurb: "VIOLATES FAA AIRSPACE." },
    { id: 8, name: "MOON LAMBO", short_name: "LAMBO", sprite: "gen_lambo", base_cost: 5100000000.0, base_cps: 275000.0, blurb: "ZERO-G DRIFTING TO MARS." },
    { id: 9, name: "SATOSHI GHOST", short_name: "SATOSHI", sprite: "gen_ghost", base_cost: 75000000000.0, base_cps: 1700000.0, blurb: "MINES FROM THE 5TH DIMENSION." },
]

upgrades : List(UpgradeDef)
upgrades = [
    { id: 0, name: "DIAMOND HANDS", desc: "2X CLICK POWER", blurb: "NEVER SELLING EVEN AT ZERO.", cost: 50.0, sprite: "btc_mini", effect: ClickMult(2.0), unlock: UnlockTotalClicks(10) },
    { id: 1, name: "STRONGER WRISTS", desc: "PAPER HANDS 2X", blurb: "STOPPED CHECKING 1M CHARTS.", cost: 100.0, sprite: "gen_cursor", effect: GenMult(0, 2.0), unlock: UnlockGenOwned(0, 1) },
    { id: 2, name: "ORANGE PILL", desc: "2X CLICK POWER", blurb: "RUINED THANKSGIVING DINNER.", cost: 400.0, sprite: "btc_mini", effect: ClickMult(2.0), unlock: UnlockTotalClicks(35) },
    { id: 3, name: "FROZEN PEAS PAD", desc: "MOM'S LAPTOP 2X", blurb: "DIY LIQUID COOLING TECH.", cost: 1000.0, sprite: "gen_laptop", effect: GenMult(1, 2.0), unlock: UnlockGenOwned(1, 1) },
    { id: 4, name: "MECHANICAL KB", desc: "2X CLICK +1% CPS", blurb: "CLACK SO LOUD IT WAKES MOM.", cost: 3500.0, sprite: "btc_mini", effect: ClickMultAndCpsPct(2.0, 0.01), unlock: UnlockLifetimeBtc(1200.0) },
    { id: 5, name: "GARLIC KNOTS", desc: "PIZZA GUY 2X", blurb: "EXTRA DIP FOR EXTRA HASH.", cost: 11000.0, sprite: "gen_pizza", effect: GenMult(2, 2.0), unlock: UnlockGenOwned(2, 1) },
    { id: 6, name: "WHALE ALERT BOT", desc: "FASTER MEME DROPS", blurb: "BEEP BOOP 99,999 BTC MOVED.", cost: 25000.0, sprite: "golden_meme", effect: MemeBoost, unlock: UnlockLifetimeBtc(5000.0) },
    { id: 7, name: "COPIUM TANK", desc: "3X CLICK +2% CPS", blurb: "MEDICAL GRADE HOPIUM.", cost: 45000.0, sprite: "btc_mini", effect: ClickMultAndCpsPct(3.0, 0.02), unlock: UnlockLifetimeBtc(15000.0) },
    { id: 8, name: "FREE DORM POWER", desc: "GPU SAUNA 2X", blurb: "THE RA THINKS IT'S A FRIDGE.", cost: 120000.0, sprite: "gen_gpu", effect: GenMult(3, 2.0), unlock: UnlockGenOwned(3, 1) },
    { id: 9, name: "BULL MARKET", desc: "+25% ALL BTC/S", blurb: "GREEN CANDLES ONLY, BRO.", cost: 350000.0, sprite: "rocket", effect: GlobalCpsMult(1.25), unlock: UnlockLifetimeBtc(100000.0) },
    { id: 10, name: "SEED PHRASE TAT", desc: "4X CLICK +3% CPS", blurb: "12 WORDS ON LOWER BACK.", cost: 500000.0, sprite: "btc_mini", effect: ClickMultAndCpsPct(4.0, 0.03), unlock: UnlockLifetimeBtc(200000.0) },
    { id: 11, name: "2X MIC GAIN", desc: "SHILL PODCAST 2X", blurb: "NOT FINANCIAL ADVICE (TM).", cost: 1300000.0, sprite: "gen_mic", effect: GenMult(4, 2.0), unlock: UnlockGenOwned(4, 1) },
    { id: 12, name: "SCUBA DIVER", desc: "BOAT ACCIDENT 2X", blurb: "FOUND 3 WET TREZORS.", cost: 14000000.0, sprite: "gen_boat", effect: GenMult(5, 2.0), unlock: UnlockGenOwned(5, 1) },
    { id: 13, name: "21M HARD CAP", desc: "5X CLICK +5% CPS", blurb: "MATH SAYS NUMBER GO UP.", cost: 25000000.0, sprite: "btc_mini", effect: ClickMultAndCpsPct(5.0, 0.05), unlock: UnlockLifetimeBtc(8000000.0) },
    { id: 14, name: "MAGMA OVERCLOCK", desc: "VOLCANO RIG 2X", blurb: "GEOTHERMAL MEME ENERGY.", cost: 200000000.0, sprite: "gen_volcano", effect: GenMult(6, 2.0), unlock: UnlockGenOwned(6, 1) },
    { id: 15, name: "RETINA BURN", desc: "LASER EYES 2X", blurb: "CAN WELD STEEL WITH GLARE.", cost: 3300000000.0, sprite: "gen_laser", effect: GenMult(7, 2.0), unlock: UnlockGenOwned(7, 1) },
    { id: 16, name: "NITROUS DOGE", desc: "MOON LAMBO 2X", blurb: "MUCH TORQUE. VERY SPOILER.", cost: 51000000000.0, sprite: "gen_lambo", effect: GenMult(8, 2.0), unlock: UnlockGenOwned(8, 1) },
    { id: 17, name: "GENESIS BLOCK", desc: "SATOSHI GHOST 3X", blurb: "CHANCELLOR ON 2ND BAILOUT.", cost: 750000000000.0, sprite: "gen_ghost", effect: GenMult(9, 3.0), unlock: UnlockGenOwned(9, 1) },
]

trophies : List(TrophyDef)
trophies = [
    { id: 0, name: "FIRST SATOSHI", subtitle: "CLICK BITCOIN ONCE" },
    { id: 1, name: "CARPAL TUNNEL", subtitle: "CLICK 100 TIMES" },
    { id: 2, name: "WHOLE COINER", subtitle: "OWN 10 GENERATORS" },
    { id: 3, name: "PIZZA DAY", subtitle: "EARN 10K LIFETIME BTC" },
    { id: 4, name: "DIAMOND MEME", subtitle: "CATCH A GOLDEN MEME" },
    { id: 5, name: "GPU SCALPER", subtitle: "OWN A GPU SAUNA" },
    { id: 6, name: "WHALE STATUS", subtitle: "REACH 1K BTC/SEC" },
    { id: 7, name: "MILLIONAIRE", subtitle: "EARN 1M LIFETIME BTC" },
    { id: 8, name: "VOLCANO LORD", subtitle: "OWN A VOLCANO RIG" },
    { id: 9, name: "HARD FORKED", subtitle: "EXECUTE A HARD FORK" },
    { id: 10, name: "BILLIONAIRE", subtitle: "EARN 1B LIFETIME BTC" },
    { id: 11, name: "21M LEGEND", subtitle: "EARN 100B LIFETIME BTC" },
]

early_news : List(Str)
early_news = [
    "NEWS: MAN BUYS 2 PIZZAS FOR 10,000 BTC. SAYS WORTH IT.",
    "NEWS: MOM YELLS TO TURN OFF THAT LOUD SPACE HEATER.",
    "NEWS: EXPERTS CONFIRM THIS IS GOOD FOR BITCOIN.",
    "NEWS: WHITEPAPER READ BY 3 PEOPLE, CITED BY 40 MILLION.",
    "NEWS: YOU FOUND A USB STICK IN A LANDFILL. 0.0001 BTC!",
    "NEWS: HAVE FUN STAYING POOR, SAYS GUY WITH $14 WALLET.",
    "NEWS: 1 BTC STILL EQUALS 1 BTC, SCIENTISTS BAFFLED.",
    "NEWS: LOCAL MAN EXPLAINS BLOCKCHAIN TO CONFUSED DOG.",
]

mid_news : List(Str)
mid_news = [
    "NEWS: VRAM SHORTAGE FORCES GAMERS TO GO OUTSIDE.",
    "NEWS: TWEET WITH ROCKET EMOJI MOVES GDP OF SMALL NATION.",
    "NEWS: HARDWARE WALLET LOST IN BOATING ACCIDENT #492.",
    "NEWS: BITCOIN CEO ANNOUNCES PRICE DELAYED UNTIL MONDAY.",
    "NEWS: LASER EYES NOW COVERED BY VISION INSURANCE.",
    "NEWS: EL SALVADOR VOLCANO ASKS FOR PTO AND DENTAL.",
    "NEWS: PODCAST HOST SAYS 'ZOOM OUT' FOR 4 STRAIGHT HOURS.",
    "NEWS: STUDY FINDS 99% OF CHARTS ARE JUST TRIANGLES.",
]

late_news : List(Str)
late_news = [
    "NEWS: DYSON SPHERE MINES THE 21,000,001ST BITCOIN.",
    "NEWS: ALIENS REFUSE CONTACT UNTIL GAS FEES DROP.",
    "NEWS: SATOSHI REVEALED TO BE 3 RACCOONS IN A HOODIE.",
    "NEWS: TIME TRAVELER FROM 2035 BEGS YOU TO STOP CLICKING.",
    "NEWS: HEAT DEATH DELAYED TO CONFIRM ONE MORE BLOCK.",
    "NEWS: ORANGE PILL EXCEEDS FDA DAILY RECOMMENDED DOSE.",
    "NEWS: LAMBO DEALERSHIP RUNS OUT OF NEON GREEN PAINT.",
    "NEWS: QUANTUM CAT IS BOTH RUGGED AND MOONING AT ONCE.",
]

news_for_cps : F64 -> List(Str)
news_for_cps = |cps|
    if cps < 25.0 {
        early_news
    } else if cps < 5000.0 {
        List.concat(mid_news, early_news)
    } else {
        List.concat(late_news, mid_news)
    }

chain_name_for_forks : I32 -> Str
chain_name_for_forks = |f|
    if f <= 0 {
        "GENESIS CHAIN"
    } else if f == 1 {
        "BTC CLASSIC"
    } else if f == 2 {
        "BTC CASH GOLD"
    } else if f == 3 {
        "BTC ULTRA PRO"
    } else if f == 4 {
        "BTC PEPE 9000"
    } else if f == 5 {
        "BTC QUANTUM MOON"
    } else if f == 6 {
        "BTC RACCOON V2"
    } else {
        "BTC INFINITY+"
    }

# Bitmask & Numeric Utilities

bit_val : I32, U32 -> U32
bit_val = |n, acc| if n <= 0 { acc } else { bit_val(n - 1, acc * 2) }

has_bit : U32, I32 -> Bool
has_bit = |mask, idx| (mask // bit_val(idx, 1)) % 2 == 1

set_bit : U32, I32 -> U32
set_bit = |mask, idx| if has_bit(mask, idx) { mask } else { mask + bit_val(idx, 1) }

count_bits : U32, I32 -> I32
count_bits = |mask, acc|
    if mask == 0 {
        acc
    } else {
        count_bits(mask // 2, acc + (if (mask % 2) == 1 { 1 } else { 0 }))
    }

clamp_f32 : F32, F32, F32 -> F32
clamp_f32 = |lo, hi, v| if v < lo { lo } else if v > hi { hi } else { v }

min_f32 : F32, F32 -> F32
min_f32 = |a, b| if a < b { a } else { b }

max_f32 : F32, F32 -> F32
max_f32 = |a, b| if a > b { a } else { b }

max_f64 : F64, F64 -> F64
max_f64 = |a, b| if a > b { a } else { b }

clamp_i32 : I32, I32, I32 -> I32
clamp_i32 = |lo, hi, v| if v < lo { lo } else if v > hi { hi } else { v }

floor_i64 : F64 -> I64
floor_i64 = |x|
    if x <= 0.0 {
        0
    } else {
        match x.to_i64_try() {
            Ok(n) => n
            Err(_) => 0
        }
    }

round_i64 : F64 -> I64
round_i64 = |x| floor_i64(x + 0.5)

ceil_i32 : F32 -> I32
ceil_i32 = |x|
    if x <= 0.0 {
        0
    } else {
        match x.to_i32_try() {
            Ok(t) => if t.to_f32() < x { t + 1 } else { t }
            Err(_) => 0
        }
    }

round_i32 : F32 -> I32
round_i32 = |x|
    if x >= 0.0 {
        match (x + 0.5).to_i32_try() {
            Ok(n) => n
            Err(_) => 0
        }
    } else {
        match (x - 0.5).to_i32_try() {
            Ok(n) => n
            Err(_) => 0
        }
    }

# PRNG

next_rand : U64 -> { n : U64, rng : U64 }
next_rand = |s| {
    n = (s * 48271 + 12345) % 2147483647
    next_s = if n == 0 { 1 } else { n }
    { n, rng: next_s }
}

rand_f32 : U64 -> { val : F32, rng : U64 }
rand_f32 = |s| {
    r = next_rand(s)
    { val: (r.n % 10000).to_u32_wrap().to_f32() / 10000.0, rng: r.rng }
}

rand_i32 : I32, I32, U64 -> { val : I32, rng : U64 }
rand_i32 = |lo, hi, s| {
    r = next_rand(s)
    span_i = hi - lo + 1
    span = if span_i <= 1 { 1.U64 } else { span_i.to_u64_wrap() }
    offset = (r.n % span).to_i32_wrap()
    { val: lo + offset, rng: r.rng }
}

warm_rng : U64 -> U64
warm_rng = |s| {
    r1 = next_rand(s)
    r2 = next_rand(r1.rng)
    r3 = next_rand(r2.rng)
    r3.rng
}

# Number Formatting

format_one_dec : F64 -> Str
format_one_dec = |val| {
    tenths = round_i64(val * 10.0)
    whole = tenths // 10
    frac = tenths % 10
    if frac == 0 {
        I64.to_str(whole)
    } else {
        "${I64.to_str(whole)}.${I64.to_str(frac)}"
    }
}

format_compact : F64, Str -> Str
format_compact = |val, suffix|
    if val >= 100.0 {
        "${I64.to_str(floor_i64(val))}${suffix}"
    } else {
        "${format_one_dec(val)}${suffix}"
    }

format_btc : F64 -> Str
format_btc = |raw| {
    n = max_f64(0.0, raw)
    if n < 1000.0 {
        I64.to_str(floor_i64(n))
    } else if n < 1000000.0 {
        format_compact(n / 1000.0, "K")
    } else if n < 1000000000.0 {
        format_compact(n / 1000000.0, "M")
    } else if n < 1000000000000.0 {
        format_compact(n / 1000000000.0, "B")
    } else if n < 1000000000000000.0 {
        format_compact(n / 1000000000000.0, "T")
    } else {
        format_compact(n / 1000000000000000.0, "Q")
    }
}

format_rate : F64 -> Str
format_rate = |raw| {
    n = max_f64(0.0, raw)
    if n < 10.0 {
        format_one_dec(n)
    } else if n < 1000.0 {
        I64.to_str(round_i64(n))
    } else {
        format_btc(n)
    }
}

# Economy & Cost Math

generator_cost : GeneratorDef, I32 -> F64
generator_cost = |gen, owned|
    floor_i64(gen.base_cost * 1.15.F64.pow(owned.to_f64())).to_f64()

generator_bulk_cost_loop : GeneratorDef, I32, I32, I32, F64 -> F64
generator_bulk_cost_loop = |gen, owned, qty, i, acc|
    if i >= qty {
        acc
    } else {
        generator_bulk_cost_loop(gen, owned, qty, i + 1, acc + generator_cost(gen, owned + i))
    }

owned_count : I32, Model -> I32
owned_count = |gid, m|
    if gid < 0 {
        0
    } else {
        match List.get(m.owned, gid.to_u64_wrap()) {
            Ok(n) => n
            Err(_) => 0
        }
    }

set_owned_loop : List(I32), I32, I32, U64, List(I32) -> List(I32)
set_owned_loop = |items, target_idx, new_val, idx, acc|
    match List.get(items, idx) {
        Err(_) => acc
        Ok(v) => {
            next_v = if idx.to_i32_wrap() == target_idx { new_val } else { v }
            set_owned_loop(items, target_idx, new_val, idx + 1, List.append(acc, next_v))
        }
    }

total_owned_loop : List(I32), U64, I32 -> I32
total_owned_loop = |items, idx, acc|
    match List.get(items, idx) {
        Ok(v) => total_owned_loop(items, idx + 1, acc + v)
        Err(_) => acc
    }

copium_milk_mult : Model -> F64
copium_milk_mult = |m| 1.0 + 0.04 * count_bits(m.unlocked_trophies, 0).to_f64()

fork_chip_mult : Model -> F64
fork_chip_mult = |m| 1.0 + 0.25 * m.fork_chips.to_f64()

pending_fork_chips : Model -> I32
pending_fork_chips = |m| {
    total_earned =
        if m.lifetime_btc < 100000.0 {
            0
        } else {
            floor_i64((m.lifetime_btc / 100000.0).pow(1.0 / 3.0)).to_i32_wrap()
        }
    diff = total_earned - m.fork_chips
    if diff > 0 { diff } else { 0 }
}

gen_upgrade_mult_loop : I32, U32, U64, F64 -> F64
gen_upgrade_mult_loop = |gid, bought, idx, acc|
    match List.get(upgrades, idx) {
        Err(_) => acc
        Ok(u) => {
            next =
                if has_bit(bought, u.id) {
                    match u.effect {
                        GenMult(target, mult) => if target == gid { acc * mult } else { acc }
                        _ => acc
                    }
                } else {
                    acc
                }
            gen_upgrade_mult_loop(gid, bought, idx + 1, next)
        }
    }

global_upgrade_cps_mult_loop : U32, U64, F64 -> F64
global_upgrade_cps_mult_loop = |bought, idx, acc|
    match List.get(upgrades, idx) {
        Err(_) => acc
        Ok(u) => {
            next =
                if has_bit(bought, u.id) {
                    match u.effect {
                        GlobalCpsMult(mult) => acc * mult
                        _ => acc
                    }
                } else {
                    acc
                }
            global_upgrade_cps_mult_loop(bought, idx + 1, next)
        }
    }

has_meme_boost : Model -> Bool
has_meme_boost = |m| has_bit(m.bought_upgrades, 6)

buff_cps_mult : Model -> F64
buff_cps_mult = |m|
    match m.buff {
        NoBuff => 1.0
        SomeBuff(b) =>
            match b.kind {
                BuffBullRun => 7.0
                BuffHalvingFrenzy => 3.0
                BuffBoughtDip => 5.0
                BuffPumpClick => 1.0
            }
    }

buff_click_mult : Model -> F64
buff_click_mult = |m|
    match m.buff {
        NoBuff => 1.0
        SomeBuff(b) =>
            match b.kind {
                BuffPumpClick => 15.0
                BuffHalvingFrenzy => 3.0
                _ => 1.0
            }
    }

fomo_click_mult : F32 -> F64
fomo_click_mult = |heat|
    if heat >= 0.85 {
        3.0
    } else if heat >= 0.5 {
        2.0
    } else {
        1.0
    }

generator_cps : GeneratorDef, Model -> F64
generator_cps = |gen, m|
    gen.base_cps
    * gen_upgrade_mult_loop(gen.id, m.bought_upgrades, 0, 1.0)
    * global_upgrade_cps_mult_loop(m.bought_upgrades, 0, 1.0)
    * copium_milk_mult(m)
    * fork_chip_mult(m)
    * buff_cps_mult(m)

base_unbuffed_cps_loop : Model, U64, F64 -> F64
base_unbuffed_cps_loop = |m, idx, acc|
    match List.get(generators, idx) {
        Err(_) => acc
        Ok(g) => {
            cnt = owned_count(g.id, m)
            part = cnt.to_f64() * g.base_cps * gen_upgrade_mult_loop(g.id, m.bought_upgrades, 0, 1.0)
            base_unbuffed_cps_loop(m, idx + 1, acc + part)
        }
    }

base_unbuffed_cps : Model -> F64
base_unbuffed_cps = |m|
    base_unbuffed_cps_loop(m, 0, 0.0)
    * global_upgrade_cps_mult_loop(m.bought_upgrades, 0, 1.0)
    * copium_milk_mult(m)
    * fork_chip_mult(m)

total_cps : Model -> F64
total_cps = |m| base_unbuffed_cps(m) * buff_cps_mult(m)

click_upgrades_loop : U32, U64, F64, F64 -> { cm : F64, cp : F64 }
click_upgrades_loop = |bought, idx, cm, cp|
    match List.get(upgrades, idx) {
        Err(_) => { cm, cp }
        Ok(u) =>
            if has_bit(bought, u.id) {
                match u.effect {
                    ClickMult(m) => click_upgrades_loop(bought, idx + 1, cm * m, cp)
                    ClickMultAndCpsPct(m, pct) => click_upgrades_loop(bought, idx + 1, cm * m, cp + pct)
                    _ => click_upgrades_loop(bought, idx + 1, cm, cp)
                }
            } else {
                click_upgrades_loop(bought, idx + 1, cm, cp)
            }
    }

click_power : Model -> F64
click_power = |m| {
    u = click_upgrades_loop(m.bought_upgrades, 0, 1.0, 0.0)
    base = (1.0 * u.cm * copium_milk_mult(m) * fork_chip_mult(m)) + (u.cp * base_unbuffed_cps(m))
    max_f64(1.0, base * fomo_click_mult(m.fomo_heat) * buff_click_mult(m))
}

highest_owned_gen : Model, U64, I32 -> I32
highest_owned_gen = |m, idx, acc|
    match List.get(generators, idx) {
        Err(_) => acc
        Ok(g) => {
            next =
                if owned_count(g.id, m) > 0 or m.lifetime_btc >= g.base_cost * 0.45 {
                    if g.id > acc { g.id } else { acc }
                } else {
                    acc
                }
            highest_owned_gen(m, idx + 1, next)
        }
    }

visible_gens_loop : I32, U64, List(GeneratorDef) -> List(GeneratorDef)
visible_gens_loop = |max_vis, idx, acc|
    match List.get(generators, idx) {
        Err(_) => acc
        Ok(g) =>
            if g.id <= max_vis {
                visible_gens_loop(max_vis, idx + 1, List.append(acc, g))
            } else {
                acc
            }
    }

visible_generators : Model -> List(GeneratorDef)
visible_generators = |m| {
    hi = highest_owned_gen(m, 0, 1)
    max_vis = clamp_i32(2, 9, hi + 1)
    visible_gens_loop(max_vis, 0, [])
}

is_upgrade_unlocked : UpgradeDef, Model -> Bool
is_upgrade_unlocked = |u, m|
    match u.unlock {
        UnlockAlways => True
        UnlockTotalClicks(n) => m.total_clicks >= n
        UnlockLifetimeBtc(amt) => m.lifetime_btc >= amt
        UnlockGenOwned(gid, n) => owned_count(gid, m) >= n
        UnlockMemesCaught(n) => m.memes_caught >= n
    }

avail_upgrades_loop : Model, U64, List(UpgradeDef) -> List(UpgradeDef)
avail_upgrades_loop = |m, idx, acc|
    match List.get(upgrades, idx) {
        Err(_) => acc
        Ok(u) =>
            if !has_bit(m.bought_upgrades, u.id) and is_upgrade_unlocked(u, m) {
                avail_upgrades_loop(m, idx + 1, List.append(acc, u))
            } else {
                avail_upgrades_loop(m, idx + 1, acc)
            }
    }

available_upgrades : Model -> List(UpgradeDef)
available_upgrades = |m| avail_upgrades_loop(m, 0, [])

count_affordable_upgrades : List(UpgradeDef), F64, U64, I32 -> I32
count_affordable_upgrades = |items, btc, idx, acc|
    match List.get(items, idx) {
        Err(_) => acc
        Ok(u) => count_affordable_upgrades(items, btc, idx + 1, acc + (if btc >= u.cost { 1 } else { 0 }))
    }

buy_max_loop : GeneratorDef, I32, F64, I32, F64 -> { qty : I32, cost : F64 }
buy_max_loop = |gen, owned, btc, n, acc|
    if n >= 50 {
        { qty: n, cost: acc }
    } else {
        nc = generator_cost(gen, owned + n)
        if acc + nc <= btc {
            buy_max_loop(gen, owned, btc, n + 1, acc + nc)
        } else {
            { qty: n, cost: acc }
        }
    }

buy_quantity_for : GeneratorDef, Model -> { qty : I32, cost : F64 }
buy_quantity_for = |gen, m| {
    owned = owned_count(gen.id, m)
    match m.buy_mode {
        Buy1 => { qty: 1, cost: generator_cost(gen, owned) }
        Buy10 => { qty: 10, cost: generator_bulk_cost_loop(gen, owned, 10, 0, 0.0) }
        BuyMax => {
            res = buy_max_loop(gen, owned, m.btc, 0, 0.0)
            if res.qty <= 0 {
                { qty: 1, cost: generator_cost(gen, owned) }
            } else {
                res
            }
        }
    }
}

# Init

init : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> Model
init = |flags| {
    s = if flags.seed == 0 { 21000000.U64 } else { flags.seed.to_u64() }
    sd = Save.parse(flags.saved)
    {
        phase: Title,
        theme: flags.theme,
        rng: warm_rng(s),
        time: 0.0,
        btc: Save.get_f64(sd, "btc", 0.0),
        run_btc: Save.get_f64(sd, "run_btc", 0.0),
        lifetime_btc: Save.get_f64(sd, "lifetime_btc", 0.0),
        total_clicks: Save.get_i32(sd, "total_clicks", 0),
        memes_caught: Save.get_i32(sd, "memes_caught", 0),
        owned: Save.get_i32_list(sd, "owned", [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        bought_upgrades: Save.get_u32(sd, "bought_upgrades", 0),
        unlocked_trophies: Save.get_u32(sd, "unlocked_trophies", 0),
        fork_count: Save.get_i32(sd, "fork_count", 0),
        fork_chips: Save.get_i32(sd, "fork_chips", 0),
        fork_confirm_timer: 0.0,
        tab: TabMiners,
        miner_cursor: 0,
        upgrade_cursor: 0,
        trophy_cursor: 0,
        buy_mode: Buy1,
        coin_squish: 0.0,
        coin_flash: 0.0,
        fomo_heat: 0.0,
        buff: NoBuff,
        fake_rug_timer: 0.0,
        golden_meme: NoMeme,
        next_meme_timer: 18.0,
        floaters: [],
        sparks: [],
        toast: NoToast,
        ticker_idx: 0,
        ticker_scroll: 260.0,
        candles: [0.25, 0.32, 0.28, 0.4, 0.36, 0.48, 0.44, 0.55, 0.5, 0.62, 0.58, 0.72, 0.68, 0.78],
        candle_timer: 0.0,
        music_on: Save.get_bool(sd, "music_on", True),
        pad: empty_pad,
        prev_pad: empty_pad,
        repeat_dir: 0,
        repeat_timer: 0.0,
    }
}

# Update Helpers

drop_first_f32 : List(F32), U64, List(F32) -> List(F32)
drop_first_f32 = |items, idx, acc|
    match List.get(items, idx) {
        Ok(v) => drop_first_f32(items, idx + 1, List.append(acc, v))
        Err(_) => acc
    }

last_f32 : List(F32), F32 -> F32
last_f32 = |items, fallback| {
    n = List.len(items)
    if n == 0 {
        fallback
    } else {
        match List.get(items, n - 1) {
            Ok(v) => v
            Err(_) => fallback
        }
    }
}

bump_last_candle : List(F32), U64, List(F32) -> List(F32)
bump_last_candle = |items, idx, acc| {
    n = List.len(items)
    match List.get(items, idx) {
        Err(_) => acc
        Ok(v) => {
            nv = if idx + 1 == n { min_f32(0.94, v + 0.035) } else { v }
            bump_last_candle(items, idx + 1, List.append(acc, nv))
        }
    }
}

update_candles : F32, Bool, List(F32), F32, U64 -> { candles : List(F32), timer : F32, rng : U64 }
update_candles = |dt, bull_run, candles, timer, rng| {
    step_period = if bull_run { 0.22 } else { 0.55 }
    if timer + dt < step_period {
        { candles, timer: timer + dt, rng }
    } else {
        r = rand_f32(rng)
        lv = last_f32(candles, 0.5)
        delta = if bull_run { (r.val - 0.18) * 0.22 } else { (r.val - 0.44) * 0.2 }
        nv = clamp_f32(0.14, 0.92, lv + delta)
        next_c = List.append(drop_first_f32(candles, 1, []), nv)
        { candles: next_c, timer: 0.0, rng: r.rng }
    }
}

decay_floaters : List(FloatText), F32, U64, List(FloatText) -> List(FloatText)
decay_floaters = |items, dt, idx, acc|
    match List.get(items, idx) {
        Err(_) => acc
        Ok(f) =>
            if f.life - dt <= 0.0 {
                decay_floaters(items, dt, idx + 1, acc)
            } else {
                decay_floaters(items, dt, idx + 1, List.append(acc, { ..f, y: f.y + f.vy * dt, life: f.life - dt }))
            }
    }

decay_sparks : List(Spark), F32, U64, List(Spark) -> List(Spark)
decay_sparks = |items, dt, idx, acc|
    match List.get(items, idx) {
        Err(_) => acc
        Ok(sp) =>
            if sp.life - dt <= 0.0 {
                decay_sparks(items, dt, idx + 1, acc)
            } else {
                updated = { ..sp, x: sp.x + sp.vx * dt, y: sp.y + sp.vy * dt, vy: sp.vy + 120.0 * dt, life: sp.life - dt }
                decay_sparks(items, dt, idx + 1, List.append(acc, updated))
            }
    }

take_floaters : List(FloatText), U64, U64, List(FloatText) -> List(FloatText)
take_floaters = |items, lim, idx, acc|
    if idx >= lim {
        acc
    } else {
        match List.get(items, idx) {
            Ok(x) => take_floaters(items, lim, idx + 1, List.append(acc, x))
            Err(_) => acc
        }
    }

take_sparks : List(Spark), U64, U64, List(Spark) -> List(Spark)
take_sparks = |items, lim, idx, acc|
    if idx >= lim {
        acc
    } else {
        match List.get(items, idx) {
            Ok(x) => take_sparks(items, lim, idx + 1, List.append(acc, x))
            Err(_) => acc
        }
    }

spawn_click_sparks : I32, Bool, U64, List(Spark) -> { sparks : List(Spark), rng : U64 }
spawn_click_sparks = |count, is_crit, rng0, acc|
    if count <= 0 {
        { sparks: acc, rng: rng0 }
    } else {
        r1 = rand_i32(-75, 75, rng0)
        r2 = rand_i32(-110, -25, r1.rng)
        r3 = rand_i32(0, 2, r2.rng)
        col =
            if is_crit {
                if r3.val == 0 { col_red } else { col_gold_bright }
            } else if r3.val == 0 {
                col_gold_bright
            } else if r3.val == 1 {
                col_gold
            } else {
                col_cream
            }
        sp : Spark
        sp = { x: 90.0, y: 132.0, vx: r1.val.to_f32(), vy: r2.val.to_f32(), color: col, life: 0.45 }
        spawn_click_sparks(count - 1, is_crit, r3.rng, List.append(acc, sp))
    }

next_meme_interval : Model -> { wait : F32, rng : U64 }
next_meme_interval = |m| {
    r = rand_f32(m.rng)
    base = 26.0 + r.val * 16.0
    wait = if has_meme_boost(m) { base * 0.65 } else { base }
    { wait, rng: r.rng }
}

StepOut : { m : Model, sfx : List(Str) }

step_golden_meme : F32, Model -> StepOut
step_golden_meme = |dt, m|
    match m.golden_meme {
        SomeMeme(gm) =>
            if gm.remaining - dt <= 0.0 {
                nw = next_meme_interval(m)
                { m: { ..m, golden_meme: NoMeme, next_meme_timer: nw.wait, rng: nw.rng }, sfx: [] }
            } else {
                { m: { ..m, golden_meme: SomeMeme({ ..gm, remaining: gm.remaining - dt }) }, sfx: [] }
            }
        NoMeme =>
            if m.next_meme_timer - dt <= 0.0 {
                r1 = rand_i32(38, 142, m.rng)
                r2 = rand_i32(78, 164, r1.rng)
                r3 = rand_i32(0, 5, r2.rng)
                dur = if has_meme_boost(m) { 13.0 } else { 9.5 }
                lbl =
                    if r3.val == 0 {
                        "GOLDEN BULL!"
                    } else if r3.val == 1 {
                        "LASER PUMP!"
                    } else if r3.val == 2 {
                        "WHALE DROP!"
                    } else if r3.val == 3 {
                        "HALVING DROP!"
                    } else if r3.val == 4 {
                        "FREE RIG!"
                    } else {
                        "MYSTERY MEME!"
                    }
                gm : GoldenMeme
                gm = { x: r1.val.to_f32(), y: r2.val.to_f32(), remaining: dur, duration: dur, label: lbl, variant: r3.val }
                { m: { ..m, golden_meme: SomeMeme(gm), rng: r3.rng }, sfx: ["meme_spawn"] }
            } else {
                { m: { ..m, next_meme_timer: m.next_meme_timer - dt }, sfx: [] }
            }
    }

cycle_tab : I32, RightTab -> RightTab
cycle_tab = |dir, tab|
    if dir > 0 {
        match tab {
            TabMiners => TabUpgrades
            TabUpgrades => TabFork
            TabFork => TabMiners
        }
    } else {
        match tab {
            TabMiners => TabFork
            TabUpgrades => TabMiners
            TabFork => TabUpgrades
        }
    }

handle_vertical_nav : F32, Input.Pad, Input.Pad, Model -> StepOut
handle_vertical_nav = |dt, pad, prev, m| {
    held_dir = if pad.down and !pad.up { 1 } else if pad.up and !pad.down { -1 } else { 0 }
    just_up = pad.up and !prev.up
    just_down = pad.down and !prev.down

    nav =
        if just_down {
            { s: 1, rd: 1, rt: 0.28 }
        } else if just_up {
            { s: -1, rd: -1, rt: 0.28 }
        } else if held_dir != 0 and held_dir == m.repeat_dir {
            if m.repeat_timer - dt <= 0.0 {
                { s: held_dir, rd: held_dir, rt: 0.09 }
            } else {
                { s: 0, rd: held_dir, rt: m.repeat_timer - dt }
            }
        } else {
            { s: 0, rd: held_dir, rt: 0.28 }
        }

    m_rep = { ..m, repeat_dir: nav.rd, repeat_timer: nav.rt }
    if nav.s == 0 {
        { m: m_rep, sfx: [] }
    } else {
        match m.tab {
            TabMiners => {
                vis_len = List.len(visible_generators(m)).to_i32_wrap()
                max_i = if vis_len > 0 { vis_len - 1 } else { 0 }
                nc = clamp_i32(0, max_i, m.miner_cursor + nav.s)
                if nc != m.miner_cursor {
                    { m: { ..m_rep, miner_cursor: nc }, sfx: ["ui_move"] }
                } else {
                    { m: m_rep, sfx: [] }
                }
            }
            TabUpgrades => {
                av_len = List.len(available_upgrades(m)).to_i32_wrap()
                max_i = if av_len > 0 { av_len - 1 } else { 0 }
                nc = clamp_i32(0, max_i, m.upgrade_cursor + nav.s)
                if nc != m.upgrade_cursor {
                    { m: { ..m_rep, upgrade_cursor: nc }, sfx: ["ui_move"] }
                } else {
                    { m: m_rep, sfx: [] }
                }
            }
            TabFork => {
                nc = clamp_i32(0, 11, m.trophy_cursor + nav.s)
                if nc != m.trophy_cursor {
                    { m: { ..m_rep, trophy_cursor: nc }, sfx: ["ui_move"] }
                } else {
                    { m: m_rep, sfx: [] }
                }
            }
        }
    }
}

perform_mine_click : Model -> StepOut
perform_mine_click = |m| {
    r1 = rand_f32(m.rng)
    is_crit = r1.val < 0.1
    gain = click_power(m) * (if is_crit { 3.0 } else { 1.0 })
    r2 = rand_i32(-44, 44, r1.rng)
    r3 = rand_i32(-18, 8, r2.rng)

    lbl = if is_crit { "CRIT +${format_btc(gain)}!" } else { "+${format_btc(gain)}" }
    col = if is_crit { col_red } else { col_gold_bright }
    nf : FloatText
    nf = {
        text: lbl,
        x: 90.0 + r2.val.to_f32(),
        y: 112.0 + r3.val.to_f32(),
        vy: if is_crit { -42.0 } else { -32.0 },
        color: col,
        life: 0.85,
        max_life: 0.85,
    }
    sp_res = spawn_click_sparks(if is_crit { 8 } else { 4 }, is_crit, r3.rng, [])
    next_candles = bump_last_candle(m.candles, 0, [])

    {
        m: {
            ..m,
            btc: m.btc + gain,
            run_btc: m.run_btc + gain,
            lifetime_btc: m.lifetime_btc + gain,
            total_clicks: m.total_clicks + 1,
            coin_squish: 1.0,
            coin_flash: if is_crit { 1.0 } else { 0.45 },
            fomo_heat: min_f32(1.0, m.fomo_heat + 0.12),
            floaters: take_floaters(List.concat([nf], m.floaters), 8, 0, []),
            sparks: take_sparks(List.concat(sp_res.sparks, m.sparks), 24, 0, []),
            candles: next_candles,
            rng: sp_res.rng,
        },
        sfx: if is_crit { ["btc_crit"] } else { ["btc_click"] },
    }
}

hype_taunt : I32 -> Str
hype_taunt = |idx|
    if idx == 0 {
        "GM FRENS!"
    } else if idx == 1 {
        "WAGMI!"
    } else if idx == 2 {
        "1 BTC = 1 BTC"
    } else if idx == 3 {
        "FEW UNDERSTAND"
    } else if idx == 4 {
        "WEN LAMBO?"
    } else if idx == 5 {
        "NUMBER GO UP!"
    } else if idx == 6 {
        "HFSP!"
    } else if idx == 7 {
        "BUY THE DIP!"
    } else {
        "ZOOM OUT BRO!"
    }

catch_golden_meme : GoldenMeme, Model -> StepOut
catch_golden_meme = |gm, m| {
    nw = next_meme_interval(m)
    sp = spawn_click_sparks(12, True, nw.rng, [])
    base = {
        ..m,
        golden_meme: NoMeme,
        next_meme_timer: nw.wait,
        memes_caught: m.memes_caught + 1,
        sparks: take_sparks(List.concat(sp.sparks, m.sparks), 32, 0, []),
        rng: sp.rng,
    }
    if gm.variant == 0 {
        {
            m: {
                ..base,
                buff: SomeBuff({ kind: BuffBullRun, label: "BULL RUN 7X", remaining: 18.0, duration: 18.0 }),
                toast: SomeToast({ title: "BULL RUN! 7X BTC/SEC!", subtitle: "GREEN CANDLES ONLY FOR 18 SEC!", color: col_green, remaining: 3.5 }),
            },
            sfx: ["meme_catch"],
        }
    } else if gm.variant == 1 {
        {
            m: {
                ..base,
                buff: SomeBuff({ kind: BuffPumpClick, label: "LASER CLICK 15X", remaining: 12.0, duration: 12.0 }),
                toast: SomeToast({ title: "LASER CLICK! 15X CLICKS!", subtitle: "MASH [A] AND [Y] LIKE A MANIAC!", color: col_red, remaining: 3.5 }),
            },
            sfx: ["meme_catch"],
        }
    } else if gm.variant == 2 {
        bonus = max_f64(25.0, max_f64(base.btc * 0.15, base_unbuffed_cps(base) * 180.0))
        {
            m: {
                ..base,
                btc: base.btc + bonus,
                run_btc: base.run_btc + bonus,
                lifetime_btc: base.lifetime_btc + bonus,
                toast: SomeToast({ title: "WHALE AIRDROP! +${format_btc(bonus)} BTC!", subtitle: "FAT-FINGERED DIRECTLY INTO YOUR WALLET!", color: col_gold_bright, remaining: 3.5 }),
            },
            sfx: ["meme_catch", "cash"],
        }
    } else if gm.variant == 3 {
        {
            m: {
                ..base,
                buff: SomeBuff({ kind: BuffHalvingFrenzy, label: "HALVING 3X ALL", remaining: 24.0, duration: 24.0 }),
                toast: SomeToast({ title: "REVERSE HALVING! 3X ALL!", subtitle: "MATH IS BROKEN! BLOCK REWARDS TRIPLED!", color: col_purple, remaining: 3.5 }),
            },
            sfx: ["meme_catch"],
        }
    } else if gm.variant == 4 {
        vis = visible_generators(base)
        vlen = List.len(vis)
        t_idx = if vlen >= 2 { vlen - 2 } else { 0 }
        target_gen =
            match List.get(vis, t_idx) {
                Ok(g) => g
                Err(_) => { id: 0, name: "PAPER HANDS", short_name: "PAPER", sprite: "gen_cursor", base_cost: 15.0, base_cps: 0.2, blurb: "" }
            }
        cur_owned = owned_count(target_gen.id, base)
        bonus_btc = max_f64(15.0, base_unbuffed_cps(base) * 30.0)
        {
            m: {
                ..base,
                owned: set_owned_loop(base.owned, target_gen.id, cur_owned + 1, 0, []),
                btc: base.btc + bonus_btc,
                run_btc: base.run_btc + bonus_btc,
                lifetime_btc: base.lifetime_btc + bonus_btc,
                toast: SomeToast({ title: "ETF APPROVED! FREE ${target_gen.short_name}!", subtitle: "+1 ${target_gen.name} & +${format_btc(bonus_btc)} BTC!", color: col_cyan, remaining: 3.5 }),
            },
            sfx: ["meme_catch", "btc_buy"],
        }
    } else {
        {
            m: {
                ..base,
                fake_rug_timer: 0.85,
                buff: SomeBuff({ kind: BuffBoughtDip, label: "DIP BUY 5X", remaining: 16.0, duration: 16.0 }),
                toast: SomeToast({ title: "RUG PULL... JK! BOUGHT DIP!", subtitle: "DIAMOND HANDS REWARDED: 5X BTC/SEC!", color: col_green, remaining: 3.8 }),
            },
            sfx: ["rug_jk"],
        }
    }
}

handle_x_action : Model -> StepOut
handle_x_action = |m|
    match m.golden_meme {
        SomeMeme(gm) => catch_golden_meme(gm, m)
        NoMeme => {
            r = rand_i32(0, 8, m.rng)
            fl : FloatText
            fl = { text: hype_taunt(r.val), x: 90.0, y: 88.0, vy: -24.0, color: col_cyan, life: 1.05, max_life: 1.05 }
            {
                m: {
                    ..m,
                    fomo_heat: min_f32(1.0, m.fomo_heat + 0.08),
                    floaters: take_floaters(List.concat([fl], m.floaters), 14, 0, []),
                    rng: r.rng,
                },
                sfx: ["ui_tick"],
            }
        }
    }

handle_b_action : Model -> StepOut
handle_b_action = |m|
    match m.tab {
        TabMiners => {
            vis = visible_generators(m)
            vlen = List.len(vis).to_i32_wrap()
            idx = clamp_i32(0, if vlen > 0 { vlen - 1 } else { 0 }, m.miner_cursor)
            match List.get(vis, idx.to_u64_wrap()) {
                Err(_) => { m, sfx: ["ui_locked"] }
                Ok(gen) => {
                    bq = buy_quantity_for(gen, m)
                    if m.btc >= bq.cost {
                        cur_owned = owned_count(gen.id, m)
                        fl : FloatText
                        fl = { text: "+${I32.to_str(bq.qty)} ${gen.short_name}", x: 90.0, y: 76.0, vy: -22.0, color: col_green, life: 1.0, max_life: 1.0 }
                        {
                            m: {
                                ..m,
                                btc: max_f64(0.0, m.btc - bq.cost),
                                owned: set_owned_loop(m.owned, gen.id, cur_owned + bq.qty, 0, []),
                                floaters: take_floaters(List.concat([fl], m.floaters), 14, 0, []),
                            },
                            sfx: ["btc_buy"],
                        }
                    } else {
                        { m, sfx: ["ui_locked"] }
                    }
                }
            }
        }
        TabUpgrades => {
            avail = available_upgrades(m)
            alen = List.len(avail).to_i32_wrap()
            idx = clamp_i32(0, if alen > 0 { alen - 1 } else { 0 }, m.upgrade_cursor)
            match List.get(avail, idx.to_u64_wrap()) {
                Err(_) => { m, sfx: ["ui_locked"] }
                Ok(upg) =>
                    if m.btc >= upg.cost {
                        next_bought = set_bit(m.bought_upgrades, upg.id)
                        next_cur = clamp_i32(0, if alen >= 2 { alen - 2 } else { 0 }, idx)
                        {
                            m: {
                                ..m,
                                btc: max_f64(0.0, m.btc - upg.cost),
                                bought_upgrades: next_bought,
                                upgrade_cursor: next_cur,
                                toast: SomeToast({ title: "UPGRADE: ${upg.name}", subtitle: "${upg.desc} - ${upg.blurb}", color: col_gold_bright, remaining: 3.2 }),
                            },
                            sfx: ["btc_upgrade"],
                        }
                    } else {
                        { m, sfx: ["ui_locked"] }
                    }
            }
        }
        TabFork => {
            pending = pending_fork_chips(m)
            if pending <= 0 {
                {
                    m: { ..m, toast: SomeToast({ title: "NEED 100K LIFETIME BTC", subtitle: "KEEP MINING TO UNLOCK HARD FORK!", color: col_red, remaining: 2.6 }) },
                    sfx: ["ui_locked"],
                }
            } else if m.fork_confirm_timer <= 0.0 {
                {
                    m: {
                        ..m,
                        fork_confirm_timer: 4.0,
                        toast: SomeToast({ title: "PRESS [B] AGAIN TO FORK!", subtitle: "RESETS RIGS FOR +${I32.to_str(pending)} CHIPS (+${I32.to_str(pending * 25)}%)", color: col_gold_bright, remaining: 4.0 }),
                    },
                    sfx: ["ui_open"],
                }
            } else {
                nf = m.fork_count + 1
                nc = m.fork_chips + pending
                cname = chain_name_for_forks(nf)
                {
                    m: {
                        ..m,
                        btc: 0.0,
                        run_btc: 0.0,
                        owned: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
                        bought_upgrades: 0,
                        fork_count: nf,
                        fork_chips: nc,
                        fork_confirm_timer: 0.0,
                        miner_cursor: 0,
                        upgrade_cursor: 0,
                        buff: NoBuff,
                        golden_meme: NoMeme,
                        next_meme_timer: 15.0,
                        toast: SomeToast({ title: "HARD FORK: ${cname}!", subtitle: "NOW +${I32.to_str(nc * 25)}% PERMANENT OUTPUT!", color: col_purple, remaining: 4.5 }),
                    },
                    sfx: ["fork_boom"],
                }
            }
        }
    }

trophy_cond : I32, Model, F64 -> Bool
trophy_cond = |tid, m, cps|
    if tid == 0 {
        m.total_clicks >= 1
    } else if tid == 1 {
        m.total_clicks >= 100
    } else if tid == 2 {
        total_owned_loop(m.owned, 0, 0) >= 10
    } else if tid == 3 {
        m.lifetime_btc >= 10000.0
    } else if tid == 4 {
        m.memes_caught >= 1
    } else if tid == 5 {
        owned_count(3, m) >= 1
    } else if tid == 6 {
        cps >= 1000.0
    } else if tid == 7 {
        m.lifetime_btc >= 1000000.0
    } else if tid == 8 {
        owned_count(6, m) >= 1
    } else if tid == 9 {
        m.fork_count >= 1
    } else if tid == 10 {
        m.lifetime_btc >= 1000000000.0
    } else {
        m.lifetime_btc >= 100000000000.0
    }

check_trophies_loop : Model, F64, I32, U32, I32 -> { mask : U32, first_new : I32 }
check_trophies_loop = |m, cps, tid, mask, first_new|
    if tid >= 12 {
        { mask, first_new }
    } else if !has_bit(mask, tid) and trophy_cond(tid, m, cps) {
        nf = if first_new < 0 { tid } else { first_new }
        check_trophies_loop(m, cps, tid + 1, set_bit(mask, tid), nf)
    } else {
        check_trophies_loop(m, cps, tid + 1, mask, first_new)
    }

check_trophies : Model -> StepOut
check_trophies = |m| {
    res = check_trophies_loop(m, total_cps(m), 0, m.unlocked_trophies, -1)
    if res.first_new < 0 {
        { m, sfx: [] }
    } else {
        t_name =
            match List.get(trophies, res.first_new.to_u64_wrap()) {
                Ok(t) => t.name
                Err(_) => "MEME LEGEND"
            }
        {
            m: {
                ..m,
                unlocked_trophies: res.mask,
                toast: SomeToast({ title: "TROPHY: ${t_name}!", subtitle: "+4% PERMANENT COPIUM BONUS!", color: col_gold_bright, remaining: 3.2 }),
            },
            sfx: ["trophy"],
        }
    }
}

desired_track : Model -> Str
desired_track = |m|
    if m.phase == Title or !m.music_on {
        "none"
    } else {
        match m.buff {
            SomeBuff(_) => "bull_run"
            NoBuff => "hodl_beat"
        }
    }

update : Model, Input.Pad, F32 -> { model : Model, sfx : List(Str), music : Str }
update = |m0, pad, dt_ms| {
    dt = clamp_f32(0.001, 0.05, dt_ms / 1000.0)
    prev = m0.prev_pad
    m_t = { ..m0, time: m0.time + dt, pad: pad }

    res =
        match m_t.phase {
            Title => {
                c_res = update_candles(dt, False, m_t.candles, m_t.candle_timer, m_t.rng)
                m1 = { ..m_t, candles: c_res.candles, candle_timer: c_res.timer, rng: c_res.rng }
                if (pad.a and !prev.a) or (pad.start and !prev.start) or (pad.y and !prev.y) {
                    {
                        m: {
                            ..m1,
                            phase: Playing,
                            toast: SomeToast({ title: "GENESIS BLOCK MINED!", subtitle: "MASH [A] TO MINE, [B] TO BUY RIGS!", color: col_gold_bright, remaining: 4.0 }),
                        },
                        sfx: ["btc_upgrade"],
                    }
                } else {
                    { m: m1, sfx: [] }
                }
            }
            Playing => {
                cps = total_cps(m_t)
                earned = cps * dt.to_f64()

                buff1 =
                    match m_t.buff {
                        NoBuff => NoBuff
                        SomeBuff(b) => if b.remaining - dt <= 0.0 { NoBuff } else { SomeBuff({ ..b, remaining: b.remaining - dt }) }
                    }
                toast1 =
                    match m_t.toast {
                        NoToast => NoToast
                        SomeToast(t) => if t.remaining - dt <= 0.0 { NoToast } else { SomeToast({ ..t, remaining: t.remaining - dt }) }
                    }

                headlines = news_for_cps(cps)
                hlen = List.len(headlines)
                h_idx = if hlen == 0 { 0.U64 } else { m_t.ticker_idx.to_u64_wrap() % hlen }
                cur_hl =
                    match List.get(headlines, h_idx) {
                        Ok(s) => s
                        Err(_) => "NEWS: 1 BTC = 1 BTC"
                    }
                hl_px = (List.len(Str.to_utf8(cur_hl)).to_u32_wrap() * 6).to_f32()
                next_scroll = m_t.ticker_scroll + dt * 36.0
                tick_res =
                    if next_scroll > 392.0 + hl_px {
                        { ti: m_t.ticker_idx + 1, ts: 0.0 }
                    } else {
                        { ti: m_t.ticker_idx, ts: next_scroll }
                    }

                has_buff =
                    match buff1 {
                        SomeBuff(_) => True
                        NoBuff => False
                    }
                c_res = update_candles(dt, has_buff, m_t.candles, m_t.candle_timer, m_t.rng)

                m1 = {
                    ..m_t,
                    btc: m_t.btc + earned,
                    run_btc: m_t.run_btc + earned,
                    lifetime_btc: m_t.lifetime_btc + earned,
                    coin_squish: max_f32(0.0, m_t.coin_squish - dt * 6.5),
                    coin_flash: max_f32(0.0, m_t.coin_flash - dt * 10.0),
                    fomo_heat: max_f32(0.0, m_t.fomo_heat - dt * 0.28),
                    fake_rug_timer: max_f32(0.0, m_t.fake_rug_timer - dt),
                    fork_confirm_timer: max_f32(0.0, m_t.fork_confirm_timer - dt),
                    buff: buff1,
                    toast: toast1,
                    floaters: decay_floaters(m_t.floaters, dt, 0, []),
                    sparks: decay_sparks(m_t.sparks, dt, 0, []),
                    ticker_idx: tick_res.ti,
                    ticker_scroll: tick_res.ts,
                    candles: c_res.candles,
                    candle_timer: c_res.timer,
                    rng: c_res.rng,
                }

                r_meme = step_golden_meme(dt, m1)
                m2 = r_meme.m

                # Start toggles music
                r_start =
                    if pad.start and !prev.start {
                        on = !m2.music_on
                        {
                            m: {
                                ..m2,
                                music_on: on,
                                toast: SomeToast({ title: if on { "CHIPTUNE BGM: ON" } else { "CHIPTUNE BGM: OFF" }, subtitle: "PRESS [START] TO TOGGLE MUSIC", color: col_cyan, remaining: 2.0 }),
                            },
                            sfx: ["ui_tick"],
                        }
                    } else {
                        { m: m2, sfx: [] }
                    }

                # Select cycles buy mode
                r_sel =
                    if pad.select and !prev.select {
                        nm =
                            match r_start.m.buy_mode {
                                Buy1 => Buy10
                                Buy10 => BuyMax
                                BuyMax => Buy1
                            }
                        { m: { ..r_start.m, buy_mode: nm }, sfx: ["ui_tick"] }
                    } else {
                        { m: r_start.m, sfx: [] }
                    }

                # L/R or Left/Right switches tabs
                tab_dir =
                    if (pad.r and !prev.r) or (pad.right and !prev.right) {
                        1
                    } else if (pad.l and !prev.l) or (pad.left and !prev.left) {
                        -1
                    } else {
                        0
                    }
                r_tab =
                    if tab_dir != 0 {
                        { m: { ..r_sel.m, tab: cycle_tab(tab_dir, r_sel.m.tab), fork_confirm_timer: 0.0 }, sfx: ["ui_open"] }
                    } else {
                        { m: r_sel.m, sfx: [] }
                    }

                r_nav = handle_vertical_nav(dt, pad, prev, r_tab.m)
                r_clk = if (pad.a and !prev.a) or (pad.y and !prev.y) { perform_mine_click(r_nav.m) } else { { m: r_nav.m, sfx: [] } }
                r_x = if pad.x and !prev.x { handle_x_action(r_clk.m) } else { { m: r_clk.m, sfx: [] } }
                r_b = if pad.b and !prev.b { handle_b_action(r_x.m) } else { { m: r_x.m, sfx: [] } }
                r_tr = check_trophies(r_b.m)

                s1 = List.concat(r_meme.sfx, r_start.sfx)
                s2 = List.concat(s1, r_sel.sfx)
                s3 = List.concat(s2, r_tab.sfx)
                s4 = List.concat(s3, r_nav.sfx)
                s5 = List.concat(s4, r_clk.sfx)
                s6 = List.concat(s5, r_x.sfx)
                s7 = List.concat(s6, r_b.sfx)
                all_sfx = List.concat(s7, r_tr.sfx)
                { m: r_tr.m, sfx: all_sfx }
            }
        }

    final_m = { ..res.m, prev_pad: pad }
    { model: final_m, sfx: res.sfx, music: desired_track(final_m) }
}

# Theme Palettes

palette_for : Color.Theme -> Palette
palette_for = |theme|
    match theme {
        Teal => {
            bg: Color.rgb(6, 25, 22), header_bg: Color.rgb(10, 39, 34), header_border: Color.rgb(27, 107, 92),
            ticker_bg: Color.rgb(4, 18, 15), panel_bg: Color.rgb(8, 32, 28), panel_alt: Color.rgb(13, 45, 39),
            panel_border: Color.rgb(29, 93, 80), row_bg: Color.rgb(11, 38, 33), row_sel_bg: Color.rgb(20, 66, 57),
            row_sel_border: Color.rgb(62, 230, 196), accent: Color.rgb(45, 212, 191), accent_bright: Color.rgb(94, 234, 212),
            gold: col_gold, gold_bright: col_gold_bright, green: col_green, red: col_red,
            text_primary: Color.rgb(240, 253, 249), text_muted: Color.rgb(127, 178, 168), footer_bg: Color.rgb(5, 20, 17),
        }
        Ruby => {
            bg: Color.rgb(25, 7, 14), header_bg: Color.rgb(43, 12, 24), header_border: Color.rgb(125, 34, 64),
            ticker_bg: Color.rgb(18, 4, 10), panel_bg: Color.rgb(33, 9, 18), panel_alt: Color.rgb(47, 14, 27),
            panel_border: Color.rgb(105, 29, 54), row_bg: Color.rgb(39, 11, 22), row_sel_bg: Color.rgb(69, 19, 38),
            row_sel_border: Color.rgb(255, 107, 148), accent: Color.rgb(255, 71, 126), accent_bright: Color.rgb(255, 133, 169),
            gold: col_gold, gold_bright: col_gold_bright, green: col_green, red: col_red,
            text_primary: Color.rgb(255, 241, 245), text_muted: Color.rgb(184, 122, 141), footer_bg: Color.rgb(20, 5, 11),
        }
        Stealth => {
            bg: Color.rgb(13, 15, 20), header_bg: Color.rgb(22, 26, 36), header_border: Color.rgb(58, 67, 88),
            ticker_bg: Color.rgb(8, 10, 14), panel_bg: Color.rgb(18, 22, 31), panel_alt: Color.rgb(27, 32, 46),
            panel_border: Color.rgb(49, 57, 77), row_bg: Color.rgb(22, 27, 38), row_sel_bg: Color.rgb(38, 47, 66),
            row_sel_border: Color.rgb(143, 179, 255), accent: Color.rgb(109, 156, 255), accent_bright: Color.rgb(163, 192, 255),
            gold: col_gold, gold_bright: col_gold_bright, green: col_green, red: col_red,
            text_primary: Color.rgb(244, 246, 251), text_muted: Color.rgb(136, 147, 171), footer_bg: Color.rgb(9, 11, 16),
        }
        Forest => {
            bg: Color.rgb(9, 23, 11), header_bg: Color.rgb(16, 40, 19), header_border: Color.rgb(44, 107, 52),
            ticker_bg: Color.rgb(6, 16, 7), panel_bg: Color.rgb(13, 32, 15), panel_alt: Color.rgb(20, 48, 23),
            panel_border: Color.rgb(38, 89, 45), row_bg: Color.rgb(16, 38, 19), row_sel_bg: Color.rgb(28, 69, 33),
            row_sel_border: Color.rgb(90, 232, 107), accent: Color.rgb(56, 217, 85), accent_bright: Color.rgb(120, 240, 140),
            gold: col_gold, gold_bright: col_gold_bright, green: col_green, red: col_red,
            text_primary: Color.rgb(240, 253, 241), text_muted: Color.rgb(128, 176, 133), footer_bg: Color.rgb(7, 18, 8),
        }
        Purple => {
            bg: Color.rgb(18, 10, 33), header_bg: Color.rgb(30, 17, 54), header_border: Color.rgb(92, 51, 166),
            ticker_bg: Color.rgb(11, 6, 20), panel_bg: Color.rgb(23, 13, 43), panel_alt: Color.rgb(35, 20, 64),
            panel_border: Color.rgb(76, 41, 138), row_bg: Color.rgb(27, 16, 51), row_sel_bg: Color.rgb(50, 28, 92),
            row_sel_border: Color.rgb(184, 107, 255), accent: Color.rgb(158, 84, 255), accent_bright: Color.rgb(202, 160, 255),
            gold: col_gold, gold_bright: col_gold_bright, green: col_green, red: col_red,
            text_primary: Color.rgb(247, 242, 255), text_muted: Color.rgb(155, 133, 191), footer_bg: Color.rgb(13, 7, 25),
        }
    }

# Rendering

append_button_cap : List(Canvas.Draw), F32, F32, Str, U32 -> List(Canvas.Draw)
append_button_cap = |acc, x, y, ch, col| {
    a1 = List.append(acc, Canvas.rect(x + 1.0, y, 9.0, 9.0, col_cap_rim))
    a2 = List.append(a1, Canvas.rect(x, y + 1.0, 11.0, 7.0, col_cap_rim))
    a3 = List.append(a2, Canvas.rect(x + 1.0, y + 1.0, 9.0, 7.0, col_cap_fill))
    List.append(a3, Canvas.text(ch, x + 3.0, y + 1.0, col, Left, 1))
}

append_candles_loop : List(Canvas.Draw), Palette, F32, F32, F32, F32, List(F32), U64 -> List(Canvas.Draw)
append_candles_loop = |acc, pal, x0, y0, slot_w, h, candles, idx|
    match List.get(candles, idx) {
        Err(_) => acc
        Ok(prev_v) => {
            cur_v =
                match List.get(candles, idx + 1) {
                    Ok(v) => v
                    Err(_) => 0.6
                }
            cx = x0 + idx.to_u32_wrap().to_f32() * slot_w + 2.0
            cw = max_f32(3.0, slot_w - 4.0)
            top_v = max_f32(prev_v, cur_v)
            bot_v = min_f32(prev_v, cur_v)
            cy = y0 + h * (1.0 - top_v)
            ch = max_f32(6.0, h * (top_v - bot_v) + 10.0)
            col = if cur_v >= prev_v { pal.green } else { pal.red }
            append_candles_loop(List.append(acc, Canvas.rect(cx, cy, cw, ch, col)), pal, x0, y0, slot_w, h, candles, idx + 1)
        }
    }

append_candles_bg : List(Canvas.Draw), Palette, F32, F32, F32, F32, List(F32) -> List(Canvas.Draw)
append_candles_bg = |acc, pal, x0, y0, w, h, candles| {
    cnt = List.len(candles)
    slot_w = w / (if cnt == 0 { 1.0 } else { cnt.to_u32_wrap().to_f32() })
    a1 = List.append(acc, Canvas.alpha(0.22))
    a2 = append_candles_loop(a1, pal, x0, y0, slot_w, h, candles, 0)
    List.append(a2, Canvas.alpha(1.0))
}

title_orbit_sprite : I32 -> Str
title_orbit_sprite = |i|
    if i == 0 {
        "gen_cursor"
    } else if i == 1 {
        "gen_pizza"
    } else if i == 2 {
        "gen_gpu"
    } else if i == 3 {
        "gen_volcano"
    } else if i == 4 {
        "gen_laser"
    } else if i == 5 {
        "gen_lambo"
    } else if i == 6 {
        "rocket"
    } else {
        "gen_ghost"
    }

append_title_orbits : List(Canvas.Draw), F32, I32 -> List(Canvas.Draw)
append_title_orbits = |acc, t, i|
    if i >= 8 {
        acc
    } else {
        ang = t * 0.8 + i.to_f32() * (2.0 * pi / 8.0)
        ox = 192.0 + ang.cos() * 64.0 * 1.55
        oy = 126.0 + ang.sin() * 64.0 * 0.65
        append_title_orbits(List.append(acc, Canvas.sprite(title_orbit_sprite(i), ox, oy, Center, False, False, 1.4)), t, i + 1)
    }

render_title : Palette, Model -> List(Canvas.Draw)
render_title = |pal, m| {
    bob = (m.time * 3.2).sin() * 4.5
    coin_scale = 2.65 + (m.time * 4.0).sin() * 0.12
    cta_pulse = if (round_i32(m.time * 2.8) % 2) == 0 { pal.gold_bright } else { pal.text_primary }

    d0 = [Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.bg)]
    d1 = append_candles_bg(d0, pal, 0.0, 0.0, 384.0, 240.0, m.candles)
    d2 = List.concat(d1, [
        Canvas.alpha(0.18),
        Canvas.circle(192.0, 126.0, 54.0, pal.gold, True),
        Canvas.alpha(1.0),
    ])
    d3 = append_title_orbits(d2, m.time, 0)
    d4 = List.concat(d3, [
        Canvas.sprite("btc_coin", 192.0, 124.0 + bob, Center, False, False, coin_scale),
        Canvas.rect(0.0, 0.0, 384.0, 44.0, pal.header_bg),
        Canvas.rect(0.0, 44.0, 384.0, 2.0, pal.gold),
        Canvas.text("HODL CLICKER", 192.0, 8.0, pal.gold_bright, Center, 3),
        Canvas.text("NUMBER GO UP SIMULATOR", 192.0, 33.0, pal.accent_bright, Center, 1),
        Canvas.rect(42.0, 184.0, 300.0, 22.0, pal.panel_bg),
        Canvas.rect(42.0, 184.0, 300.0, 1.0, pal.gold),
        Canvas.rect(42.0, 205.0, 300.0, 1.0, pal.gold),
    ])
    d5 = append_button_cap(d4, 118.0, 190.0, "A", col_btn_a)
    List.concat(d5, [
        Canvas.text("START MINING", 135.0, 191.0, cta_pulse, Left, 1),
        Canvas.text("1 BTC = 1 BTC   *   NOT FINANCIAL ADVICE", 192.0, 218.0, pal.text_muted, Center, 1),
    ])
}

collect_owned_sprites : Model, U64, List(Str) -> List(Str)
collect_owned_sprites = |m, idx, acc|
    match List.get(generators, idx) {
        Err(_) => acc
        Ok(g) =>
            if owned_count(g.id, m) > 0 {
                collect_owned_sprites(m, idx + 1, List.append(acc, g.sprite))
            } else {
                collect_owned_sprites(m, idx + 1, acc)
            }
    }

append_owned_orbits : List(Canvas.Draw), List(Str), F32, F32, U64 -> List(Canvas.Draw)
append_owned_orbits = |acc, sprites, t, coin_x, idx|
    match List.get(sprites, idx) {
        Err(_) => acc
        Ok(sp) => {
            cnt = List.len(sprites)
            denom = if cnt == 0 { 1.0 } else { cnt.to_u32_wrap().to_f32() }
            ang = t * 0.95 + idx.to_u32_wrap().to_f32() * (2.0 * pi / denom)
            ox = coin_x + ang.cos() * 56.0
            oy = 132.0 + ang.sin() * 44.0
            append_owned_orbits(List.append(acc, Canvas.sprite(sp, ox, oy, Center, False, False, 1.15)), sprites, t, coin_x, idx + 1)
        }
    }

append_sparks : List(Canvas.Draw), List(Spark), U64 -> List(Canvas.Draw)
append_sparks = |acc, items, idx|
    match List.get(items, idx) {
        Ok(sp) => append_sparks(List.append(acc, Canvas.rect(sp.x, sp.y, 3.0, 3.0, sp.color)), items, idx + 1)
        Err(_) => acc
    }

append_floaters : List(Canvas.Draw), List(FloatText), U64 -> List(Canvas.Draw)
append_floaters = |acc, items, idx|
    match List.get(items, idx) {
        Ok(fl) => append_floaters(List.append(acc, Canvas.text(fl.text, fl.x, fl.y, fl.color, Center, 1)), items, idx + 1)
        Err(_) => acc
    }

append_tab : List(Canvas.Draw), Palette, F32, F32, Str, Bool, Bool -> List(Canvas.Draw)
append_tab = |acc, pal, x, w, label, active, alert| {
    bg = if active { pal.row_sel_bg } else { pal.panel_bg }
    bdr = if active { pal.gold_bright } else { pal.panel_border }
    t_col = if active { pal.gold_bright } else if alert { pal.green } else { pal.text_muted }
    List.concat(acc, [
        Canvas.rect(x, 32.0, w, 15.0, bg),
        Canvas.rect(x, 32.0, w, 1.0, bdr),
        Canvas.rect(x, 46.0, w, 1.0, bdr),
        Canvas.rect(x, 32.0, 1.0, 15.0, bdr),
        Canvas.rect(x + w - 1.0, 32.0, 1.0, 15.0, bdr),
        Canvas.text(label, x + w / 2.0, 36.0, t_col, Center, 1),
    ])
}

append_miner_rows : List(Canvas.Draw), Palette, Model, List(GeneratorDef), I32, I32, I32 -> List(Canvas.Draw)
append_miner_rows = |acc, pal, m, vis, start_idx, cur, slot|
    if slot >= 4 {
        acc
    } else {
        abs_idx = start_idx + slot
        match List.get(vis, abs_idx.to_u64_wrap()) {
            Err(_) => acc
            Ok(gen) => {
                is_sel = abs_idx == cur
                y = 60.0 + slot.to_f32() * 34.0
                owned = owned_count(gen.id, m)
                bq = buy_quantity_for(gen, m)
                can_afford = m.btc >= bq.cost
                each_cps = generator_cps(gen, m)
                row_bg = if is_sel { pal.row_sel_bg } else { pal.row_bg }
                bdr = if is_sel { if can_afford { pal.gold_bright } else { pal.row_sel_border } } else { pal.panel_border }
                name_col = if can_afford { pal.gold_bright } else if owned > 0 { pal.text_primary } else { pal.text_muted }
                cost_col = if can_afford { pal.green } else { pal.red }
                qty_prefix = if bq.qty > 1 { "X${I32.to_str(bq.qty)} " } else { "" }
                cost_str = "${qty_prefix}${format_btc(bq.cost)} BTC"
                cps_str = "+${format_rate(each_cps)}/S"

                a1 = List.concat(acc, [
                    Canvas.rect(185.0, y, 195.0, 31.0, row_bg),
                    Canvas.rect(185.0, y, 195.0, 1.0, bdr),
                    Canvas.rect(185.0, y + 30.0, 195.0, 1.0, bdr),
                    Canvas.rect(185.0, y, 1.0, 31.0, bdr),
                    Canvas.rect(379.0, y, 1.0, 31.0, bdr),
                    Canvas.sprite(gen.sprite, 197.0, y + 15.0, Center, False, False, 1.6),
                    Canvas.text(gen.name, 210.0, y + 5.0, name_col, Left, 1),
                    Canvas.text("X${I32.to_str(owned)}", 375.0, y + 5.0, pal.accent_bright, Right, 1),
                    Canvas.text(cost_str, 210.0, y + 18.0, cost_col, Left, 1),
                    Canvas.text(cps_str, 375.0, y + 18.0, pal.text_muted, Right, 1),
                ])
                a2 =
                    if is_sel and can_afford {
                        b1 = List.append(a1, Canvas.rect(308.0, y + 3.0, 36.0, 11.0, pal.green))
                        b2 = append_button_cap(b1, 310.0, y + 4.0, "B", col_btn_b)
                        List.append(b2, Canvas.text("BUY", 323.0, y + 5.0, col_buy_ink, Left, 1))
                    } else {
                        a1
                    }
                append_miner_rows(a2, pal, m, vis, start_idx, cur, slot + 1)
            }
        }
    }

append_upgrade_rows : List(Canvas.Draw), Palette, Model, List(UpgradeDef), I32, I32, I32 -> List(Canvas.Draw)
append_upgrade_rows = |acc, pal, m, avail, start_idx, cur, slot|
    if slot >= 4 {
        acc
    } else {
        abs_idx = start_idx + slot
        match List.get(avail, abs_idx.to_u64_wrap()) {
            Err(_) => acc
            Ok(upg) => {
                is_sel = abs_idx == cur
                y = 60.0 + slot.to_f32() * 34.0
                can_afford = m.btc >= upg.cost
                row_bg = if is_sel { pal.row_sel_bg } else { pal.row_bg }
                bdr = if is_sel { if can_afford { pal.gold_bright } else { pal.row_sel_border } } else { pal.panel_border }
                cost_col = if can_afford { pal.green } else { pal.red }

                a1 = List.concat(acc, [
                    Canvas.rect(185.0, y, 195.0, 31.0, row_bg),
                    Canvas.rect(185.0, y, 195.0, 1.0, bdr),
                    Canvas.rect(185.0, y + 30.0, 195.0, 1.0, bdr),
                    Canvas.rect(185.0, y, 1.0, 31.0, bdr),
                    Canvas.rect(379.0, y, 1.0, 31.0, bdr),
                    Canvas.sprite(upg.sprite, 197.0, y + 15.0, Center, False, False, 1.5),
                    Canvas.text(upg.name, 210.0, y + 5.0, pal.gold_bright, Left, 1),
                    Canvas.text(upg.desc, 210.0, y + 18.0, pal.accent_bright, Left, 1),
                    Canvas.text(format_btc(upg.cost), 375.0, y + 5.0, cost_col, Right, 1),
                ])
                a2 =
                    if is_sel and can_afford {
                        b1 = List.append(a1, Canvas.rect(337.0, y + 16.0, 38.0, 11.0, pal.green))
                        b2 = append_button_cap(b1, 339.0, y + 17.0, "B", col_btn_b)
                        List.append(b2, Canvas.text("GET", 352.0, y + 18.0, col_buy_ink, Left, 1))
                    } else {
                        a1
                    }
                append_upgrade_rows(a2, pal, m, avail, start_idx, cur, slot + 1)
            }
        }
    }

append_trophy_rows : List(Canvas.Draw), Palette, Model, I32, I32, I32 -> List(Canvas.Draw)
append_trophy_rows = |acc, pal, m, start_idx, cur, slot|
    if slot >= 3 {
        acc
    } else {
        abs_idx = start_idx + slot
        match List.get(trophies, abs_idx.to_u64_wrap()) {
            Err(_) => acc
            Ok(tr) => {
                is_sel = abs_idx == cur
                unlocked = has_bit(m.unlocked_trophies, tr.id)
                y = 134.0 + slot.to_f32() * 29.0
                bg = if is_sel { pal.row_sel_bg } else { pal.row_bg }
                bdr = if is_sel { pal.row_sel_border } else { pal.panel_border }
                sp = if unlocked { "trophy_gold" } else { "trophy_lock" }
                name_col = if unlocked { pal.gold_bright } else { pal.text_muted }
                a1 = List.concat(acc, [
                    Canvas.rect(185.0, y, 195.0, 26.0, bg),
                    Canvas.rect(185.0, y, 195.0, 1.0, bdr),
                    Canvas.rect(185.0, y + 25.0, 195.0, 1.0, bdr),
                    Canvas.sprite(sp, 197.0, y + 13.0, Center, False, False, 1.4),
                    Canvas.text(tr.name, 209.0, y + 4.0, name_col, Left, 1),
                    Canvas.text(tr.subtitle, 209.0, y + 15.0, pal.text_muted, Left, 1),
                ])
                append_trophy_rows(a1, pal, m, start_idx, cur, slot + 1)
            }
        }
    }

render_playing : Palette, Model -> List(Canvas.Draw)
render_playing = |pal, m| {
    cps = total_cps(m)
    c_pow = click_power(m)

    # Header
    fork_lbl = if m.fork_chips > 0 { "CHIPS:${I32.to_str(m.fork_chips)}  " } else { "" }
    rate_txt = "${fork_lbl}${format_rate(cps)} BTC/S"
    bgm_tag = if m.music_on { "BGM:ON" } else { "BGM:OFF" }

    d0 = [
        Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.bg),
        Canvas.rect(0.0, 0.0, 384.0, 18.0, pal.header_bg),
        Canvas.rect(0.0, 18.0, 384.0, 1.0, pal.header_border),
    ]
    d1 =
        match m.buff {
            SomeBuff(b) => {
                secs = "${I32.to_str(ceil_i32(b.remaining))}S"
                List.concat(d0, [
                    Canvas.rect(4.0, 2.0, 172.0, 15.0, pal.panel_alt),
                    Canvas.rect(4.0, 2.0, 172.0, 1.0, pal.green),
                    Canvas.rect(4.0, 16.0, 172.0, 1.0, pal.green),
                    Canvas.sprite("rocket", 12.0, 9.0, Center, False, False, 1.0),
                    Canvas.text("${b.label} ${secs}", 22.0, 6.0, pal.green, Left, 1),
                ])
            }
            NoBuff =>
                List.concat(d0, [
                    Canvas.sprite("btc_mini", 10.0, 9.0, Center, False, False, 1.2),
                    Canvas.text("HODL CLICKER", 20.0, 6.0, pal.gold_bright, Left, 1),
                ])
        }
    d2 = List.concat(d1, [
        Canvas.text(rate_txt, 330.0, 6.0, pal.accent_bright, Right, 1),
        Canvas.text(bgm_tag, 380.0, 6.0, pal.text_muted, Right, 1),
    ])

    # Ticker
    headlines = news_for_cps(cps)
    hlen = List.len(headlines)
    h_idx = if hlen == 0 { 0.U64 } else { m.ticker_idx.to_u64_wrap() % hlen }
    cur_hl =
        match List.get(headlines, h_idx) {
            Ok(s) => s
            Err(_) => "NEWS: 1 BTC = 1 BTC"
        }
    d3 = List.concat(d2, [
        Canvas.rect(0.0, 19.0, 384.0, 11.0, pal.ticker_bg),
        Canvas.rect(0.0, 30.0, 384.0, 1.0, pal.panel_border),
        Canvas.text(cur_hl, 386.0 - m.ticker_scroll, 21.0, pal.gold, Left, 1),
    ])

    # Left pane
    d4 = append_candles_bg(d3, pal, 0.0, 31.0, 180.0, 194.0, m.candles)
    btc_text = "${format_btc(m.btc)} BTC"
    btc_scale = if List.len(Str.to_utf8(btc_text)) <= 11 { 2.U32 } else { 1.U32 }
    btc_y = if btc_scale > 1 { 37.0 } else { 41.0 }
    sub_line = "+${format_rate(cps)}/S  +${format_btc(c_pow)}/TAP"
    bob = (m.time * 3.0).sin() * 3.0
    coin_scale = 2.35 + m.coin_squish * 0.42
    coin_x = 90.0
    coin_y = 132.0 + bob
    aura_col =
        match m.buff {
            NoBuff => pal.gold
            SomeBuff(b) =>
                match b.kind {
                    BuffPumpClick => pal.red
                    BuffBullRun => pal.green
                    _ => pal.accent_bright
                }
        }
    d5 = List.concat(d4, [
        Canvas.rect(4.0, 33.0, 172.0, 34.0, pal.panel_bg),
        Canvas.rect(4.0, 33.0, 172.0, 1.0, pal.panel_border),
        Canvas.rect(4.0, 66.0, 172.0, 1.0, pal.panel_border),
        Canvas.text(btc_text, 90.0, btc_y, pal.gold_bright, Center, btc_scale),
        Canvas.text(sub_line, 90.0, 56.0, pal.text_muted, Center, 1),
        Canvas.alpha(0.18),
        Canvas.circle(coin_x, 132.0, 42.0, aura_col, True),
        Canvas.alpha(0.35),
        Canvas.circle(coin_x, 132.0, 46.0, aura_col, False),
        Canvas.alpha(1.0),
    ])
    owned_sprites = collect_owned_sprites(m, 0, [])
    d6 = append_owned_orbits(d5, owned_sprites, m.time, coin_x, 0)
    d7 = List.append(d6, Canvas.sprite("btc_coin", coin_x, coin_y, Center, False, m.coin_flash > 0.1, coin_scale))
    d8 = append_sparks(d7, m.sparks, 0)
    d9 = append_floaters(d8, m.floaters, 0)

    # Golden meme overlay
    d10 =
        match m.golden_meme {
            NoMeme => d9
            SomeMeme(gm) => {
                pulse = 1.3 + (m.time * 12.0).sin() * 0.18
                pct = clamp_f32(0.0, 1.0, gm.remaining / max_f32(0.1, gm.duration))
                gx = gm.x
                gy = gm.y + (m.time * 5.0).sin() * 4.0
                g1 = List.concat(d9, [
                    Canvas.alpha(0.32),
                    Canvas.circle(gx, gy, 18.0, pal.gold_bright, True),
                    Canvas.alpha(1.0),
                    Canvas.sprite("golden_meme", gx, gy, Center, False, False, pulse),
                    Canvas.rect(gx - 31.0, gy + 12.0, 62.0, 14.0, col_dark_ink),
                    Canvas.rect(gx - 31.0, gy + 12.0, 62.0, 1.0, pal.gold_bright),
                    Canvas.rect(gx - 30.0, gy + 24.0, 60.0 * pct, 2.0, pal.green),
                ])
                g2 = append_button_cap(g1, round_i32(gx - 26.0).to_f32(), round_i32(gy + 14.0).to_f32(), "X", col_btn_x)
                List.append(g2, Canvas.text("CATCH!", gx - 12.0, gy + 15.0, pal.gold_bright, Left, 1))
            }
        }

    # FOMO meter + MINE badge
    fomo_col = if m.fomo_heat >= 0.85 { pal.red } else if m.fomo_heat >= 0.5 { pal.gold_bright } else { pal.accent }
    fomo_lbl = if m.fomo_heat >= 0.85 { "MEGA FOMO 3X!" } else if m.fomo_heat >= 0.5 { "FOMO BOOST 2X!" } else { "FOMO METER" }
    mine_pressed = m.pad.a or m.pad.y
    mine_bg = if mine_pressed { pal.gold } else { pal.panel_alt }
    mine_txt = if mine_pressed { col_dark_ink } else { pal.gold_bright }
    d11 = List.concat(d10, [
        Canvas.rect(12.0, 189.0, 156.0, 12.0, pal.panel_bg),
        Canvas.rect(12.0, 189.0, 156.0, 1.0, pal.panel_border),
        Canvas.rect(13.0, 190.0, 154.0 * m.fomo_heat, 10.0, fomo_col),
        Canvas.text(fomo_lbl, 90.0, 192.0, pal.text_primary, Center, 1),
        Canvas.rect(12.0, 204.0, 156.0, 17.0, mine_bg),
        Canvas.rect(12.0, 204.0, 156.0, 1.0, pal.gold_bright),
        Canvas.rect(12.0, 220.0, 156.0, 1.0, pal.gold_bright),
        Canvas.rect(12.0, 204.0, 1.0, 17.0, pal.gold_bright),
        Canvas.rect(167.0, 204.0, 1.0, 17.0, pal.gold_bright),
    ])
    d12 = append_button_cap(d11, 24.0, 208.0, "A", col_btn_a)
    d13 = append_button_cap(d12, 38.0, 208.0, "Y", col_btn_y)
    d14 = List.append(d13, Canvas.text("MINE BITCOIN!", 54.0, 209.0, mine_txt, Left, 1))

    # Right pane
    avail_upgs = available_upgrades(m)
    upg_ready = count_affordable_upgrades(avail_upgs, m.btc, 0, 0)
    upg_lbl = if upg_ready > 0 { "UPGR(${I32.to_str(upg_ready)})" } else { "UPGR" }
    pending_chips = pending_fork_chips(m)
    fork_tab_lbl = if pending_chips > 0 { "FORK!" } else { "FORK" }

    d15 = List.append(d14, Canvas.rect(182.0, 31.0, 202.0, 194.0, pal.panel_bg))
    d16 = append_tab(d15, pal, 184.0, 64.0, "MINERS", m.tab == TabMiners, False)
    d17 = append_tab(d16, pal, 250.0, 66.0, upg_lbl, m.tab == TabUpgrades, upg_ready > 0)
    d18 = append_tab(d17, pal, 318.0, 63.0, fork_tab_lbl, m.tab == TabFork, pending_chips > 0)

    d19 =
        match m.tab {
            TabMiners => {
                vis = visible_generators(m)
                tv = List.len(vis).to_i32_wrap()
                cur = clamp_i32(0, if tv > 0 { tv - 1 } else { 0 }, m.miner_cursor)
                start_idx = clamp_i32(0, if tv > 4 { tv - 4 } else { 0 }, cur - 1)
                mode_lbl =
                    match m.buy_mode {
                        Buy1 => "QTY:X1"
                        Buy10 => "QTY:X10"
                        BuyMax => "QTY:MAX"
                    }
                blurb =
                    match List.get(vis, cur.to_u64_wrap()) {
                        Ok(g) => g.blurb
                        Err(_) => "BUY RIGS TO AUTO-MINE BTC!"
                    }
                m1 = List.concat(d18, [
                    Canvas.text("RIGS ${I32.to_str(cur + 1)}/${I32.to_str(tv)}", 186.0, 50.0, pal.text_muted, Left, 1),
                    Canvas.text("${mode_lbl} [SEL]", 379.0, 50.0, pal.accent_bright, Right, 1),
                ])
                m2 = append_miner_rows(m1, pal, m, vis, start_idx, cur, 0)
                List.concat(m2, [
                    Canvas.rect(185.0, 198.0, 195.0, 23.0, pal.panel_alt),
                    Canvas.rect(185.0, 198.0, 195.0, 1.0, pal.panel_border),
                    Canvas.text(blurb, 282.0, 206.0, pal.text_primary, Center, 1),
                ])
            }
            TabUpgrades => {
                ta = List.len(avail_upgs).to_i32_wrap()
                bought_cnt = count_bits(m.bought_upgrades, 0)
                u1 = List.append(d18, Canvas.text("BOUGHT ${I32.to_str(bought_cnt)}/18", 186.0, 50.0, pal.text_muted, Left, 1))
                u2 = append_button_cap(u1, 345.0, 48.0, "B", col_btn_b)
                u3 = List.append(u2, Canvas.text("BUY", 359.0, 50.0, pal.gold_bright, Left, 1))
                if ta == 0 {
                    List.concat(u3, [
                        Canvas.rect(188.0, 86.0, 189.0, 68.0, pal.panel_alt),
                        Canvas.rect(188.0, 86.0, 189.0, 1.0, pal.panel_border),
                        Canvas.text("NO UPGRADES READY!", 282.0, 104.0, pal.gold_bright, Center, 1),
                        Canvas.text("CLICK MORE & BUY RIGS", 282.0, 122.0, pal.text_muted, Center, 1),
                        Canvas.text("TO UNLOCK MEME TECH!", 282.0, 134.0, pal.text_muted, Center, 1),
                    ])
                } else {
                    cur = clamp_i32(0, ta - 1, m.upgrade_cursor)
                    start_idx = clamp_i32(0, if ta > 4 { ta - 4 } else { 0 }, cur - 1)
                    blurb =
                        match List.get(avail_upgs, cur.to_u64_wrap()) {
                            Ok(u) => u.blurb
                            Err(_) => ""
                        }
                    u4 = append_upgrade_rows(u3, pal, m, avail_upgs, start_idx, cur, 0)
                    List.concat(u4, [
                        Canvas.rect(185.0, 198.0, 195.0, 23.0, pal.panel_alt),
                        Canvas.rect(185.0, 198.0, 195.0, 1.0, pal.panel_border),
                        Canvas.text(blurb, 282.0, 206.0, pal.text_primary, Center, 1),
                    ])
                }
            }
            TabFork => {
                cname = chain_name_for_forks(m.fork_count)
                tr_cnt = count_bits(m.unlocked_trophies, 0)
                milk_pct = tr_cnt * 4
                fork_bg = if m.fork_confirm_timer > 0.0 { pal.red } else if pending_chips > 0 { pal.green } else { pal.row_bg }
                fork_txt =
                    if m.fork_confirm_timer > 0.0 {
                        "[B] CONFIRM HARD FORK!"
                    } else if pending_chips > 0 {
                        "[B] HARD FORK (+${I32.to_str(pending_chips)} CHIPS)"
                    } else {
                        "FORK AT 100K LIFETIME BTC"
                    }
                fork_col = if pending_chips > 0 { col_buy_ink } else { pal.text_muted }
                cur = clamp_i32(0, 11, m.trophy_cursor)
                start_idx = clamp_i32(0, 9, cur - 1)

                f1 = List.concat(d18, [
                    Canvas.rect(185.0, 50.0, 195.0, 66.0, pal.panel_alt),
                    Canvas.rect(185.0, 50.0, 195.0, 1.0, pal.gold),
                    Canvas.rect(185.0, 115.0, 195.0, 1.0, pal.gold),
                    Canvas.text(cname, 282.0, 54.0, pal.gold_bright, Center, 1),
                    Canvas.text("LIFE: ${format_btc(m.lifetime_btc)} BTC", 190.0, 66.0, pal.text_primary, Left, 1),
                    Canvas.text("TAPS: ${I32.to_str(m.total_clicks)}", 375.0, 66.0, pal.accent_bright, Right, 1),
                    Canvas.text("CHIPS: ${I32.to_str(m.fork_chips)} (+${I32.to_str(m.fork_chips * 25)}%)", 190.0, 78.0, pal.text_primary, Left, 1),
                    Canvas.text("MILK: +${I32.to_str(milk_pct)}%", 375.0, 78.0, pal.gold_bright, Right, 1),
                    Canvas.text("MEMES CAUGHT: ${I32.to_str(m.memes_caught)}", 190.0, 90.0, pal.text_muted, Left, 1),
                    Canvas.rect(190.0, 100.0, 185.0, 13.0, fork_bg),
                    Canvas.text(fork_txt, 282.0, 103.0, fork_col, Center, 1),
                    Canvas.text("TROPHIES ${I32.to_str(tr_cnt)}/12", 186.0, 122.0, pal.gold_bright, Left, 1),
                    Canvas.text("[UP/DN] SCROLL", 379.0, 122.0, pal.text_muted, Right, 1),
                ])
                append_trophy_rows(f1, pal, m, start_idx, cur, 0)
            }
        }

    # Divider + Footer
    d20 = List.append(d19, Canvas.rect(180.0, 31.0, 2.0, 194.0, pal.panel_border))
    d21 =
        match m.toast {
            SomeToast(t) => {
                combined = "${t.title} - ${t.subtitle}"
                line = if List.len(Str.to_utf8(combined)) <= 62 { combined } else { t.title }
                List.concat(d20, [
                    Canvas.rect(0.0, 224.0, 384.0, 16.0, Color.rgb(24, 13, 46)),
                    Canvas.rect(0.0, 224.0, 384.0, 1.0, t.color),
                    Canvas.text(line, 192.0, 229.0, t.color, Center, 1),
                ])
            }
            NoToast => {
                f1 = List.concat(d20, [
                    Canvas.rect(0.0, 224.0, 384.0, 16.0, pal.footer_bg),
                    Canvas.rect(0.0, 224.0, 384.0, 1.0, pal.panel_border),
                ])
                f2 = append_button_cap(f1, 6.0, 227.0, "A", col_btn_a)
                f3 = append_button_cap(f2, 18.0, 227.0, "Y", col_btn_y)
                f4 = List.append(f3, Canvas.text("MINE", 31.0, 229.0, pal.text_muted, Left, 1))
                f5 = append_button_cap(f4, 60.0, 227.0, "B", col_btn_b)
                f6 = List.append(f5, Canvas.text("BUY", 73.0, 229.0, pal.text_muted, Left, 1))
                f7 = append_button_cap(f6, 96.0, 227.0, "X", col_btn_x)
                List.append(f7, Canvas.text("MEME  [L/R]TAB [SEL]QTY [ST]BGM", 109.0, 229.0, pal.text_muted, Left, 1))
            }
        }

    # Fake Rug Pull Overlay
    if m.fake_rug_timer > 0.0 {
        List.concat(d21, [
            Canvas.alpha(0.45),
            Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.red),
            Canvas.alpha(1.0),
            Canvas.rect(26.0, 94.0, 332.0, 42.0, Color.rgb(36, 4, 10)),
            Canvas.rect(26.0, 94.0, 332.0, 2.0, pal.red),
            Canvas.rect(26.0, 134.0, 332.0, 2.0, pal.red),
            Canvas.text("RUG PULL DETECTED!!", 192.0, 103.0, pal.red, Center, 2),
            Canvas.text("...JK! DIAMOND HANDS BUY THE DIP!", 192.0, 122.0, pal.gold_bright, Center, 1),
        ])
    } else {
        d21
    }
}

render : Model -> List(Canvas.Draw)
render = |m| {
    pal = palette_for(m.theme)
    match m.phase {
        Title => render_title(pal, m)
        Playing => render_playing(pal, m)
    }
}
