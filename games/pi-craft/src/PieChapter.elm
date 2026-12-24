module PieChapter exposing
    ( Outcome(..)
    , State
    , init
    , render
    , step
    )

{-| Chapter 2: CHOP THE BOX (Archimedes' Pie)
Directly connects polygon chopping to Pi:
  - A square wrapping a pie has 4 flat edges, each 1 pie-width long -> 4.00 WIDTHS (too big!).
  - Each press of [A] chops the spiky wasted corners (4 -> 8 -> 16 -> 32 sides).
  - The shared 0..4 WIDTHS ruler bar below visibly shrinks: 4.00 -> 3.31 -> 3.18 -> 3.14 (PI!).
-}

import Draw
    exposing
        ( btnColorA
        , btnColorB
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
import Json.Encode as E


type Outcome
    = Ongoing
    | Completed


type alias Crumb =
    { x : Float
    , y : Float
    , vx : Float
    , vy : Float
    , life : Int
    , col : String
    }


type alias State =
    { stage : Int -- 0 = 4 sides, 1 = 8, 2 = 16, 3 = 32
    , rot : Float
    , sliceAnim : Int
    , displayPerim : Float -- smoothly animates from 4.00 -> 3.31 -> 3.18 -> 3.14
    , crumbs : List Crumb
    }


init : State
init =
    { stage = 0
    , rot = pi / 4
    , sliceAnim = 0
    , displayPerim = 4.0
    , crumbs = []
    }


sidesForStage : Int -> Int
sidesForStage stage =
    case stage of
        0 ->
            4

        1 ->
            8

        2 ->
            16

        3 ->
            32

        _ ->
            64


{-| Exact circumscribed perimeter divided by pie diameter: N * tan(pi / N).
-}
perimeterInWidths : Int -> Float
perimeterInWidths stage =
    let
        n =
            toFloat (sidesForStage stage)
    in
    n * tan (pi / n)


type alias Input =
    { left : Bool
    , right : Bool
    , aPressed : Bool
    , bPressed : Bool
    , startPressed : Bool
    }


step : Input -> State -> ( State, List String, Outcome )
step inp st =
    let
        rotDelta =
            (if inp.right then
                0.035

             else
                0
            )
                - (if inp.left then
                    0.035

                   else
                    0
                  )

        targetP =
            perimeterInWidths st.stage

        nextDisplay =
            st.displayPerim + (targetP - st.displayPerim) * 0.18

        nextCrumbs =
            st.crumbs
                |> List.filterMap
                    (\c ->
                        if c.life <= 1 then
                            Nothing

                        else
                            Just
                                { c
                                    | x = c.x + c.vx
                                    , y = c.y + c.vy
                                    , vy = c.vy + 0.08
                                    , life = c.life - 1
                                }
                    )

        base =
            { st
                | rot = st.rot + rotDelta
                , sliceAnim = max 0 (st.sliceAnim - 1)
                , displayPerim = nextDisplay
                , crumbs = nextCrumbs
            }
    in
    if inp.aPressed || inp.startPressed then
        if st.stage < 4 then
            let
                oldSides =
                    sidesForStage st.stage

                oldPolyR =
                    37 / cos (pi / toFloat oldSides)

                newStage =
                    st.stage + 1

                crumbs =
                    spawnCrumbs 192 84 oldPolyR oldSides base.rot

                sfx =
                    if newStage == 4 then
                        [ "slice", "smudge", "fanfare" ]

                    else
                        [ "slice" ]
            in
            ( { base
                | stage = newStage
                , sliceAnim = 20
                , crumbs = crumbs
              }
            , sfx
            , Ongoing
            )

        else
            ( base, [ "fanfare" ], Completed )

    else if inp.bPressed && st.stage > 0 then
        ( { base | stage = st.stage - 1 }, [ "boing" ], Ongoing )

    else
        ( base, [], Ongoing )


spawnCrumbs : Float -> Float -> Float -> Int -> Float -> List Crumb
spawnCrumbs cx cy radius sides rot =
    let
        n =
            min 16 (max 4 sides)

        stepA =
            2 * pi / toFloat n

        mk i =
            let
                a =
                    rot + stepA * toFloat i
            in
            { x = cx + radius * cos a
            , y = cy + radius * sin a
            , vx = cos a * 1.9
            , vy = sin a * 1.9 - 0.8
            , life = 26
            , col =
                if modBy 2 i == 0 then
                    palette.goldBright

                else
                    palette.terracotta
            }
    in
    List.map mk (List.range 0 (n - 1))



-- RENDERING


render : Int -> State -> List E.Value
render tick st =
    let
        sides =
            sidesForStage st.stage

        cx =
            192

        cy =
            84

        pieR =
            37

        polyR =
            pieR / cos (pi / toFloat sides)

        polyCol =
            case st.stage of
                0 ->
                    palette.terracotta

                1 ->
                    palette.amber

                2 ->
                    palette.sage

                3 ->
                    palette.tealBright

                _ ->
                    palette.goldBright

        -- Berry pie with sky-teal 1 WIDTH reference line straight across the middle!
        pieDraws =
            [ drawCircle cx cy (pieR + 2) palette.ink True
            , drawCircle cx cy pieR "#e5a657" True
            , drawCircle cx cy (pieR - 5) palette.berry True
            , drawLine (cx - 22) (cy - 14) (cx + 22) (cy - 14) 2 "#e5a657"
            , drawLine (cx - 22) (cy + 14) (cx + 22) (cy + 14) 2 "#e5a657"
            , drawLine (cx - 14) (cy - 22) (cx - 14) (cy + 22) 2 "#e5a657"
            , drawLine (cx + 14) (cy - 22) (cx + 14) (cy + 22) 2 "#e5a657"

            -- Clear sky-teal 1 WIDTH bar right across the pie
            , drawLine (cx - pieR) cy (cx + pieR) cy 4 palette.ink
            , drawLine (cx - pieR) cy (cx + pieR) cy 2 palette.tealBright
            , drawRect (cx - 24) (cy - 5) 48 10 palette.ink
            , drawText "1 WIDTH" cx (cy - 3) palette.tealBright 1 1
            ]

        -- On stage 0 (Square), label each of the 4 sides "1" so 1+1+1+1 = 4 WIDTHS is unmistakable!
        squareSideLabels =
            if st.stage == 0 then
                let
                    lbl a =
                        let
                            lx =
                                cx + (pieR + 10) * cos a

                            ly =
                                cy + (pieR + 10) * sin a
                        in
                        [ drawCircle lx ly 6 palette.ink True
                        , drawText "1" lx (ly - 3) palette.goldBright 1 1
                        ]
                in
                List.concatMap lbl [ st.rot + pi / 4, st.rot + 3 * pi / 4, st.rot + 5 * pi / 4, st.rot + 7 * pi / 4 ]

            else
                []

        -- Spiky wasted corners flashing when stage < 4
        cornerDots =
            if st.stage < 4 then
                let
                    stepA =
                        2 * pi / toFloat sides

                    flash =
                        modBy 24 tick < 12

                    mk i =
                        let
                            a =
                                st.rot + stepA * toFloat i
                        in
                        drawCircle (cx + polyR * cos a) (cy + polyR * sin a) (if flash then 3 else 2) palette.goldBright True
                in
                List.map mk (List.range 0 (min 15 (sides - 1)))

            else
                List.map
                    (\i ->
                        let
                            a =
                                st.rot + toFloat i * (2 * pi / 6)
                        in
                        drawSprite "sparkle" (cx + (pieR + 9) * cos a) (cy + (pieR + 9) * sin a) 2 False False 1
                    )
                    (List.range 0 5)

        sliceDraws =
            if st.sliceAnim > 0 then
                let
                    sx =
                        cx - 56 + toFloat (20 - st.sliceAnim) * 5.6
                in
                [ drawLine sx 36 (sx - 18) 132 3 palette.goldBright
                , drawSprite "ruler" sx 84 2 False False 2
                ]

            else
                []

        crumbDraws =
            List.map (\c -> drawRect (c.x - 2) (c.y - 2) 4 4 c.col) st.crumbs

        archBob =
            if st.sliceAnim > 0 then
                -4

            else
                sin (toFloat tick * 0.08) * 1.5

        -- Left badge: Archimedes + SIDES
        leftPanel =
            drawBox 14 30 86 42 palette.darkOlive palette.ink palette.gold
                ++ [ drawText "SIDES" 57 36 palette.sage 1 1
                   , drawText (String.fromInt sides) 57 48 palette.goldBright 1 2
                   , drawSprite "archimedes_npc" 56 (102 + archBob) 2 False False 3
                   , drawSprite "ruler" 78 (98 + archBob) 2 False False 2
                   ]

        -- Right badge: AROUND = X.XX WIDTHS!
        rightStatus =
            case st.stage of
                0 ->
                    "TOO BIG!"

                1 ->
                    "SHRINKING!"

                2 ->
                    "CLOSER!"

                3 ->
                    "SO CLOSE!"

                _ ->
                    "THAT'S PI!"

        rightPanel =
            drawBox 284 30 86 88 palette.darkOlive palette.ink polyCol
                ++ [ drawText "AROUND BOX" 327 38 palette.cream 1 1
                   , drawText (formatTwoDecimals st.displayPerim) 327 54 polyCol 1 2
                   , drawText "WIDTHS" 327 76 palette.sage 1 1
                   , drawRect 292 90 70 1 palette.midOlive
                   , drawText rightStatus 327 98 polyCol 1 1
                   ]

        -- Shared 0..4 WIDTHS ruler directly below the pie!
        rulerDraws =
            drawWidthRuler 42 146 300 st.displayPerim 4.0 True palette.ink

        -- Bottom PIP coaching bar
        ( line1, line2, aLabel ) =
            case st.stage of
                0 ->
                    ( "A SQUARE BOX IS 4 WIDTHS AROUND - TOO BIG!"
                    , "CHOP THE SPIKY CORNERS TO SHRINK IT TOWARD PI!"
                    , "CHOP TO 8!"
                    )

                1 ->
                    ( "8 SIDES = 3.31 WIDTHS! IT SHRANK A LOT!"
                    , "STILL A BIT SPIKY - CHOP CORNERS AGAIN!"
                    , "CHOP TO 16!"
                    )

                2 ->
                    ( "16 SIDES = 3.18 WIDTHS! GETTING SMOOTHER!"
                    , "CHOP AGAIN TO HUG THE PIE CLOSER!"
                    , "CHOP TO 32!"
                    )

                3 ->
                    ( "32 SIDES = 3.15 WIDTHS! ALMOST A CIRCLE!"
                    , "ONE LAST CHOP TO LOCK ONTO 3.14 (PI)!"
                    , "CHOP TO 64!"
                    )

                _ ->
                    ( "64 SIDES = 3.14 WIDTHS! HUGS THE PIE TIGHT!"
                    , "PI IS ALWAYS LESS THAN 4: IT'S 3 + A TINY BIT!"
                    , "UNLOCK CH 3!"
                    )

        bottomBar =
            drawPipBanner
                line1
                line2
                (st.stage == 4)
                tick
                (drawButtonCap 59 218 "A" btnColorA
                    ++ [ drawText aLabel 73 219 palette.goldBright 0 1 ]
                    ++ drawButtonCap 176 218 "B" btnColorB
                    ++ [ drawText "UN-CHOP" 190 219 palette.cream 0 1
                       , drawText "SEL:HUB" 320 219 palette.sage 0 1
                       ]
                )
    in
    [ drawRect 0 0 384 22 palette.ink
    , drawRect 0 21 384 1 palette.sage
    , drawText "CH 2: CHOP THE BOX" 10 7 palette.gold 0 1
    , drawText (String.fromInt sides ++ " SIDES = " ++ formatTwoDecimals st.displayPerim ++ " WIDTHS") 374 7 palette.cream 2 1
    , drawRect 0 22 384 158 palette.cream
    , drawRect 0 22 8 158 palette.creamDark
    , drawRect 376 22 8 158 palette.creamDark
    ]
        ++ pieDraws
        ++ drawPolygon cx cy polyR sides st.rot 4 palette.ink
        ++ drawPolygon cx cy polyR sides st.rot 2 polyCol
        ++ squareSideLabels
        ++ cornerDots
        ++ sliceDraws
        ++ crumbDraws
        ++ leftPanel
        ++ rightPanel
        ++ rulerDraws
        ++ bottomBar
