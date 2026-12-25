app [game] { gb: platform "../../../platforms/gaymboiii-roc/main.roc" }

import gb.Audio
import gb.Canvas
import gb.Color
import gb.Input
import gb.Save
import gb.Sprite

# GAYMBOIII Hear & Count (Roc wasm-canvas-v1)
# Spoken-number listening game (0..100 inclusive) with configurable 2-4 choices
# mapped directly to the RG35XX Pro physical ABXY diamond:
#   Top    : X (Blue  #60A2FF)
#   Left   : Y (Green #54EA74)
#   Right  : A (Red   #FF5656)
#   Bottom : B (Yellow #FFE044)

col_btn_x : U32
col_btn_x = Color.rgb(96, 162, 255)

col_btn_y : U32
col_btn_y = Color.rgb(84, 234, 116)

col_btn_a : U32
col_btn_a = Color.rgb(255, 86, 86)

col_btn_b : U32
col_btn_b = Color.rgb(255, 224, 68)

col_gold : U32
col_gold = Color.rgb(255, 209, 71)

col_green : U32
col_green = Color.rgb(34, 229, 132)

col_red : U32
col_red = Color.rgb(255, 86, 86)

col_white : U32
col_white = Color.rgb(255, 255, 255)

col_cap_rim : U32
col_cap_rim = Color.rgb(94, 98, 112)

col_cap_fill : U32
col_cap_fill = Color.rgb(18, 19, 24)

col_dark_ink : U32
col_dark_ink = Color.rgb(16, 10, 26)

Phase : [Setup, Playing, Summary]

RangePreset : [Range10, Range20, Range50, Range100]

RoundPreset : [Round10, Round20, RoundEndless]

FaceBtn : [BtnX, BtnY, BtnA, BtnB]

ChoiceSlot : {
    idx : I32,
    btn : FaceBtn,
    ch : Str,
    col : U32,
    x : F32,
    y : F32,
    w : F32,
    h : F32,
    text_scale : U32,
}

Spark : {
    x : F32,
    y : F32,
    vx : F32,
    vy : F32,
    color : U32,
    life : F32,
}

Palette : {
    bg : U32,
    header_bg : U32,
    header_border : U32,
    panel_bg : U32,
    panel_alt : U32,
    panel_border : U32,
    card_bg : U32,
    card_sel_bg : U32,
    card_wrong_bg : U32,
    card_right_bg : U32,
    accent : U32,
    accent_bright : U32,
    gold : U32,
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
    choice_count : I32,
    range_preset : RangePreset,
    round_preset : RoundPreset,
    setup_cursor : I32,
    target : I32,
    prev_target : I32,
    options : List(I32),
    wrong_picks : List(I32),
    last_wrong_slot : I32,
    missed_current : Bool,
    reveal_timer : F32,
    auto_replay_timer : F32,
    shake_timer : F32,
    speak_anim_timer : F32,
    question_num : I32,
    correct_first_try : I32,
    total_solved : I32,
    streak : I32,
    best_streak : I32,
    missed_numbers : List(I32),
    sparks : List(Spark),
    prev_pad : Input.Pad,
}

empty_pad : Input.Pad
empty_pad = Input.decode_pad(0, 0, 0, 0, 0)

# Voice Atlas (0..100 spoken numbers in assets/numbers.wav + 3 custom SFX cues)

vc : U32, F32, F32 -> Audio.Sample
vc = |n, start_ms, end_ms|
    Audio.wav_clip("num_${U32.to_str(n)}", "assets/numbers.wav", start_ms, end_ms, 0.95, True, False)

voice_samples : List(Audio.Sample)
voice_samples = [
    vc(0, 40.0, 684.8),
    vc(1, 724.8, 1206.5),
    vc(2, 1246.5, 1717.1),
    vc(3, 1757.1, 2291.3),
    vc(4, 2331.3, 2757.7),
    vc(5, 2797.7, 3423.0),
    vc(6, 3463.0, 4068.6),
    vc(7, 4108.6, 4755.3),
    vc(8, 4795.3, 5192.0),
    vc(9, 5232.0, 5850.7),
    vc(10, 5890.7, 6364.6),
    vc(11, 6404.6, 7097.7),
    vc(12, 7137.7, 7759.6),
    vc(13, 7799.6, 8504.2),
    vc(14, 8544.2, 9282.8),
    vc(15, 9322.8, 10072.2),
    vc(16, 10112.2, 10893.2),
    vc(17, 10933.2, 11839.4),
    vc(18, 11879.4, 12586.1),
    vc(19, 12626.1, 13454.3),
    vc(20, 13494.3, 14094.6),
    vc(21, 14134.6, 14910.5),
    vc(22, 14950.5, 15836.2),
    vc(23, 15876.2, 16710.1),
    vc(24, 16750.1, 17539.4),
    vc(25, 17579.4, 18468.6),
    vc(26, 18508.6, 19435.1),
    vc(27, 19475.1, 20371.2),
    vc(28, 20411.2, 21083.0),
    vc(29, 21123.0, 22013.6),
    vc(30, 22053.6, 22543.9),
    vc(31, 22583.9, 23323.8),
    vc(32, 23363.8, 24157.2),
    vc(33, 24197.2, 24992.0),
    vc(34, 25032.0, 25760.5),
    vc(35, 25800.5, 26692.9),
    vc(36, 26732.9, 27662.8),
    vc(37, 27702.8, 28544.9),
    vc(38, 28584.9, 29187.2),
    vc(39, 29227.2, 30017.8),
    vc(40, 30057.8, 30554.3),
    vc(41, 30594.3, 31314.2),
    vc(42, 31354.2, 32135.3),
    vc(43, 32175.3, 32967.2),
    vc(44, 33007.2, 33713.4),
    vc(45, 33753.4, 34663.4),
    vc(46, 34703.4, 35601.8),
    vc(47, 35641.8, 36506.6),
    vc(48, 36546.6, 37124.1),
    vc(49, 37164.1, 37972.3),
    vc(50, 38012.3, 38557.6),
    vc(51, 38597.6, 39367.5),
    vc(52, 39407.5, 40201.9),
    vc(53, 40241.9, 41071.6),
    vc(54, 41111.6, 41848.6),
    vc(55, 41888.6, 42789.8),
    vc(56, 42829.8, 43742.5),
    vc(57, 43782.5, 44636.2),
    vc(58, 44676.2, 45268.0),
    vc(59, 45308.0, 46081.9),
    vc(60, 46121.9, 46777.2),
    vc(61, 46817.2, 47608.8),
    vc(62, 47648.8, 48523.0),
    vc(63, 48563.0, 49457.3),
    vc(64, 49497.3, 50414.4),
    vc(65, 50454.4, 51481.7),
    vc(66, 51521.7, 52488.0),
    vc(67, 52528.0, 53497.3),
    vc(68, 53537.3, 54214.2),
    vc(69, 54254.2, 55164.1),
    vc(70, 55204.1, 55888.0),
    vc(71, 55928.0, 56827.3),
    vc(72, 56867.3, 57807.2),
    vc(73, 57847.2, 58805.1),
    vc(74, 58845.1, 59734.8),
    vc(75, 59774.8, 60843.3),
    vc(76, 60883.3, 61927.4),
    vc(77, 61967.4, 63010.5),
    vc(78, 63050.5, 63841.8),
    vc(79, 63881.8, 64871.8),
    vc(80, 64911.8, 65382.0),
    vc(81, 65422.0, 66137.5),
    vc(82, 66177.5, 66962.6),
    vc(83, 67002.6, 67801.0),
    vc(84, 67841.0, 68550.7),
    vc(85, 68590.7, 69479.8),
    vc(86, 69519.8, 70433.8),
    vc(87, 70473.8, 71346.7),
    vc(88, 71386.7, 71976.6),
    vc(89, 72016.6, 72778.4),
    vc(90, 72818.4, 73448.1),
    vc(91, 73488.1, 74245.1),
    vc(92, 74285.1, 75136.8),
    vc(93, 75176.8, 76029.7),
    vc(94, 76069.7, 76835.8),
    vc(95, 76875.8, 77823.9),
    vc(96, 77863.9, 78808.7),
    vc(97, 78848.7, 79746.8),
    vc(98, 79786.8, 80448.7),
    vc(99, 80488.7, 81444.4),
    vc(100, 81484.4, 82292.0),
]

audio_bank : Audio.Bank
audio_bank = Audio.full_bank({
    songs: [],
    samples: voice_samples,
    sfx: [
        Audio.sfx("correct_chime", [
            Audio.arp({ wave: "triangle", notes: [72, 76, 79, 84], gap: 0.055, dur: 0.12, vol: 0.22, delay: 0.0 }),
        ]),
        Audio.sfx("wrong_boop", [
            Audio.tone({ wave: "triangle", freq0: 280.0, freq1: 190.0, dur: 0.16, vol: 0.18, delay: 0.0 }),
        ]),
        Audio.sfx("victory_fanfare", [
            Audio.arp({ wave: "square", notes: [72, 76, 79, 84, 88, 91, 96], gap: 0.065, dur: 0.16, vol: 0.16, delay: 0.0 }),
        ]),
    ],
})

# Pixel Sprites (speaker, star_gold, star_dim)

sprite_sheet : Sprite.Sheet
sprite_sheet = Sprite.sheet(
    [
        Sprite.swatch("k", "#100a1a"),
        Sprite.swatch("w", "#fffdf5"),
        Sprite.swatch("c", "#3be8ff"),
        Sprite.swatch("s", "#a7b4cc"),
        Sprite.swatch("m", "#5d6a85"),
        Sprite.swatch("g", "#ffd147"),
        Sprite.swatch("o", "#f59e0b"),
    ],
    [
        Sprite.define(
            "speaker",
            [
                "........kk......",
                ".......kwk......",
                "......kwwk......",
                ".....kwwwk..c...",
                ".kkkkwwwwk...c..",
                "kssskwwwwk..c.c.",
                "ksmskwwwwk...c.c",
                "ksmskwwwwk..c..c",
                "ksmskwwwwk..c..c",
                "ksmskwwwwk...c.c",
                "kssskwwwwk..c.c.",
                ".kkkkwwwwk...c..",
                ".....kwwwk..c...",
                "......kwwk......",
                ".......kwk......",
                "........kk......",
            ],
        ),
        Sprite.define(
            "star_gold",
            [
                ".....kk.....",
                "....kggk....",
                "....kggk....",
                ".kkkkggkkkk.",
                "kggggwwggggk",
                ".kggwwwwggk.",
                "..kggggggk..",
                "..kggoogkk..",
                ".kggk..kggk.",
                ".kgo....ogk.",
                ".kk......kk.",
                "............",
            ],
        ),
        Sprite.define(
            "star_dim",
            [
                ".....kk.....",
                "....kmmk....",
                "....kmmk....",
                ".kkkkmmkkkk.",
                "kmmmmssmmmmk",
                ".kmmssssmmk.",
                "..kmmmmmmk..",
                "..kmmmmmmk..",
                ".kmmk..kmmk.",
                ".kmk....kmk.",
                ".kk......kk.",
                "............",
            ],
        ),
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

range_to_str : RangePreset -> Str
range_to_str = |r|
    match r {
        Range10 => "10"
        Range20 => "20"
        Range50 => "50"
        Range100 => "100"
    }

range_from_str : Str -> RangePreset
range_from_str = |s|
    if s == "10" {
        Range10
    } else if s == "20" {
        Range20
    } else if s == "50" {
        Range50
    } else {
        Range100
    }

round_to_str : RoundPreset -> Str
round_to_str = |r|
    match r {
        Round10 => "10"
        Round20 => "20"
        RoundEndless => "endless"
    }

round_from_str : Str -> RoundPreset
round_from_str = |s|
    if s == "20" {
        Round20
    } else if s == "endless" {
        RoundEndless
    } else {
        Round10
    }

save_state : Model -> Str
save_state = |m|
    if m.best_streak == 0 and m.choice_count == 3 and range_to_str(m.range_preset) == "100" and round_to_str(m.round_preset) == "10" {
        Save.none
    } else {
        Save.encode([
            Save.i32("best_streak", m.best_streak),
            Save.i32("choices", m.choice_count),
            Save.str("range", range_to_str(m.range_preset)),
            Save.str("round", round_to_str(m.round_preset)),
        ])
    }

# Number words & cues

cue_for : I32 -> Str
cue_for = |n| {
    clamped = if n < 0 { 0 } else if n > 100 { 100 } else { n }
    "num_${I32.to_str(clamped)}"
}

ones_word : I32 -> Str
ones_word = |n|
    if n == 0 {
        "ZERO"
    } else if n == 1 {
        "ONE"
    } else if n == 2 {
        "TWO"
    } else if n == 3 {
        "THREE"
    } else if n == 4 {
        "FOUR"
    } else if n == 5 {
        "FIVE"
    } else if n == 6 {
        "SIX"
    } else if n == 7 {
        "SEVEN"
    } else if n == 8 {
        "EIGHT"
    } else if n == 9 {
        "NINE"
    } else if n == 10 {
        "TEN"
    } else if n == 11 {
        "ELEVEN"
    } else if n == 12 {
        "TWELVE"
    } else if n == 13 {
        "THIRTEEN"
    } else if n == 14 {
        "FOURTEEN"
    } else if n == 15 {
        "FIFTEEN"
    } else if n == 16 {
        "SIXTEEN"
    } else if n == 17 {
        "SEVENTEEN"
    } else if n == 18 {
        "EIGHTEEN"
    } else {
        "NINETEEN"
    }

tens_word : I32 -> Str
tens_word = |t|
    if t == 2 {
        "TWENTY"
    } else if t == 3 {
        "THIRTY"
    } else if t == 4 {
        "FORTY"
    } else if t == 5 {
        "FIFTY"
    } else if t == 6 {
        "SIXTY"
    } else if t == 7 {
        "SEVENTY"
    } else if t == 8 {
        "EIGHTY"
    } else {
        "NINETY"
    }

number_words : I32 -> Str
number_words = |n|
    if n < 0 or n > 100 {
        I32.to_str(n)
    } else if n == 100 {
        "ONE HUNDRED"
    } else if n < 20 {
        ones_word(n)
    } else {
        t = n // 10
        o = n % 10
        if o == 0 {
            tens_word(t)
        } else {
            "${tens_word(t)}-${ones_word(o)}"
        }
    }

# Utilities & PRNG

clamp_f32 : F32, F32, F32 -> F32
clamp_f32 = |lo, hi, v|
    if v < lo { lo } else if v > hi { hi } else { v }

min_f32 : F32, F32 -> F32
min_f32 = |a, b| if a < b { a } else { b }

max_f32 : F32, F32 -> F32
max_f32 = |a, b| if a > b { a } else { b }

clamp_i32 : I32, I32, I32 -> I32
clamp_i32 = |lo, hi, v|
    if v < lo { lo } else if v > hi { hi } else { v }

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

next_rand : U64 -> { n : U64, rng : U64 }
next_rand = |s| {
    n = (s * 48271 + 12345) % 2147483647
    next_s = if n == 0 { 1 } else { n }
    { n, rng: next_s }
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

list_contains : List(I32), I32, U64 -> Bool
list_contains = |items, target, idx|
    match List.get(items, idx) {
        Ok(v) =>
            if v == target {
                True
            } else {
                list_contains(items, target, idx + 1)
            }
        Err(_) => False
    }

get_i32_or : List(I32), U64, I32 -> I32
get_i32_or = |items, idx, fallback|
    match List.get(items, idx) {
        Ok(v) => v
        Err(_) => fallback
    }

# Fisher-Yates style shuffle for List(I32)
remove_at_i32 : List(I32), U64, U64, List(I32) -> List(I32)
remove_at_i32 = |items, drop_idx, idx, acc|
    match List.get(items, idx) {
        Ok(v) =>
            if idx == drop_idx {
                remove_at_i32(items, drop_idx, idx + 1, acc)
            } else {
                remove_at_i32(items, drop_idx, idx + 1, List.append(acc, v))
            }
        Err(_) => acc
    }

shuffle_i32s : List(I32), U64, List(I32) -> { items : List(I32), rng : U64 }
shuffle_i32s = |remaining, rng0, acc| {
    rem_len = List.len(remaining)
    if rem_len == 0 {
        { items: acc, rng: rng0 }
    } else {
        r = next_rand(rng0)
        pick_idx = r.n % rem_len
        picked = get_i32_or(remaining, pick_idx, 0)
        rest = remove_at_i32(remaining, pick_idx, 0, [])
        shuffle_i32s(rest, r.rng, List.append(acc, picked))
    }
}

take_i32s : List(I32), U64, U64, List(I32) -> List(I32)
take_i32s = |items, limit, idx, acc|
    if idx >= limit {
        acc
    } else {
        match List.get(items, idx) {
            Ok(v) => take_i32s(items, limit, idx + 1, List.append(acc, v))
            Err(_) => acc
        }
    }

# Presets & Slot Layouts

range_max : RangePreset -> I32
range_max = |p|
    match p {
        Range10 => 10
        Range20 => 20
        Range50 => 50
        Range100 => 100
    }

range_label : RangePreset -> Str
range_label = |p|
    match p {
        Range10 => "0 - 10"
        Range20 => "0 - 20"
        Range50 => "0 - 50"
        Range100 => "0 - 100"
    }

cycle_range : I32, RangePreset -> RangePreset
cycle_range = |dir, p|
    if dir > 0 {
        match p {
            Range10 => Range20
            Range20 => Range50
            Range50 => Range100
            Range100 => Range10
        }
    } else {
        match p {
            Range10 => Range100
            Range20 => Range10
            Range50 => Range20
            Range100 => Range50
        }
    }

round_goal : RoundPreset -> I32
round_goal = |p|
    match p {
        Round10 => 10
        Round20 => 20
        RoundEndless => 0
    }

round_label : RoundPreset -> Str
round_label = |p|
    match p {
        Round10 => "10 QUESTIONS"
        Round20 => "20 QUESTIONS"
        RoundEndless => "ENDLESS"
    }

cycle_round : I32, RoundPreset -> RoundPreset
cycle_round = |dir, p|
    if dir > 0 {
        match p {
            Round10 => Round20
            Round20 => RoundEndless
            RoundEndless => Round10
        }
    } else {
        match p {
            Round10 => RoundEndless
            Round20 => Round10
            RoundEndless => Round20
        }
    }

slots_for_count : I32 -> List(ChoiceSlot)
slots_for_count = |count|
    if count == 2 {
        [
            { idx: 0, btn: BtnY, ch: "Y", col: col_btn_y, x: 22.0, y: 114.0, w: 152.0, h: 88.0, text_scale: 4 },
            { idx: 1, btn: BtnA, ch: "A", col: col_btn_a, x: 210.0, y: 114.0, w: 152.0, h: 88.0, text_scale: 4 },
        ]
    } else if count == 3 {
        [
            { idx: 0, btn: BtnX, ch: "X", col: col_btn_x, x: 116.0, y: 104.0, w: 152.0, h: 48.0, text_scale: 3 },
            { idx: 1, btn: BtnY, ch: "Y", col: col_btn_y, x: 20.0, y: 160.0, w: 152.0, h: 48.0, text_scale: 3 },
            { idx: 2, btn: BtnA, ch: "A", col: col_btn_a, x: 212.0, y: 160.0, w: 152.0, h: 48.0, text_scale: 3 },
        ]
    } else {
        [
            { idx: 0, btn: BtnX, ch: "X", col: col_btn_x, x: 119.0, y: 104.0, w: 146.0, h: 34.0, text_scale: 3 },
            { idx: 1, btn: BtnY, ch: "Y", col: col_btn_y, x: 12.0, y: 144.0, w: 146.0, h: 34.0, text_scale: 3 },
            { idx: 2, btn: BtnA, ch: "A", col: col_btn_a, x: 226.0, y: 144.0, w: 146.0, h: 34.0, text_scale: 3 },
            { idx: 3, btn: BtnB, ch: "B", col: col_btn_b, x: 119.0, y: 184.0, w: 146.0, h: 34.0, text_scale: 3 },
        ]
    }

# Smart Distractor Question Generator

add_if_valid : List(I32), I32, I32, I32 -> List(I32)
add_if_valid = |acc, cand, target, hi|
    if cand >= 0 and cand <= hi and cand != target and !list_contains(acc, cand, 0) {
        List.append(acc, cand)
    } else {
        acc
    }

teen_ten_pair : I32 -> I32
teen_ten_pair = |target|
    if target == 13 {
        30
    } else if target == 14 {
        40
    } else if target == 15 {
        50
    } else if target == 16 {
        60
    } else if target == 17 {
        70
    } else if target == 18 {
        80
    } else if target == 19 {
        90
    } else if target == 30 {
        13
    } else if target == 40 {
        14
    } else if target == 50 {
        15
    } else if target == 60 {
        16
    } else if target == 70 {
        17
    } else if target == 80 {
        18
    } else if target == 90 {
        19
    } else {
        -1
    }

build_smart_candidates : I32, I32 -> List(I32)
build_smart_candidates = |target, hi| {
    c0 : List(I32)
    c0 = []
    pair = teen_ten_pair(target)
    c1 = if pair >= 0 { add_if_valid(c0, pair, target, hi) } else { c0 }
    c2 =
        if target >= 12 and target <= 99 {
            t = target // 10
            o = target % 10
            swapped = o * 10 + t
            if o != 0 and swapped != target {
                add_if_valid(c1, swapped, target, hi)
            } else {
                c1
            }
        } else {
            c1
        }
    c3 = add_if_valid(c2, target - 1, target, hi)
    c4 = add_if_valid(c3, target + 1, target, hi)
    c5 = add_if_valid(c4, target - 10, target, hi)
    add_if_valid(c5, target + 10, target, hi)
}

fill_distractors : List(I32), I32, I32, U64, U64, I32 -> { picked : List(I32), rng : U64 }
fill_distractors = |picked, target, hi, needed, rng0, attempts|
    if List.len(picked) >= needed or attempts <= 0 {
        { picked, rng: rng0 }
    } else {
        r = rand_i32(0, hi, rng0)
        if r.val != target and !list_contains(picked, r.val, 0) {
            fill_distractors(List.append(picked, r.val), target, hi, needed, r.rng, attempts - 1)
        } else {
            fill_distractors(picked, target, hi, needed, r.rng, attempts - 1)
        }
    }

generate_question : I32, RangePreset, I32, U64 -> { target : I32, options : List(I32), rng : U64 }
generate_question = |choice_count, preset, prev_target, rng0| {
    hi = range_max(preset)
    r1 = rand_i32(0, hi, rng0)
    t_res =
        if r1.val == prev_target {
            rand_i32(0, hi, r1.rng)
        } else {
            r1
        }
    target = t_res.val
    needed_i = clamp_i32(1, 3, choice_count - 1)
    needed = needed_i.to_u64_wrap()

    smart = build_smart_candidates(target, hi)
    shuf_smart = shuffle_i32s(smart, t_res.rng, [])
    max_smart =
        if choice_count <= 2 {
            1.U64
        } else if needed < 2 {
            needed
        } else {
            2.U64
        }
    init_picked = take_i32s(shuf_smart.items, max_smart, 0, [])
    filled = fill_distractors(init_picked, target, hi, needed, shuf_smart.rng, 64)
    all_opts = List.concat([target], filled.picked)
    shuf_opts = shuffle_i32s(all_opts, filled.rng, [])
    { target, options: shuf_opts.items, rng: shuf_opts.rng }
}

# Init

init : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> Model
init = |flags| {
    s = if flags.seed == 0 { 4500.U64 } else { flags.seed.to_u64() }
    sd = Save.parse(flags.saved)
    raw_choices = Save.get_i32(sd, "choices", 3)
    choices = if raw_choices < 2 { 2 } else if raw_choices > 4 { 4 } else { raw_choices }
    {
        phase: Setup,
        theme: flags.theme,
        rng: warm_rng(s),
        time: 0.0,
        choice_count: choices,
        range_preset: range_from_str(Save.get_str(sd, "range", "100")),
        round_preset: round_from_str(Save.get_str(sd, "round", "10")),
        setup_cursor: 3,
        target: 45,
        prev_target: -1,
        options: [45, 54, 14],
        wrong_picks: [],
        last_wrong_slot: -1,
        missed_current: False,
        reveal_timer: 0.0,
        auto_replay_timer: 0.0,
        shake_timer: 0.0,
        speak_anim_timer: 0.0,
        question_num: 1,
        correct_first_try: 0,
        total_solved: 0,
        streak: 0,
        best_streak: Save.get_i32(sd, "best_streak", 0),
        missed_numbers: [],
        sparks: [],
        prev_pad: empty_pad,
    }
}

# Update

decay_sparks : List(Spark), F32, U64, List(Spark) -> List(Spark)
decay_sparks = |items, dt, idx, acc|
    match List.get(items, idx) {
        Ok(sp) => {
            next_life = sp.life - dt
            if next_life <= 0.0 {
                decay_sparks(items, dt, idx + 1, acc)
            } else {
                updated = {
                    x: sp.x + sp.vx * dt,
                    y: sp.y + sp.vy * dt,
                    vx: sp.vx,
                    vy: sp.vy + 140.0 * dt,
                    color: sp.color,
                    life: next_life,
                }
                decay_sparks(items, dt, idx + 1, List.append(acc, updated))
            }
        }
        Err(_) => acc
    }

spawn_celebration_sparks : U32, U64, List(Spark) -> { sparks : List(Spark), rng : U64 }
spawn_celebration_sparks = |count, rng0, acc|
    if count == 0 {
        { sparks: acc, rng: rng0 }
    } else {
        r1 = rand_i32(-110, 110, rng0)
        r2 = rand_i32(-130, -35, r1.rng)
        r3 = rand_i32(0, 3, r2.rng)
        col =
            if r3.val == 0 {
                col_btn_b
            } else if r3.val == 1 {
                col_btn_y
            } else if r3.val == 2 {
                col_btn_x
            } else {
                col_btn_a
            }
        sp : Spark
        sp = {
            x: 192.0,
            y: 72.0,
            vx: r1.val.to_f32(),
            vy: r2.val.to_f32(),
            color: col,
            life: 0.65,
        }
        spawn_celebration_sparks(count - 1, r3.rng, List.append(acc, sp))
    }

StepOut : { model : Model, sfx : List(Str) }

start_round : Model -> StepOut
start_round = |m| {
    q = generate_question(m.choice_count, m.range_preset, -1, m.rng)
    {
        model: {
            ..m,
            phase: Playing,
            rng: q.rng,
            target: q.target,
            prev_target: -1,
            options: q.options,
            wrong_picks: [],
            last_wrong_slot: -1,
            missed_current: False,
            reveal_timer: 0.0,
            auto_replay_timer: 0.0,
            shake_timer: 0.0,
            speak_anim_timer: 1.05,
            question_num: 1,
            correct_first_try: 0,
            total_solved: 0,
            streak: 0,
            best_streak: 0,
            missed_numbers: [],
            sparks: [],
        },
        sfx: [cue_for(q.target)],
    }
}

adjust_setup : I32, Model -> StepOut
adjust_setup = |dir, m|
    if m.setup_cursor == 0 {
        next_choices =
            if dir > 0 {
                if m.choice_count == 2 { 3 } else if m.choice_count == 3 { 4 } else { 2 }
            } else {
                if m.choice_count == 2 { 4 } else if m.choice_count == 3 { 2 } else { 3 }
            }
        { model: { ..m, choice_count: next_choices }, sfx: ["ui_tick"] }
    } else if m.setup_cursor == 1 {
        { model: { ..m, range_preset: cycle_range(dir, m.range_preset) }, sfx: ["ui_tick"] }
    } else if m.setup_cursor == 2 {
        { model: { ..m, round_preset: cycle_round(dir, m.round_preset) }, sfx: ["ui_tick"] }
    } else {
        { model: m, sfx: [] }
    }

step_setup : Input.Pad, Input.Pad, Model -> StepOut
step_setup = |pad, prev, m|
    if pad.start and !prev.start {
        start_round(m)
    } else if pad.x and !prev.x {
        { model: { ..m, speak_anim_timer: 1.0 }, sfx: [cue_for(45)] }
    } else if pad.up and !prev.up {
        next_cur = if m.setup_cursor <= 0 { 3 } else { m.setup_cursor - 1 }
        { model: { ..m, setup_cursor: next_cur }, sfx: ["ui_move"] }
    } else if pad.down and !prev.down {
        next_cur = (m.setup_cursor + 1) % 4
        { model: { ..m, setup_cursor: next_cur }, sfx: ["ui_move"] }
    } else if pad.left and !prev.left {
        adjust_setup(-1, m)
    } else if pad.right and !prev.right {
        adjust_setup(1, m)
    } else if pad.a and !prev.a {
        if m.setup_cursor == 3 {
            start_round(m)
        } else {
            adjust_setup(1, m)
        }
    } else {
        { model: m, sfx: [] }
    }

is_face_btn_pressed : FaceBtn, Input.Pad, Input.Pad -> Bool
is_face_btn_pressed = |btn, pad, prev|
    match btn {
        BtnX => pad.x and !prev.x
        BtnY => pad.y and !prev.y
        BtnA => pad.a and !prev.a
        BtnB => pad.b and !prev.b
    }

find_pressed_slot : List(ChoiceSlot), U64, Input.Pad, Input.Pad -> I32
find_pressed_slot = |slots, idx, pad, prev|
    match List.get(slots, idx) {
        Ok(sl) =>
            if is_face_btn_pressed(sl.btn, pad, prev) {
                sl.idx
            } else {
                find_pressed_slot(slots, idx + 1, pad, prev)
            }
        Err(_) => -1
    }

spawn_next_question : Model -> StepOut
spawn_next_question = |m| {
    q = generate_question(m.choice_count, m.range_preset, m.target, m.rng)
    {
        model: {
            ..m,
            rng: q.rng,
            prev_target: m.target,
            target: q.target,
            options: q.options,
            wrong_picks: [],
            last_wrong_slot: -1,
            missed_current: False,
            reveal_timer: 0.0,
            auto_replay_timer: 0.0,
            speak_anim_timer: 1.05,
            question_num: m.question_num + 1,
        },
        sfx: [cue_for(q.target)],
    }
}

advance_to_next_question : Model -> StepOut
advance_to_next_question = |m| {
    goal = round_goal(m.round_preset)
    if goal > 0 and m.question_num >= goal {
        { model: { ..m, phase: Summary, reveal_timer: 0.0 }, sfx: ["victory_fanfare"] }
    } else {
        spawn_next_question(m)
    }
}

submit_slot : I32, Model -> StepOut
submit_slot = |slot_idx, m|
    if slot_idx < 0 {
        { model: m, sfx: [] }
    } else {
        match List.get(m.options, slot_idx.to_u64_wrap()) {
            Err(_) => { model: m, sfx: [] }
            Ok(chosen) =>
                if list_contains(m.wrong_picks, chosen, 0) {
                    { model: m, sfx: ["ui_locked"] }
                } else if chosen == m.target {
                    first_try = !m.missed_current
                    next_correct = if first_try { m.correct_first_try + 1 } else { m.correct_first_try }
                    next_streak = if first_try { m.streak + 1 } else { 0 }
                    next_best = if next_streak > m.best_streak { next_streak } else { m.best_streak }
                    sp = spawn_celebration_sparks(14, m.rng, [])
                    {
                        model: {
                            ..m,
                            reveal_timer: 1.15,
                            auto_replay_timer: 0.0,
                            correct_first_try: next_correct,
                            total_solved: m.total_solved + 1,
                            streak: next_streak,
                            best_streak: next_best,
                            sparks: List.concat(sp.sparks, m.sparks),
                            rng: sp.rng,
                        },
                        sfx: ["correct_chime"],
                    }
                } else {
                    next_missed =
                        if !m.missed_current and !list_contains(m.missed_numbers, m.target, 0) {
                            List.append(m.missed_numbers, m.target)
                        } else {
                            m.missed_numbers
                        }
                    {
                        model: {
                            ..m,
                            wrong_picks: List.append(m.wrong_picks, chosen),
                            last_wrong_slot: slot_idx,
                            missed_current: True,
                            streak: 0,
                            shake_timer: 0.25,
                            auto_replay_timer: 0.4,
                            missed_numbers: next_missed,
                        },
                        sfx: ["wrong_boop"],
                    }
                }
        }
    }

step_playing : F32, Input.Pad, Input.Pad, Model -> StepOut
step_playing = |dt, pad, prev, m0|
    if pad.start and !prev.start {
        { model: { ..m0, phase: Setup, reveal_timer: 0.0, auto_replay_timer: 0.0 }, sfx: ["ui_back"] }
    } else if m0.reveal_timer > 0.0 {
        next_reveal = m0.reveal_timer - dt
        skip_now =
            next_reveal < 0.8
            and ((pad.a and !prev.a) or (pad.l and !prev.l) or (pad.r and !prev.r))
        if next_reveal <= 0.0 or skip_now {
            advance_to_next_question(m0)
        } else {
            { model: { ..m0, reveal_timer: next_reveal }, sfx: [] }
        }
    } else {
        auto_res =
            if m0.auto_replay_timer > 0.0 {
                if m0.auto_replay_timer - dt <= 0.0 {
                    { model: { ..m0, auto_replay_timer: 0.0, speak_anim_timer: 1.0 }, sfx: [cue_for(m0.target)] }
                } else {
                    { model: { ..m0, auto_replay_timer: m0.auto_replay_timer - dt }, sfx: [] }
                }
            } else {
                { model: m0, sfx: [] }
            }
        m1 = auto_res.model
        replay_sfx = auto_res.sfx

        manual_replay =
            (pad.l and !prev.l) or (pad.r and !prev.r) or (pad.select and !prev.select)
        if manual_replay {
            {
                model: { ..m1, speak_anim_timer: 1.05, auto_replay_timer: 0.0 },
                sfx: [cue_for(m1.target)],
            }
        } else {
            opt_len = List.len(m1.options).to_i32_wrap()
            slots = slots_for_count(opt_len)
            pressed = find_pressed_slot(slots, 0, pad, prev)
            if pressed >= 0 {
                picked = submit_slot(pressed, m1)
                { model: picked.model, sfx: List.concat(replay_sfx, picked.sfx) }
            } else {
                { model: m1, sfx: replay_sfx }
            }
        }
    }

step_summary : Input.Pad, Input.Pad, Model -> StepOut
step_summary = |pad, prev, m|
    if (pad.a and !prev.a) or (pad.start and !prev.start) {
        start_round(m)
    } else if pad.b and !prev.b {
        { model: { ..m, phase: Setup }, sfx: ["ui_back"] }
    } else {
        { model: m, sfx: [] }
    }

update : Model, Input.Pad, F32 -> { model : Model, sfx : List(Str), music : Str }
update = |m0, pad, dt_ms| {
    dt = clamp_f32(0.001, 0.05, dt_ms / 1000.0)
    sparks1 = decay_sparks(m0.sparks, dt, 0, [])
    m1 = {
        ..m0,
        time: m0.time + dt,
        speak_anim_timer: max_f32(0.0, m0.speak_anim_timer - dt),
        shake_timer: max_f32(0.0, m0.shake_timer - dt),
        sparks: sparks1,
    }
    prev = m0.prev_pad
    res =
        match m1.phase {
            Setup => step_setup(pad, prev, m1)
            Playing => step_playing(dt, pad, prev, m1)
            Summary => step_summary(pad, prev, m1)
        }
    { model: { ..res.model, prev_pad: pad }, sfx: res.sfx, music: "none" }
}

# Theme Palettes

palette_for : Color.Theme -> Palette
palette_for = |theme|
    match theme {
        Teal => {
            bg: Color.rgb(6, 27, 24),
            header_bg: Color.rgb(10, 42, 36),
            header_border: Color.rgb(28, 110, 95),
            panel_bg: Color.rgb(10, 35, 30),
            panel_alt: Color.rgb(15, 51, 44),
            panel_border: Color.rgb(31, 97, 84),
            card_bg: Color.rgb(15, 46, 40),
            card_sel_bg: Color.rgb(23, 75, 65),
            card_wrong_bg: Color.rgb(25, 28, 30),
            card_right_bg: Color.rgb(18, 77, 49),
            accent: Color.rgb(45, 212, 191),
            accent_bright: Color.rgb(103, 242, 222),
            gold: col_gold,
            green: col_green,
            red: col_red,
            text_primary: Color.rgb(240, 253, 249),
            text_muted: Color.rgb(126, 181, 170),
            footer_bg: Color.rgb(4, 20, 17),
        }
        Ruby => {
            bg: Color.rgb(27, 8, 16),
            header_bg: Color.rgb(45, 14, 27),
            header_border: Color.rgb(125, 36, 68),
            panel_bg: Color.rgb(35, 11, 21),
            panel_alt: Color.rgb(52, 16, 32),
            panel_border: Color.rgb(105, 31, 58),
            card_bg: Color.rgb(43, 13, 26),
            card_sel_bg: Color.rgb(74, 22, 45),
            card_wrong_bg: Color.rgb(29, 20, 24),
            card_right_bg: Color.rgb(18, 77, 49),
            accent: Color.rgb(255, 92, 138),
            accent_bright: Color.rgb(255, 153, 184),
            gold: col_gold,
            green: col_green,
            red: col_red,
            text_primary: Color.rgb(255, 241, 245),
            text_muted: Color.rgb(189, 130, 150),
            footer_bg: Color.rgb(20, 5, 11),
        }
        Stealth => {
            bg: Color.rgb(13, 16, 23),
            header_bg: Color.rgb(22, 27, 38),
            header_border: Color.rgb(59, 70, 94),
            panel_bg: Color.rgb(19, 24, 35),
            panel_alt: Color.rgb(28, 35, 51),
            panel_border: Color.rgb(49, 59, 82),
            card_bg: Color.rgb(23, 29, 43),
            card_sel_bg: Color.rgb(38, 50, 74),
            card_wrong_bg: Color.rgb(22, 24, 30),
            card_right_bg: Color.rgb(18, 77, 49),
            accent: Color.rgb(109, 156, 255),
            accent_bright: Color.rgb(163, 192, 255),
            gold: col_gold,
            green: col_green,
            red: col_red,
            text_primary: Color.rgb(244, 246, 251),
            text_muted: Color.rgb(138, 150, 176),
            footer_bg: Color.rgb(9, 11, 16),
        }
        Forest => {
            bg: Color.rgb(9, 24, 11),
            header_bg: Color.rgb(17, 43, 21),
            header_border: Color.rgb(44, 110, 54),
            panel_bg: Color.rgb(14, 34, 17),
            panel_alt: Color.rgb(21, 52, 26),
            panel_border: Color.rgb(38, 92, 46),
            card_bg: Color.rgb(18, 42, 22),
            card_sel_bg: Color.rgb(30, 74, 37),
            card_wrong_bg: Color.rgb(22, 28, 23),
            card_right_bg: Color.rgb(20, 87, 52),
            accent: Color.rgb(56, 217, 85),
            accent_bright: Color.rgb(125, 242, 146),
            gold: col_gold,
            green: col_green,
            red: col_red,
            text_primary: Color.rgb(240, 253, 241),
            text_muted: Color.rgb(128, 179, 134),
            footer_bg: Color.rgb(6, 17, 8),
        }
        Purple => {
            bg: Color.rgb(19, 11, 36),
            header_bg: Color.rgb(31, 18, 59),
            header_border: Color.rgb(93, 53, 173),
            panel_bg: Color.rgb(24, 15, 46),
            panel_alt: Color.rgb(36, 22, 69),
            panel_border: Color.rgb(77, 43, 143),
            card_bg: Color.rgb(30, 18, 56),
            card_sel_bg: Color.rgb(52, 31, 99),
            card_wrong_bg: Color.rgb(26, 21, 36),
            card_right_bg: Color.rgb(18, 77, 49),
            accent: Color.rgb(162, 89, 255),
            accent_bright: Color.rgb(206, 166, 255),
            gold: col_gold,
            green: col_green,
            red: col_red,
            text_primary: Color.rgb(247, 243, 255),
            text_muted: Color.rgb(157, 136, 196),
            footer_bg: Color.rgb(13, 7, 26),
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

append_setting_row : List(Canvas.Draw), Palette, Model, I32, F32, Str, Str -> List(Canvas.Draw)
append_setting_row = |acc, pal, m, idx, y, label, val_text| {
    is_sel = m.setup_cursor == idx
    bg = if is_sel { pal.card_sel_bg } else { pal.card_bg }
    bdr = if is_sel { pal.gold } else { pal.panel_border }
    val_col = if is_sel { pal.gold } else { pal.accent_bright }
    a1 = List.append(acc, Canvas.rect(38.0, y, 308.0, 26.0, bg))
    a2 = List.append(a1, Canvas.rect(38.0, y, 308.0, 1.0, bdr))
    a3 = List.append(a2, Canvas.rect(38.0, y + 25.0, 308.0, 1.0, bdr))
    a4 = List.append(a3, Canvas.rect(38.0, y, 1.0, 26.0, bdr))
    a5 = List.append(a4, Canvas.rect(345.0, y, 1.0, 26.0, bdr))
    a6 = List.append(a5, Canvas.text(label, 52.0, y + 9.0, pal.text_primary, Left, 1))
    List.append(a6, Canvas.text("< ${val_text} >", 332.0, y + 9.0, val_col, Right, 1))
}

render_setup : Palette, Model -> List(Canvas.Draw)
render_setup = |pal, m| {
    start_sel = m.setup_cursor == 3
    start_bg = if start_sel { pal.card_sel_bg } else { pal.panel_alt }
    start_bdr = if start_sel { pal.gold } else { pal.panel_border }

    d0 = [
        Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.bg),
        Canvas.rect(0.0, 0.0, 384.0, 56.0, pal.header_bg),
        Canvas.rect(0.0, 56.0, 384.0, 2.0, pal.gold),
        Canvas.sprite("speaker", 62.0, 30.0, Center, False, False, 2.0),
    ]
    d1 =
        if m.speak_anim_timer > 0.0 {
            s = (m.time * 18.0).sin() * 3.0
            w1 = List.append(d0, Canvas.circle(62.0, 30.0, 16.0 + s, pal.gold, False))
            List.append(w1, Canvas.circle(62.0, 30.0, 23.0 + s, pal.accent_bright, False))
        } else {
            d0
        }
    d2 = List.append(d1, Canvas.text("HEAR & COUNT", 208.0, 12.0, pal.gold, Center, 2))
    d3 = List.append(d2, Canvas.text("LISTEN TO THE NUMBER & PICK IT!", 208.0, 36.0, pal.accent_bright, Center, 1))

    d4 = append_setting_row(d3, pal, m, 0, 66.0, "CHOICES (2-4)", "${I32.to_str(m.choice_count)} OPTIONS")
    d5 = append_setting_row(d4, pal, m, 1, 97.0, "NUMBER RANGE", range_label(m.range_preset))
    d6 = append_setting_row(d5, pal, m, 2, 128.0, "ROUND LENGTH", round_label(m.round_preset))

    d7 = List.append(d6, Canvas.rect(96.0, 166.0, 192.0, 28.0, start_bdr))
    d8 = List.append(d7, Canvas.rect(98.0, 168.0, 188.0, 24.0, start_bg))
    d9 = append_button_cap(d8, 138.0, 175.0, "A", col_btn_a)
    d10 = List.append(d9, Canvas.text("START GAME", 155.0, 176.0, col_white, Left, 1))

    d11 = List.append(d10, Canvas.rect(0.0, 218.0, 384.0, 22.0, pal.footer_bg))
    d12 = List.append(d11, Canvas.rect(0.0, 218.0, 384.0, 1.0, pal.panel_border))
    d13 = List.append(d12, Canvas.text("[D-PAD] SET", 10.0, 226.0, pal.text_muted, Left, 1))
    d14 = append_button_cap(d13, 96.0, 225.0, "X", col_btn_x)
    d15 = List.append(d14, Canvas.text("TEST VOICE", 110.0, 226.0, pal.text_primary, Left, 1))
    d16 = append_button_cap(d15, 192.0, 225.0, "X", col_btn_x)
    d17 = append_button_cap(d16, 205.0, 225.0, "Y", col_btn_y)
    d18 = append_button_cap(d17, 218.0, 225.0, "A", col_btn_a)
    d19 = append_button_cap(d18, 231.0, 225.0, "B", col_btn_b)
    List.append(d19, Canvas.text("ANSWER", 246.0, 226.0, pal.text_muted, Left, 1))
}

append_footer_caps : List(Canvas.Draw), I32, Palette -> List(Canvas.Draw)
append_footer_caps = |acc, count, pal|
    if count == 2 {
        a1 = append_button_cap(acc, 146.0, 227.0, "Y", col_btn_y)
        a2 = append_button_cap(a1, 160.0, 227.0, "A", col_btn_a)
        List.append(a2, Canvas.text("PICK", 176.0, 229.0, pal.text_primary, Left, 1))
    } else if count == 3 {
        a1 = append_button_cap(acc, 138.0, 227.0, "X", col_btn_x)
        a2 = append_button_cap(a1, 152.0, 227.0, "Y", col_btn_y)
        a3 = append_button_cap(a2, 166.0, 227.0, "A", col_btn_a)
        List.append(a3, Canvas.text("PICK", 182.0, 229.0, pal.text_primary, Left, 1))
    } else {
        a1 = append_button_cap(acc, 130.0, 227.0, "X", col_btn_x)
        a2 = append_button_cap(a1, 143.0, 227.0, "Y", col_btn_y)
        a3 = append_button_cap(a2, 156.0, 227.0, "A", col_btn_a)
        a4 = append_button_cap(a3, 169.0, 227.0, "B", col_btn_b)
        List.append(a4, Canvas.text("PICK", 184.0, 229.0, pal.text_primary, Left, 1))
    }

append_diamond_slots : List(Canvas.Draw), Palette, F32, Model, List(ChoiceSlot), U64 -> List(Canvas.Draw)
append_diamond_slots = |acc, pal, shake_x, m, slots, idx|
    match List.get(slots, idx) {
        Err(_) => acc
        Ok(sl) => {
            num = get_i32_or(m.options, sl.idx.to_u64_wrap(), 0)
            is_wrong = list_contains(m.wrong_picks, num, 0)
            is_revealed_right = m.reveal_timer > 0.0 and num == m.target
            dx = if is_wrong and sl.idx == m.last_wrong_slot { shake_x } else { 0.0 }
            bg =
                if is_revealed_right {
                    pal.card_right_bg
                } else if is_wrong {
                    pal.card_wrong_bg
                } else {
                    pal.card_bg
                }
            bdr =
                if is_revealed_right {
                    pal.green
                } else if is_wrong {
                    pal.red
                } else {
                    sl.col
                }
            bdr_thick = if is_revealed_right { 2.0 } else { 1.0 }
            num_col =
                if is_revealed_right {
                    pal.green
                } else if is_wrong {
                    pal.text_muted
                } else {
                    pal.text_primary
                }
            cap_x = (round_i32(sl.x + dx) + 8).to_f32()
            cap_y = round_i32(sl.y + (sl.h - 9.0) / 2.0).to_f32()
            text_h = 7.0 * sl.text_scale.to_f32()
            num_cx = sl.x + dx + 22.0 + (sl.w - 26.0) / 2.0
            num_y = sl.y + (sl.h - text_h) / 2.0

            a1 = List.append(acc, Canvas.rect(sl.x + dx, sl.y, sl.w, sl.h, bdr))
            a2 = List.append(a1, Canvas.rect(sl.x + dx + bdr_thick, sl.y + bdr_thick, sl.w - bdr_thick * 2.0, sl.h - bdr_thick * 2.0, bg))
            a3 = append_button_cap(a2, cap_x, cap_y, sl.ch, sl.col)
            a4 = List.append(a3, Canvas.text(I32.to_str(num), num_cx, num_y, num_col, Center, sl.text_scale))
            a5 =
                if is_wrong {
                    List.append(a4, Canvas.text("NOPE", sl.x + dx + sl.w - 6.0, sl.y + 4.0, pal.red, Right, 1))
                } else if is_revealed_right {
                    List.append(a4, Canvas.text("YES!", sl.x + dx + sl.w - 6.0, sl.y + 4.0, pal.green, Right, 1))
                } else {
                    a4
                }
            append_diamond_slots(a5, pal, shake_x, m, slots, idx + 1)
        }
    }

append_compass : List(Canvas.Draw), I32 -> List(Canvas.Draw)
append_compass = |acc, count|
    if count == 2 {
        a1 = List.append(acc, Canvas.rect(183.0, 156.0, 5.0, 5.0, col_btn_y))
        List.append(a1, Canvas.rect(196.0, 156.0, 5.0, 5.0, col_btn_a))
    } else if count == 3 {
        a1 = List.append(acc, Canvas.rect(190.0, 171.0, 4.0, 4.0, col_btn_x))
        a2 = List.append(a1, Canvas.rect(183.0, 179.0, 4.0, 4.0, col_btn_y))
        List.append(a2, Canvas.rect(197.0, 179.0, 4.0, 4.0, col_btn_a))
    } else {
        a1 = List.append(acc, Canvas.rect(190.0, 151.0, 4.0, 4.0, col_btn_x))
        a2 = List.append(a1, Canvas.rect(183.0, 158.0, 4.0, 4.0, col_btn_y))
        a3 = List.append(a2, Canvas.rect(197.0, 158.0, 4.0, 4.0, col_btn_a))
        List.append(a3, Canvas.rect(190.0, 165.0, 4.0, 4.0, col_btn_b))
    }

append_sparks : List(Canvas.Draw), List(Spark), U64 -> List(Canvas.Draw)
append_sparks = |acc, items, idx|
    match List.get(items, idx) {
        Ok(sp) => append_sparks(List.append(acc, Canvas.rect(sp.x, sp.y, 3.0, 3.0, sp.color)), items, idx + 1)
        Err(_) => acc
    }

render_playing : Palette, Model -> List(Canvas.Draw)
render_playing = |pal, m| {
    goal = round_goal(m.round_preset)
    prog_text =
        if goal > 0 {
            "Q ${I32.to_str(m.question_num)}/${I32.to_str(goal)}"
        } else {
            "SOLVED ${I32.to_str(m.total_solved)}"
        }
    streak_text = "STREAK ${I32.to_str(m.streak)}"
    streak_col = if m.streak >= 3 { pal.gold } else { pal.accent_bright }
    shake_x = if m.shake_timer > 0.0 { (m.time * 55.0).sin() * 3.5 } else { 0.0 }
    is_speaking = m.speak_anim_timer > 0.0
    speaker_scale = if is_speaking { 2.35 + (m.time * 20.0).sin() * 0.18 } else { 2.25 }

    d0 = [
        Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.bg),
        Canvas.rect(0.0, 0.0, 384.0, 18.0, pal.header_bg),
        Canvas.rect(0.0, 18.0, 384.0, 1.0, pal.header_border),
        Canvas.text("HEAR & COUNT  ${range_label(m.range_preset)}", 8.0, 6.0, pal.gold, Left, 1),
        Canvas.text(prog_text, 224.0, 6.0, pal.text_primary, Center, 1),
        Canvas.text(streak_text, 376.0, 6.0, streak_col, Right, 1),
        Canvas.rect(12.0, 24.0, 360.0, 72.0, pal.panel_alt),
        Canvas.rect(12.0, 24.0, 360.0, 1.0, pal.panel_border),
        Canvas.rect(12.0, 95.0, 360.0, 1.0, pal.panel_border),
        Canvas.rect(12.0, 24.0, 1.0, 72.0, pal.panel_border),
        Canvas.rect(371.0, 24.0, 1.0, 72.0, pal.panel_border),
        Canvas.alpha(0.2),
        Canvas.circle(68.0, 60.0, 24.0, pal.accent, True),
        Canvas.alpha(1.0),
    ]

    d1 =
        if is_speaking {
            p1 = min_f32(30.0, 15.0 + (1.0 - m.speak_anim_timer) * 18.0)
            p2 = min_f32(36.0, 22.0 + (1.0 - m.speak_anim_timer) * 18.0)
            r1 = List.append(d0, Canvas.alpha(0.65))
            r2 = List.append(r1, Canvas.circle(68.0, 60.0, p1, pal.gold, False))
            r3 = List.append(r2, Canvas.alpha(0.35))
            r4 = List.append(r3, Canvas.circle(68.0, 60.0, p2, pal.accent_bright, False))
            List.append(r4, Canvas.alpha(1.0))
        } else {
            d0
        }

    d2 = List.append(d1, Canvas.sprite("speaker", 68.0, 60.0, Center, False, False, speaker_scale))

    d3 =
        if m.reveal_timer > 0.0 {
            word_str = "${I32.to_str(m.target)} = ${number_words(m.target)}!"
            s1 = List.append(d2, Canvas.text("NICE JOB!", 232.0, 36.0, pal.green, Center, 2))
            s2 = List.append(s1, Canvas.text(word_str, 232.0, 60.0, pal.gold, Center, 1))
            List.append(s2, Canvas.text("NEXT NUMBER COMING...", 232.0, 76.0, pal.text_muted, Center, 1))
        } else if m.auto_replay_timer > 0.0 {
            s1 = List.append(d2, Canvas.text("NOT QUITE - LISTEN!", 232.0, 40.0, pal.red, Center, 1))
            s2 = List.append(s1, Canvas.text("REPLAYING NUMBER...", 232.0, 56.0, pal.gold, Center, 1))
            s3 = List.append(s2, Canvas.rect(162.0, 70.0, 140.0, 17.0, pal.panel_bg))
            s4 = List.append(s3, Canvas.rect(162.0, 70.0, 140.0, 1.0, pal.accent))
            List.append(s4, Canvas.text("[L]/[R] SAY AGAIN", 232.0, 75.0, pal.accent_bright, Center, 1))
        } else {
            replay_held = m.prev_pad.l or m.prev_pad.r or m.prev_pad.select
            btn_bg = if replay_held { pal.gold } else { pal.panel_bg }
            btn_txt = if replay_held { col_dark_ink } else { pal.gold }
            s1 = List.append(d2, Canvas.text("WHICH NUMBER WAS SPOKEN?", 232.0, 37.0, pal.text_primary, Center, 1))
            s2 = List.append(s1, Canvas.text("RANGE ${range_label(m.range_preset)}", 232.0, 51.0, pal.text_muted, Center, 1))
            s3 = List.append(s2, Canvas.rect(158.0, 67.0, 148.0, 19.0, btn_bg))
            s4 = List.append(s3, Canvas.rect(158.0, 67.0, 148.0, 1.0, pal.gold))
            s5 = List.append(s4, Canvas.rect(158.0, 85.0, 148.0, 1.0, pal.gold))
            s6 = List.append(s5, Canvas.rect(158.0, 67.0, 1.0, 19.0, pal.gold))
            s7 = List.append(s6, Canvas.rect(305.0, 67.0, 1.0, 19.0, pal.gold))
            List.append(s7, Canvas.text("[L]/[R] SAY IT AGAIN", 232.0, 73.0, btn_txt, Center, 1))
        }

    count = List.len(m.options).to_i32_wrap()
    slots = slots_for_count(count)
    d4 = append_diamond_slots(d3, pal, shake_x, m, slots, 0)
    d5 = append_compass(d4, count)
    d6 = append_sparks(d5, m.sparks, 0)

    d7 = List.append(d6, Canvas.rect(0.0, 223.0, 384.0, 17.0, pal.footer_bg))
    d8 = List.append(d7, Canvas.rect(0.0, 223.0, 384.0, 1.0, pal.panel_border))
    d9 = List.append(d8, Canvas.text("[L]/[R] REPLAY", 10.0, 229.0, pal.text_muted, Left, 1))
    d10 = List.append(d9, Canvas.text("[START] OPTIONS", 374.0, 229.0, pal.text_muted, Right, 1))
    append_footer_caps(d10, count, pal)
}

format_top_missed : List(I32), U64, Str -> Str
format_top_missed = |nums, idx, acc|
    if idx >= 3 {
        acc
    } else {
        match List.get(nums, idx) {
            Err(_) => acc
            Ok(n) => {
                piece = "${I32.to_str(n)} ${number_words(n)}"
                next = if idx == 0 { piece } else { "${acc}   ${piece}" }
                format_top_missed(nums, idx + 1, next)
            }
        }
    }

render_summary : Palette, Model -> List(Canvas.Draw)
render_summary = |pal, m| {
    total = if m.total_solved < 1 { 1 } else { m.total_solved }
    pct = (m.correct_first_try * 100) // total
    stars = if pct >= 90 { 3 } else if pct >= 65 { 2 } else { 1 }

    s1_name = if 1 <= stars { "star_gold" } else { "star_dim" }
    s2_name = if 2 <= stars { "star_gold" } else { "star_dim" }
    s3_name = if 3 <= stars { "star_gold" } else { "star_dim" }

    d0 = [
        Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.bg),
        Canvas.rect(0.0, 0.0, 384.0, 36.0, pal.header_bg),
        Canvas.rect(0.0, 36.0, 384.0, 2.0, pal.gold),
        Canvas.text("ROUND COMPLETE!", 192.0, 11.0, pal.gold, Center, 2),
        Canvas.sprite(s1_name, 148.0, 64.0, Center, False, False, 2.6),
        Canvas.sprite(s2_name, 192.0, 64.0, Center, False, False, 2.6),
        Canvas.sprite(s3_name, 236.0, 64.0, Center, False, False, 2.6),
        Canvas.rect(32.0, 92.0, 320.0, 84.0, pal.panel_alt),
        Canvas.rect(32.0, 92.0, 320.0, 1.0, pal.panel_border),
        Canvas.rect(32.0, 175.0, 320.0, 1.0, pal.panel_border),
        Canvas.text("FIRST TRY: ${I32.to_str(m.correct_first_try)}/${I32.to_str(total)} (${I32.to_str(pct)}%)", 192.0, 104.0, pal.text_primary, Center, 1),
        Canvas.text("BEST STREAK: ${I32.to_str(m.best_streak)}   *   ${I32.to_str(m.choice_count)} OPTIONS (${range_label(m.range_preset)})", 192.0, 122.0, pal.accent_bright, Center, 1),
    ]

    d1 =
        if List.len(m.missed_numbers) == 0 {
            List.append(d0, Canvas.text("PERFECT EARS! ZERO MISSES!", 192.0, 152.0, pal.green, Center, 1))
        } else {
            top_missed = format_top_missed(m.missed_numbers, 0, "")
            m1 = List.append(d0, Canvas.text("PRACTICE THESE NUMBERS:", 192.0, 144.0, pal.text_muted, Center, 1))
            List.append(m1, Canvas.text(top_missed, 192.0, 158.0, pal.gold, Center, 1))
        }

    d2 = List.append(d1, Canvas.rect(36.0, 188.0, 148.0, 26.0, pal.green))
    d3 = List.append(d2, Canvas.rect(38.0, 190.0, 144.0, 22.0, pal.card_right_bg))
    d4 = append_button_cap(d3, 64.0, 196.0, "A", col_btn_a)
    d5 = List.append(d4, Canvas.text("PLAY AGAIN", 80.0, 197.0, col_white, Left, 1))
    d6 = List.append(d5, Canvas.rect(200.0, 188.0, 148.0, 26.0, pal.panel_border))
    d7 = List.append(d6, Canvas.rect(202.0, 190.0, 144.0, 22.0, pal.panel_alt))
    d8 = append_button_cap(d7, 236.0, 196.0, "B", col_btn_b)
    List.append(d8, Canvas.text("OPTIONS", 252.0, 197.0, pal.text_primary, Left, 1))
}

render : Model -> List(Canvas.Draw)
render = |m| {
    pal = palette_for(m.theme)
    match m.phase {
        Setup => render_setup(pal, m)
        Playing => render_playing(pal, m)
        Summary => render_summary(pal, m)
    }
}
