module Draw exposing
    ( Palette
    , Speaker(..)
    , btnColorA
    , btnColorB
    , btnColorX
    , btnColorY
    , drawArc
    , drawBox
    , drawButtonCap
    , drawCircle
    , drawDialogueBox
    , drawLine
    , drawPolygon
    , drawRect
    , drawSprite
    , drawText
    , drawAlpha
    , palette
    )

{-| Cozy pixel-art drawing primitives, RG35XX Pro color-coded button caps,
and classic Game Boy-style RPG dialogue boxes for 384x240 logical canvas.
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
    , teal = "#5cb5ae"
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


type Speaker
    = SpeakerPip
    | SpeakerBuilder
    | SpeakerArchimedes
    | SpeakerTinkerer


speakerMeta : Speaker -> { name : String, idleSprite : String, talkSprite : String, tagColor : String }
speakerMeta speaker =
    case speaker of
        SpeakerPip ->
            { name = "PIP"
            , idleSprite = "pip_portrait"
            , talkSprite = "pip_portrait_talk"
            , tagColor = palette.teal
            }

        SpeakerBuilder ->
            { name = "BUILDER"
            , idleSprite = "builder_portrait"
            , talkSprite = "builder_portrait_talk"
            , tagColor = palette.amber
            }

        SpeakerArchimedes ->
            { name = "ARCHIMEDES"
            , idleSprite = "archimedes_portrait"
            , talkSprite = "archimedes_portrait_talk"
            , tagColor = palette.midOlive
            }

        SpeakerTinkerer ->
            { name = "TINKERER"
            , idleSprite = "tinkerer_portrait"
            , talkSprite = "tinkerer_portrait_talk"
            , tagColor = palette.woodDark
            }


{-| Classic cozy bottom-of-screen RPG dialogue box (max 2 short lines, expressive pixel portrait).
-}
drawDialogueBox : Speaker -> String -> String -> Int -> Bool -> Int -> List E.Value
drawDialogueBox speaker line1 line2 revealedChars isDone tick =
    let
        meta =
            speakerMeta speaker

        len1 =
            String.length line1

        vis1 =
            String.left (min revealedChars len1) line1

        vis2 =
            if revealedChars > len1 then
                String.left (revealedChars - len1) line2

            else
                ""

        talking =
            not isDone && (modBy 12 tick < 6)

        portraitId =
            if talking then
                meta.talkSprite

            else
                meta.idleSprite

        bobY =
            if isDone && (modBy 36 tick < 18) then
                1

            else
                0

        tagW =
            toFloat (String.length meta.name * 6 + 10)
    in
    drawBox 8 178 368 58 palette.cream palette.ink palette.sage
        ++ [ -- Portrait frame
             drawRect 15 185 42 42 palette.ink
           , drawRect 16 186 40 40 palette.darkOlive
           , drawSprite portraitId 36 206 2 False False 2

           -- Speaker pill
           , drawRect 64 184 tagW 11 palette.ink
           , drawRect 65 185 (tagW - 2) 9 meta.tagColor
           , drawText meta.name 69 186 palette.highlight 0 1

           -- Max 2 short lines of crisp dialogue
           , drawText vis1 64 200 palette.ink 0 1
           , drawText vis2 64 214 palette.ink 0 1
           ]
        ++ (if isDone then
                drawButtonCap 324 (221 + bobY) "A" btnColorA
                    ++ [ drawText "NEXT" 338 (222 + bobY) palette.darkOlive 0 1 ]

            else
                [ drawText "..." 348 223 palette.midOlive 0 1 ]
           )
