module Flags exposing
    ( FlagDef
    , allFlags
    , drawFlag
    , emblemSpriteSheet
    , flagsForLevel
    , levelName
    , totalLevels
    )

{-| 40 authentic pixel-art world flags across 4 increasing difficulty tiers,
rendered using elm-canvas-v1 primitives + crisp pixel-art emblem sprites.
-}

import Json.Encode as E
import Outlines


type alias FlagDef =
    { id : String
    , name : String
    , continent : String
    , level : Int -- 1 (Rookie) .. 4 (Flag Master)
    , group : String -- similarity group used for trickier distractors in Levels 3-4
    }


totalLevels : Int
totalLevels =
    4


levelName : Int -> String
levelName lvl =
    case lvl of
        1 ->
            "ROOKIE EXPLORER"

        2 ->
            "WORLD TRAVELER"

        3 ->
            "GLOBE TROTTER"

        _ ->
            "WORLD MASTER"


flagsForLevel : Int -> List FlagDef
flagsForLevel lvl =
    List.filter (\f -> f.level == lvl) allFlags


allFlags : List FlagDef
allFlags =
    [ -- LEVEL 1: 10 iconic, world-famous flags
      { id = "usa", name = "UNITED STATES", continent = "AMERICAS", level = 1, group = "canton" }
    , { id = "canada", name = "CANADA", continent = "AMERICAS", level = 1, group = "vtri" }
    , { id = "japan", name = "JAPAN", continent = "ASIA", level = 1, group = "disc" }
    , { id = "uk", name = "UNITED KINGDOM", continent = "EUROPE", level = 1, group = "union" }
    , { id = "france", name = "FRANCE", continent = "EUROPE", level = 1, group = "vtri" }
    , { id = "italy", name = "ITALY", continent = "EUROPE", level = 1, group = "vtri" }
    , { id = "germany", name = "GERMANY", continent = "EUROPE", level = 1, group = "htri" }
    , { id = "brazil", name = "BRAZIL", continent = "AMERICAS", level = 1, group = "emblem" }
    , { id = "mexico", name = "MEXICO", continent = "AMERICAS", level = 1, group = "vtri" }
    , { id = "china", name = "CHINA", continent = "ASIA", level = 1, group = "redstar" }

    -- LEVEL 2: 10 beloved world traveler flags
    , { id = "spain", name = "SPAIN", continent = "EUROPE", level = 2, group = "htri" }
    , { id = "india", name = "INDIA", continent = "ASIA", level = 2, group = "htri" }
    , { id = "australia", name = "AUSTRALIA", continent = "OCEANIA", level = 2, group = "union" }
    , { id = "south-korea", name = "SOUTH KOREA", continent = "ASIA", level = 2, group = "disc" }
    , { id = "switzerland", name = "SWITZERLAND", continent = "EUROPE", level = 2, group = "cross" }
    , { id = "ireland", name = "IRELAND", continent = "EUROPE", level = 2, group = "vtri" }
    , { id = "greece", name = "GREECE", continent = "EUROPE", level = 2, group = "canton" }
    , { id = "sweden", name = "SWEDEN", continent = "EUROPE", level = 2, group = "nordic" }
    , { id = "argentina", name = "ARGENTINA", continent = "AMERICAS", level = 2, group = "htri" }
    , { id = "egypt", name = "EGYPT", continent = "AFRICA", level = 2, group = "htri" }

    -- LEVEL 3: 10 trickier flags & look-alikes
    , { id = "norway", name = "NORWAY", continent = "EUROPE", level = 3, group = "nordic" }
    , { id = "finland", name = "FINLAND", continent = "EUROPE", level = 3, group = "nordic" }
    , { id = "denmark", name = "DENMARK", continent = "EUROPE", level = 3, group = "nordic" }
    , { id = "netherlands", name = "NETHERLANDS", continent = "EUROPE", level = 3, group = "htri" }
    , { id = "belgium", name = "BELGIUM", continent = "EUROPE", level = 3, group = "vtri" }
    , { id = "poland", name = "POLAND", continent = "EUROPE", level = 3, group = "bicolor" }
    , { id = "ukraine", name = "UKRAINE", continent = "EUROPE", level = 3, group = "bicolor" }
    , { id = "jamaica", name = "JAMAICA", continent = "AMERICAS", level = 3, group = "cross" }
    , { id = "turkey", name = "TURKEY", continent = "ASIA", level = 3, group = "redstar" }
    , { id = "south-africa", name = "SOUTH AFRICA", continent = "AFRICA", level = 3, group = "chevron" }

    -- LEVEL 4: 10 Flag Master pro challenges
    , { id = "portugal", name = "PORTUGAL", continent = "EUROPE", level = 4, group = "emblem" }
    , { id = "czechia", name = "CZECHIA", continent = "EUROPE", level = 4, group = "chevron" }
    , { id = "austria", name = "AUSTRIA", continent = "EUROPE", level = 4, group = "htri" }
    , { id = "colombia", name = "COLOMBIA", continent = "AMERICAS", level = 4, group = "htri" }
    , { id = "chile", name = "CHILE", continent = "AMERICAS", level = 4, group = "canton" }
    , { id = "peru", name = "PERU", continent = "AMERICAS", level = 4, group = "vtri" }
    , { id = "vietnam", name = "VIETNAM", continent = "ASIA", level = 4, group = "redstar" }
    , { id = "thailand", name = "THAILAND", continent = "ASIA", level = 4, group = "htri" }
    , { id = "nigeria", name = "NIGERIA", continent = "AFRICA", level = 4, group = "vtri" }
    , { id = "morocco", name = "MOROCCO", continent = "AFRICA", level = 4, group = "redstar" }
    , { id = "moldova", name = "MOLDOVA", continent = "EUROPE", level = 4, group = "vtri" }
    ]



-- PIXEL-ART EMBLEM SPRITES (baked once at startup via Ports.sprites)


emblemSpriteSheet : E.Value
emblemSpriteSheet =
    E.object
        [ ( "palette"
          , E.object
                ([ ( "R", E.string "#D82428" )
                 , ( "W", E.string "#FFFFFF" )
                 , ( "Y", E.string "#F7CE2E" )
                 , ( "G", E.string "#177E43" )
                 , ( "B", E.string "#123488" )
                 , ( "K", E.string "#1B1E28" )
                 , ( "O", E.string "#9E6228" )
                 , ( "C", E.string "#4090E0" )
                 ]
                    ++ Outlines.outlinePaletteEntries
                )
          )
        , ( "sprites"
          , E.list identity
                ([ spriteDef "maple"
                    [ ".......R......."
                    , "......RRR......"
                    , ".....RRRRR....."
                    , "..R..RRRRR..R.."
                    , ".RRR.RRRRR.RRR."
                    , "RRRRRRRRRRRRRRR"
                    , ".RRRRRRRRRRRRR."
                    , "..RRRRRRRRRRR.."
                    , "...RRRRRRRRR..."
                    , ".....RRRRR....."
                    , ".......R......."
                    , ".......R......."
                    , ".......R......."
                    ]
                , spriteDef "star_y"
                    [ ".....Y....."
                    , ".....Y....."
                    , "....YYY...."
                    , "YYYYYYYYYYY"
                    , ".YYYYYYYYY."
                    , "...YYYYY..."
                    , "..YYYYYYY.."
                    , "..YYY.YYY.."
                    , ".YY.....YY."
                    ]
                , spriteDef "star_w"
                    [ ".....W....."
                    , ".....W....."
                    , "....WWW...."
                    , "WWWWWWWWWWW"
                    , ".WWWWWWWWW."
                    , "...WWWWW..."
                    , "..WWWWWWW.."
                    , "..WWW.WWW.."
                    , ".WW.....WW."
                    ]
                , spriteDef "star_g"
                    [ ".....G....."
                    , ".....G....."
                    , "....GGG...."
                    , "GGGGGGGGGGG"
                    , ".GG.GGG.GG."
                    , "...GG.GG..."
                    , "..GG...GG.."
                    , "..GG.G.GG.."
                    , ".GG.....GG."
                    ]
                , spriteDef "sun_y"
                    [ "....Y..Y...."
                    , ".Y..Y..Y..Y."
                    , "..YYYYYYYY.."
                    , "..YYYYYYYY.."
                    , "YYYYYYYYYYYY"
                    , "..YYYYYYYY.."
                    , "..YYYYYYYY.."
                    , ".Y..Y..Y..Y."
                    , "....Y..Y...."
                    ]
                , spriteDef "eagle"
                    [ "....OOO...."
                    , "..OOOOOOO.."
                    , ".OOGOOOGOO."
                    , "..OOOOOOO.."
                    , "...OOWOO..."
                    , "..GG.O.GG.."
                    , "...GGGGG..."
                    ]
                , spriteDef "chakra"
                    [ "...BBBBB..."
                    , "..BB.B.BB.."
                    , ".B.B.B.B.B."
                    , "BB..BBB..BB"
                    , "BBBBBBBBBBB"
                    , "BB..BBB..BB"
                    , ".B.B.B.B.B."
                    , "..BB.B.BB.."
                    , "...BBBBB..."
                    ]
                , spriteDef "spain_crest"
                    [ "..YYYYY.."
                    , ".YRRYRRY."
                    , ".YRRWRRY."
                    , ".YBBYBBY."
                    , ".YRRWRRY."
                    , "..YYYYY.."
                    ]
                , spriteDef "portugal_crest"
                    [ "...YYYYY..."
                    , "..YRRRRRY.."
                    , ".YRWWWWWYR."
                    , ".YRWBWBBYR."
                    , ".YRWWWWWYR."
                    , "..YRRRRRY.."
                    , "...YYYYY..."
                    ]
                , spriteDef "moldova_crest"
                    [ "....Y...."
                    , "...YYY..."
                    , ".OOOOOOO."
                    , "OORRRRROO"
                    , "OOROYOROO"
                    , ".OOBBBOO."
                    , "..OOBOO.."
                    , "..OO.OO.."
                    , ".GY...YG."
                    ]
                ]
                    ++ Outlines.outlineSprites
                )
          )
        ]


spriteDef : String -> List String -> E.Value
spriteDef id rows =
    E.object
        [ ( "id", E.string id )
        , ( "rows", E.list E.string rows )
        ]



-- FLAG RENDERER (156 x 104 crisp 3:2 box at x, y)


drawFlag : String -> Int -> Int -> Int -> Int -> List E.Value
drawFlag id x y w h =
    case id of
        "usa" ->
            let
                stripeH =
                    h // 13

                stripes =
                    List.range 0 12
                        |> List.map
                            (\i ->
                                let
                                    col =
                                        if modBy 2 i == 0 then
                                            "#C82028"

                                        else
                                            "#FFFFFF"

                                    sy =
                                        y + i * stripeH

                                    sh =
                                        if i == 12 then
                                            h - i * stripeH

                                        else
                                            stripeH
                                in
                                rect x sy w sh col
                            )

                cw =
                    (w * 2) // 5

                ch =
                    stripeH * 7

                stars =
                    List.range 0 4
                        |> List.concatMap
                            (\row ->
                                List.range 0 5
                                    |> List.map
                                        (\col ->
                                            let
                                                sx =
                                                    x + 4 + (col * (cw - 11)) // 5

                                                sy =
                                                    y + 4 + (row * (ch - 11)) // 4
                                            in
                                            rect sx sy 3 3 "#FFFFFF"
                                        )
                            )
            in
            stripes ++ [ rect x y cw ch "#1B336A" ] ++ stars

        "canada" ->
            let
                side =
                    w // 4
            in
            [ rect x y side h "#D82428"
            , rect (x + side) y (w - 2 * side) h "#FFFFFF"
            , rect (x + w - side) y side h "#D82428"
            , sprite "maple" (x + w // 2) (y + h // 2) 2 3.0
            ]

        "japan" ->
            [ rect x y w h "#FFFFFF"
            , circle (x + w // 2) (y + h // 2) 30 "#BC002D" True
            ]

        "uk" ->
            let
                cx =
                    x + w // 2

                cy =
                    y + h // 2
            in
            [ rect x y w h "#012169" ]
                ++ clippedDiag x y w h x y (x + w - 1) (y + h - 1) 12 "#FFFFFF"
                ++ clippedDiag x y w h (x + w - 1) y x (y + h - 1) 12 "#FFFFFF"
                ++ clippedDiag x y w h x y (x + w - 1) (y + h - 1) 5 "#C8102E"
                ++ clippedDiag x y w h (x + w - 1) y x (y + h - 1) 5 "#C8102E"
                ++ [ rect (cx - 14) y 28 h "#FFFFFF"
                   , rect x (cy - 14) w 28 "#FFFFFF"
                   , rect (cx - 8) y 16 h "#C8102E"
                   , rect x (cy - 8) w 16 "#C8102E"
                   ]

        "france" ->
            vTri x y w h "#002395" "#FFFFFF" "#ED2939"

        "italy" ->
            vTri x y w h "#009246" "#FFFFFF" "#CE2B37"

        "ireland" ->
            vTri x y w h "#169B62" "#FFFFFF" "#FF883E"

        "belgium" ->
            vTri x y w h "#1B1B1F" "#FDDA24" "#EF3340"

        "nigeria" ->
            vTri x y w h "#008751" "#FFFFFF" "#008751"

        "peru" ->
            vTri x y w h "#D91023" "#FFFFFF" "#D91023"

        "mexico" ->
            vTri x y w h "#006847" "#FFFFFF" "#CE1126"
                ++ [ sprite "eagle" (x + w // 2) (y + h // 2) 2 3.0 ]

        "moldova" ->
            vTri x y w h "#0046AE" "#FFD200" "#CC092F"
                ++ [ sprite "moldova_crest" (x + w // 2) (y + h // 2) 2 3.2 ]

        "germany" ->
            hTri x y w h "#16161A" "#DD0000" "#FFCE00"

        "netherlands" ->
            hTri x y w h "#AE1C28" "#FFFFFF" "#21468B"

        "austria" ->
            hTri x y w h "#ED2939" "#FFFFFF" "#ED2939"

        "spain" ->
            let
                top =
                    h // 4
            in
            [ rect x y w top "#AA151B"
            , rect x (y + top) w (h - 2 * top) "#F1BF00"
            , rect x (y + h - top) w top "#AA151B"
            , sprite "spain_crest" (x + w // 3) (y + h // 2) 2 3.0
            ]

        "india" ->
            hTri x y w h "#FF9933" "#FFFFFF" "#138808"
                ++ [ sprite "chakra" (x + w // 2) (y + h // 2) 2 2.5 ]

        "argentina" ->
            hTri x y w h "#74ACDF" "#FFFFFF" "#74ACDF"
                ++ [ sprite "sun_y" (x + w // 2) (y + h // 2) 2 2.5 ]

        "egypt" ->
            hTri x y w h "#CE1126" "#FFFFFF" "#16161A"
                ++ [ sprite "eagle" (x + w // 2) (y + h // 2) 2 2.5 ]

        "colombia" ->
            let
                half =
                    h // 2

                q =
                    h // 4
            in
            [ rect x y w half "#FCD116"
            , rect x (y + half) w q "#003893"
            , rect x (y + half + q) w (h - half - q) "#CE1126"
            ]

        "poland" ->
            [ rect x y w (h // 2) "#FFFFFF"
            , rect x (y + h // 2) w (h - h // 2) "#DC143C"
            ]

        "ukraine" ->
            [ rect x y w (h // 2) "#0057B7"
            , rect x (y + h // 2) w (h - h // 2) "#FFD700"
            ]

        "brazil" ->
            let
                cx =
                    x + w // 2

                cy =
                    y + h // 2

                diamondRows =
                    List.range -38 38
                        |> List.map
                            (\dy ->
                                let
                                    span =
                                        ((38 - abs dy) * 60) // 38
                                in
                                rect (cx - span) (cy + dy) (span * 2) 1 "#FFDF00"
                            )
            in
            [ rect x y w h "#009C3B" ]
                ++ diamondRows
                ++ [ circle cx cy 22 "#002776" True
                   , rect (cx - 21) (cy - 2) 42 5 "#FFFFFF"
                   ]

        "china" ->
            [ rect x y w h "#DE2910"
            , sprite "star_y" (x + 26) (y + 26) 2 2.5
            , rect (x + 46) (y + 12) 5 5 "#FFDE00"
            , rect (x + 53) (y + 21) 5 5 "#FFDE00"
            , rect (x + 53) (y + 33) 5 5 "#FFDE00"
            , rect (x + 46) (y + 42) 5 5 "#FFDE00"
            ]

        "vietnam" ->
            [ rect x y w h "#DA251D"
            , sprite "star_y" (x + w // 2) (y + h // 2) 2 4.5
            ]

        "morocco" ->
            [ rect x y w h "#C1272D"
            , sprite "star_g" (x + w // 2) (y + h // 2) 2 4.0
            ]

        "turkey" ->
            let
                cx =
                    x + 62

                cy =
                    y + h // 2
            in
            [ rect x y w h "#E30A17"
            , circle cx cy 24 "#FFFFFF" True
            , circle (cx + 7) cy 19 "#E30A17" True
            , sprite "star_w" (cx + 30) cy 2 2.2
            ]

        "switzerland" ->
            let
                cx =
                    x + w // 2

                cy =
                    y + h // 2
            in
            [ rect x y w h "#DA291C"
            , rect (cx - 10) (cy - 30) 20 60 "#FFFFFF"
            , rect (cx - 30) (cy - 10) 60 20 "#FFFFFF"
            ]

        "sweden" ->
            nordicCross x y w h "#006AA7" "#FECC02" Nothing

        "finland" ->
            nordicCross x y w h "#FFFFFF" "#003580" Nothing

        "denmark" ->
            nordicCross x y w h "#C8102E" "#FFFFFF" Nothing

        "norway" ->
            nordicCross x y w h "#BA0C2F" "#FFFFFF" (Just "#00205B")

        "greece" ->
            let
                sh =
                    h // 9

                stripes =
                    List.range 0 8
                        |> List.map
                            (\i ->
                                let
                                    col =
                                        if modBy 2 i == 0 then
                                            "#0D5EAF"

                                        else
                                            "#FFFFFF"

                                    bh =
                                        if i == 8 then
                                            h - i * sh

                                        else
                                            sh
                                in
                                rect x (y + i * sh) w bh col
                            )

                cs =
                    sh * 5
            in
            stripes
                ++ [ rect x y cs cs "#0D5EAF"
                   , rect (x + cs // 2 - 5) y 10 cs "#FFFFFF"
                   , rect x (y + cs // 2 - 5) cs 10 "#FFFFFF"
                   ]

        "australia" ->
            let
                uw =
                    w // 2

                uh =
                    h // 2

                ux =
                    x + uw // 2

                uy =
                    y + uh // 2
            in
            [ rect x y w h "#00008B" ]
                ++ clippedDiag x y uw uh x y (x + uw - 1) (y + uh - 1) 6 "#FFFFFF"
                ++ clippedDiag x y uw uh (x + uw - 1) y x (y + uh - 1) 6 "#FFFFFF"
                ++ clippedDiag x y uw uh x y (x + uw - 1) (y + uh - 1) 2 "#C8102E"
                ++ clippedDiag x y uw uh (x + uw - 1) y x (y + uh - 1) 2 "#C8102E"
                ++ [ rect (ux - 7) y 14 uh "#FFFFFF"
                   , rect x (uy - 7) uw 14 "#FFFFFF"
                   , rect (ux - 4) y 8 uh "#C8102E"
                   , rect x (uy - 4) uw 8 "#C8102E"
                   , sprite "star_w" (x + 38) (y + 78) 2 2.0
                   , sprite "star_w" (x + 116) (y + 22) 2 1.2
                   , sprite "star_w" (x + 100) (y + 46) 2 1.2
                   , sprite "star_w" (x + 132) (y + 42) 2 1.2
                   , sprite "star_w" (x + 116) (y + 76) 2 1.3
                   , rect (x + 123) (y + 56) 4 4 "#FFFFFF"
                   ]

        "south-korea" ->
            let
                cx =
                    x + w // 2

                cy =
                    y + h // 2

                blueBottomHalf =
                    List.range 0 22
                        |> List.filterMap
                            (\dy ->
                                let
                                    span =
                                        floor (sqrt (toFloat (22 * 22 - dy * dy)))
                                in
                                if span > 0 then
                                    Just (rect (cx - span) (cy + dy) (span * 2) 1 "#0047A0")

                                else
                                    Nothing
                            )
            in
            [ rect x y w h "#FFFFFF"
            , circle cx cy 22 "#CD2E3A" True
            ]
                ++ blueBottomHalf
                ++ [ circle (cx - 11) cy 11 "#CD2E3A" True
                   , circle (cx + 11) cy 11 "#0047A0" True
                   -- 4 corner trigrams (crisp diagonal black bars well inside frame)
                   , line (x + 22) (y + 26) (x + 36) (y + 12) 3 "#16161A"
                   , line (x + 27) (y + 31) (x + 41) (y + 17) 3 "#16161A"
                   , line (x + 32) (y + 36) (x + 46) (y + 22) 3 "#16161A"
                   , line (x + w - 36) (y + 12) (x + w - 22) (y + 26) 3 "#16161A"
                   , line (x + w - 41) (y + 17) (x + w - 27) (y + 31) 3 "#16161A"
                   , line (x + w - 46) (y + 22) (x + w - 32) (y + 36) 3 "#16161A"
                   , line (x + 22) (y + h - 26) (x + 36) (y + h - 12) 3 "#16161A"
                   , line (x + 27) (y + h - 31) (x + 41) (y + h - 17) 3 "#16161A"
                   , line (x + 32) (y + h - 36) (x + 46) (y + h - 22) 3 "#16161A"
                   , line (x + w - 36) (y + h - 12) (x + w - 22) (y + h - 26) 3 "#16161A"
                   , line (x + w - 41) (y + h - 17) (x + w - 27) (y + h - 31) 3 "#16161A"
                   , line (x + w - 46) (y + h - 22) (x + w - 32) (y + h - 36) 3 "#16161A"
                   ]

        "jamaica" ->
            let
                leftTri =
                    List.range 0 (h - 1)
                        |> List.map
                            (\dy ->
                                let
                                    dist =
                                        abs (dy - h // 2)

                                    span =
                                        max 0 (((h // 2 - dist) * (w // 2)) // (h // 2))
                                in
                                rect x (y + dy) span 1 "#16161A"
                            )

                rightTri =
                    List.range 0 (h - 1)
                        |> List.map
                            (\dy ->
                                let
                                    dist =
                                        abs (dy - h // 2)

                                    span =
                                        max 0 (((h // 2 - dist) * (w // 2)) // (h // 2))
                                in
                                rect (x + w - span) (y + dy) span 1 "#16161A"
                            )
            in
            [ rect x y w h "#009B3A" ]
                ++ leftTri
                ++ rightTri
                ++ clippedDiag x y w h x y (x + w - 1) (y + h - 1) 11 "#FED100"
                ++ clippedDiag x y w h (x + w - 1) y x (y + h - 1) 11 "#FED100"

        "south-africa" ->
            let
                cy =
                    y + h // 2

                goldTri =
                    List.range 0 (h - 1)
                        |> List.map
                            (\dy ->
                                let
                                    dist =
                                        abs (dy - h // 2)

                                    span =
                                        max 0 (((h // 2 - dist) * 56) // (h // 2))
                                in
                                rect x (y + dy) span 1 "#FFB612"
                            )

                blackTri =
                    List.range 8 (h - 9)
                        |> List.map
                            (\dy ->
                                let
                                    dist =
                                        abs (dy - h // 2)

                                    span =
                                        max 0 (((h // 2 - 8 - dist) * 44) // (h // 2 - 8))
                                in
                                rect x (y + dy) span 1 "#16161A"
                            )
            in
            [ rect x y w (h // 2) "#E03C31"
            , rect x (y + h // 2) w (h - h // 2) "#001489"
            , rect x (cy - 16) w 32 "#FFFFFF"
            ]
                ++ clippedDiag x y w h x y (x + 68) cy 19 "#FFFFFF"
                ++ clippedDiag x y w h x (y + h - 1) (x + 68) cy 19 "#FFFFFF"
                ++ [ rect x (cy - 10) w 20 "#007749" ]
                ++ clippedDiag x y w h x y (x + 68) cy 11 "#007749"
                ++ clippedDiag x y w h x (y + h - 1) (x + 68) cy 11 "#007749"
                ++ goldTri
                ++ blackTri

        "portugal" ->
            let
                greenW =
                    (w * 2) // 5
            in
            [ rect x y greenW h "#006600"
            , rect (x + greenW) y (w - greenW) h "#FF0000"
            , sprite "portugal_crest" (x + greenW) (y + h // 2) 2 3.5
            ]

        "czechia" ->
            let
                tri =
                    List.range 0 (h - 1)
                        |> List.map
                            (\dy ->
                                let
                                    dist =
                                        abs (dy - h // 2)

                                    span =
                                        max 0 (((h // 2 - dist) * (w // 2)) // (h // 2))
                                in
                                rect x (y + dy) span 1 "#11457E"
                            )
            in
            [ rect x y w (h // 2) "#FFFFFF"
            , rect x (y + h // 2) w (h - h // 2) "#D7141A"
            ]
                ++ tri

        "chile" ->
            let
                half =
                    h // 2
            in
            [ rect x y w half "#FFFFFF"
            , rect x (y + half) w (h - half) "#D52B1E"
            , rect x y half half "#0039A6"
            , sprite "star_w" (x + half // 2) (y + half // 2) 2 2.4
            ]

        "thailand" ->
            let
                u =
                    h // 6
            in
            [ rect x y w u "#A51931"
            , rect x (y + u) w u "#F4F5F8"
            , rect x (y + 2 * u) w (h - 4 * u) "#2D2A4A"
            , rect x (y + h - 2 * u) w u "#F4F5F8"
            , rect x (y + h - u) w u "#A51931"
            ]

        _ ->
            [ rect x y w h "#444466" ]



-- PRIMITIVE HELPERS


-- Scanline-clipped diagonal band strictly confined to [bx, bx+bw) x [by, by+bh).
clippedDiag : Int -> Int -> Int -> Int -> Int -> Int -> Int -> Int -> Int -> String -> List E.Value
clippedDiag bx by bw bh x0 y0 x1 y1 halfW col =
    let
        minY =
            max by (min y0 y1)

        maxY =
            min (by + bh - 1) (max y0 y1)

        dyTotal =
            y1 - y0
    in
    if dyTotal == 0 then
        []

    else
        List.range minY maxY
            |> List.filterMap
                (\sy ->
                    let
                        cx =
                            x0 + ((sy - y0) * (x1 - x0)) // dyTotal

                        rx0 =
                            max bx (cx - halfW)

                        rx1 =
                            min (bx + bw) (cx + halfW + 1)
                    in
                    if rx1 > rx0 then
                        Just (rect rx0 sy (rx1 - rx0) 1 col)

                    else
                        Nothing
                )


vTri : Int -> Int -> Int -> Int -> String -> String -> String -> List E.Value
vTri x y w h c1 c2 c3 =
    let
        s =
            w // 3
    in
    [ rect x y s h c1
    , rect (x + s) y (w - 2 * s) h c2
    , rect (x + w - s) y s h c3
    ]


hTri : Int -> Int -> Int -> Int -> String -> String -> String -> List E.Value
hTri x y w h c1 c2 c3 =
    let
        s =
            h // 3
    in
    [ rect x y w s c1
    , rect x (y + s) w (h - 2 * s) c2
    , rect x (y + h - s) w s c3
    ]


nordicCross : Int -> Int -> Int -> Int -> String -> String -> Maybe String -> List E.Value
nordicCross x y w h bg outer innerMaybe =
    let
        cx =
            x + (w * 5) // 14

        cy =
            y + h // 2

        base =
            [ rect x y w h bg
            , rect (cx - 10) y 20 h outer
            , rect x (cy - 10) w 20 outer
            ]
    in
    case innerMaybe of
        Just inner ->
            base
                ++ [ rect (cx - 5) y 10 h inner
                   , rect x (cy - 5) w 10 inner
                   ]

        Nothing ->
            base


rect : Int -> Int -> Int -> Int -> String -> E.Value
rect x y w h col =
    E.list identity
        [ E.string "r"
        , E.int x
        , E.int y
        , E.int w
        , E.int h
        , E.string col
        ]


circle : Int -> Int -> Int -> String -> Bool -> E.Value
circle x y r col filled =
    E.list identity
        [ E.string "c"
        , E.int x
        , E.int y
        , E.int r
        , E.string col
        , E.int
            (if filled then
                1

             else
                0
            )
        ]


line : Int -> Int -> Int -> Int -> Int -> String -> E.Value
line x1 y1 x2 y2 width col =
    E.list identity
        [ E.string "l"
        , E.int x1
        , E.int y1
        , E.int x2
        , E.int y2
        , E.int width
        , E.string col
        ]


sprite : String -> Int -> Int -> Int -> Float -> E.Value
sprite id x y anchor scale =
    E.list identity
        [ E.string "s"
        , E.string id
        , E.int x
        , E.int y
        , E.int anchor
        , E.int 0
        , E.int 0
        , E.float scale
        ]
