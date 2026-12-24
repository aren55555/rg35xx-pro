Color := [].{
    Theme : [Purple, Ruby, Teal, Stealth, Forest]

    ThemePalette : {
        bg : U32,
        header : U32,
        accent : U32,
        accent_soft : U32,
        text : U32,
        muted : U32,
    }

    rgb : U32, U32, U32 -> U32
    rgb = |r, g, b|
        ((r % 256) * 16777216) + ((g % 256) * 65536) + ((b % 256) * 256) + 255

    rgba : U32, U32, U32, U32 -> U32
    rgba = |r, g, b, a|
        ((r % 256) * 16777216) + ((g % 256) * 65536) + ((b % 256) * 256) + (a % 256)

    theme_from_id : U32 -> Theme
    theme_from_id = |id|
        match id {
            1 => Ruby
            2 => Teal
            3 => Stealth
            4 => Forest
            _ => Purple
        }

    palette : Theme -> ThemePalette
    palette = |theme|
        match theme {
            Ruby => {
                bg: rgb(27, 9, 18),
                header: rgb(52, 18, 34),
                accent: rgb(255, 92, 138),
                accent_soft: rgb(140, 42, 76),
                text: rgb(255, 240, 245),
                muted: rgb(196, 136, 158),
            }
            Teal => {
                bg: rgb(8, 25, 30),
                header: rgb(16, 50, 60),
                accent: rgb(56, 232, 216),
                accent_soft: rgb(28, 108, 114),
                text: rgb(235, 255, 252),
                muted: rgb(134, 192, 198),
            }
            Stealth => {
                bg: rgb(16, 18, 22),
                header: rgb(30, 34, 42),
                accent: rgb(154, 167, 189),
                accent_soft: rgb(72, 80, 96),
                text: rgb(240, 244, 250),
                muted: rgb(134, 144, 162),
            }
            Forest => {
                bg: rgb(6, 30, 18),
                header: rgb(12, 52, 30),
                accent: rgb(94, 228, 138),
                accent_soft: rgb(38, 112, 66),
                text: rgb(236, 255, 242),
                muted: rgb(136, 194, 156),
            }
            Purple => {
                bg: rgb(18, 9, 38),
                header: rgb(36, 18, 74),
                accent: rgb(179, 122, 255),
                accent_soft: rgb(88, 52, 150),
                text: rgb(243, 236, 255),
                muted: rgb(166, 148, 204),
            }
        }

    # Physical RG35XX Pro face-button ink colors
    btn_a : U32
    btn_a = rgb(255, 86, 86)

    btn_b : U32
    btn_b = rgb(255, 224, 68)

    btn_x : U32
    btn_x = rgb(96, 162, 255)

    btn_y : U32
    btn_y = rgb(84, 234, 116)

    gold : U32
    gold = rgb(255, 216, 77)

    gold_bright : U32
    gold_bright = rgb(255, 246, 180)

    coral : U32
    coral = rgb(255, 92, 138)

    teal : U32
    teal = rgb(56, 232, 216)

    cream : U32
    cream = rgb(244, 238, 215)

    ink : U32
    ink = rgb(14, 12, 22)
}
