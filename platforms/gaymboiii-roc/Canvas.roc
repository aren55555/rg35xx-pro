Canvas := [].{
    Align : [Left, Center, Right]

    Anchor : [TopLeft, BottomCenter, Center]

    Draw : [
        Rect(F32, F32, F32, F32, U32),
        Circle(F32, F32, F32, U32, Bool),
        Line(F32, F32, F32, F32, F32, U32),
        Text(Str, F32, F32, U32, Align, U32),
        Sprite(Str, F32, F32, Anchor, Bool, Bool, F32),
        Alpha(F32),
    ]

    rect : F32, F32, F32, F32, U32 -> Draw
    rect = |x, y, w, h, col| Rect(x, y, w, h, col)

    circle : F32, F32, F32, U32, Bool -> Draw
    circle = |x, y, r, col, filled| Circle(x, y, r, col, filled)

    line : F32, F32, F32, F32, F32, U32 -> Draw
    line = |x1, y1, x2, y2, thickness, col| Line(x1, y1, x2, y2, thickness, col)

    text : Str, F32, F32, U32, Align, U32 -> Draw
    text = |s, x, y, col, align, scale| Text(s, x, y, col, align, scale)

    sprite : Str, F32, F32, Anchor, Bool, Bool, F32 -> Draw
    sprite = |id, x, y, anchor, flip, flash, scale| Sprite(id, x, y, anchor, flip, flash, scale)

    alpha : F32 -> Draw
    alpha = |a| Alpha(a)
}
