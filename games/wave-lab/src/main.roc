app [game] { gb: platform "../../../platforms/gaymboiii-roc/main.roc" }

import gb.Audio
import gb.Canvas
import gb.Color
import gb.Input
import gb.Save
import gb.Sprite

# GAYMBOIII Wave Lab (Roc wasm-canvas-v1)
# Constructive & Destructive Audio Waveform Interference Lab
# - Live dual-oscillator audio driven in real time via Audio.synth_lab.
# - 3 stacked real-time oscilloscope charts: WAVE 1, WAVE 2, and WAVE 3 (ADD / SUB).
# - 5 interactive presets + fine/coarse tuning + mute, sync, and ADD/SUB toggle.

pi : F32
pi = 3.14159265

min_freq : I32
min_freq = 80

max_freq : I32
max_freq = 880

num_rows : I32
num_rows = 6

Waveform : [Sine, Triangle, Square, Saw]

AggOp : [Add, Sub]

Palette : {
    bg : U32,
    header_bg : U32,
    header_line : U32,
    panel_bg : U32,
    panel_border : U32,
    row_bg : U32,
    row_sel_bg : U32,
    row_sel_border : U32,
    accent : U32,
    text_muted : U32,
    grid_line : U32,
    zero_line : U32,
}

Preset : {
    name : Str,
    wave1 : Waveform,
    freq1 : I32,
    wave2 : Waveform,
    freq2 : I32,
    phase2 : I32,
    op : AggOp,
}

Model : {
    theme : Color.Theme,
    wave1 : Waveform,
    freq1 : I32,
    wave2 : Waveform,
    freq2 : I32,
    phase2 : I32,
    op : AggOp,
    sound_on : Bool,
    selected_row : I32,
    preset_idx : I32,
    custom_edited : Bool,
    sim_time : F32,
    hold_dir : I32,
    hold_timer : F32,
    hold_count : I32,
    audio_dirty : Bool,
    prev_pad : Input.Pad,
}

ScopeSample : {
    idx : I32,
    y1 : F32,
    y2 : F32,
    y3 : F32,
}

empty_pad : Input.Pad
empty_pad = Input.decode_pad(0, 0, 0, 0, 0)

# Colors
col_white : U32
col_white = Color.rgb(255, 255, 255)

col_cyan : U32
col_cyan = Color.rgb(62, 232, 255)

col_gold : U32
col_gold = Color.rgb(255, 210, 76)

col_green : U32
col_green = Color.rgb(66, 245, 155)

col_red : U32
col_red = Color.rgb(255, 107, 123)

col_meta : U32
col_meta = Color.rgb(215, 220, 230)

col_val_dim : U32
col_val_dim = Color.rgb(216, 222, 234)

col_btn_label : U32
col_btn_label = Color.rgb(221, 226, 238)

col_btn_bg : U32
col_btn_bg = Color.rgb(18, 19, 24)

col_btn_border : U32
col_btn_border = Color.rgb(94, 98, 112)

# Startup audio: preset 0 (CONSTRUCTIVE: 220Hz Sine + 220Hz Sine, ADD, live ON)
initial_audio : Audio.Bank
initial_audio = Audio.synth_lab({
    enabled: True,
    wave1: "sine",
    freq1: 220.0,
    wave2: "sine",
    freq2: 220.0,
    phase2: 0.0,
    op: "add",
    gain: 0.34,
})

game = {
    sprites: Sprite.empty,
    audio: initial_audio,
    init: init,
    update: update,
    render: render,
    live_audio: live_audio,
    save: |_| Save.none,
}

# Presets

get_preset : I32 -> Preset
get_preset = |idx| {
    i = wrap_mod(idx, 5)
    if i == 0 {
        { name: "CONSTRUCTIVE", wave1: Sine, freq1: 220, wave2: Sine, freq2: 220, phase2: 0, op: Add }
    } else if i == 1 {
        { name: "DESTRUCTIVE", wave1: Sine, freq1: 220, wave2: Sine, freq2: 220, phase2: 180, op: Add }
    } else if i == 2 {
        { name: "BEATS 3HZ", wave1: Sine, freq1: 220, wave2: Sine, freq2: 223, phase2: 0, op: Add }
    } else if i == 3 {
        { name: "SUBTRACTOR", wave1: Square, freq1: 220, wave2: Sine, freq2: 220, phase2: 0, op: Sub }
    } else {
        { name: "OCTAVE SAW", wave1: Saw, freq1: 220, wave2: Triangle, freq2: 440, phase2: 0, op: Add }
    }
}

# Math / Int Helpers

wrap_mod : I32, I32 -> I32
wrap_mod = |a, m| {
    r = a % m
    if r < 0 { r + m } else { r }
}

clamp_i32 : I32, I32, I32 -> I32
clamp_i32 = |lo, hi, v|
    if v < lo { lo } else if v > hi { hi } else { v }

clamp_f32 : F32, F32, F32 -> F32
clamp_f32 = |lo, hi, v|
    if v < lo { lo } else if v > hi { hi } else { v }

abs_i32 : I32 -> I32
abs_i32 = |n| if n < 0 { -n } else { n }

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

fract_pos : F32 -> F32
fract_pos = |x|
    if x >= 0.0 {
        x - floor_u32(x).to_f32()
    } else {
        rem = x + floor_u32(-x).to_f32()
        if rem < 0.0 { rem + 1.0 } else { rem }
    }

# Waveform & AggOp Helpers

step_waveform : I32, Waveform -> Waveform
step_waveform = |dir, w| {
    idx =
        match w {
            Sine => 0
            Triangle => 1
            Square => 2
            Saw => 3
        }
    next = wrap_mod(idx + dir, 4)
    if next == 0 {
        Sine
    } else if next == 1 {
        Triangle
    } else if next == 2 {
        Square
    } else {
        Saw
    }
}

waveform_label : Waveform -> Str
waveform_label = |w|
    match w {
        Sine => "SINE"
        Triangle => "TRI"
        Square => "SQUARE"
        Saw => "SAW"
    }

waveform_wire : Waveform -> Str
waveform_wire = |w|
    match w {
        Sine => "sine"
        Triangle => "triangle"
        Square => "square"
        Saw => "saw"
    }

toggle_op : AggOp -> AggOp
toggle_op = |op|
    match op {
        Add => Sub
        Sub => Add
    }

op_wire : AggOp -> Str
op_wire = |op|
    match op {
        Add => "add"
        Sub => "sub"
    }

eval_wave : Waveform, F32 -> F32
eval_wave = |w, raw_phase| {
    p = fract_pos(raw_phase)
    match w {
        Sine => (p * 2.0 * pi).sin()
        Triangle =>
            if p < 0.25 {
                4.0 * p
            } else if p < 0.75 {
                2.0 - 4.0 * p
            } else {
                4.0 * p - 4.0
            }
        Saw =>
            if p < 0.5 {
                2.0 * p
            } else {
                2.0 * p - 2.0
            }
        Square =>
            if p < 0.5 { 1.0 } else { -1.0 }
    }
}

combine_samples : AggOp, F32, F32 -> F32
combine_samples = |op, s1, s2|
    match op {
        Add => 0.5 * (s1 + s2)
        Sub => 0.5 * (s1 - s2)
    }

# Theme Palettes

palette_for : Color.Theme -> Palette
palette_for = |theme|
    match theme {
        Ruby => {
            bg: Color.rgb(26, 7, 11),
            header_bg: Color.rgb(39, 10, 16),
            header_line: Color.rgb(93, 27, 41),
            panel_bg: Color.rgb(18, 5, 8),
            panel_border: Color.rgb(76, 24, 36),
            row_bg: Color.rgb(35, 11, 17),
            row_sel_bg: Color.rgb(62, 20, 32),
            row_sel_border: Color.rgb(255, 110, 138),
            accent: Color.rgb(255, 110, 138),
            text_muted: Color.rgb(176, 130, 141),
            grid_line: Color.rgb(38, 14, 21),
            zero_line: Color.rgb(77, 32, 44),
        }
        Teal => {
            bg: Color.rgb(4, 22, 17),
            header_bg: Color.rgb(7, 34, 26),
            header_line: Color.rgb(19, 82, 63),
            panel_bg: Color.rgb(3, 16, 12),
            panel_border: Color.rgb(18, 73, 56),
            row_bg: Color.rgb(8, 36, 28),
            row_sel_bg: Color.rgb(16, 64, 50),
            row_sel_border: Color.rgb(68, 230, 180),
            accent: Color.rgb(68, 230, 180),
            text_muted: Color.rgb(119, 181, 162),
            grid_line: Color.rgb(11, 44, 34),
            zero_line: Color.rgb(26, 82, 65),
        }
        Forest => {
            bg: Color.rgb(4, 35, 18),
            header_bg: Color.rgb(7, 48, 25),
            header_line: Color.rgb(26, 102, 58),
            panel_bg: Color.rgb(3, 26, 13),
            panel_border: Color.rgb(22, 90, 50),
            row_bg: Color.rgb(8, 46, 24),
            row_sel_bg: Color.rgb(16, 76, 40),
            row_sel_border: Color.rgb(76, 224, 132),
            accent: Color.rgb(94, 228, 138),
            text_muted: Color.rgb(104, 172, 128),
            grid_line: Color.rgb(10, 54, 28),
            zero_line: Color.rgb(26, 98, 56),
        }
        Stealth => {
            bg: Color.rgb(11, 12, 15),
            header_bg: Color.rgb(20, 22, 28),
            header_line: Color.rgb(49, 54, 68),
            panel_bg: Color.rgb(8, 9, 12),
            panel_border: Color.rgb(43, 47, 59),
            row_bg: Color.rgb(21, 23, 30),
            row_sel_bg: Color.rgb(37, 41, 54),
            row_sel_border: Color.rgb(160, 168, 190),
            accent: Color.rgb(199, 208, 228),
            text_muted: Color.rgb(138, 146, 166),
            grid_line: Color.rgb(24, 27, 35),
            zero_line: Color.rgb(51, 57, 74),
        }
        Purple => {
            bg: Color.rgb(14, 9, 26),
            header_bg: Color.rgb(24, 16, 44),
            header_line: Color.rgb(70, 48, 117),
            panel_bg: Color.rgb(9, 6, 18),
            panel_border: Color.rgb(58, 39, 99),
            row_bg: Color.rgb(23, 16, 43),
            row_sel_bg: Color.rgb(45, 30, 82),
            row_sel_border: Color.rgb(176, 136, 255),
            accent: Color.rgb(176, 136, 255),
            text_muted: Color.rgb(156, 141, 187),
            grid_line: Color.rgb(27, 18, 51),
            zero_line: Color.rgb(62, 45, 104),
        }
    }

# Init & Live Audio

init : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> Model
init = |flags| {
    first = get_preset(0)
    {
        theme: flags.theme,
        wave1: first.wave1,
        freq1: first.freq1,
        wave2: first.wave2,
        freq2: first.freq2,
        phase2: first.phase2,
        op: first.op,
        sound_on: True,
        selected_row: 0,
        preset_idx: 0,
        custom_edited: False,
        sim_time: 0.0,
        hold_dir: 0,
        hold_timer: 0.0,
        hold_count: 0,
        audio_dirty: False,
        prev_pad: empty_pad,
    }
}

live_audio : Model -> Audio.Bank
live_audio = |m|
    if m.audio_dirty {
        Audio.synth_lab({
            enabled: m.sound_on,
            wave1: waveform_wire(m.wave1),
            freq1: m.freq1.to_f32(),
            wave2: waveform_wire(m.wave2),
            freq2: m.freq2.to_f32(),
            phase2: m.phase2.to_f32(),
            op: op_wire(m.op),
            gain: 0.34,
        })
    } else {
        Audio.none
    }

# Update

is_repeatable_row : I32 -> Bool
is_repeatable_row = |row| row == 1 or row == 3 or row == 4

apply_row_delta : I32, I32, Bool, Model -> { model : Model, changed : Bool }
apply_row_delta = |row, dir, coarse, m|
    if row == 0 {
        { model: { ..m, wave1: step_waveform(dir, m.wave1) }, changed: True }
    } else if row == 1 {
        step = if coarse { 10 } else { 2 }
        nf = clamp_i32(min_freq, max_freq, m.freq1 + dir * step)
        { model: { ..m, freq1: nf }, changed: nf != m.freq1 }
    } else if row == 2 {
        { model: { ..m, wave2: step_waveform(dir, m.wave2) }, changed: True }
    } else if row == 3 {
        step = if coarse { 10 } else { 2 }
        nf = clamp_i32(min_freq, max_freq, m.freq2 + dir * step)
        { model: { ..m, freq2: nf }, changed: nf != m.freq2 }
    } else if row == 4 {
        step = if coarse { 45 } else { 15 }
        np = wrap_mod(m.phase2 + dir * step, 360)
        { model: { ..m, phase2: np }, changed: np != m.phase2 }
    } else {
        { model: { ..m, op: toggle_op(m.op) }, changed: True }
    }

StepPart : { model : Model, sfx : List(Str), changed : Bool }

handle_navigation : Input.Pad, Input.Pad, Model -> StepPart
handle_navigation = |pad, prev, m|
    if pad.up and !prev.up {
        {
            model: {
                ..m,
                selected_row: wrap_mod(m.selected_row - 1, num_rows),
                hold_dir: 0,
                hold_timer: 0.0,
                hold_count: 0,
            },
            sfx: ["ui_move"],
            changed: False,
        }
    } else if pad.down and !prev.down {
        {
            model: {
                ..m,
                selected_row: wrap_mod(m.selected_row + 1, num_rows),
                hold_dir: 0,
                hold_timer: 0.0,
                hold_count: 0,
            },
            sfx: ["ui_move"],
            changed: False,
        }
    } else {
        { model: m, sfx: [], changed: False }
    }

handle_adjustments : F32, Input.Pad, Input.Pad, Model -> StepPart
handle_adjustments = |dt, pad, prev, m| {
    shoulder_dir =
        if pad.r and !prev.r {
            1
        } else if pad.l and !prev.l {
            -1
        } else {
            0
        }

    if shoulder_dir != 0 {
        res = apply_row_delta(m.selected_row, shoulder_dir, True, m)
        if res.changed {
            { model: { ..res.model, custom_edited: True }, sfx: ["ui_tick"], changed: True }
        } else {
            { model: m, sfx: [], changed: False }
        }
    } else {
        dir =
            if pad.right and !pad.left {
                1
            } else if pad.left and !pad.right {
                -1
            } else {
                0
            }

        tap_left = pad.left and !prev.left
        tap_right = pad.right and !prev.right

        if tap_left or tap_right {
            tap_dir = if tap_right { 1 } else { -1 }
            res = apply_row_delta(m.selected_row, tap_dir, False, m)
            next_m = {
                ..res.model,
                hold_dir: tap_dir,
                hold_timer: 0.28,
                hold_count: 0,
                custom_edited: if res.changed { True } else { res.model.custom_edited },
            }
            if res.changed {
                { model: next_m, sfx: ["ui_tick"], changed: True }
            } else {
                { model: next_m, sfx: [], changed: False }
            }
        } else if dir != 0 and dir == m.hold_dir and is_repeatable_row(m.selected_row) {
            rem = m.hold_timer - dt
            if rem <= 0.0 {
                next_count = m.hold_count + 1
                coarse = next_count >= 8
                res = apply_row_delta(m.selected_row, dir, coarse, m)
                interval = if coarse { 0.055 } else { 0.085 }
                next_m = {
                    ..res.model,
                    hold_timer: interval,
                    hold_count: next_count,
                    custom_edited: if res.changed { True } else { res.model.custom_edited },
                }
                { model: next_m, sfx: [], changed: res.changed }
            } else {
                { model: { ..m, hold_timer: rem }, sfx: [], changed: False }
            }
        } else if dir == 0 {
            {
                model: { ..m, hold_dir: 0, hold_timer: 0.0, hold_count: 0 },
                sfx: [],
                changed: False,
            }
        } else {
            { model: m, sfx: [], changed: False }
        }
    }
}

handle_action_buttons : Input.Pad, Input.Pad, Model -> StepPart
handle_action_buttons = |pad, prev, m|
    if pad.a and !prev.a {
        next_on = !m.sound_on
        cue = if next_on { "ui_open" } else { "ui_back" }
        { model: { ..m, sound_on: next_on }, sfx: [cue], changed: True }
    } else if pad.x and !prev.x {
        next_idx = wrap_mod(m.preset_idx + 1, 5)
        p = get_preset(next_idx)
        {
            model: {
                ..m,
                preset_idx: next_idx,
                wave1: p.wave1,
                freq1: p.freq1,
                wave2: p.wave2,
                freq2: p.freq2,
                phase2: p.phase2,
                op: p.op,
                sound_on: True,
                custom_edited: False,
            },
            sfx: ["select"],
            changed: True,
        }
    } else if pad.b and !prev.b {
        {
            model: {
                ..m,
                freq2: m.freq1,
                phase2: 0,
                custom_edited: True,
            },
            sfx: ["ui_open"],
            changed: True,
        }
    } else if pad.y and !prev.y {
        {
            model: {
                ..m,
                op: toggle_op(m.op),
                custom_edited: True,
            },
            sfx: ["ui_tick"],
            changed: True,
        }
    } else {
        { model: m, sfx: [], changed: False }
    }

update : Model, Input.Pad, F32 -> { model : Model, sfx : List(Str), music : Str }
update = |m0, pad, raw_dt_ms| {
    dt = clamp_f32(0.001, 0.05, raw_dt_ms / 1000.0)
    prev = m0.prev_pad

    s1 = handle_navigation(pad, prev, m0)
    s2 = handle_adjustments(dt, pad, prev, s1.model)
    s3 = handle_action_buttons(pad, prev, s2.model)

    audio_changed = s1.changed or s2.changed or s3.changed
    all_sfx = List.concat(List.concat(s1.sfx, s2.sfx), s3.sfx)

    next_m = {
        ..s3.model,
        sim_time: s3.model.sim_time + dt,
        audio_dirty: audio_changed,
        prev_pad: pad,
    }

    { model: next_m, sfx: all_sfx, music: "none" }
}

# Scope Computation

build_scope_samples : Model, I32, F32, F32, F32, F32, F32, List(ScopeSample) -> List(ScopeSample)
build_scope_samples = |m, i, f1, f2, phase_off, drift_cycles, window_sec, acc|
    if i >= 77 {
        acc
    } else {
        u = i.to_f32() / 76.0
        t_sec = u * window_sec
        p1 = f1 * t_sec
        p2 = f2 * t_sec + phase_off + drift_cycles
        v1 = eval_wave(m.wave1, p1)
        v2 = eval_wave(m.wave2, p2)
        v3 = combine_samples(m.op, v1, v2)
        pt : ScopeSample
        pt = { idx: i, y1: v1, y2: v2, y3: v3 }
        build_scope_samples(m, i + 1, f1, f2, phase_off, drift_cycles, window_sec, List.append(acc, pt))
    }

compute_scope_samples : Model -> List(ScopeSample)
compute_scope_samples = |m| {
    window_sec = 2.5 / 220.0
    f1 = m.freq1.to_f32()
    f2 = m.freq2.to_f32()
    df = f2 - f1
    phase_off = m.phase2.to_f32() / 360.0
    drift_cycles =
        if df == 0.0 {
            0.0
        } else if df.abs() <= 12.0 {
            df * m.sim_time
        } else if df > 0.0 {
            0.45 * m.sim_time
        } else {
            -0.45 * m.sim_time
        }
    build_scope_samples(m, 0, f1, f2, phase_off, drift_cycles, window_sec, [])
}

find_peak3 : List(ScopeSample), U64, F32 -> F32
find_peak3 = |samples, idx, acc|
    match List.get(samples, idx) {
        Ok(pt) => {
            a = pt.y3.abs()
            next = if a > acc { a } else { acc }
            find_peak3(samples, idx + 1, next)
        }
        Err(_) => acc
    }

# Rendering Helpers

append_box_outline : List(Canvas.Draw), F32, F32, F32, F32, U32 -> List(Canvas.Draw)
append_box_outline = |acc, x, y, w, h, col| {
    a1 = List.append(acc, Canvas.rect(x, y, w, 1.0, col))
    a2 = List.append(a1, Canvas.rect(x, y + h - 1.0, w, 1.0, col))
    a3 = List.append(a2, Canvas.rect(x, y, 1.0, h, col))
    List.append(a3, Canvas.rect(x + w - 1.0, y, 1.0, h, col))
}

Badge : { text : Str, bg : U32, fg : U32 }

interference_badge : Model, F32 -> Badge
interference_badge = |m, peak3| {
    df = abs_i32(m.freq1 - m.freq2)
    same_wave = waveform_wire(m.wave1) == waveform_wire(m.wave2)
    if peak3 < 0.03 {
        { text: "DESTRUCTIVE!", bg: Color.rgb(60, 18, 27), fg: col_red }
    } else if df == 0 and same_wave and peak3 >= 0.92 {
        { text: "CONSTRUCTIVE", bg: Color.rgb(13, 53, 34), fg: col_green }
    } else if df > 0 and df <= 20 {
        { text: "BEATS ${I32.to_str(df)} HZ", bg: Color.rgb(56, 40, 11), fg: col_gold }
    } else if m.freq2 == m.freq1 * 2 or m.freq1 == m.freq2 * 2 {
        { text: "OCTAVE MIX", bg: Color.rgb(14, 45, 61), fg: col_cyan }
    } else if m.op == Sub {
        { text: "SUBTRACT MIX", bg: Color.rgb(44, 24, 61), fg: Color.rgb(214, 156, 255) }
    } else {
        { text: "HARMONIC MIX", bg: Color.rgb(20, 43, 61), fg: Color.rgb(120, 216, 255) }
    }
}

pick_channel : ScopeSample, U32 -> F32
pick_channel = |s, ch|
    if ch == 1 {
        s.y1
    } else if ch == 2 {
        s.y2
    } else {
        s.y3
    }

append_polyline : List(Canvas.Draw), List(ScopeSample), U64, U32, F32, F32, F32, F32, U32 -> List(Canvas.Draw)
append_polyline = |acc, samples, idx, ch, plot_x, mid_y, step_x, amp, col|
    match List.get(samples, idx) {
        Ok(p1) =>
            match List.get(samples, idx + 1) {
                Ok(p2) => {
                    x1 = plot_x + round_i32(p1.idx.to_f32() * step_x).to_f32()
                    y1 = mid_y - round_i32(pick_channel(p1, ch) * amp).to_f32()
                    x2 = plot_x + round_i32(p2.idx.to_f32() * step_x).to_f32()
                    y2 = mid_y - round_i32(pick_channel(p2, ch) * amp).to_f32()
                    next = List.append(acc, Canvas.line(x1, y1, x2, y2, 2.0, col))
                    append_polyline(next, samples, idx + 1, ch, plot_x, mid_y, step_x, amp, col)
                }
                Err(_) => acc
            }
        Err(_) => acc
    }

append_scope_chart : List(Canvas.Draw), Palette, I32, I32, I32, I32, Str, U32, Str, U32, U32, Bool, List(ScopeSample) -> List(Canvas.Draw)
append_scope_chart = |acc, pal, x, y, w, h, title, title_col, meta, trace_col, ch, cancelled, samples| {
    plot_x = x + 5
    plot_w = w - 10
    plot_top = y + 13
    plot_h = h - 16
    mid_y = plot_top + (plot_h // 2)
    amp = ((plot_h // 2) - 3).to_f32()
    step_x = plot_w.to_f32() / 76.0

    xf = x.to_f32()
    yf = y.to_f32()
    wf = w.to_f32()
    hf = h.to_f32()
    pxf = plot_x.to_f32()
    pwf = plot_w.to_f32()
    ptf = plot_top.to_f32()
    phf = plot_h.to_f32()
    myf = mid_y.to_f32()
    half_amp = round_i32(amp * 0.5).to_f32()

    a1 = List.append(acc, Canvas.rect(xf, yf, wf, hf, pal.panel_bg))
    a2 = List.append(a1, Canvas.rect(xf + 1.0, yf + 1.0, wf - 2.0, 11.0, pal.header_bg))
    a3 = List.append(a2, Canvas.text(title, xf + 6.0, yf + 3.0, title_col, Left, 1))
    a4 = List.append(a3, Canvas.text(meta, xf + wf - 6.0, yf + 3.0, col_meta, Right, 1))
    a5 = append_box_outline(a4, xf, yf, wf, hf, pal.panel_border)

    # Grid + zero axis
    a6 = List.append(a5, Canvas.rect((plot_x + plot_w // 4).to_f32(), ptf, 1.0, phf, pal.grid_line))
    a7 = List.append(a6, Canvas.rect((plot_x + plot_w // 2).to_f32(), ptf, 1.0, phf, pal.grid_line))
    a8 = List.append(a7, Canvas.rect((plot_x + (plot_w * 3) // 4).to_f32(), ptf, 1.0, phf, pal.grid_line))
    a9 = List.append(a8, Canvas.rect(pxf, myf - half_amp, pwf, 1.0, pal.grid_line))
    a10 = List.append(a9, Canvas.rect(pxf, myf + half_amp, pwf, 1.0, pal.grid_line))
    a11 = List.append(a10, Canvas.rect(pxf, myf, pwf, 1.0, pal.zero_line))

    a12 = append_polyline(a11, samples, 0, ch, pxf, myf, step_x, amp, trace_col)

    if cancelled {
        c1 = List.append(a12, Canvas.rect(pxf + 48.0, myf - 8.0, 132.0, 15.0, Color.rgb(42, 11, 18)))
        c2 = List.append(c1, Canvas.text("CANCELLED (0%)", pxf + 114.0, myf - 4.0, Color.rgb(255, 158, 169), Center, 1))
        append_box_outline(c2, pxf + 48.0, myf - 8.0, 132.0, 15.0, col_red)
    } else {
        a12
    }
}

append_rack_row : List(Canvas.Draw), Palette, I32, I32, Str, Str, U32 -> List(Canvas.Draw)
append_rack_row = |acc, pal, idx, selected_row, label, val, dot_col| {
    rx = 250.0
    rw = 128.0
    ry = (24 + idx * 28).to_f32()
    rh = 25.0
    sel = idx == selected_row
    bg = if sel { pal.row_sel_bg } else { pal.row_bg }
    border = if sel { pal.row_sel_border } else { pal.panel_border }
    val_str = if sel { "< ${val} >" } else { val }
    val_col = if sel { col_white } else { col_val_dim }

    a1 = List.append(acc, Canvas.rect(rx, ry, rw, rh, bg))
    a2 = List.append(a1, Canvas.rect(rx + 1.0, ry + 1.0, 3.0, rh - 2.0, dot_col))
    a3 = List.append(a2, Canvas.text(label, rx + 8.0, ry + 3.0, pal.text_muted, Left, 1))
    a4 = List.append(a3, Canvas.text(val_str, rx + 66.0, ry + 14.0, val_col, Center, 1))
    append_box_outline(a4, rx, ry, rw, rh, border)
}

append_control_rack : List(Canvas.Draw), Palette, Model -> List(Canvas.Draw)
append_control_rack = |acc, pal, m| {
    op_label =
        match m.op {
            Add => "ADD (+)"
            Sub => "SUB (-)"
        }

    a1 = append_rack_row(acc, pal, 0, m.selected_row, "W1 WAVE", waveform_label(m.wave1), col_cyan)
    a2 = append_rack_row(a1, pal, 1, m.selected_row, "W1 FREQ", "${I32.to_str(m.freq1)} HZ", col_cyan)
    a3 = append_rack_row(a2, pal, 2, m.selected_row, "W2 WAVE", waveform_label(m.wave2), col_gold)
    a4 = append_rack_row(a3, pal, 3, m.selected_row, "W2 FREQ", "${I32.to_str(m.freq2)} HZ", col_gold)
    a5 = append_rack_row(a4, pal, 4, m.selected_row, "W2 PHASE", "${I32.to_str(m.phase2)} DEG", col_gold)
    a6 = append_rack_row(a5, pal, 5, m.selected_row, "WAVE 3 OP", op_label, col_green)

    preset_title =
        if m.custom_edited {
            "CUSTOM MIX"
        } else {
            get_preset(m.preset_idx).name
        }

    rx = 250.0
    rw = 128.0
    a7 = List.append(a6, Canvas.rect(rx, 193.0, rw, 21.0, pal.panel_bg))
    a8 = List.append(a7, Canvas.text("DEMO", rx + 6.0, 196.0, pal.text_muted, Left, 1))
    a9 = List.append(a8, Canvas.text(preset_title, rx + rw - 6.0, 196.0, pal.accent, Right, 1))
    a10 = List.append(a9, Canvas.text("L/R FAST TUNE", rx + 64.0, 205.0, pal.text_muted, Center, 1))
    append_box_outline(a10, rx, 193.0, rw, 21.0, pal.panel_border)
}

append_btn_prompt : List(Canvas.Draw), F32, F32, Str, U32, Str -> List(Canvas.Draw)
append_btn_prompt = |acc, x, y, letter, letter_col, label| {
    a1 = List.append(acc, Canvas.rect(x + 1.0, y + 1.0, 9.0, 9.0, col_btn_border))
    a2 = List.append(a1, Canvas.rect(x, y + 2.0, 11.0, 7.0, col_btn_border))
    a3 = List.append(a2, Canvas.rect(x + 1.0, y + 2.0, 9.0, 7.0, col_btn_bg))
    a4 = List.append(a3, Canvas.text(letter, x + 3.0, y + 2.0, letter_col, Left, 1))
    List.append(a4, Canvas.text(label, x + 14.0, y + 2.0, col_btn_label, Left, 1))
}

append_footer : List(Canvas.Draw), Palette -> List(Canvas.Draw)
append_footer = |acc, pal| {
    a1 = List.append(acc, Canvas.rect(0.0, 217.0, 384.0, 23.0, pal.header_bg))
    a2 = List.append(a1, Canvas.rect(0.0, 217.0, 384.0, 1.0, pal.header_line))
    a3 = append_btn_prompt(a2, 10.0, 223.0, "A", Color.btn_a, "MUTE")
    a4 = append_btn_prompt(a3, 68.0, 223.0, "X", Color.btn_x, "DEMO")
    a5 = append_btn_prompt(a4, 126.0, 223.0, "B", Color.btn_b, "SYNC")
    a6 = append_btn_prompt(a5, 184.0, 223.0, "Y", Color.btn_y, "ADD/SUB")
    List.append(a6, Canvas.text("D-PAD TUNE", 374.0, 225.0, pal.text_muted, Right, 1))
}

render : Model -> List(Canvas.Draw)
render = |m| {
    pal = palette_for(m.theme)
    samples = compute_scope_samples(m)
    peak3 = find_peak3(samples, 0, 0.0)
    clamped_peak = if peak3 > 1.0 { 1.0 } else { peak3 }
    peak_pct = round_u32(clamped_peak * 100.0)
    badge = interference_badge(m, peak3)

    audio_bg = if m.sound_on { Color.rgb(16, 58, 36) } else { Color.rgb(56, 21, 28) }
    audio_dot = if m.sound_on { col_green } else { Color.btn_a }
    audio_fg = if m.sound_on { Color.rgb(214, 255, 233) } else { Color.rgb(255, 184, 192) }
    audio_bdr = if m.sound_on { col_green } else { col_red }
    audio_txt = if m.sound_on { "LIVE AUDIO" } else { "MUTED" }

    # Header + Background
    d0 = [
        Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.bg),
        Canvas.rect(0.0, 0.0, 384.0, 21.0, pal.header_bg),
        Canvas.rect(0.0, 21.0, 384.0, 1.0, pal.header_line),
        Canvas.text("WAVE LAB", 8.0, 7.0, col_white, Left, 1),
        Canvas.rect(76.0, 4.0, 122.0, 14.0, badge.bg),
        Canvas.text(badge.text, 137.0, 7.0, badge.fg, Center, 1),
        Canvas.rect(296.0, 3.0, 82.0, 15.0, audio_bg),
        Canvas.circle(305.0, 10.0, 3.0, audio_dot, True),
        Canvas.text(audio_txt, 343.0, 7.0, audio_fg, Center, 1),
    ]
    d1 = append_box_outline(d0, 76.0, 4.0, 122.0, 14.0, badge.fg)
    d2 = append_box_outline(d1, 296.0, 3.0, 82.0, 15.0, audio_bdr)

    w1_meta = "${waveform_label(m.wave1)} ${I32.to_str(m.freq1)}HZ"
    w2_meta = "${waveform_label(m.wave2)} ${I32.to_str(m.freq2)}HZ ${I32.to_str(m.phase2)}D"
    w3_title =
        match m.op {
            Add => "W3 = W1 + W2"
            Sub => "W3 = W1 - W2"
        }
    w3_col = if peak3 < 0.03 { col_red } else { col_green }
    w3_meta = "AMP ${U32.to_str(peak_pct)}%"

    d3 = append_scope_chart(d2, pal, 6, 24, 238, 60, "WAVE 1", col_cyan, w1_meta, col_cyan, 1, False, samples)
    d4 = append_scope_chart(d3, pal, 6, 88, 238, 60, "WAVE 2", col_gold, w2_meta, col_gold, 2, False, samples)
    d5 = append_scope_chart(d4, pal, 6, 152, 238, 62, w3_title, w3_col, w3_meta, w3_col, 3, peak3 < 0.03, samples)
    d6 = append_control_rack(d5, pal, m)
    append_footer(d6, pal)
}
