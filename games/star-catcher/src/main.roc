app [game] { gb: platform "../../../platforms/gaymboiii-roc/main.roc" }

import gb.Audio
import gb.Canvas
import gb.Color
import gb.Input
import gb.Save
import gb.Sprite

# STAR CATCHER — Flagship Roc -> wasm-canvas-v1 arcade showcase!
# Smooth inertia flight (D-Pad or Left Stick), [A] Hyper-Dash burst with fading trail,
# combo chains on Golden Stars & Bonus Gems, dodging bouncing space rocks, and live FPS HUD.

TrailDot : { x : F32, y : F32, life : U32 }

Rock : { x : F32, y : F32, vx : F32, vy : F32, rad : F32 }

Spark : { x : F32, y : F32, vx : F32, vy : F32, life : U32, col : U32 }

StarBg : { x : F32, y : F32, speed : F32, bright : Bool }

Model : {
    theme : Color.Theme,
    px : F32,
    py : F32,
    vx : F32,
    vy : F32,
    facing_left : Bool,
    dash_timer : U32,
    dash_cd : U32,
    hit_flash : U32,
    shake : U32,
    star_x : F32,
    star_y : F32,
    gem_active : Bool,
    gem_x : F32,
    gem_y : F32,
    gem_timer : U32,
    rocks : List(Rock),
    trail : List(TrailDot),
    sparks : List(Spark),
    bg_stars : List(StarBg),
    score : U32,
    best : U32,
    combo : U32,
    combo_timer : U32,
    tick : U32,
    fps_smooth : F32,
    rng : U32,
    prev_a : Bool,
    prev_b : Bool,
}

game = {
    sprites: star_sprites,
    audio: star_audio,
    init,
    update,
    render,
    live_audio: |_| Audio.none,
    save: |m| if m.best > 0 { Save.encode([Save.u32("best", m.best)]) } else { Save.none },
}

star_sprites : Sprite.Sheet
star_sprites =
    Sprite.sheet(
        [
            Sprite.swatch("k", "#120926"),
            Sprite.swatch("y", "#ffd84d"),
            Sprite.swatch("w", "#fff8d6"),
            Sprite.swatch("o", "#e68a00"),
            Sprite.swatch("t", "#38e8d8"),
            Sprite.swatch("p", "#b37aff"),
            Sprite.swatch("r", "#ff5c8a"),
            Sprite.swatch("g", "#8a94ad"),
            Sprite.swatch("d", "#515a70"),
        ],
        [
            Sprite.define(
                "ship",
                [
                    "....kk....",
                    "...kttk...",
                    "..ktwwtk..",
                    ".ktpppptk.",
                    "ktppwwpptk",
                    "kppppppppk",
                    ".kppkkppk.",
                    ".ko.kk.ok.",
                    "..o....o..",
                ],
            ),
            Sprite.define(
                "star",
                [
                    "...yy...",
                    "...wy...",
                    ".yywyyy.",
                    "ywwyyyyo",
                    ".yyyyyo.",
                    "..yyyy..",
                    ".yy..yy.",
                    ".o....o.",
                ],
            ),
            Sprite.define(
                "gem",
                [
                    "...kk...",
                    "..krrk..",
                    ".krwwrk.",
                    "krwrrrrk",
                    ".krrrrk.",
                    "..krrk..",
                    "...kk...",
                ],
            ),
            Sprite.define(
                "rock",
                [
                    "..kkkk..",
                    ".kggggk.",
                    "kggwggdk",
                    "kggggddk",
                    "kgdddddk",
                    ".kddddk.",
                    "..kkkk..",
                ],
            ),
        ],
    )

star_audio : Audio.Bank
star_audio =
    Audio.bank(
        [
            # 8-bar (64-step) Lydian Space Odyssey — lush floating nebula pads,
            # sparkling starlight arpeggios, warm analog synth bass, and dotted-8th space echo!
            # Harmony: Fmaj7#11 -> G6 -> Am9 -> Em7 | Dm9 -> Em7 -> Fmaj7#11 -> G13
            Audio.space_song({
                name: "cosmic",
                bpm: 118,
                bass: [
                    41, 0, 53, 0, 41, 0, 48, 53,
                    43, 0, 55, 0, 43, 0, 50, 55,
                    45, 0, 57, 0, 45, 0, 52, 57,
                    40, 0, 52, 0, 40, 0, 47, 52,
                    38, 0, 50, 0, 38, 0, 45, 50,
                    40, 0, 52, 0, 40, 0, 47, 52,
                    41, 0, 53, 0, 41, 0, 48, 53,
                    43, 0, 55, 0, 43, 0, 50, 0,
                ],
                lead: [
                    76, 0, 0, 83, 0, 81, 0, 79,
                    74, 0, 0, 79, 0, 81, 83, 0,
                    84, 0, 0, 83, 0, 79, 0, 76,
                    79, 0, 76, 0, 74, 0, 76, 0,
                    81, 0, 0, 84, 0, 86, 0, 84,
                    83, 0, 0, 79, 0, 81, 83, 0,
                    88, 0, 0, 86, 0, 84, 0, 83,
                    81, 0, 79, 0, 74, 0, 0, 0,
                ],
                pad: [
                    57, 0, 0, 0, 64, 0, 0, 0,
                    59, 0, 0, 0, 64, 0, 0, 0,
                    60, 0, 0, 0, 71, 0, 0, 0,
                    59, 0, 0, 0, 62, 0, 0, 0,
                    53, 0, 0, 0, 64, 0, 0, 0,
                    55, 0, 0, 0, 62, 0, 0, 0,
                    57, 0, 0, 0, 71, 0, 0, 0,
                    59, 0, 0, 0, 62, 0, 0, 0,
                ],
                arp: [
                    65, 69, 72, 76, 83, 76, 72, 69,
                    67, 71, 74, 76, 81, 76, 74, 71,
                    69, 72, 76, 79, 83, 79, 76, 72,
                    64, 67, 71, 74, 79, 74, 71, 67,
                    62, 65, 69, 72, 76, 72, 69, 65,
                    64, 67, 71, 74, 79, 74, 71, 67,
                    65, 69, 72, 76, 83, 76, 72, 69,
                    67, 71, 74, 79, 81, 79, 74, 71,
                ],
                hihat_step: 4,
            }),
        ],
    )

next_rng : U32 -> U32
next_rng = |s| ((s % 44000) * 48271 + 12345) % 2147483647

clamp_f32 : F32, F32, F32 -> F32
clamp_f32 = |lo, hi, v|
    if v < lo {
        lo
    } else if v > hi {
        hi
    } else {
        v
    }

make_bg_stars : U32, U32, List(StarBg) -> List(StarBg)
make_bg_stars = |rem, seed, acc|
    if rem == 0 {
        acc
    } else {
        r1 = next_rng(seed)
        r2 = next_rng(r1)
        r3 = next_rng(r2)
        spd = 0.25 + (r3 % 4).to_f32() * 0.22
        st : StarBg
        st = {
            x: (r1 % 384).to_f32(),
            y: 26.0 + (r2 % 204).to_f32(),
            speed: spd,
            bright: (r3 % 3) == 0,
        }
        make_bg_stars(rem - 1, r3, List.append(acc, st))
    }

make_rocks : U32, U32, List(Rock) -> List(Rock)
make_rocks = |rem, seed, acc|
    if rem == 0 {
        acc
    } else {
        r1 = next_rng(seed)
        r2 = next_rng(r1)
        r3 = next_rng(r2)
        r4 = next_rng(r3)
        rx = if (rem % 2) == 0 { 36.0 + (r1 % 90).to_f32() } else { 258.0 + (r1 % 90).to_f32() }
        ry = 44.0 + (r2 % 156).to_f32()
        vx = ((r3 % 5).to_f32() - 2.0) * 0.55 + (if (r3 % 2) == 0 { 0.45 } else { -0.45 })
        vy = ((r4 % 5).to_f32() - 2.0) * 0.55 + (if (r4 % 2) == 0 { 0.35 } else { -0.35 })
        rock : Rock
        rock = { x: rx, y: ry, vx, vy, rad: 8.0 }
        make_rocks(rem - 1, r4, List.append(acc, rock))
    }

init : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> Model
init = |flags| {
    s0 = if flags.seed == 0 { 314159 } else { flags.seed }
    r1 = next_rng(s0)
    r2 = next_rng(r1)
    saved_data = Save.parse(flags.saved)
    saved_best = Save.get_u32(saved_data, "best", 0)
    {
        theme: flags.theme,
        px: 192.0,
        py: 128.0,
        vx: 0.0,
        vy: 0.0,
        facing_left: False,
        dash_timer: 0,
        dash_cd: 0,
        hit_flash: 0,
        shake: 0,
        star_x: 288.0,
        star_y: 88.0,
        gem_active: False,
        gem_x: 96.0,
        gem_y: 168.0,
        gem_timer: 0,
        rocks: make_rocks(4, r1, []),
        trail: [],
        sparks: [],
        bg_stars: make_bg_stars(26, r2, []),
        score: 0,
        best: saved_best,
        combo: 1,
        combo_timer: 0,
        tick: 0,
        fps_smooth: 60.0,
        rng: r2,
        prev_a: False,
        prev_b: False,
    }
}

step_bg : List(StarBg), U64, List(StarBg) -> List(StarBg)
step_bg = |src, idx, acc|
    match List.get(src, idx) {
        Ok(st) => {
            nx = if st.x - st.speed < 0.0 { 383.0 } else { st.x - st.speed }
            step_bg(src, idx + 1, List.append(acc, { ..st, x: nx }))
        }
        Err(_) => acc
    }

step_rocks : List(Rock), U64, List(Rock) -> List(Rock)
step_rocks = |src, idx, acc|
    match List.get(src, idx) {
        Ok(rk) => {
            nx0 = rk.x + rk.vx
            ny0 = rk.y + rk.vy
            nvx = if nx0 < 14.0 or nx0 > 370.0 { 0.0 - rk.vx } else { rk.vx }
            nvy = if ny0 < 34.0 or ny0 > 214.0 { 0.0 - rk.vy } else { rk.vy }
            step_rocks(src, idx + 1, List.append(acc, { ..rk, x: rk.x + nvx, y: rk.y + nvy, vx: nvx, vy: nvy }))
        }
        Err(_) => acc
    }

check_rock_hit : List(Rock), U64, F32, F32 -> Bool
check_rock_hit = |src, idx, px, py|
    match List.get(src, idx) {
        Ok(rk) => {
            dx = rk.x - px
            dy = rk.y - py
            if dx * dx + dy * dy < 256.0 {
                True
            } else {
                check_rock_hit(src, idx + 1, px, py)
            }
        }
        Err(_) => False
    }

step_trail : List(TrailDot), U64, List(TrailDot) -> List(TrailDot)
step_trail = |src, idx, acc|
    match List.get(src, idx) {
        Ok(d) =>
            if d.life <= 1 {
                step_trail(src, idx + 1, acc)
            } else {
                step_trail(src, idx + 1, List.append(acc, { ..d, life: d.life - 1 }))
            }
        Err(_) => acc
    }

step_sparks : List(Spark), U64, List(Spark) -> List(Spark)
step_sparks = |src, idx, acc|
    match List.get(src, idx) {
        Ok(sp) =>
            if sp.life <= 1 {
                step_sparks(src, idx + 1, acc)
            } else {
                step_sparks(
                    src,
                    idx + 1,
                    List.append(acc, { ..sp, x: sp.x + sp.vx, y: sp.y + sp.vy, life: sp.life - 1 }),
                )
            }
        Err(_) => acc
    }

spawn_burst : F32, F32, U32, List(Spark) -> List(Spark)
spawn_burst = |cx, cy, col, acc| {
    a1 = List.append(acc, { x: cx, y: cy, vx: 2.2, vy: 0.0, life: 16, col })
    a2 = List.append(a1, { x: cx, y: cy, vx: -2.2, vy: 0.0, life: 16, col })
    a3 = List.append(a2, { x: cx, y: cy, vx: 0.0, vy: 2.2, life: 16, col })
    a4 = List.append(a3, { x: cx, y: cy, vx: 0.0, vy: -2.2, life: 16, col })
    a5 = List.append(a4, { x: cx, y: cy, vx: 1.6, vy: 1.6, life: 14, col })
    a6 = List.append(a5, { x: cx, y: cy, vx: -1.6, vy: 1.6, life: 14, col })
    a7 = List.append(a6, { x: cx, y: cy, vx: 1.6, vy: -1.6, life: 14, col })
    List.append(a7, { x: cx, y: cy, vx: -1.6, vy: -1.6, life: 14, col })
}

update : Model, Input.Pad, F32 -> { model : Model, sfx : List(Str), music : Str }
update = |m, pad, dt_ms| {
    a_pressed = pad.a and !m.prev_a
    b_pressed = pad.b and !m.prev_b

    safe_dt = if dt_ms < 4.0 { 16.666 } else if dt_ms > 50.0 { 50.0 } else { dt_ms }
    inst_fps = 1000.0 / safe_dt
    next_fps = m.fps_smooth * 0.9 + inst_fps * 0.1

    if b_pressed {
        fresh = init({ seed: next_rng(m.rng), theme: m.theme, epoch_ms: 0, saved: "" })
        {
            model: { ..fresh, best: m.best, prev_a: pad.a, prev_b: pad.b, fps_smooth: next_fps },
            sfx: ["ui_back"],
            music: "cosmic",
        }
    } else {
        # Smooth D-Pad + Left Analog Stick input
        ax_d = (if pad.right { 1.0 } else { 0.0 }) - (if pad.left { 1.0 } else { 0.0 })
        ay_d = (if pad.down { 1.0 } else { 0.0 }) - (if pad.up { 1.0 } else { 0.0 })
        ax = if ax_d != 0.0 { ax_d } else if pad.lx > 0.2 or pad.lx < -0.2 { pad.lx } else { 0.0 }
        ay = if ay_d != 0.0 { ay_d } else if pad.ly > 0.2 or pad.ly < -0.2 { pad.ly } else { 0.0 }

        dashing_now = a_pressed and m.dash_cd == 0
        next_dash_timer = if dashing_now { 10 } else if m.dash_timer > 0 { m.dash_timer - 1 } else { 0 }
        next_dash_cd = if dashing_now { 22 } else if m.dash_cd > 0 { m.dash_cd - 1 } else { 0 }

        accel : F32
        accel = if next_dash_timer > 0 { 1.45 } else { 0.58 }
        drag : F32
        drag = if next_dash_timer > 0 { 0.86 } else { 0.84 }

        dash_boost_x = if dashing_now and ax == 0.0 and ay == 0.0 { if m.facing_left { -4.5 } else { 4.5 } } else if dashing_now { ax * 4.5 } else { 0.0 }
        dash_boost_y = if dashing_now { ay * 4.5 } else { 0.0 }

        nvx = clamp_f32(-6.5, 6.5, (m.vx + ax * accel + dash_boost_x) * drag)
        nvy = clamp_f32(-6.5, 6.5, (m.vy + ay * accel + dash_boost_y) * drag)
        npx = clamp_f32(16.0, 368.0, m.px + nvx)
        npy = clamp_f32(34.0, 214.0, m.py + nvy)

        next_facing = if ax < -0.1 { True } else if ax > 0.1 { False } else { m.facing_left }

        next_bg = step_bg(m.bg_stars, 0, [])
        next_rocks = step_rocks(m.rocks, 0, [])

        # Star & Bonus Gem collision
        sdx = npx - m.star_x
        sdy = npy - m.star_y
        caught_star = (sdx * sdx + sdy * sdy) < 361.0

        gdx = npx - m.gem_x
        gdy = npy - m.gem_y
        caught_gem = m.gem_active and (gdx * gdx + gdy * gdy) < 361.0

        # Bouncing rock collision (immune while hyper-dashing!)
        hit_rock = next_dash_timer == 0 and m.hit_flash == 0 and check_rock_hit(next_rocks, 0, npx, npy)

        r1 = next_rng(m.rng)
        r2 = next_rng(r1)
        r3 = next_rng(r2)
        r4 = next_rng(r3)

        next_star_x = if caught_star { 32.0 + (r1 % 320).to_f32() } else { m.star_x }
        next_star_y = if caught_star { 44.0 + (r2 % 158).to_f32() } else { m.star_y }

        spawn_gem = caught_star and !m.gem_active and (r3 % 3) == 0
        next_gem_active =
            if caught_gem {
                False
            } else if spawn_gem {
                True
            } else if m.gem_active and m.gem_timer <= 1 {
                False
            } else {
                m.gem_active
            }
        next_gem_x = if spawn_gem { 36.0 + (r3 % 312).to_f32() } else { m.gem_x }
        next_gem_y = if spawn_gem { 46.0 + (r4 % 154).to_f32() } else { m.gem_y }
        next_gem_timer =
            if spawn_gem {
                320
            } else if next_gem_active and m.gem_timer > 0 {
                m.gem_timer - 1
            } else {
                0
            }

        # Combo & Score
        next_combo =
            if hit_rock {
                1
            } else if caught_star or caught_gem {
                if m.combo < 9 { m.combo + 1 } else { 9 }
            } else if m.combo_timer <= 1 {
                1
            } else {
                m.combo
            }

        next_combo_timer =
            if hit_rock {
                0
            } else if caught_star or caught_gem {
                210
            } else if m.combo_timer > 0 {
                m.combo_timer - 1
            } else {
                0
            }

        gained = (if caught_star { 10 * m.combo } else { 0 }) + (if caught_gem { 50 * m.combo } else { 0 })
        next_score = m.score + gained
        next_best = if next_score > m.best { next_score } else { m.best }

        # Trail & particle sparks
        base_trail = step_trail(m.trail, 0, [])
        next_trail =
            if next_dash_timer > 0 or (m.tick % 2) == 0 {
                List.append(base_trail, { x: m.px, y: m.py, life: if next_dash_timer > 0 { 14 } else { 8 } })
            } else {
                base_trail
            }

        sp0 = step_sparks(m.sparks, 0, [])
        sp1 = if caught_star { spawn_burst(m.star_x, m.star_y, Color.gold, sp0) } else { sp0 }
        sp2 = if caught_gem { spawn_burst(m.gem_x, m.gem_y, Color.coral, sp1) } else { sp1 }
        next_sparks = if hit_rock { spawn_burst(npx, npy, Color.coral, sp2) } else { sp2 }

        sfx0 = if dashing_now { ["boost"] } else { [] }
        sfx1 = if caught_star { List.append(sfx0, "coin") } else { sfx0 }
        sfx2 = if caught_gem { List.append(sfx1, "diamond") } else { sfx1 }
        sfx3 = if hit_rock { List.append(sfx2, "hurt") } else { sfx2 }

        {
            model: {
                ..m,
                px: npx,
                py: npy,
                vx: if hit_rock { 0.0 - nvx * 1.4 } else { nvx },
                vy: if hit_rock { 0.0 - nvy * 1.4 } else { nvy },
                facing_left: next_facing,
                dash_timer: next_dash_timer,
                dash_cd: next_dash_cd,
                hit_flash: if hit_rock { 28 } else if m.hit_flash > 0 { m.hit_flash - 1 } else { 0 },
                shake: if hit_rock { 10 } else if m.shake > 0 { m.shake - 1 } else { 0 },
                star_x: next_star_x,
                star_y: next_star_y,
                gem_active: next_gem_active,
                gem_x: next_gem_x,
                gem_y: next_gem_y,
                gem_timer: next_gem_timer,
                rocks: next_rocks,
                trail: next_trail,
                sparks: next_sparks,
                bg_stars: next_bg,
                score: next_score,
                best: next_best,
                combo: next_combo,
                combo_timer: next_combo_timer,
                tick: m.tick + 1,
                fps_smooth: next_fps,
                rng: if caught_star or spawn_gem { r4 } else { r1 },
                prev_a: pad.a,
                prev_b: pad.b,
            },
            sfx: sfx3,
            music: "cosmic",
        }
    }
}

draw_bg_stars : List(StarBg), U64, U32, U32, List(Canvas.Draw) -> List(Canvas.Draw)
draw_bg_stars = |src, idx, dim_col, hi_col, acc|
    match List.get(src, idx) {
        Ok(st) => {
            col = if st.bright { hi_col } else { dim_col }
            sz = if st.bright { 2.0 } else { 1.0 }
            draw_bg_stars(src, idx + 1, dim_col, hi_col, List.append(acc, Canvas.rect(st.x, st.y, sz, sz, col)))
        }
        Err(_) => acc
    }

draw_trail : List(TrailDot), U64, U32, List(Canvas.Draw) -> List(Canvas.Draw)
draw_trail = |src, idx, col, acc|
    match List.get(src, idx) {
        Ok(d) => {
            rad = d.life.to_f32() * 0.45
            draw_trail(src, idx + 1, col, List.append(acc, Canvas.circle(d.x, d.y, rad, col, True)))
        }
        Err(_) => acc
    }

draw_rocks : List(Rock), U64, F32, List(Canvas.Draw) -> List(Canvas.Draw)
draw_rocks = |src, idx, ox, acc|
    match List.get(src, idx) {
        Ok(rk) =>
            draw_rocks(
                src,
                idx + 1,
                ox,
                List.append(acc, Canvas.sprite("rock", rk.x + ox, rk.y, Center, False, False, 2.0)),
            )
        Err(_) => acc
    }

draw_sparks : List(Spark), U64, List(Canvas.Draw) -> List(Canvas.Draw)
draw_sparks = |src, idx, acc|
    match List.get(src, idx) {
        Ok(sp) =>
            draw_sparks(
                src,
                idx + 1,
                List.append(acc, Canvas.rect(sp.x - 1.0, sp.y - 1.0, 3.0, 3.0, sp.col)),
            )
        Err(_) => acc
    }

draw_btn_cap : F32, F32, Str, U32, List(Canvas.Draw) -> List(Canvas.Draw)
draw_btn_cap = |x, y, label, col, acc| {
    rim = Color.rgb(94, 98, 112)
    fill = Color.rgb(18, 19, 24)
    a1 = List.append(acc, Canvas.rect(x + 1.0, y, 9.0, 9.0, fill))
    a2 = List.append(a1, Canvas.rect(x, y + 1.0, 11.0, 7.0, fill))
    a3 = List.append(a2, Canvas.rect(x + 1.0, y, 9.0, 1.0, rim))
    a4 = List.append(a3, Canvas.rect(x + 1.0, y + 8.0, 9.0, 1.0, rim))
    a5 = List.append(a4, Canvas.rect(x, y + 1.0, 1.0, 7.0, rim))
    a6 = List.append(a5, Canvas.rect(x + 10.0, y + 1.0, 1.0, 7.0, rim))
    List.append(a6, Canvas.text(label, x + 3.0, y + 1.0, col, Left, 1))
}

render : Model -> List(Canvas.Draw)
render = |m| {
    pal = Color.palette(m.theme)
    ox = if m.shake > 0 { if (m.shake % 2) == 0 { 2.5 } else { -2.5 } } else { 0.0 }
    fps_int = if m.fps_smooth > 58.5 { 60 } else if m.fps_smooth > 50.0 { 55 } else { 45 }

    combo_w = (m.combo_timer.to_f32() / 210.0) * 68.0
    star_ring = 11.0 + (if (m.tick % 32) < 16 { (m.tick % 16).to_f32() * 0.25 } else { (16 - (m.tick % 16)).to_f32() * 0.25 })

    d0 = [
        Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.bg),
    ]
    d1 = draw_bg_stars(m.bg_stars, 0, pal.accent_soft, pal.muted, d0)

    # Header bar + live combo & FPS badges
    d2 = List.append(d1, Canvas.rect(0.0, 0.0, 384.0, 22.0, pal.header))
    d3 = List.append(d2, Canvas.rect(0.0, 21.0, 384.0, 1.0, pal.accent))
    d4 = List.append(d3, Canvas.text("STAR CATCHER", 8.0, 7.0, pal.text, Left, 1))
    d5 = List.append(d4, Canvas.rect(92.0, 5.0, 32.0, 11.0, pal.accent_soft))
    d6 = List.append(d5, Canvas.text("WASM", 108.0, 7.0, Color.teal, Center, 1))
    d7 = List.append(d6, Canvas.text("${U32.to_str(fps_int)}FPS", 156.0, 7.0, pal.muted, Center, 1))
    d8 = List.append(d7, Canvas.text("X${U32.to_str(m.combo)}", 200.0, 7.0, Color.gold, Left, 1))
    d9 = List.append(d8, Canvas.rect(218.0, 8.0, 68.0, 5.0, pal.bg))
    d10 = List.append(d9, Canvas.rect(218.0, 8.0, combo_w, 5.0, Color.gold))
    d11 = List.append(d10, Canvas.text("SCORE ${U32.to_str(m.score)}", 376.0, 7.0, Color.gold_bright, Right, 1))

    # Playfield entities
    d12 = draw_trail(m.trail, 0, if m.dash_timer > 0 { Color.teal } else { pal.accent_soft }, d11)
    d13 = List.append(d12, Canvas.circle(m.star_x + ox, m.star_y, star_ring, Color.gold, False))
    d14 = List.append(d13, Canvas.sprite("star", m.star_x + ox, m.star_y, Center, False, False, 2.0))

    d15 =
        if m.gem_active {
            g1 = List.append(d14, Canvas.circle(m.gem_x + ox, m.gem_y, 12.0, Color.coral, False))
            List.append(g1, Canvas.sprite("gem", m.gem_x + ox, m.gem_y, Center, False, (m.tick % 16) < 4, 2.0))
        } else {
            d14
        }

    d16 = draw_rocks(m.rocks, 0, ox, d15)
    d17 = draw_sparks(m.sparks, 0, d16)

    # Player ship + dash aura
    d18 =
        if m.dash_timer > 0 {
            List.append(d17, Canvas.circle(m.px + ox, m.py, 15.0 + m.dash_timer.to_f32() * 0.7, Color.teal, False))
        } else {
            d17
        }
    ship_flash = m.dash_timer > 6 or (m.hit_flash > 0 and (m.hit_flash % 6) < 3)
    d19 = List.append(d18, Canvas.sprite("ship", m.px + ox, m.py, Center, m.facing_left, ship_flash, 2.0))

    # Footer bar with physical RG35XX Pro color-coded caps
    d20 = List.append(d19, Canvas.rect(0.0, 222.0, 384.0, 18.0, pal.header))
    d21 = List.append(d20, Canvas.rect(0.0, 222.0, 384.0, 1.0, pal.accent_soft))
    d22 = List.append(d21, Canvas.text("DPAD/STICK FLY", 10.0, 228.0, pal.muted, Left, 1))
    d23 = draw_btn_cap(118.0, 227.0, "A", Color.btn_a, d22)
    d24 = List.append(d23, Canvas.text("DASH!", 133.0, 228.0, Color.teal, Left, 1))
    d25 = draw_btn_cap(186.0, 227.0, "B", Color.btn_b, d24)
    d26 = List.append(d25, Canvas.text("RESET", 201.0, 228.0, pal.text, Left, 1))
    List.append(d26, Canvas.text("BEST ${U32.to_str(m.best)}", 374.0, 228.0, Color.gold, Right, 1))
}
