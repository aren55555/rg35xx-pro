app [game] { gb: platform "../../../platforms/gaymboiii-roc/main.roc" }

import gb.Audio
import gb.Canvas
import gb.Color
import gb.Input
import gb.Save
import gb.Sprite

# GAYMBOIII Solar System (Roc wasm-canvas-v1)
# Real-time Keplerian solar system orrery synced to device epoch with smooth
# proportional dual-joystick time-travel, Special Earth 3D Day/Night & Lunar
# Phase Presentation, and close-up Moon System views for all 8 planets.

pi64 : F64
pi64 = 3.141592653589793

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

col_green : U32
col_green = Color.rgb(84, 234, 116)

col_white : U32
col_white = Color.rgb(255, 255, 255)

col_cap_rim : U32
col_cap_rim = Color.rgb(94, 98, 112)

col_cap_fill : U32
col_cap_fill = Color.rgb(18, 19, 24)

# Types

ZoomMode : [ZoomAll, ZoomInner, ZoomPlanet]

SpeedGear : {
    label : Str,
    sec_per_sec : F64,
    rate_unit : Str,
    unit_divisor : F64,
}

MoonDef : {
    name : Str,
    short_name : Str,
    period_days : F64,
    l0_deg : F64,
    orbit_frac : F64,
    radius_px : F32,
    color : U32,
}

PlanetDef : {
    id : I32,
    name : Str,
    short_name : Str,
    a : F64,
    e : F64,
    l0_deg : F64,
    n_deg_per_day : F64,
    w_bar_deg : F64,
    color : U32,
    rim_color : U32,
    radius_px : F32,
    has_rings : Bool,
    is_inner : Bool,
    fact : Str,
    total_moons : I32,
    moons : List(MoonDef),
}

BodyPos : {
    x_au : F64,
    y_au : F64,
    r_au : F64,
    lon_deg : F64,
}

MoonPhaseInfo : {
    elongation_deg : F64,
    elongation_rad : F64,
    illum_pct : I32,
    age_days : F64,
    status : Str,
}

CivilDateTime : {
    year : I64,
    month : I64,
    day : I64,
    hour : I64,
    minute : I64,
}

Palette : {
    bg : U32,
    header_bg : U32,
    header_border : U32,
    panel_bg : U32,
    panel_alt : U32,
    panel_border : U32,
    orbit_dim : U32,
    orbit_hi : U32,
    accent : U32,
    accent_bright : U32,
    gold : U32,
    green : U32,
    text_primary : U32,
    text_muted : U32,
    footer_bg : U32,
}

StarPt : { x : F32, y : F32, phase : F64 }

Model : {
    theme : Color.Theme,
    anim_time : F64,
    live_epoch_sec : F64,
    sim_epoch_sec : F64,
    is_live : Bool,
    cruise_playing : Bool,
    gear_idx : I32,
    zoom_mode : ZoomMode,
    zoom_lerp : F64,
    focused_idx : I32,
    show_labels : Bool,
    active_rate_sec_per_sec : F64,
    dpad_hold_sec : F64,
    snap_flash : F64,
    stars : List(StarPt),
    pad : Input.Pad,
    prev_pad : Input.Pad,
}

empty_pad : Input.Pad
empty_pad = Input.decode_pad(0, 0, 0, 0, 0)

# Audio bank: snap_now + zoom_swoosh
audio_bank : Audio.Bank
audio_bank = Audio.full_bank({
    songs: [],
    samples: [],
    sfx: [
        Audio.sfx("snap_now", [
            Audio.arp({ wave: "triangle", notes: [72, 79, 84], gap: 0.045, dur: 0.1, vol: 0.16, delay: 0.0 }),
        ]),
        Audio.sfx("zoom_swoosh", [
            Audio.tone({ wave: "sine", freq0: 320.0, freq1: 640.0, dur: 0.11, vol: 0.14, delay: 0.0 }),
        ]),
    ],
})

game = {
    sprites: Sprite.empty,
    audio: audio_bank,
    init: init,
    update: update,
    render: render,
    live_audio: |_| Audio.none,
    save: |_| Save.none,
}

# Numeric Helpers (F64 precision for epoch & Keplerian math)

clamp_f64 : F64, F64, F64 -> F64
clamp_f64 = |lo, hi, v|
    if v < lo { lo } else if v > hi { hi } else { v }

min_f64 : F64, F64 -> F64
min_f64 = |a, b| if a < b { a } else { b }

max_f64 : F64, F64 -> F64
max_f64 = |a, b| if a > b { a } else { b }

clamp_i64 : I64, I64, I64 -> I64
clamp_i64 = |lo, hi, v|
    if v < lo { lo } else if v > hi { hi } else { v }

clamp_i32 : I32, I32, I32 -> I32
clamp_i32 = |lo, hi, v|
    if v < lo { lo } else if v > hi { hi } else { v }

floor_i64 : F64 -> I64
floor_i64 = |x|
    match x.to_i64_try() {
        Ok(t) => if t.to_f64() > x { t - 1 } else { t }
        Err(_) => 0
    }

round_i64 : F64 -> I64
round_i64 = |x|
    if x >= 0.0 {
        floor_i64(x + 0.5)
    } else {
        -floor_i64(-x + 0.5)
    }

floor_div_i64 : I64, I64 -> I64
floor_div_i64 = |a, b| {
    q = a // b
    r = a % b
    if r != 0 and ((r < 0) != (b < 0)) { q - 1 } else { q }
}

mod_pos_i64 : I64, I64 -> I64
mod_pos_i64 = |a, m| {
    r = a % m
    if r < 0 { r + m } else { r }
}

norm_deg : F64 -> F64
norm_deg = |d| {
    r = d - 360.0 * floor_i64(d / 360.0).to_f64()
    if r < 0.0 { r + 360.0 } else { r }
}

deg_to_rad : F64 -> F64
deg_to_rad = |d| d * pi64 / 180.0

rad_to_deg : F64 -> F64
rad_to_deg = |r| r * 180.0 / pi64

# NASA JPL J2000.0 Planet & Moon Catalog

planets : List(PlanetDef)
planets = [
    {
        id: 0,
        name: "MERCURY",
        short_name: "MER",
        a: 0.387099,
        e: 0.205636,
        l0_deg: 252.2509,
        n_deg_per_day: 4.09233445,
        w_bar_deg: 77.4578,
        color: Color.rgb(185, 178, 168),
        rim_color: Color.rgb(230, 224, 216),
        radius_px: 2.5,
        has_rings: False,
        is_inner: True,
        fact: "FASTEST: 47 KM/SEC",
        total_moons: 0,
        moons: [],
    },
    {
        id: 1,
        name: "VENUS",
        short_name: "VEN",
        a: 0.723336,
        e: 0.006777,
        l0_deg: 181.9798,
        n_deg_per_day: 1.60213034,
        w_bar_deg: 131.6025,
        color: Color.rgb(242, 201, 125),
        rim_color: Color.rgb(255, 240, 194),
        radius_px: 3.5,
        has_rings: False,
        is_inner: True,
        fact: "SPINS BACKWARDS!",
        total_moons: 0,
        moons: [],
    },
    {
        id: 2,
        name: "EARTH",
        short_name: "EAR",
        a: 1.000003,
        e: 0.016711,
        l0_deg: 100.4646,
        n_deg_per_day: 0.98560911,
        w_bar_deg: 102.9377,
        color: Color.rgb(59, 158, 255),
        rim_color: Color.rgb(84, 234, 116),
        radius_px: 4.0,
        has_rings: False,
        is_inner: True,
        fact: "YOU ARE HERE!",
        total_moons: 1,
        moons: [
            {
                name: "MOON",
                short_name: "MOON",
                period_days: 27.32166,
                l0_deg: 218.316,
                orbit_frac: 0.78,
                radius_px: 7.0,
                color: Color.rgb(220, 227, 240),
            },
        ],
    },
    {
        id: 3,
        name: "MARS",
        short_name: "MAR",
        a: 1.52371,
        e: 0.093394,
        l0_deg: 355.4533,
        n_deg_per_day: 0.52403295,
        w_bar_deg: 336.0408,
        color: Color.rgb(232, 93, 63),
        rim_color: Color.rgb(255, 153, 122),
        radius_px: 3.2,
        has_rings: False,
        is_inner: True,
        fact: "TALLEST VOLCANO!",
        total_moons: 2,
        moons: [
            { name: "PHOBOS", short_name: "PHO", period_days: 0.31891, l0_deg: 92.0, orbit_frac: 0.48, radius_px: 3.0, color: Color.rgb(199, 181, 167) },
            { name: "DEIMOS", short_name: "DEI", period_days: 1.26244, l0_deg: 210.0, orbit_frac: 0.84, radius_px: 2.4, color: Color.rgb(176, 162, 150) },
        ],
    },
    {
        id: 4,
        name: "JUPITER",
        short_name: "JUP",
        a: 5.202887,
        e: 0.048386,
        l0_deg: 34.3964,
        n_deg_per_day: 0.08309121,
        w_bar_deg: 14.7285,
        color: Color.rgb(227, 167, 111),
        rim_color: Color.rgb(255, 242, 214),
        radius_px: 6.5,
        has_rings: False,
        is_inner: False,
        fact: "GIANT WITH 95 MOONS",
        total_moons: 95,
        moons: [
            { name: "IO", short_name: "IO", period_days: 1.76914, l0_deg: 106.0, orbit_frac: 0.42, radius_px: 3.0, color: Color.rgb(255, 226, 89) },
            { name: "EUROPA", short_name: "EUR", period_days: 3.55118, l0_deg: 175.0, orbit_frac: 0.58, radius_px: 2.8, color: Color.rgb(212, 240, 255) },
            { name: "GANYMEDE", short_name: "GAN", period_days: 7.15455, l0_deg: 120.0, orbit_frac: 0.76, radius_px: 3.8, color: Color.rgb(201, 185, 166) },
            { name: "CALLISTO", short_name: "CAL", period_days: 16.68902, l0_deg: 84.0, orbit_frac: 0.94, radius_px: 3.4, color: Color.rgb(150, 138, 130) },
        ],
    },
    {
        id: 5,
        name: "SATURN",
        short_name: "SAT",
        a: 9.536676,
        e: 0.053862,
        l0_deg: 49.9542,
        n_deg_per_day: 0.03345965,
        w_bar_deg: 92.5989,
        color: Color.rgb(232, 211, 138),
        rim_color: Color.rgb(255, 247, 204),
        radius_px: 5.5,
        has_rings: True,
        is_inner: False,
        fact: "ICY RINGS 282K KM",
        total_moons: 146,
        moons: [
            { name: "MIMAS", short_name: "MIM", period_days: 0.94242, l0_deg: 15.0, orbit_frac: 0.42, radius_px: 2.0, color: Color.rgb(201, 209, 222) },
            { name: "ENCELADUS", short_name: "ENC", period_days: 1.37022, l0_deg: 135.0, orbit_frac: 0.52, radius_px: 2.5, color: Color.rgb(240, 251, 255) },
            { name: "TETHYS", short_name: "TET", period_days: 1.8878, l0_deg: 240.0, orbit_frac: 0.62, radius_px: 2.6, color: Color.rgb(220, 228, 240) },
            { name: "DIONE", short_name: "DIO", period_days: 2.73692, l0_deg: 60.0, orbit_frac: 0.72, radius_px: 2.6, color: Color.rgb(207, 214, 227) },
            { name: "RHEA", short_name: "RHE", period_days: 4.51821, l0_deg: 310.0, orbit_frac: 0.82, radius_px: 2.9, color: Color.rgb(188, 196, 212) },
            { name: "TITAN", short_name: "TIT", period_days: 15.94542, l0_deg: 190.0, orbit_frac: 0.95, radius_px: 4.2, color: Color.rgb(245, 185, 82) },
        ],
    },
    {
        id: 6,
        name: "URANUS",
        short_name: "URA",
        a: 19.189165,
        e: 0.047257,
        l0_deg: 313.2381,
        n_deg_per_day: 0.01173129,
        w_bar_deg: 170.9543,
        color: Color.rgb(108, 229, 240),
        rim_color: Color.rgb(189, 249, 255),
        radius_px: 4.5,
        has_rings: False,
        is_inner: False,
        fact: "TILTS 98 DEG SIDE!",
        total_moons: 28,
        moons: [
            { name: "MIRANDA", short_name: "MIR", period_days: 1.41348, l0_deg: 30.0, orbit_frac: 0.42, radius_px: 2.2, color: Color.rgb(197, 210, 224) },
            { name: "ARIEL", short_name: "ARI", period_days: 2.52038, l0_deg: 140.0, orbit_frac: 0.55, radius_px: 2.6, color: Color.rgb(220, 232, 242) },
            { name: "UMBRIEL", short_name: "UMB", period_days: 4.14418, l0_deg: 250.0, orbit_frac: 0.68, radius_px: 2.6, color: Color.rgb(142, 153, 168) },
            { name: "TITANIA", short_name: "TIT", period_days: 8.70587, l0_deg: 75.0, orbit_frac: 0.82, radius_px: 3.2, color: Color.rgb(207, 216, 230) },
            { name: "OBERON", short_name: "OBE", period_days: 13.46323, l0_deg: 315.0, orbit_frac: 0.94, radius_px: 3.0, color: Color.rgb(179, 189, 201) },
        ],
    },
    {
        id: 7,
        name: "NEPTUNE",
        short_name: "NEP",
        a: 30.069923,
        e: 0.00859,
        l0_deg: 304.8799,
        n_deg_per_day: 0.00598106,
        w_bar_deg: 44.9648,
        color: Color.rgb(74, 123, 255),
        rim_color: Color.rgb(155, 184, 255),
        radius_px: 4.5,
        has_rings: False,
        is_inner: False,
        fact: "WINDS 2,100 KM/H!",
        total_moons: 16,
        moons: [
            { name: "PROTEUS", short_name: "PRO", period_days: 1.12231, l0_deg: 45.0, orbit_frac: 0.44, radius_px: 2.4, color: Color.rgb(154, 164, 184) },
            { name: "TRITON", short_name: "TRI", period_days: -5.87685, l0_deg: 195.0, orbit_frac: 0.72, radius_px: 3.6, color: Color.rgb(234, 216, 230) },
            { name: "NEREID", short_name: "NER", period_days: 360.13, l0_deg: 310.0, orbit_frac: 0.94, radius_px: 2.2, color: Color.rgb(176, 189, 212) },
        ],
    },
]

planet_at : I32 -> PlanetDef
planet_at = |idx| {
    i = clamp_i32(0, 7, idx).to_u64_wrap()
    match List.get(planets, i) {
        Ok(p) => p
        Err(_) => {
            id: 2,
            name: "EARTH",
            short_name: "EAR",
            a: 1.0,
            e: 0.0167,
            l0_deg: 100.0,
            n_deg_per_day: 0.9856,
            w_bar_deg: 102.0,
            color: Color.rgb(59, 158, 255),
            rim_color: Color.rgb(84, 234, 116),
            radius_px: 4.0,
            has_rings: False,
            is_inner: True,
            fact: "YOU ARE HERE!",
            total_moons: 1,
            moons: [],
        }
    }
}

gear_at : I32 -> SpeedGear
gear_at = |idx|
    if idx <= 0 {
        { label: "HOURS", sec_per_sec: 3600.0 * 24.0, rate_unit: "H/S", unit_divisor: 3600.0 }
    } else if idx == 1 {
        { label: "DAYS", sec_per_sec: 86400.0 * 35.0, rate_unit: "D/S", unit_divisor: 86400.0 }
    } else if idx == 2 {
        { label: "MONTHS", sec_per_sec: 86400.0 * 365.25, rate_unit: "D/S", unit_divisor: 86400.0 }
    } else {
        { label: "YEARS", sec_per_sec: 86400.0 * 365.25 * 14.0, rate_unit: "Y/S", unit_divisor: 86400.0 * 365.25 }
    }

# Astronomy Math

days_since_j2000 : F64 -> F64
days_since_j2000 = |epoch_sec| (epoch_sec - 946728000.0) / 86400.0

kepler_step : F64, F64, F64 -> F64
kepler_step = |e_val, m_rad, ecc|
    e_val - (e_val - ecc * e_val.sin() - m_rad) / (1.0 - ecc * e_val.cos())

solve_kepler : F64, F64 -> F64
solve_kepler = |m_rad, ecc| {
    e1 = kepler_step(m_rad, m_rad, ecc)
    e2 = kepler_step(e1, m_rad, ecc)
    e3 = kepler_step(e2, m_rad, ecc)
    e4 = kepler_step(e3, m_rad, ecc)
    kepler_step(e4, m_rad, ecc)
}

compute_planet_pos : PlanetDef, F64 -> BodyPos
compute_planet_pos = |p, epoch_sec| {
    d = days_since_j2000(epoch_sec)
    mean_lon = norm_deg(p.l0_deg + p.n_deg_per_day * d)
    mean_anom_rad = deg_to_rad(norm_deg(mean_lon - p.w_bar_deg))
    ecc_anom = solve_kepler(mean_anom_rad, p.e)
    cos_e = ecc_anom.cos()
    sin_e = ecc_anom.sin()
    r_au = p.a * (1.0 - p.e * cos_e)
    true_anom = F64.atan2({ y: (1.0 - p.e * p.e).sqrt() * sin_e, x: cos_e - p.e })
    lon_rad = true_anom + deg_to_rad(p.w_bar_deg)
    lon_deg = norm_deg(rad_to_deg(lon_rad))
    {
        x_au: r_au * lon_rad.cos(),
        y_au: r_au * lon_rad.sin(),
        r_au,
        lon_deg,
    }
}

orbit_sample_au : PlanetDef, F64 -> { x : F64, y : F64 }
orbit_sample_au = |p, ecc_anom| {
    cos_e = ecc_anom.cos()
    sin_e = ecc_anom.sin()
    r_au = p.a * (1.0 - p.e * cos_e)
    true_anom = F64.atan2({ y: (1.0 - p.e * p.e).sqrt() * sin_e, x: cos_e - p.e })
    lon_rad = true_anom + deg_to_rad(p.w_bar_deg)
    { x: r_au * lon_rad.cos(), y: r_au * lon_rad.sin() }
}

moon_angle_rad : MoonDef, F64 -> F64
moon_angle_rad = |moon, epoch_sec| {
    d = days_since_j2000(epoch_sec)
    deg = norm_deg(moon.l0_deg + (360.0 / moon.period_days) * d)
    deg_to_rad(deg)
}

compute_moon_lon_rad : F64 -> F64
compute_moon_lon_rad = |epoch_sec| {
    d = days_since_j2000(epoch_sec)
    deg_to_rad(norm_deg(218.316 + 13.176396 * d))
}

earth_rotation_rad : F64 -> F64
earth_rotation_rad = |epoch_sec| {
    days = epoch_sec / 86400.0
    day_frac = days - floor_i64(days).to_f64()
    (day_frac - 0.5) * 2.0 * pi64
}

compute_moon_phase : BodyPos, F64 -> MoonPhaseInfo
compute_moon_phase = |earth_pos, epoch_sec| {
    sun_lon_deg = norm_deg(earth_pos.lon_deg + 180.0)
    moon_lon_deg = norm_deg(rad_to_deg(compute_moon_lon_rad(epoch_sec)))
    elong_deg = norm_deg(moon_lon_deg - sun_lon_deg)
    elong_rad = deg_to_rad(elong_deg)
    illum = clamp_i32(0, 100, round_i64(50.0 * (1.0 - elong_rad.cos())).to_i32_wrap())
    age_days = (elong_deg / 360.0) * 29.53059
    status =
        if elong_deg < 12.0 or elong_deg >= 348.0 {
            "NEW MOON"
        } else if elong_deg < 78.0 {
            "WAXING CRESCENT"
        } else if elong_deg < 102.0 {
            "FIRST QUARTER"
        } else if elong_deg < 168.0 {
            "WAXING GIBBOUS"
        } else if elong_deg < 192.0 {
            "FULL MOON"
        } else if elong_deg < 258.0 {
            "WANING GIBBOUS"
        } else if elong_deg < 282.0 {
            "LAST QUARTER"
        } else {
            "WANING CRESCENT"
        }
    { elongation_deg: elong_deg, elongation_rad: elong_rad, illum_pct: illum, age_days, status }
}

# Exact Gregorian Calendar (Howard Hinnant's civil-from-days algorithm)

civil_from_epoch_sec : F64 -> CivilDateTime
civil_from_epoch_sec = |epoch_sec| {
    total_days = floor_i64(epoch_sec / 86400.0)
    sec_of_day = floor_i64(epoch_sec - total_days.to_f64() * 86400.0)
    clamped_sec = clamp_i64(0, 86399, sec_of_day)
    hour = clamped_sec // 3600
    minute = (clamped_sec // 60) % 60

    z = total_days + 719468
    era = floor_div_i64(z, 146097)
    doe = z - era * 146097
    yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
    y0 = yoe + era * 400
    doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
    mp = (5 * doy + 2) // 153
    day = doy - (153 * mp + 2) // 5 + 1
    month = if mp < 10 { mp + 3 } else { mp - 9 }
    year = if month <= 2 { y0 + 1 } else { y0 }
    { year, month, day, hour, minute }
}

pad2 : I64 -> Str
pad2 = |n|
    if n < 10 { "0${I64.to_str(n)}" } else { I64.to_str(n) }

pad4 : I64 -> Str
pad4 = |n|
    if n < 0 {
        "-${pad4(-n)}"
    } else if n < 10 {
        "000${I64.to_str(n)}"
    } else if n < 100 {
        "00${I64.to_str(n)}"
    } else if n < 1000 {
        "0${I64.to_str(n)}"
    } else {
        I64.to_str(n)
    }

format_date : CivilDateTime -> Str
format_date = |dt| "${pad4(dt.year)}-${pad2(dt.month)}-${pad2(dt.day)}"

format_time_utc : CivilDateTime -> Str
format_time_utc = |dt| "${pad2(dt.hour)}:${pad2(dt.minute)} UTC"

format_fixed1 : F64 -> Str
format_fixed1 = |v| {
    neg = v < 0.0
    tenths = round_i64(v.abs() * 10.0)
    whole = tenths // 10
    frac = tenths % 10
    prefix = if neg and tenths > 0 { "-" } else { "" }
    "${prefix}${I64.to_str(whole)}.${I64.to_str(frac)}"
}

format_fixed2 : F64 -> Str
format_fixed2 = |v| {
    neg = v < 0.0
    hundredths = round_i64(v.abs() * 100.0)
    whole = hundredths // 100
    frac = hundredths % 100
    prefix = if neg and hundredths > 0 { "-" } else { "" }
    "${prefix}${I64.to_str(whole)}.${pad2(frac)}"
}

format_delta : F64 -> Str
format_delta = |delta_sec| {
    abs_sec = delta_sec.abs()
    sign = if delta_sec >= 0.0 { "+" } else { "-" }
    if abs_sec < 90.0 {
        "NOW"
    } else if abs_sec < 3600.0 {
        "${sign}${I64.to_str(round_i64(abs_sec / 60.0))} MIN"
    } else if abs_sec < 86400.0 * 2.0 {
        "${sign}${format_fixed1(abs_sec / 3600.0)} HRS"
    } else if abs_sec < 86400.0 * 365.25 {
        "${sign}${format_fixed1(abs_sec / 86400.0)} DAYS"
    } else {
        "${sign}${format_fixed1(abs_sec / (86400.0 * 365.25))} YRS"
    }
}

# Starfield Generation

gen_stars : U32, U64, List(StarPt) -> List(StarPt)
gen_stars = |rem, s, acc|
    if rem == 0 {
        acc
    } else {
        s1 = (s * 48271 + 12345) % 2147483647
        s2 = (s1 * 48271 + 12345) % 2147483647
        sx = (4 + (s1 % 242).to_u32_wrap()).to_f32()
        sy = (22 + (s2 % 194).to_u32_wrap()).to_f32()
        ph = (s2 % 7).to_f64()
        gen_stars(rem - 1, s2, List.append(acc, { x: sx, y: sy, phase: ph }))
    }

# Init

init : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> Model
init = |flags| {
    start_epoch_sec =
        if flags.epoch_ms > 100000000000 {
            flags.epoch_ms.to_f64() / 1000.0
        } else {
            1798053237.0
        }
    {
        theme: flags.theme,
        anim_time: 0.0,
        live_epoch_sec: start_epoch_sec,
        sim_epoch_sec: start_epoch_sec,
        is_live: True,
        cruise_playing: False,
        gear_idx: 1,
        zoom_mode: ZoomAll,
        zoom_lerp: 0.0,
        focused_idx: 2,
        show_labels: True,
        active_rate_sec_per_sec: 1.0,
        dpad_hold_sec: 0.0,
        snap_flash: 0.0,
        stars: gen_stars(52, 99173, []),
        pad: empty_pad,
        prev_pad: empty_pad,
    }
}

# Update

analog_response : F32 -> F64
analog_response = |raw_f32| {
    raw = raw_f32.to_f64()
    deadzone = 0.14
    mag = raw.abs()
    if mag <= deadzone {
        0.0
    } else {
        norm = clamp_f64(0.0, 1.0, (mag - deadzone) / (1.0 - deadzone))
        curved = norm.pow(2.1)
        if raw >= 0.0 { curved } else { -curved }
    }
}

update : Model, Input.Pad, F32 -> { model : Model, sfx : List(Str), music : Str }
update = |m0, pad, dt_ms| {
    dt = clamp_f64(0.001, 0.05, dt_ms.to_f64() / 1000.0)
    prev = m0.prev_pad
    live_epoch1 = m0.live_epoch_sec + dt

    # L/R gear shifts
    gear_res =
        if pad.r and !prev.r {
            g = if m0.gear_idx < 3 { m0.gear_idx + 1 } else { 3 }
            { g, sfx: ["ui_tick"] }
        } else if pad.l and !prev.l {
            g = if m0.gear_idx > 0 { m0.gear_idx - 1 } else { 0 }
            { g, sfx: ["ui_tick"] }
        } else {
            { g: m0.gear_idx, sfx: [] }
        }

    focused_planet = planet_at(m0.focused_idx)
    zoom_res =
        if pad.x and !prev.x {
            next_z =
                match m0.zoom_mode {
                    ZoomAll => if focused_planet.is_inner { ZoomInner } else { ZoomPlanet }
                    ZoomInner => ZoomPlanet
                    ZoomPlanet => ZoomAll
                }
            { z: next_z, sfx: ["zoom_swoosh"] }
        } else {
            { z: m0.zoom_mode, sfx: [] }
        }

    # Auto-pick HOURS gear when entering Planet Moon View
    gear2 =
        if zoom_res.z == ZoomPlanet and m0.zoom_mode != ZoomPlanet {
            0
        } else if zoom_res.z == ZoomAll and m0.zoom_mode == ZoomPlanet and gear_res.g == 0 {
            1
        } else {
            gear_res.g
        }

    focus_res =
        if (pad.a and !prev.a) or (pad.down and !prev.down) {
            { f: (m0.focused_idx + 1) % 8, sfx: ["ui_move"] }
        } else if (pad.y and !prev.y) or (pad.up and !prev.up) {
            { f: (m0.focused_idx + 7) % 8, sfx: ["ui_move"] }
        } else {
            { f: m0.focused_idx, sfx: [] }
        }

    label_res =
        if pad.select and !prev.select {
            { l: !m0.show_labels, sfx: ["ui_tick"] }
        } else {
            { l: m0.show_labels, sfx: [] }
        }

    target_zoom =
        match zoom_res.z {
            ZoomInner => 1.0
            _ => 0.0
        }
    zoom_lerp1 = m0.zoom_lerp + (target_zoom - m0.zoom_lerp) * min_f64(1.0, dt * 9.0)

    snapping_now = pad.b and !prev.b
    sfx_snap = if snapping_now { ["snap_now"] } else { [] }

    cruise_res =
        if snapping_now {
            { c: False, sfx: [] }
        } else if pad.start and !prev.start {
            { c: !m0.cruise_playing, sfx: ["ui_open"] }
        } else {
            { c: m0.cruise_playing, sfx: [] }
        }

    gear = gear_at(gear2)
    lx_curve = analog_response(pad.lx)
    rx_curve = analog_response(pad.rx)

    dpad_dir =
        if pad.right and !pad.left {
            1.0
        } else if pad.left and !pad.right {
            -1.0
        } else {
            0.0
        }
    next_dpad_hold = if dpad_dir != 0.0 { min_f64(2.0, m0.dpad_hold_sec + dt) } else { 0.0 }
    dpad_factor =
        if dpad_dir == 0.0 {
            0.0
        } else {
            dpad_dir * (0.28 + 0.72 * min_f64(1.0, next_dpad_hold / 0.85))
        }

    analog_rate = (lx_curve * gear.sec_per_sec) + (rx_curve * gear.sec_per_sec * 8.0)
    scrub_rate =
        if analog_rate.abs() > 1.0 {
            analog_rate
        } else if dpad_factor.abs() > 0.01 {
            dpad_factor * gear.sec_per_sec
        } else {
            0.0
        }
    is_scrubbing = scrub_rate.abs() > 1.0

    min_epoch = -11676096000.0
    max_epoch = 16725225600.0

    ts =
        if snapping_now {
            { sim: live_epoch1, live: True, rate: 1.0, cruise: False }
        } else if is_scrubbing {
            { sim: clamp_f64(min_epoch, max_epoch, m0.sim_epoch_sec + scrub_rate * dt), live: False, rate: scrub_rate, cruise: False }
        } else if cruise_res.c {
            cr = gear.sec_per_sec * 0.45
            { sim: clamp_f64(min_epoch, max_epoch, m0.sim_epoch_sec + cr * dt), live: False, rate: cr, cruise: True }
        } else if m0.is_live {
            { sim: live_epoch1, live: True, rate: 1.0, cruise: False }
        } else {
            { sim: m0.sim_epoch_sec + dt, live: False, rate: 1.0, cruise: False }
        }

    snap_flash1 = if snapping_now { 0.55 } else { max_f64(0.0, m0.snap_flash - dt) }

    s1 = List.concat(gear_res.sfx, zoom_res.sfx)
    s2 = List.concat(s1, focus_res.sfx)
    s3 = List.concat(s2, label_res.sfx)
    s4 = List.concat(s3, sfx_snap)
    all_sfx = List.concat(s4, cruise_res.sfx)

    {
        model: {
            ..m0,
            anim_time: m0.anim_time + dt,
            live_epoch_sec: live_epoch1,
            sim_epoch_sec: ts.sim,
            is_live: ts.live,
            cruise_playing: ts.cruise,
            gear_idx: gear2,
            zoom_mode: zoom_res.z,
            zoom_lerp: zoom_lerp1,
            focused_idx: focus_res.f,
            show_labels: label_res.l,
            active_rate_sec_per_sec: ts.rate,
            dpad_hold_sec: next_dpad_hold,
            snap_flash: snap_flash1,
            pad: pad,
            prev_pad: pad,
        },
        sfx: all_sfx,
        music: "none",
    }
}

# Theme Palettes

palette_for : Color.Theme -> Palette
palette_for = |theme|
    match theme {
        Teal => {
            bg: Color.rgb(4, 12, 15),
            header_bg: Color.rgb(8, 28, 33),
            header_border: Color.rgb(26, 94, 99),
            panel_bg: Color.rgb(7, 22, 26),
            panel_alt: Color.rgb(13, 38, 44),
            panel_border: Color.rgb(27, 84, 89),
            orbit_dim: Color.rgb(21, 58, 64),
            orbit_hi: Color.rgb(45, 212, 191),
            accent: Color.rgb(45, 212, 191),
            accent_bright: Color.rgb(103, 242, 222),
            gold: col_gold,
            green: col_green,
            text_primary: Color.rgb(238, 253, 249),
            text_muted: Color.rgb(111, 164, 168),
            footer_bg: Color.rgb(3, 9, 12),
        }
        Ruby => {
            bg: Color.rgb(13, 4, 9),
            header_bg: Color.rgb(30, 9, 20),
            header_border: Color.rgb(110, 31, 62),
            panel_bg: Color.rgb(23, 7, 16),
            panel_alt: Color.rgb(38, 12, 27),
            panel_border: Color.rgb(89, 25, 51),
            orbit_dim: Color.rgb(51, 18, 34),
            orbit_hi: Color.rgb(255, 107, 148),
            accent: Color.rgb(255, 92, 138),
            accent_bright: Color.rgb(255, 153, 184),
            gold: col_gold,
            green: col_green,
            text_primary: Color.rgb(255, 240, 245),
            text_muted: Color.rgb(168, 114, 135),
            footer_bg: Color.rgb(8, 2, 5),
        }
        Stealth => {
            bg: Color.rgb(6, 8, 13),
            header_bg: Color.rgb(16, 20, 31),
            header_border: Color.rgb(51, 62, 84),
            panel_bg: Color.rgb(12, 16, 24),
            panel_alt: Color.rgb(21, 27, 41),
            panel_border: Color.rgb(42, 51, 71),
            orbit_dim: Color.rgb(29, 36, 51),
            orbit_hi: Color.rgb(122, 162, 255),
            accent: Color.rgb(109, 156, 255),
            accent_bright: Color.rgb(163, 192, 255),
            gold: col_gold,
            green: col_green,
            text_primary: Color.rgb(242, 245, 252),
            text_muted: Color.rgb(125, 138, 166),
            footer_bg: Color.rgb(4, 6, 10),
        }
        Forest => {
            bg: Color.rgb(4, 13, 6),
            header_bg: Color.rgb(10, 31, 14),
            header_border: Color.rgb(35, 92, 45),
            panel_bg: Color.rgb(8, 23, 11),
            panel_alt: Color.rgb(15, 41, 20),
            panel_border: Color.rgb(30, 77, 38),
            orbit_dim: Color.rgb(22, 56, 28),
            orbit_hi: Color.rgb(84, 234, 116),
            accent: Color.rgb(56, 217, 85),
            accent_bright: Color.rgb(125, 242, 146),
            gold: col_gold,
            green: col_green,
            text_primary: Color.rgb(238, 253, 240),
            text_muted: Color.rgb(112, 163, 120),
            footer_bg: Color.rgb(3, 8, 4),
        }
        Purple => {
            bg: Color.rgb(6, 5, 18),
            header_bg: Color.rgb(19, 13, 43),
            header_border: Color.rgb(76, 44, 140),
            panel_bg: Color.rgb(14, 10, 33),
            panel_alt: Color.rgb(26, 18, 59),
            panel_border: Color.rgb(62, 36, 115),
            orbit_dim: Color.rgb(35, 25, 71),
            orbit_hi: Color.rgb(162, 89, 255),
            accent: Color.rgb(162, 89, 255),
            accent_bright: Color.rgb(206, 166, 255),
            gold: col_gold,
            green: col_green,
            text_primary: Color.rgb(246, 242, 255),
            text_muted: Color.rgb(143, 125, 184),
            footer_bg: Color.rgb(4, 3, 12),
        }
    }

# Orbital Projection (center = (124, 120))

solar_cx : F64
solar_cx = 124.0

solar_cy : F64
solar_cy = 120.0

project_au : F64, F64, F64 -> { x : F32, y : F32 }
project_au = |zoom_lerp, x_au, y_au| {
    r_au = (x_au * x_au + y_au * y_au).sqrt()
    r_all = if r_au <= 0.0001 { 0.0 } else { 13.0 + 83.0 * (r_au / 30.6).pow(0.43) }
    r_inner = r_au * 55.0
    r_px = r_all * (1.0 - zoom_lerp) + r_inner * zoom_lerp
    scale = if r_au <= 0.0001 { 0.0 } else { r_px / r_au }
    {
        x: (solar_cx + x_au * scale).to_f32_wrap(),
        y: (solar_cy - y_au * scale).to_f32_wrap(),
    }
}

in_viewport : F32, F32 -> Bool
in_viewport = |x, y| x >= 4.0 and x <= 244.0 and y >= 22.0 and y <= 218.0

# PlanetView: Special Earth 3D Day/Night Globe + Lunar Phase + All-Planet Moon Views

pv_cx : F32
pv_cx = 118.0

pv_cy : F32
pv_cy = 120.0

is_earth_land : I32, I32 -> Bool
is_earth_land = |col, row|
    if row == 0 {
        col >= 7 and col <= 11
    } else if row == 1 {
        (col >= 2 and col <= 9) or (col >= 12 and col <= 21)
    } else if row == 2 {
        (col >= 3 and col <= 8) or (col >= 11 and col <= 22)
    } else if row == 3 {
        (col >= 4 and col <= 8) or (col >= 11 and col <= 21)
    } else if row == 4 {
        (col >= 4 and col <= 7) or (col >= 11 and col <= 20)
    } else if row == 5 {
        (col >= 5 and col <= 6) or (col >= 11 and col <= 19)
    } else if row == 6 {
        (col >= 6 and col <= 9) or (col >= 12 and col <= 16) or (col >= 18 and col <= 20)
    } else if row == 7 {
        (col >= 7 and col <= 9) or (col >= 13 and col <= 15) or (col >= 19 and col <= 21)
    } else if row == 8 {
        (col >= 7 and col <= 9) or (col >= 13 and col <= 15) or (col >= 19 and col <= 22)
    } else if row == 9 {
        (col >= 7 and col <= 8) or (col >= 13 and col <= 14) or (col >= 20 and col <= 21)
    } else if row == 10 {
        col == 7
    } else {
        True
    }

is_earth_city : I32, I32 -> Bool
is_earth_city = |col, row|
    (row == 3 and (col == 5 or col == 7 or col == 12 or col == 13 or col == 19 or col == 21))
    or (row == 4 and (col == 6 or col == 12 or col == 17 or col == 20))
    or (row == 7 and (col == 8 or col == 14 or col == 21))

append_earth_globe_row : List(Canvas.Draw), F32, F32, F64, F64, I32, I32, I32 -> List(Canvas.Draw)
append_earth_globe_row = |acc, cx, cy, radius, spin_rad, gy, gx, half|
    if gx > half {
        acc
    } else {
        dx = (gx * 3).to_f64()
        dy = (gy * 3).to_f64()
        d2 = dx * dx + dy * dy
        next_acc =
            if d2 > radius * radius {
                acc
            } else {
                nx = dx / radius
                ny = dy / radius
                nz = max_f64(0.0, 1.0 - nx * nx - ny * ny).sqrt()
                lon_rad = F64.atan2({ y: nx, x: nz }) - spin_rad
                lon_scaled = lon_rad / (2.0 * pi64)
                lon_norm = lon_scaled - floor_i64(lon_scaled).to_f64()
                lon_bin = mod_pos_i64(floor_i64(lon_norm * 24.0), 24).to_i32_wrap()
                lat_norm = clamp_f64(0.0, 0.999, (ny + 1.0) * 0.5)
                lat_bin = clamp_i32(0, 11, floor_i64(lat_norm * 12.0).to_i32_wrap())

                is_polar = ny.abs() > 0.82
                land = is_earth_land(lon_bin, lat_bin)
                city = is_earth_city(lon_bin, lat_bin)
                sun_dot = nx * 0.96 + nz * 0.28

                col =
                    if is_polar {
                        if sun_dot > 0.08 {
                            Color.rgb(242, 248, 255)
                        } else if sun_dot > -0.14 {
                            Color.rgb(139, 166, 201)
                        } else {
                            Color.rgb(38, 54, 84)
                        }
                    } else if sun_dot > 0.12 {
                        if land {
                            if ny.abs() < 0.25 and lon_bin >= 11 and lon_bin <= 15 {
                                Color.rgb(217, 185, 106)
                            } else if sun_dot > 0.55 {
                                Color.rgb(62, 230, 124)
                            } else {
                                Color.rgb(36, 181, 91)
                            }
                        } else if sun_dot > 0.58 {
                            Color.rgb(44, 142, 255)
                        } else {
                            Color.rgb(26, 103, 204)
                        }
                    } else if sun_dot > -0.12 {
                        if land { Color.rgb(122, 91, 58) } else { Color.rgb(43, 60, 107) }
                    } else if land {
                        if city { col_gold } else { Color.rgb(19, 34, 56) }
                    } else {
                        Color.rgb(7, 18, 41)
                    }

                List.append(acc, Canvas.rect(cx + dx.to_f32_wrap() - 1.0, cy + dy.to_f32_wrap() - 1.0, 3.0, 3.0, col))
            }
        append_earth_globe_row(next_acc, cx, cy, radius, spin_rad, gy, gx + 1, half)
    }

append_earth_globe : List(Canvas.Draw), F32, F32, F64, F64, I32, I32 -> List(Canvas.Draw)
append_earth_globe = |acc, cx, cy, radius, spin_rad, gy, half|
    if gy > half {
        acc
    } else {
        a1 = append_earth_globe_row(acc, cx, cy, radius, spin_rad, gy, -half, half)
        append_earth_globe(a1, cx, cy, radius, spin_rad, gy + 1, half)
    }

append_orbiting_moon_row : List(Canvas.Draw), F32, F32, F64, I32, I32, I32 -> List(Canvas.Draw)
append_orbiting_moon_row = |acc, mx, my, r_sq, gy, gx, half|
    if gx > half {
        acc
    } else {
        dx = (gx * 2).to_f64()
        dy = (gy * 2).to_f64()
        next_acc =
            if dx * dx + dy * dy > r_sq {
                acc
            } else {
                col =
                    if dx > 0.0 {
                        Color.rgb(242, 246, 255)
                    } else if dx == 0.0 {
                        Color.rgb(180, 192, 216)
                    } else {
                        Color.rgb(35, 41, 58)
                    }
                List.append(acc, Canvas.rect(mx + dx.to_f32_wrap() - 1.0, my + dy.to_f32_wrap() - 1.0, 2.0, 2.0, col))
            }
        append_orbiting_moon_row(next_acc, mx, my, r_sq, gy, gx + 1, half)
    }

append_orbiting_moon : List(Canvas.Draw), F32, F32, F32, I32, I32 -> List(Canvas.Draw)
append_orbiting_moon = |acc, mx, my, r, gy, half|
    if gy > half {
        List.append(acc, Canvas.circle(mx, my, r + 0.5, Color.rgb(123, 135, 163), False))
    } else {
        r_sq = r.to_f64() * r.to_f64()
        a1 = append_orbiting_moon_row(acc, mx, my, r_sq, gy, -half, half)
        append_orbiting_moon(a1, mx, my, r, gy + 1, half)
    }

append_lunar_disc_row : List(Canvas.Draw), F32, F32, F64, F64, F64, I32, I32, I32 -> List(Canvas.Draw)
append_lunar_disc_row = |acc, cx, cy, radius, sx, sz, gy, gx, half|
    if gx > half {
        acc
    } else {
        dx = (gx * 2).to_f64()
        dy = (gy * 2).to_f64()
        d2 = dx * dx + dy * dy
        next_acc =
            if d2 > radius * radius {
                acc
            } else {
                nx = dx / radius
                ny = dy / radius
                nz = max_f64(0.0, 1.0 - nx * nx - ny * ny).sqrt()
                lit = nx * sx + nz * sz
                m_idx = mod_pos_i64((gx + gy * 2).to_i64(), 5)
                maria = m_idx == 0 and dx < 3.0 and dy < 2.0
                col =
                    if lit > 0.14 {
                        if maria { Color.rgb(189, 200, 220) } else { Color.rgb(244, 247, 255) }
                    } else if lit > -0.08 {
                        Color.rgb(126, 139, 163)
                    } else {
                        Color.rgb(24, 29, 43)
                    }
                List.append(acc, Canvas.rect(cx + dx.to_f32_wrap() - 1.0, cy + dy.to_f32_wrap() - 1.0, 2.0, 2.0, col))
            }
        append_lunar_disc_row(next_acc, cx, cy, radius, sx, sz, gy, gx + 1, half)
    }

append_lunar_phase_disc : List(Canvas.Draw), F32, F32, F64, MoonPhaseInfo, I32, I32 -> List(Canvas.Draw)
append_lunar_phase_disc = |acc, cx, cy, radius, phase, gy, half|
    if gy > half {
        List.append(acc, Canvas.circle(cx, cy, radius.to_f32_wrap() + 0.5, Color.rgb(89, 100, 128), False))
    } else {
        sx = phase.elongation_rad.sin()
        sz = -(phase.elongation_rad.cos())
        a1 = append_lunar_disc_row(acc, cx, cy, radius, sx, sz, gy, -half, half)
        append_lunar_phase_disc(a1, cx, cy, radius, phase, gy + 1, half)
    }

append_earth_special_viewport : List(Canvas.Draw), Palette, F64, Bool, BodyPos -> List(Canvas.Draw)
append_earth_special_viewport = |acc, pal, sim_epoch_sec, show_labels, earth_pos| {
    phase = compute_moon_phase(earth_pos, sim_epoch_sec)
    spin_rad = earth_rotation_rad(sim_epoch_sec)
    orbit_r = 74.0
    mx = pv_cx + (phase.elongation_rad.cos() * orbit_r).to_f32_wrap()
    my = pv_cy - (phase.elongation_rad.sin() * orbit_r).to_f32_wrap()

    # Golden sunlight rays on right edge
    a1 = List.append(acc, Canvas.alpha(0.25))
    a2 = List.append(a1, Canvas.line(244.0, 46.0, 212.0, 46.0, 1.0, pal.gold))
    a3 = List.append(a2, Canvas.line(244.0, 82.0, 216.0, 82.0, 1.0, pal.gold))
    a4 = List.append(a3, Canvas.line(244.0, 120.0, 218.0, 120.0, 1.0, pal.gold))
    a5 = List.append(a4, Canvas.line(244.0, 158.0, 216.0, 158.0, 1.0, pal.gold))
    a6 = List.append(a5, Canvas.line(244.0, 194.0, 212.0, 194.0, 1.0, pal.gold))
    a7 = List.append(a6, Canvas.alpha(1.0))
    a8 = List.append(a7, Canvas.rect(243.0, 22.0, 3.0, 198.0, pal.gold))
    a9 = List.append(a8, Canvas.text("SUN", 236.0, 28.0, pal.gold, Right, 1))
    a10 = List.append(a9, Canvas.text("<<<", 238.0, 38.0, pal.gold, Right, 1))

    # Moon orbit + Earth atmospheric halo + 3D rotating Earth
    a11 = List.append(a10, Canvas.circle(pv_cx, pv_cy, 74.0, pal.orbit_hi, False))
    a12 = List.append(a11, Canvas.alpha(0.22))
    a13 = List.append(a12, Canvas.circle(pv_cx, pv_cy, 31.0, Color.rgb(59, 158, 255), True))
    a14 = List.append(a13, Canvas.alpha(1.0))
    a15 = append_earth_globe(a14, pv_cx, pv_cy, 27.0, spin_rad, -9, 9)

    a16 = List.append(a15, Canvas.text("NIGHT", pv_cx - 24.0, pv_cy + 34.0, Color.rgb(109, 133, 184), Center, 1))
    a17 = List.append(a16, Canvas.text("DAY", pv_cx + 22.0, pv_cy + 34.0, pal.gold, Center, 1))

    a18 = append_orbiting_moon(a17, mx, my, 7.0, -4, 4)
    a19 =
        if show_labels {
            ly = if my > 200.0 { my - 15.0 } else { my + 10.0 }
            List.append(a18, Canvas.text("MOON", mx, ly, pal.gold, Center, 1))
        } else {
            a18
        }
    List.append(a19, Canvas.text("EARTH & MOON (LIVE)", 8.0, 24.0, pal.accent_bright, Left, 1))
}

append_close_up_planet : List(Canvas.Draw), PlanetDef, F32, F32, F32 -> List(Canvas.Draw)
append_close_up_planet = |acc, planet, cx, cy, r| {
    a1 =
        if planet.id == 5 {
            r1 = List.append(acc, Canvas.line(cx - r - 17.0, cy + 7.0, cx + r + 17.0, cy - 7.0, 4.0, Color.rgb(232, 211, 138)))
            r2 = List.append(r1, Canvas.line(cx - r - 14.0, cy + 6.0, cx + r + 14.0, cy - 6.0, 2.0, Color.rgb(156, 132, 75)))
            List.append(r2, Canvas.line(cx - r - 11.0, cy + 5.0, cx + r + 11.0, cy - 5.0, 2.0, Color.rgb(255, 245, 204)))
        } else if planet.id == 6 {
            List.append(acc, Canvas.line(cx - 4.0, cy - r - 11.0, cx + 4.0, cy + r + 11.0, 1.0, Color.rgb(139, 231, 240)))
        } else {
            acc
        }

    a2 = List.append(a1, Canvas.circle(cx, cy, r, planet.color, True))
    a3 = List.append(a2, Canvas.circle(cx + r * 0.25, cy - r * 0.18, r * 0.62, planet.rim_color, True))
    a4 = List.append(a3, Canvas.circle(cx + r * 0.1, cy - r * 0.05, r * 0.85, planet.color, True))

    a5 =
        if planet.id == 0 {
            d1 = List.append(a4, Canvas.circle(cx - 7.0, cy - 5.0, 4.0, Color.rgb(142, 135, 126), True))
            d2 = List.append(d1, Canvas.circle(cx + 8.0, cy + 6.0, 5.0, Color.rgb(156, 149, 139), True))
            List.append(d2, Canvas.circle(cx + 4.0, cy - 9.0, 3.0, Color.rgb(142, 135, 126), True))
        } else if planet.id == 1 {
            d1 = List.append(a4, Canvas.line(cx - 18.0, cy - 7.0, cx + 18.0, cy - 4.0, 3.0, Color.rgb(255, 229, 158)))
            List.append(d1, Canvas.line(cx - 20.0, cy + 4.0, cx + 18.0, cy + 7.0, 3.0, Color.rgb(217, 168, 91)))
        } else if planet.id == 3 {
            d1 = List.append(a4, Canvas.circle(cx, cy - r + 4.0, 4.0, Color.rgb(242, 246, 255), True))
            List.append(d1, Canvas.circle(cx + 5.0, cy + 3.0, 4.5, Color.rgb(181, 62, 38), True))
        } else if planet.id == 4 {
            d1 = List.append(a4, Canvas.line(cx - r + 3.0, cy - 7.0, cx + r - 3.0, cy - 7.0, 3.0, Color.rgb(199, 126, 72)))
            d2 = List.append(d1, Canvas.line(cx - r + 2.0, cy + 1.0, cx + r - 2.0, cy + 1.0, 2.0, Color.rgb(255, 240, 209)))
            d3 = List.append(d2, Canvas.line(cx - r + 4.0, cy + 7.0, cx + r - 4.0, cy + 7.0, 3.0, Color.rgb(184, 110, 61)))
            List.append(d3, Canvas.circle(cx + 6.0, cy + 5.0, 3.5, Color.rgb(224, 74, 43), True))
        } else if planet.id == 7 {
            d1 = List.append(a4, Canvas.line(cx - r + 3.0, cy - 5.0, cx + r - 3.0, cy - 5.0, 2.0, Color.rgb(110, 155, 255)))
            List.append(d1, Canvas.circle(cx + 5.0, cy + 4.0, 3.5, Color.rgb(38, 72, 184), True))
        } else {
            a4
        }

    List.append(a5, Canvas.circle(cx, cy, r, planet.rim_color, False))
}

append_planet_moons_viewport : List(Canvas.Draw), Palette, F64, Bool, List(MoonDef), U64 -> List(Canvas.Draw)
append_planet_moons_viewport = |acc, pal, sim_epoch_sec, show_labels, moons, idx|
    match List.get(moons, idx) {
        Err(_) => acc
        Ok(m) => {
            r_orb = m.orbit_frac * 88.0
            ang = moon_angle_rad(m, sim_epoch_sec)
            mx = pv_cx + (ang.cos() * r_orb).to_f32_wrap()
            my = pv_cy - (ang.sin() * r_orb).to_f32_wrap()
            a1 = List.append(acc, Canvas.circle(pv_cx, pv_cy, r_orb.to_f32_wrap(), pal.orbit_dim, False))
            a2 = List.append(a1, Canvas.circle(mx, my, m.radius_px, m.color, True))
            a3 =
                if show_labels {
                    ly = if my > 202.0 { my - m.radius_px - 8.0 } else { my + m.radius_px + 3.0 }
                    List.append(a2, Canvas.text(m.short_name, mx, ly, pal.text_primary, Center, 1))
                } else {
                    a2
                }
            append_planet_moons_viewport(a3, pal, sim_epoch_sec, show_labels, moons, idx + 1)
        }
    }

append_generic_planet_viewport : List(Canvas.Draw), Palette, F64, Bool, PlanetDef -> List(Canvas.Draw)
append_generic_planet_viewport = |acc, pal, sim_epoch_sec, show_labels, planet| {
    no_moons = List.len(planet.moons) == 0
    planet_r =
        if no_moons {
            28.0
        } else if planet.id == 4 or planet.id == 5 {
            20.0
        } else {
            18.0
        }

    a1 =
        if no_moons {
            n1 = List.append(acc, Canvas.rect(34.0, 160.0, 172.0, 30.0, pal.panel_alt))
            n2 = List.append(n1, Canvas.rect(34.0, 160.0, 172.0, 1.0, pal.gold))
            n3 = List.append(n2, Canvas.rect(34.0, 189.0, 172.0, 1.0, pal.gold))
            n4 = List.append(n3, Canvas.text("NO NATURAL MOONS", 120.0, 167.0, pal.gold, Center, 1))
            List.append(n4, Canvas.text("0 MOONS IN ORBIT", 120.0, 178.0, pal.text_muted, Center, 1))
        } else {
            append_planet_moons_viewport(acc, pal, sim_epoch_sec, show_labels, planet.moons, 0)
        }

    a2 = append_close_up_planet(a1, planet, pv_cx, pv_cy, planet_r)
    header_tag = "${planet.name} (${I32.to_str(planet.total_moons)} MOONS)"
    List.append(a2, Canvas.text(header_tag, 8.0, 24.0, pal.accent_bright, Left, 1))
}

append_moon_sidebar_rows : List(Canvas.Draw), Palette, F32, List(MoonDef), U64 -> List(Canvas.Draw)
append_moon_sidebar_rows = |acc, pal, sx, moons, idx|
    if idx >= 6 {
        acc
    } else {
        match List.get(moons, idx) {
            Err(_) => acc
            Ok(m) => {
                ry = 133.0 + idx.to_u32_wrap().to_f32() * 11.0
                p_abs = m.period_days.abs()
                p_str =
                    if p_abs < 1.0 {
                        "${format_fixed1(p_abs * 24.0)}H"
                    } else {
                        "${format_fixed1(p_abs)}D"
                    }
                dir_tag = if m.period_days < 0.0 { "*" } else { "" }
                a1 = List.append(acc, Canvas.circle(sx + 13.0, ry + 3.0, 2.5, m.color, True))
                a2 = List.append(a1, Canvas.text("${m.name}${dir_tag}", sx + 20.0, ry, pal.text_primary, Left, 1))
                a3 = List.append(a2, Canvas.text(p_str, sx + 125.0, ry, pal.text_muted, Right, 1))
                append_moon_sidebar_rows(a3, pal, sx, moons, idx + 1)
            }
        }
    }

append_planet_sidebar : List(Canvas.Draw), Palette, F64, F32, PlanetDef, BodyPos -> List(Canvas.Draw)
append_planet_sidebar = |acc, pal, sim_epoch_sec, sx, planet, earth_pos| {
    sw = 132.0
    if planet.id == 2 {
        phase = compute_moon_phase(earth_pos, sim_epoch_sec)
        civil = civil_from_epoch_sec(sim_epoch_sec)
        day_region =
            if civil.hour >= 15 and civil.hour < 22 {
                "DAY: AMERICAS"
            } else if civil.hour >= 9 and civil.hour < 15 {
                "DAY: EUR / AFR"
            } else if civil.hour >= 3 and civil.hour < 9 {
                "DAY: ASIA / AUS"
            } else {
                "DAY: PACIFIC"
            }
        a1 = List.append(acc, Canvas.rect(sx + 4.0, 100.0, sw - 6.0, 118.0, pal.panel_alt))
        a2 = List.append(a1, Canvas.rect(sx + 4.0, 100.0, sw - 6.0, 1.0, pal.gold))
        a3 = List.append(a2, Canvas.rect(sx + 4.0, 217.0, sw - 6.0, 1.0, pal.panel_border))
        a4 = List.append(a3, Canvas.text("MOON STATUS", sx + sw / 2.0, 104.0, pal.accent_bright, Center, 1))
        a5 = append_lunar_phase_disc(a4, sx + 25.0, 131.0, 12.0, phase, -6, 6)
        a6 = List.append(a5, Canvas.text("${I32.to_str(phase.illum_pct)}% LIT", sx + 46.0, 121.0, pal.gold, Left, 1))
        a7 = List.append(a6, Canvas.text("DAY ${format_fixed1(phase.age_days)}", sx + 46.0, 133.0, pal.text_primary, Left, 1))
        a8 = List.append(a7, Canvas.text(phase.status, sx + sw / 2.0, 152.0, pal.gold, Center, 1))
        a9 = List.append(a8, Canvas.rect(sx + 10.0, 164.0, sw - 18.0, 1.0, pal.panel_border))
        a10 = List.append(a9, Canvas.text(day_region, sx + sw / 2.0, 170.0, pal.green, Center, 1))
        List.append(a10, Canvas.text("1 MOON (LUNA)", sx + sw / 2.0, 183.0, pal.text_muted, Center, 1))
    } else {
        shown = List.len(planet.moons).to_i32_wrap()
        moon_summary =
            if planet.total_moons == 0 {
                "0 MOONS"
            } else if shown < planet.total_moons {
                "${I32.to_str(planet.total_moons)} MOONS (${I32.to_str(shown)} SHOWN)"
            } else {
                "${I32.to_str(planet.total_moons)} MOONS"
            }
        dot_r = if planet.radius_px + 1.0 > 6.0 { 6.0 } else { planet.radius_px + 1.0 }
        a1 = List.append(acc, Canvas.rect(sx + 4.0, 100.0, sw - 6.0, 118.0, pal.panel_alt))
        a2 = List.append(a1, Canvas.rect(sx + 4.0, 100.0, sw - 6.0, 1.0, pal.gold))
        a3 = List.append(a2, Canvas.rect(sx + 4.0, 217.0, sw - 6.0, 1.0, pal.panel_border))
        a4 = List.append(a3, Canvas.circle(sx + 18.0, 113.0, dot_r, planet.color, True))
        a5 = List.append(a4, Canvas.text(planet.name, sx + 30.0, 110.0, pal.gold, Left, 1))
        a6 = List.append(a5, Canvas.text(moon_summary, sx + sw / 2.0, 123.0, pal.accent_bright, Center, 1))
        if List.len(planet.moons) == 0 {
            m1 = List.append(a6, Canvas.text("NO NATURAL MOONS", sx + sw / 2.0, 144.0, pal.gold, Center, 1))
            m2 = List.append(m1, Canvas.text("SOLO ORBIT AROUND", sx + sw / 2.0, 160.0, pal.text_muted, Center, 1))
            List.append(m2, Canvas.text("THE SUN!", sx + sw / 2.0, 172.0, pal.text_muted, Center, 1))
        } else {
            append_moon_sidebar_rows(a6, pal, sx, planet.moons, 0)
        }
    }
}

# Solar System Orrery Viewport Rendering

append_button_cap : List(Canvas.Draw), F32, F32, Str, U32 -> List(Canvas.Draw)
append_button_cap = |acc, x, y, ch, col| {
    a1 = List.append(acc, Canvas.rect(x + 1.0, y, 9.0, 9.0, col_cap_rim))
    a2 = List.append(a1, Canvas.rect(x, y + 1.0, 11.0, 7.0, col_cap_rim))
    a3 = List.append(a2, Canvas.rect(x + 1.0, y + 1.0, 9.0, 7.0, col_cap_fill))
    List.append(a3, Canvas.text(ch, x + 3.0, y + 1.0, col, Left, 1))
}

append_stars : List(Canvas.Draw), List(StarPt), F64, U64 -> List(Canvas.Draw)
append_stars = |acc, items, t, idx|
    match List.get(items, idx) {
        Err(_) => acc
        Ok(st) => {
            tw = (t * 2.2 + st.phase * 1.3).sin()
            col =
                if tw > 0.65 {
                    Color.rgb(199, 212, 255)
                } else if tw > 0.0 {
                    Color.rgb(92, 104, 140)
                } else {
                    Color.rgb(43, 50, 77)
                }
            append_stars(List.append(acc, Canvas.rect(st.x, st.y, 1.0, 1.0, col)), items, t, idx + 1)
        }
    }

append_orbit_segs : List(Canvas.Draw), PlanetDef, F64, U32, U32, F32, F32 -> List(Canvas.Draw)
append_orbit_segs = |acc, p, zoom_lerp, col, step, prev_x, prev_y|
    if step > 40 {
        acc
    } else {
        ea = step.to_f64() * (2.0 * pi64 / 40.0)
        au = orbit_sample_au(p, ea)
        pt = project_au(zoom_lerp, au.x, au.y)
        next_acc =
            if step > 0 and in_viewport(prev_x, prev_y) and in_viewport(pt.x, pt.y) {
                List.append(acc, Canvas.line(prev_x, prev_y, pt.x, pt.y, 1.0, col))
            } else {
                acc
            }
        append_orbit_segs(next_acc, p, zoom_lerp, col, step + 1, pt.x, pt.y)
    }

append_all_orbits : List(Canvas.Draw), Palette, Model, I32 -> List(Canvas.Draw)
append_all_orbits = |acc, pal, m, idx|
    if idx >= 8 {
        acc
    } else {
        p = planet_at(idx)
        col = if p.id == m.focused_idx { pal.orbit_hi } else { pal.orbit_dim }
        a1 = append_orbit_segs(acc, p, m.zoom_lerp, col, 0, 0.0, 0.0)
        append_all_orbits(a1, pal, m, idx + 1)
    }

append_asteroid_belt : List(Canvas.Draw), F64, U32 -> List(Canvas.Draw)
append_asteroid_belt = |acc, zoom_lerp, i|
    if i >= 36 {
        acc
    } else {
        fi = i.to_f64()
        ang = fi * (2.0 * pi64 / 36.0) + 0.13
        r_au = 2.55 + 0.25 * (fi * 3.7).sin()
        pt = project_au(zoom_lerp, r_au * ang.cos(), r_au * ang.sin())
        next =
            if in_viewport(pt.x, pt.y) {
                List.append(acc, Canvas.rect(pt.x, pt.y, 1.0, 1.0, Color.rgb(74, 69, 92)))
            } else {
                acc
            }
        append_asteroid_belt(next, zoom_lerp, i + 1)
    }

append_sun : List(Canvas.Draw), F64 -> List(Canvas.Draw)
append_sun = |acc, t| {
    pulse = (1.0 + (t * 3.5).sin() * 0.6).to_f32_wrap()
    cx = solar_cx.to_f32_wrap()
    cy = solar_cy.to_f32_wrap()
    a1 = List.append(acc, Canvas.alpha(0.22))
    a2 = List.append(a1, Canvas.circle(cx, cy, 12.0 + pulse, Color.rgb(255, 154, 31), True))
    a3 = List.append(a2, Canvas.alpha(0.45))
    a4 = List.append(a3, Canvas.circle(cx, cy, 8.5 + pulse * 0.5, col_gold, True))
    a5 = List.append(a4, Canvas.alpha(1.0))
    a6 = List.append(a5, Canvas.circle(cx, cy, 5.5, Color.rgb(255, 243, 176), True))
    List.append(a6, Canvas.circle(cx, cy, 3.0, col_white, True))
}

append_planets : List(Canvas.Draw), Palette, Model, I32 -> List(Canvas.Draw)
append_planets = |acc, pal, m, idx|
    if idx >= 8 {
        acc
    } else {
        p = planet_at(idx)
        pos = compute_planet_pos(p, m.sim_epoch_sec)
        pt = project_au(m.zoom_lerp, pos.x_au, pos.y_au)
        next_acc =
            if !in_viewport(pt.x, pt.y) {
                acc
            } else {
                is_focused = p.id == m.focused_idx
                r = if m.zoom_lerp > 0.5 and p.is_inner { p.radius_px + 1.0 } else { p.radius_px }
                px = pt.x
                py = pt.y

                a1 =
                    if p.has_rings {
                        r1 = List.append(acc, Canvas.line(px - r - 4.0, py + 2.0, px + r + 4.0, py - 2.0, 1.0, Color.rgb(247, 229, 168)))
                        List.append(r1, Canvas.line(px - r - 3.0, py + 3.0, px + r + 3.0, py - 1.0, 1.0, Color.rgb(199, 166, 92)))
                    } else {
                        acc
                    }

                hi_sz = if r * 0.45 > 1.0 { r * 0.45 } else { 1.0 }
                a2 = List.append(a1, Canvas.circle(px, py, r, p.color, True))
                a3 = List.append(a2, Canvas.rect(px - r * 0.35, py - r * 0.35, hi_sz, hi_sz, p.rim_color))

                a4 =
                    if p.id == 2 and m.zoom_lerp > 0.35 {
                        m_lon = compute_moon_lon_rad(m.sim_epoch_sec)
                        mx = px + (m_lon.cos() * 9.5).to_f32_wrap()
                        my = py - (m_lon.sin() * 9.5).to_f32_wrap()
                        m1 = List.append(a3, Canvas.circle(px, py, 9.5, Color.rgb(44, 69, 102), False))
                        List.append(m1, Canvas.circle(mx, my, 1.8, Color.rgb(220, 226, 240), True))
                    } else {
                        a3
                    }

                a5 =
                    if is_focused {
                        rr = r + 4.0 + (m.anim_time * 6.0).sin().to_f32_wrap()
                        List.append(a4, Canvas.circle(px, py, rr, pal.gold, False))
                    } else {
                        a4
                    }

                if m.show_labels or is_focused {
                    lbl_col = if is_focused { pal.gold } else { pal.text_muted }
                    ly = if py > 204.0 { py - r - 9.0 } else { py + r + 3.0 }
                    List.append(a5, Canvas.text(p.short_name, px, ly, lbl_col, Center, 1))
                } else {
                    a5
                }
            }
        append_planets(next_acc, pal, m, idx + 1)
    }

append_time_stick_gauge : List(Canvas.Draw), Palette, Model -> List(Canvas.Draw)
append_time_stick_gauge = |acc, pal, m| {
    bar_x = 8.0
    bar_y = 209.0
    bar_w = 96.0
    center_x = bar_x + bar_w / 2.0

    raw_stick =
        if m.pad.rx.abs() > 0.14 {
            m.pad.rx
        } else if m.pad.lx.abs() > 0.14 {
            m.pad.lx
        } else if m.pad.right {
            0.7
        } else if m.pad.left {
            -0.7
        } else {
            0.0
        }

    fill_w = raw_stick.abs() * (bar_w / 2.0 - 2.0)
    fill_x = if raw_stick >= 0.0 { center_x } else { center_x - fill_w }
    bar_col = if m.pad.rx.abs() > 0.14 { col_btn_a } else { pal.gold }

    a1 = List.append(acc, Canvas.text("TIME STICK", 8.0, 199.0, pal.text_muted, Left, 1))
    a2 = List.append(a1, Canvas.rect(bar_x, bar_y, bar_w, 7.0, pal.panel_bg))
    a3 = List.append(a2, Canvas.rect(bar_x, bar_y, bar_w, 1.0, pal.panel_border))
    a4 = List.append(a3, Canvas.rect(bar_x, bar_y + 6.0, bar_w, 1.0, pal.panel_border))
    a5 = List.append(a4, Canvas.rect(center_x, bar_y, 1.0, 7.0, pal.text_muted))
    if fill_w > 1.0 {
        List.append(a5, Canvas.rect(fill_x, bar_y + 1.0, fill_w, 5.0, bar_col))
    } else {
        a5
    }
}

append_sidebar : List(Canvas.Draw), Palette, Model, BodyPos, PlanetDef, BodyPos -> List(Canvas.Draw)
append_sidebar = |acc, pal, m, earth_pos, focused, f_pos| {
    sx = 250.0
    sw = 132.0
    cx = sx + sw / 2.0

    civil = civil_from_epoch_sec(m.sim_epoch_sec)
    date_str = format_date(civil)
    time_str = format_time_utc(civil)
    delta_str = format_delta(m.sim_epoch_sec - m.live_epoch_sec)
    gear = gear_at(m.gear_idx)

    mode =
        if m.active_rate_sec_per_sec.abs() > 2.0 {
            val = m.active_rate_sec_per_sec / gear.unit_divisor
            dir = if val >= 0.0 { "+" } else { "" }
            { text: "${dir}${format_fixed1(val)} ${gear.rate_unit}", bg: Color.rgb(58, 39, 8), fg: pal.gold }
        } else if m.is_live {
            { text: "LIVE REAL-TIME", bg: Color.rgb(13, 59, 34), fg: pal.green }
        } else {
            { text: "TIME TRAVEL", bg: Color.rgb(30, 22, 69), fg: pal.accent_bright }
        }

    dx = f_pos.x_au - earth_pos.x_au
    dy = f_pos.y_au - earth_pos.y_au
    earth_dist = (dx * dx + dy * dy).sqrt()
    earth_dist_str = if focused.id == 2 { "0.00 AU HOME" } else { "${format_fixed2(earth_dist)} AU" }
    sun_dist_str = "${format_fixed2(f_pos.r_au)} AU"
    lon_str = "${format_fixed1(f_pos.lon_deg)} DEG"
    snap_bdr = if m.snap_flash > 0.0 { pal.green } else { pal.panel_border }

    a1 = List.append(acc, Canvas.rect(sx - 2.0, 19.0, 2.0, 204.0, pal.panel_border))
    a2 = List.append(a1, Canvas.rect(sx, 19.0, sw + 2.0, 204.0, pal.panel_bg))
    a3 = List.append(a2, Canvas.rect(sx + 4.0, 23.0, sw - 6.0, 72.0, pal.panel_alt))
    a4 = List.append(a3, Canvas.rect(sx + 4.0, 23.0, sw - 6.0, 1.0, snap_bdr))
    a5 = List.append(a4, Canvas.rect(sx + 4.0, 94.0, sw - 6.0, 1.0, snap_bdr))
    a6 = List.append(a5, Canvas.rect(sx + 7.0, 26.0, sw - 12.0, 12.0, mode.bg))
    a7 = List.append(a6, Canvas.text(mode.text, cx, 29.0, mode.fg, Center, 1))
    a8 = List.append(a7, Canvas.text(date_str, cx, 43.0, pal.gold, Center, 1))
    a9 = List.append(a8, Canvas.text(time_str, cx, 55.0, pal.text_primary, Center, 1))
    a10 = List.append(a9, Canvas.text("OFFSET: ${delta_str}", cx, 68.0, pal.accent_bright, Center, 1))
    a11 = List.append(a10, Canvas.text("GEAR [L/R]: ${gear.label}", cx, 81.0, pal.text_muted, Center, 1))

    a12 =
        if m.zoom_mode == ZoomPlanet {
            append_planet_sidebar(a11, pal, m.sim_epoch_sec, sx, focused, earth_pos)
        } else {
            dot_r = if focused.radius_px + 1.5 > 7.0 { 7.0 } else { focused.radius_px + 1.5 }
            c1 = List.append(a11, Canvas.rect(sx + 4.0, 100.0, sw - 6.0, 118.0, pal.panel_alt))
            c2 = List.append(c1, Canvas.rect(sx + 4.0, 100.0, sw - 6.0, 1.0, pal.gold))
            c3 = List.append(c2, Canvas.rect(sx + 4.0, 217.0, sw - 6.0, 1.0, pal.panel_border))
            c4 = List.append(c3, Canvas.circle(sx + 20.0, 115.0, dot_r, focused.color, True))
            c5 = List.append(c4, Canvas.text(focused.name, sx + 34.0, 111.0, pal.gold, Left, 1))
            c6 = List.append(c5, Canvas.text("SUN:   ${sun_dist_str}", sx + 10.0, 131.0, pal.text_primary, Left, 1))
            c7 = List.append(c6, Canvas.text("EARTH: ${earth_dist_str}", sx + 10.0, 143.0, pal.accent_bright, Left, 1))
            c8 = List.append(c7, Canvas.text("LON:   ${lon_str}", sx + 10.0, 155.0, pal.text_primary, Left, 1))
            c9 = List.append(c8, Canvas.text("MOONS: ${I32.to_str(focused.total_moons)}", sx + 10.0, 167.0, pal.text_muted, Left, 1))
            c10 = List.append(c9, Canvas.rect(sx + 8.0, 180.0, sw - 14.0, 1.0, pal.panel_border))
            List.append(c10, Canvas.text(focused.fact, cx, 187.0, pal.gold, Center, 1))
        }

    a13 = append_button_cap(a12, sx + 12.0, 202.0, "Y", col_btn_y)
    a14 = append_button_cap(a13, sx + 26.0, 202.0, "A", col_btn_a)
    List.append(a14, Canvas.text("PLANET", sx + 42.0, 203.0, pal.text_muted, Left, 1))
}

append_header : List(Canvas.Draw), Palette, Model -> List(Canvas.Draw)
append_header = |acc, pal, m| {
    dot_col = if m.is_live { pal.green } else { pal.gold }
    right_hint = if m.cruise_playing { "[START] PAUSE" } else { "[START] CRUISE" }
    a1 = List.append(acc, Canvas.rect(0.0, 0.0, 384.0, 18.0, pal.header_bg))
    a2 = List.append(a1, Canvas.rect(0.0, 18.0, 384.0, 1.0, pal.header_border))
    a3 = List.append(a2, Canvas.circle(10.0, 9.0, 3.0, dot_col, True))
    a4 = List.append(a3, Canvas.text("SOLAR SYSTEM", 18.0, 6.0, pal.gold, Left, 1))
    a5 = List.append(a4, Canvas.text("REAL-TIME ORRERY", 120.0, 6.0, pal.accent_bright, Left, 1))
    List.append(a5, Canvas.text(right_hint, 378.0, 6.0, pal.text_muted, Right, 1))
}

append_footer : List(Canvas.Draw), Palette, Model, PlanetDef -> List(Canvas.Draw)
append_footer = |acc, pal, m, focused| {
    x_label =
        match m.zoom_mode {
            ZoomPlanet => "SOLAR"
            ZoomInner => "MOONS"
            ZoomAll => if focused.is_inner { "ZOOM " } else { "MOONS" }
        }
    a1 = List.append(acc, Canvas.rect(0.0, 223.0, 384.0, 17.0, pal.footer_bg))
    a2 = List.append(a1, Canvas.rect(0.0, 223.0, 384.0, 1.0, pal.panel_border))
    a3 = List.append(a2, Canvas.text("STICKS:TIME", 6.0, 229.0, pal.gold, Left, 1))
    a4 = append_button_cap(a3, 76.0, 227.0, "X", col_btn_x)
    a5 = List.append(a4, Canvas.text(x_label, 89.0, 229.0, pal.text_muted, Left, 1))
    a6 = append_button_cap(a5, 122.0, 227.0, "B", col_btn_b)
    a7 = List.append(a6, Canvas.text("NOW", 135.0, 229.0, pal.text_muted, Left, 1))
    a8 = append_button_cap(a7, 158.0, 227.0, "Y", col_btn_y)
    a9 = append_button_cap(a8, 170.0, 227.0, "A", col_btn_a)
    List.append(a9, Canvas.text("PLANET  [L/R]SPD  [SEL]LBL", 184.0, 229.0, pal.text_muted, Left, 1))
}

render : Model -> List(Canvas.Draw)
render = |m| {
    pal = palette_for(m.theme)
    earth_pos = compute_planet_pos(planet_at(2), m.sim_epoch_sec)
    focused = planet_at(m.focused_idx)
    f_pos = compute_planet_pos(focused, m.sim_epoch_sec)

    d0 = [Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.bg)]
    d1 = append_stars(d0, m.stars, m.anim_time, 0)

    d2 =
        if m.zoom_mode == ZoomPlanet {
            v1 =
                if focused.id == 2 {
                    append_earth_special_viewport(d1, pal, m.sim_epoch_sec, m.show_labels, earth_pos)
                } else {
                    append_generic_planet_viewport(d1, pal, m.sim_epoch_sec, m.show_labels, focused)
                }
            append_time_stick_gauge(v1, pal, m)
        } else {
            v1 = append_all_orbits(d1, pal, m, 0)
            v2 = append_asteroid_belt(v1, m.zoom_lerp, 0)
            v3 = append_sun(v2, m.anim_time)
            v4 =
                if focused.id == 2 {
                    v3
                } else {
                    ep = project_au(m.zoom_lerp, earth_pos.x_au, earth_pos.y_au)
                    fp = project_au(m.zoom_lerp, f_pos.x_au, f_pos.y_au)
                    if in_viewport(ep.x, ep.y) and in_viewport(fp.x, fp.y) {
                        l1 = List.append(v3, Canvas.alpha(0.4))
                        l2 = List.append(l1, Canvas.line(ep.x, ep.y, fp.x, fp.y, 1.0, pal.accent_bright))
                        List.append(l2, Canvas.alpha(1.0))
                    } else {
                        v3
                    }
                }
            v5 = append_planets(v4, pal, m, 0)
            badge =
                match m.zoom_mode {
                    ZoomAll => "ALL 8 PLANETS"
                    ZoomInner => "INNER (TRUE AU)"
                    ZoomPlanet => "PLANET MOONS"
                }
            v6 = List.append(v5, Canvas.text(badge, 8.0, 24.0, pal.accent_bright, Left, 1))
            append_time_stick_gauge(v6, pal, m)
        }

    d3 = append_sidebar(d2, pal, m, earth_pos, focused, f_pos)
    d4 = append_header(d3, pal, m)
    append_footer(d4, pal, m, focused)
}
