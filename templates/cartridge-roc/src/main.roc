app [game] { gb: platform "../../../platforms/gaymboiii-roc/main.roc" }

import gb.Audio
import gb.Canvas
import gb.Color
import gb.Input
import gb.Save
import gb.Sprite

Model : {
    theme : Color.Theme,
    x : F32,
    y : F32,
    score : U32,
    prev_a : Bool,
    prev_b : Bool,
}

game = {
    sprites: my_sprites,
    audio: Audio.none,
    init,
    update,
    render,
    live_audio: |_| Audio.none,
    save: |m| if m.score > 0 { Save.encode([Save.u32("score", m.score)]) } else { Save.none },
}

my_sprites : Sprite.Sheet
my_sprites =
    Sprite.sheet(
        [
            Sprite.swatch("y", "#ffd84d"),
            Sprite.swatch("w", "#fff6cc"),
            Sprite.swatch("o", "#e68a00"),
        ],
        [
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
        ],
    )

init : { seed : U32, theme : Color.Theme, epoch_ms : I64, saved : Str } -> Model
init = |flags| {
    sd = Save.parse(flags.saved)
    {
        theme: flags.theme,
        x: 192.0,
        y: 120.0,
        score: Save.get_u32(sd, "score", 0),
        prev_a: False,
        prev_b: False,
    }
}

update : Model, Input.Pad, F32 -> { model : Model, sfx : List(Str), music : Str }
update = |m, pad, _dt| {
    dx = (if pad.right { 2.6 } else { 0.0 }) - (if pad.left { 2.6 } else { 0.0 })
    dy = (if pad.down { 2.6 } else { 0.0 }) - (if pad.up { 2.6 } else { 0.0 })
    a_pressed = pad.a and !m.prev_a
    b_pressed = pad.b and !m.prev_b

    nx = if b_pressed { 192.0 } else if m.x + dx < 18.0 { 18.0 } else if m.x + dx > 366.0 { 366.0 } else { m.x + dx }
    ny = if b_pressed { 120.0 } else if m.y + dy < 36.0 { 36.0 } else if m.y + dy > 212.0 { 212.0 } else { m.y + dy }

    {
        model: {
            ..m,
            x: nx,
            y: ny,
            score: if a_pressed { m.score + 1 } else { m.score },
            prev_a: pad.a,
            prev_b: pad.b,
        },
        sfx: if b_pressed { ["ui_back"] } else if a_pressed { ["coin"] } else { [] },
        music: "none",
    }
}

render : Model -> List(Canvas.Draw)
render = |m| {
    pal = Color.palette(m.theme)
    [
        Canvas.rect(0.0, 0.0, 384.0, 240.0, pal.bg),
        Canvas.rect(0.0, 0.0, 384.0, 24.0, pal.header),
        Canvas.text("HELLO ROC WASM", 10.0, 8.0, pal.text, Left, 1),
        Canvas.text("SCORE ${U32.to_str(m.score)}", 374.0, 8.0, pal.accent, Right, 1),
        Canvas.circle(m.x, m.y, 16.0, pal.accent, False),
        Canvas.sprite("star", m.x, m.y, Center, False, False, 2.0),
        Canvas.text("[DPAD] MOVE   [A] CHIME   [B] CENTER", 192.0, 224.0, pal.muted, Center, 1),
    ]
}
