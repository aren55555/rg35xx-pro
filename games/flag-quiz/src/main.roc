app [game] { gb: platform "../../../platforms/gaymboiii-roc/main.roc" }

import gb.Audio
import gb.Canvas
import gb.Color
import gb.Input
import gb.Save
import gb.Sprite
import Outlines

# GAYMBOIII Worldle (Roc wasm-canvas-v1)
# 41 world countries across 4 increasing difficulty tiers:
#   - FLAG MODE       : Identify countries from their authentic pixel-art flags
#   - COUNTRY OUTLINE : Identify countries from their Natural Earth 50m silhouettes
#   - Physical RG35XX Pro ABXY diamond answers:
#       Top:    X (Blue)
#       Left:   Y (Green)
#       Right:  A (Red)
#       Bottom: B (Yellow)
#   - START opens the in-game Worldle Menu during a question; L toggles optional chiptune music.

# ── TYPES ──────────────────────────────────────────────────────────────────

FlagDef : {
    id : Str,
    name : Str,
    continent : Str,
    level : I32,
    group : Str,
}

Palette : {
    bg : U32,
    header_bg : U32,
    header_rule : U32,
    card_bg : U32,
    card_border : U32,
    frame_bg : U32,
    frame_border : U32,
    text_primary : U32,
    text_muted : U32,
    accent : U32,
    pill_bg : U32,
}

GameMode : [FlagMode, OutlineMode]

Phase : [
    Title,
    Question,
    Reveal(Bool, I32, F32),
    InGameMenu(GameMode, I32),
    LevelComplete,
    GrandVictory,
]

PrevPad : {
    left : Bool,
    right : Bool,
    up : Bool,
    down : Bool,
    a : Bool,
    b : Bool,
    x : Bool,
    y : Bool,
    l : Bool,
    start : Bool,
}

Model : {
    phase : Phase,
    mode : GameMode,
    rng : U64,
    theme : Color.Theme,
    level : I32,
    queue : List(FlagDef),
    current : FlagDef,
    choices : List(FlagDef),
    correct_slot : I32,
    question_num : I32,
    level_total : I32,
    level_score : I32,
    total_score : I32,
    total_answered : I32,
    streak : I32,
    best_streak : I32,
    elapsed_sec : F32,
    pulse_time : F32,
    music_on : Bool,
    prev_pad : PrevPad,
}

# ── HELPERS ────────────────────────────────────────────────────────────────

hex : U32 -> U32
hex = |rgb|
    Color.rgb((rgb // 65536) % 256, (rgb // 256) % 256, rgb % 256)

empty_prev_pad : PrevPad
empty_prev_pad = {
    left: False,
    right: False,
    up: False,
    down: False,
    a: False,
    b: False,
    x: False,
    y: False,
    l: False,
    start: False,
}

pad_to_prev : Input.Pad -> PrevPad
pad_to_prev = |p| {
    left: p.left,
    right: p.right,
    up: p.up,
    down: p.down,
    a: p.a,
    b: p.b,
    x: p.x,
    y: p.y,
    l: p.l,
    start: p.start,
}

clamp_f32 : F32, F32, F32 -> F32
clamp_f32 = |v, lo, hi|
    if v < lo {
        lo
    } else if v > hi {
        hi
    } else {
        v
    }

max_i32 : I32, I32 -> I32
max_i32 = |a, b| if a > b { a } else { b }

min_i32 : I32, I32 -> I32
min_i32 = |a, b| if a < b { a } else { b }

abs_i32 : I32 -> I32
abs_i32 = |v| if v < 0 { 0 - v } else { v }

f32 : I32 -> F32
f32 = |n| n.to_f32()

floor_i32 : F32 -> I32
floor_i32 = |x|
    match x.to_i32_try() {
        Ok(v) =>
            if x < 0.0 and v.to_f32() > x {
                v - 1
            } else {
                v
            }
        Err(_) => 0
    }

round_i32 : F32 -> I32
round_i32 = |x|
    if x >= 0.0 {
        floor_i32(x + 0.5)
    } else {
        floor_i32(x - 0.5)
    }

# Truncating integer division matching Elm's `//` for negative numerators (with positive divisor).
trunc_div : I32, I32 -> I32
trunc_div = |num, den|
    if den == 0 {
        0
    } else if num < 0 and den > 0 {
        0 - ((0 - num) // den)
    } else if num > 0 and den < 0 {
        0 - (num // (0 - den))
    } else if num < 0 and den < 0 {
        (0 - num) // (0 - den)
    } else {
        num // den
    }

rect_i : I32, I32, I32, I32, U32 -> Canvas.Draw
rect_i = |x, y, w, h, col|
    Canvas.rect(f32(x), f32(y), f32(w), f32(h), col)

circle_i : I32, I32, I32, U32, Bool -> Canvas.Draw
circle_i = |x, y, r, col, filled|
    Canvas.circle(f32(x), f32(y), f32(r), col, filled)

line_i : I32, I32, I32, I32, I32, U32 -> Canvas.Draw
line_i = |x1, y1, x2, y2, w, col|
    Canvas.line(f32(x1), f32(y1), f32(x2), f32(y2), f32(w), col)

text_i : Str, I32, I32, U32, Canvas.Align, U32 -> Canvas.Draw
text_i = |s, x, y, col, align, scale|
    Canvas.text(s, f32(x), f32(y), col, align, scale)

sprite_c : Str, I32, I32, F32 -> Canvas.Draw
sprite_c = |id, x, y, scale|
    Canvas.sprite(id, f32(x), f32(y), Center, False, False, scale)

# ── COUNTRY CATALOG (41 COUNTRIES ACROSS 4 LEVELS) ─────────────────────────

total_levels : I32
total_levels = 4

level_name : I32 -> Str
level_name = |lvl|
    match lvl {
        1 => "ROOKIE EXPLORER"
        2 => "WORLD TRAVELER"
        3 => "GLOBE TROTTER"
        _ => "WORLD MASTER"
    }

default_flag : FlagDef
default_flag = { id: "japan", name: "JAPAN", continent: "ASIA", level: 1, group: "disc" }

all_flags : List(FlagDef)
all_flags = [
    # LEVEL 1: 10 iconic, world-famous flags
    { id: "usa", name: "UNITED STATES", continent: "AMERICAS", level: 1, group: "canton" },
    { id: "canada", name: "CANADA", continent: "AMERICAS", level: 1, group: "vtri" },
    { id: "japan", name: "JAPAN", continent: "ASIA", level: 1, group: "disc" },
    { id: "uk", name: "UNITED KINGDOM", continent: "EUROPE", level: 1, group: "union" },
    { id: "france", name: "FRANCE", continent: "EUROPE", level: 1, group: "vtri" },
    { id: "italy", name: "ITALY", continent: "EUROPE", level: 1, group: "vtri" },
    { id: "germany", name: "GERMANY", continent: "EUROPE", level: 1, group: "htri" },
    { id: "brazil", name: "BRAZIL", continent: "AMERICAS", level: 1, group: "emblem" },
    { id: "mexico", name: "MEXICO", continent: "AMERICAS", level: 1, group: "vtri" },
    { id: "china", name: "CHINA", continent: "ASIA", level: 1, group: "redstar" },

    # LEVEL 2: 10 beloved world traveler flags
    { id: "spain", name: "SPAIN", continent: "EUROPE", level: 2, group: "htri" },
    { id: "india", name: "INDIA", continent: "ASIA", level: 2, group: "htri" },
    { id: "australia", name: "AUSTRALIA", continent: "OCEANIA", level: 2, group: "union" },
    { id: "south-korea", name: "SOUTH KOREA", continent: "ASIA", level: 2, group: "disc" },
    { id: "switzerland", name: "SWITZERLAND", continent: "EUROPE", level: 2, group: "cross" },
    { id: "ireland", name: "IRELAND", continent: "EUROPE", level: 2, group: "vtri" },
    { id: "greece", name: "GREECE", continent: "EUROPE", level: 2, group: "canton" },
    { id: "sweden", name: "SWEDEN", continent: "EUROPE", level: 2, group: "nordic" },
    { id: "argentina", name: "ARGENTINA", continent: "AMERICAS", level: 2, group: "htri" },
    { id: "egypt", name: "EGYPT", continent: "AFRICA", level: 2, group: "htri" },

    # LEVEL 3: 10 trickier flags & look-alikes
    { id: "norway", name: "NORWAY", continent: "EUROPE", level: 3, group: "nordic" },
    { id: "finland", name: "FINLAND", continent: "EUROPE", level: 3, group: "nordic" },
    { id: "denmark", name: "DENMARK", continent: "EUROPE", level: 3, group: "nordic" },
    { id: "netherlands", name: "NETHERLANDS", continent: "EUROPE", level: 3, group: "htri" },
    { id: "belgium", name: "BELGIUM", continent: "EUROPE", level: 3, group: "vtri" },
    { id: "poland", name: "POLAND", continent: "EUROPE", level: 3, group: "bicolor" },
    { id: "ukraine", name: "UKRAINE", continent: "EUROPE", level: 3, group: "bicolor" },
    { id: "jamaica", name: "JAMAICA", continent: "AMERICAS", level: 3, group: "cross" },
    { id: "turkey", name: "TURKEY", continent: "ASIA", level: 3, group: "redstar" },
    { id: "south-africa", name: "SOUTH AFRICA", continent: "AFRICA", level: 3, group: "chevron" },

    # LEVEL 4: 11 World Master pro challenges
    { id: "portugal", name: "PORTUGAL", continent: "EUROPE", level: 4, group: "emblem" },
    { id: "czechia", name: "CZECHIA", continent: "EUROPE", level: 4, group: "chevron" },
    { id: "austria", name: "AUSTRIA", continent: "EUROPE", level: 4, group: "htri" },
    { id: "colombia", name: "COLOMBIA", continent: "AMERICAS", level: 4, group: "htri" },
    { id: "chile", name: "CHILE", continent: "AMERICAS", level: 4, group: "canton" },
    { id: "peru", name: "PERU", continent: "AMERICAS", level: 4, group: "vtri" },
    { id: "vietnam", name: "VIETNAM", continent: "ASIA", level: 4, group: "redstar" },
    { id: "thailand", name: "THAILAND", continent: "ASIA", level: 4, group: "htri" },
    { id: "nigeria", name: "NIGERIA", continent: "AFRICA", level: 4, group: "vtri" },
    { id: "morocco", name: "MOROCCO", continent: "AFRICA", level: 4, group: "redstar" },
    { id: "moldova", name: "MOLDOVA", continent: "EUROPE", level: 4, group: "vtri" },
]

flags_for_level : I32 -> List(FlagDef)
flags_for_level = |lvl|
    List.keep_if(all_flags, |f| f.level == lvl)

# ── SPRITES (10 FLAG EMBLEMS + 41 NATURAL EARTH OUTLINES = 51 SPRITES) ─────

emblem_sprites : List(Sprite.SpriteDef)
emblem_sprites = [
    Sprite.define("maple", [
        ".......R.......",
        "......RRR......",
        ".....RRRRR.....",
        "..R..RRRRR..R..",
        ".RRR.RRRRR.RRR.",
        "RRRRRRRRRRRRRRR",
        ".RRRRRRRRRRRRR.",
        "..RRRRRRRRRRR..",
        "...RRRRRRRRR...",
        ".....RRRRR.....",
        ".......R.......",
        ".......R.......",
        ".......R.......",
    ]),
    Sprite.define("star_y", [
        ".....Y.....",
        ".....Y.....",
        "....YYY....",
        "YYYYYYYYYYY",
        ".YYYYYYYYY.",
        "...YYYYY...",
        "..YYYYYYY..",
        "..YYY.YYY..",
        ".YY.....YY.",
    ]),
    Sprite.define("star_w", [
        ".....W.....",
        ".....W.....",
        "....WWW....",
        "WWWWWWWWWWW",
        ".WWWWWWWWW.",
        "...WWWWW...",
        "..WWWWWWW..",
        "..WWW.WWW..",
        ".WW.....WW.",
    ]),
    Sprite.define("star_g", [
        ".....G.....",
        ".....G.....",
        "....GGG....",
        "GGGGGGGGGGG",
        ".GG.GGG.GG.",
        "...GG.GG...",
        "..GG...GG..",
        "..GG.G.GG..",
        ".GG.....GG.",
    ]),
    Sprite.define("sun_y", [
        "....Y..Y....",
        ".Y..Y..Y..Y.",
        "..YYYYYYYY..",
        "..YYYYYYYY..",
        "YYYYYYYYYYYY",
        "..YYYYYYYY..",
        "..YYYYYYYY..",
        ".Y..Y..Y..Y.",
        "....Y..Y....",
    ]),
    Sprite.define("eagle", [
        "....OOO....",
        "..OOOOOOO..",
        ".OOGOOOGOO.",
        "..OOOOOOO..",
        "...OOWOO...",
        "..GG.O.GG..",
        "...GGGGG...",
    ]),
    Sprite.define("chakra", [
        "...BBBBB...",
        "..BB.B.BB..",
        ".B.B.B.B.B.",
        "BB..BBB..BB",
        "BBBBBBBBBBB",
        "BB..BBB..BB",
        ".B.B.B.B.B.",
        "..BB.B.BB..",
        "...BBBBB...",
    ]),
    Sprite.define("spain_crest", [
        "..YYYYY..",
        ".YRRYRRY.",
        ".YRRWRRY.",
        ".YBBYBBY.",
        ".YRRWRRY.",
        "..YYYYY..",
    ]),
    Sprite.define("portugal_crest", [
        "...YYYYY...",
        "..YRRRRRY..",
        ".YRWWWWWYR.",
        ".YRWBWBBYR.",
        ".YRWWWWWYR.",
        "..YRRRRRY..",
        "...YYYYY...",
    ]),
    Sprite.define("moldova_crest", [
        "....Y....",
        "...YYY...",
        ".OOOOOOO.",
        "OORRRRROO",
        "OOROYOROO",
        ".OOBBBOO.",
        "..OOBOO..",
        "..OO.OO..",
        ".GY...YG.",
    ]),
]

sprite_sheet : Sprite.Sheet
sprite_sheet = Sprite.sheet(
    [
        Sprite.swatch("R", "#D82428"),
        Sprite.swatch("W", "#FFFFFF"),
        Sprite.swatch("Y", "#F7CE2E"),
        Sprite.swatch("G", "#177E43"),
        Sprite.swatch("B", "#123488"),
        Sprite.swatch("K", "#1B1E28"),
        Sprite.swatch("O", "#9E6228"),
        Sprite.swatch("C", "#4090E0"),
        Sprite.swatch("E", "#C4FFE0"),
        Sprite.swatch("H", "#3ECE92"),
        Sprite.swatch("F", "#1E9868"),
        Sprite.swatch("S", "#060C14"),
    ],
    List.concat(emblem_sprites, List.map(Outlines.sprites, |s| Sprite.define(s.id, s.rows))),
)

# ── GAME MODE & PRNG / SMART DISTRACTOR GENERATION ─────────────────────────

toggle_mode : GameMode -> GameMode
toggle_mode = |mode|
    match mode {
        FlagMode => OutlineMode
        OutlineMode => FlagMode
    }

modes_equal : GameMode, GameMode -> Bool
modes_equal = |a, b|
    match a {
        FlagMode =>
            match b {
                FlagMode => True
                OutlineMode => False
            }
        OutlineMode =>
            match b {
                FlagMode => False
                OutlineMode => True
            }
    }

mode_label : GameMode -> Str
mode_label = |mode|
    match mode {
        FlagMode => "FLAG MODE"
        OutlineMode => "COUNTRY OUTLINE"
    }

mode_badge : GameMode -> Str
mode_badge = |mode|
    match mode {
        FlagMode => "FLAGS"
        OutlineMode => "MAP"
    }

next_rand : U64 -> { val : U64, seed : U64 }
next_rand = |s| {
    n = (s * 48271 + 12345) % 2147483647
    next_s = if n < 1 { 1 } else { n }
    { val: n, seed: next_s }
}

insert_sorted : List({ key : U64, item : FlagDef }), { key : U64, item : FlagDef } -> List({ key : U64, item : FlagDef })
insert_sorted = |sorted, entry| {
    var $result = []
    var $inserted = False
    for cur in sorted {
        if !$inserted and entry.key < cur.key {
            $result = List.append($result, entry)
            $inserted = True
        }
        $result = List.append($result, cur)
    }
    if !$inserted {
        $result = List.append($result, entry)
    }
    $result
}

shuffle_flags : U64, List(FlagDef) -> { items : List(FlagDef), seed : U64 }
shuffle_flags = |seed, items| {
    w1 = next_rand(seed).seed
    w2 = next_rand(w1).seed
    w3 = next_rand(w2).seed
    var $s = next_rand(w3).seed
    var $sorted = []
    for item in items {
        step = next_rand($s)
        $s = step.seed
        $sorted = insert_sorted($sorted, { key: step.val, item })
    }
    var $out = []
    for entry in $sorted {
        $out = List.append($out, entry.item)
    }
    { items: $out, seed: $s }
}

contains_str : List(Str), Str -> Bool
contains_str = |xs, needle| {
    var $found = False
    for x in xs {
        if x == needle {
            $found = True
        }
    }
    $found
}

take_unique_3 : List(FlagDef) -> List(FlagDef)
take_unique_3 = |list| {
    var $seen = []
    var $acc = []
    for item in list {
        if List.len($acc) < 3 and !contains_str($seen, item.id) {
            $seen = List.append($seen, item.id)
            $acc = List.append($acc, item)
        }
    }
    $acc
}

find_flag_index : List(FlagDef), Str -> I32
find_flag_index = |list, target_id| {
    var $idx = 0.I32
    var $found = 0.I32
    var $matched = False
    for item in list {
        if !$matched and item.id == target_id {
            $found = $idx
            $matched = True
        }
        $idx = $idx + 1
    }
    $found
}

build_choices : U64, GameMode, I32, FlagDef -> { choices : List(FlagDef), correct_slot : I32, seed : U64 }
build_choices = |seed, mode, lvl, target| {
    others = List.keep_if(all_flags, |f| f.id != target.id)
    primary_pool =
        if lvl >= 3 {
            match mode {
                FlagMode => List.keep_if(others, |f| f.group == target.group or f.continent == target.continent)
                OutlineMode => List.keep_if(others, |f| f.continent == target.continent)
            }
        } else {
            match mode {
                FlagMode => List.keep_if(others, |f| f.level <= lvl + 1 and f.group != target.group)
                OutlineMode => List.keep_if(others, |f| f.level <= lvl + 1 and f.continent != target.continent)
            }
        }

    shuf_primary = shuffle_flags(seed, primary_pool)
    shuf_fallback = shuffle_flags(shuf_primary.seed, others)
    distractors = take_unique_3(List.concat(shuf_primary.items, shuf_fallback.items))
    final_shuf = shuffle_flags(shuf_fallback.seed, List.concat([target], distractors))
    correct_slot = find_flag_index(final_shuf.items, target.id)
    { choices: final_shuf.items, correct_slot, seed: final_shuf.seed }
}

# ── MODEL LIFECYCLE ────────────────────────────────────────────────────────

begin_level : I32, Model -> Model
begin_level = |lvl, m| {
    lvl_flags = flags_for_level(lvl)
    shuf = shuffle_flags(m.rng, lvl_flags)
    first_flag =
        match List.get(shuf.items, 0) {
            Ok(f) => f
            Err(_) => default_flag
        }
    var $rest = []
    var $i = 0.U64
    for item in shuf.items {
        if $i > 0 {
            $rest = List.append($rest, item)
        }
        $i = $i + 1
    }
    built = build_choices(shuf.seed, m.mode, lvl, first_flag)
    lvl_len = List.len(lvl_flags).to_i32_wrap()
    {
        phase: Question,
        mode: m.mode,
        rng: built.seed,
        theme: m.theme,
        level: lvl,
        queue: $rest,
        current: first_flag,
        choices: built.choices,
        correct_slot: built.correct_slot,
        question_num: 1,
        level_total: max_i32(1, lvl_len),
        level_score: 0,
        total_score: m.total_score,
        total_answered: m.total_answered,
        streak: m.streak,
        best_streak: m.best_streak,
        elapsed_sec: m.elapsed_sec,
        pulse_time: m.pulse_time,
        music_on: m.music_on,
        prev_pad: m.prev_pad,
    }
}

start_game : U64, Color.Theme, GameMode, Bool, PrevPad -> Model
start_game = |seed, theme, mode, music_on, prev_pad| {
    base = {
        phase: Question,
        mode,
        rng: seed,
        theme,
        level: 1,
        queue: [],
        current: default_flag,
        choices: [],
        correct_slot: 0,
        question_num: 1,
        level_total: 10,
        level_score: 0,
        total_score: 0,
        total_answered: 0,
        streak: 0,
        best_streak: 0,
        elapsed_sec: 0.0,
        pulse_time: 0.0,
        music_on,
        prev_pad,
    }
    begin_level(1, base)
}

init_title : U64, Color.Theme, GameMode, Bool, PrevPad -> Model
init_title = |seed, theme, mode, music_on, prev_pad| {
    started = start_game(seed, theme, mode, music_on, prev_pad)
    { ..started, phase: Title }
}

init_game : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> Model
init_game = |flags| {
    s = if flags.seed == 0 { 2026.U64 } else { flags.seed.to_u64() }
    sd = Save.parse(flags.saved)
    saved_mode = if Save.get_str(sd, "mode", "flags") == "outline" { OutlineMode } else { FlagMode }
    saved_music = Save.get_bool(sd, "music", False)
    saved_best = Save.get_i32(sd, "best_streak", 0)
    m = init_title(s, flags.theme, saved_mode, saved_music, empty_prev_pad)
    { ..m, best_streak: saved_best }
}

music_track_for : Phase, Bool -> Str
music_track_for = |phase, on|
    if !on {
        "none"
    } else {
        match phase {
            GrandVictory => "win"
            _ => "hub"
        }
    }

advance_after_reveal : Model, List(Str) -> { model : Model, sfx : List(Str), music : Str }
advance_after_reveal = |m, sfx0|
    match List.get(m.queue, 0) {
        Ok(next_flag) => {
            var $rest = []
            var $i = 0.U64
            for item in m.queue {
                if $i > 0 {
                    $rest = List.append($rest, item)
                }
                $i = $i + 1
            }
            built = build_choices(m.rng, m.mode, m.level, next_flag)
            next_m = {
                ..m,
                phase: Question,
                rng: built.seed,
                current: next_flag,
                queue: $rest,
                choices: built.choices,
                correct_slot: built.correct_slot,
                question_num: m.question_num + 1,
            }
            { model: next_m, sfx: sfx0, music: music_track_for(next_m.phase, next_m.music_on) }
        }
        Err(_) =>
            if m.level < total_levels {
                next_m = { ..m, phase: LevelComplete }
                { model: next_m, sfx: List.append(sfx0, "clear"), music: music_track_for(next_m.phase, next_m.music_on) }
            } else {
                next_m = { ..m, phase: GrandVictory }
                { model: next_m, sfx: List.append(sfx0, "clear"), music: music_track_for(next_m.phase, next_m.music_on) }
            }
    }

# ── UPDATE ─────────────────────────────────────────────────────────────────

update_game : Model, Input.Pad, F32 -> { model : Model, sfx : List(Str), music : Str }
update_game = |m0, p, dt_ms| {
    dt = clamp_f32(dt_ms / 1000.0, 0.001, 0.05)
    prev = m0.prev_pad

    left_edge = p.left and !prev.left
    right_edge = p.right and !prev.right
    up_edge = p.up and !prev.up
    down_edge = p.down and !prev.down
    x_edge = p.x and !prev.x
    y_edge = p.y and !prev.y
    a_edge = p.a and !prev.a
    b_edge = p.b and !prev.b
    l_edge = p.l and !prev.l
    start_edge = p.start and !prev.start

    cur_prev = pad_to_prev(p)

    # Optional background music toggle on L shoulder button
    music_on = if l_edge { !m0.music_on } else { m0.music_on }
    sfx_music = if l_edge { ["ui_tick"] } else { [] }

    elapsed_inc =
        match m0.phase {
            Question => dt
            Reveal(_, _, _) => dt
            _ => 0.0
        }

    m1 = {
        ..m0,
        pulse_time: m0.pulse_time + dt,
        elapsed_sec: m0.elapsed_sec + elapsed_inc,
        music_on,
        prev_pad: cur_prev,
    }

    match m1.phase {
        Title =>
            if left_edge or right_edge or y_edge or x_edge {
                next_m = { ..m1, mode: toggle_mode(m1.mode) }
                { model: next_m, sfx: List.append(sfx_music, "ui_tick"), music: music_track_for(next_m.phase, next_m.music_on) }
            } else if a_edge or start_edge {
                pulse_ms = round_i32(m1.pulse_time * 1000.0).to_u64_wrap()
                fresh = start_game(m1.rng + pulse_ms, m1.theme, m1.mode, m1.music_on, cur_prev)
                { model: fresh, sfx: List.append(sfx_music, "ui_launch"), music: music_track_for(fresh.phase, fresh.music_on) }
            } else {
                { model: m1, sfx: sfx_music, music: music_track_for(m1.phase, m1.music_on) }
            }

        Question =>
            if start_edge {
                next_m = { ..m1, phase: InGameMenu(m1.mode, 0) }
                { model: next_m, sfx: List.append(sfx_music, "ui_open"), music: music_track_for(next_m.phase, next_m.music_on) }
            } else {
                # 0 = Top (X Blue), 1 = Left (Y Green), 2 = Right (A Red), 3 = Bottom (B Yellow)
                picked = 
                    if x_edge {
                        0
                    } else if y_edge {
                        1
                    } else if a_edge {
                        2
                    } else if b_edge {
                        3
                    } else {
                        -1
                    }

                if picked >= 0 {
                    is_right = picked == m1.correct_slot
                    new_streak = if is_right { m1.streak + 1 } else { 0 }
                    new_best = max_i32(m1.best_streak, new_streak)
                    ans_sfx =
                        if is_right {
                            if new_streak % 5 == 0 {
                                "diamond"
                            } else {
                                "coin"
                            }
                        } else {
                            "ui_locked"
                        }
                    reveal_dur = if is_right { 0.95 } else { 1.55 }
                    score_add = if is_right { 1 } else { 0 }
                    next_m = {
                        ..m1,
                        phase: Reveal(is_right, picked, reveal_dur),
                        level_score: m1.level_score + score_add,
                        total_score: m1.total_score + score_add,
                        total_answered: m1.total_answered + 1,
                        streak: new_streak,
                        best_streak: new_best,
                    }
                    { model: next_m, sfx: List.append(sfx_music, ans_sfx), music: music_track_for(next_m.phase, next_m.music_on) }
                } else {
                    { model: m1, sfx: sfx_music, music: music_track_for(m1.phase, m1.music_on) }
                }
            }

        InGameMenu(opened_mode, cursor) => {
            mode_changed = !modes_equal(m1.mode, opened_mode)
            if b_edge or start_edge {
                if mode_changed {
                    pulse_ms = round_i32(m1.pulse_time * 1000.0).to_u64_wrap()
                    fresh = start_game(m1.rng + pulse_ms, m1.theme, m1.mode, m1.music_on, cur_prev)
                    { model: fresh, sfx: List.append(sfx_music, "ui_launch"), music: music_track_for(fresh.phase, fresh.music_on) }
                } else {
                    next_m = { ..m1, phase: Question }
                    { model: next_m, sfx: List.append(sfx_music, "ui_tick"), music: music_track_for(next_m.phase, next_m.music_on) }
                }
            } else if up_edge {
                next_cur = (cursor + 3) % 4
                next_m = { ..m1, phase: InGameMenu(opened_mode, next_cur) }
                { model: next_m, sfx: List.append(sfx_music, "ui_move"), music: music_track_for(next_m.phase, next_m.music_on) }
            } else if down_edge {
                next_cur = (cursor + 1) % 4
                next_m = { ..m1, phase: InGameMenu(opened_mode, next_cur) }
                { model: next_m, sfx: List.append(sfx_music, "ui_move"), music: music_track_for(next_m.phase, next_m.music_on) }
            } else if cursor == 1 and (left_edge or right_edge or a_edge) {
                next_m = { ..m1, mode: toggle_mode(m1.mode) }
                { model: next_m, sfx: List.append(sfx_music, "ui_tick"), music: music_track_for(next_m.phase, next_m.music_on) }
            } else if cursor == 2 and (left_edge or right_edge or a_edge) {
                next_on = !m1.music_on
                next_m = { ..m1, music_on: next_on }
                { model: next_m, sfx: List.append(sfx_music, "ui_tick"), music: music_track_for(Question, next_on) }
            } else if a_edge {
                if cursor == 0 {
                    if mode_changed {
                        pulse_ms = round_i32(m1.pulse_time * 1000.0).to_u64_wrap()
                        fresh = start_game(m1.rng + pulse_ms, m1.theme, m1.mode, m1.music_on, cur_prev)
                        { model: fresh, sfx: List.append(sfx_music, "ui_launch"), music: music_track_for(fresh.phase, fresh.music_on) }
                    } else {
                        next_m = { ..m1, phase: Question }
                        { model: next_m, sfx: List.append(sfx_music, "ui_tick"), music: music_track_for(next_m.phase, next_m.music_on) }
                    }
                } else if cursor == 3 {
                    titled = init_title(m1.rng + 3571, m1.theme, m1.mode, m1.music_on, cur_prev)
                    { model: titled, sfx: List.append(sfx_music, "ui_tick"), music: music_track_for(titled.phase, titled.music_on) }
                } else {
                    { model: m1, sfx: sfx_music, music: music_track_for(m1.phase, m1.music_on) }
                }
            } else {
                { model: m1, sfx: sfx_music, music: music_track_for(m1.phase, m1.music_on) }
            }
        }

        Reveal(was_right, picked_slot, timer) => {
            rem = timer - dt
            if rem <= 0.0 or start_edge {
                advance_after_reveal(m1, sfx_music)
            } else {
                next_m = { ..m1, phase: Reveal(was_right, picked_slot, rem) }
                { model: next_m, sfx: sfx_music, music: music_track_for(next_m.phase, next_m.music_on) }
            }
        }

        LevelComplete =>
            if a_edge or start_edge {
                next_lvl = begin_level(m1.level + 1, m1)
                { model: next_lvl, sfx: List.append(sfx_music, "ui_launch"), music: music_track_for(next_lvl.phase, next_lvl.music_on) }
            } else {
                { model: m1, sfx: sfx_music, music: music_track_for(m1.phase, m1.music_on) }
            }

        GrandVictory =>
            if a_edge or start_edge {
                fresh = start_game(m1.rng + 7919, m1.theme, m1.mode, m1.music_on, cur_prev)
                { model: fresh, sfx: List.append(sfx_music, "ui_launch"), music: music_track_for(fresh.phase, fresh.music_on) }
            } else {
                { model: m1, sfx: sfx_music, music: music_track_for(m1.phase, m1.music_on) }
            }
    }
}

# ── FLAG & OUTLINE RENDERERS ───────────────────────────────────────────────

# Scanline-clipped diagonal band strictly confined to [bx, bx+bw) x [by, by+bh).
clipped_diag : I32, I32, I32, I32, I32, I32, I32, I32, I32, U32 -> List(Canvas.Draw)
clipped_diag = |bx, by, bw, bh, x0, y0, x1, y1, half_w, col| {
    min_y = max_i32(by, min_i32(y0, y1))
    max_y = min_i32(by + bh - 1, max_i32(y0, y1))
    dy_total = y1 - y0
    if dy_total == 0 {
        []
    } else {
        var $draws = []
        var $sy = min_y
        while $sy <= max_y {
            cx = x0 + trunc_div(($sy - y0) * (x1 - x0), dy_total)
            rx0 = max_i32(bx, cx - half_w)
            rx1 = min_i32(bx + bw, cx + half_w + 1)
            if rx1 > rx0 {
                $draws = List.append($draws, rect_i(rx0, $sy, rx1 - rx0, 1, col))
            }
            $sy = $sy + 1
        }
        $draws
    }
}

v_tri : I32, I32, I32, I32, U32, U32, U32 -> List(Canvas.Draw)
v_tri = |x, y, w, h, c1, c2, c3| {
    s = w // 3
    [
        rect_i(x, y, s, h, c1),
        rect_i(x + s, y, w - 2 * s, h, c2),
        rect_i(x + w - s, y, s, h, c3),
    ]
}

h_tri : I32, I32, I32, I32, U32, U32, U32 -> List(Canvas.Draw)
h_tri = |x, y, w, h, c1, c2, c3| {
    s = h // 3
    [
        rect_i(x, y, w, s, c1),
        rect_i(x, y + s, w, h - 2 * s, c2),
        rect_i(x, y + h - s, w, s, c3),
    ]
}

nordic_cross : I32, I32, I32, I32, U32, U32, U32, Bool -> List(Canvas.Draw)
nordic_cross = |x, y, w, h, bg, outer, inner, has_inner| {
    cx = x + (w * 5) // 14
    cy = y + h // 2
    base = [
        rect_i(x, y, w, h, bg),
        rect_i(cx - 10, y, 20, h, outer),
        rect_i(x, cy - 10, w, 20, outer),
    ]
    if has_inner {
        List.concat(base, [
            rect_i(cx - 5, y, 10, h, inner),
            rect_i(x, cy - 5, w, 10, inner),
        ])
    } else {
        base
    }
}

draw_flag : Str, I32, I32, I32, I32 -> List(Canvas.Draw)
draw_flag = |id, x, y, w, h|
    if id == "usa" {
        stripe_h = h // 13
        var $draws = []
        var $i = 0.I32
        while $i <= 12 {
            col = if $i % 2 == 0 { hex(0xC82028) } else { hex(0xFFFFFF) }
            sy = y + $i * stripe_h
            sh = if $i == 12 { h - $i * stripe_h } else { stripe_h }
            $draws = List.append($draws, rect_i(x, sy, w, sh, col))
            $i = $i + 1
        }
        cw = (w * 2) // 5
        ch = stripe_h * 7
        $draws = List.append($draws, rect_i(x, y, cw, ch, hex(0x1B336A)))
        var $row = 0.I32
        while $row <= 4 {
            var $col_i = 0.I32
            while $col_i <= 5 {
                sx = x + 4 + ($col_i * (cw - 11)) // 5
                sy = y + 4 + ($row * (ch - 11)) // 4
                $draws = List.append($draws, rect_i(sx, sy, 3, 3, hex(0xFFFFFF)))
                $col_i = $col_i + 1
            }
            $row = $row + 1
        }
        $draws
    } else if id == "canada" {
        side = w // 4
        [
            rect_i(x, y, side, h, hex(0xD82428)),
            rect_i(x + side, y, w - 2 * side, h, hex(0xFFFFFF)),
            rect_i(x + w - side, y, side, h, hex(0xD82428)),
            sprite_c("maple", x + w // 2, y + h // 2, 3.0),
        ]
    } else if id == "japan" {
        [
            rect_i(x, y, w, h, hex(0xFFFFFF)),
            circle_i(x + w // 2, y + h // 2, 30, hex(0xBC002D), True),
        ]
    } else if id == "uk" {
        cx = x + w // 2
        cy = y + h // 2
        d1 = clipped_diag(x, y, w, h, x, y, x + w - 1, y + h - 1, 12, hex(0xFFFFFF))
        d2 = clipped_diag(x, y, w, h, x + w - 1, y, x, y + h - 1, 12, hex(0xFFFFFF))
        d3 = clipped_diag(x, y, w, h, x, y, x + w - 1, y + h - 1, 5, hex(0xC8102E))
        d4 = clipped_diag(x, y, w, h, x + w - 1, y, x, y + h - 1, 5, hex(0xC8102E))
        List.concat(
            List.concat(
                List.concat(
                    List.concat([rect_i(x, y, w, h, hex(0x012169))], d1),
                    d2,
                ),
                List.concat(d3, d4),
            ),
            [
                rect_i(cx - 14, y, 28, h, hex(0xFFFFFF)),
                rect_i(x, cy - 14, w, 28, hex(0xFFFFFF)),
                rect_i(cx - 8, y, 16, h, hex(0xC8102E)),
                rect_i(x, cy - 8, w, 16, hex(0xC8102E)),
            ],
        )
    } else if id == "france" {
        v_tri(x, y, w, h, hex(0x002395), hex(0xFFFFFF), hex(0xED2939))
    } else if id == "italy" {
        v_tri(x, y, w, h, hex(0x009246), hex(0xFFFFFF), hex(0xCE2B37))
    } else if id == "ireland" {
        v_tri(x, y, w, h, hex(0x169B62), hex(0xFFFFFF), hex(0xFF883E))
    } else if id == "belgium" {
        v_tri(x, y, w, h, hex(0x1B1B1F), hex(0xFDDA24), hex(0xEF3340))
    } else if id == "nigeria" {
        v_tri(x, y, w, h, hex(0x008751), hex(0xFFFFFF), hex(0x008751))
    } else if id == "peru" {
        v_tri(x, y, w, h, hex(0xD91023), hex(0xFFFFFF), hex(0xD91023))
    } else if id == "mexico" {
        List.append(
            v_tri(x, y, w, h, hex(0x006847), hex(0xFFFFFF), hex(0xCE1126)),
            sprite_c("eagle", x + w // 2, y + h // 2, 3.0),
        )
    } else if id == "moldova" {
        List.append(
            v_tri(x, y, w, h, hex(0x0046AE), hex(0xFFD200), hex(0xCC092F)),
            sprite_c("moldova_crest", x + w // 2, y + h // 2, 3.2),
        )
    } else if id == "germany" {
        h_tri(x, y, w, h, hex(0x16161A), hex(0xDD0000), hex(0xFFCE00))
    } else if id == "netherlands" {
        h_tri(x, y, w, h, hex(0xAE1C28), hex(0xFFFFFF), hex(0x21468B))
    } else if id == "austria" {
        h_tri(x, y, w, h, hex(0xED2939), hex(0xFFFFFF), hex(0xED2939))
    } else if id == "spain" {
        top = h // 4
        [
            rect_i(x, y, w, top, hex(0xAA151B)),
            rect_i(x, y + top, w, h - 2 * top, hex(0xF1BF00)),
            rect_i(x, y + h - top, w, top, hex(0xAA151B)),
            sprite_c("spain_crest", x + w // 3, y + h // 2, 3.0),
        ]
    } else if id == "india" {
        List.append(
            h_tri(x, y, w, h, hex(0xFF9933), hex(0xFFFFFF), hex(0x138808)),
            sprite_c("chakra", x + w // 2, y + h // 2, 2.5),
        )
    } else if id == "argentina" {
        List.append(
            h_tri(x, y, w, h, hex(0x74ACDF), hex(0xFFFFFF), hex(0x74ACDF)),
            sprite_c("sun_y", x + w // 2, y + h // 2, 2.5),
        )
    } else if id == "egypt" {
        List.append(
            h_tri(x, y, w, h, hex(0xCE1126), hex(0xFFFFFF), hex(0x16161A)),
            sprite_c("eagle", x + w // 2, y + h // 2, 2.5),
        )
    } else if id == "colombia" {
        half = h // 2
        q = h // 4
        [
            rect_i(x, y, w, half, hex(0xFCD116)),
            rect_i(x, y + half, w, q, hex(0x003893)),
            rect_i(x, y + half + q, w, h - half - q, hex(0xCE1126)),
        ]
    } else if id == "poland" {
        [
            rect_i(x, y, w, h // 2, hex(0xFFFFFF)),
            rect_i(x, y + h // 2, w, h - h // 2, hex(0xDC143C)),
        ]
    } else if id == "ukraine" {
        [
            rect_i(x, y, w, h // 2, hex(0x0057B7)),
            rect_i(x, y + h // 2, w, h - h // 2, hex(0xFFD700)),
        ]
    } else if id == "brazil" {
        cx = x + w // 2
        cy = y + h // 2
        var $draws = [rect_i(x, y, w, h, hex(0x009C3B))]
        var $dy = -38.I32
        while $dy <= 38 {
            span = ((38 - abs_i32($dy)) * 60) // 38
            $draws = List.append($draws, rect_i(cx - span, cy + $dy, span * 2, 1, hex(0xFFDF00)))
            $dy = $dy + 1
        }
        $draws = List.append($draws, circle_i(cx, cy, 22, hex(0x002776), True))
        $draws = List.append($draws, rect_i(cx - 21, cy - 2, 42, 5, hex(0xFFFFFF)))
        $draws
    } else if id == "china" {
        [
            rect_i(x, y, w, h, hex(0xDE2910)),
            sprite_c("star_y", x + 26, y + 26, 2.5),
            rect_i(x + 46, y + 12, 5, 5, hex(0xFFDE00)),
            rect_i(x + 53, y + 21, 5, 5, hex(0xFFDE00)),
            rect_i(x + 53, y + 33, 5, 5, hex(0xFFDE00)),
            rect_i(x + 46, y + 42, 5, 5, hex(0xFFDE00)),
        ]
    } else if id == "vietnam" {
        [
            rect_i(x, y, w, h, hex(0xDA251D)),
            sprite_c("star_y", x + w // 2, y + h // 2, 4.5),
        ]
    } else if id == "morocco" {
        [
            rect_i(x, y, w, h, hex(0xC1272D)),
            sprite_c("star_g", x + w // 2, y + h // 2, 4.0),
        ]
    } else if id == "turkey" {
        cx = x + 62
        cy = y + h // 2
        [
            rect_i(x, y, w, h, hex(0xE30A17)),
            circle_i(cx, cy, 24, hex(0xFFFFFF), True),
            circle_i(cx + 7, cy, 19, hex(0xE30A17), True),
            sprite_c("star_w", cx + 30, cy, 2.2),
        ]
    } else if id == "switzerland" {
        cx = x + w // 2
        cy = y + h // 2
        [
            rect_i(x, y, w, h, hex(0xDA291C)),
            rect_i(cx - 10, cy - 30, 20, 60, hex(0xFFFFFF)),
            rect_i(cx - 30, cy - 10, 60, 20, hex(0xFFFFFF)),
        ]
    } else if id == "sweden" {
        nordic_cross(x, y, w, h, hex(0x006AA7), hex(0xFECC02), 0, False)
    } else if id == "finland" {
        nordic_cross(x, y, w, h, hex(0xFFFFFF), hex(0x003580), 0, False)
    } else if id == "denmark" {
        nordic_cross(x, y, w, h, hex(0xC8102E), hex(0xFFFFFF), 0, False)
    } else if id == "norway" {
        nordic_cross(x, y, w, h, hex(0xBA0C2F), hex(0xFFFFFF), hex(0x00205B), True)
    } else if id == "greece" {
        sh = h // 9
        var $draws = []
        var $i = 0.I32
        while $i <= 8 {
            col = if $i % 2 == 0 { hex(0x0D5EAF) } else { hex(0xFFFFFF) }
            bh = if $i == 8 { h - $i * sh } else { sh }
            $draws = List.append($draws, rect_i(x, y + $i * sh, w, bh, col))
            $i = $i + 1
        }
        cs = sh * 5
        $draws = List.append($draws, rect_i(x, y, cs, cs, hex(0x0D5EAF)))
        $draws = List.append($draws, rect_i(x + cs // 2 - 5, y, 10, cs, hex(0xFFFFFF)))
        $draws = List.append($draws, rect_i(x, y + cs // 2 - 5, cs, 10, hex(0xFFFFFF)))
        $draws
    } else if id == "australia" {
        uw = w // 2
        uh = h // 2
        ux = x + uw // 2
        uy = y + uh // 2
        d1 = clipped_diag(x, y, uw, uh, x, y, x + uw - 1, y + uh - 1, 6, hex(0xFFFFFF))
        d2 = clipped_diag(x, y, uw, uh, x + uw - 1, y, x, y + uh - 1, 6, hex(0xFFFFFF))
        d3 = clipped_diag(x, y, uw, uh, x, y, x + uw - 1, y + uh - 1, 2, hex(0xC8102E))
        d4 = clipped_diag(x, y, uw, uh, x + uw - 1, y, x, y + uh - 1, 2, hex(0xC8102E))
        List.concat(
            List.concat(
                List.concat(
                    List.concat([rect_i(x, y, w, h, hex(0x00008B))], d1),
                    d2,
                ),
                List.concat(d3, d4),
            ),
            [
                rect_i(ux - 7, y, 14, uh, hex(0xFFFFFF)),
                rect_i(x, uy - 7, uw, 14, hex(0xFFFFFF)),
                rect_i(ux - 4, y, 8, uh, hex(0xC8102E)),
                rect_i(x, uy - 4, uw, 8, hex(0xC8102E)),
                sprite_c("star_w", x + 38, y + 78, 2.0),
                sprite_c("star_w", x + 116, y + 22, 1.2),
                sprite_c("star_w", x + 100, y + 46, 1.2),
                sprite_c("star_w", x + 132, y + 42, 1.2),
                sprite_c("star_w", x + 116, y + 76, 1.3),
                rect_i(x + 123, y + 56, 4, 4, hex(0xFFFFFF)),
            ],
        )
    } else if id == "south-korea" {
        cx = x + w // 2
        cy = y + h // 2
        var $draws = [
            rect_i(x, y, w, h, hex(0xFFFFFF)),
            circle_i(cx, cy, 22, hex(0xCD2E3A), True),
        ]
        var $dy = 0.I32
        while $dy <= 22 {
            rem_sq = 22 * 22 - $dy * $dy
            span = floor_i32(f32(rem_sq).sqrt())
            if span > 0 {
                $draws = List.append($draws, rect_i(cx - span, cy + $dy, span * 2, 1, hex(0x0047A0)))
            }
            $dy = $dy + 1
        }
        trigrams = [
            circle_i(cx - 11, cy, 11, hex(0xCD2E3A), True),
            circle_i(cx + 11, cy, 11, hex(0x0047A0), True),
            line_i(x + 22, y + 26, x + 36, y + 12, 3, hex(0x16161A)),
            line_i(x + 27, y + 31, x + 41, y + 17, 3, hex(0x16161A)),
            line_i(x + 32, y + 36, x + 46, y + 22, 3, hex(0x16161A)),
            line_i(x + w - 36, y + 12, x + w - 22, y + 26, 3, hex(0x16161A)),
            line_i(x + w - 41, y + 17, x + w - 27, y + 31, 3, hex(0x16161A)),
            line_i(x + w - 46, y + 22, x + w - 32, y + 36, 3, hex(0x16161A)),
            line_i(x + 22, y + h - 26, x + 36, y + h - 12, 3, hex(0x16161A)),
            line_i(x + 27, y + h - 31, x + 41, y + h - 17, 3, hex(0x16161A)),
            line_i(x + 32, y + h - 36, x + 46, y + h - 22, 3, hex(0x16161A)),
            line_i(x + w - 36, y + h - 12, x + w - 22, y + h - 26, 3, hex(0x16161A)),
            line_i(x + w - 41, y + h - 17, x + w - 27, y + h - 31, 3, hex(0x16161A)),
            line_i(x + w - 46, y + h - 22, x + w - 32, y + h - 36, 3, hex(0x16161A)),
        ]
        List.concat($draws, trigrams)
    } else if id == "jamaica" {
        var $draws = [rect_i(x, y, w, h, hex(0x009B3A))]
        half_h = h // 2
        half_w = w // 2
        var $dy = 0.I32
        while $dy < h {
            dist = abs_i32($dy - half_h)
            span = max_i32(0, ((half_h - dist) * half_w) // half_h)
            $draws = List.append($draws, rect_i(x, y + $dy, span, 1, hex(0x16161A)))
            $draws = List.append($draws, rect_i(x + w - span, y + $dy, span, 1, hex(0x16161A)))
            $dy = $dy + 1
        }
        d1 = clipped_diag(x, y, w, h, x, y, x + w - 1, y + h - 1, 11, hex(0xFED100))
        d2 = clipped_diag(x, y, w, h, x + w - 1, y, x, y + h - 1, 11, hex(0xFED100))
        List.concat(List.concat($draws, d1), d2)
    } else if id == "south-africa" {
        cy = y + h // 2
        half_h = h // 2
        w1 = clipped_diag(x, y, w, h, x, y, x + 68, cy, 19, hex(0xFFFFFF))
        w2 = clipped_diag(x, y, w, h, x, y + h - 1, x + 68, cy, 19, hex(0xFFFFFF))
        g1 = clipped_diag(x, y, w, h, x, y, x + 68, cy, 11, hex(0x007749))
        g2 = clipped_diag(x, y, w, h, x, y + h - 1, x + 68, cy, 11, hex(0x007749))
        var $tris = []
        var $dy = 0.I32
        while $dy < h {
            dist = abs_i32($dy - half_h)
            span = max_i32(0, ((half_h - dist) * 56) // half_h)
            $tris = List.append($tris, rect_i(x, y + $dy, span, 1, hex(0xFFB612)))
            $dy = $dy + 1
        }
        var $dy2 = 8.I32
        while $dy2 <= h - 9 {
            dist = abs_i32($dy2 - half_h)
            span = max_i32(0, ((half_h - 8 - dist) * 44) // (half_h - 8))
            $tris = List.append($tris, rect_i(x, y + $dy2, span, 1, hex(0x16161A)))
            $dy2 = $dy2 + 1
        }
        base = [
            rect_i(x, y, w, half_h, hex(0xE03C31)),
            rect_i(x, y + half_h, w, h - half_h, hex(0x001489)),
            rect_i(x, cy - 16, w, 32, hex(0xFFFFFF)),
        ]
        List.concat(
            List.concat(
                List.concat(base, List.concat(w1, w2)),
                List.concat([rect_i(x, cy - 10, w, 20, hex(0x007749))], List.concat(g1, g2)),
            ),
            $tris,
        )
    } else if id == "portugal" {
        green_w = (w * 2) // 5
        [
            rect_i(x, y, green_w, h, hex(0x006600)),
            rect_i(x + green_w, y, w - green_w, h, hex(0xFF0000)),
            sprite_c("portugal_crest", x + green_w, y + h // 2, 3.5),
        ]
    } else if id == "czechia" {
        half_h = h // 2
        half_w = w // 2
        var $draws = [
            rect_i(x, y, w, half_h, hex(0xFFFFFF)),
            rect_i(x, y + half_h, w, h - half_h, hex(0xD7141A)),
        ]
        var $dy = 0.I32
        while $dy < h {
            dist = abs_i32($dy - half_h)
            span = max_i32(0, ((half_h - dist) * half_w) // half_h)
            $draws = List.append($draws, rect_i(x, y + $dy, span, 1, hex(0x11457E)))
            $dy = $dy + 1
        }
        $draws
    } else if id == "chile" {
        half = h // 2
        [
            rect_i(x, y, w, half, hex(0xFFFFFF)),
            rect_i(x, y + half, w, h - half, hex(0xD52B1E)),
            rect_i(x, y, half, half, hex(0x0039A6)),
            sprite_c("star_w", x + half // 2, y + half // 2, 2.4),
        ]
    } else if id == "thailand" {
        u = h // 6
        [
            rect_i(x, y, w, u, hex(0xA51931)),
            rect_i(x, y + u, w, u, hex(0xF4F5F8)),
            rect_i(x, y + 2 * u, w, h - 4 * u, hex(0x2D2A4A)),
            rect_i(x, y + h - 2 * u, w, u, hex(0xF4F5F8)),
            rect_i(x, y + h - u, w, u, hex(0xA51931)),
        ]
    } else {
        [rect_i(x, y, w, h, hex(0x444466))]
    }

draw_outline : Str, I32, I32, I32, I32 -> List(Canvas.Draw)
draw_outline = |id, x, y, w, h| {
    cx = x + w // 2
    cy = y + h // 2
    scale = if w >= 148 { 2.0 } else { 1.5 }
    grid_col = hex(0x12273A)
    compass_col = hex(0x3E6A8A)
    [
        rect_i(x, y, w, h, hex(0x0B1826)),
        rect_i(x + (w * 1) // 6, y, 1, h, grid_col),
        rect_i(x + (w * 2) // 6, y, 1, h, grid_col),
        rect_i(x + (w * 3) // 6, y, 1, h, grid_col),
        rect_i(x + (w * 4) // 6, y, 1, h, grid_col),
        rect_i(x + (w * 5) // 6, y, 1, h, grid_col),
        rect_i(x, y + (h * 1) // 4, w, 1, grid_col),
        rect_i(x, y + (h * 2) // 4, w, 1, grid_col),
        rect_i(x, y + (h * 3) // 4, w, 1, grid_col),
        text_i("N", x + w - 9, y + 4, compass_col, Center, 1),
        rect_i(x + w - 9, y + 13, 1, 5, compass_col),
        rect_i(x + w - 11, y + 15, 5, 1, compass_col),
        sprite_c("map_${id}", cx, cy, scale),
    ]
}

draw_showcase : GameMode, Str, I32, I32, I32, I32 -> List(Canvas.Draw)
draw_showcase = |mode, id, x, y, w, h|
    match mode {
        FlagMode => draw_flag(id, x, y, w, h)
        OutlineMode => draw_outline(id, x, y, w, h)
    }

# ── PALETTES & UI RENDERING (384 x 240) ────────────────────────────────────

palette_for : Color.Theme -> Palette
palette_for = |theme|
    match theme {
        Ruby => {
            bg: hex(0x140509),
            header_bg: hex(0x2E0A12),
            header_rule: hex(0xDA2E50),
            card_bg: hex(0x260911),
            card_border: hex(0x9E243E),
            frame_bg: hex(0x1C060C),
            frame_border: hex(0xD83858),
            text_primary: hex(0xFFF4F6),
            text_muted: hex(0xC27C8E),
            accent: hex(0xFF7896),
            pill_bg: hex(0x521222),
        }
        Teal => {
            bg: hex(0x041611),
            header_bg: hex(0x062A1F),
            header_rule: hex(0x1ACE9A),
            card_bg: hex(0x082920),
            card_border: hex(0x1A8C6A),
            frame_bg: hex(0x051E17),
            frame_border: hex(0x2CD4A0),
            text_primary: hex(0xECFFF8),
            text_muted: hex(0x66B89D),
            accent: hex(0x5AF4C6),
            pill_bg: hex(0x0D4A38),
        }
        Forest => {
            bg: hex(0x042312),
            header_bg: hex(0x073019),
            header_rule: hex(0x26BA62),
            card_bg: hex(0x082E18),
            card_border: hex(0x1C7440),
            frame_bg: hex(0x042312),
            frame_border: hex(0x34CE70),
            text_primary: hex(0xEEFCF3),
            text_muted: hex(0x68AC80),
            accent: hex(0x5EE48A),
            pill_bg: hex(0x0C4424),
        }
        Stealth => {
            bg: hex(0x08090B),
            header_bg: hex(0x13151A),
            header_rule: hex(0x7C8292),
            card_bg: hex(0x14161C),
            card_border: hex(0x565B68),
            frame_bg: hex(0x0E1014),
            frame_border: hex(0x969CAE),
            text_primary: hex(0xF6F8FC),
            text_muted: hex(0x8A90A0),
            accent: hex(0xCCD2DE),
            pill_bg: hex(0x262932),
        }
        Purple => {
            bg: hex(0x0C071A),
            header_bg: hex(0x190E36),
            header_rule: hex(0x7642E0),
            card_bg: hex(0x1B103A),
            card_border: hex(0x683CC2),
            frame_bg: hex(0x130A2A),
            frame_border: hex(0x9A66F6),
            text_primary: hex(0xF4EEFF),
            text_muted: hex(0x967EC8),
            accent: hex(0xC49EFF),
            pill_bg: hex(0x341B6C),
        }
    }

format_elapsed : F32 -> Str
format_elapsed = |sec| {
    total = max_i32(0, floor_i32(sec))
    mins = total // 60
    secs = total % 60
    sec_str = if secs < 10 { "0${secs.to_str()}" } else { secs.to_str() }
    "${mins.to_str()}:${sec_str}"
}

draw_button_cap : I32, I32, Str, U32 -> List(Canvas.Draw)
draw_button_cap = |x, y, ch, col| [
    rect_i(x + 1, y, 9, 9, hex(0x5E6270)),
    rect_i(x, y + 1, 11, 7, hex(0x5E6270)),
    rect_i(x + 1, y + 1, 9, 7, hex(0x121318)),
    text_i(ch, x + 3, y + 1, col, Left, 1),
]

title_showcase_ids : List(Str)
title_showcase_ids = [
    "usa",
    "italy",
    "japan",
    "brazil",
    "australia",
    "uk",
    "france",
    "canada",
    "greece",
    "mexico",
]

draw_title_screen : Model, Palette -> List(Canvas.Draw)
draw_title_screen = |m, pal| {
    idx_i = floor_i32(m.pulse_time / 1.25)
    n_show = List.len(title_showcase_ids).to_i32_wrap()
    idx = (if idx_i < 0 { 0 } else { idx_i }) % n_show
    country_id =
        match List.get(title_showcase_ids, idx.to_u64_wrap()) {
            Ok(id) => id
            Err(_) => "usa"
        }

    fw = 120.I32
    fh = 80.I32
    fx = (384 - fw) // 2
    fy = 55.I32

    pulse = 0.5 + 0.5 * (m.pulse_time * 5.0).sin()
    cta_bdr = if pulse > 0.5 { hex(0xFFE044) } else { pal.frame_border }
    snd_label = if m.music_on { "[L] SND ON" } else { "[L] SND OFF" }
    mode_pill_col =
        match m.mode {
            FlagMode => hex(0xFFE044)
            OutlineMode => hex(0x5AF4C6)
        }
    total_count_str = List.len(all_flags).to_str()

    top = [
        rect_i(0, 0, 384, 20, pal.header_bg),
        rect_i(0, 20, 384, 1, pal.header_rule),
        text_i("GAYMBOIII", 8, 7, pal.accent, Left, 1),
        text_i(snd_label, 376, 7, pal.text_muted, Right, 1),
        text_i("WORLDLE", 192, 25, hex(0xFFE044), Center, 2),
        text_i("${total_count_str} COUNTRIES  -  4 INCREASING LEVELS", 192, 43, pal.text_muted, Center, 1),
        rect_i(fx - 3, fy - 3, fw + 6, fh + 6, pal.frame_border),
        rect_i(fx - 1, fy - 1, fw + 2, fh + 2, hex(0x0A0B10)),
    ]

    mid = [
        rect_i(fx - 3, fy - 3, fw + 6, 2, pal.frame_border),
        rect_i(fx - 3, fy + fh + 1, fw + 6, 2, pal.frame_border),
        rect_i(fx - 3, fy - 3, 2, fh + 6, pal.frame_border),
        rect_i(fx + fw + 1, fy - 3, 2, fh + 6, pal.frame_border),
        rect_i(58, 142, 268, 18, pal.card_border),
        rect_i(59, 143, 266, 16, pal.card_bg),
        text_i("MODE:", 68, 148, pal.text_muted, Left, 1),
        text_i("<", 110, 148, pal.accent, Left, 1),
        text_i(mode_label(m.mode), 212, 148, mode_pill_col, Center, 1),
        text_i(">", 316, 148, pal.accent, Right, 1),
        rect_i(118, 167, 148, 26, cta_bdr),
        rect_i(120, 169, 144, 22, pal.pill_bg),
    ]

    legend_prefix = [
        text_i("START QUIZ", 170, 177, hex(0xFFFFFF), Left, 1),
        rect_i(18, 202, 348, 1, pal.card_border),
        text_i("< > MODE", 24, 214, pal.accent, Left, 1),
    ]

    legend_suffix = [
        text_i("ANSWER", 154, 214, pal.text_primary, Left, 1),
        text_i("[START] MENU", 290, 214, pal.text_muted, Center, 1),
        text_i("[M] OS", 366, 214, pal.text_muted, Right, 1),
    ]

    var $out = List.concat(top, draw_showcase(m.mode, country_id, fx, fy, fw, fh))
    $out = List.concat($out, mid)
    $out = List.concat($out, draw_button_cap(154, 176, "A", hex(0xFF5656)))
    $out = List.concat($out, legend_prefix)
    $out = List.concat($out, draw_button_cap(96, 213, "X", hex(0x60A2FF)))
    $out = List.concat($out, draw_button_cap(110, 213, "Y", hex(0x54EA74)))
    $out = List.concat($out, draw_button_cap(124, 213, "A", hex(0xFF5656)))
    $out = List.concat($out, draw_button_cap(138, 213, "B", hex(0xFFE044)))
    List.concat($out, legend_suffix)
}

draw_top_bar : Model, Palette -> List(Canvas.Draw)
draw_top_bar = |m, pal| {
    lvl_tag = "LV ${m.level.to_str()}"
    prog = "${m.question_num.to_str()}/${m.level_total.to_str()}"
    badge = mode_badge(m.mode)
    badge_col =
        match m.mode {
            FlagMode => hex(0xFFE044)
            OutlineMode => hex(0x5AF4C6)
        }
    streak_str = "STRK ${m.streak.to_str()}"
    streak_col =
        if m.streak >= 5 {
            hex(0xFFE044)
        } else if m.streak >= 3 {
            hex(0x94F5C6)
        } else {
            pal.text_muted
        }
    time_str = "TIME ${format_elapsed(m.elapsed_sec)}"

    [
        rect_i(0, 0, 384, 20, pal.header_bg),
        rect_i(0, 20, 384, 1, pal.header_rule),
        text_i("WORLDLE", 8, 7, hex(0xFFE044), Left, 1),
        rect_i(56, 5, 30, 11, pal.pill_bg),
        text_i(lvl_tag, 60, 7, hex(0xFFE044), Left, 1),
        text_i(prog, 92, 7, pal.accent, Left, 1),
        rect_i(126, 5, 36, 11, pal.card_bg),
        text_i(badge, 144, 7, badge_col, Center, 1),
        text_i(streak_str, 168, 7, streak_col, Left, 1),
        text_i(time_str, 226, 7, pal.text_primary, Left, 1),
        text_i("[START] MENU", 378, 7, pal.text_muted, Right, 1),
    ]
}

draw_choice_card : Model, Palette, I32, Str, U32, I32, I32 -> List(Canvas.Draw)
draw_choice_card = |m, pal, idx, ch, col, x, y| {
    cw = 146.I32
    ch_h = 22.I32
    label =
        match List.get(m.choices, idx.to_u64_wrap()) {
            Ok(f) => f.name
            Err(_) => "---"
        }

    style =
        match m.phase {
            Reveal(_, picked, _) =>
                if idx == m.correct_slot {
                    { bg: hex(0x165C3E), bdr: hex(0x74FAAC), txt: hex(0xFFFFFF) }
                } else if idx == picked {
                    { bg: hex(0x681A24), bdr: hex(0xFF6E7A), txt: hex(0xFFD4D8) }
                } else {
                    { bg: pal.frame_bg, bdr: pal.card_border, txt: pal.text_muted }
                }
            _ => { bg: pal.card_bg, bdr: pal.card_border, txt: pal.text_primary }
        }

    head = [
        rect_i(x, y, cw, ch_h, style.bdr),
        rect_i(x + 1, y + 1, cw - 2, ch_h - 2, style.bg),
    ]
    List.concat(
        List.concat(head, draw_button_cap(x + 6, y + 6, ch, col)),
        [text_i(label, x + 22, y + 8, style.txt, Left, 1)],
    )
}

draw_quiz_screen : Model, Palette -> List(Canvas.Draw)
draw_quiz_screen = |m, pal| {
    fw = 156.I32
    fh = 104.I32
    fx = (384 - fw) // 2
    fy = 28.I32

    frame_bdr =
        match m.phase {
            Reveal(True, _, _) => hex(0x54E87A)
            Reveal(False, _, _) => hex(0xFF5656)
            _ => pal.frame_border
        }

    prompt_suffix =
        match m.mode {
            FlagMode => " - WHICH FLAG?"
            OutlineMode => " - WHICH COUNTRY?"
        }

    banner =
        match m.phase {
            Reveal(True, _, _) => {
                msg =
                    if m.streak >= 5 and m.streak % 5 == 0 {
                        "STREAK ${m.streak.to_str()}! (${m.current.continent})"
                    } else {
                        "CORRECT! ${m.current.name} (${m.current.continent})"
                    }
                [text_i(msg, 192, 137, hex(0x94F5C6), Center, 1)]
            }
            Reveal(False, _, _) =>
                [text_i("IT WAS ${m.current.name} (${m.current.continent})", 192, 137, hex(0xFF8492), Center, 1)]
            _ =>
                [text_i("${level_name(m.level)}${prompt_suffix}", 192, 137, pal.text_muted, Center, 1)]
        }

    compass = [
        rect_i(190, 181, 4, 4, hex(0x60A2FF)),
        rect_i(183, 187, 4, 4, hex(0x54EA74)),
        rect_i(197, 187, 4, 4, hex(0xFF5656)),
        rect_i(190, 193, 4, 4, hex(0xFFE044)),
    ]

    var $out = [
        rect_i(fx - 3, fy - 3, fw + 6, fh + 6, frame_bdr),
        rect_i(fx - 1, fy - 1, fw + 2, fh + 2, hex(0x0A0B10)),
    ]
    $out = List.concat($out, draw_showcase(m.mode, m.current.id, fx, fy, fw, fh))
    $out = List.concat($out, [
        rect_i(fx - 3, fy - 3, fw + 6, 2, frame_bdr),
        rect_i(fx - 3, fy + fh + 1, fw + 6, 2, frame_bdr),
        rect_i(fx - 3, fy - 3, 2, fh + 6, frame_bdr),
        rect_i(fx + fw + 1, fy - 3, 2, fh + 6, frame_bdr),
    ])
    $out = List.concat($out, banner)
    $out = List.concat($out, draw_choice_card(m, pal, 0, "X", hex(0x60A2FF), 119, 150))
    $out = List.concat($out, draw_choice_card(m, pal, 1, "Y", hex(0x54EA74), 12, 178))
    $out = List.concat($out, draw_choice_card(m, pal, 2, "A", hex(0xFF5656), 226, 178))
    $out = List.concat($out, draw_choice_card(m, pal, 3, "B", hex(0xFFE044), 119, 206))
    List.concat($out, compass)
}

draw_menu_row : Palette, I32, I32, I32, I32, I32, Str, Str, U32 -> List(Canvas.Draw)
draw_menu_row = |pal, px, py, pw, idx, cursor, left_txt, right_txt, val_col| {
    ry = py + 44 + idx * 24
    selected = idx == cursor
    bg = if selected { pal.pill_bg } else { pal.card_bg }
    bdr = if selected { hex(0xFFE044) } else { pal.card_border }
    lbl_col = if selected { hex(0xFFFFFF) } else { pal.text_primary }
    prefix = if selected { "> ${left_txt}" } else { "  ${left_txt}" }

    base = [
        rect_i(px + 14, ry, pw - 28, 20, bdr),
        rect_i(px + 15, ry + 1, pw - 30, 18, bg),
        text_i(prefix, px + 22, ry + 7, lbl_col, Left, 1),
    ]
    if !Str.is_empty(right_txt) {
        List.append(base, text_i(right_txt, px + pw - 22, ry + 7, val_col, Right, 1))
    } else {
        base
    }
}

draw_in_game_menu : Model, Palette, GameMode, I32 -> List(Canvas.Draw)
draw_in_game_menu = |m, pal, opened_mode, cursor| {
    px = 44.I32
    py = 36.I32
    pw = 296.I32
    ph = 174.I32

    mode_changed = !modes_equal(m.mode, opened_mode)
    resume_label = if mode_changed { "START IN NEW MODE" } else { "RESUME QUIZ" }
    music_val = if m.music_on { "< ON >" } else { "< OFF >" }
    mode_val = "< ${mode_label(m.mode)} >"
    mode_val_col =
        match m.mode {
            FlagMode => hex(0xFFE044)
            OutlineMode => hex(0x5AF4C6)
        }

    note_draw =
        if mode_changed {
            text_i("MODE CHANGED - STARTS FRESH LEVEL 1", 192, py + 142, hex(0xFFE044), Center, 1)
        } else {
            text_i("USE < > ON GAME MODE TO SWITCH", 192, py + 142, pal.text_muted, Center, 1)
        }

    var $out = [
        Canvas.alpha(0.72),
        rect_i(0, 21, 384, 219, hex(0x05070C)),
        Canvas.alpha(1.0),
        rect_i(px, py, pw, ph, pal.frame_border),
        rect_i(px + 2, py + 2, pw - 4, ph - 4, pal.frame_bg),
        text_i("WORLDLE MENU", 192, py + 14, hex(0xFFE044), Center, 2),
        rect_i(px + 18, py + 34, pw - 36, 1, pal.card_border),
    ]
    $out = List.concat($out, draw_menu_row(pal, px, py, pw, 0, cursor, resume_label, "", hex(0x94F5C6)))
    $out = List.concat($out, draw_menu_row(pal, px, py, pw, 1, cursor, "GAME MODE", mode_val, mode_val_col))
    $out = List.concat($out, draw_menu_row(pal, px, py, pw, 2, cursor, "MUSIC", music_val, pal.accent))
    $out = List.concat($out, draw_menu_row(pal, px, py, pw, 3, cursor, "TITLE SCREEN", "", pal.text_primary))
    $out = List.append($out, note_draw)
    $out = List.append($out, rect_i(px + 18, py + 152, pw - 36, 1, pal.card_border))
    $out = List.concat($out, draw_button_cap(px + 26, py + 158, "A", hex(0xFF5656)))
    $out = List.concat($out, [
        text_i("SELECT", px + 42, py + 159, pal.text_primary, Left, 1),
        text_i("< > TOGGLE", 192, py + 159, pal.accent, Center, 1),
    ])
    $out = List.concat($out, draw_button_cap(px + 216, py + 158, "B", hex(0xFFE044)))
    List.append($out, text_i("BACK", px + 232, py + 159, pal.text_muted, Left, 1))
}

draw_level_complete : Model, Palette -> List(Canvas.Draw)
draw_level_complete = |m, pal| {
    px = 52.I32
    py = 42.I32
    pw = 280.I32
    ph = 166.I32
    next_lvl = m.level + 1

    head = [
        rect_i(px, py, pw, ph, pal.frame_border),
        rect_i(px + 2, py + 2, pw - 4, ph - 4, pal.frame_bg),
        text_i("LEVEL ${m.level.to_str()} COMPLETE!", 192, py + 18, hex(0xFFE044), Center, 2),
        text_i("${level_name(m.level)}  (${mode_label(m.mode)})", 192, py + 42, pal.accent, Center, 1),
        rect_i(px + 24, py + 56, pw - 48, 1, pal.card_border),
        text_i("SCORE: ${m.level_score.to_str()} / ${m.level_total.to_str()}", 192, py + 68, hex(0x94F5C6), Center, 2),
        text_i("BEST STREAK: ${m.best_streak.to_str()}   TIME: ${format_elapsed(m.elapsed_sec)}", 192, py + 94, pal.text_primary, Center, 1),
        text_i("UP NEXT: LV ${next_lvl.to_str()} ${level_name(next_lvl)}", 192, py + 114, pal.text_muted, Center, 1),
        rect_i(px + 24, py + 132, pw - 48, 1, pal.card_border),
    ]
    List.concat(
        List.concat(head, draw_button_cap(138, py + 144, "A", hex(0xFF5656))),
        [text_i("NEXT LEVEL", 154, py + 145, pal.text_primary, Left, 1)],
    )
}

draw_grand_victory : Model, Palette -> List(Canvas.Draw)
draw_grand_victory = |m, pal| {
    px = 44.I32
    py = 38.I32
    pw = 296.I32
    ph = 174.I32
    acc =
        if m.total_answered > 0 {
            round_i32(f32(m.total_score) * 100.0 / f32(m.total_answered))
        } else {
            100
        }

    head = [
        rect_i(px, py, pw, ph, hex(0xFFE044)),
        rect_i(px + 2, py + 2, pw - 4, ph - 4, pal.frame_bg),
        text_i("WORLDLE", 192, py + 16, hex(0xFFE044), Center, 2),
        text_i("MASTER!", 192, py + 36, hex(0x94F5C6), Center, 2),
        rect_i(px + 24, py + 56, pw - 48, 1, pal.card_border),
        text_i("FINAL SCORE: ${m.total_score.to_str()} / ${m.total_answered.to_str()}", 192, py + 64, pal.text_primary, Center, 2),
        text_i("MODE: ${mode_label(m.mode)}", 192, py + 86, hex(0x5AF4C6), Center, 1),
        text_i("ACCURACY: ${acc.to_str()}%   TIME: ${format_elapsed(m.elapsed_sec)}", 192, py + 100, pal.accent, Center, 1),
        text_i("BEST STREAK: ${m.best_streak.to_str()}", 192, py + 116, hex(0xFFE044), Center, 1),
        rect_i(px + 24, py + 136, pw - 48, 1, pal.card_border),
    ]
    List.concat(
        List.concat(head, draw_button_cap(140, py + 148, "A", hex(0xFF5656))),
        [text_i("PLAY AGAIN", 156, py + 149, pal.text_primary, Left, 1)],
    )
}

render_game : Model -> List(Canvas.Draw)
render_game = |m| {
    pal = palette_for(m.theme)
    bg = [rect_i(0, 0, 384, 240, pal.bg)]
    match m.phase {
        Title => List.concat(bg, draw_title_screen(m, pal))
        LevelComplete => List.concat(List.concat(bg, draw_top_bar(m, pal)), draw_level_complete(m, pal))
        GrandVictory => List.concat(List.concat(bg, draw_top_bar(m, pal)), draw_grand_victory(m, pal))
        InGameMenu(opened_mode, cursor) =>
            List.concat(
                List.concat(List.concat(bg, draw_top_bar(m, pal)), draw_quiz_screen(m, pal)),
                draw_in_game_menu(m, pal, opened_mode, cursor),
            )
        _ => List.concat(List.concat(bg, draw_top_bar(m, pal)), draw_quiz_screen(m, pal))
    }
}

# ── CARTRIDGE ENTRYPOINT ───────────────────────────────────────────────────

game = {
    sprites: sprite_sheet,
    audio: Audio.none,
    init: init_game,
    update: update_game,
    render: render_game,
    live_audio: |_| Audio.none,
    save: |m|
        if m.best_streak > 0 or m.music_on {
            mode_s = match m.mode {
                FlagMode => "flags"
                OutlineMode => "outline"
            }
            Save.encode([
                Save.i32("best_streak", m.best_streak),
                Save.str("mode", mode_s),
                Save.bool("music", m.music_on),
            ])
        } else {
            Save.none
        },
}
