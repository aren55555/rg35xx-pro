platform ""
    requires {
        [Model : model] for game : {
            sprites : Sprite.Sheet,
            audio : Audio.Bank,
            init : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> model,
            update : model, Input.Pad, F32 -> { model : model, sfx : List(Str), music : Str },
            render : model -> List(Canvas.Draw),
            live_audio : model -> Audio.Bank,
            save : model -> Str,
        }
    }
    exposes [Canvas, Input, Color, Sprite, Audio, Save]
    packages {}
    provides {
        "roc_init": init_for_host!,
        "roc_step": step_for_host!,
    }
    hosted {
        "roc_gb_draw_rect": Host.draw_rect!,
        "roc_gb_draw_circle": Host.draw_circle!,
        "roc_gb_draw_line": Host.draw_line!,
        "roc_gb_draw_text": Host.draw_text!,
        "roc_gb_draw_sprite": Host.draw_sprite!,
        "roc_gb_set_alpha": Host.set_alpha!,
        "roc_gb_play_sfx": Host.play_sfx!,
        "roc_gb_set_music": Host.set_music!,
        "roc_gb_register_sprites_pb": Host.register_sprites_pb!,
        "roc_gb_register_audio_pb": Host.register_audio_pb!,
        "roc_gb_save_state": Host.save_state!,
    }
    targets: {
        inputs_dir: "targets/",
        wasm32: {
            inputs: ["host.wasm", app],
            exports: ["gb_init", "gb_step", "gb_alloc_count", "gb_dealloc_count"],
        },
    }

import Audio
import Canvas
import Color
import Host
import Input
import Save
import Sprite

align_code : Canvas.Align -> U32
align_code = |a|
    match a {
        Left => 0
        Center => 1
        Right => 2
    }

anchor_code : Canvas.Anchor -> U32
anchor_code = |a|
    match a {
        TopLeft => 0
        BottomCenter => 1
        Center => 2
    }

emit_draw! : Canvas.Draw => {}
emit_draw! = |cmd|
    match cmd {
        Rect(x, y, w, h, col) => Host.draw_rect!(x, y, w, h, col)
        Circle(x, y, r, col, filled) => Host.draw_circle!(x, y, r, col, filled)
        Line(x1, y1, x2, y2, t, col) => Host.draw_line!(x1, y1, x2, y2, t, col)
        Text(s, x, y, col, align, scale) => Host.draw_text!(s, x, y, col, align_code(align), scale)
        Sprite(id, x, y, anchor, flip, flash, scale) => Host.draw_sprite!(id, x, y, anchor_code(anchor), flip, flash, scale)
        Alpha(a) => Host.set_alpha!(a)
    }

emit_draws! : List(Canvas.Draw) => {}
emit_draws! = |draws| {
    for cmd in draws {
        emit_draw!(cmd)
    }
}

emit_sfx! : List(Str) => {}
emit_sfx! = |cues| {
    for cue in cues {
        Host.play_sfx!(cue)
    }
}

init_for_host! : U32, U32, I64, Str => Box(Model)
init_for_host! = |seed, theme_id, epoch_ms, saved| {
    sprites_pb = Sprite.to_pb(game.sprites)
    if !List.is_empty(sprites_pb) {
        Host.register_sprites_pb!(sprites_pb)
    }
    audio_pb = Audio.to_pb(game.audio)
    if !List.is_empty(audio_pb) {
        Host.register_audio_pb!(audio_pb)
    }
    initial = (game.init)({ seed, theme: Color.theme_from_id(theme_id), epoch_ms, saved })
    emit_draws!((game.render)(initial))
    Box.box(initial)
}

step_for_host! : Box(Model), F32, U32, I32, I32, I32, I32 => Box(Model)
step_for_host! = |boxed, dt_ms, pad_mask, lx, ly, rx, ry| {
    model = Box.unbox(boxed)
    pad = Input.decode_pad(pad_mask, lx, ly, rx, ry)
    res = (game.update)(model, pad, dt_ms)
    live_pb = Audio.to_pb((game.live_audio)(res.model))
    if !List.is_empty(live_pb) {
        Host.register_audio_pb!(live_pb)
    }
    saved = (game.save)(res.model)
    if !Str.is_empty(saved) {
        Host.save_state!(saved)
    }
    Host.set_music!(res.music)
    emit_sfx!(res.sfx)
    emit_draws!((game.render)(res.model))
    Box.box(res.model)
}
