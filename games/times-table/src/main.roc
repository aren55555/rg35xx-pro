app [game] { gb: platform "../../../platforms/gaymboiii-roc/main.roc" }

import gb.Audio
import gb.Canvas
import gb.Color
import gb.Input
import gb.Save
import gb.Sprite

# GAYMBOIII Times Table — 10x10 multiplication grid game ported to pure Roc (wasm-canvas-v1).
#   - Row 1 (1..10) and Column 1 (1..10) are prefilled.
#   - The remaining 81 cells (2x2 through 10x10) are presented in shuffled random order.
#   - Spin 2- or 3-digit place-value wheels (Up/Down digit, Left/Right place, A check, B zero).
#   - X toggles optional upbeat chiptune music.

Cell : { r : U32, c : U32 }

Feedback : [None, Good(Str), Wrong(Str)]

Phase : [Playing, Victory]

TablePalette : {
    bg : U32,
    header_bg : U32,
    header_rule : U32,
    panel_bg : U32,
    panel_border : U32,
    cell_empty : U32,
    cell_header : U32,
    cell_header_hi : U32,
    cell_cross : U32,
    cell_solved : U32,
    cell_solved_text : U32,
    cell_active_bg : U32,
    cell_active_bdr : U32,
    wheel_bg : U32,
    wheel_sel_bg : U32,
    wheel_sel_bdr : U32,
    text_primary : U32,
    text_muted : U32,
    accent : U32,
}

Model : {
    phase : Phase,
    rng : U64,
    theme : Color.Theme,
    queue : List(Cell),
    queue_idx : U64,
    current : Cell,
    solved : List(U32), # 100 entries: index (r-1)*10 + (c-1), 0 = unsolved
    solved_count : U32,
    last_solved : Cell,
    has_last_solved : Bool,
    last_solved_timer : F32,
    d_hundreds : U32,
    d_tens : U32,
    d_ones : U32,
    cursor : U32,
    streak : U32,
    best_streak : U32,
    attempts : U32,
    correct : U32,
    cell_misses : U32,
    elapsed_ms : U32,
    feedback : Feedback,
    feedback_timer : F32,
    shake_timer : F32,
    tick : U32,
    music_on : Bool,
    prev_pad : Input.Pad,
    repeat_dir : I32,
    repeat_timer : F32,
}

game = {
    sprites: Sprite.empty,
    audio: Audio.none,
    init,
    update,
    render,
    live_audio: |_| Audio.none,
    save: |m|
        if m.best_streak > 0 or m.music_on {
            Save.encode([
                Save.u32("best_streak", m.best_streak),
                Save.bool("music", m.music_on),
            ])
        } else {
            Save.none
        },
}

empty_pad : Input.Pad
empty_pad = Input.decode_pad(0, 0, 0, 0, 0)

# ---- PRNG & SHUFFLE (matches Elm Park-Miller/Lehmer LCG exactly) ----

next_rand : U64 -> U64
next_rand = |s| {
    n = (s * 48271 + 12345) % 2147483647
    if n == 0 { 1 } else { n }
}

TaggedCell : { key : U64, cell : Cell }

insert_sorted : List(TaggedCell), TaggedCell, U64, List(TaggedCell), Bool -> List(TaggedCell)
insert_sorted = |src, item, idx, acc, inserted|
    match List.get(src, idx) {
        Ok(cur) =>
            if !inserted and item.key < cur.key {
                insert_sorted(src, item, idx + 1, List.append(List.append(acc, item), cur), True)
            } else {
                insert_sorted(src, item, idx + 1, List.append(acc, cur), inserted)
            }
        Err(_) =>
            if inserted { acc } else { List.append(acc, item) }
    }

build_shuffled_cells : U32, U32, U64, List(TaggedCell) -> { items : List(TaggedCell), rng : U64 }
build_shuffled_cells = |r, c, seed, acc|
    if r > 10 {
        { items: acc, rng: seed }
    } else if c > 10 {
        build_shuffled_cells(r + 1, 2, seed, acc)
    } else {
        k = next_rand(seed)
        sorted = insert_sorted(acc, { key: k, cell: { r, c } }, 0, [], False)
        build_shuffled_cells(r, c + 1, k, sorted)
    }

unwrap_cells : List(TaggedCell), U64, List(Cell) -> List(Cell)
unwrap_cells = |src, idx, acc|
    match List.get(src, idx) {
        Ok(tc) => unwrap_cells(src, idx + 1, List.append(acc, tc.cell))
        Err(_) => acc
    }

make_zeros : U32, List(U32) -> List(U32)
make_zeros = |n, acc|
    if n == 0 { acc } else { make_zeros(n - 1, List.append(acc, 0)) }

set_solved_cell : List(U32), U64, U32, U64, List(U32) -> List(U32)
set_solved_cell = |src, target_idx, val, idx, acc|
    match List.get(src, idx) {
        Ok(cur) => {
            v = if idx == target_idx { val } else { cur }
            set_solved_cell(src, target_idx, val, idx + 1, List.append(acc, v))
        }
        Err(_) => acc
    }

cell_index : U32, U32 -> U64
cell_index = |r, c| ((r - 1) * 10 + (c - 1)).to_u64()

get_solved : List(U32), U32, U32 -> U32
get_solved = |grid, r, c|
    match List.get(grid, cell_index(r, c)) {
        Ok(v) => v
        Err(_) => 0
    }

start_new_table : U64, Color.Theme, Bool -> Model
start_new_table = |seed, theme, music_on| {
    # Warm up LCG 4 times (same as Elm) so small seeds like 42 give uniform shuffles.
    w1 = next_rand(seed)
    w2 = next_rand(w1)
    w3 = next_rand(w2)
    w4 = next_rand(w3)
    res = build_shuffled_cells(2, 2, w4, [])
    cells = unwrap_cells(res.items, 0, [])
    first =
        match List.get(cells, 0) {
            Ok(cell) => cell
            Err(_) => { r: 2, c: 2 }
        }
    {
        phase: Playing,
        rng: res.rng,
        theme,
        queue: cells,
        queue_idx: 1,
        current: first,
        solved: make_zeros(100, []),
        solved_count: 0,
        last_solved: { r: 2, c: 2 },
        has_last_solved: False,
        last_solved_timer: 0.0,
        d_hundreds: 0,
        d_tens: 0,
        d_ones: 0,
        cursor: 0,
        streak: 0,
        best_streak: 0,
        attempts: 0,
        correct: 0,
        cell_misses: 0,
        elapsed_ms: 0,
        feedback: None,
        feedback_timer: 0.0,
        shake_timer: 0.0,
        tick: 0,
        music_on,
        prev_pad: empty_pad,
        repeat_dir: 0,
        repeat_timer: 0.0,
    }
}

init : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> Model
init = |flags| {
    s = if flags.seed == 0 { 1337 } else { flags.seed.to_u64() }
    sd = Save.parse(flags.saved)
    music_on = Save.get_bool(sd, "music", False)
    best_streak = Save.get_u32(sd, "best_streak", 0)
    m = start_new_table(s, flags.theme, music_on)
    { ..m, best_streak }
}

# ---- UPDATE ----

digit_count_for : Cell -> U32
digit_count_for = |cell|
    if cell.r * cell.c >= 100 { 3 } else { 2 }

wheel_value : U32, U32, U32, U32 -> U32
wheel_value = |places, h, t, o|
    if places == 3 { h * 100 + t * 10 + o } else { t * 10 + o }

bump_digit : U32, I32 -> U32
bump_digit = |d, delta|
    if delta > 0 {
        (d + 1) % 10
    } else if delta < 0 {
        (d + 9) % 10
    } else {
        d
    }

clamp_dt : F32 -> F32
clamp_dt = |ms| {
    s = ms / 1000.0
    if s < 0.001 { 0.001 } else if s > 0.05 { 0.05 } else { s }
}

update : Model, Input.Pad, F32 -> { model : Model, sfx : List(Str), music : Str }
update = |m0, p, raw_dt_ms| {
    dt = clamp_dt(raw_dt_ms)
    prev = m0.prev_pad

    # Ignore legacy face-button aliases (A->Up / B,X,Y->Down) so pressing A/B/X
    # never spins the active digit wheel on the same frame as Check / Zero / Sound toggle.
    dpad_up = p.up and !p.a
    prev_dpad_up = prev.up and !prev.a
    dpad_down = p.down and !p.b and !p.x and !p.y
    prev_dpad_down = prev.down and !prev.b and !prev.x and !prev.y

    up_edge = dpad_up and !prev_dpad_up
    down_edge = dpad_down and !prev_dpad_down
    left_edge = p.left and !prev.left
    right_edge = p.right and !prev.right
    a_edge = (p.a and !prev.a) or (p.start and !prev.start)
    b_edge = p.b and !prev.b
    x_edge = p.x and !prev.x

    next_music_on = if x_edge { !m0.music_on } else { m0.music_on }
    sfx_music = if x_edge { ["ui_tick"] } else { [] }

    next_fb_timer = if m0.feedback_timer > dt { m0.feedback_timer - dt } else { 0.0 }
    next_shake = if m0.shake_timer > dt { m0.shake_timer - dt } else { 0.0 }
    next_last_timer = if m0.last_solved_timer > dt { m0.last_solved_timer - dt } else { 0.0 }
    next_fb = if next_fb_timer <= 0.0 { None } else { m0.feedback }

    m1 = {
        ..m0,
        tick: m0.tick + 1,
        feedback_timer: next_fb_timer,
        shake_timer: next_shake,
        last_solved_timer: next_last_timer,
        feedback: next_fb,
        music_on: next_music_on,
        prev_pad: p,
    }

    match m1.phase {
        Victory =>
            if a_edge {
                fresh = start_new_table(m1.rng + 7919, m1.theme, m1.music_on)
                {
                    model: { ..fresh, prev_pad: p },
                    sfx: List.append(sfx_music, "ui_launch"),
                    music: if m1.music_on { "hub" } else { "none" },
                }
            } else {
                {
                    model: m1,
                    sfx: sfx_music,
                    music: if m1.music_on { "win" } else { "none" },
                }
            }

        Playing => {
            dt_ms_i : U32
            dt_ms_i = if raw_dt_ms > 40.0 { 33 } else if raw_dt_ms < 8.0 { 16 } else { 17 }
            m_time = { ..m1, elapsed_ms: m1.elapsed_ms + dt_ms_i }
            places = digit_count_for(m_time.current)

            # Up/Down hold-repeat for fast wheel spinning
            spin =
                if up_edge {
                    { delta: 1, dir: 1, timer: 0.3 }
                } else if down_edge {
                    { delta: -1, dir: -1, timer: 0.3 }
                } else if dpad_up and m_time.repeat_dir == 1 {
                    if m_time.repeat_timer - dt <= 0.0 {
                        { delta: 1, dir: 1, timer: 0.11 }
                    } else {
                        { delta: 0, dir: 1, timer: m_time.repeat_timer - dt }
                    }
                } else if dpad_down and m_time.repeat_dir == -1 {
                    if m_time.repeat_timer - dt <= 0.0 {
                        { delta: -1, dir: -1, timer: 0.11 }
                    } else {
                        { delta: 0, dir: -1, timer: m_time.repeat_timer - dt }
                    }
                } else {
                    { delta: 0, dir: 0, timer: 0.0 }
                }

            c0 = if m_time.cursor >= places { places - 1 } else { m_time.cursor }
            next_cur =
                if left_edge {
                    (c0 + places - 1) % places
                } else if right_edge {
                    (c0 + 1) % places
                } else {
                    c0
                }

            sfx1 = if left_edge or right_edge { List.append(sfx_music, "ui_tick") } else { sfx_music }

            # Apply digit spin or B-zero
            spun =
                if spin.delta != 0 {
                    if places == 3 {
                        if next_cur == 0 {
                            { h: bump_digit(m_time.d_hundreds, spin.delta), t: m_time.d_tens, o: m_time.d_ones, sfx: List.append(sfx1, "ui_move"), dir: spin.dir, timer: spin.timer }
                        } else if next_cur == 1 {
                            { h: m_time.d_hundreds, t: bump_digit(m_time.d_tens, spin.delta), o: m_time.d_ones, sfx: List.append(sfx1, "ui_move"), dir: spin.dir, timer: spin.timer }
                        } else {
                            { h: m_time.d_hundreds, t: m_time.d_tens, o: bump_digit(m_time.d_ones, spin.delta), sfx: List.append(sfx1, "ui_move"), dir: spin.dir, timer: spin.timer }
                        }
                    } else if next_cur == 0 {
                        { h: 0, t: bump_digit(m_time.d_tens, spin.delta), o: m_time.d_ones, sfx: List.append(sfx1, "ui_move"), dir: spin.dir, timer: spin.timer }
                    } else {
                        { h: 0, t: m_time.d_tens, o: bump_digit(m_time.d_ones, spin.delta), sfx: List.append(sfx1, "ui_move"), dir: spin.dir, timer: spin.timer }
                    }
                } else if b_edge {
                    if places == 3 {
                        if next_cur == 0 {
                            { h: 0, t: m_time.d_tens, o: m_time.d_ones, sfx: List.append(sfx1, "ui_back"), dir: 0, timer: 0.0 }
                        } else if next_cur == 1 {
                            { h: m_time.d_hundreds, t: 0, o: m_time.d_ones, sfx: List.append(sfx1, "ui_back"), dir: 0, timer: 0.0 }
                        } else {
                            { h: m_time.d_hundreds, t: m_time.d_tens, o: 0, sfx: List.append(sfx1, "ui_back"), dir: 0, timer: 0.0 }
                        }
                    } else if next_cur == 0 {
                        { h: 0, t: 0, o: m_time.d_ones, sfx: List.append(sfx1, "ui_back"), dir: 0, timer: 0.0 }
                    } else {
                        { h: 0, t: m_time.d_tens, o: 0, sfx: List.append(sfx1, "ui_back"), dir: 0, timer: 0.0 }
                    }
                } else {
                    { h: m_time.d_hundreds, t: m_time.d_tens, o: m_time.d_ones, sfx: sfx1, dir: spin.dir, timer: spin.timer }
                }

            m_digits = {
                ..m_time,
                cursor: next_cur,
                d_hundreds: spun.h,
                d_tens: spun.t,
                d_ones: spun.o,
                repeat_dir: spun.dir,
                repeat_timer: spun.timer,
            }

            if a_edge {
                submit_answer(m_digits, spun.sfx)
            } else {
                {
                    model: m_digits,
                    sfx: spun.sfx,
                    music: if m_digits.music_on { "hub" } else { "none" },
                }
            }
        }
    }
}

submit_answer : Model, List(Str) -> { model : Model, sfx : List(Str), music : Str }
submit_answer = |m, base_sfx| {
    expected = m.current.r * m.current.c
    places = digit_count_for(m.current)
    guess = wheel_value(places, m.d_hundreds, m.d_tens, m.d_ones)

    if guess == expected {
        new_solved = set_solved_cell(m.solved, cell_index(m.current.r, m.current.c), expected, 0, [])
        new_count = m.solved_count + 1
        new_streak = m.streak + 1
        new_best = if new_streak > m.best_streak { new_streak } else { m.best_streak }

        msg_text =
            if (new_streak % 10) == 0 {
                "SUPER ${U32.to_str(new_streak)}X!"
            } else if (new_streak % 5) == 0 {
                "STREAK ${U32.to_str(new_streak)}!"
            } else {
                "NICE!"
            }

        match List.get(m.queue, m.queue_idx) {
            Ok(next_cell) => {
                sfx_cue = if (new_streak % 5) == 0 { "diamond" } else { "coin" }
                {
                    model: {
                        ..m,
                        solved: new_solved,
                        solved_count: new_count,
                        last_solved: m.current,
                        has_last_solved: True,
                        last_solved_timer: 0.85,
                        current: next_cell,
                        queue_idx: m.queue_idx + 1,
                        d_hundreds: 0,
                        d_tens: 0,
                        d_ones: 0,
                        cursor: 0,
                        streak: new_streak,
                        best_streak: new_best,
                        attempts: m.attempts + 1,
                        correct: m.correct + 1,
                        cell_misses: 0,
                        feedback: Good(msg_text),
                        feedback_timer: 0.95,
                        shake_timer: 0.0,
                    },
                    sfx: List.append(base_sfx, sfx_cue),
                    music: if m.music_on { "hub" } else { "none" },
                }
            }

            Err(_) => {
                {
                    model: {
                        ..m,
                        phase: Victory,
                        solved: new_solved,
                        solved_count: new_count,
                        last_solved: m.current,
                        has_last_solved: True,
                        last_solved_timer: 1.2,
                        streak: new_streak,
                        best_streak: new_best,
                        attempts: m.attempts + 1,
                        correct: m.correct + 1,
                        cell_misses: 0,
                        feedback: Good("ALL 81 SOLVED!"),
                        feedback_timer: 2.0,
                    },
                    sfx: List.append(base_sfx, "clear"),
                    music: if m.music_on { "win" } else { "none" },
                }
            }
        }
    } else {
        misses = m.cell_misses + 1
        hint_text =
            if misses >= 2 {
                low = (expected // 10) * 10
                "HINT: ${U32.to_str(low)}-${U32.to_str(low + 9)}"
            } else if guess < expected {
                "TRY HIGHER!"
            } else {
                "TRY LOWER!"
            }
        {
            model: {
                ..m,
                streak: 0,
                attempts: m.attempts + 1,
                cell_misses: misses,
                feedback: Wrong(hint_text),
                feedback_timer: 1.4,
                shake_timer: 0.25,
            },
            sfx: List.append(base_sfx, "ui_locked"),
            music: if m.music_on { "hub" } else { "none" },
        }
    }
}

# ---- RENDERING (384 x 240, exact theme-matched palettes) ----

palette_for : Color.Theme -> TablePalette
palette_for = |theme|
    match theme {
        Ruby => {
            bg: Color.rgb(20, 5, 9),
            header_bg: Color.rgb(46, 10, 18),
            header_rule: Color.rgb(218, 46, 80),
            panel_bg: Color.rgb(31, 7, 14),
            panel_border: Color.rgb(198, 40, 72),
            cell_empty: Color.rgb(40, 11, 19),
            cell_header: Color.rgb(74, 18, 32),
            cell_header_hi: Color.rgb(216, 43, 79),
            cell_cross: Color.rgb(57, 16, 28),
            cell_solved: Color.rgb(23, 66, 52),
            cell_solved_text: Color.rgb(148, 245, 198),
            cell_active_bg: Color.rgb(110, 24, 50),
            cell_active_bdr: Color.rgb(255, 143, 166),
            wheel_bg: Color.rgb(24, 6, 11),
            wheel_sel_bg: Color.rgb(94, 20, 40),
            wheel_sel_bdr: Color.rgb(255, 164, 184),
            text_primary: Color.rgb(255, 244, 246),
            text_muted: Color.rgb(194, 124, 142),
            accent: Color.rgb(255, 107, 138),
        }
        Teal => {
            bg: Color.rgb(4, 22, 17),
            header_bg: Color.rgb(6, 42, 31),
            header_rule: Color.rgb(26, 206, 154),
            panel_bg: Color.rgb(6, 31, 24),
            panel_border: Color.rgb(26, 140, 106),
            cell_empty: Color.rgb(9, 39, 30),
            cell_header: Color.rgb(13, 69, 53),
            cell_header_hi: Color.rgb(20, 158, 118),
            cell_cross: Color.rgb(11, 54, 42),
            cell_solved: Color.rgb(18, 78, 62),
            cell_solved_text: Color.rgb(164, 255, 224),
            cell_active_bg: Color.rgb(14, 98, 74),
            cell_active_bdr: Color.rgb(124, 250, 212),
            wheel_bg: Color.rgb(4, 24, 19),
            wheel_sel_bg: Color.rgb(13, 88, 68),
            wheel_sel_bdr: Color.rgb(140, 252, 224),
            text_primary: Color.rgb(236, 255, 248),
            text_muted: Color.rgb(102, 184, 157),
            accent: Color.rgb(74, 240, 190),
        }
        Forest => {
            bg: Color.rgb(4, 35, 18),
            header_bg: Color.rgb(7, 48, 25),
            header_rule: Color.rgb(38, 186, 98),
            panel_bg: Color.rgb(6, 42, 22),
            panel_border: Color.rgb(26, 110, 60),
            cell_empty: Color.rgb(9, 54, 29),
            cell_header: Color.rgb(16, 78, 42),
            cell_header_hi: Color.rgb(28, 132, 72),
            cell_cross: Color.rgb(13, 68, 36),
            cell_solved: Color.rgb(24, 100, 56),
            cell_solved_text: Color.rgb(176, 251, 200),
            cell_active_bg: Color.rgb(20, 122, 62),
            cell_active_bdr: Color.rgb(134, 244, 174),
            wheel_bg: Color.rgb(4, 35, 18),
            wheel_sel_bg: Color.rgb(18, 110, 56),
            wheel_sel_bdr: Color.rgb(150, 248, 186),
            text_primary: Color.rgb(238, 252, 243),
            text_muted: Color.rgb(104, 172, 128),
            accent: Color.rgb(94, 228, 138),
        }
        Stealth => {
            bg: Color.rgb(8, 9, 11),
            header_bg: Color.rgb(19, 21, 26),
            header_rule: Color.rgb(124, 130, 146),
            panel_bg: Color.rgb(15, 17, 21),
            panel_border: Color.rgb(86, 91, 104),
            cell_empty: Color.rgb(22, 24, 30),
            cell_header: Color.rgb(38, 41, 50),
            cell_header_hi: Color.rgb(86, 92, 107),
            cell_cross: Color.rgb(30, 32, 40),
            cell_solved: Color.rgb(24, 56, 42),
            cell_solved_text: Color.rgb(156, 242, 196),
            cell_active_bg: Color.rgb(50, 54, 66),
            cell_active_bdr: Color.rgb(216, 220, 232),
            wheel_bg: Color.rgb(11, 12, 16),
            wheel_sel_bg: Color.rgb(44, 48, 58),
            wheel_sel_bdr: Color.rgb(226, 230, 242),
            text_primary: Color.rgb(246, 248, 252),
            text_muted: Color.rgb(138, 144, 160),
            accent: Color.rgb(198, 204, 216),
        }
        Purple => {
            bg: Color.rgb(12, 7, 26),
            header_bg: Color.rgb(25, 14, 54),
            header_rule: Color.rgb(118, 66, 224),
            panel_bg: Color.rgb(20, 11, 44),
            panel_border: Color.rgb(104, 60, 194),
            cell_empty: Color.rgb(27, 16, 58),
            cell_header: Color.rgb(48, 27, 100),
            cell_header_hi: Color.rgb(108, 52, 214),
            cell_cross: Color.rgb(38, 21, 80),
            cell_solved: Color.rgb(23, 66, 56),
            cell_solved_text: Color.rgb(156, 245, 206),
            cell_active_bg: Color.rgb(78, 36, 164),
            cell_active_bdr: Color.rgb(214, 182, 255),
            wheel_bg: Color.rgb(16, 8, 36),
            wheel_sel_bg: Color.rgb(68, 30, 146),
            wheel_sel_bdr: Color.rgb(223, 196, 255),
            text_primary: Color.rgb(244, 238, 255),
            text_muted: Color.rgb(150, 126, 200),
            accent: Color.rgb(186, 144, 255),
        }
    }

col_yellow : U32
col_yellow = Color.rgb(255, 224, 68)

col_mint : U32
col_mint = Color.rgb(148, 245, 198)

col_white : U32
col_white = Color.rgb(255, 255, 255)

draw_btn_cap : F32, F32, Str, U32, List(Canvas.Draw) -> List(Canvas.Draw)
draw_btn_cap = |x, y, ch, col, acc| {
    rim = Color.rgb(94, 98, 112)
    fill = Color.rgb(18, 19, 24)
    a1 = List.append(acc, Canvas.rect(x + 1.0, y, 9.0, 9.0, rim))
    a2 = List.append(a1, Canvas.rect(x, y + 1.0, 11.0, 7.0, rim))
    a3 = List.append(a2, Canvas.rect(x + 1.0, y + 1.0, 9.0, 7.0, fill))
    List.append(a3, Canvas.text(ch, x + 3.0, y + 1.0, col, Left, 1))
}

draw_grid_cells : Model, TablePalette, U32, U32, Bool, List(Canvas.Draw) -> List(Canvas.Draw)
draw_grid_cells = |m, pal, r, c, pulse_hi, acc|
    if r > 10 {
        acc
    } else if c > 10 {
        draw_grid_cells(m, pal, r + 1, 1, pulse_hi, acc)
    } else {
        x = (7 + (c - 1) * 23).to_f32()
        y = (24 + (r - 1) * 21).to_f32()
        cx = x + 11.0
        ty = y + 7.0

        is_header = r == 1 or c == 1
        is_playing = m.phase == Playing
        is_active = is_playing and r == m.current.r and c == m.current.c
        is_cross = is_playing and !is_active and (r == m.current.r or c == m.current.c)
        is_just_solved = m.has_last_solved and m.last_solved.r == r and m.last_solved.c == c and m.last_solved_timer > 0.0

        next_acc =
            if is_header {
                is_hi = is_playing and ((r == 1 and c == m.current.c) or (c == 1 and r == m.current.r))
                bg = if is_hi { pal.cell_header_hi } else { pal.cell_header }
                fg = if is_hi { col_yellow } else { pal.text_primary }
                a1 = List.append(acc, Canvas.rect(x, y, 22.0, 20.0, bg))
                List.append(a1, Canvas.text(U32.to_str(r * c), cx, ty, fg, Center, 1))
            } else if is_active {
                bdr = if pulse_hi { col_yellow } else { pal.cell_active_bdr }
                a1 = List.append(acc, Canvas.rect(x, y, 22.0, 20.0, bdr))
                a2 = List.append(a1, Canvas.rect(x + 1.0, y + 1.0, 20.0, 18.0, pal.cell_active_bg))
                List.append(a2, Canvas.text("?", cx, ty, col_yellow, Center, 1))
            } else {
                val = get_solved(m.solved, r, c)
                if val > 0 {
                    bg = if is_just_solved { Color.rgb(40, 134, 94) } else { pal.cell_solved }
                    fg = if is_just_solved { col_white } else { pal.cell_solved_text }
                    a1 = List.append(acc, Canvas.rect(x, y, 22.0, 20.0, bg))
                    List.append(a1, Canvas.text(U32.to_str(val), cx, ty, fg, Center, 1))
                } else {
                    bg = if is_cross { pal.cell_cross } else { pal.cell_empty }
                    List.append(acc, Canvas.rect(x, y, 22.0, 20.0, bg))
                }
            }

        draw_grid_cells(m, pal, r, c + 1, pulse_hi, next_acc)
    }

draw_wheel : F32, F32, F32, U32, Str, Bool, Bool, TablePalette, List(Canvas.Draw) -> List(Canvas.Draw)
draw_wheel = |wx, wy, ww, val, place_label, sel, shaking, pal, acc| {
    wcx = wx + ww / 2.0
    bdr =
        if shaking {
            Color.btn_a
        } else if sel {
            pal.wheel_sel_bdr
        } else {
            pal.panel_border
        }
    bg = if sel { pal.wheel_sel_bg } else { pal.wheel_bg }
    digit_col = if sel { col_white } else { pal.text_primary }

    a1 = List.append(acc, Canvas.rect(wx, wy, ww, 40.0, bdr))
    a2 = List.append(a1, Canvas.rect(wx + 1.0, wy + 1.0, ww - 2.0, 38.0, bg))
    a3 = List.append(a2, Canvas.text(U32.to_str(val), wcx, wy + 10.0, digit_col, Center, 3))
    a4 = List.append(a3, Canvas.text(place_label, wcx, wy + 54.0, pal.text_muted, Center, 1))
    if sel {
        a5 = List.append(a4, Canvas.text("^", wcx, wy - 10.0, col_yellow, Center, 1))
        List.append(a5, Canvas.text("v", wcx, wy + 43.0, col_yellow, Center, 1))
    } else {
        a4
    }
}

draw_input_panel : Model, TablePalette, List(Canvas.Draw) -> List(Canvas.Draw)
draw_input_panel = |m, pal, acc| {
    px : F32
    px = 243.0
    py : F32
    py = 24.0
    pw : F32
    pw = 134.0
    center_x : F32
    center_x = 310.0

    places = digit_count_for(m.current)
    shaking = m.shake_timer > 0.0
    shake_x =
        if shaking {
            if (m.tick % 4) < 2 { 3.0 } else { -3.0 }
        } else {
            0.0
        }

    eq_text = "${U32.to_str(m.current.r)} X ${U32.to_str(m.current.c)}"

    a1 = List.append(acc, Canvas.text("SOLVE", center_x, py + 9.0, pal.text_muted, Center, 1))
    a2 = List.append(a1, Canvas.text(eq_text, center_x, py + 22.0, col_yellow, Center, 2))
    a3 = List.append(a2, Canvas.rect(px + 12.0, py + 42.0, pw - 24.0, 1.0, pal.panel_border))

    wheel_y : F32
    wheel_y = 82.0

    a_wheels =
        if places == 3 {
            sx = center_x - 57.0 + shake_x
            w1 = draw_wheel(sx, wheel_y, 34.0, m.d_hundreds, "100", m.cursor == 0, shaking, pal, a3)
            w2 = draw_wheel(sx + 40.0, wheel_y, 34.0, m.d_tens, "10", m.cursor == 1, shaking, pal, w1)
            draw_wheel(sx + 80.0, wheel_y, 34.0, m.d_ones, "1", m.cursor == 2, shaking, pal, w2)
        } else {
            sx = center_x - 49.0 + shake_x
            w1 = draw_wheel(sx, wheel_y, 44.0, m.d_tens, "10", m.cursor == 0, shaking, pal, a3)
            draw_wheel(sx + 54.0, wheel_y, 44.0, m.d_ones, "1", m.cursor == 1, shaking, pal, w1)
        }

    a_fb =
        match m.feedback {
            Good(s) => List.append(a_wheels, Canvas.text(s, center_x, 150.0, col_mint, Center, 1))
            Wrong(s) => List.append(a_wheels, Canvas.text(s, center_x, 150.0, Color.rgb(255, 110, 122), Center, 1))
            None => List.append(a_wheels, Canvas.text("SPIN WHEELS", center_x, 150.0, pal.text_muted, Center, 1))
        }

    a4 = List.append(a_fb, Canvas.rect(px + 10.0, 164.0, pw - 20.0, 1.0, pal.panel_border))
    a5 = List.append(a4, Canvas.text("[^ v] DIGIT", center_x, 172.0, pal.text_muted, Center, 1))
    a6 = List.append(a5, Canvas.text("[< >] PLACE", center_x, 184.0, pal.text_muted, Center, 1))
    a7 = draw_btn_cap(px + 16.0, 199.0, "A", Color.btn_a, a6)
    a8 = List.append(a7, Canvas.text("CHECK", px + 31.0, 200.0, pal.text_primary, Left, 1))
    a9 = draw_btn_cap(px + 78.0, 199.0, "B", Color.btn_b, a8)
    a10 = List.append(a9, Canvas.text("ZERO", px + 93.0, 200.0, pal.text_primary, Left, 1))
    a11 = draw_btn_cap(px + 38.0, 216.0, "M", Color.rgb(234, 236, 240), a10)
    List.append(a11, Canvas.text("OS MENU", px + 53.0, 217.0, pal.text_muted, Left, 1))
}

draw_victory_panel : Model, TablePalette, List(Canvas.Draw) -> List(Canvas.Draw)
draw_victory_panel = |m, pal, acc| {
    px : F32
    px = 243.0
    py : F32
    py = 24.0
    pw : F32
    pw = 134.0
    center_x : F32
    center_x = 310.0

    acc_pct = if m.attempts > 0 { (m.correct * 100 + m.attempts // 2) // m.attempts } else { 100 }
    total_secs = m.elapsed_ms // 1000
    mins = total_secs // 60
    secs = total_secs % 60
    sec_pad = if secs < 10 { "0${U32.to_str(secs)}" } else { U32.to_str(secs) }
    time_str = "TIME ${U32.to_str(mins)}:${sec_pad}"

    a1 = List.append(acc, Canvas.text("TABLE", center_x, py + 18.0, col_yellow, Center, 2))
    a2 = List.append(a1, Canvas.text("COMPLETE!", center_x, py + 38.0, col_mint, Center, 2))
    a3 = List.append(a2, Canvas.rect(px + 12.0, py + 62.0, pw - 24.0, 1.0, pal.panel_border))
    a4 = List.append(a3, Canvas.text("ACCURACY", center_x, py + 76.0, pal.text_muted, Center, 1))
    a5 = List.append(a4, Canvas.text("${U32.to_str(acc_pct)}%", center_x, py + 88.0, pal.text_primary, Center, 2))
    a6 = List.append(a5, Canvas.text("BEST STREAK", center_x, py + 114.0, pal.text_muted, Center, 1))
    a7 = List.append(a6, Canvas.text(U32.to_str(m.best_streak), center_x, py + 126.0, col_yellow, Center, 2))
    a8 = List.append(a7, Canvas.text(time_str, center_x, py + 152.0, pal.accent, Center, 1))
    a9 = List.append(a8, Canvas.rect(px + 12.0, py + 170.0, pw - 24.0, 1.0, pal.panel_border))
    a10 = draw_btn_cap(px + 20.0, py + 184.0, "A", Color.btn_a, a9)
    List.append(a10, Canvas.text("PLAY AGAIN", px + 35.0, py + 185.0, pal.text_primary, Left, 1))
}

render : Model -> List(Canvas.Draw)
render = |m| {
    pal = palette_for(m.theme)
    prog_str = "${U32.to_str(m.solved_count)}/81"
    streak_str = "STREAK ${U32.to_str(m.streak)}"
    streak_col =
        if m.streak >= 5 {
            col_yellow
        } else if m.streak >= 3 {
            col_mint
        } else {
            pal.text_muted
        }
    music_str = if m.music_on { "SND ON" } else { "SND OFF" }

    pulse_half = (m.tick % 36) < 18

    d0 = [
        Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.bg),
        Canvas.rect(0.0, 0.0, 384.0, 20.0, pal.header_bg),
        Canvas.rect(0.0, 20.0, 384.0, 1.0, pal.header_rule),
        Canvas.text("TIMES TABLE", 8.0, 7.0, pal.text_primary, Left, 1),
        Canvas.text(prog_str, 126.0, 7.0, pal.accent, Left, 1),
        Canvas.text(streak_str, 194.0, 7.0, streak_col, Left, 1),
    ]
    d1 = draw_btn_cap(318.0, 6.0, "X", Color.btn_x, d0)
    d2 = List.append(d1, Canvas.text(music_str, 332.0, 7.0, pal.text_muted, Left, 1))
    d3 = draw_grid_cells(m, pal, 1, 1, pulse_half, d2)

    d4 = List.append(d3, Canvas.rect(243.0, 24.0, 134.0, 209.0, pal.panel_border))
    d5 = List.append(d4, Canvas.rect(244.0, 25.0, 132.0, 207.0, pal.panel_bg))

    match m.phase {
        Victory => draw_victory_panel(m, pal, d5)
        Playing => draw_input_panel(m, pal, d5)
    }
}
