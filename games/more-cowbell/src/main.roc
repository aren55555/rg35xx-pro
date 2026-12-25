app [game] { gb: platform "../../../platforms/gaymboiii-roc/main.roc" }

import gb.Audio
import gb.Canvas
import gb.Color
import gb.Input
import gb.Save
import gb.Sprite

# GAYMBOIII More Cowbell (Roc wasm-canvas-v1)
# - Spins an animated 12" vinyl record playing a quantized 142 BPM chiptune
#   rendition of "(Don't Fear) The Reaper".
# - Pressing ANY button on the handheld (A, B, X, Y, D-Pad, L, R, Start, Select,
#   or flicking either analog stick) strikes the metallic rock cowbell!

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
col_gold = Color.rgb(255, 209, 71)

col_white : U32
col_white = Color.rgb(255, 255, 255)

col_cream : U32
col_cream = Color.rgb(255, 253, 245)

col_cap_rim : U32
col_cap_rim = Color.rgb(94, 98, 112)

col_cap_fill : U32
col_cap_fill = Color.rgb(18, 19, 24)

RingPulse : {
    x : F32,
    y : F32,
    r : F32,
    max_r : F32,
    color : U32,
    life : F32,
    max_life : F32,
}

FloatWord : {
    text : Str,
    x : F32,
    y : F32,
    vy : F32,
    color : U32,
    life : F32,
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
    deck_bg : U32,
    deck_rim : U32,
    panel_bg : U32,
    panel_alt : U32,
    panel_border : U32,
    accent : U32,
    accent_bright : U32,
    gold : U32,
    orange : U32,
    green : U32,
    text_primary : U32,
    text_muted : U32,
    footer_bg : U32,
}

Model : {
    theme : Color.Theme,
    rng : U64,
    time : F32,
    track_started : Bool,
    vinyl_angle : F32,
    hits : U32,
    on_beat_hits : U32,
    fever : F32,
    bell_tilt : F32,
    bell_flash : F32,
    bell_scale : F32,
    arm_jiggle : F32,
    last_hit_label : Str,
    last_hit_color : U32,
    last_hit_timer : F32,
    rings : List(RingPulse),
    words : List(FloatWord),
    sparks : List(Spark),
    prev_pad : Input.Pad,
}

empty_pad : Input.Pad
empty_pad = Input.decode_pad(0, 0, 0, 0, 0)

# Audio bank: quantized "(Don't Fear) The Reaper" WAV loop + 4 rock cowbell slices
audio_bank : Audio.Bank
audio_bank = Audio.samples([
    Audio.wav_loop("reaper_loop", "assets/reaper_loop.wav", 0.72),
    Audio.wav_slice("cowbell_0", "assets/cowbell.wav", 30.0, 369.8, 1.35),
    Audio.wav_slice("cowbell_1", "assets/cowbell.wav", 399.8, 762.0, 1.35),
    Audio.wav_slice("cowbell_2", "assets/cowbell.wav", 792.0, 1238.5, 1.35),
    Audio.wav_slice("cowbell_3", "assets/cowbell.wav", 1268.4, 1579.5, 1.35),
])

# 16x16 steel cowbell pixel sprite
sprite_sheet : Sprite.Sheet
sprite_sheet = Sprite.sheet(
    [
        Sprite.swatch("k", "#0e0c14"),
        Sprite.swatch("s", "#b8c2d6"),
        Sprite.swatch("w", "#f4f7ff"),
        Sprite.swatch("m", "#6b758c"),
        Sprite.swatch("d", "#3b4254"),
        Sprite.swatch("g", "#ffd147"),
        Sprite.swatch("o", "#d98a16"),
    ],
    [
        Sprite.define(
            "cowbell",
            [
                "......kkkk......",
                ".....kggggk.....",
                ".....ko..ok.....",
                "....kkkkkkkk....",
                "...kwwssssmmk...",
                "...kwsssssmmk...",
                "..kwwsssssmmdk..",
                "..kwssssssmmmk..",
                "..kwssssssmmmk..",
                ".kwwssssssmmmdk.",
                ".kwsssssssmmmmk.",
                ".kwsssssssmmmdk.",
                "kwwsssssssmmmmdk",
                "kddddddddddddddk",
                "kmmddddddddddmmk",
                ".kkkkkkkkkkkkkk.",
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
    save: |m|
        if m.hits > 0 {
            Save.encode([
                Save.u32("hits", m.hits),
                Save.u32("on_beat_hits", m.on_beat_hits),
            ])
        } else {
            Save.none
        },
}

# Utilities

clamp_f32 : F32, F32, F32 -> F32
clamp_f32 = |lo, hi, v|
    if v < lo {
        lo
    } else if v > hi {
        hi
    } else {
        v
    }

min_f32 : F32, F32 -> F32
min_f32 = |a, b| if a < b { a } else { b }

max_f32 : F32, F32 -> F32
max_f32 = |a, b| if a > b { a } else { b }

floor_u32 : F32 -> U32
floor_u32 = |x|
    if x <= 0.0 {
        0
    } else {
        match x.to_u32_try() {
            Ok(n) => n
            Err(_) => 0
        }
    }

round_u32 : F32 -> U32
round_u32 = |x| floor_u32(x + 0.5)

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

take_rings : List(RingPulse), U64, U64, List(RingPulse) -> List(RingPulse)
take_rings = |items, limit, idx, acc|
    if idx >= limit {
        acc
    } else {
        match List.get(items, idx) {
            Ok(it) => take_rings(items, limit, idx + 1, List.append(acc, it))
            Err(_) => acc
        }
    }

take_words : List(FloatWord), U64, U64, List(FloatWord) -> List(FloatWord)
take_words = |items, limit, idx, acc|
    if idx >= limit {
        acc
    } else {
        match List.get(items, idx) {
            Ok(it) => take_words(items, limit, idx + 1, List.append(acc, it))
            Err(_) => acc
        }
    }

take_sparks : List(Spark), U64, U64, List(Spark) -> List(Spark)
take_sparks = |items, limit, idx, acc|
    if idx >= limit {
        acc
    } else {
        match List.get(items, idx) {
            Ok(it) => take_sparks(items, limit, idx + 1, List.append(acc, it))
            Err(_) => acc
        }
    }

# Init

init : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> Model
init = |flags| {
    s = if flags.seed == 0 { 1976.U64 } else { flags.seed.to_u64() }
    sd = Save.parse(flags.saved)
    {
        theme: flags.theme,
        rng: s,
        time: 0.0,
        track_started: False,
        vinyl_angle: 0.0,
        hits: Save.get_u32(sd, "hits", 0),
        on_beat_hits: Save.get_u32(sd, "on_beat_hits", 0),
        fever: 0.08,
        bell_tilt: 0.0,
        bell_flash: 0.0,
        bell_scale: 0.0,
        arm_jiggle: 0.0,
        last_hit_label: "",
        last_hit_color: col_gold,
        last_hit_timer: 0.0,
        rings: [],
        words: [],
        sparks: [],
        prev_pad: empty_pad,
    }
}

# Update

decay_rings : List(RingPulse), F32, U64, List(RingPulse) -> List(RingPulse)
decay_rings = |items, dt, idx, acc|
    match List.get(items, idx) {
        Ok(rg) => {
            next_life = rg.life - dt
            if next_life <= 0.0 {
                decay_rings(items, dt, idx + 1, acc)
            } else {
                prog = 1.0 - (next_life / rg.max_life)
                updated = {
                    x: rg.x,
                    y: rg.y,
                    r: 12.0 + prog * rg.max_r,
                    max_r: rg.max_r,
                    color: rg.color,
                    life: next_life,
                    max_life: rg.max_life,
                }
                decay_rings(items, dt, idx + 1, List.append(acc, updated))
            }
        }
        Err(_) => acc
    }

decay_words : List(FloatWord), F32, U64, List(FloatWord) -> List(FloatWord)
decay_words = |items, dt, idx, acc|
    match List.get(items, idx) {
        Ok(w) => {
            next_life = w.life - dt
            if next_life <= 0.0 {
                decay_words(items, dt, idx + 1, acc)
            } else {
                updated = {
                    text: w.text,
                    x: w.x,
                    y: w.y + w.vy * dt,
                    vy: w.vy,
                    color: w.color,
                    life: next_life,
                }
                decay_words(items, dt, idx + 1, List.append(acc, updated))
            }
        }
        Err(_) => acc
    }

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
                    vy: sp.vy + 160.0 * dt,
                    color: sp.color,
                    life: next_life,
                }
                decay_sparks(items, dt, idx + 1, List.append(acc, updated))
            }
        }
        Err(_) => acc
    }

spawn_sparks : U32, U32, U64, List(Spark) -> { sparks : List(Spark), rng : U64 }
spawn_sparks = |count, accent_col, rng0, acc|
    if count == 0 {
        { sparks: acc, rng: rng0 }
    } else {
        r1 = rand_i32(-90, 90, rng0)
        r2 = rand_i32(-115, -20, r1.rng)
        r3 = rand_i32(0, 2, r2.rng)
        col =
            if r3.val == 0 {
                accent_col
            } else if r3.val == 1 {
                col_gold
            } else {
                col_cream
            }
        sp : Spark
        sp = {
            x: 44.0,
            y: 56.0,
            vx: r1.val.to_f32(),
            vy: r2.val.to_f32(),
            color: col,
            life: 0.42,
        }
        spawn_sparks(count - 1, accent_col, r3.rng, List.append(acc, sp))
    }

phrase_for_index : I32 -> Str
phrase_for_index = |i|
    if i == 0 {
        "CLANG!"
    } else if i == 1 {
        "DING!"
    } else if i == 2 {
        "MORE!"
    } else if i == 3 {
        "COWBELL!"
    } else if i == 4 {
        "TONK!"
    } else {
        "FEVER!"
    }

trigger_cowbell_hit : Str, U32, Model -> { model : Model, cue : Str }
trigger_cowbell_hit = |cue, accent_col, m| {
    # Check beat alignment against 142 BPM quarter-note grid (0.422535s/beat)
    beat_dur = 60.0 / 142.0
    beat_pos = m.time / beat_dur
    frac = beat_pos - floor_u32(beat_pos).to_f32()
    dist_to_beat = min_f32(frac, 1.0 - frac)
    on_beat = dist_to_beat < 0.24

    next_hits = m.hits + 1
    next_on_beat = if on_beat { m.on_beat_hits + 1 } else { m.on_beat_hits }
    fever_gain = if on_beat { 0.13 } else { 0.085 }

    r1 = rand_i32(0, 5, m.rng)
    r2 = rand_i32(-26, 26, r1.rng)

    phrase =
        if on_beat and (next_hits % 3) == 0 {
            "GROOVY!"
        } else {
            phrase_for_index(r1.val)
        }

    new_word : FloatWord
    new_word = {
        text: phrase,
        x: 56.0 + r2.val.to_f32(),
        y: 46.0,
        vy: -34.0,
        color: accent_col,
        life: 0.72,
    }

    new_ring : RingPulse
    new_ring = {
        x: 44.0,
        y: 56.0,
        r: 12.0,
        max_r: 44.0,
        color: accent_col,
        life: 0.42,
        max_life: 0.42,
    }

    sp_res = spawn_sparks(7, accent_col, r2.rng, [])

    tilt_dir = if (next_hits % 2) == 0 { 1.0 } else { -1.0 }
    hit_label = if on_beat { "IN THE POCKET!" } else { "MORE COWBELL!" }

    next_rings = take_rings(List.concat([new_ring], m.rings), 6, 0, [])
    next_words = take_words(List.concat([new_word], m.words), 8, 0, [])
    next_sparks = take_sparks(List.concat(sp_res.sparks, m.sparks), 24, 0, [])

    {
        model: {
            ..m,
            hits: next_hits,
            on_beat_hits: next_on_beat,
            fever: min_f32(1.0, m.fever + fever_gain),
            bell_tilt: tilt_dir,
            bell_flash: 1.0,
            bell_scale: 1.0,
            arm_jiggle: 1.0,
            last_hit_label: hit_label,
            last_hit_color: accent_col,
            last_hit_timer: 0.65,
            rings: next_rings,
            words: next_words,
            sparks: next_sparks,
            rng: sp_res.rng,
        },
        cue,
    }
}

update : Model, Input.Pad, F32 -> { model : Model, sfx : List(Str), music : Str }
update = |m0, pad, dt_ms| {
    is_real_frame = dt_ms > 0.0
    dt = clamp_f32(0.001, 0.05, dt_ms / 1000.0)

    # 33 1/3 RPM = 3.49066 rad/sec!
    next_angle = m0.vinyl_angle + dt * 3.49066

    rings1 = decay_rings(m0.rings, dt, 0, [])
    words1 = decay_words(m0.words, dt, 0, [])
    sparks1 = decay_sparks(m0.sparks, dt, 0, [])

    start_sfx =
        if is_real_frame and !m0.track_started {
            ["reaper_loop"]
        } else {
            []
        }

    m1 = {
        ..m0,
        time: m0.time + dt,
        track_started: m0.track_started or is_real_frame,
        vinyl_angle: next_angle,
        fever: max_f32(0.06, m0.fever - dt * 0.085),
        bell_tilt: m0.bell_tilt * (1.0 - min_f32(1.0, dt * 14.0)),
        bell_flash: max_f32(0.0, m0.bell_flash - dt * 9.0),
        bell_scale: max_f32(0.0, m0.bell_scale - dt * 8.0),
        arm_jiggle: max_f32(0.0, m0.arm_jiggle - dt * 7.0),
        last_hit_timer: max_f32(0.0, m0.last_hit_timer - dt),
        rings: rings1,
        words: words1,
        sparks: sparks1,
    }

    prev = m0.prev_pad
    stick_flick =
        (pad.lx.abs() > 0.65 and prev.lx.abs() <= 0.65)
        or (pad.rx.abs() > 0.65 and prev.rx.abs() <= 0.65)

    any_other =
        (pad.up and !prev.up)
        or (pad.down and !prev.down)
        or (pad.left and !prev.left)
        or (pad.right and !prev.right)
        or (pad.l and !prev.l)
        or (pad.r and !prev.r)
        or (pad.start and !prev.start)
        or (pad.select and !prev.select)
        or stick_flick

    hit_opt : [Hit(Str, U32), None]
    hit_opt =
        if pad.a and !prev.a {
            Hit("cowbell_0", col_btn_a)
        } else if pad.x and !prev.x {
            Hit("cowbell_1", col_btn_x)
        } else if pad.b and !prev.b {
            Hit("cowbell_2", col_btn_b)
        } else if pad.y and !prev.y {
            Hit("cowbell_3", col_btn_y)
        } else if any_other {
            cue = "cowbell_${U32.to_str(m1.hits % 4)}"
            Hit(cue, col_gold)
        } else {
            None
        }

    match hit_opt {
        Hit(cue, accent_col) => {
            res = trigger_cowbell_hit(cue, accent_col, m1)
            {
                model: { ..res.model, prev_pad: pad },
                sfx: List.append(start_sfx, res.cue),
                music: "none",
            }
        }
        None => {
            model: { ..m1, prev_pad: pad },
            sfx: start_sfx,
            music: "none",
        }
    }
}

# Theme palettes (exact 1:1 match with More Cowbell themes)

palette_for : Color.Theme -> Palette
palette_for = |theme|
    match theme {
        Teal => {
            bg: Color.rgb(6, 24, 23),
            header_bg: Color.rgb(10, 39, 36),
            header_border: Color.rgb(28, 107, 96),
            deck_bg: Color.rgb(17, 36, 35),
            deck_rim: Color.rgb(35, 79, 75),
            panel_bg: Color.rgb(8, 32, 29),
            panel_alt: Color.rgb(14, 48, 44),
            panel_border: Color.rgb(29, 92, 84),
            accent: Color.rgb(45, 212, 191),
            accent_bright: Color.rgb(103, 242, 222),
            gold: col_gold,
            orange: Color.rgb(247, 147, 26),
            green: col_btn_y,
            text_primary: Color.rgb(240, 253, 249),
            text_muted: Color.rgb(124, 176, 168),
            footer_bg: Color.rgb(4, 18, 17),
        }
        Ruby => {
            bg: Color.rgb(24, 7, 14),
            header_bg: Color.rgb(43, 12, 24),
            header_border: Color.rgb(125, 34, 66),
            deck_bg: Color.rgb(36, 17, 25),
            deck_rim: Color.rgb(89, 34, 56),
            panel_bg: Color.rgb(32, 9, 18),
            panel_alt: Color.rgb(47, 14, 28),
            panel_border: Color.rgb(102, 28, 56),
            accent: Color.rgb(255, 92, 138),
            accent_bright: Color.rgb(255, 153, 184),
            gold: col_gold,
            orange: Color.rgb(247, 147, 26),
            green: col_btn_y,
            text_primary: Color.rgb(255, 241, 245),
            text_muted: Color.rgb(184, 122, 143),
            footer_bg: Color.rgb(18, 4, 9),
        }
        Stealth => {
            bg: Color.rgb(12, 15, 22),
            header_bg: Color.rgb(21, 26, 38),
            header_border: Color.rgb(57, 68, 92),
            deck_bg: Color.rgb(23, 28, 38),
            deck_rim: Color.rgb(54, 64, 84),
            panel_bg: Color.rgb(17, 22, 33),
            panel_alt: Color.rgb(26, 33, 48),
            panel_border: Color.rgb(47, 57, 79),
            accent: Color.rgb(109, 156, 255),
            accent_bright: Color.rgb(163, 192, 255),
            gold: col_gold,
            orange: Color.rgb(247, 147, 26),
            green: col_btn_y,
            text_primary: Color.rgb(244, 246, 251),
            text_muted: Color.rgb(136, 148, 173),
            footer_bg: Color.rgb(8, 10, 15),
        }
        Forest => {
            bg: Color.rgb(8, 23, 11),
            header_bg: Color.rgb(16, 41, 20),
            header_border: Color.rgb(43, 107, 53),
            deck_bg: Color.rgb(18, 36, 21),
            deck_rim: Color.rgb(41, 84, 49),
            panel_bg: Color.rgb(12, 32, 16),
            panel_alt: Color.rgb(20, 50, 25),
            panel_border: Color.rgb(36, 89, 44),
            accent: Color.rgb(56, 217, 85),
            accent_bright: Color.rgb(125, 242, 146),
            gold: col_gold,
            orange: Color.rgb(247, 147, 26),
            green: col_btn_y,
            text_primary: Color.rgb(240, 253, 241),
            text_muted: Color.rgb(127, 176, 134),
            footer_bg: Color.rgb(6, 17, 8),
        }
        Purple => {
            bg: Color.rgb(18, 10, 33),
            header_bg: Color.rgb(30, 17, 56),
            header_border: Color.rgb(92, 51, 168),
            deck_bg: Color.rgb(27, 20, 41),
            deck_rim: Color.rgb(71, 51, 110),
            panel_bg: Color.rgb(23, 14, 44),
            panel_alt: Color.rgb(35, 21, 66),
            panel_border: Color.rgb(76, 41, 138),
            accent: Color.rgb(162, 89, 255),
            accent_bright: Color.rgb(206, 166, 255),
            gold: col_gold,
            orange: Color.rgb(247, 147, 26),
            green: col_btn_y,
            text_primary: Color.rgb(247, 242, 255),
            text_muted: Color.rgb(155, 133, 191),
            footer_bg: Color.rgb(12, 6, 23),
        }
    }

# Rendering helpers

append_button_cap : List(Canvas.Draw), F32, F32, Str, U32 -> List(Canvas.Draw)
append_button_cap = |acc, x, y, ch, col| {
    a1 = List.append(acc, Canvas.rect(x + 1.0, y, 9.0, 9.0, col_cap_rim))
    a2 = List.append(a1, Canvas.rect(x, y + 1.0, 11.0, 7.0, col_cap_rim))
    a3 = List.append(a2, Canvas.rect(x + 1.0, y + 1.0, 9.0, 7.0, col_cap_fill))
    List.append(a3, Canvas.text(ch, x + 3.0, y + 1.0, col, Left, 1))
}

append_beat_dots : List(Canvas.Draw), Palette, U32, U32 -> List(Canvas.Draw)
append_beat_dots = |acc, pal, beat_idx, i|
    if i >= 4 {
        acc
    } else {
        col = if i == beat_idx { pal.gold } else { pal.panel_border }
        next = List.append(acc, Canvas.circle(210.0 + i.to_f32() * 11.0, 9.0, 3.0, col, True))
        append_beat_dots(next, pal, beat_idx, i + 1)
    }

append_header : List(Canvas.Draw), Palette, U32, Model -> List(Canvas.Draw)
append_header = |acc, pal, beat_idx, m| {
    fever_badge = if m.fever >= 0.9 { "MAX FEVER!!" } else { "142 BPM  *  33 RPM" }
    badge_col = if m.fever >= 0.9 { pal.gold } else { pal.accent_bright }
    a1 = List.append(acc, Canvas.rect(0.0, 0.0, 384.0, 18.0, pal.header_bg))
    a2 = List.append(a1, Canvas.rect(0.0, 18.0, 384.0, 1.0, pal.header_border))
    a3 = List.append(a2, Canvas.text("MORE COWBELL!", 8.0, 6.0, pal.gold, Left, 1))
    a4 = List.append(a3, Canvas.text(fever_badge, 376.0, 6.0, badge_col, Right, 1))
    append_beat_dots(a4, pal, beat_idx, 0)
}

append_strobe_dots : List(Canvas.Draw), F32, F32, F32, U32 -> List(Canvas.Draw)
append_strobe_dots = |acc, cx, cy, ang, i|
    if i >= 16 {
        acc
    } else {
        a = ang + i.to_f32() * (2.0 * pi / 16.0)
        dx = cx + a.cos() * 80.5
        dy = cy + a.sin() * 80.5
        next = List.append(acc, Canvas.rect(dx, dy, 2.0, 2.0, Color.rgb(148, 163, 184)))
        append_strobe_dots(next, cx, cy, ang, i + 1)
    }

sheen_line : F32, F32, F32, F32, U32 -> Canvas.Draw
sheen_line = |cx, cy, ang, offset_rad, col| {
    a = ang + offset_rad
    x1 = cx + a.cos() * 28.0
    y1 = cy + a.sin() * 28.0
    x2 = cx + a.cos() * 73.0
    y2 = cy + a.sin() * 73.0
    Canvas.line(x1, y1, x2, y2, 2.0, col)
}

append_turntable : List(Canvas.Draw), Palette, F32, Model -> List(Canvas.Draw)
append_turntable = |acc, pal, beat_pulse, m| {
    cx = 110.0
    cy = 122.0
    ang = m.vinyl_angle

    deck_bdr =
        if m.fever >= 0.88 and (floor_u32(m.time * 8.0) % 2) == 0 {
            pal.gold
        } else {
            pal.deck_rim
        }

    lbl_dx = ang.cos() * 19.0
    lbl_dy = ang.sin() * 19.0
    lbl_perp_x = (ang + pi / 2.0).cos() * 14.0
    lbl_perp_y = (ang + pi / 2.0).sin() * 14.0

    jiggle = (m.time * 48.0).sin() * m.arm_jiggle * 2.4
    pivot_x = 202.0
    pivot_y = 42.0
    elbow_x = 195.0 + jiggle * 0.5
    elbow_y = 126.0
    head_x = 162.0 + jiggle
    head_y = 162.0 + jiggle * 0.4

    col_screw = Color.rgb(82, 93, 117)
    col_led_bg = Color.rgb(56, 13, 20)
    col_platter = Color.rgb(59, 66, 84)
    col_vinyl = Color.rgb(17, 17, 24)
    col_g1 = Color.rgb(29, 30, 43)
    col_g2 = Color.rgb(25, 26, 38)
    col_g3 = Color.rgb(30, 32, 46)
    col_sheen1 = Color.rgb(144, 153, 184)
    col_sheen2 = Color.rgb(78, 85, 112)
    col_lbl_bar = Color.rgb(30, 20, 43)
    col_lbl_red = Color.rgb(217, 72, 15)
    col_silver = Color.rgb(203, 213, 225)
    col_spindle = Color.rgb(18, 19, 24)
    col_arm_base = Color.rgb(51, 58, 77)
    col_arm_cap = Color.rgb(100, 116, 139)
    col_arm_hi = Color.rgb(226, 232, 240)
    col_head = Color.rgb(30, 41, 59)

    # Turntable plinth + screws + strobe LED
    a1 = List.append(acc, Canvas.rect(10.0, 24.0, 214.0, 192.0, pal.deck_bg))
    a2 = List.append(a1, Canvas.rect(10.0, 24.0, 214.0, 2.0, deck_bdr))
    a3 = List.append(a2, Canvas.rect(10.0, 214.0, 214.0, 2.0, deck_bdr))
    a4 = List.append(a3, Canvas.rect(10.0, 24.0, 2.0, 192.0, deck_bdr))
    a5 = List.append(a4, Canvas.rect(222.0, 24.0, 2.0, 192.0, deck_bdr))
    a6 = List.append(a5, Canvas.circle(19.0, 33.0, 2.5, col_screw, True))
    a7 = List.append(a6, Canvas.circle(215.0, 33.0, 2.5, col_screw, True))
    a8 = List.append(a7, Canvas.circle(19.0, 207.0, 2.5, col_screw, True))
    a9 = List.append(a8, Canvas.circle(215.0, 207.0, 2.5, col_screw, True))
    a10 = List.append(a9, Canvas.rect(18.0, 184.0, 8.0, 6.0, col_led_bg))
    a11 = List.append(a10, Canvas.rect(20.0, 186.0, 4.0, 2.0, col_btn_a))

    # Optional golden platter glow at high fever
    a12 =
        if m.fever >= 0.5 {
            g1 = List.append(a11, Canvas.alpha(0.14 + m.fever * 0.2))
            g2 = List.append(g1, Canvas.circle(cx, cy, 85.0 + beat_pulse * 3.0, pal.gold, True))
            List.append(g2, Canvas.alpha(1.0))
        } else {
            a11
        }

    # Metallic platter + black vinyl + 16 rotating strobe dots
    a13 = List.append(a12, Canvas.circle(cx, cy, 82.0, col_platter, True))
    a14 = List.append(a13, Canvas.circle(cx, cy, 78.0, col_vinyl, True))
    a15 = append_strobe_dots(a14, cx, cy, ang, 0)

    # Vinyl grooves
    a16 = List.append(a15, Canvas.circle(cx, cy, 72.0, col_g1, False))
    a17 = List.append(a16, Canvas.circle(cx, cy, 64.0, col_g2, False))
    a18 = List.append(a17, Canvas.circle(cx, cy, 56.0, col_g3, False))
    a19 = List.append(a18, Canvas.circle(cx, cy, 48.0, col_g2, False))
    a20 = List.append(a19, Canvas.circle(cx, cy, 40.0, col_g3, False))
    a21 = List.append(a20, Canvas.circle(cx, cy, 32.0, col_g2, False))

    # Rotating specular reflections
    a22 = List.append(a21, Canvas.alpha(0.32))
    a23 = List.append(a22, sheen_line(cx, cy, ang, 0.4, col_sheen1))
    a24 = List.append(a23, sheen_line(cx, cy, ang, 0.4 + pi, col_sheen1))
    a25 = List.append(a24, sheen_line(cx, cy, ang, 0.58, col_sheen2))
    a26 = List.append(a25, sheen_line(cx, cy, ang, 0.58 + pi, col_sheen2))
    a27 = List.append(a26, Canvas.alpha(1.0))

    # Vintage orange/gold record label
    a28 = List.append(a27, Canvas.circle(cx, cy, 25.0, pal.orange, True))
    a29 = List.append(a28, Canvas.circle(cx, cy, 21.0, pal.gold, True))
    a30 = List.append(a29, Canvas.line(cx - lbl_dx, cy - lbl_dy, cx + lbl_dx, cy + lbl_dy, 4.0, col_lbl_bar))
    a31 = List.append(a30, Canvas.circle(cx + lbl_perp_x, cy + lbl_perp_y, 2.5, col_cream, True))
    a32 = List.append(a31, Canvas.circle(cx - lbl_perp_x, cy - lbl_perp_y, 2.0, col_lbl_red, True))
    a33 = List.append(a32, Canvas.circle(cx, cy, 4.0, col_silver, True))
    a34 = List.append(a33, Canvas.circle(cx, cy, 1.8, col_spindle, True))

    # Tonearm base + S-arm + cartridge headshell
    a35 = List.append(a34, Canvas.circle(pivot_x, pivot_y, 11.0, col_arm_base, True))
    a36 = List.append(a35, Canvas.circle(pivot_x, pivot_y, 7.0, col_arm_cap, True))
    a37 = List.append(a36, Canvas.line(pivot_x, pivot_y, elbow_x, elbow_y, 3.0, col_silver))
    a38 = List.append(a37, Canvas.line(elbow_x, elbow_y, head_x, head_y, 3.0, col_arm_hi))
    a39 = List.append(a38, Canvas.rect(head_x - 4.0, head_y - 3.0, 8.0, 6.0, col_head))
    List.append(a39, Canvas.rect(head_x - 2.0, head_y - 1.0, 4.0, 2.0, pal.gold))
}

append_rings : List(Canvas.Draw), List(RingPulse), U64 -> List(Canvas.Draw)
append_rings = |acc, items, idx|
    match List.get(items, idx) {
        Ok(rg) => {
            a = clamp_f32(0.0, 0.8, rg.life / rg.max_life)
            a1 = List.append(acc, Canvas.alpha(a))
            a2 = List.append(a1, Canvas.circle(rg.x, rg.y, rg.r, rg.color, False))
            a3 = List.append(a2, Canvas.alpha(1.0))
            append_rings(a3, items, idx + 1)
        }
        Err(_) => acc
    }

append_sparks : List(Canvas.Draw), List(Spark), U64 -> List(Canvas.Draw)
append_sparks = |acc, items, idx|
    match List.get(items, idx) {
        Ok(sp) => {
            next = List.append(acc, Canvas.rect(sp.x, sp.y, 3.0, 3.0, sp.color))
            append_sparks(next, items, idx + 1)
        }
        Err(_) => acc
    }

append_words : List(Canvas.Draw), List(FloatWord), U64 -> List(Canvas.Draw)
append_words = |acc, items, idx|
    match List.get(items, idx) {
        Ok(w) => {
            next = List.append(acc, Canvas.text(w.text, w.x, w.y, w.color, Center, 1))
            append_words(next, items, idx + 1)
        }
        Err(_) => acc
    }

append_cowbell_stage : List(Canvas.Draw), Model -> List(Canvas.Draw)
append_cowbell_stage = |acc, m| {
    bx = 44.0 + m.bell_tilt * 3.5
    by = 56.0 - m.bell_scale * 4.0
    sc = 2.1 + m.bell_scale * 0.45

    stick_ang = 0.35 - m.bell_scale * 0.65
    sx1 = bx + 28.0
    sy1 = by - 22.0
    sx2 = sx1 - stick_ang.cos() * 24.0
    sy2 = sy1 + stick_ang.sin() * 24.0

    a1 = append_rings(acc, m.rings, 0)
    a2 = List.append(a1, Canvas.sprite("cowbell", bx, by, Center, m.bell_tilt < 0.0, m.bell_flash > 0.25, sc))
    a3 = List.append(a2, Canvas.line(sx1, sy1, sx2, sy2, 2.0, Color.rgb(224, 169, 109)))
    a4 = List.append(a3, Canvas.circle(sx2, sy2, 2.2, Color.rgb(255, 243, 209), True))
    a5 = append_sparks(a4, m.sparks, 0)
    append_words(a5, m.words, 0)
}

append_sidebar : List(Canvas.Draw), Palette, Model -> List(Canvas.Draw)
append_sidebar = |acc, pal, m| {
    sx = 234.0
    sw = 144.0
    cx = sx + sw / 2.0

    fever_pct = round_u32(m.fever * 100.0)
    fever_col =
        if m.fever >= 0.85 {
            col_btn_a
        } else if m.fever >= 0.5 {
            pal.gold
        } else {
            pal.accent
        }

    quote =
        if m.fever >= 0.92 {
            "PURE COWBELL NIRVANA!"
        } else if m.fever >= 0.65 {
            "EXPLORE THE SPACE!"
        } else if m.fever >= 0.35 {
            "KEEP IT COMING BABY!"
        } else if m.hits > 0 {
            "NEEDS MORE COWBELL!"
        } else {
            "I GOT A FEVER..."
        }

    pocket_pct = if m.hits == 0 { 0 } else { (m.on_beat_hits * 100) // m.hits }

    # Now Spinning Record Sleeve Card
    a1 = List.append(acc, Canvas.rect(sx, 24.0, sw, 58.0, pal.panel_alt))
    a2 = List.append(a1, Canvas.rect(sx, 24.0, sw, 1.0, pal.gold))
    a3 = List.append(a2, Canvas.rect(sx, 81.0, sw, 1.0, pal.panel_border))
    a4 = List.append(a3, Canvas.text("NOW SPINNING", cx, 30.0, pal.accent_bright, Center, 1))
    a5 = List.append(a4, Canvas.text("(DON'T FEAR)", cx, 43.0, pal.gold, Center, 1))
    a6 = List.append(a5, Canvas.text("THE REAPER", cx, 55.0, pal.text_primary, Center, 1))
    a7 = List.append(a6, Canvas.text("BLUE OYSTER CULT 8-BIT", cx, 69.0, pal.text_muted, Center, 1))

    # Fever Prescription / Cowbell Stats Card
    a8 = List.append(a7, Canvas.rect(sx, 88.0, sw, 128.0, pal.panel_alt))
    a9 = List.append(a8, Canvas.rect(sx, 88.0, sw, 1.0, pal.panel_border))
    a10 = List.append(a9, Canvas.rect(sx, 215.0, sw, 1.0, pal.panel_border))
    a11 = List.append(a10, Canvas.text("FEVER METER", cx, 95.0, pal.text_primary, Center, 1))
    a12 = List.append(a11, Canvas.rect(sx + 10.0, 107.0, sw - 20.0, 14.0, pal.panel_bg))
    a13 = List.append(a12, Canvas.rect(sx + 10.0, 107.0, sw - 20.0, 1.0, pal.panel_border))
    a14 = List.append(a13, Canvas.rect(sx + 11.0, 108.0, (sw - 22.0) * m.fever, 12.0, fever_col))
    a15 = List.append(a14, Canvas.text("${U32.to_str(fever_pct)}%", cx, 110.0, col_white, Center, 1))
    a16 = List.append(a15, Canvas.text(quote, cx, 128.0, pal.gold, Center, 1))
    a17 = List.append(a16, Canvas.rect(sx + 10.0, 141.0, sw - 20.0, 1.0, pal.panel_border))
    a18 = List.append(a17, Canvas.text("COWBELL HITS", cx, 148.0, pal.text_muted, Center, 1))
    a19 = List.append(a18, Canvas.text(U32.to_str(m.hits), cx, 159.0, pal.gold, Center, 2))
    a20 = List.append(a19, Canvas.text("GROOVE: ${U32.to_str(pocket_pct)}% ON-BEAT", cx, 177.0, pal.accent_bright, Center, 1))

    banner_txt = if m.last_hit_timer > 0.0 { m.last_hit_label } else { "TAP ANY BUTTON!" }
    banner_col = if m.last_hit_timer > 0.0 { m.last_hit_color } else { pal.gold }
    a21 = List.append(a20, Canvas.text(banner_txt, cx, 189.0, banner_col, Center, 1))

    a22 = append_button_cap(a21, sx + 30.0, 202.0, "X", col_btn_x)
    a23 = append_button_cap(a22, sx + 48.0, 202.0, "Y", col_btn_y)
    a24 = append_button_cap(a23, sx + 66.0, 202.0, "A", col_btn_a)
    a25 = append_button_cap(a24, sx + 84.0, 202.0, "B", col_btn_b)
    List.append(a25, Canvas.text("JAM!", sx + 101.0, 203.0, pal.text_muted, Left, 1))
}

append_footer : List(Canvas.Draw), Palette -> List(Canvas.Draw)
append_footer = |acc, pal| {
    a1 = List.append(acc, Canvas.rect(0.0, 223.0, 384.0, 17.0, pal.footer_bg))
    a2 = List.append(a1, Canvas.rect(0.0, 223.0, 384.0, 1.0, pal.panel_border))
    a3 = List.append(a2, Canvas.text("ANY BUTTON =", 12.0, 229.0, pal.text_muted, Left, 1))
    a4 = append_button_cap(a3, 90.0, 227.0, "X", col_btn_x)
    a5 = append_button_cap(a4, 103.0, 227.0, "Y", col_btn_y)
    a6 = append_button_cap(a5, 116.0, 227.0, "A", col_btn_a)
    a7 = append_button_cap(a6, 129.0, 227.0, "B", col_btn_b)
    List.append(a7, Canvas.text("+ D-PAD / L / R = MORE COWBELL!", 145.0, 229.0, pal.gold, Left, 1))
}

render : Model -> List(Canvas.Draw)
render = |m| {
    pal = palette_for(m.theme)
    beat_dur = 60.0 / 142.0
    beat_pos = m.time / beat_dur
    beat_floor = floor_u32(beat_pos)
    beat_idx = beat_floor % 4
    beat_frac = beat_pos - beat_floor.to_f32()
    beat_pulse = max_f32(0.0, 1.0 - beat_frac * 3.5)

    d0 = [Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.bg)]
    d1 = append_header(d0, pal, beat_idx, m)
    d2 = append_turntable(d1, pal, beat_pulse, m)
    d3 = append_cowbell_stage(d2, m)
    d4 = append_sidebar(d3, pal, m)
    append_footer(d4, pal)
}
