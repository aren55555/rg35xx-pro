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

    # Canonical physical RG35XX Pro face buttons:
    #   BtnX = Up    (Blue)
    #   BtnA = Right (Red)
    #   BtnB = Down  (Yellow)
    #   BtnY = Left  (Green)
    FaceBtn : [BtnX, BtnA, BtnB, BtnY]

    btn_letter : FaceBtn -> Str
    btn_letter = |b|
        match b {
            BtnX => "X"
            BtnA => "A"
            BtnB => "B"
            BtnY => "Y"
        }

    btn_color : FaceBtn -> U32
    btn_color = |b|
        match b {
            BtnX => 1621295103 # rgb(96, 162, 255)  Blue  (Up)
            BtnA => 4283848447 # rgb(255, 86, 86)   Red   (Right)
            BtnB => 4292887807 # rgb(255, 224, 68)  Yellow (Down)
            BtnY => 1424651519 # rgb(84, 234, 116)  Green (Left)
        }

    btn_dim_color : FaceBtn -> U32
    btn_dim_color = |b|
        match b {
            BtnX => 540906239  # rgb(32, 62, 114)
            BtnA => 1814176511 # rgb(108, 34, 34)
            BtnB => 1852315391 # rgb(110, 104, 26)
            BtnY => 577318143  # rgb(34, 104, 52)
        }

    # Canonical 11x9 rounded dark RG35XX Pro button cap (matches all GAYMBOIII cartridges)
    btn_cap : List(Draw), F32, F32, FaceBtn -> List(Draw)
    btn_cap = |acc, x, y, btn| {
        rim = 1583509759  # rgb(94, 98, 112)
        fill = 303241471  # rgb(18, 19, 24)
        a1 = List.append(acc, Rect(x + 1.0, y, 9.0, 9.0, rim))
        a2 = List.append(a1, Rect(x, y + 1.0, 11.0, 7.0, rim))
        a3 = List.append(a2, Rect(x + 1.0, y + 1.0, 9.0, 7.0, fill))
        List.append(a3, Text(btn_letter(btn), x + 3.0, y + 1.0, btn_color(btn), Left, 1))
    }

    # Canonical button cap + inline text label
    btn_prompt : List(Draw), F32, F32, FaceBtn, Str, U32 -> List(Draw)
    btn_prompt = |acc, x, y, btn, label, label_col| {
        a1 = btn_cap(acc, x, y, btn)
        List.append(a1, Text(label, x + 13.0, y + 1.0, label_col, Left, 1))
    }

    # Compact physical 4-button diamond centered at (cx, cy):
    #   X (up, blue), A (right, red), B (down, yellow), Y (left, green)
    btn_diamond : List(Draw), F32, F32, FaceBtn -> List(Draw)
    btn_diamond = |acc, cx, cy, active| {
        bg = 303241471 # rgb(18, 19, 24)
        rim = 1583509759 # rgb(94, 98, 112)
        var $d = acc
        $d = List.append($d, Circle(cx, cy, 8.5, bg, True))
        $d = List.append($d, Circle(cx, cy, 8.5, rim, False))
        # X (Up - Blue)
        x_act = active == BtnX
        $d = List.append($d, Circle(cx, cy - 4.5, if x_act { 2.4 } else { 1.6 }, if x_act { btn_color(BtnX) } else { btn_dim_color(BtnX) }, True))
        # A (Right - Red)
        a_act = active == BtnA
        $d = List.append($d, Circle(cx + 4.5, cy, if a_act { 2.4 } else { 1.6 }, if a_act { btn_color(BtnA) } else { btn_dim_color(BtnA) }, True))
        # B (Down - Yellow)
        b_act = active == BtnB
        $d = List.append($d, Circle(cx, cy + 4.5, if b_act { 2.4 } else { 1.6 }, if b_act { btn_color(BtnB) } else { btn_dim_color(BtnB) }, True))
        # Y (Left - Green)
        y_act = active == BtnY
        $d = List.append($d, Circle(cx - 4.5, cy, if y_act { 2.4 } else { 1.6 }, if y_act { btn_color(BtnY) } else { btn_dim_color(BtnY) }, True))
        $d
    }
}
