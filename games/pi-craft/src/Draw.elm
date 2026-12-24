module Draw exposing
    ( Palette
    , btnColorA
    , btnColorB
    , btnColorX
    , btnColorY
    , drawAlpha
    , drawArc
    , drawBox
    , drawButtonCap
    , drawCircle
    , drawLine
    , drawPipBanner
    , drawPolygon
    , drawRect
    , drawSprite
    , drawText
    , drawWidthRuler
    , formatTwoDecimals
    , palette
    )

{-| Cozy pixel-art drawing primitives, RG35XX Pro color-coded button caps,
shared Width-Ruler visualization, and compact kid-friendly PIP coaching bar
for the 384x240 logical canvas.
-}

import Json.Encode as E


type alias Palette =
    { ink : String
    , darkOlive : String
    , midOlive : String
    , sage : String
    , cream : String
    , creamDark : String
    , highlight : String
    , gold : String
    , goldBright : String
    , amber : String
    , woodDark : String
    , woodLight : String
    , terracotta : String
    , teal : String
    , tealBright : String
    , berry : String
    }


palette : Palette
palette =
    { ink = "#1b2620"
    , darkOlive = "#293d30"
    , midOlive = "#4d6e4c"
    , sage = "#88ad7b"
    , cream = "#f4eed7"
    , creamDark = "#dfd5b4"
    , highlight = "#fffdf0"
    , gold = "#f4c842"
    , goldBright = "#fff5a8"
    , amber = "#d98932"
    , woodDark = "#6e4427"
    , woodLight = "#b87e4b"
    , terracotta = "#d45a4a"
    , teal = "#4ab5ad"
    , tealBright = "#8ef0e8"
    , berry = "#b83e52"
    }



-- Physical RG35XX Pro face button ink colors


btnColorA : String
btnColorA =
    "#ff5656"


btnColorB : String
btnColorB =
    "#ffe044"


btnColorX : String
btnColorX =
    "#60a2ff"


btnColorY : String
btnColorY =
    "#54ea74"


drawRect : Float -> Float -> Float -> Float -> String -> E.Value
drawRect x y w h col =
    E.list identity
        [ E.string "r"
        , E.float x
        , E.float y
        , E.float w
        , E.float h
        , E.string col
        ]


drawSprite : String -> Float -> Float -> Int -> Bool -> Bool -> Float -> E.Value
drawSprite id x y anchor flip flash scale =
    E.list identity
        [ E.string "s"
        , E.string id
        , E.float x
        , E.float y
        , E.int anchor
        , E.bool flip
        , E.bool flash
        , E.float scale
        ]


drawText : String -> Float -> Float -> String -> Int -> Int -> E.Value
drawText text x y col align scale =
    E.list identity
        [ E.string "t"
        , E.string text
        , E.float x
        , E.float y
        , E.string col
        , E.int align
        , E.int scale
        ]


drawCircle : Float -> Float -> Float -> String -> Bool -> E.Value
drawCircle x y r col filled =
    E.list identity
        [ E.string "c"
        , E.float x
        , E.float y
        , E.float r
        , E.string col
        , E.bool filled
        ]


drawLine : Float -> Float -> Float -> Float -> Float -> String -> E.Value
drawLine x1 y1 x2 y2 thickness col =
    E.list identity
        [ E.string "l"
        , E.float x1
        , E.float y1
        , E.float x2
        , E.float y2
        , E.float thickness
        , E.string col
        ]


drawAlpha : Float -> E.Value
drawAlpha a =
    E.list identity
        [ E.string "a"
        , E.float a
        ]


drawBox : Float -> Float -> Float -> Float -> String -> String -> String -> List E.Value
drawBox x y w h fill outerBorder innerBorder =
    [ drawRect x y w h outerBorder
    , drawRect (x + 1) (y + 1) (w - 2) (h - 2) innerBorder
    , drawRect (x + 2) (y + 2) (w - 4) (h - 4) fill
    ]


{-| Chamfered 11x9 dark button cap matching the physical RG35XX Pro ABXY buttons.
-}
drawButtonCap : Float -> Float -> String -> String -> List E.Value
drawButtonCap x y label col =
    [ drawRect (x + 1) y 9 9 "#121318"
    , drawRect x (y + 1) 11 7 "#121318"
    , drawRect (x + 1) y 9 1 "#5e6270"
    , drawRect (x + 1) (y + 8) 9 1 "#5e6270"
    , drawRect x (y + 1) 1 7 "#5e6270"
    , drawRect (x + 10) (y + 1) 1 7 "#5e6270"
    , drawText label (x + 3) (y + 1) col 0 1
    ]


{-| Draw a smooth circular arc using short line segments.
-}
drawArc : Float -> Float -> Float -> Float -> Float -> Int -> Float -> String -> List E.Value
drawArc cx cy radius startAngle endAngle steps thickness col =
    let
        n =
            max 2 steps

        span =
            endAngle - startAngle

        seg i =
            let
                a0 =
                    startAngle + span * (toFloat i / toFloat n)

                a1 =
                    startAngle + span * (toFloat (i + 1) / toFloat n)
            in
            drawLine
                (cx + radius * cos a0)
                (cy + radius * sin a0)
                (cx + radius * cos a1)
                (cy + radius * sin a1)
                thickness
                col
    in
    List.map seg (List.range 0 (n - 1))


{-| Draw a regular polygon of `sides` vertices at circumradius `radius` and angle `rot`.
-}
drawPolygon : Float -> Float -> Float -> Int -> Float -> Float -> String -> List E.Value
drawPolygon cx cy radius sides rot thickness col =
    let
        n =
            max 3 sides

        step =
            2 * pi / toFloat n

        seg i =
            let
                a0 =
                    rot + step * toFloat i

                a1 =
                    rot + step * toFloat (i + 1)
            in
            drawLine
                (cx + radius * cos a0)
                (cy + radius * sin a0)
                (cx + radius * cos a1)
                (cy + radius * sin a1)
                thickness
                col
    in
    List.map seg (List.range 0 (n - 1))


formatTwoDecimals : Float -> String
formatTwoDecimals val =
    let
        scaled =
            round (val * 100)

        whole =
            scaled // 100

        frac =
            modBy 100 (abs scaled)

        fracStr =
            if frac < 10 then
                "0" ++ String.fromInt frac

            else
                String.fromInt frac
    in
    String.fromInt whole ++ "." ++ fracStr


{-| Compact, high-contrast bottom PIP coaching bar with portrait + 1-line guidance + controls.
No multi-box reading walls — immediately readable for a 7-year-old!
-}
drawPipBanner : String -> String -> Bool -> Int -> List E.Value -> List E.Value
drawPipBanner line1 line2 excited tick controls =
    let
        portraitId =
            if excited && modBy 24 tick < 12 then
                "pip_portrait_talk"

            else
                "pip_portrait"
    in
    drawBox 8 182 368 54 palette.darkOlive palette.ink palette.sage
        ++ [ drawRect 14 188 38 38 palette.ink
           , drawRect 15 189 36 36 "#1f3026"
           , drawSprite portraitId 33 207 2 False False 2
           , drawText line1 59 189 palette.goldBright 0 1
           , drawText line2 59 202 palette.cream 0 1
           ]
        ++ controls


{-| Shared visual 0..4 WIDTHS ruler used across chapters so the child builds ONE
unified mental model: 1 width across -> 3 widths + a tiny bit (PI = 3.14) around!
-}
drawWidthRuler : Float -> Float -> Float -> Float -> Float -> Bool -> String -> List E.Value
drawWidthRuler x y totalW valueWidths maxWidths showPiMarker labelCol =
    let
        h =
            16

        unitW =
            totalW / maxWidths

        clampedVal =
            clamp 0 maxWidths valueWidths

        fillW =
            clampedVal * unitW

        piX =
            x + pi * unitW

        -- Color segments: 1st width, 2nd width, 3rd width, tiny bit past 3, overflow past pi!
        seg1W =
            min unitW fillW

        seg2W =
            max 0 (min unitW (fillW - unitW))

        seg3W =
            max 0 (min unitW (fillW - 2 * unitW))

        segBitW =
            max 0 (min ((pi - 3.0) * unitW) (fillW - 3 * unitW))

        segOverW =
            max 0 (fillW - pi * unitW)

        tickDraw i =
            let
                tx =
                    x + toFloat i * unitW
            in
            [ drawRect tx y 1 (h + 3) palette.ink
            , drawText (String.fromInt i) tx (y + h + 4) labelCol 1 1
            ]
    in
    [ drawRect (x - 2) (y - 2) (totalW + 4) (h + 4) palette.ink
    , drawRect x y totalW h "#1c2b22"

    -- Colored filled width blocks
    , drawRect x y seg1W h palette.teal
    , drawRect (x + unitW) y seg2W h palette.amber
    , drawRect (x + 2 * unitW) y seg3W h palette.terracotta
    , drawRect (x + 3 * unitW) y segBitW h palette.goldBright
    , drawRect (x + pi * unitW) y segOverW h "#d95565"
    ]
        ++ List.concatMap tickDraw (List.range 0 (floor maxWidths))
        ++ (if showPiMarker then
                [ drawRect (piX - 1) (y - 4) 2 (h + 8) palette.goldBright
                , drawSprite "pi_small" piX (y - 10) 2 False False 1
                ]

            else
                []
           )
