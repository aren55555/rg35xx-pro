app [game] { gb: platform "../../../platforms/gaymboiii-roc/main.roc" }

import gb.Audio
import gb.Canvas
import gb.Color
import gb.Input
import gb.Save
import gb.Sprite

# GAYMBOIII PI-CRAFT (Roc wasm-canvas-v1)
# Hands-on adventure teaching kids what Pi is (3 widths + a tiny bit = 3.14):
#   - Chapter 1: ROLL & MEASURE (Cookie, Bike Wheel, Giant Pizza -> all land at 3.14 widths!)
#   - Chapter 2: CHOP THE BOX (4 -> 8 -> 16 -> 32 -> 64 sides -> 4.00 shrinks to 3.14!)
#   - Chapter 3: RIBBON SHOP (Cake, Koi Pond, and custom stretchy rope for Giant Ferris Wheel!)
#   - Finale: CIRCLE MASTER BADGE!

pi : F32
pi = 3.14159265

# Cozy Retro Palette

col_ink : U32
col_ink = Color.rgb(27, 38, 32)

col_dark_olive : U32
col_dark_olive = Color.rgb(41, 61, 48)

col_mid_olive : U32
col_mid_olive = Color.rgb(77, 110, 76)

col_sage : U32
col_sage = Color.rgb(136, 173, 123)

col_cream : U32
col_cream = Color.rgb(244, 238, 215)

col_cream_dark : U32
col_cream_dark = Color.rgb(223, 213, 180)

col_highlight : U32
col_highlight = Color.rgb(255, 253, 240)

col_gold : U32
col_gold = Color.rgb(244, 200, 66)

col_gold_bright : U32
col_gold_bright = Color.rgb(255, 245, 168)

col_amber : U32
col_amber = Color.rgb(217, 137, 50)

col_wood_dark : U32
col_wood_dark = Color.rgb(110, 68, 39)

col_wood_light : U32
col_wood_light = Color.rgb(184, 126, 75)

col_terracotta : U32
col_terracotta = Color.rgb(212, 90, 74)

col_teal : U32
col_teal = Color.rgb(74, 181, 173)

col_teal_bright : U32
col_teal_bright = Color.rgb(142, 240, 232)

col_berry : U32
col_berry = Color.rgb(184, 62, 82)

col_btn_a : U32
col_btn_a = Color.rgb(255, 86, 86)

col_btn_b : U32
col_btn_b = Color.rgb(255, 224, 68)

col_cap_fill : U32
col_cap_fill = Color.rgb(18, 19, 24)

col_cap_rim : U32
col_cap_rim = Color.rgb(94, 98, 112)

col_over : U32
col_over = Color.rgb(217, 85, 101)

col_sand : U32
col_sand = Color.rgb(230, 219, 185)

# Audio Bank (5 cozy chiptune songs + 12 bespoke SFX cues)

audio_bank : Audio.Bank
audio_bank = Audio.full_bank({
    songs: [
        Audio.song(
            "workshop",
            108,
            [
                48, 0, 55, 0, 48, 0, 55, 0,
                45, 0, 52, 0, 45, 0, 52, 0,
                41, 0, 48, 0, 43, 0, 50, 0,
                48, 0, 55, 0, 48, 0, 0, 0,
            ],
            [
                72, 0, 76, 0, 79, 0, 76, 0,
                74, 0, 72, 0, 69, 0, 0, 0,
                77, 0, 76, 0, 74, 0, 71, 0,
                72, 0, 76, 0, 79, 0, 0, 0,
            ],
            0,
        ),
        Audio.song(
            "wheel",
            118,
            [
                50, 0, 57, 0, 50, 0, 57, 0,
                48, 0, 55, 0, 48, 0, 55, 0,
                45, 0, 52, 0, 48, 0, 55, 0,
                50, 0, 57, 0, 50, 0, 52, 0,
            ],
            [
                74, 0, 76, 79, 81, 0, 79, 0,
                76, 0, 74, 0, 72, 0, 0, 0,
                69, 0, 72, 74, 76, 0, 79, 0,
                76, 0, 74, 0, 74, 0, 0, 0,
            ],
            4,
        ),
        Audio.song(
            "pie",
            124,
            [
                43, 0, 50, 0, 47, 0, 50, 0,
                48, 0, 55, 0, 48, 0, 55, 0,
                45, 0, 52, 0, 50, 0, 57, 0,
                43, 0, 50, 0, 43, 0, 0, 0,
            ],
            [
                71, 74, 79, 0, 78, 79, 81, 0,
                79, 76, 72, 0, 74, 0, 76, 0,
                74, 71, 69, 0, 71, 74, 76, 0,
                74, 0, 71, 0, 67, 0, 0, 0,
            ],
            4,
        ),
        Audio.song(
            "parlor",
            114,
            [
                41, 0, 48, 0, 45, 0, 48, 0,
                46, 0, 53, 0, 46, 0, 53, 0,
                43, 0, 50, 0, 48, 0, 55, 0,
                41, 0, 48, 0, 41, 0, 48, 0,
            ],
            [
                69, 0, 72, 77, 0, 76, 72, 0,
                74, 0, 70, 74, 0, 72, 69, 0,
                67, 0, 70, 74, 76, 0, 72, 0,
                77, 0, 74, 0, 72, 0, 0, 0,
            ],
            2,
        ),
        Audio.song(
            "finale",
            132,
            [
                48, 0, 55, 0, 52, 0, 55, 0,
                53, 0, 60, 0, 55, 0, 62, 0,
                52, 0, 59, 0, 57, 0, 60, 0,
                55, 0, 62, 0, 48, 0, 0, 0,
            ],
            [
                72, 76, 79, 84, 0, 79, 84, 0,
                77, 81, 84, 86, 0, 83, 86, 0,
                84, 83, 81, 79, 0, 76, 79, 0,
                84, 0, 86, 0, 84, 0, 0, 0,
            ],
            2,
        ),
    ],
    samples: [],
    sfx: [
        Audio.sfx("blip", [
            Audio.tone({ wave: "triangle", freq0: 560.0, freq1: 660.0, dur: 0.032, vol: 0.14, delay: 0.0 }),
        ]),
        Audio.sfx("thunk", [
            Audio.tone({ wave: "triangle", freq0: 240.0, freq1: 95.0, dur: 0.11, vol: 0.34, delay: 0.0 }),
            Audio.tone({ wave: "noise", freq0: 900.0, freq1: 320.0, dur: 0.045, vol: 0.16, delay: 0.0 }),
        ]),
        Audio.sfx("boing", [
            Audio.tone({ wave: "triangle", freq0: 180.0, freq1: 410.0, dur: 0.12, vol: 0.28, delay: 0.0 }),
            Audio.tone({ wave: "sine", freq0: 410.0, freq1: 240.0, dur: 0.14, vol: 0.24, delay: 0.11 }),
        ]),
        Audio.sfx("ding", [
            Audio.tone({ wave: "square", freq0: 1046.0, freq1: 1318.0, dur: 0.09, vol: 0.18, delay: 0.0 }),
            Audio.tone({ wave: "sine", freq0: 1568.0, freq1: 1568.0, dur: 0.18, vol: 0.22, delay: 0.04 }),
        ]),
        Audio.sfx("slice", [
            Audio.tone({ wave: "noise", freq0: 3200.0, freq1: 700.0, dur: 0.07, vol: 0.2, delay: 0.0 }),
            Audio.tone({ wave: "square", freq0: 880.0, freq1: 440.0, dur: 0.08, vol: 0.16, delay: 0.02 }),
            Audio.tone({ wave: "triangle", freq0: 660.0, freq1: 990.0, dur: 0.09, vol: 0.18, delay: 0.06 }),
        ]),
        Audio.sfx("smudge", [
            Audio.arp({ wave: "square", notes: [72, 76, 79, 84], dur: 0.11, vol: 0.2, gap: 0.06, delay: 0.0 }),
            Audio.tone({ wave: "sine", freq0: 1046.0, freq1: 1568.0, dur: 0.22, vol: 0.2, delay: 0.18 }),
        ]),
        Audio.sfx("clack", [
            Audio.tone({ wave: "triangle", freq0: 360.0, freq1: 190.0, dur: 0.05, vol: 0.2, delay: 0.0 }),
            Audio.tone({ wave: "noise", freq0: 1400.0, freq1: 600.0, dur: 0.03, vol: 0.1, delay: 0.0 }),
        ]),
        Audio.sfx("sparkle", [
            Audio.arp({ wave: "triangle", notes: [79, 84, 88], dur: 0.09, vol: 0.18, gap: 0.05, delay: 0.0 }),
        ]),
        Audio.sfx("door", [
            Audio.arp({ wave: "triangle", notes: [60, 67, 72], dur: 0.1, vol: 0.22, gap: 0.055, delay: 0.0 }),
        ]),
        Audio.sfx("fanfare", [
            Audio.arp({ wave: "square", notes: [72, 76, 79, 84, 88], dur: 0.16, vol: 0.22, gap: 0.085, delay: 0.0 }),
            Audio.arp({ wave: "triangle", notes: [60, 64, 67, 72, 76], dur: 0.18, vol: 0.22, gap: 0.085, delay: 0.0 }),
        ]),
        Audio.sfx("stamp", [
            Audio.arp({ wave: "triangle", notes: [64, 67, 71, 72], dur: 0.08, vol: 0.22, gap: 0.055, delay: 0.0 }),
        ]),
        Audio.sfx("tick", [
            Audio.tone({ wave: "triangle", freq0: 740.0, freq1: 820.0, dur: 0.025, vol: 0.12, delay: 0.0 }),
        ]),
    ],
})

# Pixel Art Sprite Sheet (23 sprites)

sprite_sheet : Sprite.Sheet
sprite_sheet = Sprite.sheet(
    [
        Sprite.swatch("k", "#1b2620"),
        Sprite.swatch("d", "#304a38"),
        Sprite.swatch("g", "#5a8257"),
        Sprite.swatch("l", "#94b882"),
        Sprite.swatch("c", "#f4eed7"),
        Sprite.swatch("w", "#fffdf0"),
        Sprite.swatch("y", "#f4c842"),
        Sprite.swatch("o", "#d98932"),
        Sprite.swatch("b", "#8f5932"),
        Sprite.swatch("t", "#c98f58"),
        Sprite.swatch("s", "#f2c6a0"),
        Sprite.swatch("r", "#d45a4a"),
        Sprite.swatch("p", "#5cb5ae"),
        Sprite.swatch("m", "#8a9ea3"),
        Sprite.swatch("h", "#c9d9db"),
    ],
    [
        Sprite.define("hero_idle", [
            "...kkkkkk...", "..krrrrrrk..", ".krryyyrrrk.", ".kkkkkkkkkk.",
            "..kssssssk..", "..kskssskk..", "..kssssssk..", "...kkkkkk...",
            "..kpprrppk..", ".ksppppppsk.", ".kkppppppkk.", "..kbbbbbbk..",
            "..kbb..bbk..", "..kkk..kkk..",
        ]),
        Sprite.define("hero_walk", [
            "...kkkkkk...", "..krrrrrrk..", ".krryyyrrrk.", ".kkkkkkkkkk.",
            "..kssssssk..", "..kskssskk..", "..kssssssk..", "...kkkkkk...",
            ".kkpprrppkk.", ".ksppppppsk.", "..kppppppk..", "..kbbbbbbk..",
            ".kbb....bbk.", ".kkk....kkk.",
        ]),
        Sprite.define("pip_idle", [
            ".....yy.....", ".....kk.....", "..kkkkkkkk..", ".khhhhhhhhk.",
            ".khddddddhk.", ".khdyddydhk.", ".khddddddhk.", ".kmmmmmmmmk.",
            "..kkkkkkkk..", ".kmmppppmmk.", ".kmmpyypmmk.", "..kmmmmmmk..",
            "...kk..kk...", "..kkk..kkk..",
        ]),
        Sprite.define("pip_happy", [
            "....yyyy....", ".....kk.....", "..kkkkkkkk..", ".khhhhhhhhk.",
            ".khddddddhk.", ".khwyddwyhk.", ".khddwwddhk.", ".kmmmmmmmmk.",
            "k.kkkkkkkk.k", "kkmmppppmmkk", "..mmpyypmm..", "..kmmmmmmk..",
            "...kk..kk...", "..kkk..kkk..",
        ]),
        Sprite.define("builder_npc", [
            "..kkkkkkkk..", ".kcccccccck.", ".kcyyyyyyck.", ".kcssssssck.",
            ".kcskssskck.", ".kcssssssck.", ".kksssssskk.", "..kttttttk..",
            ".kttccccctk.", ".kstccccctk.", "..kcccccck..", "..kcccccck..",
            "...kk..kk...", "..bbb..bbb..",
        ]),
        Sprite.define("archimedes_npc", [
            "..kkkkkkkk..", ".kggllllggk.", ".kssssssssk.", ".kskssssksk.",
            ".kssssssssk.", ".kwwwwwwwwk.", "..kwwwwwwk..", "..kcccccck..",
            ".kccwccwcck.", ".ksccccccsk.", "..kcccccck..", "..kccggcck..",
            "...kk..kk...", "..bbb..bbb..",
        ]),
        Sprite.define("tinkerer_npc", [
            "..kkkkkkkk..", ".kbbbbbbbbk.", "kbbbyyyybbbk", ".kkkkkkkkkk.",
            ".kskwkkwksk.", ".kssssssssk.", "..kssssssk..", "..kccrrcck..",
            ".kddddddddk.", ".ksddyyddsk.", "..kddddddk..", "..kbbbbbbk..",
            "...kk..kk...", "..kkk..kkk..",
        ]),
        Sprite.define("pip_portrait", [
            ".......yy.......", "......yyyy......", ".......kk.......", "..kkkkkkkkkkkk..",
            ".khhhhhhhhhhhhk.", ".khhddddddddhhk.", ".khddyyyyyyddhk.", ".khddyddddyddhk.",
            ".khddyyddyyddhk.", ".khddddddddddhk.", ".khdddwwwwdddhk.", ".khhddddddddhhk.",
            ".kmmmmmmmmmmmmk.", "..kkkkkkkkkkkk..", "...kmmppppmmk...", "..kmmmpyypmmmk..",
        ]),
        Sprite.define("pip_portrait_talk", [
            "......yyyy......", ".....ywwwwy.....", ".......kk.......", "..kkkkkkkkkkkk..",
            ".khhhhhhhhhhhhk.", ".khhddddddddhhk.", ".khddwyddwyddhk.", ".khddyyddyyddhk.",
            ".khddddddddddhk.", ".khddwwwwwwddhk.", ".khddwddddwddhk.", ".khhddwwwwddhhk.",
            ".kmmmmmmmmmmmmk.", "..kkkkkkkkkkkk..", "...kmmppppmmk...", "..kmmmpyypmmmk..",
        ]),
        Sprite.define("builder_portrait", [
            "...kkkkkkkkkk...", "..kcccccccccck..", ".kccyyyyyyyycck.", ".kccppppppppcck.",
            ".kccsssssssscck.", ".kcssssssssscck.", ".kcssksssskssck.", ".kcssksssskssck.",
            ".kcssssssssssck.", ".kcssssbbssssck.", ".kcssskkkksssck.", ".kccsssssssscck.",
            "..kccsssssscck..", ".kkcckkkkkkcckk.", "kttccccyyccccttk", "kttccccccccccctk",
        ]),
        Sprite.define("builder_portrait_talk", [
            "...kkkkkkkkkk...", "..kcccccccccck..", ".kccyyyyyyyycck.", ".kccppppppppcck.",
            ".kccsssssssscck.", ".kcssssssssscck.", ".kcssksssskssck.", ".kcssksssskssck.",
            ".kcssssssssssck.", ".kcssskkkksssck.", ".kcsskrrrrkssck.", ".kccsskkkksscck.",
            "..kccsssssscck..", ".kkcckkkkkkcckk.", "kttccccyyccccttk", "kttccccccccccctk",
        ]),
        Sprite.define("archimedes_portrait", [
            "...kkkkkkkkkk...", "..kwwggggggwwk..", ".kwwllllllllwwk.", ".kwsssssssssswk.",
            ".kwsskksskksswk.", ".kwsskssssksswk.", ".kwsssssssssswk.", ".kwwsssssssswwk.",
            ".kwwwssbbsswwwk.", ".kwwwwwwwwwwwwk.", "..kwwwwwwwwwwk..", "..kwwcwwwwcwwk..",
            "...kwwwwwwwwk...", "..kkcccccccckk..", ".kcccggyyggccck.", ".kcccccccccccck.",
        ]),
        Sprite.define("archimedes_portrait_talk", [
            "...kkkkkkkkkk...", "..kwwggggggwwk..", ".kwwllllllllwwk.", ".kwsssssssssswk.",
            ".kwsskksskksswk.", ".kwsskssssksswk.", ".kwsssssssssswk.", ".kwwsssssssswwk.",
            ".kwwwskkkkswwwk.", ".kwwwkrrrrkwwwk.", "..kwwwkkkkwwwk..", "..kwwwwwwwwwwk..",
            "...kwwwwwwwwk...", "..kkcccccccckk..", ".kcccggyyggccck.", ".kcccccccccccck.",
        ]),
        Sprite.define("tinkerer_portrait", [
            "...kkkkkkkkkk...", "..kbbbbbbbbbbk..", "..kbbbyyyybbbk..", ".kkkkkkkkkkkkkk.",
            "..kssssssssssk..", ".ksskkwkkwkkssk.", ".ksskwwkkwwkssk.", ".ksskkkkkkkkssk.",
            ".kssssssssssssk.", "..ksssbbbbsssk..", "..kssskkkksssk..", "...kssssssssk...",
            "..kkccrrrrcckk..", ".kdddccrrccdddk.", ".kddddddddddddk.", ".kddddyyyyddddk.",
        ]),
        Sprite.define("tinkerer_portrait_talk", [
            "...kkkkkkkkkk...", "..kbbbbbbbbbbk..", "..kbbbyyyybbbk..", ".kkkkkkkkkkkkkk.",
            "..kssssssssssk..", ".ksskkwkkwkkssk.", ".ksskwwkkwwkssk.", ".ksskkkkkkkkssk.",
            ".kssssssssssssk.", "..kssskkkksssk..", "..ksskrrrrkssk..", "...ksskkkkssk...",
            "..kkccrrrrcckk..", ".kdddccrrccdddk.", ".kddddddddddddk.", ".kddddyyyyddddk.",
        ]),
        Sprite.define("pi_symbol", [
            "..kkkkkkkkkkk..", ".kwwwwwwwwwwwk.", "kwyyyyyyyyyyywk", "kyyoooooooooyyk",
            ".kkkyykkkyykkk.", "...kyok.kyok...", "...kyok.kyok...", "...kyok.kyok...",
            "...kyok.kyok...", "...kyok.kyok...", "..kyyok.kyyok..", "..kyok...kyyok.",
            ".kyyok....kyyok", ".kyok......kyyk", "..kk........kk.",
        ]),
        Sprite.define("pi_small", [
            ".kkkkkkk.", "kwyyyyywk", ".kkykykk.", "..ky.ky..", "..ky.ky..",
            "..ky.ky..", ".ky...ky.", ".ky...kyk", "..k....k.",
        ]),
        Sprite.define("padlock", [
            "...kkkk...", "..kmmmmk..", ".kmk..kmk.", ".kmk..kmk.", "kkkkkkkkkk",
            "kyyyyyyyyk", "kyyokkyyyk", "kyyokkyyyk", "kyyoookyyk", "kooooooook",
            "kkkkkkkkkk", "..........",
        ]),
        Sprite.define("star_done", [
            "....k....", "...kyk...", "kkkywykkk", "kyywwwyyk", ".kyyyyyk.",
            "..kyyyk..", ".kyykyyk.", ".kko.okk.", "..k...k..",
        ]),
        Sprite.define("sparkle", [
            "...w...", "...y...", "..ywy..", "wywwwyw", "..ywy..", "...y...", "...w...",
        ]),
        Sprite.define("smudge", [
            "..kkkkk..", ".kwwwwwk.", "kwyyyyywk", "kyyyyyyyk", "kyyoooyyk",
            ".kkoookk.", "...kkk...",
        ]),
        Sprite.define("ruler", [
            "kkkkkkkkkkkkkk", "ktyktyktyktytk", "kttttttttttttk", "kttbbttttbbttk",
            "kkkkkkkkkkkkkk",
        ]),
        Sprite.define("badge", [
            "....kkkkkkkk....", "..kkyyyyyyyykk..", ".kyywwwwwwwwyyk.", ".kywyyyyyyyywyk.",
            "kywyykkkkkkyywyk", "kywykwwwwwwkywyk", "kywyykyyykyyywyk", "kywyykyyykyyywyk",
            "kywyykyyykyyywyk", "kywyykyyykyyywyk", "kywykyyyyykyywyk", "kywyyyyyyyyyywyk",
            ".kywoooooooowyk.", ".kkoooooooooook.", "..kkrrrrrbrrkk..", "...krrr..rrrk...",
        ]),
    ],
)

# Types

Mode : [ModeTitle, ModeHub, ModeRoll, ModePie, ModeRibbon, ModeFinale]

Outcome : [Ongoing, Completed]

RollPhase : [PhaseMeasure, PhaseStamping(I32), PhaseRoll, PhaseLanded, PhaseSummary]

RollState : {
    round : I32,
    phase : RollPhase,
    roll : F32,
    highest_whole_passed : I32,
    sparkle_timer : I32,
}

Crumb : {
    x : F32,
    y : F32,
    vx : F32,
    vy : F32,
    life : I32,
    col : U32,
}

PieState : {
    stage : I32,
    rot : F32,
    slice_anim : I32,
    display_perim : F32,
    crumbs : List(Crumb),
}

WrapResult : [NoTestYet, Wrapping(F32, F32), ResultTooShort(F32), ResultTooLong(F32), ResultPerfect]

RibbonState : {
    order : I32,
    cursor : I32,
    custom_widths : F32,
    wrap_result : WrapResult,
    wiggle_timer : I32,
    wheel_spin : F32,
}

Progress : {
    ch1_done : Bool,
    ch2_done : Bool,
    ch3_done : Bool,
    badge_earned : Bool,
}

Confetti : {
    x : F32,
    y : F32,
    vy : F32,
    col : U32,
    phase : I32,
}

Model : {
    mode : Mode,
    tick : I32,
    music_track : Str,
    progress : Progress,
    hub_cursor : I32,
    hub_lock_wiggle : I32,
    roll : RollState,
    pie : PieState,
    ribbon : RibbonState,
    confetti : List(Confetti),
    prev_pad : Input.Pad,
}

empty_pad : Input.Pad
empty_pad = Input.decode_pad(0, 0, 0, 0, 0)

game = {
    sprites: sprite_sheet,
    audio: audio_bank,
    init: init,
    update: update,
    render: render,
    live_audio: |_| Audio.none,
    save: |m|
        if m.progress.ch1_done or m.progress.ch2_done or m.progress.ch3_done or m.progress.badge_earned {
            Save.encode([
                Save.bool("ch1", m.progress.ch1_done),
                Save.bool("ch2", m.progress.ch2_done),
                Save.bool("ch3", m.progress.ch3_done),
                Save.bool("badge", m.progress.badge_earned),
            ])
        } else {
            Save.none
        },
}

# Numeric & Formatting Helpers

clamp_f32 : F32, F32, F32 -> F32
clamp_f32 = |lo, hi, v| if v < lo { lo } else if v > hi { hi } else { v }

min_f32 : F32, F32 -> F32
min_f32 = |a, b| if a < b { a } else { b }

max_f32 : F32, F32 -> F32
max_f32 = |a, b| if a > b { a } else { b }

floor_i32 : F32 -> I32
floor_i32 = |x|
    match x.to_i32_try() {
        Ok(t) => if t.to_f32() > x { t - 1 } else { t }
        Err(_) => 0
    }

round_i32 : F32 -> I32
round_i32 = |x|
    if x >= 0.0 {
        floor_i32(x + 0.5)
    } else {
        -floor_i32(-x + 0.5)
    }

format_two_decimals : F32 -> Str
format_two_decimals = |val| {
    scaled = round_i32(val * 100.0)
    whole = scaled // 100
    abs_s = if scaled < 0 { -scaled } else { scaled }
    frac = abs_s % 100
    frac_str = if frac < 10 { "0${I32.to_str(frac)}" } else { I32.to_str(frac) }
    "${I32.to_str(whole)}.${frac_str}"
}

# Shared Draw Helpers

append_box : List(Canvas.Draw), F32, F32, F32, F32, U32, U32, U32 -> List(Canvas.Draw)
append_box = |acc, x, y, w, h, fill, outer, inner| {
    a1 = List.append(acc, Canvas.rect(x, y, w, h, outer))
    a2 = List.append(a1, Canvas.rect(x + 1.0, y + 1.0, w - 2.0, h - 2.0, inner))
    List.append(a2, Canvas.rect(x + 2.0, y + 2.0, w - 4.0, h - 4.0, fill))
}

append_button_cap : List(Canvas.Draw), F32, F32, Str, U32 -> List(Canvas.Draw)
append_button_cap = |acc, x, y, label, col| {
    a1 = List.append(acc, Canvas.rect(x + 1.0, y, 9.0, 9.0, col_cap_fill))
    a2 = List.append(a1, Canvas.rect(x, y + 1.0, 11.0, 7.0, col_cap_fill))
    a3 = List.append(a2, Canvas.rect(x + 1.0, y, 9.0, 1.0, col_cap_rim))
    a4 = List.append(a3, Canvas.rect(x + 1.0, y + 8.0, 9.0, 1.0, col_cap_rim))
    a5 = List.append(a4, Canvas.rect(x, y + 1.0, 1.0, 7.0, col_cap_rim))
    a6 = List.append(a5, Canvas.rect(x + 10.0, y + 1.0, 1.0, 7.0, col_cap_rim))
    List.append(a6, Canvas.text(label, x + 3.0, y + 1.0, col, Left, 1))
}

append_arc_loop : List(Canvas.Draw), F32, F32, F32, F32, F32, I32, I32, F32, U32 -> List(Canvas.Draw)
append_arc_loop = |acc, cx, cy, rad, start_a, span, i, n, thick, col|
    if i >= n {
        acc
    } else {
        nf = n.to_f32()
        a0 = start_a + span * (i.to_f32() / nf)
        a1 = start_a + span * ((i + 1).to_f32() / nf)
        seg = Canvas.line(cx + rad * a0.cos(), cy + rad * a0.sin(), cx + rad * a1.cos(), cy + rad * a1.sin(), thick, col)
        append_arc_loop(List.append(acc, seg), cx, cy, rad, start_a, span, i + 1, n, thick, col)
    }

append_arc : List(Canvas.Draw), F32, F32, F32, F32, F32, I32, F32, U32 -> List(Canvas.Draw)
append_arc = |acc, cx, cy, rad, start_a, end_a, steps, thick, col| {
    n = if steps < 2 { 2 } else { steps }
    append_arc_loop(acc, cx, cy, rad, start_a, end_a - start_a, 0, n, thick, col)
}

append_poly_loop : List(Canvas.Draw), F32, F32, F32, F32, F32, I32, I32, F32, U32 -> List(Canvas.Draw)
append_poly_loop = |acc, cx, cy, rad, rot, step_a, i, n, thick, col|
    if i >= n {
        acc
    } else {
        a0 = rot + step_a * i.to_f32()
        a1 = rot + step_a * (i + 1).to_f32()
        seg = Canvas.line(cx + rad * a0.cos(), cy + rad * a0.sin(), cx + rad * a1.cos(), cy + rad * a1.sin(), thick, col)
        append_poly_loop(List.append(acc, seg), cx, cy, rad, rot, step_a, i + 1, n, thick, col)
    }

append_polygon : List(Canvas.Draw), F32, F32, F32, I32, F32, F32, U32 -> List(Canvas.Draw)
append_polygon = |acc, cx, cy, rad, sides, rot, thick, col| {
    n = if sides < 3 { 3 } else { sides }
    step_a = 2.0 * pi / n.to_f32()
    append_poly_loop(acc, cx, cy, rad, rot, step_a, 0, n, thick, col)
}

append_pip_banner : List(Canvas.Draw), Str, Str, Bool, I32, List(Canvas.Draw) -> List(Canvas.Draw)
append_pip_banner = |acc, line1, line2, excited, tick, controls| {
    portrait = if excited and (tick % 24) < 12 { "pip_portrait_talk" } else { "pip_portrait" }
    a1 = append_box(acc, 8.0, 182.0, 368.0, 54.0, col_dark_olive, col_ink, col_sage)
    a2 = List.append(a1, Canvas.rect(14.0, 188.0, 38.0, 38.0, col_ink))
    a3 = List.append(a2, Canvas.rect(15.0, 189.0, 36.0, 36.0, Color.rgb(31, 48, 38)))
    a4 = List.append(a3, Canvas.sprite(portrait, 33.0, 207.0, Center, False, False, 2.0))
    a5 = List.append(a4, Canvas.text(line1, 59.0, 189.0, col_gold_bright, Left, 1))
    a6 = List.append(a5, Canvas.text(line2, 59.0, 202.0, col_cream, Left, 1))
    List.concat(a6, controls)
}

append_ruler_ticks : List(Canvas.Draw), F32, F32, F32, F32, I32, I32, U32 -> List(Canvas.Draw)
append_ruler_ticks = |acc, x, y, h, unit_w, i, max_i, label_col|
    if i > max_i {
        acc
    } else {
        tx = x + i.to_f32() * unit_w
        a1 = List.append(acc, Canvas.rect(tx, y, 1.0, h + 3.0, col_ink))
        a2 = List.append(a1, Canvas.text(I32.to_str(i), tx, y + h + 4.0, label_col, Center, 1))
        append_ruler_ticks(a2, x, y, h, unit_w, i + 1, max_i, label_col)
    }

append_width_ruler : List(Canvas.Draw), F32, F32, F32, F32, F32, Bool, U32 -> List(Canvas.Draw)
append_width_ruler = |acc, x, y, total_w, val_widths, max_widths, show_pi, label_col| {
    h = 16.0
    unit_w = total_w / max_widths
    clamped = clamp_f32(0.0, max_widths, val_widths)
    fill_w = clamped * unit_w
    pi_x = x + pi * unit_w

    seg1_w = min_f32(unit_w, fill_w)
    seg2_w = max_f32(0.0, min_f32(unit_w, fill_w - unit_w))
    seg3_w = max_f32(0.0, min_f32(unit_w, fill_w - 2.0 * unit_w))
    seg_bit_w = max_f32(0.0, min_f32((pi - 3.0) * unit_w, fill_w - 3.0 * unit_w))
    seg_over_w = max_f32(0.0, fill_w - pi * unit_w)

    a1 = List.append(acc, Canvas.rect(x - 2.0, y - 2.0, total_w + 4.0, h + 4.0, col_ink))
    a2 = List.append(a1, Canvas.rect(x, y, total_w, h, Color.rgb(28, 43, 34)))
    a3 = List.append(a2, Canvas.rect(x, y, seg1_w, h, col_teal))
    a4 = List.append(a3, Canvas.rect(x + unit_w, y, seg2_w, h, col_amber))
    a5 = List.append(a4, Canvas.rect(x + 2.0 * unit_w, y, seg3_w, h, col_terracotta))
    a6 = List.append(a5, Canvas.rect(x + 3.0 * unit_w, y, seg_bit_w, h, col_gold_bright))
    a7 = List.append(a6, Canvas.rect(x + pi * unit_w, y, seg_over_w, h, col_over))
    a8 = append_ruler_ticks(a7, x, y, h, unit_w, 0, floor_i32(max_widths), label_col)
    if show_pi {
        a9 = List.append(a8, Canvas.rect(pi_x - 1.0, y - 4.0, 2.0, h + 8.0, col_gold_bright))
        List.append(a9, Canvas.sprite("pi_small", pi_x, y - 10.0, Center, False, False, 1.0))
    } else {
        a8
    }
}

# ==============================================================================
# CHAPTER 1: ROLL & MEASURE
# ==============================================================================

init_roll : RollState
init_roll = {
    round: 0,
    phase: PhaseMeasure,
    roll: 0.0,
    highest_whole_passed: 0,
    sparkle_timer: 0,
}

circle_spec : I32 -> { name : Str, radius : F32, track_x0 : F32 }
circle_spec = |idx|
    if idx == 0 {
        { name: "TINY COOKIE", radius: 17.0, track_x0: 114.0 }
    } else if idx == 1 {
        { name: "BIKE WHEEL", radius: 28.0, track_x0: 72.0 }
    } else {
        { name: "GIANT PIZZA", radius: 39.0, track_x0: 34.0 }
    }

roll_ground_y : F32
roll_ground_y = 132.0

step_roll : Bool, Bool, Bool, Bool, Bool, RollState -> { st : RollState, sfx : List(Str), outcome : Outcome }
step_roll = |left, right, a_held, a_pressed, start_pressed, st| {
    base = { ..st, sparkle_timer: if st.sparkle_timer > 0 { st.sparkle_timer - 1 } else { 0 } }
    match st.phase {
        PhaseMeasure =>
            if a_pressed or start_pressed or right {
                { st: { ..base, phase: PhaseStamping(24) }, sfx: ["stamp"], outcome: Ongoing }
            } else {
                { st: base, sfx: [], outcome: Ongoing }
            }
        PhaseStamping(t) =>
            if t <= 1 {
                { st: { ..base, phase: PhaseRoll, roll: 0.0, highest_whole_passed: 0 }, sfx: ["sparkle"], outcome: Ongoing }
            } else {
                { st: { ..base, phase: PhaseStamping(t - 1) }, sfx: [], outcome: Ongoing }
            }
        PhaseRoll => {
            moving_fwd = right or a_held
            moving_back = left and !moving_fwd
            delta = if moving_fwd { 0.014 } else if moving_back { -0.014 } else { 0.0 }
            next_roll = clamp_f32(0.0, 1.0, st.roll + delta)
            widths = next_roll * pi
            raw_whole = floor_i32(widths)
            whole_now = if raw_whole > 3 { 3 } else if raw_whole < 0 { 0 } else { raw_whole }
            crossed = whole_now > st.highest_whole_passed
            next_hi =
                if moving_back {
                    whole_now
                } else if whole_now > st.highest_whole_passed {
                    whole_now
                } else {
                    st.highest_whole_passed
                }
            if next_roll >= 1.0 {
                {
                    st: { ..base, roll: 1.0, highest_whole_passed: 3, phase: PhaseLanded, sparkle_timer: 60 },
                    sfx: ["smudge", "fanfare"],
                    outcome: Ongoing,
                }
            } else {
                {
                    st: {
                        ..base,
                        roll: next_roll,
                        highest_whole_passed: next_hi,
                        sparkle_timer: if crossed { 18 } else { base.sparkle_timer },
                    },
                    sfx: if crossed { ["ding"] } else { [] },
                    outcome: Ongoing,
                }
            }
        }
        PhaseLanded =>
            if a_pressed or start_pressed {
                if st.round < 2 {
                    {
                        st: { round: st.round + 1, phase: PhaseMeasure, roll: 0.0, highest_whole_passed: 0, sparkle_timer: 0 },
                        sfx: ["door"],
                        outcome: Ongoing,
                    }
                } else {
                    { st: { ..base, phase: PhaseSummary, sparkle_timer: 50 }, sfx: ["fanfare"], outcome: Ongoing }
                }
            } else if left {
                { st: { ..base, phase: PhaseRoll, roll: 0.96, highest_whole_passed: 3 }, sfx: [], outcome: Ongoing }
            } else {
                { st: base, sfx: [], outcome: Ongoing }
            }
        PhaseSummary =>
            if a_pressed or start_pressed {
                { st: base, sfx: ["fanfare"], outcome: Completed }
            } else {
                { st: base, sfx: [], outcome: Ongoing }
            }
    }
}

append_roll_blocks : List(Canvas.Draw), F32, F32, F32, I32, I32 -> List(Canvas.Draw)
append_roll_blocks = |acc, x0, diam, widths_rolled, i, count|
    if i >= count {
        acc
    } else {
        bx = x0 + i.to_f32() * diam
        passed = widths_rolled >= (i + 1).to_f32() - 0.01
        col =
            if i == 0 {
                if passed { col_teal } else { Color.rgb(47, 92, 88) }
            } else if i == 1 {
                if passed { col_amber } else { Color.rgb(92, 73, 42) }
            } else if i == 2 {
                if passed { col_terracotta } else { Color.rgb(94, 53, 48) }
            } else {
                Color.rgb(51, 69, 56)
            }
        a1 = List.append(acc, Canvas.rect(bx, roll_ground_y, diam, 18.0, col_ink))
        a2 = List.append(a1, Canvas.rect(bx + 1.0, roll_ground_y + 1.0, diam - 2.0, 16.0, col))
        a3 = List.append(a2, Canvas.text(I32.to_str(i + 1), bx + diam / 2.0, roll_ground_y + 6.0, col_highlight, Center, 1))
        append_roll_blocks(a3, x0, diam, widths_rolled, i + 1, count)
    }

append_wheel_spokes : List(Canvas.Draw), F32, F32, F32, F32, I32 -> List(Canvas.Draw)
append_wheel_spokes = |acc, cx, cy, r, rot, i|
    if i >= 6 {
        acc
    } else {
        a = rot + i.to_f32() * (2.0 * pi / 6.0)
        next = List.append(acc, Canvas.line(cx, cy, cx + (r - 4.0) * a.cos(), cy + (r - 4.0) * a.sin(), 2.0, col_wood_dark))
        append_wheel_spokes(next, cx, cy, r, rot, i + 1)
    }

append_pizza_slices : List(Canvas.Draw), F32, F32, F32, F32, I32 -> List(Canvas.Draw)
append_pizza_slices = |acc, cx, cy, r, rot, i|
    if i >= 3 {
        acc
    } else {
        a = rot + i.to_f32() * (pi / 3.0)
        dx = (r - 5.0) * a.cos()
        dy = (r - 5.0) * a.sin()
        next = List.append(acc, Canvas.line(cx - dx, cy - dy, cx + dx, cy + dy, 1.0, col_amber))
        append_pizza_slices(next, cx, cy, r, rot, i + 1)
    }

append_rolling_object : List(Canvas.Draw), I32, F32, F32, F32, F32 -> List(Canvas.Draw)
append_rolling_object = |acc, round_idx, cx, cy, r, rot|
    if round_idx == 0 {
        # Tiny chocolate chip cookie
        a1 = List.append(acc, Canvas.circle(cx, cy, r + 1.0, col_ink, True))
        a2 = List.append(a1, Canvas.circle(cx, cy, r, Color.rgb(216, 156, 82), True))
        a3 = List.append(a2, Canvas.circle(cx, cy, r - 2.0, Color.rgb(232, 185, 112), True))
        a4 = List.append(a3, Canvas.circle(cx + 7.0 * (rot + 0.4).cos(), cy + 7.0 * (rot + 0.4).sin(), 2.0, col_wood_dark, True))
        a5 = List.append(a4, Canvas.circle(cx + 9.0 * (rot + 1.8).cos(), cy + 9.0 * (rot + 1.8).sin(), 2.0, col_wood_dark, True))
        a6 = List.append(a5, Canvas.circle(cx + 8.0 * (rot + 3.3).cos(), cy + 8.0 * (rot + 3.3).sin(), 2.0, col_wood_dark, True))
        a7 = List.append(a6, Canvas.circle(cx + 6.0 * (rot + 4.9).cos(), cy + 6.0 * (rot + 4.9).sin(), 2.0, col_wood_dark, True))
        List.append(a7, Canvas.circle(cx + 2.0 * rot.cos(), cy + 2.0 * rot.sin(), 2.0, col_wood_dark, True))
    } else if round_idx == 1 {
        # Bike wheel with rotating spokes
        a1 = List.append(acc, Canvas.circle(cx, cy, r + 1.0, col_ink, True))
        a2 = List.append(a1, Canvas.circle(cx, cy, r, col_wood_light, True))
        a3 = List.append(a2, Canvas.circle(cx, cy, r - 5.0, col_sand, True))
        a4 = append_wheel_spokes(a3, cx, cy, r, rot, 0)
        a5 = List.append(a4, Canvas.circle(cx, cy, 5.0, col_wood_dark, True))
        List.append(a5, Canvas.circle(cx, cy, 2.5, col_gold, True))
    } else {
        # Giant pepperoni pizza
        a1 = List.append(acc, Canvas.circle(cx, cy, r + 1.0, col_ink, True))
        a2 = List.append(a1, Canvas.circle(cx, cy, r, Color.rgb(217, 146, 65), True))
        a3 = List.append(a2, Canvas.circle(cx, cy, r - 5.0, Color.rgb(244, 206, 92), True))
        a4 = append_pizza_slices(a3, cx, cy, r, rot, 0)
        a5 = List.append(a4, Canvas.circle(cx + 16.0 * (rot + 0.4).cos(), cy + 16.0 * (rot + 0.4).sin(), 4.0, col_terracotta, True))
        a6 = List.append(a5, Canvas.circle(cx + 22.0 * (rot + 1.5).cos(), cy + 22.0 * (rot + 1.5).sin(), 4.0, col_terracotta, True))
        a7 = List.append(a6, Canvas.circle(cx + 15.0 * (rot + 2.6).cos(), cy + 15.0 * (rot + 2.6).sin(), 4.0, col_terracotta, True))
        a8 = List.append(a7, Canvas.circle(cx + 21.0 * (rot + 3.8).cos(), cy + 21.0 * (rot + 3.8).sin(), 4.0, col_terracotta, True))
        a9 = List.append(a8, Canvas.circle(cx + 17.0 * (rot + 5.0).cos(), cy + 17.0 * (rot + 5.0).sin(), 4.0, col_terracotta, True))
        List.append(a9, Canvas.circle(cx + 9.0 * (rot + 5.9).cos(), cy + 9.0 * (rot + 5.9).sin(), 4.0, col_terracotta, True))
    }

append_roll_summary_row : List(Canvas.Draw), F32, Str, U32, F32 -> List(Canvas.Draw)
append_roll_summary_row = |acc, y, label, col, rad| {
    bar_x = 136.0
    unit_w = 54.0
    a1 = List.append(acc, Canvas.circle(38.0, y, rad, col_ink, True))
    a2 = List.append(a1, Canvas.circle(38.0, y, rad - 1.0, col, True))
    a3 = List.append(a2, Canvas.text(label, 66.0, y - 3.0, col_ink, Left, 1))
    a4 = List.append(a3, Canvas.rect(bar_x, y - 7.0, unit_w * 3.0 + 10.0, 14.0, col_ink))
    a5 = List.append(a4, Canvas.rect(bar_x + 1.0, y - 6.0, unit_w - 1.0, 12.0, col_teal))
    a6 = List.append(a5, Canvas.rect(bar_x + unit_w + 1.0, y - 6.0, unit_w - 1.0, 12.0, col_amber))
    a7 = List.append(a6, Canvas.rect(bar_x + unit_w * 2.0 + 1.0, y - 6.0, unit_w - 1.0, 12.0, col_terracotta))
    a8 = List.append(a7, Canvas.rect(bar_x + unit_w * 3.0 + 1.0, y - 6.0, 8.0, 12.0, col_gold_bright))
    a9 = List.append(a8, Canvas.text("1", bar_x + unit_w * 0.5, y - 3.0, col_ink, Center, 1))
    a10 = List.append(a9, Canvas.text("2", bar_x + unit_w * 1.5, y - 3.0, col_ink, Center, 1))
    a11 = List.append(a10, Canvas.text("3", bar_x + unit_w * 2.5, y - 3.0, col_ink, Center, 1))
    List.append(a11, Canvas.text("= 3.14!", 326.0, y - 3.0, col_dark_olive, Left, 1))
}

render_roll : I32, RollState -> List(Canvas.Draw)
render_roll = |tick, st|
    match st.phase {
        PhaseSummary => {
            pi_line_x = 136.0 + 54.0 * pi
            d0 = [
                Canvas.rect(0.0, 0.0, 384.0, 22.0, col_ink),
                Canvas.rect(0.0, 21.0, 384.0, 1.0, col_sage),
                Canvas.text("CH 1 COMPLETE: BIG OR SMALL = SAME PI!", 192.0, 7.0, col_gold_bright, Center, 1),
                Canvas.rect(0.0, 22.0, 384.0, 158.0, col_cream),
                Canvas.rect(pi_line_x - 1.0, 34.0, 2.0, 132.0, col_gold),
                Canvas.sprite("pi_small", pi_line_x, 30.0, Center, False, False, 1.0),
            ]
            d1 = append_roll_summary_row(d0, 62.0, "TINY", Color.rgb(232, 185, 112), 9.0)
            d2 = append_roll_summary_row(d1, 102.0, "MEDIUM", col_wood_light, 14.0)
            d3 = append_roll_summary_row(d2, 146.0, "GIANT", Color.rgb(244, 206, 92), 19.0)
            ctrls = List.append(
                append_button_cap([], 59.0, 218.0, "A", col_btn_a),
                Canvas.text("UNLOCK CH 2: CHOP THE BOX!", 73.0, 219.0, col_gold_bright, Left, 1),
            )
            append_pip_banner(d3, "TINY OR GIANT - EVERY CIRCLE IS THE SAME!", "1 FULL TURN = 3 WIDTHS + A TINY BIT (3.14)!", True, tick, ctrls)
        }
        _ => {
            spec = circle_spec(st.round)
            r = spec.radius
            diam = r * 2.0
            x0 = spec.track_x0
            cx = x0 + st.roll * diam * pi
            cy = roll_ground_y - r
            rot = st.roll * 2.0 * pi
            widths_rolled = st.roll * pi

            stamped_count =
                match st.phase {
                    PhaseMeasure => 0
                    PhaseStamping(t) => {
                        c = 1 + (24 - t) // 6
                        if c > 4 { 4 } else { c }
                    }
                    _ => 4
                }

            d0 = [
                Canvas.rect(0.0, 0.0, 384.0, 22.0, col_ink),
                Canvas.rect(0.0, 21.0, 384.0, 1.0, col_sage),
                Canvas.text("CH 1: ROLL & MEASURE", 10.0, 7.0, col_gold, Left, 1),
                Canvas.text("CIRCLE ${I32.to_str(st.round + 1)}/3: ${spec.name}", 374.0, 7.0, col_cream, Right, 1),
                Canvas.rect(0.0, 22.0, 384.0, 158.0, col_sand),
                Canvas.rect(12.0, roll_ground_y, 360.0, 2.0, col_ink),
                Canvas.rect(12.0, roll_ground_y + 18.0, 360.0, 28.0, Color.rgb(201, 182, 131)),
            ]

            d1 =
                if stamped_count == 0 {
                    t1 = List.append(d0, Canvas.rect(x0, roll_ground_y + 2.0, diam * 4.0, 14.0, Color.rgb(208, 191, 144)))
                    List.append(t1, Canvas.text("FLOOR TRACK READY TO MEASURE!", x0 + diam * 2.0, roll_ground_y + 6.0, col_wood_dark, Center, 1))
                } else {
                    t1 = append_roll_blocks(d0, x0, diam, widths_rolled, 0, stamped_count)
                    t2 = List.append(t1, Canvas.text("0", x0, roll_ground_y + 21.0, col_ink, Center, 1))
                    t3 = List.append(t2, Canvas.text("1", x0 + diam, roll_ground_y + 21.0, col_ink, Center, 1))
                    t4 = List.append(t3, Canvas.text("2", x0 + diam * 2.0, roll_ground_y + 21.0, col_ink, Center, 1))
                    t5 = List.append(t4, Canvas.text("3", x0 + diam * 3.0, roll_ground_y + 21.0, col_ink, Center, 1))
                    List.append(t5, Canvas.text("4", x0 + diam * 4.0, roll_ground_y + 21.0, col_ink, Center, 1))
                }

            # Unrolled golden ribbon trail
            d2 =
                if st.roll > 0.005 {
                    trail_w = cx - x0
                    bit_start = x0 + 3.0 * diam
                    bit_w = max_f32(0.0, cx - bit_start)
                    u1 = List.append(d1, Canvas.rect(x0, roll_ground_y - 4.0, trail_w, 5.0, col_ink))
                    u2 = List.append(u1, Canvas.rect(x0, roll_ground_y - 3.0, trail_w, 3.0, col_gold))
                    if bit_w > 0.5 {
                        u3 = List.append(u2, Canvas.rect(bit_start, roll_ground_y - 5.0, bit_w, 7.0, col_gold_bright))
                        List.append(u3, Canvas.rect(bit_start, roll_ground_y + 1.0, bit_w, 16.0, col_gold_bright))
                    } else {
                        u2
                    }
                } else {
                    d1
                }

            d3 = append_rolling_object(d2, st.round, cx, cy, r, rot)

            # Remaining ribbon wrapped around rim
            d4 =
                if st.roll < 0.995 {
                    append_arc(d3, cx, cy, r + 2.0, pi / 2.0, pi / 2.0 + (1.0 - st.roll) * 2.0 * pi, 24, 3.0, col_gold_bright)
                } else {
                    d3
                }

            # Bright rim touch-point star
            rim_ang = pi / 2.0 + rot
            rx = cx + (r + 2.0) * rim_ang.cos()
            ry = cy + (r + 2.0) * rim_ang.sin()
            d5 = List.append(d4, Canvas.circle(rx, ry, 4.0, col_ink, True))
            d6 = List.append(d5, Canvas.circle(rx, ry, 2.5, col_gold_bright, True))

            # Width bar inside circle
            d7 =
                match st.phase {
                    PhaseMeasure => {
                        pulse = if (tick % 26) < 13 { col_teal_bright } else { col_teal }
                        w1 = List.append(d6, Canvas.line(cx - r, cy, cx + r, cy, 6.0, col_ink))
                        w2 = List.append(w1, Canvas.line(cx - r, cy, cx + r, cy, 4.0, pulse))
                        w3 = List.append(w2, Canvas.rect(cx - r - 1.0, cy - 6.0, 2.0, 12.0, col_ink))
                        w4 = List.append(w3, Canvas.rect(cx + r - 1.0, cy - 6.0, 2.0, 12.0, col_ink))
                        w5 = List.append(w4, Canvas.rect(cx - 28.0, cy - r - 17.0, 56.0, 12.0, col_ink))
                        w6 = List.append(w5, Canvas.rect(cx - 27.0, cy - r - 16.0, 54.0, 10.0, col_teal))
                        List.append(w6, Canvas.text("1 WIDTH", cx, cy - r - 14.0, col_ink, Center, 1))
                    }
                    PhaseStamping(_) => List.append(d6, Canvas.line(cx - r, cy, cx + r, cy, 5.0, col_teal_bright))
                    _ => {
                        w1 = List.append(d6, Canvas.alpha(0.45))
                        w2 = List.append(w1, Canvas.line(cx - r * rot.cos(), cy - r * rot.sin(), cx + r * rot.cos(), cy + r * rot.sin(), 2.0, col_teal_bright))
                        List.append(w2, Canvas.alpha(1.0))
                    }
                }

            # Top live readout + bottom PIP bar
            pi_spot_x = x0 + diam * pi
            match st.phase {
                PhaseMeasure => {
                    r1 = append_box(d7, 102.0, 27.0, 180.0, 20.0, col_dark_olive, col_ink, col_teal)
                    r2 = List.append(r1, Canvas.text("1 WIDTH = ACROSS ${spec.name}", 192.0, 34.0, col_teal_bright, Center, 1))
                    c1 = append_button_cap([], 59.0, 218.0, "A", col_btn_a)
                    c2 = List.append(c1, Canvas.text("MEASURE 1 WIDTH", 73.0, 219.0, col_gold_bright, Left, 1))
                    c3 = List.append(c2, Canvas.text("SEL:HUB", 320.0, 219.0, col_sage, Left, 1))
                    append_pip_banner(r2, "MEASURE ACROSS THIS ${spec.name}!", "SEE HOW WIDE IT IS? LET'S STAMP IT ON THE FLOOR!", True, tick, c3)
                }
                PhaseStamping(_) => {
                    r1 = append_box(d7, 116.0, 27.0, 152.0, 20.0, col_dark_olive, col_ink, col_teal)
                    r2 = List.append(r1, Canvas.text("STAMPING 1, 2, 3, 4...", 192.0, 34.0, col_gold_bright, Center, 1))
                    append_pip_banner(r2, "EACH FLOOR BLOCK = 1 EXACT CIRCLE WIDTH!", "GET READY TO ROLL 1 FULL TURN...", True, tick, [])
                }
                PhaseRoll => {
                    turn_pct = "${I32.to_str(round_i32(st.roll * 100.0))}%"
                    r1 = append_box(d7, 58.0, 27.0, 268.0, 20.0, col_dark_olive, col_ink, col_gold)
                    r2 = List.append(r1, Canvas.text("ROLLED: ${format_two_decimals(widths_rolled)} WIDTHS", 146.0, 34.0, col_gold_bright, Center, 1))
                    r3 = List.append(r2, Canvas.text("TURN: ${turn_pct}", 274.0, 34.0, col_teal_bright, Center, 1))
                    c1 = append_button_cap([], 59.0, 218.0, "A", col_btn_a)
                    c2 = List.append(c1, Canvas.text("OR HOLD [>] TO ROLL!", 73.0, 219.0, col_gold_bright, Left, 1))
                    c3 = List.append(c2, Canvas.text("[<] BACK", 236.0, 219.0, col_cream, Left, 1))
                    c4 = List.append(c3, Canvas.text("SEL:HUB", 320.0, 219.0, col_sage, Left, 1))
                    append_pip_banner(r3, "WATCH THE GOLD DOT GO ALL THE WAY AROUND ONCE!", "HOW MANY WIDTHS WILL 1 FULL TURN ROLL?", False, tick, c4)
                }
                PhaseLanded => {
                    r1 = append_box(d7, 30.0, 27.0, 324.0, 22.0, col_dark_olive, col_ink, col_gold_bright)
                    r2 = List.append(r1, Canvas.text("1 FULL TURN = 3 WIDTHS + A TINY BIT! (PI = 3.14)", 192.0, 35.0, col_gold_bright, Center, 1))
                    r3 = List.append(r2, Canvas.sprite("pi_small", pi_spot_x, roll_ground_y + 34.0, Center, False, False, 1.0))
                    r4 = List.append(r3, Canvas.sprite("sparkle", cx - r - 10.0, cy - 10.0, Center, False, False, 1.0))
                    r5 = List.append(r4, Canvas.sprite("sparkle", cx + r + 10.0, cy - 10.0, Center, False, False, 1.0))
                    next_lbl =
                        if st.round == 0 {
                            "NEXT: BIKE WHEEL!"
                        } else if st.round == 1 {
                            "NEXT: GIANT PIZZA!"
                        } else {
                            "SEE ALL 3 CIRCLES!"
                        }
                    c1 = append_button_cap([], 59.0, 218.0, "A", col_btn_a)
                    c2 = List.append(c1, Canvas.text(next_lbl, 73.0, 219.0, col_gold_bright, Left, 1))
                    c3 = List.append(c2, Canvas.text("[<] ROLL AGAIN", 214.0, 219.0, col_cream, Left, 1))
                    c4 = List.append(c3, Canvas.text("SEL:HUB", 320.0, 219.0, col_sage, Left, 1))
                    append_pip_banner(r5, "AHA! ${spec.name} ROLLED 3 WIDTHS + A TINY BIT!", "THAT NUMBER IS PI (ABOUT 3.14)!", True, tick, c4)
                }
                PhaseSummary => d7
            }
        }
    }

# ==============================================================================
# CHAPTER 2: CHOP THE BOX (Archimedes' Pie)
# ==============================================================================

init_pie : PieState
init_pie = {
    stage: 0,
    rot: pi / 4.0,
    slice_anim: 0,
    display_perim: 4.0,
    crumbs: [],
}

sides_for_stage : I32 -> I32
sides_for_stage = |stage|
    if stage == 0 { 4 } else if stage == 1 { 8 } else if stage == 2 { 16 } else if stage == 3 { 32 } else { 64 }

perimeter_in_widths : I32 -> F32
perimeter_in_widths = |stage| {
    n = sides_for_stage(stage).to_f32()
    ang = pi / n
    n * (ang.sin() / ang.cos())
}

decay_crumbs : List(Crumb), U64, List(Crumb) -> List(Crumb)
decay_crumbs = |items, idx, acc|
    match List.get(items, idx) {
        Err(_) => acc
        Ok(c) =>
            if c.life <= 1 {
                decay_crumbs(items, idx + 1, acc)
            } else {
                updated = { x: c.x + c.vx, y: c.y + c.vy, vx: c.vx, vy: c.vy + 0.08, life: c.life - 1, col: c.col }
                decay_crumbs(items, idx + 1, List.append(acc, updated))
            }
    }

spawn_crumbs_loop : F32, F32, F32, F32, F32, I32, I32, List(Crumb) -> List(Crumb)
spawn_crumbs_loop = |cx, cy, rad, rot, step_a, i, n, acc|
    if i >= n {
        acc
    } else {
        a = rot + step_a * i.to_f32()
        c : Crumb
        c = {
            x: cx + rad * a.cos(),
            y: cy + rad * a.sin(),
            vx: a.cos() * 1.9,
            vy: a.sin() * 1.9 - 0.8,
            life: 26,
            col: if (i % 2) == 0 { col_gold_bright } else { col_terracotta },
        }
        spawn_crumbs_loop(cx, cy, rad, rot, step_a, i + 1, n, List.append(acc, c))
    }

spawn_crumbs : F32, F32, F32, I32, F32 -> List(Crumb)
spawn_crumbs = |cx, cy, rad, sides, rot| {
    n = if sides > 16 { 16 } else if sides < 4 { 4 } else { sides }
    spawn_crumbs_loop(cx, cy, rad, rot, 2.0 * pi / n.to_f32(), 0, n, [])
}

step_pie : Bool, Bool, Bool, Bool, Bool, PieState -> { st : PieState, sfx : List(Str), outcome : Outcome }
step_pie = |left, right, a_pressed, b_pressed, start_pressed, st| {
    rot_delta = (if right { 0.035 } else { 0.0 }) - (if left { 0.035 } else { 0.0 })
    target_p = perimeter_in_widths(st.stage)
    next_disp = st.display_perim + (target_p - st.display_perim) * 0.18
    next_crumbs = decay_crumbs(st.crumbs, 0, [])
    base = {
        ..st,
        rot: st.rot + rot_delta,
        slice_anim: if st.slice_anim > 0 { st.slice_anim - 1 } else { 0 },
        display_perim: next_disp,
        crumbs: next_crumbs,
    }

    if a_pressed or start_pressed {
        if st.stage < 4 {
            old_sides = sides_for_stage(st.stage)
            old_poly_r = 37.0 / (pi / old_sides.to_f32()).cos()
            new_stage = st.stage + 1
            crumbs = spawn_crumbs(192.0, 84.0, old_poly_r, old_sides, base.rot)
            sfx = if new_stage == 4 { ["slice", "smudge", "fanfare"] } else { ["slice"] }
            { st: { ..base, stage: new_stage, slice_anim: 20, crumbs }, sfx, outcome: Ongoing }
        } else {
            { st: base, sfx: ["fanfare"], outcome: Completed }
        }
    } else if b_pressed and st.stage > 0 {
        { st: { ..base, stage: st.stage - 1 }, sfx: ["boing"], outcome: Ongoing }
    } else {
        { st: base, sfx: [], outcome: Ongoing }
    }
}

append_corner_dots : List(Canvas.Draw), F32, F32, F32, F32, F32, F32, I32, I32 -> List(Canvas.Draw)
append_corner_dots = |acc, cx, cy, poly_r, rot, step_a, dot_r, i, count|
    if i >= count {
        acc
    } else {
        a = rot + step_a * i.to_f32()
        next = List.append(acc, Canvas.circle(cx + poly_r * a.cos(), cy + poly_r * a.sin(), dot_r, col_gold_bright, True))
        append_corner_dots(next, cx, cy, poly_r, rot, step_a, dot_r, i + 1, count)
    }

append_pie_sparkles : List(Canvas.Draw), F32, F32, F32, F32, I32 -> List(Canvas.Draw)
append_pie_sparkles = |acc, cx, cy, rad, rot, i|
    if i >= 6 {
        acc
    } else {
        a = rot + i.to_f32() * (2.0 * pi / 6.0)
        next = List.append(acc, Canvas.sprite("sparkle", cx + rad * a.cos(), cy + rad * a.sin(), Center, False, False, 1.0))
        append_pie_sparkles(next, cx, cy, rad, rot, i + 1)
    }

append_crumbs : List(Canvas.Draw), List(Crumb), U64 -> List(Canvas.Draw)
append_crumbs = |acc, items, idx|
    match List.get(items, idx) {
        Ok(c) => append_crumbs(List.append(acc, Canvas.rect(c.x - 2.0, c.y - 2.0, 4.0, 4.0, c.col)), items, idx + 1)
        Err(_) => acc
    }

append_square_label : List(Canvas.Draw), F32, F32, F32, F32 -> List(Canvas.Draw)
append_square_label = |acc, cx, cy, dist, ang| {
    lx = cx + dist * ang.cos()
    ly = cy + dist * ang.sin()
    a1 = List.append(acc, Canvas.circle(lx, ly, 6.0, col_ink, True))
    List.append(a1, Canvas.text("1", lx, ly - 3.0, col_gold_bright, Center, 1))
}

render_pie : I32, PieState -> List(Canvas.Draw)
render_pie = |tick, st| {
    sides = sides_for_stage(st.stage)
    cx = 192.0
    cy = 84.0
    pie_r = 37.0
    poly_r = pie_r / (pi / sides.to_f32()).cos()

    poly_col =
        if st.stage == 0 {
            col_terracotta
        } else if st.stage == 1 {
            col_amber
        } else if st.stage == 2 {
            col_sage
        } else if st.stage == 3 {
            col_teal_bright
        } else {
            col_gold_bright
        }

    crust = Color.rgb(229, 166, 87)

    d0 = [
        Canvas.rect(0.0, 0.0, 384.0, 22.0, col_ink),
        Canvas.rect(0.0, 21.0, 384.0, 1.0, col_sage),
        Canvas.text("CH 2: CHOP THE BOX", 10.0, 7.0, col_gold, Left, 1),
        Canvas.text("${I32.to_str(sides)} SIDES = ${format_two_decimals(st.display_perim)} WIDTHS", 374.0, 7.0, col_cream, Right, 1),
        Canvas.rect(0.0, 22.0, 384.0, 158.0, col_cream),
        Canvas.rect(0.0, 22.0, 8.0, 158.0, col_cream_dark),
        Canvas.rect(376.0, 22.0, 8.0, 158.0, col_cream_dark),
        # Berry pie + lattice + 1 WIDTH bar
        Canvas.circle(cx, cy, pie_r + 2.0, col_ink, True),
        Canvas.circle(cx, cy, pie_r, crust, True),
        Canvas.circle(cx, cy, pie_r - 5.0, col_berry, True),
        Canvas.line(cx - 22.0, cy - 14.0, cx + 22.0, cy - 14.0, 2.0, crust),
        Canvas.line(cx - 22.0, cy + 14.0, cx + 22.0, cy + 14.0, 2.0, crust),
        Canvas.line(cx - 14.0, cy - 22.0, cx - 14.0, cy + 22.0, 2.0, crust),
        Canvas.line(cx + 14.0, cy - 22.0, cx + 14.0, cy + 22.0, 2.0, crust),
        Canvas.line(cx - pie_r, cy, cx + pie_r, cy, 4.0, col_ink),
        Canvas.line(cx - pie_r, cy, cx + pie_r, cy, 2.0, col_teal_bright),
        Canvas.rect(cx - 24.0, cy - 5.0, 48.0, 10.0, col_ink),
        Canvas.text("1 WIDTH", cx, cy - 3.0, col_teal_bright, Center, 1),
    ]

    d1 = append_polygon(d0, cx, cy, poly_r, sides, st.rot, 4.0, col_ink)
    d2 = append_polygon(d1, cx, cy, poly_r, sides, st.rot, 2.0, poly_col)

    d3 =
        if st.stage == 0 {
            s1 = append_square_label(d2, cx, cy, pie_r + 10.0, st.rot + pi / 4.0)
            s2 = append_square_label(s1, cx, cy, pie_r + 10.0, st.rot + 3.0 * pi / 4.0)
            s3 = append_square_label(s2, cx, cy, pie_r + 10.0, st.rot + 5.0 * pi / 4.0)
            append_square_label(s3, cx, cy, pie_r + 10.0, st.rot + 7.0 * pi / 4.0)
        } else {
            d2
        }

    d4 =
        if st.stage < 4 {
            dot_r = if (tick % 24) < 12 { 3.0 } else { 2.0 }
            cnt = if sides > 16 { 16 } else { sides }
            append_corner_dots(d3, cx, cy, poly_r, st.rot, 2.0 * pi / sides.to_f32(), dot_r, 0, cnt)
        } else {
            append_pie_sparkles(d3, cx, cy, pie_r + 9.0, st.rot, 0)
        }

    d5 =
        if st.slice_anim > 0 {
            sx = cx - 56.0 + (20 - st.slice_anim).to_f32() * 5.6
            s1 = List.append(d4, Canvas.line(sx, 36.0, sx - 18.0, 132.0, 3.0, col_gold_bright))
            List.append(s1, Canvas.sprite("ruler", sx, 84.0, Center, False, False, 2.0))
        } else {
            d4
        }

    d6 = append_crumbs(d5, st.crumbs, 0)

    arch_bob = if st.slice_anim > 0 { -4.0 } else { (tick.to_f32() * 0.08).sin() * 1.5 }
    d7 = append_box(d6, 14.0, 30.0, 86.0, 42.0, col_dark_olive, col_ink, col_gold)
    d8 = List.append(d7, Canvas.text("SIDES", 57.0, 36.0, col_sage, Center, 1))
    d9 = List.append(d8, Canvas.text(I32.to_str(sides), 57.0, 48.0, col_gold_bright, Center, 2))
    d10 = List.append(d9, Canvas.sprite("archimedes_npc", 56.0, 102.0 + arch_bob, Center, False, False, 3.0))
    d11 = List.append(d10, Canvas.sprite("ruler", 78.0, 98.0 + arch_bob, Center, False, False, 2.0))

    right_status =
        if st.stage == 0 {
            "TOO BIG!"
        } else if st.stage == 1 {
            "SHRINKING!"
        } else if st.stage == 2 {
            "CLOSER!"
        } else if st.stage == 3 {
            "SO CLOSE!"
        } else {
            "THAT'S PI!"
        }
    d12 = append_box(d11, 284.0, 30.0, 86.0, 88.0, col_dark_olive, col_ink, poly_col)
    d13 = List.append(d12, Canvas.text("AROUND BOX", 327.0, 38.0, col_cream, Center, 1))
    d14 = List.append(d13, Canvas.text(format_two_decimals(st.display_perim), 327.0, 54.0, poly_col, Center, 2))
    d15 = List.append(d14, Canvas.text("WIDTHS", 327.0, 76.0, col_sage, Center, 1))
    d16 = List.append(d15, Canvas.rect(292.0, 90.0, 70.0, 1.0, col_mid_olive))
    d17 = List.append(d16, Canvas.text(right_status, 327.0, 98.0, poly_col, Center, 1))

    d18 = append_width_ruler(d17, 42.0, 146.0, 300.0, st.display_perim, 4.0, True, col_ink)

    txt =
        if st.stage == 0 {
            { l1: "A SQUARE BOX IS 4 WIDTHS AROUND - TOO BIG!", l2: "CHOP THE SPIKY CORNERS TO SHRINK IT TOWARD PI!", a: "CHOP TO 8!" }
        } else if st.stage == 1 {
            { l1: "8 SIDES = 3.31 WIDTHS! IT SHRANK A LOT!", l2: "STILL A BIT SPIKY - CHOP CORNERS AGAIN!", a: "CHOP TO 16!" }
        } else if st.stage == 2 {
            { l1: "16 SIDES = 3.18 WIDTHS! GETTING SMOOTHER!", l2: "CHOP AGAIN TO HUG THE PIE CLOSER!", a: "CHOP TO 32!" }
        } else if st.stage == 3 {
            { l1: "32 SIDES = 3.15 WIDTHS! ALMOST A CIRCLE!", l2: "ONE LAST CHOP TO LOCK ONTO 3.14 (PI)!", a: "CHOP TO 64!" }
        } else {
            { l1: "64 SIDES = 3.14 WIDTHS! HUGS THE PIE TIGHT!", l2: "PI IS ALWAYS LESS THAN 4: IT'S 3 + A TINY BIT!", a: "UNLOCK CH 3!" }
        }

    c1 = append_button_cap([], 59.0, 218.0, "A", col_btn_a)
    c2 = List.append(c1, Canvas.text(txt.a, 73.0, 219.0, col_gold_bright, Left, 1))
    c3 = append_button_cap(c2, 176.0, 218.0, "B", col_btn_b)
    c4 = List.append(c3, Canvas.text("UN-CHOP", 190.0, 219.0, col_cream, Left, 1))
    c5 = List.append(c4, Canvas.text("SEL:HUB", 320.0, 219.0, col_sage, Left, 1))
    append_pip_banner(d18, txt.l1, txt.l2, st.stage == 4, tick, c5)
}

# ==============================================================================
# CHAPTER 3: RIBBON SHOP
# ==============================================================================

init_ribbon : RibbonState
init_ribbon = {
    order: 0,
    cursor: 0,
    custom_widths: 2.0,
    wrap_result: NoTestYet,
    wiggle_timer: 0,
    wheel_spin: 0.0,
}

choice_option : I32, I32 -> { label : Str, widths : F32 }
choice_option = |order_idx, idx|
    if order_idx == 0 {
        if idx == 0 {
            { label: "2 WIDTHS", widths: 2.0 }
        } else if idx == 1 {
            { label: "3 WIDTHS", widths: 3.0 }
        } else if idx == 2 {
            { label: "3 + A BIT (PI)", widths: pi }
        } else {
            { label: "4 WIDTHS", widths: 4.0 }
        }
    } else {
        if idx == 0 {
            { label: "3 WIDTHS", widths: 3.0 }
        } else if idx == 1 {
            { label: "4 WIDTHS", widths: 4.0 }
        } else if idx == 2 {
            { label: "2 WIDTHS", widths: 2.0 }
        } else {
            { label: "3 + A BIT (PI)", widths: pi }
        }
    }

step_ribbon : Bool, Bool, Bool, Bool, Bool, Bool, RibbonState -> { st : RibbonState, sfx : List(Str), outcome : Outcome }
step_ribbon = |left, right, up_pressed, down_pressed, a_pressed, start_pressed, st| {
    is_perfect =
        match st.wrap_result {
            ResultPerfect => True
            _ => False
        }
    base = {
        ..st,
        wiggle_timer: if st.wiggle_timer > 0 { st.wiggle_timer - 1 } else { 0 },
        wheel_spin: if is_perfect { st.wheel_spin + 0.035 } else { st.wheel_spin },
    }

    match st.wrap_result {
        Wrapping(cur, target) => {
            next_cur = min_f32(target, cur + 0.14)
            if next_cur >= target {
                if target < 3.04 {
                    { st: { ..base, wrap_result: ResultTooShort(target), wiggle_timer: 24 }, sfx: ["boing"], outcome: Ongoing }
                } else if target > 3.26 {
                    { st: { ..base, wrap_result: ResultTooLong(target), wiggle_timer: 24 }, sfx: ["boing"], outcome: Ongoing }
                } else {
                    { st: { ..base, wrap_result: ResultPerfect }, sfx: ["smudge", "fanfare"], outcome: Ongoing }
                }
            } else {
                { st: { ..base, wrap_result: Wrapping(next_cur, target) }, sfx: [], outcome: Ongoing }
            }
        }
        ResultPerfect =>
            if a_pressed or start_pressed {
                if st.order < 2 {
                    {
                        st: { order: st.order + 1, cursor: 0, custom_widths: 2.0, wrap_result: NoTestYet, wiggle_timer: 0, wheel_spin: 0.0 },
                        sfx: ["door"],
                        outcome: Ongoing,
                    }
                } else {
                    { st: base, sfx: ["fanfare"], outcome: Completed }
                }
            } else {
                { st: base, sfx: [], outcome: Ongoing }
            }
        _ =>
            if st.order < 2 {
                next_cur =
                    if up_pressed {
                        (st.cursor + 3) % 4
                    } else if down_pressed {
                        (st.cursor + 1) % 4
                    } else {
                        st.cursor
                    }
                moved = next_cur != st.cursor
                moved_st = {
                    ..base,
                    cursor: next_cur,
                    wrap_result: if moved { NoTestYet } else { base.wrap_result },
                }
                if a_pressed or start_pressed {
                    chosen = choice_option(st.order, next_cur)
                    { st: { ..moved_st, wrap_result: Wrapping(0.0, chosen.widths) }, sfx: ["thunk"], outcome: Ongoing }
                } else {
                    { st: moved_st, sfx: if moved { ["tick"] } else { [] }, outcome: Ongoing }
                }
            } else {
                delta = (if right { 0.035 } else { 0.0 }) - (if left { 0.035 } else { 0.0 })
                next_w = clamp_f32(1.0, 4.4, st.custom_widths + delta)
                changed = (next_w - st.custom_widths).abs() > 0.001
                moved_st = {
                    ..base,
                    custom_widths: next_w,
                    wrap_result: if changed { NoTestYet } else { base.wrap_result },
                }
                if a_pressed or start_pressed {
                    { st: { ..moved_st, wrap_result: Wrapping(0.0, next_w) }, sfx: ["thunk"], outcome: Ongoing }
                } else {
                    { st: moved_st, sfx: [], outcome: Ongoing }
                }
            }
    }
}

append_wrap_seg : List(Canvas.Draw), F32, F32, F32, F32, F32, F32, U32 -> List(Canvas.Draw)
append_wrap_seg = |acc, cx, cy, arc_rad, active_w, s_start, s_end, col|
    if active_w > s_start {
        start_a = -pi / 2.0
        a0 = start_a + s_start * 2.0
        a1 = start_a + min_f32(active_w, s_end) * 2.0
        s1 = append_arc(acc, cx, cy, arc_rad, a0, a1, 14, 5.0, col_ink)
        append_arc(s1, cx, cy, arc_rad, a0, a1, 14, 3.0, col)
    } else {
        acc
    }

append_wrapped_ribbon : List(Canvas.Draw), F32, F32, F32, WrapResult, I32 -> List(Canvas.Draw)
append_wrapped_ribbon = |acc, cx, cy, rad, res, tick| {
    active_w =
        match res {
            NoTestYet => 0.0
            Wrapping(cur, _) => cur
            ResultTooShort(w) => w
            ResultTooLong(w) => w
            ResultPerfect => pi
        }
    if active_w <= 0.01 {
        acc
    } else {
        arc_rad = rad + 4.0
        start_a = -pi / 2.0
        a1 = append_wrap_seg(acc, cx, cy, arc_rad, active_w, 0.0, 1.0, col_teal)
        a2 = append_wrap_seg(a1, cx, cy, arc_rad, active_w, 1.0, 2.0, col_amber)
        a3 = append_wrap_seg(a2, cx, cy, arc_rad, active_w, 2.0, 3.0, col_terracotta)
        a4 = append_wrap_seg(a3, cx, cy, arc_rad, active_w, 3.0, pi, col_gold_bright)

        match res {
            ResultTooShort(w) => {
                gap_col = if (tick % 20) < 10 { col_btn_a } else { col_gold_bright }
                g1 = append_arc(a4, cx, cy, arc_rad, start_a + w * 2.0, start_a + 2.0 * pi, 10, 4.0, gap_col)
                g2 = List.append(g1, Canvas.rect(cx - 26.0, cy - rad - 18.0, 52.0, 11.0, col_ink))
                List.append(g2, Canvas.text("GAP!", cx, cy - rad - 16.0, gap_col, Center, 1))
            }
            ResultTooLong(w) => {
                extra_px = min_f32(46.0, (w - pi) * 44.0)
                sway = (tick.to_f32() * 0.25).sin() * 5.0
                t1 = List.append(a4, Canvas.line(cx, cy - arc_rad, cx + extra_px, cy - arc_rad - 10.0 + sway, 5.0, col_ink))
                t2 = List.append(t1, Canvas.line(cx, cy - arc_rad, cx + extra_px, cy - arc_rad - 10.0 + sway, 3.0, col_btn_a))
                t3 = List.append(t2, Canvas.rect(cx - 32.0, cy - rad - 22.0, 64.0, 11.0, col_ink))
                List.append(t3, Canvas.text("TOO LONG!", cx, cy - rad - 20.0, col_btn_a, Center, 1))
            }
            ResultPerfect => {
                p1 = List.append(a4, Canvas.sprite("sparkle", cx - rad - 8.0, cy - 10.0, Center, False, False, 2.0))
                p2 = List.append(p1, Canvas.sprite("sparkle", cx + rad + 8.0, cy - 10.0, Center, False, False, 2.0))
                List.append(p2, Canvas.sprite("sparkle", cx, cy - rad - 12.0, Center, False, False, 2.0))
            }
            _ => a4
        }
    }
}

append_choice_cards : List(Canvas.Draw), RibbonState, I32 -> List(Canvas.Draw)
append_choice_cards = |acc, st, idx|
    if idx >= 4 {
        acc
    } else {
        opt = choice_option(st.order, idx)
        y = 32.0 + idx.to_f32() * 35.0
        sel = st.cursor == idx
        bg = if sel { col_dark_olive } else { Color.rgb(53, 74, 60) }
        bdr = if sel { col_gold_bright } else { col_sage }
        lbl = if sel { "> ${opt.label}" } else { "  ${opt.label}" }
        lbl_col = if sel { col_gold_bright } else { col_cream }

        mini_x = 206.0
        mini_y = y + 16.0
        unit = 34.0
        w1 = min_f32(unit, opt.widths * unit)
        w2 = max_f32(0.0, min_f32(unit, (opt.widths - 1.0) * unit))
        w3 = max_f32(0.0, min_f32(unit, (opt.widths - 2.0) * unit))
        w_bit = max_f32(0.0, min_f32((pi - 3.0) * unit, (opt.widths - 3.0) * unit))
        w_over = max_f32(0.0, (opt.widths - pi) * unit)

        a1 = append_box(acc, 196.0, y, 176.0, 31.0, bg, col_ink, bdr)
        a2 = List.append(a1, Canvas.text(lbl, 204.0, y + 5.0, lbl_col, Left, 1))
        a3 = List.append(a2, Canvas.rect(mini_x, mini_y, unit * 4.0, 9.0, Color.rgb(26, 40, 32)))
        a4 = List.append(a3, Canvas.rect(mini_x, mini_y, w1, 9.0, col_teal))
        a5 = List.append(a4, Canvas.rect(mini_x + unit, mini_y, w2, 9.0, col_amber))
        a6 = List.append(a5, Canvas.rect(mini_x + unit * 2.0, mini_y, w3, 9.0, col_terracotta))
        a7 = List.append(a6, Canvas.rect(mini_x + unit * 3.0, mini_y, w_bit, 9.0, col_gold_bright))
        a8 = List.append(a7, Canvas.rect(mini_x + pi * unit, mini_y, w_over, 9.0, col_over))
        append_choice_cards(a8, st, idx + 1)
    }

append_ferris_spokes : List(Canvas.Draw), F32, F32, F32, F32, I32 -> List(Canvas.Draw)
append_ferris_spokes = |acc, cx, cy, rad, spin, i|
    if i >= 8 {
        acc
    } else {
        a = spin + i.to_f32() * (2.0 * pi / 8.0)
        px = cx + rad * a.cos()
        py = cy + rad * a.sin()
        pod_col = if (i % 2) == 0 { col_terracotta } else { col_teal }
        a1 = List.append(acc, Canvas.line(cx, cy, px, py, 2.0, col_wood_dark))
        a2 = List.append(a1, Canvas.circle(px, py, 4.0, col_ink, True))
        a3 = List.append(a2, Canvas.circle(px, py, 2.5, pod_col, True))
        append_ferris_spokes(a3, cx, cy, rad, spin, i + 1)
    }

render_ribbon : I32, RibbonState -> List(Canvas.Draw)
render_ribbon = |tick, st| {
    wiggle = if st.wiggle_timer > 0 { (st.wiggle_timer.to_f32() * 1.5).sin() * 4.0 } else { 0.0 }
    is_perfect =
        match st.wrap_result {
            ResultPerfect => True
            _ => False
        }

    if st.order < 2 {
        order_name = if st.order == 0 { "BIRTHDAY CAKE" } else { "KOI POND" }
        cx = 104.0 + wiggle
        cy = 100.0
        rad = if st.order == 0 { 40.0 } else { 44.0 }

        d0 = [
            Canvas.rect(0.0, 0.0, 384.0, 22.0, col_ink),
            Canvas.rect(0.0, 21.0, 384.0, 1.0, col_sage),
            Canvas.text("CH 3: RIBBON SHOP", 10.0, 7.0, col_gold, Left, 1),
            Canvas.text("ORDER ${I32.to_str(st.order + 1)}/3: ${order_name}", 374.0, 7.0, col_cream, Right, 1),
            Canvas.rect(0.0, 22.0, 384.0, 158.0, col_sand),
        ]

        d1 =
            if st.order == 0 {
                pink = Color.rgb(242, 154, 176)
                frost = Color.rgb(255, 243, 230)
                List.concat(d0, [
                    Canvas.circle(cx, cy, rad + 2.0, col_ink, True),
                    Canvas.circle(cx, cy, rad, pink, True),
                    Canvas.circle(cx, cy, rad - 6.0, frost, True),
                    Canvas.circle(cx - 14.0, cy - 12.0, 3.0, col_teal, True),
                    Canvas.circle(cx + 15.0, cy - 10.0, 3.0, col_gold, True),
                    Canvas.circle(cx - 12.0, cy + 14.0, 3.0, col_amber, True),
                    Canvas.circle(cx + 14.0, cy + 12.0, 3.0, pink, True),
                    Canvas.circle(cx, cy, 6.0, col_terracotta, True),
                    Canvas.circle(cx, cy, 3.0, col_gold_bright, True),
                ])
            } else {
                List.concat(d0, [
                    Canvas.circle(cx, cy, rad + 2.0, col_ink, True),
                    Canvas.circle(cx, cy, rad, Color.rgb(123, 138, 130), True),
                    Canvas.circle(cx, cy, rad - 5.0, Color.rgb(59, 142, 165), True),
                    Canvas.circle(cx - 14.0, cy - 12.0, 9.0, col_mid_olive, True),
                    Canvas.circle(cx + 16.0, cy + 10.0, 7.0, col_sage, True),
                    Canvas.circle(cx + 8.0, cy - 12.0, 4.0, col_amber, True),
                    Canvas.circle(cx + 12.0, cy - 10.0, 3.0, col_terracotta, True),
                ])
            }

        d2 = List.concat(d1, [
            Canvas.line(cx - rad, cy, cx + rad, cy, 4.0, col_ink),
            Canvas.line(cx - rad, cy, cx + rad, cy, 2.0, col_teal_bright),
            Canvas.rect(cx - 24.0, cy - 5.0, 48.0, 10.0, col_ink),
            Canvas.text("1 WIDTH", cx, cy - 3.0, col_teal_bright, Center, 1),
        ])
        d3 = append_wrapped_ribbon(d2, cx, cy, rad, st.wrap_result, tick)
        d4 = append_choice_cards(d3, st, 0)

        txt =
            match st.wrap_result {
                ResultTooShort(w) =>
                    if w < 2.5 {
                        { l1: "BOING! 2 WIDTHS IS WAY TOO SHORT - HUGE GAP!", l2: "PICK A LONGER RIBBON AND TRY AGAIN!", a: "TEST RIBBON" }
                    } else {
                        { l1: "SO CLOSE! 3 WIDTHS LEAVES A TINY GAP!", l2: "CIRCLES NEED 3 WIDTHS + A TINY BIT!", a: "TEST RIBBON" }
                    }
                ResultTooLong(_) =>
                    { l1: "WHOA! 4 WIDTHS IS TOO LONG - FLOPPY EXTRA TAIL!", l2: "CIRCLES ARE LESS THAN 4 WIDTHS! TRY AGAIN!", a: "TEST RIBBON" }
                ResultPerfect =>
                    {
                        l1: "PERFECT FIT! PI = 3 WIDTHS + A TINY BIT!",
                        l2: "NO GAP AND NO EXTRA TAIL!",
                        a: if st.order == 0 { "NEXT: KOI POND!" } else { "FINAL: FERRIS WHEEL!" },
                    }
                _ =>
                    { l1: "HOW MUCH RIBBON FITS AROUND THIS ${order_name}?", l2: "PICK A LENGTH AND WATCH IT WRAP!", a: "WRAP TEST!" }
            }

        c1 = append_button_cap([], 59.0, 218.0, "A", col_btn_a)
        c2 = List.append(c1, Canvas.text(txt.a, 73.0, 219.0, col_gold_bright, Left, 1))
        c3 = List.append(c2, Canvas.text("UP/DN PICK", 226.0, 219.0, col_cream, Left, 1))
        c4 = List.append(c3, Canvas.text("SEL:HUB", 320.0, 219.0, col_sage, Left, 1))
        append_pip_banner(d4, txt.l1, txt.l2, is_perfect, tick, c4)
    } else {
        # Order 3: Giant Ferris Wheel custom light-rope!
        cx = 192.0 + wiggle
        cy = 76.0
        rad = 38.0

        d0 = [
            Canvas.rect(0.0, 0.0, 384.0, 22.0, col_ink),
            Canvas.rect(0.0, 21.0, 384.0, 1.0, col_sage),
            Canvas.text("CH 3: RIBBON SHOP", 10.0, 7.0, col_gold, Left, 1),
            Canvas.text("ORDER 3/3: FERRIS WHEEL", 374.0, 7.0, col_cream, Right, 1),
            Canvas.rect(0.0, 22.0, 384.0, 158.0, Color.rgb(36, 59, 44)),
            Canvas.line(cx, cy, cx - 24.0, cy + rad + 12.0, 4.0, col_ink),
            Canvas.line(cx, cy, cx + 24.0, cy + rad + 12.0, 4.0, col_ink),
            Canvas.circle(cx, cy, rad + 1.0, col_ink, False),
            Canvas.circle(cx, cy, rad, col_wood_light, False),
        ]
        d1 = append_ferris_spokes(d0, cx, cy, rad, st.wheel_spin, 0)
        d2 = List.concat(d1, [
            Canvas.circle(cx, cy, 6.0, col_ink, True),
            Canvas.circle(cx, cy, 4.0, col_gold, True),
            Canvas.line(cx - rad, cy, cx + rad, cy, 4.0, col_ink),
            Canvas.line(cx - rad, cy, cx + rad, cy, 2.0, col_teal_bright),
            Canvas.rect(cx - 24.0, cy - 5.0, 48.0, 10.0, col_ink),
            Canvas.text("1 WIDTH", cx, cy - 3.0, col_teal_bright, Center, 1),
        ])
        d3 = append_wrapped_ribbon(d2, cx, cy, rad, st.wrap_result, tick)
        d4 = append_box(d3, 14.0, 36.0, 106.0, 54.0, col_dark_olive, col_ink, col_gold)
        d5 = List.concat(d4, [
            Canvas.text("YOUR LIGHT ROPE", 67.0, 44.0, col_cream, Center, 1),
            Canvas.text(format_two_decimals(st.custom_widths), 67.0, 58.0, col_gold_bright, Center, 2),
            Canvas.text("WIDTHS", 67.0, 78.0, col_sage, Center, 1),
        ])
        d6 = append_box(d5, 264.0, 36.0, 106.0, 54.0, col_dark_olive, col_ink, col_teal)
        d7 = List.concat(d6, [
            Canvas.text("GOAL:", 317.0, 44.0, col_teal_bright, Center, 1),
            Canvas.text("CUT JUST ENOUGH", 317.0, 58.0, col_cream, Center, 1),
            Canvas.text("FOR 1 FULL LOOP!", 317.0, 70.0, col_gold_bright, Center, 1),
        ])
        d8 = append_width_ruler(d7, 36.0, 140.0, 312.0, st.custom_widths, 4.5, is_perfect, col_cream)

        txt =
            match st.wrap_result {
                ResultTooShort(_) =>
                    { l1: "TOO SHORT! THERE'S A GAP ON THE FERRIS WHEEL!", l2: "HOLD [>] TO STRETCH JUST PAST 3 WIDTHS!", a: "WRAP TEST!" }
                ResultTooLong(_) =>
                    { l1: "TOO LONG! EXTRA ROPE IS DANGLING OFF!", l2: "HOLD [<] TO TRIM CLOSER TO 3 + A TINY BIT!", a: "WRAP TEST!" }
                ResultPerfect =>
                    { l1: "YOU NAILED IT! ${format_two_decimals(st.custom_widths)} WIDTHS = PI!", l2: "YOU KNOW HOW TO MEASURE ANY CIRCLE!", a: "GET YOUR BADGE!" }
                _ =>
                    { l1: "FINAL CHALLENGE: CUT THE ROPE YOURSELF!", l2: "USE [<] [>] TO AIM FOR 3 WIDTHS + A TINY BIT!", a: "WRAP IT!" }
            }

        c1 = append_button_cap([], 59.0, 218.0, "A", col_btn_a)
        c2 = List.append(c1, Canvas.text(txt.a, 73.0, 219.0, col_gold_bright, Left, 1))
        c3 = List.append(c2, Canvas.text("[<] [>] STRETCH", 204.0, 219.0, col_cream, Left, 1))
        c4 = List.append(c3, Canvas.text("SEL:HUB", 320.0, 219.0, col_sage, Left, 1))
        append_pip_banner(d8, txt.l1, txt.l2, is_perfect, tick, c4)
    }
}

# ==============================================================================
# MAIN LOOP, TITLE, WORKSHOP HUB, AND FINALE
# ==============================================================================

confetti_color : U64 -> U32
confetti_color = |i| {
    c = i % 6
    if c == 0 {
        col_gold
    } else if c == 1 {
        col_terracotta
    } else if c == 2 {
        col_teal
    } else if c == 3 {
        col_sage
    } else if c == 4 {
        col_highlight
    } else {
        Color.rgb(224, 140, 212)
    }
}

make_confetti : U64, U64, List(Confetti) -> List(Confetti)
make_confetti = |seed, i, acc|
    if i >= 36 {
        acc
    } else {
        h = ((seed + i * 7919) * 37) % 100000
        cx = 8.0 + ((h + i * 29) % 368).to_u32_wrap().to_f32()
        cy = ((h // 3 + i * 17) % 240).to_u32_wrap().to_f32()
        vy = 0.7 + (i % 10).to_u32_wrap().to_f32() * 0.11
        ph = ((i * 11) % 60).to_i32_wrap()
        c : Confetti
        c = { x: cx, y: cy, vy, col: confetti_color(i), phase: ph }
        make_confetti(seed, i + 1, List.append(acc, c))
    }

step_confetti : List(Confetti), U64, List(Confetti) -> List(Confetti)
step_confetti = |items, idx, acc|
    match List.get(items, idx) {
        Err(_) => acc
        Ok(c) => {
            ny = c.y + c.vy
            updated = { ..c, y: if ny > 244.0 { -4.0 } else { ny } }
            step_confetti(items, idx + 1, List.append(acc, updated))
        }
    }

init : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> Model
init = |flags| {
    s = if flags.seed == 0 { 314159.U64 } else { flags.seed.to_u64() }
    sd = Save.parse(flags.saved)
    {
        mode: ModeTitle,
        tick: 0,
        music_track: "workshop",
        progress: {
            ch1_done: Save.get_bool(sd, "ch1", False),
            ch2_done: Save.get_bool(sd, "ch2", False),
            ch3_done: Save.get_bool(sd, "ch3", False),
            badge_earned: Save.get_bool(sd, "badge", False),
        },
        hub_cursor: 0,
        hub_lock_wiggle: 0,
        roll: init_roll,
        pie: init_pie,
        ribbon: init_ribbon,
        confetti: make_confetti(s, 0, []),
        prev_pad: empty_pad,
    }
}

held_left : Input.Pad -> Bool
held_left = |p| p.left or p.lx < -0.35

held_right : Input.Pad -> Bool
held_right = |p| p.right or p.lx > 0.35

held_up : Input.Pad -> Bool
held_up = |p| p.up or p.ly < -0.35

held_down : Input.Pad -> Bool
held_down = |p| p.down or p.ly > 0.35

update : Model, Input.Pad, F32 -> { model : Model, sfx : List(Str), music : Str }
update = |m, pad, _dt_ms| {
    prev = m.prev_pad
    a_p = pad.a and !prev.a
    b_p = pad.b and !prev.b
    start_p = pad.start and !prev.start
    sel_p = pad.select and !prev.select
    left_h = held_left(pad)
    right_h = held_right(pad)
    left_p = left_h and !held_left(prev)
    right_p = right_h and !held_right(prev)
    up_p = held_up(pad) and !held_up(prev)
    down_p = held_down(pad) and !held_down(prev)

    res : { m : Model, sfx : List(Str) }
    res =
        match m.mode {
            ModeTitle =>
                if a_p or start_p {
                    { m: { ..m, mode: ModeHub, music_track: "workshop" }, sfx: ["door"] }
                } else {
                    { m, sfx: [] }
                }
            ModeHub => {
                next_cur =
                    if left_p {
                        (m.hub_cursor + 2) % 3
                    } else if right_p {
                        (m.hub_cursor + 1) % 3
                    } else {
                        m.hub_cursor
                    }
                moved = next_cur != m.hub_cursor
                base = {
                    ..m,
                    hub_cursor: next_cur,
                    hub_lock_wiggle: if m.hub_lock_wiggle > 0 { m.hub_lock_wiggle - 1 } else { 0 },
                }
                if a_p or start_p {
                    if next_cur == 0 {
                        { m: { ..base, mode: ModeRoll, music_track: "wheel", roll: init_roll }, sfx: ["door"] }
                    } else if next_cur == 1 {
                        if m.progress.ch1_done {
                            { m: { ..base, mode: ModePie, music_track: "pie", pie: init_pie }, sfx: ["door"] }
                        } else {
                            { m: { ..base, hub_lock_wiggle: 24 }, sfx: ["boing"] }
                        }
                    } else {
                        if m.progress.ch2_done {
                            { m: { ..base, mode: ModeRibbon, music_track: "parlor", ribbon: init_ribbon }, sfx: ["door"] }
                        } else {
                            { m: { ..base, hub_lock_wiggle: 24 }, sfx: ["boing"] }
                        }
                    }
                } else {
                    { m: base, sfx: if moved { ["tick"] } else { [] } }
                }
            }
            ModeRoll =>
                if sel_p {
                    { m: { ..m, mode: ModeHub, music_track: "workshop" }, sfx: ["door"] }
                } else {
                    r = step_roll(left_h, right_h, pad.a, a_p, start_p, m.roll)
                    match r.outcome {
                        Ongoing => { m: { ..m, roll: r.st }, sfx: r.sfx }
                        Completed => {
                            p = m.progress
                            {
                                m: { ..m, mode: ModeHub, music_track: "workshop", progress: { ..p, ch1_done: True }, hub_cursor: 1, roll: r.st },
                                sfx: r.sfx,
                            }
                        }
                    }
                }
            ModePie =>
                if sel_p {
                    { m: { ..m, mode: ModeHub, music_track: "workshop" }, sfx: ["door"] }
                } else {
                    r = step_pie(left_h, right_h, a_p, b_p, start_p, m.pie)
                    match r.outcome {
                        Ongoing => { m: { ..m, pie: r.st }, sfx: r.sfx }
                        Completed => {
                            p = m.progress
                            {
                                m: { ..m, mode: ModeHub, music_track: "workshop", progress: { ..p, ch2_done: True }, hub_cursor: 2, pie: r.st },
                                sfx: r.sfx,
                            }
                        }
                    }
                }
            ModeRibbon =>
                if sel_p {
                    { m: { ..m, mode: ModeHub, music_track: "workshop" }, sfx: ["door"] }
                } else {
                    r = step_ribbon(left_h, right_h, up_p, down_p, a_p, start_p, m.ribbon)
                    match r.outcome {
                        Ongoing => { m: { ..m, ribbon: r.st }, sfx: r.sfx }
                        Completed => {
                            p = m.progress
                            {
                                m: { ..m, mode: ModeFinale, music_track: "finale", progress: { ..p, ch3_done: True, badge_earned: True }, ribbon: r.st },
                                sfx: r.sfx,
                            }
                        }
                    }
                }
            ModeFinale => {
                next_conf = step_confetti(m.confetti, 0, [])
                if a_p or start_p {
                    {
                        m: {
                            ..m,
                            mode: ModeHub,
                            music_track: "workshop",
                            progress: { ch1_done: False, ch2_done: False, ch3_done: False, badge_earned: True },
                            hub_cursor: 0,
                            roll: init_roll,
                            pie: init_pie,
                            ribbon: init_ribbon,
                            confetti: next_conf,
                        },
                        sfx: ["door"],
                    }
                } else if b_p {
                    { m: { ..m, mode: ModeHub, music_track: "workshop", confetti: next_conf }, sfx: ["door"] }
                } else {
                    { m: { ..m, confetti: next_conf }, sfx: [] }
                }
            }
        }

    final_m = { ..res.m, tick: m.tick + 1, prev_pad: pad }
    { model: final_m, sfx: res.sfx, music: final_m.music_track }
}

render_title : Model -> List(Canvas.Draw)
render_title = |m| {
    cycle = m.tick % 180
    demo_roll = if cycle < 110 { cycle.to_f32() / 110.0 } else { 1.0 }
    demo_r = 16.0
    demo_d = demo_r * 2.0
    demo_x0 = 136.0
    demo_y = 142.0
    demo_cx = demo_x0 + demo_roll * demo_d * pi
    demo_rot = demo_roll * 2.0 * pi
    pulse_col = if (m.tick % 36) < 18 { col_gold_bright } else { col_gold }
    pip_spr = if (m.tick % 50) < 25 { "pip_idle" } else { "pip_happy" }
    stage_bg = Color.rgb(43, 66, 52)
    spoke_a = pi / 2.0 + demo_rot

    d0 = [
        Canvas.rect(0.0, 0.0, 384.0, 240.0, col_dark_olive),
        Canvas.rect(6.0, 6.0, 372.0, 228.0, col_ink),
        Canvas.rect(8.0, 8.0, 368.0, 224.0, col_cream),
        Canvas.rect(12.0, 12.0, 360.0, 216.0, col_cream_dark),
        Canvas.rect(14.0, 14.0, 356.0, 212.0, col_cream),
        Canvas.sprite("pi_symbol", 64.0, 42.0, Center, False, False, 2.0),
        Canvas.sprite("pi_symbol", 320.0, 42.0, Center, False, False, 2.0),
        Canvas.text("PI-CRAFT", 194.0, 26.0, col_amber, Center, 4),
        Canvas.text("PI-CRAFT", 192.0, 24.0, col_ink, Center, 4),
        Canvas.rect(46.0, 58.0, 292.0, 15.0, col_dark_olive),
        Canvas.text("PI = 3 WIDTHS + A TINY BIT (3.14!)", 192.0, 62.0, col_gold_bright, Center, 1),
        Canvas.rect(32.0, 82.0, 320.0, 90.0, col_dark_olive),
        Canvas.rect(34.0, 84.0, 316.0, 86.0, stage_bg),
        Canvas.sprite(pip_spr, 78.0, 134.0 + (m.tick.to_f32() * 0.1).sin() * 2.0, Center, False, False, 3.0),
        Canvas.text("PIP", 78.0, 158.0, col_cream, Center, 1),
        Canvas.rect(demo_x0, demo_y, demo_d, 12.0, col_teal),
        Canvas.rect(demo_x0 + demo_d, demo_y, demo_d, 12.0, col_amber),
        Canvas.rect(demo_x0 + demo_d * 2.0, demo_y, demo_d, 12.0, col_terracotta),
        Canvas.rect(demo_x0 + demo_d * 3.0, demo_y, demo_d * 0.14159, 12.0, col_gold_bright),
        Canvas.rect(demo_x0 + demo_d * 3.0 + demo_d * 0.14159, demo_y, demo_d * 0.86, 12.0, Color.rgb(31, 48, 38)),
        Canvas.text("1", demo_x0 + demo_d * 0.5, demo_y + 3.0, col_ink, Center, 1),
        Canvas.text("2", demo_x0 + demo_d * 1.5, demo_y + 3.0, col_ink, Center, 1),
        Canvas.text("3", demo_x0 + demo_d * 2.5, demo_y + 3.0, col_ink, Center, 1),
        Canvas.text("3.14!", demo_x0 + demo_d * pi, demo_y + 15.0, col_gold_bright, Center, 1),
        Canvas.rect(demo_x0, demo_y - 3.0, demo_cx - demo_x0, 3.0, col_gold_bright),
        Canvas.circle(demo_cx, demo_y - demo_r, demo_r + 1.0, col_ink, True),
        Canvas.circle(demo_cx, demo_y - demo_r, demo_r, col_wood_light, True),
        Canvas.circle(demo_cx, demo_y - demo_r, demo_r - 4.0, stage_bg, True),
        Canvas.line(demo_cx, demo_y - demo_r, demo_cx + (demo_r - 2.0) * spoke_a.cos(), demo_y - demo_r + (demo_r - 2.0) * spoke_a.sin(), 2.0, col_gold_bright),
        Canvas.circle(demo_cx + demo_r * spoke_a.cos(), demo_y - demo_r + demo_r * spoke_a.sin(), 3.0, col_gold_bright, True),
    ]
    d1 = append_box(d0, 96.0, 182.0, 192.0, 32.0, col_dark_olive, col_ink, col_gold)
    d2 = append_button_cap(d1, 128.0, 193.0, "A", col_btn_a)
    d3 = List.append(d2, Canvas.text("START QUEST!", 146.0, 194.0, pulse_col, Left, 1))
    if m.progress.badge_earned {
        d4 = List.append(d3, Canvas.sprite("badge", 58.0, 198.0, Center, False, False, 2.0))
        List.append(d4, Canvas.sprite("badge", 326.0, 198.0, Center, False, False, 2.0))
    } else {
        d3
    }
}

hub_card_x : I32 -> F32
hub_card_x = |idx| if idx == 0 { 68.0 } else if idx == 1 { 192.0 } else { 316.0 }

append_door_card : List(Canvas.Draw), Model, I32, Str, Str, Bool, Bool, U32 -> List(Canvas.Draw)
append_door_card = |acc, m, idx, title, sub, unlocked, done, accent| {
    cx = hub_card_x(idx)
    sel = m.hub_cursor == idx
    wiggle = if sel and m.hub_lock_wiggle > 0 { (m.hub_lock_wiggle.to_f32() * 1.4).sin() * 3.0 } else { 0.0 }
    x = cx - 52.0 + wiggle
    bdr = if sel { col_gold_bright } else if unlocked { col_sage } else { Color.rgb(74, 88, 80) }
    fill = if unlocked { accent } else { Color.rgb(39, 54, 45) }
    t_col = if sel { col_gold_bright } else { col_cream }

    a1 = append_box(acc, x, 34.0, 104.0, 94.0, col_dark_olive, col_ink, bdr)
    a2 = List.append(a1, Canvas.rect(x + 6.0, 40.0, 92.0, 60.0, fill))
    a3 = List.append(a2, Canvas.text(title, cx + wiggle, 105.0, t_col, Center, 1))
    a4 = List.append(a3, Canvas.text(sub, cx + wiggle, 116.0, col_sage, Center, 1))

    a5 =
        if !unlocked {
            List.append(a4, Canvas.sprite("padlock", cx + wiggle, 76.0, Center, False, False, 3.0))
        } else if idx == 0 {
            List.concat(a4, [
                Canvas.circle(cx + wiggle - 10.0, 72.0, 14.0, col_ink, True),
                Canvas.circle(cx + wiggle - 10.0, 72.0, 12.0, col_wood_light, True),
                Canvas.line(cx + wiggle - 22.0, 72.0, cx + wiggle + 2.0, 72.0, 2.0, col_teal_bright),
                Canvas.rect(cx + wiggle - 24.0, 86.0, 52.0, 5.0, col_gold_bright),
            ])
        } else if idx == 1 {
            List.concat(a4, [
                Canvas.rect(cx + wiggle - 15.0, 60.0, 30.0, 30.0, col_ink),
                Canvas.rect(cx + wiggle - 13.0, 62.0, 26.0, 26.0, col_terracotta),
                Canvas.circle(cx + wiggle, 75.0, 12.0, Color.rgb(229, 166, 87), True),
                Canvas.circle(cx + wiggle, 75.0, 9.0, col_berry, True),
            ])
        } else {
            i1 = List.concat(a4, [
                Canvas.circle(cx + wiggle, 74.0, 15.0, col_ink, True),
                Canvas.circle(cx + wiggle, 74.0, 13.0, Color.rgb(242, 154, 176), True),
            ])
            i2 = append_arc(i1, cx + wiggle, 74.0, 15.0, -pi / 2.0, -pi / 2.0 + 6.0, 14, 3.0, col_teal_bright)
            append_arc(i2, cx + wiggle, 74.0, 15.0, -pi / 2.0 + 6.0, -pi / 2.0 + 2.0 * pi, 6, 4.0, col_gold_bright)
        }

    if done {
        List.append(a5, Canvas.sprite("star_done", x + 92.0, 44.0, Center, False, False, 2.0))
    } else {
        a5
    }
}

render_hub : Model -> List(Canvas.Draw)
render_hub = |m| {
    p = m.progress
    stars = (if p.ch1_done { 1 } else { 0 }) + (if p.ch2_done { 1 } else { 0 }) + (if p.ch3_done { 1 } else { 0 })
    hero_x = hub_card_x(m.hub_cursor)
    bob = (m.tick.to_f32() * 0.12).sin() * 2.0

    tip =
        if m.hub_lock_wiggle > 0 {
            { l1: "THAT DOOR IS LOCKED! FINISH THE GLOWING DOOR FIRST!", l2: "USE [<] [>] TO PICK AN OPEN CHAPTER!" }
        } else if m.hub_cursor == 0 {
            { l1: "CH 1: ROLL CIRCLES TO SEE WHY PI = 3 WIDTHS + A BIT!", l2: "TINY COOKIE, BIKE WHEEL, AND GIANT PIZZA!" }
        } else if m.hub_cursor == 1 {
            { l1: "CH 2: START WITH A 4-WIDTH SQUARE & CHOP CORNERS!", l2: "WATCH 4 WIDTHS SHRINK DOWN TO PI (3.14)!" }
        } else {
            { l1: "CH 3: USE PI IN THE RIBBON SHOP!", l2: "WRAP A CAKE, A KOI POND, AND A FERRIS WHEEL!" }
        }

    d0 = [
        Canvas.rect(0.0, 0.0, 384.0, 22.0, col_ink),
        Canvas.rect(0.0, 21.0, 384.0, 1.0, col_sage),
        Canvas.text("PI-CRAFT WORKSHOP", 10.0, 7.0, col_gold, Left, 1),
        Canvas.text("STARS: ${I32.to_str(stars)}/3", 374.0, 7.0, col_cream, Right, 1),
        Canvas.rect(0.0, 22.0, 384.0, 158.0, Color.rgb(216, 205, 168)),
        Canvas.rect(0.0, 132.0, 384.0, 48.0, Color.rgb(196, 182, 139)),
    ]
    d1 = append_door_card(d0, m, 0, "1:ROLL & MEASURE", "SEE PI LIVE", True, p.ch1_done, Color.rgb(79, 111, 82))
    d2 = append_door_card(d1, m, 1, "2:CHOP THE BOX", "4 -> 3.14!", p.ch1_done, p.ch2_done, Color.rgb(94, 106, 75))
    d3 = append_door_card(d2, m, 2, "3:RIBBON SHOP", "USE YOUR PI!", p.ch2_done, p.ch3_done, Color.rgb(73, 105, 107))
    shadow = Color.rgb(168, 152, 109)
    d4 = List.concat(d3, [
        Canvas.circle(hero_x - 10.0, 168.0, 8.0, shadow, True),
        Canvas.sprite("hero_idle", hero_x - 10.0, 156.0 + bob, Center, False, False, 2.0),
        Canvas.circle(hero_x + 14.0, 168.0, 8.0, shadow, True),
        Canvas.sprite("pip_happy", hero_x + 14.0, 156.0 - bob, Center, False, False, 2.0),
    ])
    c1 = append_button_cap([], 59.0, 218.0, "A", col_btn_a)
    c2 = List.append(c1, Canvas.text("ENTER CHAPTER!", 73.0, 219.0, col_gold_bright, Left, 1))
    c3 = List.append(c2, Canvas.text("[<] [>] SWITCH DOOR", 214.0, 219.0, col_cream, Left, 1))
    append_pip_banner(d4, tip.l1, tip.l2, True, m.tick, c3)
}

append_confetti : List(Canvas.Draw), List(Confetti), F32, U64 -> List(Canvas.Draw)
append_confetti = |acc, items, t, idx|
    match List.get(items, idx) {
        Err(_) => acc
        Ok(c) => {
            cx = c.x + (t * 0.08 + c.phase.to_f32()).sin() * 4.0
            append_confetti(List.append(acc, Canvas.rect(cx, c.y, 4.0, 4.0, c.col)), items, t, idx + 1)
        }
    }

render_finale : Model -> List(Canvas.Draw)
render_finale = |m| {
    t = m.tick.to_f32()
    rot = t * 0.02
    bob = (t * 0.12).sin() * 3.0

    d0 = [
        Canvas.rect(0.0, 0.0, 384.0, 240.0, col_dark_olive),
        Canvas.rect(6.0, 6.0, 372.0, 228.0, col_ink),
        Canvas.rect(8.0, 8.0, 368.0, 224.0, Color.rgb(36, 59, 44)),
    ]
    d1 = append_confetti(d0, m.confetti, t, 0)
    d2 = append_box(d1, 22.0, 14.0, 340.0, 212.0, col_cream, col_ink, col_gold)
    d3 = List.concat(d2, [
        Canvas.rect(30.0, 22.0, 324.0, 24.0, col_dark_olive),
        Canvas.text("BADGE UNLOCKED: CIRCLE MASTER!", 192.0, 30.0, col_gold_bright, Center, 1),
        Canvas.circle(192.0, 94.0, 40.0, col_ink, True),
        Canvas.circle(192.0, 94.0, 36.0, col_dark_olive, True),
    ])
    d4 = append_arc(d3, 192.0, 94.0, 36.0, rot, rot + 2.0, 14, 5.0, col_teal)
    d5 = append_arc(d4, 192.0, 94.0, 36.0, rot + 2.0, rot + 4.0, 14, 5.0, col_amber)
    d6 = append_arc(d5, 192.0, 94.0, 36.0, rot + 4.0, rot + 6.0, 14, 5.0, col_terracotta)
    d7 = append_arc(d6, 192.0, 94.0, 36.0, rot + 6.0, rot + 2.0 * pi, 6, 6.0, col_gold_bright)
    d8 = List.concat(d7, [
        Canvas.sprite("pi_symbol", 192.0, 94.0, Center, False, False, 3.0),
        Canvas.sprite("pip_happy", 84.0, 98.0 + bob, Center, False, False, 3.0),
        Canvas.sprite("hero_idle", 300.0, 98.0 - bob, Center, True, False, 3.0),
        Canvas.sprite("sparkle", 142.0, 60.0, Center, False, False, 2.0),
        Canvas.sprite("sparkle", 242.0, 60.0, Center, False, False, 2.0),
        Canvas.rect(34.0, 142.0, 316.0, 38.0, col_dark_olive),
        Canvas.text("PI = 3 WIDTHS + A TINY BIT (ABOUT 3.14!)", 192.0, 149.0, col_gold_bright, Center, 1),
        Canvas.text("TINY COOKIE OR GIANT PLANET - SAME PI!", 192.0, 164.0, col_cream, Center, 1),
    ])
    d9 = append_box(d8, 44.0, 188.0, 136.0, 28.0, col_dark_olive, col_ink, col_gold)
    d10 = append_button_cap(d9, 58.0, 197.0, "A", col_btn_a)
    d11 = List.append(d10, Canvas.text("PLAY AGAIN", 74.0, 198.0, col_gold_bright, Left, 1))
    d12 = append_box(d11, 204.0, 188.0, 136.0, 28.0, col_dark_olive, col_ink, col_sage)
    d13 = append_button_cap(d12, 218.0, 197.0, "B", col_btn_b)
    List.append(d13, Canvas.text("WORKSHOP", 234.0, 198.0, col_cream, Left, 1))
}

render : Model -> List(Canvas.Draw)
render = |m|
    match m.mode {
        ModeTitle => render_title(m)
        ModeHub => render_hub(m)
        ModeRoll => render_roll(m.tick, m.roll)
        ModePie => render_pie(m.tick, m.pie)
        ModeRibbon => render_ribbon(m.tick, m.ribbon)
        ModeFinale => render_finale(m)
    }
