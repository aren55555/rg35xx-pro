app [game] { gb: platform "../../../platforms/gaymboiii-roc/main.roc" }

import gb.Audio
import gb.Canvas
import gb.Color
import gb.Input
import gb.Save
import gb.Sprite

# GAYMBOIII Engine Lab (Roc wasm-canvas-v1)
# Interactive 7-Engine Sound Synthesizer & Animated Mechanical Cutaway Simulator
# - I4:           2.0L DOHC Inline-4 (180 deg even, high-cam VTEC crossover > 5400 RPM)
# - BOXER+TURBO:  2.5L WRX/STI Flat-4 Boxer with UEL headers, live turbo spool & BOV flutter
# - V6:           3.5L 60 deg DOHC V6 (120 deg even, trumpet harmonic howl)
# - V8:           5.0L 90 deg Cross-Plane Muscle V8 (dual-bank lope & torque rock)
# - V10+SC:       5.2L 90 deg V10 + Belt-Driven Twin-Screw Supercharger (zero-lag blower whine)
# - W12 TT:       6.0L Bugatti Veyron W12 Twin-Turbo (4-bank W-block, twin turbos, 1,001 HP)
# - F1 V6T:       2026 F1 Spec 1.6L 90 deg V6 Single-Turbo + 350kW MGU-K Hybrid (15,000 RPM, 8-speed)

pi : F32
pi = 3.14159265

EngineId : [I4, Boxer, V6, V8, V10SC, W12, F1]

EngineSpec : {
    id : EngineId,
    wire : Str,
    tab : Str,
    header : Str,
    firing_order : Str,
    idle_rpm : F32,
    redline_rpm : F32,
    max_rpm : F32,
    tach_max : F32,
    max_gears : I32,
    accel_rate : F32,
    decel_rate : F32,
    peak_hp : F32,
    peak_tq : F32,
    has_turbo : Bool,
    has_supercharger : Bool,
    has_ers : Bool,
    accent : U32,
    accent_dark : U32,
    accent_glow : U32,
}

Palette : {
    bg : U32,
    header_bg : U32,
    header_line : U32,
    panel_bg : U32,
    panel_border : U32,
    sub_bg : U32,
    accent : U32,
    text_muted : U32,
}

Model : {
    theme : Color.Theme,
    engine : EngineId,
    rpm : F32,
    throttle : F32,
    boost : F32,
    bov : F32,
    pop : F32,
    ers : F32,
    limiter : Bool,
    ignition_on : Bool,
    crank_timer : F32,
    blip_timer : F32,
    gear : I32, # 0 = Neutral, 1..6 (street) or 1..8 (F1)
    speed_mph : F32,
    vis_angle : F32, # visual crank angle in degrees [0, 720)
    turbo_angle : F32,
    torque_rock : F32,
    flame_flash : F32,
    slow_mo : Bool,
    dyno_on : Bool,
    dyno_t : F32,
    sound_on : Bool,
    audio_tick : U32,
    audio_dirty : Bool,
    last_audio_sig : I64,
    haptic_phase : F32,
    haptic_active : Bool,
    save_dirty : Bool,
    prev_pad : Input.Pad,
}

empty_pad : Input.Pad
empty_pad = Input.decode_pad(0, 0, 0, 0, 0)

# Shared Colors
col_white : U32
col_white = Color.rgb(248, 250, 255)

col_silver : U32
col_silver = Color.rgb(192, 202, 218)

col_steel : U32
col_steel = Color.rgb(122, 132, 150)

col_steel_dark : U32
col_steel_dark = Color.rgb(58, 64, 78)

col_block : U32
col_block = Color.rgb(34, 38, 48)

col_block_lit : U32
col_block_lit = Color.rgb(50, 56, 70)

col_bore : U32
col_bore = Color.rgb(18, 21, 28)

col_cyan : U32
col_cyan = Color.rgb(62, 232, 255)

col_gold : U32
col_gold = Color.rgb(255, 210, 76)

col_orange : U32
col_orange = Color.rgb(255, 138, 44)

col_red : U32
col_red = Color.rgb(255, 86, 102)

col_green : U32
col_green = Color.rgb(72, 238, 148)

col_spark : U32
col_spark = Color.rgb(255, 252, 204)

col_btn_bg : U32
col_btn_bg = Color.rgb(18, 19, 24)

col_btn_border : U32
col_btn_border = Color.rgb(94, 98, 112)

col_btn_label : U32
col_btn_label = Color.rgb(221, 226, 238)

# Startup audio: I4 idling cleanly
initial_audio : Audio.Bank
initial_audio = Audio.engine_synth({
    enabled: True,
    engine: "i4",
    rpm: 850.0,
    throttle: 0.0,
    boost: 0.0,
    bov: 0.0,
    pop: 0.0,
    limiter: False,
    cranking: False,
    gain: 0.48,
})

game = {
    sprites: Sprite.empty,
    audio: initial_audio,
    init: init,
    update: update,
    render: render,
    live_audio: live_audio,
    save: save_model,
}

# Engine Specifications

engine_spec : EngineId -> EngineSpec
engine_spec = |e|
    match e {
        I4 => {
            id: I4,
            wire: "i4",
            tab: "I4",
            header: "2.0L DOHC I4",
            firing_order: "1-3-4-2",
            idle_rpm: 850.0,
            redline_rpm: 8500.0,
            max_rpm: 8900.0,
            tach_max: 9000.0,
            max_gears: 6,
            accel_rate: 5900.0,
            decel_rate: 3700.0,
            peak_hp: 240.0,
            peak_tq: 162.0,
            has_turbo: False,
            has_supercharger: False,
            has_ers: False,
            accent: Color.rgb(62, 232, 255),
            accent_dark: Color.rgb(16, 62, 86),
            accent_glow: Color.rgb(156, 244, 255),
        }
        Boxer => {
            id: Boxer,
            wire: "boxer",
            tab: "BOXER+T",
            header: "2.5L WRX BOXER+T",
            firing_order: "1-3-2-4",
            idle_rpm: 800.0,
            redline_rpm: 7000.0,
            max_rpm: 7400.0,
            tach_max: 9000.0,
            max_gears: 6,
            accel_rate: 4800.0,
            decel_rate: 3100.0,
            peak_hp: 310.0,
            peak_tq: 290.0,
            has_turbo: True,
            has_supercharger: False,
            has_ers: False,
            accent: Color.rgb(255, 208, 66),
            accent_dark: Color.rgb(64, 48, 12),
            accent_glow: Color.rgb(255, 238, 152),
        }
        V6 => {
            id: V6,
            wire: "v6",
            tab: "V6",
            header: "3.5L 60D DOHC V6",
            firing_order: "1-2-3-4-5-6",
            idle_rpm: 750.0,
            redline_rpm: 7500.0,
            max_rpm: 7900.0,
            tach_max: 9000.0,
            max_gears: 6,
            accel_rate: 5100.0,
            decel_rate: 3300.0,
            peak_hp: 332.0,
            peak_tq: 270.0,
            has_turbo: False,
            has_supercharger: False,
            has_ers: False,
            accent: Color.rgb(255, 94, 134),
            accent_dark: Color.rgb(68, 18, 34),
            accent_glow: Color.rgb(255, 168, 192),
        }
        V8 => {
            id: V8,
            wire: "v8",
            tab: "V8",
            header: "5.0L 90D MUSCLE V8",
            firing_order: "1-8-4-3-6-5-7-2",
            idle_rpm: 650.0,
            redline_rpm: 6800.0,
            max_rpm: 7200.0,
            tach_max: 9000.0,
            max_gears: 6,
            accel_rate: 4500.0,
            decel_rate: 2800.0,
            peak_hp: 480.0,
            peak_tq: 420.0,
            has_turbo: False,
            has_supercharger: False,
            has_ers: False,
            accent: Color.rgb(255, 146, 52),
            accent_dark: Color.rgb(70, 34, 12),
            accent_glow: Color.rgb(255, 202, 132),
        }
        V10SC => {
            id: V10SC,
            wire: "v10sc",
            tab: "V10+SC",
            header: "5.2L V10 + S/C",
            firing_order: "1-6-5-10-2-7-3-8-4-9",
            idle_rpm: 850.0,
            redline_rpm: 8800.0,
            max_rpm: 9200.0,
            tach_max: 9000.0,
            max_gears: 7,
            accel_rate: 6800.0,
            decel_rate: 4200.0,
            peak_hp: 850.0,
            peak_tq: 640.0,
            has_turbo: False,
            has_supercharger: True,
            has_ers: False,
            accent: Color.rgb(214, 114, 255),
            accent_dark: Color.rgb(54, 20, 74),
            accent_glow: Color.rgb(240, 184, 255),
        }
        W12 => {
            id: W12,
            wire: "w12",
            tab: "W12 TT",
            header: "6.0L VEYRON W12 TT",
            firing_order: "72D W12 TWIN-T",
            idle_rpm: 700.0,
            redline_rpm: 6600.0,
            max_rpm: 7000.0,
            tach_max: 9000.0,
            max_gears: 7,
            accel_rate: 5600.0,
            decel_rate: 3400.0,
            peak_hp: 1001.0,
            peak_tq: 922.0,
            has_turbo: True,
            has_supercharger: False,
            has_ers: False,
            accent: Color.rgb(52, 148, 255),
            accent_dark: Color.rgb(14, 38, 84),
            accent_glow: Color.rgb(152, 206, 255),
        }
        F1 => {
            id: F1,
            wire: "f1",
            tab: "F1 V6T",
            header: "1.6L F1 V6T+MGU-K",
            firing_order: "1-4-2-5-3-6",
            idle_rpm: 2800.0,
            redline_rpm: 15000.0,
            max_rpm: 15400.0,
            tach_max: 15000.0,
            max_gears: 8,
            accel_rate: 11800.0,
            decel_rate: 7600.0,
            peak_hp: 1000.0,
            peak_tq: 480.0,
            has_turbo: True,
            has_supercharger: False,
            has_ers: True,
            accent: Color.rgb(0, 238, 186),
            accent_dark: Color.rgb(8, 62, 52),
            accent_glow: Color.rgb(142, 255, 228),
        }
    }

engine_index : EngineId -> I32
engine_index = |e|
    match e {
        I4 => 0
        Boxer => 1
        V6 => 2
        V8 => 3
        V10SC => 4
        W12 => 5
        F1 => 6
    }

engine_from_index : I32 -> EngineId
engine_from_index = |idx| {
    i = wrap_mod(idx, 7)
    if i == 0 {
        I4
    } else if i == 1 {
        Boxer
    } else if i == 2 {
        V6
    } else if i == 3 {
        V8
    } else if i == 4 {
        V10SC
    } else if i == 5 {
        W12
    } else {
        F1
    }
}

# Math Helpers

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

wrap_deg : F32, F32 -> F32
wrap_deg = |deg, period| {
    var $v = deg
    if $v >= period {
        $v = $v - period * floor_f32($v / period)
    }
    if $v < 0.0 {
        $v = $v + period * (floor_f32((-$v) / period) + 1.0)
    }
    if $v >= period {
        $v = $v - period
    }
    $v
}

floor_f32 : F32 -> F32
floor_f32 = |x|
    if x >= 0.0 {
        match x.to_u32_try() {
            Ok(n) => n.to_f32()
            Err(_) => 0.0
        }
    } else {
        pos = (-x)
        match pos.to_u32_try() {
            Ok(n) => -(n.to_f32() + 1.0)
            Err(_) => 0.0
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

deg_to_rad : F32 -> F32
deg_to_rad = |d| d * pi / 180.0

gear_ratio : I32 -> F32
gear_ratio = |g|
    if g == 1 {
        3.50
    } else if g == 2 {
        2.35
    } else if g == 3 {
        1.72
    } else if g == 4 {
        1.30
    } else if g == 5 {
        1.02
    } else if g == 6 {
        0.82
    } else if g == 7 {
        0.69
    } else if g == 8 {
        0.59
    } else {
        0.0
    }

# Theme Palettes

palette_for : Color.Theme -> Palette
palette_for = |theme|
    match theme {
        Ruby => {
            bg: Color.rgb(22, 8, 12),
            header_bg: Color.rgb(36, 12, 19),
            header_line: Color.rgb(92, 28, 44),
            panel_bg: Color.rgb(14, 6, 9),
            panel_border: Color.rgb(74, 24, 38),
            sub_bg: Color.rgb(26, 10, 16),
            accent: Color.rgb(255, 110, 138),
            text_muted: Color.rgb(174, 130, 142),
        }
        Teal => {
            bg: Color.rgb(6, 20, 18),
            header_bg: Color.rgb(10, 32, 28),
            header_line: Color.rgb(24, 82, 68),
            panel_bg: Color.rgb(4, 14, 12),
            panel_border: Color.rgb(22, 72, 60),
            sub_bg: Color.rgb(9, 28, 24),
            accent: Color.rgb(68, 230, 180),
            text_muted: Color.rgb(120, 180, 164),
        }
        Forest => {
            bg: Color.rgb(6, 26, 15),
            header_bg: Color.rgb(10, 42, 24),
            header_line: Color.rgb(28, 96, 56),
            panel_bg: Color.rgb(4, 18, 10),
            panel_border: Color.rgb(24, 84, 48),
            sub_bg: Color.rgb(9, 34, 19),
            accent: Color.rgb(94, 228, 138),
            text_muted: Color.rgb(112, 174, 134),
        }
        Stealth => {
            bg: Color.rgb(11, 13, 17),
            header_bg: Color.rgb(20, 23, 30),
            header_line: Color.rgb(52, 58, 72),
            panel_bg: Color.rgb(8, 10, 13),
            panel_border: Color.rgb(44, 50, 62),
            sub_bg: Color.rgb(16, 19, 25),
            accent: Color.rgb(199, 208, 228),
            text_muted: Color.rgb(138, 148, 168),
        }
        Purple => {
            bg: Color.rgb(13, 10, 24),
            header_bg: Color.rgb(23, 17, 42),
            header_line: Color.rgb(68, 48, 114),
            panel_bg: Color.rgb(9, 7, 17),
            panel_border: Color.rgb(56, 40, 96),
            sub_bg: Color.rgb(18, 13, 34),
            accent: Color.rgb(179, 126, 255),
            text_muted: Color.rgb(154, 140, 188),
        }
    }

# Init, Live Audio & Save

init : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> Model
init = |flags| {
    data = Save.parse(flags.saved)
    saved_eng = engine_from_index(Save.get_i32(data, "engine", 0))
    saved_slow = Save.get_bool(data, "slow", False)
    spec = engine_spec(saved_eng)
    {
        theme: flags.theme,
        engine: saved_eng,
        rpm: spec.idle_rpm,
        throttle: 0.0,
        boost: 0.0,
        bov: 0.0,
        pop: 0.0,
        ers: 0.85,
        limiter: False,
        ignition_on: True,
        crank_timer: 0.0,
        blip_timer: 0.0,
        gear: 0,
        speed_mph: 0.0,
        vis_angle: 0.0,
        turbo_angle: 0.0,
        torque_rock: 0.0,
        flame_flash: 0.0,
        slow_mo: saved_slow,
        dyno_on: False,
        dyno_t: 0.0,
        sound_on: True,
        audio_tick: 1,
        audio_dirty: True,
        last_audio_sig: -1,
        haptic_phase: 0.0,
        haptic_active: False,
        save_dirty: False,
        prev_pad: empty_pad,
    }
}

audio_signature : Model -> I64
audio_signature = |m| {
    spec = engine_spec(m.engine)
    en : I64
    en = if m.sound_on and (m.ignition_on or m.crank_timer > 0.0 or m.rpm > 140.0) { 1 } else { 0 }
    eng_i : I64
    eng_i = engine_index(m.engine).to_i64()
    lim_i : I64
    lim_i = if m.limiter { 1 } else { 0 }
    crank_i : I64
    crank_i = if m.crank_timer > 0.0 { 1 } else { 0 }
    rpm_step : I64
    rpm_step = round_i32(m.rpm / 15.0).to_i64()
    thr_step : I64
    thr_step = round_i32(m.throttle * 50.0).to_i64()
    bst_step : I64
    bst_step = if spec.has_turbo or spec.has_supercharger { round_i32(m.boost * 50.0).to_i64() } else { 0 }
    bov_step : I64
    bov_step = if spec.has_turbo { round_i32(m.bov * 25.0).to_i64() } else { 0 }
    pop_step : I64
    pop_step = round_i32(m.pop * 20.0).to_i64()
    en + eng_i * 2 + lim_i * 16 + crank_i * 32 + rpm_step * 64 + thr_step * 131072 + bst_step * 8388608 + bov_step * 536870912 + pop_step * 17179869184
}

live_audio : Model -> Audio.Bank
live_audio = |m|
    if m.audio_dirty {
        spec = engine_spec(m.engine)
        Audio.engine_synth({
            enabled: m.sound_on and (m.ignition_on or m.crank_timer > 0.0 or m.rpm > 140.0),
            engine: spec.wire,
            rpm: m.rpm,
            throttle: m.throttle,
            boost: if spec.has_turbo or spec.has_supercharger { m.boost } else { 0.0 },
            bov: if spec.has_turbo { m.bov } else { 0.0 },
            pop: m.pop,
            limiter: m.limiter,
            cranking: m.crank_timer > 0.0,
            gain: 0.50,
        })
    } else {
        Audio.none
    }

save_model : Model -> Str
save_model = |m|
    if m.save_dirty {
        Save.encode([
            Save.i32("engine", engine_index(m.engine)),
            Save.bool("slow", m.slow_mo),
        ])
    } else {
        Save.none
    }

# RPM-Synchronized Haptic Feedback (HI-CAM & Redline)
# Maps engine RPM linearly onto rhythmic ERM motor pulses (7.2 Hz @ 5,400 RPM -> 20 Hz @ 15,000 RPM),
# keeping a >= 22 ms off-gap between pulses so the RG35XX Pro motor throbs inline with RPMs.

haptic_freq_hz : F32 -> F32
haptic_freq_hz = |rpm| clamp_f32(5.5, 20.0, rpm / 750.0)

haptic_pulse_ms : EngineSpec, F32, F32, Bool, Bool -> U32
haptic_pulse_ms = |spec, rpm, throttle, in_redline, limiter| {
    hz = haptic_freq_hz(rpm)
    period_ms = 1000.0 / hz
    duty =
        if in_redline {
            if limiter { 0.60 } else { 0.56 }
        } else {
            cam_span = if spec.redline_rpm > 5400.0 { spec.redline_rpm - 5400.0 } else { 3100.0 }
            cam_frac = clamp_f32(0.0, 1.0, (rpm - 5400.0) / cam_span)
            0.22 + cam_frac * 0.30
        }
    load_scale = 0.88 + 0.12 * throttle
    max_ms = if period_ms - 22.0 > 25.0 { period_ms - 22.0 } else { 25.0 }
    ms_f = clamp_f32(25.0, max_ms, period_ms * duty * load_scale)
    match (ms_f + 0.5).to_u32_try() {
        Ok(n) => if n < 25 { 25 } else { n }
        Err(_) => 25
    }
}

# Physics & Update

dyno_throttle_curve : F32 -> F32
dyno_throttle_curve = |t| {
    # 7.2s showcase loop: idle rumble -> quick blip -> full WOT dyno pull -> lift-off BOV/pop -> settle
    cy = wrap_deg(t, 7.2)
    if cy < 0.85 {
        0.0
    } else if cy < 1.25 {
        0.72
    } else if cy < 2.15 {
        0.0
    } else if cy < 4.85 {
        1.0
    } else if cy < 5.35 {
        0.0
    } else if cy < 5.70 {
        0.55
    } else {
        0.0
    }
}

update : Model, Input.Pad, F32 -> { model : Model, sfx : List(Str), music : Str }
update = |m0, pad, raw_dt_ms| {
    dt = clamp_f32(0.001, 0.05, raw_dt_ms / 1000.0)
    prev = m0.prev_pad
    var $sfx = []
    var $m = { ..m0, save_dirty: False }

    # 1. Switch Engine (D-Pad Left / Right)
    if pad.left and !prev.left {
        ne = engine_from_index(engine_index($m.engine) - 1)
        ns = engine_spec(ne)
        $m = {
            ..$m,
            engine: ne,
            rpm: if $m.ignition_on { ns.idle_rpm + 450.0 } else { 0.0 },
            boost: 0.0,
            bov: 0.0,
            pop: 0.0,
            limiter: False,
            gear: 0,
            speed_mph: 0.0,
            torque_rock: 0.0,
            flame_flash: 0.0,
            dyno_t: 0.0,
            haptic_phase: 0.0,
            haptic_active: False,
            save_dirty: True,
        }
        $sfx = List.append($sfx, "ui_move")
    } else if pad.right and !prev.right {
        ne = engine_from_index(engine_index($m.engine) + 1)
        ns = engine_spec(ne)
        $m = {
            ..$m,
            engine: ne,
            rpm: if $m.ignition_on { ns.idle_rpm + 450.0 } else { 0.0 },
            boost: 0.0,
            bov: 0.0,
            pop: 0.0,
            limiter: False,
            gear: 0,
            speed_mph: 0.0,
            torque_rock: 0.0,
            flame_flash: 0.0,
            dyno_t: 0.0,
            haptic_phase: 0.0,
            haptic_active: False,
            save_dirty: True,
        }
        $sfx = List.append($sfx, "ui_move")
    }

    spec = engine_spec($m.engine)

    # 2. Mute Toggle (SELECT)
    if pad.select and !prev.select {
        $m = { ..$m, sound_on: !$m.sound_on }
        $sfx = List.append($sfx, "ui_tick")
    }

    # 3. Slow-Mo Cutaway Toggle (L)
    if pad.l and !prev.l {
        $m = { ..$m, slow_mo: !$m.slow_mo, save_dirty: True }
        $sfx = List.append($sfx, "ui_tick")
    }

    # 4. Ignition Toggle / Starter Crank (START)
    if pad.start and !prev.start {
        if $m.ignition_on {
            $m = {
                ..$m,
                ignition_on: False,
                crank_timer: 0.0,
                dyno_on: False,
                blip_timer: 0.0,
                limiter: False,
                gear: 0,
                speed_mph: 0.0,
                haptic_phase: 0.0,
                haptic_active: False,
            }
            $sfx = List.append($sfx, "ui_back")
        } else {
            $m = {
                ..$m,
                ignition_on: False,
                crank_timer: 0.65,
                dyno_on: False,
                gear: 0,
                speed_mph: 0.0,
                haptic_phase: 0.0,
                haptic_active: False,
            }
            $sfx = List.append($sfx, "ui_tick")
        }
    }

    # 5. Auto Dyno Pull Toggle (Blue X)
    if pad.x and !prev.x {
        if !$m.ignition_on and $m.crank_timer <= 0.0 {
            $m = { ..$m, ignition_on: True, rpm: spec.idle_rpm }
        }
        $m = { ..$m, dyno_on: !$m.dyno_on, dyno_t: 0.0 }
        $sfx = List.append($sfx, "ui_open")
    }

    # 6. Gearbox Shifting (Up / Down or Y = Shift Up)
    shift_up = (pad.up and !prev.up) or (pad.y and !prev.y)
    shift_down = pad.down and !prev.down
    if shift_up and $m.ignition_on and $m.gear < spec.max_gears {
        old_g = $m.gear
        new_g = old_g + 1
        new_rpm =
            if old_g == 0 {
                clamp_f32(spec.idle_rpm + 200.0, spec.redline_rpm, $m.rpm * 0.72)
            } else {
                clamp_f32(spec.idle_rpm + 150.0, spec.max_rpm, $m.rpm * (gear_ratio(new_g) / gear_ratio(old_g)))
            }
        # Upshift under boost vents BOV!
        shift_bov = if spec.has_turbo and $m.boost > 0.22 { clamp_f32($m.bov, 1.0, $m.boost * 1.15) } else { $m.bov }
        shift_pop = if $m.rpm > spec.redline_rpm * 0.60 { 0.80 } else { $m.pop }
        $m = {
            ..$m,
            gear: new_g,
            rpm: new_rpm,
            boost: $m.boost * 0.35,
            bov: shift_bov,
            pop: shift_pop,
            flame_flash: if $m.rpm > spec.redline_rpm * 0.65 { 0.75 } else { $m.flame_flash },
        }
        $sfx = List.append($sfx, "ui_tick")
    } else if shift_down and $m.gear > 0 {
        old_g = $m.gear
        new_g = old_g - 1
        new_rpm =
            if new_g == 0 {
                $m.rpm
            } else {
                clamp_f32(spec.idle_rpm + 300.0, spec.redline_rpm + 120.0, $m.rpm * (gear_ratio(new_g) / gear_ratio(old_g)) + 450.0)
            }
        $m = {
            ..$m,
            gear: new_g,
            rpm: new_rpm,
            pop: if new_g > 0 { 0.92 } else { 0.45 },
            flame_flash: if new_g > 0 { 0.85 } else { $m.flame_flash },
            speed_mph: if new_g == 0 { 0.0 } else { $m.speed_mph },
        }
        $sfx = List.append($sfx, "ui_tick")
    }

    # 7. Yellow B: Blip in Neutral, or Rev-Matched Downshift in Gear!
    if pad.b and !prev.b {
        if !$m.ignition_on and $m.crank_timer <= 0.0 {
            $m = { ..$m, crank_timer: 0.60 }
        } else if $m.gear > 1 {
            old_g = $m.gear
            new_g = old_g - 1
            new_rpm = clamp_f32(spec.idle_rpm + 400.0, spec.redline_rpm + 100.0, $m.rpm * (gear_ratio(new_g) / gear_ratio(old_g)) + 600.0)
            $m = {
                ..$m,
                gear: new_g,
                rpm: new_rpm,
                blip_timer: 0.14,
                pop: 0.95,
                flame_flash: 0.90,
                dyno_on: False,
            }
            $sfx = List.append($sfx, "ui_tick")
        } else {
            $m = { ..$m, blip_timer: 0.24, dyno_on: False }
        }
    }

    # 8. Determine Manual vs Dyno Throttle Input
    stick_gas = clamp_f32(0.0, 1.0, if -pad.ly > -pad.ry { -pad.ly } else { -pad.ry })
    btn_gas = if pad.a or pad.r { 1.0 } else { 0.0 }
    manual_gas = if btn_gas > stick_gas { btn_gas } else { stick_gas }

    # Touching throttle cancels Auto Dyno Pull cleanly
    if manual_gas > 0.10 and $m.dyno_on {
        $m = { ..$m, dyno_on: False }
    }

    # Advance crank timer & ignition catch flare
    if $m.crank_timer > 0.0 {
        nt = $m.crank_timer - dt
        if nt <= 0.0 {
            # Engine catches with a satisfying startup rev flare!
            $m = {
                ..$m,
                crank_timer: 0.0,
                ignition_on: True,
                rpm: spec.idle_rpm + 1150.0,
                torque_rock: if $m.engine == V8 { 1.0 } else { 0.35 },
            }
        } else {
            $m = {
                ..$m,
                crank_timer: nt,
                rpm: 240.0,
                throttle: 0.0,
                vis_angle: wrap_deg($m.vis_angle + 220.0 * dt, 720.0),
                prev_pad: pad,
            }
        }
    }

    if $m.crank_timer <= 0.0 {
        prev_thr = $m.throttle
        var $blip = $m.blip_timer
        if $blip > 0.0 {
            $blip = clamp_f32(0.0, 1.0, $blip - dt)
        }

        dyno_t_next = if $m.dyno_on { $m.dyno_t + dt } else { $m.dyno_t }
        raw_target_thr =
            if !$m.ignition_on {
                0.0
            } else if $m.dyno_on {
                dyno_throttle_curve(dyno_t_next)
            } else if $blip > 0.0 {
                if manual_gas > 0.88 { manual_gas } else { 0.88 }
            } else {
                manual_gas
            }

        # Responsive throttle body smoothing (snap tiny tail to exact 0.0 to avoid subnormals)
        thr_rate = if raw_target_thr > $m.throttle { 11.0 } else { 14.0 }
        raw_new_thr = clamp_f32(0.0, 1.0, $m.throttle + (raw_target_thr - $m.throttle) * clamp_f32(0.0, 1.0, thr_rate * dt))
        new_thr = if raw_new_thr < 0.003 and raw_target_thr == 0.0 { 0.0 } else { raw_new_thr }

        # Engine RPM physics (inertia + gear load + redline limiter bounce!)
        load_factor =
            if $m.gear == 0 {
                1.0
            } else if $m.gear == 1 {
                0.68
            } else if $m.gear == 2 {
                0.50
            } else if $m.gear == 3 {
                0.38
            } else if $m.gear == 4 {
                0.29
            } else if $m.gear == 5 {
                0.22
            } else if $m.gear == 6 {
                0.17
            } else if $m.gear == 7 {
                0.14
            } else {
                0.11
            }

        var $rpm = $m.rpm
        var $lim = False
        var $flame = clamp_f32(0.0, 1.0, $m.flame_flash - dt * 3.8)
        var $pop = clamp_f32(0.0, 1.0, $m.pop - dt * 1.4)

        if !$m.ignition_on {
            $rpm = clamp_f32(0.0, spec.max_rpm, $rpm - 2600.0 * dt)
        } else {
            # Forced induction surge (Twin-Turbo on W12, Turbo on Boxer/F1, Zero-Lag Supercharger on V10!)
            boost_bonus =
                if spec.has_supercharger {
                    1.0 + $m.boost * 0.42
                } else if spec.has_turbo {
                    if $m.engine == W12 { 1.0 + $m.boost * 0.48 } else { 1.0 + $m.boost * 0.35 }
                } else {
                    1.0
                }
            # High-cam VTEC surge on I4!
            vtec_bonus = if $m.engine == I4 and $rpm > 5400.0 { 1.24 } else { 1.0 }

            if new_thr > 0.03 {
                # Torque-shaped climb toward redline
                rpm_frac = clamp_f32(0.0, 1.0, ($rpm - spec.idle_rpm) / (spec.redline_rpm - spec.idle_rpm))
                drag = 0.22 + rpm_frac * 0.55
                delta = (new_thr * spec.accel_rate * boost_bonus * vtec_bonus - drag * spec.decel_rate * (1.0 - new_thr * 0.65)) * load_factor
                $rpm = $rpm + delta * dt
            } else {
                # Engine braking / coast down to idle
                coast = spec.decel_rate * (0.35 + 0.65 * load_factor)
                if $rpm > spec.idle_rpm {
                    $rpm = $rpm - coast * dt
                    if $rpm < spec.idle_rpm {
                        $rpm = spec.idle_rpm
                    }
                } else {
                    # Idle air control valve catches smoothly
                    $rpm = $rpm + (spec.idle_rpm - $rpm) * clamp_f32(0.0, 1.0, 9.0 * dt)
                }
            }

            # Rev Limiter Bounce at redline!
            if $rpm >= spec.redline_rpm {
                $lim = True
                # Bounce rhythmically between redline-240 and redline+140
                bounce = (dyno_t_next * 95.0 + $m.vis_angle * 0.22).sin()
                $rpm = spec.redline_rpm - 110.0 + bounce * 150.0
                $flame = 0.95
                $pop = 0.72
            }
            $rpm = clamp_f32(spec.idle_rpm * 0.85, spec.max_rpm, $rpm)

            # Overrun exhaust pops when lifting off throttle from high RPM!
            if prev_thr >= 0.25 and new_thr < 0.25 and $rpm > spec.redline_rpm * 0.45 {
                $pop = 0.92
                $flame = 0.70
            }
        }

        # Supercharger (zero-lag belt-driven) OR Turbocharger spool + BOV & F1 350kW MGU-K ERS battery physics
        var $boost = $m.boost
        var $bov = clamp_f32(0.0, 1.0, $m.bov - dt * 2.2)
        var $ers = $m.ers
        if spec.has_supercharger and $m.ignition_on {
            # Belt-driven twin-screw supercharger: instant positive pressure proportional to throttle & RPM!
            rpm_fill = clamp_f32(0.22, 1.0, ($rpm - 750.0) / 5500.0)
            target_boost = new_thr * rpm_fill
            b_rate = if target_boost > $boost { 18.0 } else { 15.0 }
            next_b = clamp_f32(0.0, 1.0, $boost + (target_boost - $boost) * clamp_f32(0.0, 1.0, b_rate * dt))
            $boost = if next_b < 0.003 and target_boost == 0.0 { 0.0 } else { next_b }
            $bov = 0.0
        } else if spec.has_turbo and $m.ignition_on {
            spool_rpm =
                if spec.has_ers {
                    clamp_f32(0.0, 1.0, ($rpm - 4500.0) / 8000.0)
                } else if $m.engine == W12 {
                    clamp_f32(0.0, 1.0, ($rpm - 1800.0) / 3000.0)
                } else {
                    clamp_f32(0.0, 1.0, ($rpm - 2100.0) / 3600.0)
                }
            load_spool = if $m.gear > 0 { 1.0 } else { 0.82 }
            target_boost = new_thr * spool_rpm * load_spool
            b_rate = if target_boost > $boost { 3.5 + spool_rpm * 2.8 } else { 5.2 }
            prev_boost = $boost
            next_b = clamp_f32(0.0, 1.0, $boost + (target_boost - $boost) * clamp_f32(0.0, 1.0, b_rate * dt))
            $boost = if next_b < 0.003 and target_boost == 0.0 { 0.0 } else { next_b }

            # Lifting throttle while boosted triggers crisp BOV/wastegate flutter!
            if prev_thr >= 0.25 and new_thr < 0.25 and prev_boost > 0.18 {
                $bov = clamp_f32($bov, 1.0, 0.55 + prev_boost * 0.55)
            }
        } else {
            $boost = 0.0
            $bov = 0.0
        }

        if spec.has_ers and $m.ignition_on {
            if new_thr > 0.35 and $ers > 0.05 {
                # 350kW MGU-K deploying electric power under throttle!
                $ers = clamp_f32(0.05, 1.0, $ers - new_thr * 0.08 * dt)
            } else if new_thr < 0.15 and $rpm > spec.idle_rpm + 600.0 {
                # MGU-K harvesting kinetic energy on decel!
                $ers = clamp_f32(0.05, 1.0, $ers + 0.18 * dt)
            } else {
                # Gentle standby recharge
                $ers = clamp_f32(0.05, 1.0, $ers + 0.03 * dt)
            }
        }

        # Visual Crankshaft & Turbo Rotation
        vis_mult = if $m.slow_mo { 0.20 } else { 1.0 }
        # Smooth, non-aliasing visual crank speed that climbs excitingly with RPM
        vis_deg_per_sec =
            if $rpm < 150.0 {
                0.0
            } else {
                (170.0 + ($rpm / 1000.0) * 145.0) * vis_mult
            }
        next_vis_angle = wrap_deg($m.vis_angle + vis_deg_per_sec * dt, 720.0)

        turbo_dps =
            if spec.has_supercharger and $m.ignition_on {
                (220.0 + ($rpm / 1000.0) * 320.0) * vis_mult
            } else if spec.has_turbo and $m.ignition_on {
                (210.0 + $boost * 1650.0) * vis_mult
            } else {
                0.0
            }
        next_turbo_angle = wrap_deg($m.turbo_angle + turbo_dps * dt, 360.0)

        # V8 / engine block torque-rock on sharp throttle transients
        thr_kick = clamp_f32(0.0, 1.0, (new_thr - prev_thr) * 9.0)
        rock_scale = if $m.engine == V8 { 1.0 } else if $m.engine == V10SC { 0.55 } else if $m.engine == W12 { 0.40 } else if $m.engine == Boxer { 0.35 } else { 0.25 }
        raw_rock = clamp_f32(0.0, 1.0, $m.torque_rock * (1.0 - clamp_f32(0.0, 0.9, 7.5 * dt)) + thr_kick * rock_scale)
        next_rock = if raw_rock < 0.003 { 0.0 } else { raw_rock }

        # Simulated road speed in gear (MPH)
        next_mph =
            if $m.gear > 0 and $m.ignition_on {
                speed_div =
                    if spec.has_ers {
                        118.0
                    } else if $m.engine == W12 {
                        38.0
                    } else if $m.engine == V10SC {
                        56.0
                    } else {
                        49.0
                    }
                max_mph = if $m.engine == W12 { 253.0 } else { 224.0 }
                clamp_f32(0.0, max_mph, $rpm / (gear_ratio($m.gear) * speed_div))
            } else {
                0.0
            }

        # RPM-synchronized haptic feedback on HI-CAM (I4 >= 5400 RPM) or Redline (all engines)
        hi_cam = $m.ignition_on and $m.engine == I4 and $rpm >= 5400.0
        in_redline = $m.ignition_on and ($lim or $rpm >= spec.redline_rpm * 0.96)
        haptic_on = hi_cam or in_redline
        var $h_phase = 0.0
        if haptic_on {
            if !$m.haptic_active {
                $sfx = List.append($sfx, Audio.rumble(haptic_pulse_ms(spec, $rpm, new_thr, in_redline, $lim)))
                $h_phase = 0.0
            } else {
                adv = $m.haptic_phase + haptic_freq_hz($rpm) * dt
                if adv >= 1.0 {
                    $sfx = List.append($sfx, Audio.rumble(haptic_pulse_ms(spec, $rpm, new_thr, in_redline, $lim)))
                    $h_phase = adv - floor_f32(adv)
                } else {
                    $h_phase = adv
                }
            }
        }

        $m = {
            ..$m,
            rpm: $rpm,
            throttle: new_thr,
            boost: $boost,
            bov: $bov,
            pop: $pop,
            ers: $ers,
            limiter: $lim,
            blip_timer: $blip,
            speed_mph: next_mph,
            vis_angle: next_vis_angle,
            turbo_angle: next_turbo_angle,
            torque_rock: next_rock,
            flame_flash: $flame,
            dyno_t: dyno_t_next,
            audio_tick: $m.audio_tick + 1,
            haptic_phase: $h_phase,
            haptic_active: haptic_on,
            prev_pad: pad,
        }
    }

    # Only emit engine_synth JSON when quantized audio state actually changes (and at most 30Hz while revving)
    sig = audio_signature($m)
    immediate_evt = $m.engine != m0.engine or $m.sound_on != m0.sound_on or $m.ignition_on != m0.ignition_on or ($m.crank_timer > 0.0) != (m0.crank_timer > 0.0) or ($m.bov > 0.25 and m0.bov <= 0.25)
    should_emit = immediate_evt or (sig != $m.last_audio_sig and ($m.audio_tick % 2 == 0))
    final_m = {
        ..$m,
        audio_dirty: should_emit,
        last_audio_sig: if should_emit { sig } else { $m.last_audio_sig },
    }

    { model: final_m, sfx: $sfx, music: "none" }
}

# Stroke Phase Helpers (720-degree 4-stroke cycle: 0=Power, 180=Exhaust, 360=Intake, 540=Compression)

stroke_color : F32 -> U32
stroke_color = |cyl_deg| {
    d = wrap_deg(cyl_deg, 720.0)
    if d < 28.0 {
        col_spark # Ignition spark flash!
    } else if d < 120.0 {
        col_orange # Power combustion fireball
    } else if d < 180.0 {
        Color.rgb(212, 82, 34) # Expanding ember
    } else if d < 360.0 {
        Color.rgb(152, 46, 60) # Exhaust gas
    } else if d < 540.0 {
        Color.rgb(36, 152, 206) # Intake air-fuel charge
    } else if d < 660.0 {
        Color.rgb(48, 92, 208) # Compression
    } else {
        Color.rgb(108, 158, 255) # Peak compression pre-ignition
    }
}

is_sparking : F32 -> Bool
is_sparking = |cyl_deg| wrap_deg(cyl_deg, 720.0) < 34.0

is_firing_led : F32 -> Bool
is_firing_led = |cyl_deg| wrap_deg(cyl_deg, 720.0) < 95.0

# Drawing Utilities

append_box_outline : List(Canvas.Draw), F32, F32, F32, F32, U32 -> List(Canvas.Draw)
append_box_outline = |acc, x, y, w, h, col| {
    a1 = List.append(acc, Canvas.rect(x, y, w, 1.0, col))
    a2 = List.append(a1, Canvas.rect(x, y + h - 1.0, w, 1.0, col))
    a3 = List.append(a2, Canvas.rect(x, y, 1.0, h, col))
    List.append(a3, Canvas.rect(x + w - 1.0, y, 1.0, h, col))
}

# ==============================================================================
# DEPICTION 1: 2.0L DOHC INLINE-4 (4 Vertical Cylinders, Twin Cam Gears, 4-1 Header)
# ==============================================================================

render_i4_cutaway : List(Canvas.Draw), Model, EngineSpec -> List(Canvas.Draw)
render_i4_cutaway = |acc0, m, spec| {
    var $d = acc0
    vib_y = if m.ignition_on and m.throttle > 0.2 { (m.vis_angle * 0.25).sin() * m.throttle * 1.1 } else { 0.0 }
    vtec_on = m.rpm >= 5400.0 and m.ignition_on

    # Twin DOHC Camshaft Cover
    cov_col = if vtec_on { Color.rgb(22, 86, 118) } else { Color.rgb(28, 42, 62) }
    cov_bdr = if vtec_on { col_cyan } else { spec.accent }
    $d = List.append($d, Canvas.rect(24.0, 48.0 + vib_y, 192.0, 18.0, cov_col))
    $d = append_box_outline($d, 24.0, 48.0 + vib_y, 192.0, 18.0, cov_bdr)
    $d = List.append($d, Canvas.text("DOHC 16V", 122.0, 54.0 + vib_y, if vtec_on { col_white } else { col_silver }, Center, 1))
    if vtec_on {
        $d = List.append($d, Canvas.rect(166.0, 51.0 + vib_y, 46.0, 12.0, Color.rgb(12, 110, 138)))
        $d = List.append($d, Canvas.text("HI-CAM!", 189.0, 54.0 + vib_y, col_spark, Center, 1))
    }

    # Spinning Twin Cam Gears on left end of head (0.5x crank speed)
    cam_rad = deg_to_rad(m.vis_angle * 0.5)
    for gx in [36.0, 52.0] {
        gy = 57.0 + vib_y
        $d = List.append($d, Canvas.circle(gx, gy, 6.0, col_steel_dark, True))
        $d = List.append($d, Canvas.circle(gx, gy, 6.0, cov_bdr, False))
        $d = List.append($d, Canvas.line(gx - cam_rad.cos() * 4.5, gy - cam_rad.sin() * 4.5, gx + cam_rad.cos() * 4.5, gy + cam_rad.sin() * 4.5, 1.0, col_silver))
        $d = List.append($d, Canvas.line(gx + cam_rad.sin() * 4.5, gy - cam_rad.cos() * 4.5, gx - cam_rad.sin() * 4.5, gy + cam_rad.cos() * 4.5, 1.0, col_silver))
        $d = List.append($d, Canvas.circle(gx, gy, 1.5, col_white, True))
    }

    # Main Engine Block & Crankcase
    $d = List.append($d, Canvas.rect(28.0, 66.0 + vib_y, 184.0, 76.0, col_block))
    $d = append_box_outline($d, 28.0, 66.0 + vib_y, 184.0, 76.0, col_steel_dark)
    $d = List.append($d, Canvas.rect(24.0, 142.0 + vib_y, 192.0, 38.0, Color.rgb(22, 25, 34)))
    $d = append_box_outline($d, 24.0, 142.0 + vib_y, 192.0, 38.0, col_steel_dark)

    # Horizontal Main Crankshaft Bar
    crank_y = 160.0 + vib_y
    $d = List.append($d, Canvas.rect(20.0, crank_y - 3.0, 200.0, 6.0, col_steel_dark))
    $d = List.append($d, Canvas.rect(20.0, crank_y - 1.0, 200.0, 2.0, col_steel))

    # 4 Cylinders: Firing order 1-3-4-2 -> offsets 0, 540, 180, 360 deg (1&4 together, 2&3 opposite)
    cyls = [
        { num: "1", x: 56.0, off: 0.0 },
        { num: "2", x: 98.0, off: 540.0 },
        { num: "3", x: 140.0, off: 180.0 },
        { num: "4", x: 182.0, off: 360.0 },
    ]

    for c in cyls {
        cyl_deg = wrap_deg(m.vis_angle - c.off, 720.0)
        rad = deg_to_rad(cyl_deg)
        # Crank pin orbit (r = 12px)
        pin_x = c.x + rad.sin() * 11.0
        pin_y = crank_y - rad.cos() * 12.0
        # Piston crown y moves 24px stroke between y=76 (TDC) and y=100 (BDC)
        piston_top = 88.0 - rad.cos() * 12.0 + vib_y
        wrist_y = piston_top + 10.0

        # Cylinder bore sleeve
        $d = List.append($d, Canvas.rect(c.x - 14.0, 70.0 + vib_y, 28.0, 66.0, col_bore))
        $d = append_box_outline($d, c.x - 14.0, 70.0 + vib_y, 28.0, 66.0, col_steel_dark)

        # Combustion Chamber Fluid/Flame above piston crown
        ch_h = piston_top - (71.0 + vib_y)
        if ch_h > 1.0 and m.ignition_on {
            $d = List.append($d, Canvas.rect(c.x - 13.0, 71.0 + vib_y, 26.0, ch_h, stroke_color(cyl_deg)))
        }

        # Spark plug & ignition flash
        $d = List.append($d, Canvas.rect(c.x - 1.0, 66.0 + vib_y, 3.0, 5.0, col_silver))
        if m.ignition_on and is_sparking(cyl_deg) {
            $d = List.append($d, Canvas.circle(c.x, 73.0 + vib_y, 5.0, col_spark, True))
        }

        # Crankshaft Counterweight Disc
        $d = List.append($d, Canvas.circle(c.x, crank_y, 13.0, Color.rgb(42, 47, 58), True))
        $d = List.append($d, Canvas.circle(c.x, crank_y, 13.0, col_steel_dark, False))

        # Connecting Rod (crank pin -> piston wrist pin)
        $d = List.append($d, Canvas.line(pin_x, pin_y, c.x, wrist_y, 4.0, col_steel))
        $d = List.append($d, Canvas.line(pin_x, pin_y, c.x, wrist_y, 2.0, col_silver))
        $d = List.append($d, Canvas.circle(pin_x, pin_y, 3.5, spec.accent, True))

        # Aluminum Piston with Compression Rings
        $d = List.append($d, Canvas.rect(c.x - 12.0, piston_top, 24.0, 17.0, col_silver))
        $d = List.append($d, Canvas.rect(c.x - 12.0, piston_top, 24.0, 3.0, col_white))
        $d = List.append($d, Canvas.rect(c.x - 12.0, piston_top + 4.0, 24.0, 1.0, col_block))
        $d = List.append($d, Canvas.rect(c.x - 12.0, piston_top + 7.0, 24.0, 1.0, col_block))
        $d = List.append($d, Canvas.circle(c.x, wrist_y, 2.5, col_block, True))

        # Cylinder number tag
        $d = List.append($d, Canvas.text(c.num, c.x, 183.0, col_steel, Center, 1))
    }

    # 4-into-1 Exhaust Collector Pipe across bottom
    exh_col = if m.flame_flash > 0.25 { col_orange } else { Color.rgb(92, 64, 52) }
    $d = List.append($d, Canvas.line(56.0, 193.0, 224.0, 193.0, 3.0, exh_col))
    if m.flame_flash > 0.25 {
        $d = List.append($d, Canvas.circle(227.0, 193.0, 4.0 + m.flame_flash * 3.0, col_orange, True))
        $d = List.append($d, Canvas.circle(227.0, 193.0, 2.5, col_spark, True))
    }
    $d
}

# ==============================================================================
# DEPICTION 2: 2.5L WRX/STI BOXER + TURBO (Horizontally-Opposed Flat-4 + UEL + Turbo + BOV!)
# ==============================================================================

render_boxer_cutaway : List(Canvas.Draw), Model, EngineSpec -> List(Canvas.Draw)
render_boxer_cutaway = |acc0, m, spec| {
    var $d = acc0
    cx = 112.0

    # --- Top-Mount Intercooler (TMIC) + Charge Pipe + Turbocharger ---
    # TMIC Core (top-left)
    $d = List.append($d, Canvas.rect(32.0, 45.0, 88.0, 24.0, Color.rgb(44, 52, 66)))
    $d = append_box_outline($d, 32.0, 45.0, 88.0, 24.0, col_silver)
    for fy in [49.0, 53.0, 57.0, 61.0, 65.0] {
        $d = List.append($d, Canvas.rect(35.0, fy, 82.0, 1.0, Color.rgb(86, 98, 118)))
    }
    $d = List.append($d, Canvas.rect(58.0, 51.0, 36.0, 11.0, Color.rgb(176, 26, 62)))
    $d = List.append($d, Canvas.text("STI", 76.0, 53.0, col_white, Center, 1))

    # Charge pipe connecting Turbo (right) -> Intercooler (left)
    boost_pipe_col =
        if m.bov > 0.15 {
            col_white
        } else if m.boost > 0.35 {
            col_cyan
        } else {
            col_steel
        }
    $d = List.append($d, Canvas.line(120.0, 57.0, 162.0, 57.0, 5.0, boost_pipe_col))
    $d = List.append($d, Canvas.line(120.0, 57.0, 162.0, 57.0, 2.0, if m.boost > 0.25 { col_spark } else { col_silver }))

    # Blow-Off Valve (BOV) on charge pipe + animated PSSHH steam puffs!
    $d = List.append($d, Canvas.rect(136.0, 48.0, 10.0, 7.0, Color.rgb(196, 36, 72)))
    if m.bov > 0.08 {
        p_off = (1.0 - m.bov) * 10.0
        $d = List.append($d, Canvas.circle(135.0, 46.0 - p_off * 0.3, 2.5 + m.bov * 2.0, col_cyan, True))
        $d = List.append($d, Canvas.circle(147.0, 46.0 - p_off * 0.3, 2.2 + m.bov * 1.8, col_white, True))
        $d = List.append($d, Canvas.text("PSSHH!", 141.0, 39.0, col_spark, Center, 1))
    }

    # Snail Turbocharger Housing (top-right, cx=178, cy=58)
    tx = 178.0
    ty = 58.0
    hot_glow = if m.boost > 0.55 { col_orange } else if m.boost > 0.20 { Color.rgb(186, 86, 48) } else { Color.rgb(92, 58, 52) }
    $d = List.append($d, Canvas.circle(tx + 9.0, ty + 2.0, 11.0, hot_glow, True))
    $d = List.append($d, Canvas.circle(tx, ty, 14.0, Color.rgb(60, 72, 92), True))
    $d = List.append($d, Canvas.circle(tx, ty, 14.0, col_silver, False))
    $d = List.append($d, Canvas.circle(tx, ty, 10.0, Color.rgb(20, 26, 36), True))
    # Spinning 6-blade compressor wheel!
    for bi in [0.0, 60.0, 120.0, 180.0, 240.0, 300.0] {
        br = deg_to_rad(m.turbo_angle + bi)
        $d = List.append($d, Canvas.line(tx, ty, tx + br.cos() * 9.0, ty + br.sin() * 9.0, 1.5, if m.boost > 0.3 { col_cyan } else { col_silver }))
    }
    $d = List.append($d, Canvas.circle(tx, ty, 2.5, col_gold, True))
    $d = List.append($d, Canvas.text("TURBO", 213.0, 42.0, spec.accent, Center, 1))

    # --- Horizontally-Opposed Flat-4 Block & Central Crankcase ---
    # STI Cherry-Red Left & Right Cam Covers flanking the flat-4!
    $d = List.append($d, Canvas.rect(18.0, 82.0, 16.0, 76.0, Color.rgb(164, 24, 58)))
    $d = append_box_outline($d, 18.0, 82.0, 16.0, 76.0, col_gold)
    $d = List.append($d, Canvas.rect(190.0, 82.0, 16.0, 76.0, Color.rgb(164, 24, 58)))
    $d = append_box_outline($d, 190.0, 82.0, 16.0, 76.0, col_gold)

    # Opposed Cylinder Block Housing
    $d = List.append($d, Canvas.rect(34.0, 80.0, 156.0, 80.0, col_block))
    $d = append_box_outline($d, 34.0, 80.0, 156.0, 80.0, col_steel_dark)
    # Central Crankcase Well
    $d = List.append($d, Canvas.rect(96.0, 78.0, 32.0, 84.0, Color.rgb(20, 24, 34)))
    $d = append_box_outline($d, 96.0, 78.0, 32.0, 84.0, col_steel_dark)
    $d = List.append($d, Canvas.rect(cx - 2.0, 80.0, 4.0, 80.0, col_steel))

    # 4 Horizontally-Opposed Cylinders (1-3-2-4 firing!)
    # Top row: Cyl 2 (Left, 360 deg) opposes Cyl 1 (Right, 0 deg) -> punch OUT & IN together!
    # Bottom row: Cyl 4 (Left, 540 deg) opposes Cyl 3 (Right, 180 deg) -> 180 deg opposite top pair!
    boxer_cyls = [
        { num: "2", side: -1.0, y: 100.0, off: 360.0 },
        { num: "1", side: 1.0, y: 100.0, off: 0.0 },
        { num: "4", side: -1.0, y: 138.0, off: 540.0 },
        { num: "3", side: 1.0, y: 138.0, off: 180.0 },
    ]

    for c in boxer_cyls {
        cyl_deg = wrap_deg(m.vis_angle - c.off, 720.0)
        rad = deg_to_rad(cyl_deg)
        # Opposed crank pin motion: moves outward (+side) at TDC (cos = 1)
        pin_x = cx + c.side * rad.cos() * 10.0
        pin_y = c.y + rad.sin() * 7.0
        # Piston outer crown moves horizontally inside bore (36..94 on left, 130..188 on right)
        stroke = rad.cos() * 13.0
        piston_cx = cx + c.side * (50.0 + stroke)

        # Horizontal bore sleeve
        bore_x = if c.side < 0.0 { 36.0 } else { 130.0 }
        $d = List.append($d, Canvas.rect(bore_x, c.y - 12.0, 58.0, 24.0, col_bore))
        $d = append_box_outline($d, bore_x, c.y - 12.0, 58.0, 24.0, col_steel_dark)

        # Combustion Chamber at OUTER end of horizontal bore!
        if m.ignition_on {
            if c.side < 0.0 {
                cw = (piston_cx - 7.0) - 37.0
                if cw > 1.0 {
                    $d = List.append($d, Canvas.rect(37.0, c.y - 11.0, cw, 22.0, stroke_color(cyl_deg)))
                }
            } else {
                cw = 187.0 - (piston_cx + 7.0)
                if cw > 1.0 {
                    $d = List.append($d, Canvas.rect(piston_cx + 7.0, c.y - 11.0, cw, 22.0, stroke_color(cyl_deg)))
                }
            }
        }

        # Outer Spark Plug & Ignition Flash
        sp_x = if c.side < 0.0 { 36.0 } else { 188.0 }
        $d = List.append($d, Canvas.rect(sp_x - 2.0, c.y - 1.0, 4.0, 3.0, col_silver))
        if m.ignition_on and is_sparking(cyl_deg) {
            $d = List.append($d, Canvas.circle(sp_x - c.side * 3.0, c.y, 4.5, col_spark, True))
        }

        # Horizontal Connecting Rod
        $d = List.append($d, Canvas.line(pin_x, pin_y, piston_cx, c.y, 3.5, col_steel))
        $d = List.append($d, Canvas.line(pin_x, pin_y, piston_cx, c.y, 1.5, col_silver))
        $d = List.append($d, Canvas.circle(pin_x, pin_y, 3.0, spec.accent, True))

        # Horizontal Boxer Piston
        $d = List.append($d, Canvas.rect(piston_cx - 7.0, c.y - 10.0, 14.0, 20.0, col_silver))
        crown_x = if c.side < 0.0 { piston_cx - 7.0 } else { piston_cx + 4.0 }
        $d = List.append($d, Canvas.rect(crown_x, c.y - 10.0, 3.0, 20.0, col_white))
        $d = List.append($d, Canvas.circle(piston_cx, c.y, 2.0, col_block, True))

        # Cylinder number on cam cover
        lbl_x = if c.side < 0.0 { 26.0 } else { 198.0 }
        $d = List.append($d, Canvas.text(c.num, lbl_x, c.y - 3.0, col_white, Center, 1))
    }

    # --- Iconic UNEQUAL-LENGTH (UEL) EXHAUST HEADERS! ---
    # Right Bank (Short direct golden runner -> Turbo up-pipe!)
    $d = List.append($d, Canvas.line(180.0, 160.0, 180.0, 174.0, 3.0, col_gold))
    $d = List.append($d, Canvas.line(180.0, 174.0, 214.0, 174.0, 3.0, col_gold))
    $d = List.append($d, Canvas.line(214.0, 174.0, 214.0, 62.0, 3.0, hot_glow))
    $d = List.append($d, Canvas.line(214.0, 62.0, 190.0, 62.0, 3.0, hot_glow))

    # Left Bank (Visibly LONG winding runner sweeping across bottom -> UEL Rumble!)
    $d = List.append($d, Canvas.line(54.0, 160.0, 54.0, 186.0, 3.0, col_orange))
    $d = List.append($d, Canvas.line(54.0, 186.0, 164.0, 186.0, 3.0, col_orange))
    $d = List.append($d, Canvas.line(164.0, 186.0, 180.0, 174.0, 3.0, col_orange))

    # Animated traveling exhaust pulse dots showing short vs long header delay!
    if m.ignition_on {
        u_short = wrap_deg(m.vis_angle, 360.0) / 360.0
        u_long = wrap_deg(m.vis_angle - 180.0, 360.0) / 360.0
        $d = List.append($d, Canvas.circle(180.0 + u_short * 34.0, 174.0, 2.5, col_spark, True))
        $d = List.append($d, Canvas.circle(54.0 + u_long * 110.0, 186.0, 2.5, col_spark, True))
    }
    $d = List.append($d, Canvas.text("UEL HEADER", 112.0, 176.0, col_gold, Center, 1))
    $d
}

# ==============================================================================
# DEPICTION 3: 3.5L 60-DEGREE DOHC V6 (Angled 60 deg V-Block, 3+3 Staggered Cylinders)
# ==============================================================================

render_v6_cutaway : List(Canvas.Draw), Model, EngineSpec -> List(Canvas.Draw)
render_v6_cutaway = |acc0, m, spec| {
    var $d = acc0
    vib = if m.ignition_on and m.throttle > 0.2 { (m.vis_angle * 0.25).sin() * m.throttle * 1.0 } else { 0.0 }
    cx = 122.0
    cy = 158.0 + vib

    # Dual Tuned 3-into-1 Side Exhaust Manifolds bolted cleanly to both cylinder heads!
    exh_col = if m.flame_flash > 0.25 { col_orange } else { Color.rgb(122, 62, 74) }
    for hy in [-20.0, -10.0, 0.0] {
        $d = List.append($d, Canvas.line(83.0, 106.0 + hy + vib, 44.0, 134.0 + vib, 2.5, exh_col))
        $d = List.append($d, Canvas.line(161.0, 106.0 + hy + vib, 200.0, 134.0 + vib, 2.5, exh_col))
    }
    $d = List.append($d, Canvas.line(44.0, 134.0 + vib, 44.0, 184.0, 4.0, exh_col))
    $d = List.append($d, Canvas.line(200.0, 134.0 + vib, 200.0, 184.0, 4.0, exh_col))
    if m.flame_flash > 0.25 {
        $d = List.append($d, Canvas.circle(44.0, 186.0, 3.5 + m.flame_flash * 2.5, col_orange, True))
        $d = List.append($d, Canvas.circle(200.0, 186.0, 3.5 + m.flame_flash * 2.5, col_orange, True))
    }

    # Crankcase & 60-degree V-Block Silhouette
    $d = List.append($d, Canvas.circle(cx, cy, 24.0, col_block, True))
    $d = List.append($d, Canvas.circle(cx, cy, 24.0, col_steel_dark, False))

    # Draw 3 symmetrically staggered depth layers (rear -> mid -> front) for all 6 cylinders!
    # Left bank axis: -30 deg (dx = -0.50, dy = -0.866)
    # Right bank axis: +30 deg (dx = +0.50, dy = -0.866)
    # Firing order 1-2-3-4-5-6 (even 120 deg spacing)
    layers = [
        { ox: 0.0, oy: -20.0, off_l: 600.0, off_r: 480.0, lbl_l: "6", lbl_r: "5", bright: False },
        { ox: 0.0, oy: -10.0, off_l: 360.0, off_r: 240.0, lbl_l: "4", lbl_r: "3", bright: False },
        { ox: 0.0, oy: 0.0, off_l: 120.0, off_r: 0.0, lbl_l: "2", lbl_r: "1", bright: True },
    ]

    for ly in layers {
        bcx = cx + ly.ox * 0.45
        bcy = cy + ly.oy
        sleeve_col = if ly.bright { col_bore } else { Color.rgb(14, 16, 22) }
        wall_col = if ly.bright { col_steel } else { col_steel_dark }
        pist_col = if ly.bright { col_silver } else { Color.rgb(138, 146, 162) }

        # Draw Left (-30 deg) & Right (+30 deg) cylinders in this depth layer
        bank_pair = [
            { dx: -0.50, dy: -0.866, off: ly.off_l, lbl: ly.lbl_l, sign: -1.0 },
            { dx: 0.50, dy: -0.866, off: ly.off_r, lbl: ly.lbl_r, sign: 1.0 },
        ]
        for b in bank_pair {
            cyl_deg = wrap_deg(m.vis_angle - b.off, 720.0)
            rad = deg_to_rad(cyl_deg)
            # Perpendicular vector for bore width
            px = -b.dy
            py = b.dx

            # Bore start (r=24) to head (r=76)
            x_bot = bcx + b.dx * 24.0
            y_bot = bcy + b.dy * 24.0
            x_top = bcx + b.dx * 76.0
            y_top = bcy + b.dy * 76.0

            # Outer cylinder block housing & bore fill
            $d = List.append($d, Canvas.line(x_bot, y_bot, x_top, y_top, 22.0, col_block))
            $d = List.append($d, Canvas.line(x_bot + b.dx * 2.0, y_bot + b.dy * 2.0, x_top - b.dx * 2.0, y_top - b.dy * 2.0, 16.0, sleeve_col))
            # Bore walls
            $d = List.append($d, Canvas.line(x_bot + px * 9.0, y_bot + py * 9.0, x_top + px * 9.0, y_top + py * 9.0, 1.5, wall_col))
            $d = List.append($d, Canvas.line(x_bot - px * 9.0, y_bot - py * 9.0, x_top - px * 9.0, y_top - py * 9.0, 1.5, wall_col))

            # Piston position along bank axis (r = 46 .. 68)
            pist_r = 56.0 + rad.cos() * 11.0
            px_c = bcx + b.dx * pist_r
            py_c = bcy + b.dy * pist_r

            # Combustion Chamber between piston crown and head
            if m.ignition_on {
                ch_r0 = pist_r + 6.0
                if ch_r0 < 74.0 {
                    $d = List.append($d, Canvas.line(bcx + b.dx * ch_r0, bcy + b.dy * ch_r0, x_top - b.dx * 2.0, y_top - b.dy * 2.0, 14.0, stroke_color(cyl_deg)))
                }
                if is_sparking(cyl_deg) {
                    $d = List.append($d, Canvas.circle(x_top - b.dx * 3.0, y_top - b.dy * 3.0, 4.5, col_spark, True))
                }
            }

            # Crank pin & Connecting Rod
            pin_x = bcx + rad.sin() * 9.0 * b.sign
            pin_y = bcy - rad.cos() * 9.0
            $d = List.append($d, Canvas.line(pin_x, pin_y, px_c, py_c, 3.0, wall_col))
            $d = List.append($d, Canvas.circle(pin_x, pin_y, 2.5, spec.accent, True))

            # Angled Piston Head
            $d = List.append($d, Canvas.line(px_c - b.dx * 6.0, py_c - b.dy * 6.0, px_c + b.dx * 6.0, py_c + b.dy * 6.0, 13.0, pist_col))
            $d = List.append($d, Canvas.line(px_c + b.dx * 4.0, py_c + b.dy * 4.0, px_c + b.dx * 6.0, py_c + b.dy * 6.0, 13.0, if ly.bright { col_white } else { col_silver }))
            $d = List.append($d, Canvas.circle(px_c, py_c, 2.0, col_block, True))

            # DOHC Valve Cover Cap
            $d = List.append($d, Canvas.line(x_top + px * 11.0, y_top + py * 11.0, x_top - px * 11.0, y_top - py * 11.0, 6.0, if ly.bright { spec.accent } else { spec.accent_dark }))
            if ly.bright {
                $d = List.append($d, Canvas.text(b.lbl, x_top + b.sign * 14.0, y_top - 6.0, col_white, Center, 1))
            }
        }
    }

    # Central Y-Plenum Intake Manifold nestled in the 60-deg V-valley!
    $d = List.append($d, Canvas.rect(cx - 22.0, 52.0 + vib, 44.0, 14.0, Color.rgb(52, 58, 74)))
    $d = append_box_outline($d, cx - 22.0, 52.0 + vib, 44.0, 14.0, spec.accent)
    $d = List.append($d, Canvas.line(cx - 14.0, 66.0 + vib, cx - 28.0, 88.0 + vib, 3.0, col_silver))
    $d = List.append($d, Canvas.line(cx + 14.0, 66.0 + vib, cx + 28.0, 88.0 + vib, 3.0, col_silver))
    $d = List.append($d, Canvas.text("60D V6", cx, 56.0 + vib, col_white, Center, 1))

    # Spinning Front Crankshaft Pulley / Counterweight Hub
    cr = deg_to_rad(m.vis_angle)
    $d = List.append($d, Canvas.circle(cx, cy, 13.0, Color.rgb(38, 43, 56), True))
    $d = List.append($d, Canvas.circle(cx, cy, 13.0, spec.accent, False))
    $d = List.append($d, Canvas.line(cx - cr.cos() * 10.0, cy - cr.sin() * 10.0, cx + cr.cos() * 10.0, cy + cr.sin() * 10.0, 2.0, col_silver))
    $d = List.append($d, Canvas.circle(cx, cy, 3.5, spec.accent, True))
    $d
}

# ==============================================================================
# DEPICTION 4: 5.0L 90-DEGREE CROSS-PLANE MUSCLE V8 (Wide 90 deg V, 4+4 Cylinders, Torque Rock!)
# ==============================================================================

render_v8_cutaway : List(Canvas.Draw), Model, EngineSpec -> List(Canvas.Draw)
render_v8_cutaway = |acc0, m, spec| {
    var $d = acc0
    # Authentic Muscle V8 Torque-Rock on hard throttle blips!
    idle_lope = if m.ignition_on and m.rpm < 1400.0 { (m.vis_angle * 0.035).sin() * 1.1 } else { 0.0 }
    rock_x = m.torque_rock * 4.0 + idle_lope
    rock_y = m.torque_rock * 1.2
    cx = 122.0 + rock_x
    cy = 158.0 + rock_y

    # Twin 4-into-1 Muscle Exhaust Headers bolted directly to all 8 cylinder exhaust ports!
    exh_col = if m.flame_flash > 0.20 { col_orange } else { Color.rgb(138, 76, 46) }
    for hy in [-24.0, -16.0, -8.0, 0.0] {
        $d = List.append($d, Canvas.line(cx - 52.0, 112.0 + hy + rock_y, 26.0, 144.0, 2.5, exh_col))
        $d = List.append($d, Canvas.line(cx + 52.0, 112.0 + hy + rock_y, 218.0, 144.0, 2.5, exh_col))
    }
    $d = List.append($d, Canvas.line(26.0, 144.0, 26.0, 184.0, 4.0, exh_col))
    $d = List.append($d, Canvas.line(218.0, 144.0, 218.0, 184.0, 4.0, exh_col))
    if m.flame_flash > 0.20 {
        fr = 4.0 + m.flame_flash * 4.0
        $d = List.append($d, Canvas.circle(26.0, 186.0, fr, col_orange, True))
        $d = List.append($d, Canvas.circle(26.0, 186.0, fr * 0.5, col_spark, True))
        $d = List.append($d, Canvas.circle(218.0, 186.0, fr, col_orange, True))
        $d = List.append($d, Canvas.circle(218.0, 186.0, fr * 0.5, col_spark, True))
    }

    # Heavy V8 Crankcase Housing
    $d = List.append($d, Canvas.circle(cx, cy, 26.0, col_block, True))
    $d = List.append($d, Canvas.circle(cx, cy, 26.0, col_steel_dark, False))

    # 4 Staggered Depth Layers (8 cylinders total!) along WIDE 90-degree banks (-45 deg / +45 deg)!
    # Cross-plane 1-8-4-3-6-5-7-2:
    # Left Bank (1,3,5,7): 0, 270, 450, 630 deg | Right Bank (8,4,6,2): 90, 180, 360, 540 deg
    layers = [
        { oy: -24.0, off_l: 630.0, off_r: 540.0, lbl_l: "7", lbl_r: "2", bright: False },
        { oy: -16.0, off_l: 450.0, off_r: 360.0, lbl_l: "5", lbl_r: "6", bright: False },
        { oy: -8.0, off_l: 270.0, off_r: 180.0, lbl_l: "3", lbl_r: "4", bright: False },
        { oy: 0.0, off_l: 0.0, off_r: 90.0, lbl_l: "1", lbl_r: "8", bright: True },
    ]

    for ly in layers {
        bcy = cy + ly.oy
        sleeve_col = if ly.bright { col_bore } else { Color.rgb(14, 16, 22) }
        wall_col = if ly.bright { col_steel } else { col_steel_dark }
        pist_col = if ly.bright { col_silver } else { Color.rgb(138, 146, 162) }

        # Wide 90-degree V: Left = (-0.707, -0.707), Right = (+0.707, -0.707)
        bank_pair = [
            { dx: -0.707, dy: -0.707, off: ly.off_l, lbl: ly.lbl_l, sign: -1.0 },
            { dx: 0.707, dy: -0.707, off: ly.off_r, lbl: ly.lbl_r, sign: 1.0 },
        ]
        for b in bank_pair {
            cyl_deg = wrap_deg(m.vis_angle - b.off, 720.0)
            rad = deg_to_rad(cyl_deg)
            px = -b.dy
            py = b.dx

            x_bot = cx + b.dx * 24.0
            y_bot = bcy + b.dy * 24.0
            x_top = cx + b.dx * 78.0
            y_top = bcy + b.dy * 78.0

            # Block & Bore
            $d = List.append($d, Canvas.line(x_bot, y_bot, x_top, y_top, 20.0, col_block))
            $d = List.append($d, Canvas.line(x_bot + b.dx * 2.0, y_bot + b.dy * 2.0, x_top - b.dx * 2.0, y_top - b.dy * 2.0, 14.0, sleeve_col))
            $d = List.append($d, Canvas.line(x_bot + px * 8.0, y_bot + py * 8.0, x_top + px * 8.0, y_top + py * 8.0, 1.5, wall_col))
            $d = List.append($d, Canvas.line(x_bot - px * 8.0, y_bot - py * 8.0, x_top - px * 8.0, y_top - py * 8.0, 1.5, wall_col))

            # Piston travel along 45-deg bank
            pist_r = 56.0 + rad.cos() * 11.0
            px_c = cx + b.dx * pist_r
            py_c = bcy + b.dy * pist_r

            if m.ignition_on {
                ch_r0 = pist_r + 6.0
                if ch_r0 < 76.0 {
                    $d = List.append($d, Canvas.line(cx + b.dx * ch_r0, bcy + b.dy * ch_r0, x_top - b.dx * 2.0, y_top - b.dy * 2.0, 12.0, stroke_color(cyl_deg)))
                }
                if is_sparking(cyl_deg) {
                    $d = List.append($d, Canvas.circle(x_top - b.dx * 3.0, y_top - b.dy * 3.0, 4.5, col_spark, True))
                }
            }

            # Connecting rod
            pin_x = cx + rad.sin() * 9.0 * b.sign
            pin_y = bcy - rad.cos() * 9.0
            $d = List.append($d, Canvas.line(pin_x, pin_y, px_c, py_c, 3.0, wall_col))
            $d = List.append($d, Canvas.circle(pin_x, pin_y, 2.5, spec.accent, True))

            # Piston
            $d = List.append($d, Canvas.line(px_c - b.dx * 6.0, py_c - b.dy * 6.0, px_c + b.dx * 6.0, py_c + b.dy * 6.0, 12.0, pist_col))
            $d = List.append($d, Canvas.line(px_c + b.dx * 4.0, py_c + b.dy * 4.0, px_c + b.dx * 6.0, py_c + b.dy * 6.0, 12.0, if ly.bright { col_white } else { col_silver }))
            $d = List.append($d, Canvas.circle(px_c, py_c, 2.0, col_block, True))

            # Muscle Valve Cover Cap
            $d = List.append($d, Canvas.line(x_top + px * 10.0, y_top + py * 10.0, x_top - px * 10.0, y_top - py * 10.0, 6.0, if ly.bright { spec.accent } else { spec.accent_dark }))
            if ly.bright {
                $d = List.append($d, Canvas.text(b.lbl, x_top + b.sign * 13.0, y_top - 4.0, col_white, Center, 1))
            }
        }
    }

    # Aggressive V8 Chrome Intake Scoop & Dual Throttle Butterfly Barrels + V-Runners!
    $d = List.append($d, Canvas.line(cx - 16.0, 74.0 + rock_y, cx - 34.0, 96.0 + rock_y, 3.0, col_silver))
    $d = List.append($d, Canvas.line(cx + 16.0, 74.0 + rock_y, cx + 34.0, 96.0 + rock_y, 3.0, col_silver))
    $d = List.append($d, Canvas.rect(cx - 26.0, 60.0 + rock_y, 52.0, 16.0, Color.rgb(54, 58, 68)))
    $d = append_box_outline($d, cx - 26.0, 60.0 + rock_y, 52.0, 16.0, col_silver)
    # Dual throttle butterfly plates rotate open with throttle!
    bf_h = 2.0 + m.throttle * 7.0
    $d = List.append($d, Canvas.rect(cx - 19.0, 64.0 + rock_y, 12.0, 8.0, col_bore))
    $d = List.append($d, Canvas.rect(cx + 7.0, 64.0 + rock_y, 12.0, 8.0, col_bore))
    $d = List.append($d, Canvas.rect(cx - 17.0, 68.0 + rock_y - bf_h * 0.5, 8.0, bf_h, spec.accent))
    $d = List.append($d, Canvas.rect(cx + 9.0, 68.0 + rock_y - bf_h * 0.5, 8.0, bf_h, spec.accent))
    $d = List.append($d, Canvas.text("90D V8", cx, 50.0 + rock_y, spec.accent, Center, 1))

    # Heavy Cross-Plane Crankshaft Flywheel Hub (4-spoke cross!)
    cr = deg_to_rad(m.vis_angle)
    $d = List.append($d, Canvas.circle(cx, cy, 14.0, Color.rgb(36, 40, 52), True))
    $d = List.append($d, Canvas.circle(cx, cy, 14.0, spec.accent, False))
    $d = List.append($d, Canvas.line(cx - cr.cos() * 11.0, cy - cr.sin() * 11.0, cx + cr.cos() * 11.0, cy + cr.sin() * 11.0, 2.0, col_silver))
    $d = List.append($d, Canvas.line(cx + cr.sin() * 11.0, cy - cr.cos() * 11.0, cx - cr.sin() * 11.0, cy + cr.cos() * 11.0, 2.0, col_silver))
    $d = List.append($d, Canvas.circle(cx, cy, 4.0, spec.accent, True))
    $d
}

# ==============================================================================
# DEPICTION 5: 5.2L 90-DEGREE V10 + TWIN-SCREW SUPERCHARGER (5+5 Cylinders, Belt-Driven Blower!)
# ==============================================================================

render_v10sc_cutaway : List(Canvas.Draw), Model, EngineSpec -> List(Canvas.Draw)
render_v10sc_cutaway = |acc0, m, spec| {
    var $d = acc0
    vib = if m.ignition_on and m.throttle > 0.2 { (m.vis_angle * 0.28).sin() * m.throttle * 0.9 } else { 0.0 }
    rock_x = m.torque_rock * 2.4
    cx = 122.0 + rock_x
    cy = 160.0 + vib

    # Dual 5-into-1 Exotic Side Exhaust Headers bolted to both 5-cylinder banks!
    exh_col = if m.flame_flash > 0.20 { col_orange } else { Color.rgb(132, 72, 118) }
    for hy in [-28.0, -21.0, -14.0, -7.0, 0.0] {
        $d = List.append($d, Canvas.line(cx - 50.0, 114.0 + hy + vib, 24.0, 144.0, 2.0, exh_col))
        $d = List.append($d, Canvas.line(cx + 50.0, 114.0 + hy + vib, 220.0, 144.0, 2.0, exh_col))
    }
    $d = List.append($d, Canvas.line(24.0, 144.0, 24.0, 182.0, 3.5, exh_col))
    $d = List.append($d, Canvas.line(220.0, 144.0, 220.0, 182.0, 3.5, exh_col))
    if m.flame_flash > 0.20 {
        fr = 3.5 + m.flame_flash * 3.5
        $d = List.append($d, Canvas.circle(24.0, 184.0, fr, col_orange, True))
        $d = List.append($d, Canvas.circle(24.0, 184.0, fr * 0.5, col_spark, True))
        $d = List.append($d, Canvas.circle(220.0, 184.0, fr, col_orange, True))
        $d = List.append($d, Canvas.circle(220.0, 184.0, fr * 0.5, col_spark, True))
    }

    # V10 Crankcase Housing
    $d = List.append($d, Canvas.circle(cx, cy, 24.0, col_block, True))
    $d = List.append($d, Canvas.circle(cx, cy, 24.0, col_steel_dark, False))

    # 5 Staggered Depth Layers (10 cylinders total!) along 90-degree V banks (-45 deg / +45 deg)!
    # Even 72-degree firing order: 1-6-5-10-2-7-3-8-4-9
    # Left Bank (1,2,3,4,5): 0, 288, 432, 576, 144 deg | Right Bank (6,7,8,9,10): 72, 360, 504, 648, 216 deg
    layers = [
        { oy: -28.0, off_l: 144.0, off_r: 216.0, lbl_l: "5", lbl_r: "10", bright: False },
        { oy: -21.0, off_l: 576.0, off_r: 648.0, lbl_l: "4", lbl_r: "9", bright: False },
        { oy: -14.0, off_l: 432.0, off_r: 504.0, lbl_l: "3", lbl_r: "8", bright: False },
        { oy: -7.0, off_l: 288.0, off_r: 360.0, lbl_l: "2", lbl_r: "7", bright: False },
        { oy: 0.0, off_l: 0.0, off_r: 72.0, lbl_l: "1", lbl_r: "6", bright: True },
    ]

    for ly in layers {
        bcy = cy + ly.oy
        sleeve_col = if ly.bright { col_bore } else { Color.rgb(14, 16, 22) }
        wall_col = if ly.bright { col_steel } else { col_steel_dark }
        pist_col = if ly.bright { col_silver } else { Color.rgb(138, 146, 162) }

        bank_pair = [
            { dx: -0.707, dy: -0.707, off: ly.off_l, lbl: ly.lbl_l, sign: -1.0 },
            { dx: 0.707, dy: -0.707, off: ly.off_r, lbl: ly.lbl_r, sign: 1.0 },
        ]
        for b in bank_pair {
            cyl_deg = wrap_deg(m.vis_angle - b.off, 720.0)
            rad = deg_to_rad(cyl_deg)
            px = -b.dy
            py = b.dx

            x_bot = cx + b.dx * 22.0
            y_bot = bcy + b.dy * 22.0
            x_top = cx + b.dx * 75.0
            y_top = bcy + b.dy * 75.0

            $d = List.append($d, Canvas.line(x_bot, y_bot, x_top, y_top, 18.0, col_block))
            $d = List.append($d, Canvas.line(x_bot + b.dx * 2.0, y_bot + b.dy * 2.0, x_top - b.dx * 2.0, y_top - b.dy * 2.0, 12.5, sleeve_col))
            $d = List.append($d, Canvas.line(x_bot + px * 7.5, y_bot + py * 7.5, x_top + px * 7.5, y_top + py * 7.5, 1.5, wall_col))
            $d = List.append($d, Canvas.line(x_bot - px * 7.5, y_bot - py * 7.5, x_top - px * 7.5, y_top - py * 7.5, 1.5, wall_col))

            pist_r = 54.0 + rad.cos() * 10.0
            px_c = cx + b.dx * pist_r
            py_c = bcy + b.dy * pist_r

            if m.ignition_on {
                ch_r0 = pist_r + 5.5
                if ch_r0 < 73.0 {
                    $d = List.append($d, Canvas.line(cx + b.dx * ch_r0, bcy + b.dy * ch_r0, x_top - b.dx * 2.0, y_top - b.dy * 2.0, 11.0, stroke_color(cyl_deg)))
                }
                if is_sparking(cyl_deg) {
                    $d = List.append($d, Canvas.circle(x_top - b.dx * 3.0, y_top - b.dy * 3.0, 4.0, col_spark, True))
                }
            }

            pin_x = cx + rad.sin() * 8.5 * b.sign
            pin_y = bcy - rad.cos() * 8.5
            $d = List.append($d, Canvas.line(pin_x, pin_y, px_c, py_c, 2.5, wall_col))
            $d = List.append($d, Canvas.circle(pin_x, pin_y, 2.2, spec.accent, True))

            $d = List.append($d, Canvas.line(px_c - b.dx * 5.5, py_c - b.dy * 5.5, px_c + b.dx * 5.5, py_c + b.dy * 5.5, 11.0, pist_col))
            $d = List.append($d, Canvas.line(px_c + b.dx * 3.5, py_c + b.dy * 3.5, px_c + b.dx * 5.5, py_c + b.dy * 5.5, 11.0, if ly.bright { col_white } else { col_silver }))
            $d = List.append($d, Canvas.circle(px_c, py_c, 1.8, col_block, True))

            $d = List.append($d, Canvas.line(x_top + px * 9.5, y_top + py * 9.5, x_top - px * 9.5, y_top - py * 9.5, 5.5, if ly.bright { spec.accent } else { spec.accent_dark }))
            if ly.bright {
                $d = List.append($d, Canvas.text(b.lbl, x_top + b.sign * 13.0, y_top - 11.0, col_white, Center, 1))
            }
        }
    }

    # --- Top-Mounted Twin-Screw Supercharger Blower nestled in V10 Valley! ---
    sc_y = 67.0 + vib
    sc_col = if m.boost > 0.55 { spec.accent_glow } else if m.boost > 0.15 { spec.accent } else { col_silver }
    # Pressurized manifold runners feeding Left & Right V10 cylinder heads
    $d = List.append($d, Canvas.line(cx - 20.0, sc_y + 12.0, cx - 36.0, 100.0 + vib, 4.0, sc_col))
    $d = List.append($d, Canvas.line(cx + 20.0, sc_y + 12.0, cx + 36.0, 100.0 + vib, 4.0, sc_col))
    # Finned Billet Blower Housing
    $d = List.append($d, Canvas.rect(cx - 32.0, sc_y - 14.0, 64.0, 28.0, Color.rgb(42, 34, 56)))
    $d = append_box_outline($d, cx - 32.0, sc_y - 14.0, 64.0, 28.0, sc_col)
    # Cooling fins along top of supercharger case
    for fx in [-26.0, -18.0, -10.0, -2.0, 6.0, 14.0, 22.0] {
        $d = List.append($d, Canvas.rect(cx + fx, sc_y - 17.0, 4.0, 3.0, col_silver))
    }
    $d = List.append($d, Canvas.text("S/C BLOWER", cx, sc_y - 26.0, spec.accent, Center, 1))

    # Dual Counter-Rotating Twin-Screw Rotors inside blower window!
    for rside in [-1.0, 1.0] {
        rx = cx + rside * 14.0
        ry = sc_y
        $d = List.append($d, Canvas.circle(rx, ry, 10.5, col_bore, True))
        $d = List.append($d, Canvas.circle(rx, ry, 10.5, col_steel_dark, False))
        # 3-lobe spinning rotor!
        for lobe in [0.0, 120.0, 240.0] {
            ang = deg_to_rad(m.turbo_angle * rside + lobe)
            $d = List.append($d, Canvas.line(rx, ry, rx + ang.cos() * 8.5, ry + ang.sin() * 8.5, 3.0, sc_col))
        }
        $d = List.append($d, Canvas.circle(rx, ry, 2.5, col_white, True))
    }

    # --- Animated Belt-Driven Serpentine Drive Belt (Crank Pulley -> Supercharger Snout Pulley!) ---
    snout_y = sc_y + 16.0
    $d = List.append($d, Canvas.line(cx - 8.5, snout_y, cx - 12.5, cy, 2.5, Color.rgb(34, 38, 48)))
    $d = List.append($d, Canvas.line(cx + 8.5, snout_y, cx + 12.5, cy, 2.5, Color.rgb(34, 38, 48)))
    $d = List.append($d, Canvas.line(cx - 8.5, snout_y, cx - 12.5, cy, 1.0, col_gold))
    $d = List.append($d, Canvas.line(cx + 8.5, snout_y, cx + 12.5, cy, 1.0, col_gold))
    # Moving ribbed belt ticks!
    if m.ignition_on {
        belt_u = wrap_deg(m.vis_angle * 1.4, 360.0) / 360.0
        for ti in [0.0, 0.25, 0.50, 0.75] {
            u_l = wrap_deg((ti + belt_u) * 360.0, 360.0) / 360.0
            u_r = wrap_deg((ti - belt_u + 1.0) * 360.0, 360.0) / 360.0
            $d = List.append($d, Canvas.circle(cx - 8.5 - u_l * 4.0, snout_y + u_l * (cy - snout_y), 1.5, col_spark, True))
            $d = List.append($d, Canvas.circle(cx + 8.5 + u_r * 4.0, snout_y + u_r * (cy - snout_y), 1.5, col_spark, True))
        }
    }

    # Supercharger Snout Pulley
    pr = deg_to_rad(m.turbo_angle)
    $d = List.append($d, Canvas.circle(cx, snout_y, 8.5, Color.rgb(44, 48, 62), True))
    $d = List.append($d, Canvas.circle(cx, snout_y, 8.5, col_gold, False))
    $d = List.append($d, Canvas.line(cx - pr.cos() * 6.5, snout_y - pr.sin() * 6.5, cx + pr.cos() * 6.5, snout_y + pr.sin() * 6.5, 1.5, col_white))
    $d = List.append($d, Canvas.circle(cx, snout_y, 2.5, spec.accent, True))

    # Bottom Crankshaft Drive Pulley
    cr = deg_to_rad(m.vis_angle)
    $d = List.append($d, Canvas.circle(cx, cy, 13.0, Color.rgb(36, 40, 52), True))
    $d = List.append($d, Canvas.circle(cx, cy, 13.0, spec.accent, False))
    $d = List.append($d, Canvas.line(cx - cr.cos() * 10.0, cy - cr.sin() * 10.0, cx + cr.cos() * 10.0, cy + cr.sin() * 10.0, 2.0, col_silver))
    $d = List.append($d, Canvas.line(cx + cr.sin() * 10.0, cy - cr.cos() * 10.0, cx - cr.sin() * 10.0, cy + cr.cos() * 10.0, 2.0, col_silver))
    $d = List.append($d, Canvas.circle(cx, cy, 3.5, col_gold, True))
    $d
}

# ==============================================================================
# DEPICTION 6: 6.0L BUGATTI VEYRON W12 TWIN-TURBO (4-Bank W-Block + Twin Turbos + BOV!)
# ==============================================================================

render_w12_cutaway : List(Canvas.Draw), Model, EngineSpec -> List(Canvas.Draw)
render_w12_cutaway = |acc0, m, spec| {
    var $d = acc0
    vib = if m.ignition_on and m.throttle > 0.2 { (m.vis_angle * 0.22).sin() * m.throttle * 0.7 } else { 0.0 }
    cx = 122.0
    cy = 160.0 + vib

    hot_glow = if m.boost > 0.55 { col_orange } else if m.boost > 0.20 { Color.rgb(186, 86, 48) } else { Color.rgb(92, 62, 56) }
    charge_col = if m.bov > 0.15 { col_white } else if m.boost > 0.35 { col_cyan } else { spec.accent }

    # --- Exhaust Collectors feeding Left & Right Twin Turbochargers + Downpipes! ---
    $d = List.append($d, Canvas.line(cx - 60.0, 124.0 + vib, 30.0, 124.0 + vib, 3.0, hot_glow))
    $d = List.append($d, Canvas.line(30.0, 124.0 + vib, 30.0, 74.0, 3.0, hot_glow))
    $d = List.append($d, Canvas.line(cx + 60.0, 124.0 + vib, 214.0, 124.0 + vib, 3.0, hot_glow))
    $d = List.append($d, Canvas.line(214.0, 124.0 + vib, 214.0, 74.0, 3.0, hot_glow))
    # Twin side wastegate/exhaust dumps
    $d = List.append($d, Canvas.line(21.0, 68.0, 21.0, 146.0, 2.5, hot_glow))
    $d = List.append($d, Canvas.line(223.0, 68.0, 223.0, 146.0, 2.5, hot_glow))
    if m.flame_flash > 0.20 {
        fr = 3.5 + m.flame_flash * 3.0
        $d = List.append($d, Canvas.circle(21.0, 149.0, fr, col_orange, True))
        $d = List.append($d, Canvas.circle(21.0, 149.0, fr * 0.5, col_spark, True))
        $d = List.append($d, Canvas.circle(223.0, 149.0, fr, col_orange, True))
        $d = List.append($d, Canvas.circle(223.0, 149.0, fr * 0.5, col_spark, True))
    }

    # --- Twin Bugatti Snail Turbochargers (Left: x=30, y=62 | Right: x=214, y=62)! ---
    for tside in [-1.0, 1.0] {
        tx = if tside < 0.0 { 30.0 } else { 214.0 }
        ty = 62.0
        # Hot turbine scroll + cold compressor housing
        $d = List.append($d, Canvas.circle(tx - tside * 7.0, ty + 3.0, 9.5, hot_glow, True))
        $d = List.append($d, Canvas.circle(tx, ty, 13.0, Color.rgb(42, 58, 86), True))
        $d = List.append($d, Canvas.circle(tx, ty, 13.0, col_silver, False))
        $d = List.append($d, Canvas.circle(tx, ty, 9.5, col_bore, True))
        for bi in [0.0, 60.0, 120.0, 180.0, 240.0, 300.0] {
            br = deg_to_rad(m.turbo_angle * tside + bi)
            $d = List.append($d, Canvas.line(tx, ty, tx + br.cos() * 8.0, ty + br.sin() * 8.0, 1.5, if m.boost > 0.3 { col_cyan } else { col_silver }))
        }
        $d = List.append($d, Canvas.circle(tx, ty, 2.2, col_gold, True))

        # Pressurized Twin Charge Pipe -> Center Bugatti W12 Intercooler Plenum!
        pipe_x0 = tx - tside * 12.0
        pipe_x1 = cx + tside * 37.0
        $d = List.append($d, Canvas.line(pipe_x0, 55.0, pipe_x1, 55.0, 4.5, charge_col))
        $d = List.append($d, Canvas.line(pipe_x0, 55.0, pipe_x1, 55.0, 1.5, if m.boost > 0.25 { col_spark } else { col_silver }))

        # Dual Blow-Off Valves (BOV) with animated PSSHH steam puffs!
        bx = (pipe_x0 + pipe_x1) * 0.5
        $d = List.append($d, Canvas.rect(bx - 4.0, 47.0, 8.0, 6.0, Color.rgb(196, 36, 72)))
        if m.bov > 0.08 {
            p_off = (1.0 - m.bov) * 8.0
            $d = List.append($d, Canvas.circle(bx, 45.0 - p_off * 0.3, 2.2 + m.bov * 2.0, col_cyan, True))
            $d = List.append($d, Canvas.circle(bx + tside * 4.0, 43.0 - p_off * 0.3, 1.8 + m.bov * 1.5, col_white, True))
        }
    }
    if m.bov > 0.08 {
        $d = List.append($d, Canvas.text("TWIN PSSHH!", cx, 39.0, col_spark, Center, 1))
    }

    # --- Central Bugatti Veyron W12 Intercooler Plenum (top center) ---
    $d = List.append($d, Canvas.rect(cx - 37.0, 46.0, 74.0, 18.0, Color.rgb(18, 42, 88)))
    $d = append_box_outline($d, cx - 37.0, 46.0, 74.0, 18.0, spec.accent)
    # Iconic Bugatti Red Oval Accent
    $d = List.append($d, Canvas.rect(cx - 33.0, 48.0, 66.0, 14.0, Color.rgb(174, 24, 52)))
    $d = append_box_outline($d, cx - 33.0, 48.0, 66.0, 14.0, col_white)
    $d = List.append($d, Canvas.text("VEYRON W12", cx, 52.0, col_white, Center, 1))

    # --- Heavy W12 Crankcase Housing ---
    $d = List.append($d, Canvas.circle(cx, cy, 24.0, col_block, True))
    $d = List.append($d, Canvas.circle(cx, cy, 24.0, col_steel_dark, False))

    # --- True 4-Bank "W" Architecture: 3 Staggered Depth Layers x 4 Banks = 12 Moving Pistons! ---
    # Outer-Left (-54 deg), Inner-Left (-20 deg), Inner-Right (+20 deg), Outer-Right (+54 deg)
    # Firing order 1-12-5-8-3-10-6-7-2-11-4-9 (even 60-degree intervals!)
    layers = [
        { oy: -16.0, o_ol: 300.0, o_il: 480.0, o_ir: 660.0, o_or: 120.0, bright: False },
        { oy: -8.0, o_ol: 180.0, o_il: 600.0, o_ir: 420.0, o_or: 540.0, bright: False },
        { oy: 0.0, o_ol: 0.0, o_il: 240.0, o_ir: 360.0, o_or: 60.0, bright: True },
    ]

    for ly in layers {
        bcy = cy + ly.oy
        sleeve_col = if ly.bright { col_bore } else { Color.rgb(12, 15, 22) }
        wall_col = if ly.bright { col_silver } else { col_steel_dark }
        pist_col = if ly.bright { col_white } else { Color.rgb(138, 148, 166) }

        # 4 cylinder banks fanning out in unmistakable W geometry!
        banks = [
            { dx: -0.809, dy: -0.588, off: ly.o_ol, sign: -1.0, outer: True },
            { dx: -0.342, dy: -0.940, off: ly.o_il, sign: -1.0, outer: False },
            { dx: 0.342, dy: -0.940, off: ly.o_ir, sign: 1.0, outer: False },
            { dx: 0.809, dy: -0.588, off: ly.o_or, sign: 1.0, outer: True },
        ]
        for b in banks {
            cyl_deg = wrap_deg(m.vis_angle - b.off, 720.0)
            rad = deg_to_rad(cyl_deg)
            px = -b.dy
            py = b.dx

            top_r = if b.outer { 76.0 } else { 74.0 }
            x_bot = cx + b.dx * 22.0
            y_bot = bcy + b.dy * 22.0
            x_top = cx + b.dx * top_r
            y_top = bcy + b.dy * top_r

            $d = List.append($d, Canvas.line(x_bot, y_bot, x_top, y_top, 16.0, col_block))
            $d = List.append($d, Canvas.line(x_bot + b.dx * 2.0, y_bot + b.dy * 2.0, x_top - b.dx * 2.0, y_top - b.dy * 2.0, 11.0, sleeve_col))
            $d = List.append($d, Canvas.line(x_bot + px * 6.5, y_bot + py * 6.5, x_top + px * 6.5, y_top + py * 6.5, 1.2, wall_col))
            $d = List.append($d, Canvas.line(x_bot - px * 6.5, y_bot - py * 6.5, x_top - px * 6.5, y_top - py * 6.5, 1.2, wall_col))

            pist_r = 52.0 + rad.cos() * 9.5
            px_c = cx + b.dx * pist_r
            py_c = bcy + b.dy * pist_r

            if m.ignition_on {
                ch_r0 = pist_r + 5.0
                if ch_r0 < top_r - 2.0 {
                    $d = List.append($d, Canvas.line(cx + b.dx * ch_r0, bcy + b.dy * ch_r0, x_top - b.dx * 2.0, y_top - b.dy * 2.0, 9.5, stroke_color(cyl_deg)))
                }
                if is_sparking(cyl_deg) {
                    $d = List.append($d, Canvas.circle(x_top - b.dx * 3.0, y_top - b.dy * 3.0, 3.8, col_spark, True))
                }
            }

            pin_x = cx + rad.sin() * 8.0 * b.sign
            pin_y = bcy - rad.cos() * 8.0
            $d = List.append($d, Canvas.line(pin_x, pin_y, px_c, py_c, 2.2, wall_col))
            $d = List.append($d, Canvas.circle(pin_x, pin_y, 2.0, spec.accent, True))

            $d = List.append($d, Canvas.line(px_c - b.dx * 4.8, py_c - b.dy * 4.8, px_c + b.dx * 4.8, py_c + b.dy * 4.8, 9.5, pist_col))
            $d = List.append($d, Canvas.circle(px_c, py_c, 1.5, col_block, True))

            cap_col =
                if ly.bright {
                    if b.outer { spec.accent } else { col_silver }
                } else {
                    spec.accent_dark
                }
            $d = List.append($d, Canvas.line(x_top + px * 8.5, y_top + py * 8.5, x_top - px * 8.5, y_top - py * 8.5, 5.0, cap_col))
        }
    }

    # Central Forged W12 Crankshaft Hub (6-spoke star!)
    $d = List.append($d, Canvas.circle(cx, cy, 13.0, Color.rgb(24, 34, 54), True))
    $d = List.append($d, Canvas.circle(cx, cy, 13.0, spec.accent, False))
    for sa in [0.0, 60.0, 120.0] {
        sr = deg_to_rad(m.vis_angle + sa)
        $d = List.append($d, Canvas.line(cx - sr.cos() * 10.0, cy - sr.sin() * 10.0, cx + sr.cos() * 10.0, cy + sr.sin() * 10.0, 1.5, col_silver))
    }
    $d = List.append($d, Canvas.circle(cx, cy, 3.5, spec.accent, True))
    $d
}

# ==============================================================================
# DEPICTION 5: 2026 F1 SPEC 1.6L 90-DEGREE V6 SINGLE-TURBO + 350KW MGU-K HYBRID
# ==============================================================================

render_f1_cutaway : List(Canvas.Draw), Model, EngineSpec -> List(Canvas.Draw)
render_f1_cutaway = |acc0, m, spec| {
    var $d = acc0
    cx = 122.0
    cy = 152.0
    deploying = m.ignition_on and m.throttle > 0.35 and m.ers > 0.06
    harvesting = m.ignition_on and m.throttle < 0.15 and m.rpm > spec.idle_rpm + 600.0

    # --- Carbon-Fiber Overhead Airbox / Periscope Scoop (top center) ---
    $d = List.append($d, Canvas.rect(cx - 24.0, 42.0, 48.0, 14.0, Color.rgb(24, 28, 36)))
    $d = append_box_outline($d, cx - 24.0, 42.0, 48.0, 14.0, spec.accent)
    $d = List.append($d, Canvas.rect(cx - 22.0, 43.0, 44.0, 2.0, col_red))
    $d = List.append($d, Canvas.text("F1 2026", cx, 47.0, col_white, Center, 1))

    # --- Glowing Titanium 3-into-1 Exhaust Headers sweeping into Central Split-Turbo! ---
    hot_exh =
        if m.flame_flash > 0.25 {
            col_spark
        } else if m.boost > 0.55 {
            col_orange
        } else if m.boost > 0.20 {
            Color.rgb(212, 114, 58)
        } else {
            Color.rgb(120, 88, 76)
        }
    for hy in [-16.0, -8.0, 0.0] {
        $d = List.append($d, Canvas.line(cx - 46.0, 112.0 + hy, cx - 18.0, 82.0, 2.0, hot_exh))
        $d = List.append($d, Canvas.line(cx + 46.0, 112.0 + hy, cx + 18.0, 82.0, 2.0, hot_exh))
    }

    # --- Compact Low-Slung 90-Degree F1 V6 Block (3 staggered short-stroke cylinders per bank!) ---
    $d = List.append($d, Canvas.circle(cx, cy, 21.0, Color.rgb(28, 32, 42), True))
    $d = List.append($d, Canvas.circle(cx, cy, 21.0, col_steel_dark, False))

    # Firing order 1-4-2-5-3-6 (even 120 deg spacing)
    layers = [
        { oy: -16.0, off_l: 600.0, off_r: 480.0, lbl_l: "6", lbl_r: "3", bright: False },
        { oy: -8.0, off_l: 360.0, off_r: 240.0, lbl_l: "5", lbl_r: "2", bright: False },
        { oy: 0.0, off_l: 120.0, off_r: 0.0, lbl_l: "4", lbl_r: "1", bright: True },
    ]

    for ly in layers {
        bcy = cy + ly.oy
        sleeve_col = if ly.bright { col_bore } else { Color.rgb(12, 15, 22) }
        wall_col = if ly.bright { col_silver } else { col_steel_dark }
        pist_col = if ly.bright { col_white } else { Color.rgb(142, 152, 168) }

        # Ultra-compact 90-degree F1 V6 (-45 deg / +45 deg)
        bank_pair = [
            { dx: -0.707, dy: -0.707, off: ly.off_l, lbl: ly.lbl_l, sign: -1.0 },
            { dx: 0.707, dy: -0.707, off: ly.off_r, lbl: ly.lbl_r, sign: 1.0 },
        ]
        for b in bank_pair {
            cyl_deg = wrap_deg(m.vis_angle - b.off, 720.0)
            rad = deg_to_rad(cyl_deg)
            px = -b.dy
            py = b.dx

            x_bot = cx + b.dx * 21.0
            y_bot = bcy + b.dy * 21.0
            x_top = cx + b.dx * 68.0
            y_top = bcy + b.dy * 68.0

            $d = List.append($d, Canvas.line(x_bot, y_bot, x_top, y_top, 18.0, Color.rgb(30, 35, 46)))
            $d = List.append($d, Canvas.line(x_bot + b.dx * 2.0, y_bot + b.dy * 2.0, x_top - b.dx * 2.0, y_top - b.dy * 2.0, 12.0, sleeve_col))
            $d = List.append($d, Canvas.line(x_bot + px * 7.0, y_bot + py * 7.0, x_top + px * 7.0, y_top + py * 7.0, 1.5, wall_col))
            $d = List.append($d, Canvas.line(x_bot - px * 7.0, y_bot - py * 7.0, x_top - px * 7.0, y_top - py * 7.0, 1.5, wall_col))

            # Short-stroke ultra-high-RPM F1 piston!
            pist_r = 50.0 + rad.cos() * 8.5
            px_c = cx + b.dx * pist_r
            py_c = bcy + b.dy * pist_r

            if m.ignition_on {
                ch_r0 = pist_r + 5.0
                if ch_r0 < 66.0 {
                    $d = List.append($d, Canvas.line(cx + b.dx * ch_r0, bcy + b.dy * ch_r0, x_top - b.dx * 2.0, y_top - b.dy * 2.0, 10.0, stroke_color(cyl_deg)))
                }
                if is_sparking(cyl_deg) {
                    $d = List.append($d, Canvas.circle(x_top - b.dx * 3.0, y_top - b.dy * 3.0, 4.0, col_spark, True))
                }
            }

            pin_x = cx + rad.sin() * 7.0 * b.sign
            pin_y = bcy - rad.cos() * 7.0
            $d = List.append($d, Canvas.line(pin_x, pin_y, px_c, py_c, 2.5, wall_col))
            $d = List.append($d, Canvas.circle(pin_x, pin_y, 2.0, spec.accent, True))

            $d = List.append($d, Canvas.line(px_c - b.dx * 4.5, py_c - b.dy * 4.5, px_c + b.dx * 4.5, py_c + b.dy * 4.5, 10.0, pist_col))
            $d = List.append($d, Canvas.circle(px_c, py_c, 1.5, col_block, True))

            # Carbon + Emerald F1 Valve Cover Cap
            $d = List.append($d, Canvas.line(x_top + px * 9.0, y_top + py * 9.0, x_top - px * 9.0, y_top - py * 9.0, 5.0, if ly.bright { spec.accent } else { spec.accent_dark }))
            if ly.bright {
                $d = List.append($d, Canvas.text(b.lbl, x_top + b.sign * 12.0, y_top - 4.0, col_white, Center, 1))
            }
        }
    }

    # --- Central V-Valley Single Turbocharger (2026 Spec: No MGU-H, pure high-RPM turbo!) ---
    tx = cx
    ty = 78.0
    $d = List.append($d, Canvas.circle(tx, ty, 13.0, hot_exh, True))
    $d = List.append($d, Canvas.circle(tx, ty, 10.5, Color.rgb(34, 42, 54), True))
    $d = List.append($d, Canvas.circle(tx, ty, 10.5, col_silver, False))
    for bi in [0.0, 60.0, 120.0, 180.0, 240.0, 300.0] {
        br = deg_to_rad(m.turbo_angle + bi)
        $d = List.append($d, Canvas.line(tx, ty, tx + br.cos() * 8.0, ty + br.sin() * 8.0, 1.5, if m.boost > 0.3 { spec.accent } else { col_silver }))
    }
    $d = List.append($d, Canvas.circle(tx, ty, 2.5, col_spark, True))

    # --- Left Flank: ERS High-Voltage Battery Pack (350kW Hybrid!) ---
    ex = 16.0
    ey = 140.0
    ers_col = if harvesting { col_gold } else { spec.accent }
    $d = List.append($d, Canvas.rect(ex, ey, 40.0, 34.0, Color.rgb(16, 22, 30)))
    $d = append_box_outline($d, ex, ey, 40.0, 34.0, ers_col)
    $d = List.append($d, Canvas.text("ERS HV", ex + 20.0, ey + 3.0, ers_col, Center, 1))
    # 5 segmented HV battery cells
    for ci in [0.I32, 1, 2, 3, 4] {
        lit_c = m.ers >= (ci.to_f32() + 0.5) / 5.0
        $d = List.append($d, Canvas.rect(ex + 4.0 + ci.to_f32() * 6.5, ey + 14.0, 5.0, 14.0, if lit_c { ers_col } else { Color.rgb(32, 38, 48) }))
    }
    # HV Bus Cable (Battery -> Crank/MGU-K) with live animated Deploy / Harvest pulse!
    $d = List.append($d, Canvas.line(ex + 40.0, ey + 20.0, cx - 18.0, cy + 8.0, 2.5, if deploying or harvesting { ers_col } else { col_steel_dark }))
    $d = List.append($d, Canvas.line(cx + 18.0, cy + 8.0, 188.0, ey + 20.0, 2.5, if deploying or harvesting { ers_col } else { col_steel_dark }))
    if deploying or harvesting {
        u = wrap_deg(m.vis_angle * 1.5, 360.0) / 360.0
        dir_u = if deploying { u } else { 1.0 - u }
        $d = List.append($d, Canvas.circle(56.0 + dir_u * 48.0, 160.0, 2.5, col_spark, True))
        $d = List.append($d, Canvas.circle(140.0 + dir_u * 48.0, 160.0, 2.5, col_spark, True))
    }

    # --- Right Flank: Spinning 350kW MGU-K Electric Motor ---
    mx = 207.0
    my = 157.0
    $d = List.append($d, Canvas.circle(mx, my, 17.0, Color.rgb(16, 24, 32), True))
    $d = List.append($d, Canvas.circle(mx, my, 17.0, ers_col, False))
    $d = List.append($d, Canvas.circle(mx, my, 12.0, Color.rgb(24, 34, 46), True))
    for pi_ang in [0.0, 90.0, 180.0, 270.0] {
        r2 = deg_to_rad(m.vis_angle * 1.5 + pi_ang)
        $d = List.append($d, Canvas.line(mx, my, mx + r2.cos() * 10.0, my + r2.sin() * 10.0, 2.0, ers_col))
    }
    $d = List.append($d, Canvas.circle(mx, my, 3.0, col_white, True))
    $d = List.append($d, Canvas.text("MGU-K", mx, 178.0, ers_col, Center, 1))
    $d = List.append($d, Canvas.text(if deploying { "DEPLOY!" } else if harvesting { "HARVEST" } else { "350KW" }, ex + 20.0, 178.0, ers_col, Center, 1))

    # Central Titanium Crank Hub
    cr = deg_to_rad(m.vis_angle)
    $d = List.append($d, Canvas.circle(cx, cy, 11.0, Color.rgb(34, 40, 52), True))
    $d = List.append($d, Canvas.circle(cx, cy, 11.0, spec.accent, False))
    $d = List.append($d, Canvas.line(cx - cr.cos() * 8.0, cy - cr.sin() * 8.0, cx + cr.cos() * 8.0, cy + cr.sin() * 8.0, 2.0, col_white))
    $d = List.append($d, Canvas.circle(cx, cy, 3.0, spec.accent, True))
    $d
}

# ==============================================================================
# CYLINDER FIRING ORDER LED STRIP (Bottom of Cutaway Panel)
# ==============================================================================

render_firing_strip : List(Canvas.Draw), Model, EngineSpec -> List(Canvas.Draw)
render_firing_strip = |acc0, m, spec| {
    var $d = acc0
    y = 199.0

    # Compact 4-stroke color key on left
    $d = List.append($d, Canvas.rect(11.0, y + 2.0, 5.0, 6.0, Color.rgb(36, 152, 206)))
    $d = List.append($d, Canvas.text("IN", 18.0, y + 2.0, col_steel, Left, 1))
    $d = List.append($d, Canvas.rect(33.0, y + 2.0, 5.0, 6.0, Color.rgb(74, 122, 232)))
    $d = List.append($d, Canvas.text("CM", 40.0, y + 2.0, col_steel, Left, 1))
    $d = List.append($d, Canvas.rect(56.0, y + 2.0, 5.0, 6.0, col_orange))
    $d = List.append($d, Canvas.text("PW", 63.0, y + 2.0, col_steel, Left, 1))
    $d = List.append($d, Canvas.rect(79.0, y + 2.0, 5.0, 6.0, Color.rgb(152, 46, 60)))
    $d = List.append($d, Canvas.text("EX", 86.0, y + 2.0, col_steel, Left, 1))

    # Cylinder LED boxes on right showing live firing order!
    cyl_list =
        match m.engine {
            I4 => [
                { lbl: "1", off: 0.0 },
                { lbl: "3", off: 180.0 },
                { lbl: "4", off: 360.0 },
                { lbl: "2", off: 540.0 },
            ]
            Boxer => [
                { lbl: "1", off: 0.0 },
                { lbl: "3", off: 180.0 },
                { lbl: "2", off: 360.0 },
                { lbl: "4", off: 540.0 },
            ]
            V6 => [
                { lbl: "1", off: 0.0 },
                { lbl: "2", off: 120.0 },
                { lbl: "3", off: 240.0 },
                { lbl: "4", off: 360.0 },
                { lbl: "5", off: 480.0 },
                { lbl: "6", off: 600.0 },
            ]
            V8 => [
                { lbl: "1", off: 0.0 },
                { lbl: "8", off: 90.0 },
                { lbl: "4", off: 180.0 },
                { lbl: "3", off: 270.0 },
                { lbl: "6", off: 360.0 },
                { lbl: "5", off: 450.0 },
                { lbl: "7", off: 540.0 },
                { lbl: "2", off: 630.0 },
            ]
            V10SC => [
                { lbl: "1", off: 0.0 },
                { lbl: "6", off: 72.0 },
                { lbl: "5", off: 144.0 },
                { lbl: "10", off: 216.0 },
                { lbl: "2", off: 288.0 },
                { lbl: "7", off: 360.0 },
                { lbl: "3", off: 432.0 },
                { lbl: "8", off: 504.0 },
                { lbl: "4", off: 576.0 },
                { lbl: "9", off: 648.0 },
            ]
            W12 => [
                { lbl: "1", off: 0.0 },
                { lbl: "12", off: 60.0 },
                { lbl: "5", off: 120.0 },
                { lbl: "8", off: 180.0 },
                { lbl: "3", off: 240.0 },
                { lbl: "10", off: 300.0 },
                { lbl: "6", off: 360.0 },
                { lbl: "7", off: 420.0 },
                { lbl: "2", off: 480.0 },
                { lbl: "11", off: 540.0 },
                { lbl: "4", off: 600.0 },
                { lbl: "9", off: 660.0 },
            ]
            F1 => [
                { lbl: "1", off: 0.0 },
                { lbl: "4", off: 120.0 },
                { lbl: "2", off: 240.0 },
                { lbl: "5", off: 360.0 },
                { lbl: "3", off: 480.0 },
                { lbl: "6", off: 600.0 },
            ]
        }

    count_u = List.len(cyl_list)
    if count_u > 8 {
        # Compact 2-row LED matrix for V10 (2x5) and W12 (2x6) so 2-digit cylinder numbers stay crisp!
        cols = if count_u > 10 { 6.0 } else { 5.0 }
        box_w = if count_u > 10 { 18.0 } else { 22.0 }
        gap = 2.0
        row_w = cols * box_w + (cols - 1.0) * gap
        start_x = 233.0 - row_w
        var $idx = 0.0
        for c in cyl_list {
            row = if $idx >= cols { 1.0 } else { 0.0 }
            col = if $idx >= cols { $idx - cols } else { $idx }
            bx = start_x + col * (box_w + gap)
            by = 193.0 + row * 10.0
            lit = m.ignition_on and is_firing_led(m.vis_angle - c.off)
            bg = if lit { spec.accent } else { Color.rgb(22, 26, 36) }
            fg = if lit { Color.ink } else { col_steel }
            $d = List.append($d, Canvas.rect(bx, by, box_w, 9.0, bg))
            $d = List.append($d, Canvas.text(c.lbl, bx + box_w * 0.5, by + 1.0, fg, Center, 1))
            $idx = $idx + 1.0
        }
    } else {
        count = count_u.to_f32()
        box_w = if count > 6.5 { 13.0 } else if count > 4.5 { 16.0 } else { 20.0 }
        gap = 2.0
        total_w = count * box_w + (count - 1.0) * gap
        start_x = 233.0 - total_w

        var $idx = 0.0
        for c in cyl_list {
            bx = start_x + $idx * (box_w + gap)
            lit = m.ignition_on and is_firing_led(m.vis_angle - c.off)
            bg = if lit { spec.accent } else { Color.rgb(22, 26, 36) }
            fg = if lit { Color.ink } else { col_steel }
            $d = List.append($d, Canvas.rect(bx, y, box_w, 10.0, bg))
            $d = List.append($d, Canvas.text(c.lbl, bx + box_w * 0.5, y + 2.0, fg, Center, 1))
            $idx = $idx + 1.0
        }
    }
    $d
}

# ==============================================================================
# RIGHT PANEL: SPORT TACHOMETER, ENGINE-SPECIFIC GAUGE, THROTTLE & GEARBOX
# ==============================================================================

render_instrument_cluster : List(Canvas.Draw), Palette, Model, EngineSpec -> List(Canvas.Draw)
render_instrument_cluster = |acc0, pal, m, spec| {
    var $d = acc0
    px = 244.0
    pw = 134.0

    # Outer cluster panel
    $d = List.append($d, Canvas.rect(px, 25.0, pw, 189.0, pal.panel_bg))
    $d = append_box_outline($d, px, 25.0, pw, 189.0, pal.panel_border)

    # 1. Shift Light LEDs (7 LEDs across top of tach; F1 uses iconic green->red->blue/purple LEDs!)
    rpm_ratio = clamp_f32(0.0, 1.05, m.rpm / spec.redline_rpm)
    for li in [0.I32, 1, 2, 3, 4, 5, 6] {
        lx = 266.0 + li.to_f32() * 15.0
        ly = 32.0
        thresh = 0.62 + li.to_f32() * 0.058
        lit = m.ignition_on and rpm_ratio >= thresh
        led_col =
            if !lit {
                Color.rgb(30, 34, 46)
            } else if spec.has_ers {
                if li < 2 {
                    col_green
                } else if li < 5 {
                    col_red
                } else {
                    Color.rgb(142, 118, 255)
                }
            } else if li < 2 {
                col_green
            } else if li < 5 {
                col_gold
            } else {
                col_red
            }
        $d = List.append($d, Canvas.circle(lx, ly, 3.0, led_col, True))
    }

    # 2. Analog Sweeping Tachometer (cx=311, cy=82, r=41; adaptive 0..9k street OR 0..15k F1!)
    tcx = 311.0
    tcy = 82.0
    tr = 41.0
    $d = List.append($d, Canvas.circle(tcx, tcy, tr, Color.rgb(16, 19, 28), True))
    $d = List.append($d, Canvas.circle(tcx, tcy, tr, if m.limiter { col_red } else { col_steel_dark }, False))
    $d = List.append($d, Canvas.circle(tcx, tcy, tr - 2.0, Color.rgb(34, 39, 52), False))

    if spec.tach_max > 10000.0 {
        # F1 0..15 (x1000 RPM) dial
        for k in [0.I32, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10] {
            kf = k.to_f32()
            rpm_mark = kf * 1500.0
            ang = deg_to_rad(-215.0 + (kf / 10.0) * 250.0)
            is_red = rpm_mark >= 13500.0
            t_col = if is_red { col_red } else { col_silver }
            x1 = tcx + ang.cos() * (tr - 8.0)
            y1 = tcy + ang.sin() * (tr - 8.0)
            x2 = tcx + ang.cos() * (tr - 2.0)
            y2 = tcy + ang.sin() * (tr - 2.0)
            $d = List.append($d, Canvas.line(x1, y1, x2, y2, if is_red { 2.0 } else { 1.5 }, t_col))
            if k % 2 == 0 {
                lx = tcx + ang.cos() * (tr - 14.0)
                ly = tcy + ang.sin() * (tr - 14.0) - 3.0
                $d = List.append($d, Canvas.text(I32.to_str((k * 3) // 2), lx, ly, t_col, Center, 1))
            }
        }
    } else {
        # Street 0..9 (x1000 RPM) dial
        for k in [0.I32, 1, 2, 3, 4, 5, 6, 7, 8, 9] {
            kf = k.to_f32()
            ang = deg_to_rad(-215.0 + (kf / 9.0) * 250.0)
            is_red = kf * 1000.0 >= spec.redline_rpm - 200.0
            t_col = if is_red { col_red } else { col_silver }
            x1 = tcx + ang.cos() * (tr - 8.0)
            y1 = tcy + ang.sin() * (tr - 8.0)
            x2 = tcx + ang.cos() * (tr - 2.0)
            y2 = tcy + ang.sin() * (tr - 2.0)
            $d = List.append($d, Canvas.line(x1, y1, x2, y2, if is_red { 2.0 } else { 1.5 }, t_col))
            if k % 2 == 0 or k == 9 {
                lx = tcx + ang.cos() * (tr - 14.0)
                ly = tcy + ang.sin() * (tr - 14.0) - 3.0
                $d = List.append($d, Canvas.text(I32.to_str(k), lx, ly, t_col, Center, 1))
            }
        }
    }

    # Sweeping Needle
    needle_frac = clamp_f32(0.0, 1.0, m.rpm / spec.tach_max)
    n_ang = deg_to_rad(-215.0 + needle_frac * 250.0)
    nx = tcx + n_ang.cos() * (tr - 7.0)
    ny = tcy + n_ang.sin() * (tr - 7.0)
    bx = tcx - n_ang.cos() * 7.0
    by = tcy - n_ang.sin() * 7.0
    $d = List.append($d, Canvas.line(bx, by, nx, ny, 2.5, if m.limiter { col_spark } else { col_red }))
    $d = List.append($d, Canvas.circle(tcx, tcy, 4.5, col_silver, True))
    $d = List.append($d, Canvas.circle(tcx, tcy, 2.0, col_block, True))

    # Digital RPM Readout right below hub
    rpm_int = round_i32(m.rpm)
    $d = List.append($d, Canvas.rect(281.0, 106.0, 60.0, 14.0, Color.rgb(10, 12, 18)))
    $d = append_box_outline($d, 281.0, 106.0, 60.0, 14.0, if m.limiter { col_red } else { pal.panel_border })
    $d = List.append($d, Canvas.text("${I32.to_str(rpm_int)} RPM", 311.0, 110.0, if m.limiter { col_red } else { col_white }, Center, 1))

    # 3. Engine-Specific Telemetry Gauge (y = 128..162)
    $d = List.append($d, Canvas.rect(250.0, 128.0, 122.0, 34.0, pal.sub_bg))
    $d = append_box_outline($d, 250.0, 128.0, 122.0, 34.0, pal.panel_border)

    if spec.has_ers {
        # 2026 F1: 350kW MGU-K Hybrid ERS Battery & Deploy/Harvest Gauge!
        ers_pct = round_i32(m.ers * 100.0)
        deploying = m.ignition_on and m.throttle > 0.35 and m.ers > 0.06
        harvesting = m.ignition_on and m.throttle < 0.15 and m.rpm > spec.idle_rpm + 600.0
        status_s =
            if deploying {
                "DEPLOY 350KW"
            } else if harvesting {
                "HARVEST!"
            } else {
                "ERS ${I32.to_str(ers_pct)}%"
            }
        bar_col = if harvesting { col_gold } else { spec.accent }
        $d = List.append($d, Canvas.text("MGU-K", 256.0, 132.0, pal.text_muted, Left, 1))
        $d = List.append($d, Canvas.text(status_s, 366.0, 132.0, bar_col, Right, 1))
        $d = List.append($d, Canvas.rect(256.0, 145.0, 110.0, 10.0, col_bore))
        efill = clamp_f32(0.0, 110.0, m.ers * 110.0)
        if efill > 0.5 {
            $d = List.append($d, Canvas.rect(256.0, 145.0, efill, 10.0, bar_col))
        }
        $d = append_box_outline($d, 256.0, 145.0, 110.0, 10.0, col_steel_dark)
    } else if spec.has_supercharger {
        # V10 + Supercharger: zero-lag belt-driven blower PSI gauge (-6..+18 PSI)!
        psi = if m.ignition_on { -6.0 + m.boost * 24.0 } else { 0.0 }
        psi_i = round_i32(psi)
        psi_str = if psi_i >= 0 { "+${I32.to_str(psi_i)} PSI" } else { "${I32.to_str(psi_i)} PSI" }
        $d = List.append($d, Canvas.text("S/C BOOST", 256.0, 132.0, pal.text_muted, Left, 1))
        if m.ignition_on and m.boost < 0.05 {
            $d = List.append($d, Canvas.text("BYPASS", 366.0, 132.0, col_silver, Right, 1))
        } else {
            $d = List.append($d, Canvas.text(psi_str, 366.0, 132.0, if psi > 10.0 { col_gold } else { spec.accent }, Right, 1))
        }
        $d = List.append($d, Canvas.rect(256.0, 145.0, 110.0, 10.0, col_bore))
        bfill = clamp_f32(0.0, 110.0, m.boost * 110.0)
        bcol = if m.boost > 0.78 { col_red } else if m.boost > 0.45 { col_gold } else { spec.accent }
        if bfill > 0.5 {
            $d = List.append($d, Canvas.rect(256.0, 145.0, bfill, 10.0, bcol))
        }
        $d = append_box_outline($d, 256.0, 145.0, 110.0, 10.0, col_steel_dark)
    } else if spec.has_turbo {
        # Boxer+Turbo (-8..+22 PSI) OR Veyron W12 Twin-Turbo (-6..+24 PSI) + BOV indicator!
        is_w12 = m.engine == W12
        psi = if m.ignition_on { (if is_w12 { -6.0 } else { -8.0 }) + m.boost * 30.0 } else { 0.0 }
        psi_i = round_i32(psi)
        psi_str = if psi_i >= 0 { "+${I32.to_str(psi_i)} PSI" } else { "${I32.to_str(psi_i)} PSI" }
        gauge_lbl = if is_w12 { "TWIN TURBO" } else { "BOOST" }
        $d = List.append($d, Canvas.text(gauge_lbl, 256.0, 132.0, pal.text_muted, Left, 1))
        if m.bov > 0.12 {
            $d = List.append($d, Canvas.text("BOV VENT!", 366.0, 132.0, col_cyan, Right, 1))
        } else {
            $d = List.append($d, Canvas.text(psi_str, 366.0, 132.0, if psi > 12.0 { col_gold } else if is_w12 { spec.accent } else { col_cyan }, Right, 1))
        }
        # Bar
        $d = List.append($d, Canvas.rect(256.0, 145.0, 110.0, 10.0, col_bore))
        bfill = clamp_f32(0.0, 110.0, m.boost * 110.0)
        bcol = if m.boost > 0.78 { col_red } else if m.boost > 0.45 { col_gold } else if is_w12 { spec.accent } else { col_cyan }
        if bfill > 0.5 {
            $d = List.append($d, Canvas.rect(256.0, 145.0, bfill, 10.0, bcol))
        }
        $d = append_box_outline($d, 256.0, 145.0, 110.0, 10.0, col_steel_dark)
    } else if m.engine == I4 {
        # I4: DOHC VTEC Cam Lift meter
        vtec = m.rpm >= 5400.0 and m.ignition_on
        $d = List.append($d, Canvas.text("CAM LIFT", 256.0, 132.0, pal.text_muted, Left, 1))
        $d = List.append($d, Canvas.text(if vtec { "HIGH CAM!" } else { "LOW CAM" }, 366.0, 132.0, if vtec { col_cyan } else { col_silver }, Right, 1))
        $d = List.append($d, Canvas.rect(256.0, 145.0, 110.0, 10.0, col_bore))
        vfill = clamp_f32(0.0, 110.0, (m.rpm / spec.redline_rpm) * 110.0)
        $d = List.append($d, Canvas.rect(256.0, 145.0, vfill, 10.0, if vtec { col_cyan } else { Color.rgb(48, 128, 186) }))
        # Crossover marker at 5400 RPM
        vx = 256.0 + (5400.0 / spec.redline_rpm) * 110.0
        $d = List.append($d, Canvas.rect(vx, 143.0, 2.0, 14.0, col_spark))
        $d = append_box_outline($d, 256.0, 145.0, 110.0, 10.0, col_steel_dark)
    } else if m.engine == V6 {
        # V6: Harmonic Output & HP curve
        hp_now = round_i32(spec.peak_hp * clamp_f32(0.0, 1.0, (m.rpm / spec.redline_rpm) * (0.28 + 0.72 * m.throttle)))
        $d = List.append($d, Canvas.text("HARMONIC", 256.0, 132.0, pal.text_muted, Left, 1))
        $d = List.append($d, Canvas.text("${I32.to_str(hp_now)} HP", 366.0, 132.0, spec.accent, Right, 1))
        $d = List.append($d, Canvas.rect(256.0, 145.0, 110.0, 10.0, col_bore))
        hfill = clamp_f32(0.0, 110.0, (hp_now.to_f32() / spec.peak_hp) * 110.0)
        if hfill > 0.5 {
            $d = List.append($d, Canvas.rect(256.0, 145.0, hfill, 10.0, spec.accent))
        }
        $d = append_box_outline($d, 256.0, 145.0, 110.0, 10.0, col_steel_dark)
    } else {
        # V8: Cross-Plane Muscle Torque meter
        tq_curve = clamp_f32(0.25, 1.0, 0.55 + (m.rpm / spec.redline_rpm) * 0.65)
        tq_now = if m.ignition_on { round_i32(spec.peak_tq * tq_curve * (0.18 + 0.82 * m.throttle)) } else { 0 }
        $d = List.append($d, Canvas.text("TORQUE", 256.0, 132.0, pal.text_muted, Left, 1))
        $d = List.append($d, Canvas.text("${I32.to_str(tq_now)} LB-FT", 366.0, 132.0, spec.accent, Right, 1))
        $d = List.append($d, Canvas.rect(256.0, 145.0, 110.0, 10.0, col_bore))
        tfill = clamp_f32(0.0, 110.0, (tq_now.to_f32() / spec.peak_tq) * 110.0)
        if tfill > 0.5 {
            $d = List.append($d, Canvas.rect(256.0, 145.0, tfill, 10.0, if m.throttle > 0.75 { col_orange } else { col_gold }))
        }
        $d = append_box_outline($d, 256.0, 145.0, 110.0, 10.0, col_steel_dark)
    }

    # 4. Throttle Pedal & 6-Speed Gearbox Strip (y = 166..209)
    $d = List.append($d, Canvas.rect(250.0, 166.0, 122.0, 43.0, pal.sub_bg))
    $d = append_box_outline($d, 250.0, 166.0, 122.0, 43.0, pal.panel_border)

    # Throttle Bar
    thr_pct = round_i32(m.throttle * 100.0)
    $d = List.append($d, Canvas.text("GAS", 256.0, 171.0, pal.text_muted, Left, 1))
    $d = List.append($d, Canvas.rect(278.0, 171.0, 62.0, 7.0, col_bore))
    tbar = clamp_f32(0.0, 62.0, m.throttle * 62.0)
    if tbar > 0.5 {
        $d = List.append($d, Canvas.rect(278.0, 171.0, tbar, 7.0, if m.throttle > 0.85 { col_red } else if m.throttle > 0.45 { col_gold } else { col_green }))
    }
    $d = append_box_outline($d, 278.0, 171.0, 62.0, 7.0, col_steel_dark)
    $d = List.append($d, Canvas.text("${I32.to_str(thr_pct)}%", 367.0, 171.0, col_white, Right, 1))

    # Gear Badge + Speed Readout
    gear_str = if m.gear == 0 { "N" } else { I32.to_str(m.gear) }
    gear_col = if m.gear == 0 { col_cyan } else { spec.accent }
    $d = List.append($d, Canvas.rect(256.0, 183.0, 24.0, 21.0, Color.rgb(12, 15, 22)))
    $d = append_box_outline($d, 256.0, 183.0, 24.0, 21.0, gear_col)
    $d = List.append($d, Canvas.text(gear_str, 268.0, 187.0, gear_col, Center, 2))

    mph_i = round_i32(m.speed_mph)
    mode_lbl = if m.gear == 0 { "FREE REV" } else { "GEAR ${I32.to_str(m.gear)}/${I32.to_str(spec.max_gears)}" }
    $d = List.append($d, Canvas.text(mode_lbl, 286.0, 185.0, pal.text_muted, Left, 1))
    $d = List.append($d, Canvas.text("${I32.to_str(mph_i)} MPH", 367.0, 196.0, col_white, Right, 1))
    $d
}

# ==============================================================================
# HEADER, FOOTER & MAIN RENDER
# ==============================================================================

append_btn_prompt : List(Canvas.Draw), F32, F32, Str, U32, Str -> List(Canvas.Draw)
append_btn_prompt = |acc, x, y, letter, letter_col, label| {
    a1 = List.append(acc, Canvas.rect(x + 1.0, y + 1.0, 9.0, 9.0, col_btn_border))
    a2 = List.append(a1, Canvas.rect(x, y + 2.0, 11.0, 7.0, col_btn_border))
    a3 = List.append(a2, Canvas.rect(x + 1.0, y + 2.0, 9.0, 7.0, col_btn_bg))
    a4 = List.append(a3, Canvas.text(letter, x + 3.0, y + 2.0, letter_col, Left, 1))
    List.append(a4, Canvas.text(label, x + 14.0, y + 2.0, col_btn_label, Left, 1))
}

render : Model -> List(Canvas.Draw)
render = |m| {
    pal = palette_for(m.theme)
    spec = engine_spec(m.engine)

    var $d = [
        Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.bg),
        Canvas.rect(0.0, 0.0, 384.0, 21.0, pal.header_bg),
        Canvas.rect(0.0, 21.0, 384.0, 1.0, pal.header_line),
        Canvas.text("ENGINE LAB", 4.0, 7.0, col_white, Left, 1),
    ]

    # Top Engine Selector Tabs: [I4] [BOXER+T] [V6] [V8] [V10+SC] [W12 TT] [F1 V6T]
    tabs = [
        { id: I4, x: 66.0, w: 19.0 },
        { id: Boxer, x: 87.0, w: 49.0 },
        { id: V6, x: 138.0, w: 19.0 },
        { id: V8, x: 159.0, w: 19.0 },
        { id: V10SC, x: 180.0, w: 43.0 },
        { id: W12, x: 225.0, w: 43.0 },
        { id: F1, x: 270.0, w: 43.0 },
    ]
    for tb in tabs {
        ts = engine_spec(tb.id)
        active = tb.id == m.engine
        tbg = if active { ts.accent_dark } else { Color.rgb(16, 18, 28) }
        tbdr = if active { ts.accent } else { pal.panel_border }
        tfg = if active { col_white } else { pal.text_muted }
        $d = List.append($d, Canvas.rect(tb.x, 3.0, tb.w, 15.0, tbg))
        $d = List.append($d, Canvas.text(ts.tab, tb.x + tb.w * 0.5, 7.0, tfg, Center, 1))
        $d = append_box_outline($d, tb.x, 3.0, tb.w, 15.0, tbdr)
    }

    # Right Header Status Pill (LIVE / CRANK / IGN OFF / MUTED)
    status_txt =
        if !m.sound_on {
            "MUTED"
        } else if m.crank_timer > 0.0 {
            "CRANK!"
        } else if !m.ignition_on {
            "IGN OFF"
        } else if m.dyno_on {
            "DYNO ON"
        } else {
            "LIVE"
        }
    status_dot =
        if !m.sound_on {
            col_red
        } else if m.crank_timer > 0.0 {
            col_gold
        } else if !m.ignition_on {
            col_steel
        } else if m.dyno_on {
            col_cyan
        } else {
            col_green
        }
    status_bg =
        if !m.sound_on {
            Color.rgb(54, 18, 24)
        } else if !m.ignition_on and m.crank_timer <= 0.0 {
            Color.rgb(24, 26, 36)
        } else {
            Color.rgb(14, 46, 34)
        }
    $d = List.append($d, Canvas.rect(317.0, 3.0, 63.0, 15.0, status_bg))
    $d = List.append($d, Canvas.circle(324.0, 10.0, 3.0, status_dot, True))
    $d = List.append($d, Canvas.text(status_txt, 353.0, 7.0, col_white, Center, 1))
    $d = append_box_outline($d, 317.0, 3.0, 63.0, 15.0, status_dot)

    # Left Panel: Animated Mechanical Cutaway Frame
    $d = List.append($d, Canvas.rect(6.0, 25.0, 232.0, 189.0, pal.panel_bg))
    $d = List.append($d, Canvas.rect(7.0, 26.0, 230.0, 12.0, pal.header_bg))
    $d = List.append($d, Canvas.text(spec.header, 12.0, 29.0, spec.accent, Left, 1))
    if m.slow_mo {
        $d = List.append($d, Canvas.text("0.2X SLOW", 232.0, 29.0, col_gold, Right, 1))
    } else {
        $d = List.append($d, Canvas.text(spec.firing_order, 232.0, 29.0, pal.text_muted, Right, 1))
    }
    $d = append_box_outline($d, 6.0, 25.0, 232.0, 189.0, pal.panel_border)

    # Render Active Engine Cutaway!
    $d =
        match m.engine {
            I4 => render_i4_cutaway($d, m, spec)
            Boxer => render_boxer_cutaway($d, m, spec)
            V6 => render_v6_cutaway($d, m, spec)
            V8 => render_v8_cutaway($d, m, spec)
            V10SC => render_v10sc_cutaway($d, m, spec)
            W12 => render_w12_cutaway($d, m, spec)
            F1 => render_f1_cutaway($d, m, spec)
        }

    # Firing Order LED Strip at bottom of cutaway panel
    $d = render_firing_strip($d, m, spec)

    # Right Panel: Tachometer, Boost/Cam/Torque Gauge, Throttle & Gearbox
    $d = render_instrument_cluster($d, pal, m, spec)

    # Bottom Footer Controls Bar
    $d = List.append($d, Canvas.rect(0.0, 217.0, 384.0, 23.0, pal.header_bg))
    $d = List.append($d, Canvas.rect(0.0, 217.0, 384.0, 1.0, pal.header_line))
    $d = append_btn_prompt($d, 8.0, 223.0, "A", Color.btn_a, "GAS")
    $d = append_btn_prompt($d, 52.0, 223.0, "B", Color.btn_b, if m.gear > 1 { "DNSHF" } else { "BLIP" })
    $d = append_btn_prompt($d, 108.0, 223.0, "X", Color.btn_x, "DYNO")
    $d = append_btn_prompt($d, 160.0, 223.0, "Y", Color.btn_y, "GEAR+")
    $d = List.append($d, Canvas.text("L:SLOW  L/R:ENG", 376.0, 225.0, pal.text_muted, Right, 1))
    $d
}
