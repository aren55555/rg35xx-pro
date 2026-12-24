module RollChapter exposing
    ( Outcome(..)
    , Phase(..)
    , State
    , init
    , render
    , step
    )

{-| Chapter 1: ROLL & MEASURE
Teaches the core meaning of Pi directly:
  1. Stamp 1 exact circle width (diameter) across the middle and onto the floor track (0..4 widths).
  2. Hold Right (or A) to roll the circle 1 full turn and watch the painted rim unroll onto the floor.
  3. Repeat for Tiny Cookie, Bike Wheel, and Giant Pizza — EVERY circle lands at 3 WIDTHS + A TINY BIT (3.14)!
-}

import Draw
    exposing
        ( btnColorA
        , drawAlpha
        , drawArc
        , drawBox
        , drawButtonCap
        , drawCircle
        , drawLine
        , drawPipBanner
        , drawRect
        , drawSprite
        , drawText
        , formatTwoDecimals
        , palette
        )
import Json.Encode as E


type Phase
    = PhaseMeasure
    | PhaseStamping Int
    | PhaseRoll
    | PhaseLanded
    | PhaseSummary


type Outcome
    = Ongoing
    | Completed


type alias State =
    { round : Int -- 0 = Tiny Cookie, 1 = Bike Wheel, 2 = Giant Pizza
    , phase : Phase
    , roll : Float -- 0.0 .. 1.0 (full turn)
    , highestWholePassed : Int -- 0..3 for crisp ding SFX on crossing 1, 2, 3 widths
    , sparkleTimer : Int
    }


init : State
init =
    { round = 0
    , phase = PhaseMeasure
    , roll = 0
    , highestWholePassed = 0
    , sparkleTimer = 0
    }


type alias CircleSpec =
    { name : String
    , radius : Float
    , trackX0 : Float
    }


circleSpec : Int -> CircleSpec
circleSpec idx =
    case idx of
        0 ->
            { name = "TINY COOKIE", radius = 17, trackX0 = 114 }

        1 ->
            { name = "BIKE WHEEL", radius = 28, trackX0 = 72 }

        _ ->
            { name = "GIANT PIZZA", radius = 39, trackX0 = 34 }


groundY : Float
groundY =
    132


type alias Input =
    { left : Bool
    , right : Bool
    , aHeld : Bool
    , aPressed : Bool
    , bPressed : Bool
    , startPressed : Bool
    }


step : Input -> State -> ( State, List String, Outcome )
step inp st =
    let
        base =
            { st | sparkleTimer = max 0 (st.sparkleTimer - 1) }
    in
    case st.phase of
        PhaseMeasure ->
            if inp.aPressed || inp.startPressed || inp.right then
                ( { base | phase = PhaseStamping 24 }, [ "stamp" ], Ongoing )

            else
                ( base, [], Ongoing )

        PhaseStamping t ->
            if t <= 1 then
                ( { base | phase = PhaseRoll, roll = 0, highestWholePassed = 0 }, [ "sparkle" ], Ongoing )

            else
                ( { base | phase = PhaseStamping (t - 1) }, [], Ongoing )

        PhaseRoll ->
            let
                movingFwd =
                    inp.right || inp.aHeld

                movingBack =
                    inp.left && not movingFwd

                delta =
                    if movingFwd then
                        0.014

                    else if movingBack then
                        -0.014

                    else
                        0

                nextRoll =
                    clamp 0 1 (st.roll + delta)

                widths =
                    nextRoll * pi

                wholeNow =
                    min 3 (floor widths)

                crossedNewWhole =
                    wholeNow > st.highestWholePassed

                nextHighest =
                    if movingBack then
                        wholeNow

                    else
                        max st.highestWholePassed wholeNow
            in
            if nextRoll >= 1.0 then
                ( { base
                    | roll = 1.0
                    , highestWholePassed = 3
                    , phase = PhaseLanded
                    , sparkleTimer = 60
                  }
                , [ "smudge", "fanfare" ]
                , Ongoing
                )

            else
                ( { base
                    | roll = nextRoll
                    , highestWholePassed = nextHighest
                    , sparkleTimer =
                        if crossedNewWhole then
                            18

                        else
                            base.sparkleTimer
                  }
                , if crossedNewWhole then
                    [ "ding" ]

                  else
                    []
                , Ongoing
                )

        PhaseLanded ->
            if inp.aPressed || inp.startPressed then
                if st.round < 2 then
                    ( { round = st.round + 1
                      , phase = PhaseMeasure
                      , roll = 0
                      , highestWholePassed = 0
                      , sparkleTimer = 0
                      }
                    , [ "door" ]
                    , Ongoing
                    )

                else
                    ( { base | phase = PhaseSummary, sparkleTimer = 50 }, [ "fanfare" ], Ongoing )

            else if inp.left then
                -- Let kids roll backward to watch again!
                ( { base | phase = PhaseRoll, roll = 0.96, highestWholePassed = 3 }, [], Ongoing )

            else
                ( base, [], Ongoing )

        PhaseSummary ->
            if inp.aPressed || inp.startPressed then
                ( base, [ "fanfare" ], Completed )

            else
                ( base, [], Ongoing )



-- RENDERING


render : Int -> State -> List E.Value
render tick st =
    case st.phase of
        PhaseSummary ->
            renderSummary tick

        _ ->
            renderActiveRound tick st


renderActiveRound : Int -> State -> List E.Value
renderActiveRound tick st =
    let
        spec =
            circleSpec st.round

        r =
            spec.radius

        diam =
            r * 2

        x0 =
            spec.trackX0

        cx =
            x0 + st.roll * diam * pi

        cy =
            groundY - r

        rot =
            st.roll * 2 * pi

        widthsRolled =
            st.roll * pi

        -- Track ruler blocks (0..4 widths stamped on the floor)
        stampedCount =
            case st.phase of
                PhaseMeasure ->
                    0

                PhaseStamping t ->
                    min 4 (1 + (24 - t) // 6)

                _ ->
                    4

        trackBlock i =
            let
                bx =
                    x0 + toFloat i * diam

                passed =
                    widthsRolled >= toFloat (i + 1) - 0.01

                blockCol =
                    if i == 0 then
                        if passed then
                            palette.teal

                        else
                            "#2f5c58"

                    else if i == 1 then
                        if passed then
                            palette.amber

                        else
                            "#5c492a"

                    else if i == 2 then
                        if passed then
                            palette.terracotta

                        else
                            "#5e3530"

                    else
                        "#334538"
            in
            [ drawRect bx groundY diam 18 palette.ink
            , drawRect (bx + 1) (groundY + 1) (diam - 2) 16 blockCol
            , drawText (String.fromInt (i + 1)) (bx + diam / 2) (groundY + 6) palette.highlight 1 1
            ]

        trackDraws =
            -- Base floor line
            [ drawRect 12 groundY 360 2 palette.ink
            , drawRect 12 (groundY + 18) 360 28 "#c9b683"
            ]
                ++ (if stampedCount == 0 then
                        -- Faint dashed preview track
                        [ drawRect x0 (groundY + 2) (diam * 4) 14 "#d0bf90"
                        , drawText "FLOOR TRACK READY TO MEASURE!" (x0 + diam * 2) (groundY + 6) palette.woodDark 1 1
                        ]

                    else
                        List.concatMap trackBlock (List.range 0 (stampedCount - 1))
                            ++ [ drawText "0" x0 (groundY + 21) palette.ink 1 1
                               , drawText "1" (x0 + diam) (groundY + 21) palette.ink 1 1
                               , drawText "2" (x0 + diam * 2) (groundY + 21) palette.ink 1 1
                               , drawText "3" (x0 + diam * 3) (groundY + 21) palette.ink 1 1
                               , drawText "4" (x0 + diam * 4) (groundY + 21) palette.ink 1 1
                               ]
                   )

        -- Bright unrolled golden ribbon trail along ground from x0 to cx
        unrolledRibbon =
            if st.roll > 0.005 then
                let
                    trailW =
                        cx - x0

                    bitStart =
                        x0 + 3 * diam

                    bitW =
                        max 0 (cx - bitStart)
                in
                [ drawRect x0 (groundY - 4) trailW 5 palette.ink
                , drawRect x0 (groundY - 3) trailW 3 palette.gold
                ]
                    ++ (if bitW > 0.5 then
                            [ drawRect bitStart (groundY - 5) bitW 7 palette.goldBright
                            , drawRect bitStart (groundY + 1) bitW 16 palette.goldBright
                            ]

                        else
                            []
                       )

            else
                []

        -- Circle body (Cookie, Bike Wheel, or Giant Pizza) rotating accurately!
        circleBody =
            renderRollingObject st.round cx cy r rot

        -- Remaining ribbon still wrapped around the rim (shrinks as it unrolls!)
        remainingArc =
            if st.roll < 0.995 then
                let
                    remStart =
                        pi / 2

                    remEnd =
                        pi / 2 + (1 - st.roll) * 2 * pi
                in
                drawArc cx cy (r + 2) remStart remEnd 24 3 palette.goldBright

            else
                []

        -- Bright paint star on the exact rim touch-point so the kid watches 1 FULL TURN!
        rimStarAngle =
            pi / 2 + rot

        rimStarX =
            cx + (r + 2) * cos rimStarAngle

        rimStarY =
            cy + (r + 2) * sin rimStarAngle

        rimMarker =
            [ drawCircle rimStarX rimStarY 4 palette.ink True
            , drawCircle rimStarX rimStarY 2.5 palette.goldBright True
            ]

        -- Sky-teal 1 WIDTH bar right across the circle's middle during Measure / Stamping
        widthBarDraws =
            case st.phase of
                PhaseMeasure ->
                    let
                        pulse =
                            if modBy 26 tick < 13 then
                                palette.tealBright

                            else
                                palette.teal
                    in
                    [ drawLine (cx - r) cy (cx + r) cy 6 palette.ink
                    , drawLine (cx - r) cy (cx + r) cy 4 pulse
                    , drawRect (cx - r - 1) (cy - 6) 2 12 palette.ink
                    , drawRect (cx + r - 1) (cy - 6) 2 12 palette.ink
                    , drawRect (cx - 28) (cy - r - 17) 56 12 palette.ink
                    , drawRect (cx - 27) (cy - r - 16) 54 10 palette.teal
                    , drawText "1 WIDTH" cx (cy - r - 14) palette.ink 1 1
                    ]

                PhaseStamping _ ->
                    [ drawLine (cx - r) cy (cx + r) cy 5 palette.tealBright ]

                _ ->
                    -- Subtle persistent diameter reference inside the rolling circle!
                    [ drawAlpha 0.45
                    , drawLine (cx - r * cos rot) (cy - r * sin rot) (cx + r * cos rot) (cy + r * sin rot) 2 palette.tealBright
                    , drawAlpha 1.0
                    ]

        -- Top live readout banner (shows widths rolled & landing Pi celebration!)
        piSpotX =
            x0 + diam * pi

        topReadout =
            case st.phase of
                PhaseMeasure ->
                    drawBox 102 27 180 20 palette.darkOlive palette.ink palette.teal
                        ++ [ drawText ("1 WIDTH = ACROSS " ++ spec.name) 192 34 palette.tealBright 1 1 ]

                PhaseStamping _ ->
                    drawBox 116 27 152 20 palette.darkOlive palette.ink palette.teal
                        ++ [ drawText "STAMPING 1, 2, 3, 4..." 192 34 palette.goldBright 1 1 ]

                PhaseRoll ->
                    let
                        turnPct =
                            String.fromInt (round (st.roll * 100)) ++ "%"
                    in
                    drawBox 58 27 268 20 palette.darkOlive palette.ink palette.gold
                        ++ [ drawText ("ROLLED: " ++ formatTwoDecimals widthsRolled ++ " WIDTHS") 146 34 palette.goldBright 1 1
                           , drawText ("TURN: " ++ turnPct) 274 34 palette.tealBright 1 1
                           ]

                PhaseLanded ->
                    drawBox 30 27 324 22 palette.darkOlive palette.ink palette.goldBright
                        ++ [ drawText "1 FULL TURN = 3 WIDTHS + A TINY BIT! (PI = 3.14)" 192 35 palette.goldBright 1 1
                           , drawSprite "pi_small" piSpotX (groundY + 34) 2 False False 1
                           , drawSprite "sparkle" (cx - r - 10) (cy - 10) 2 False False 1
                           , drawSprite "sparkle" (cx + r + 10) (cy - 10) 2 False False 1
                           ]

                PhaseSummary ->
                    []

        -- Bottom PIP coaching bar (1 clear action at a time!)
        bottomBar =
            case st.phase of
                PhaseMeasure ->
                    drawPipBanner
                        ("MEASURE ACROSS THIS " ++ spec.name ++ "!")
                        "SEE HOW WIDE IT IS? LET'S STAMP IT ON THE FLOOR!"
                        True
                        tick
                        (drawButtonCap 59 218 "A" btnColorA
                            ++ [ drawText "MEASURE 1 WIDTH" 73 219 palette.goldBright 0 1
                               , drawText "SEL:HUB" 320 219 palette.sage 0 1
                               ]
                        )

                PhaseStamping _ ->
                    drawPipBanner
                        "EACH FLOOR BLOCK = 1 EXACT CIRCLE WIDTH!"
                        "GET READY TO ROLL 1 FULL TURN..."
                        True
                        tick
                        []

                PhaseRoll ->
                    drawPipBanner
                        "WATCH THE GOLD DOT GO ALL THE WAY AROUND ONCE!"
                        "HOW MANY WIDTHS WILL 1 FULL TURN ROLL?"
                        False
                        tick
                        (drawButtonCap 59 218 "A" btnColorA
                            ++ [ drawText "OR HOLD [>] TO ROLL!" 73 219 palette.goldBright 0 1
                               , drawText "[<] BACK" 236 219 palette.cream 0 1
                               , drawText "SEL:HUB" 320 219 palette.sage 0 1
                               ]
                        )

                PhaseLanded ->
                    let
                        nextLabel =
                            if st.round == 0 then
                                "NEXT: BIKE WHEEL!"

                            else if st.round == 1 then
                                "NEXT: GIANT PIZZA!"

                            else
                                "SEE ALL 3 CIRCLES!"
                    in
                    drawPipBanner
                        ("AHA! " ++ spec.name ++ " ROLLED 3 WIDTHS + A TINY BIT!")
                        "THAT NUMBER IS PI (ABOUT 3.14)!"
                        True
                        tick
                        (drawButtonCap 59 218 "A" btnColorA
                            ++ [ drawText nextLabel 73 219 palette.goldBright 0 1
                               , drawText "[<] ROLL AGAIN" 214 219 palette.cream 0 1
                               , drawText "SEL:HUB" 320 219 palette.sage 0 1
                               ]
                        )

                PhaseSummary ->
                    []
    in
    [ -- Top bar
      drawRect 0 0 384 22 palette.ink
    , drawRect 0 21 384 1 palette.sage
    , drawText "CH 1: ROLL & MEASURE" 10 7 palette.gold 0 1
    , drawText ("CIRCLE " ++ String.fromInt (st.round + 1) ++ "/3: " ++ spec.name) 374 7 palette.cream 2 1

    -- Warm cream sandstone workshop backdrop
    , drawRect 0 22 384 158 "#e6dbb9"
    ]
        ++ trackDraws
        ++ unrolledRibbon
        ++ circleBody
        ++ remainingArc
        ++ rimMarker
        ++ widthBarDraws
        ++ topReadout
        ++ bottomBar


renderRollingObject : Int -> Float -> Float -> Float -> Float -> List E.Value
renderRollingObject roundIdx cx cy r rot =
    case roundIdx of
        0 ->
            -- Tiny chocolate chip cookie!
            let
                chip a dist =
                    drawCircle (cx + dist * cos (rot + a)) (cy + dist * sin (rot + a)) 2 palette.woodDark True
            in
            [ drawCircle cx cy (r + 1) palette.ink True
            , drawCircle cx cy r "#d89c52" True
            , drawCircle cx cy (r - 2) "#e8b970" True
            , chip 0.4 7
            , chip 1.8 9
            , chip 3.3 8
            , chip 4.9 6
            , chip 0.0 2
            ]

        1 ->
            -- Bicycle / Chariot Wheel with rotating spokes!
            let
                spoke i =
                    let
                        a =
                            rot + toFloat i * (2 * pi / 6)
                    in
                    drawLine cx cy (cx + (r - 4) * cos a) (cy + (r - 4) * sin a) 2 palette.woodDark
            in
            [ drawCircle cx cy (r + 1) palette.ink True
            , drawCircle cx cy r palette.woodLight True
            , drawCircle cx cy (r - 5) "#e6dbb9" True
            ]
                ++ List.map spoke (List.range 0 5)
                ++ [ drawCircle cx cy 5 palette.woodDark True
                   , drawCircle cx cy 2.5 palette.gold True
                   ]

        _ ->
            -- Giant Pepperoni Pizza!
            let
                sliceLine i =
                    let
                        a =
                            rot + toFloat i * (pi / 3)
                    in
                    drawLine (cx - (r - 5) * cos a) (cy - (r - 5) * sin a) (cx + (r - 5) * cos a) (cy + (r - 5) * sin a) 1 palette.amber

                pep a dist =
                    drawCircle (cx + dist * cos (rot + a)) (cy + dist * sin (rot + a)) 4 palette.terracotta True
            in
            [ drawCircle cx cy (r + 1) palette.ink True
            , drawCircle cx cy r "#d99241" True
            , drawCircle cx cy (r - 5) "#f4ce5c" True
            ]
                ++ List.map sliceLine (List.range 0 2)
                ++ [ pep 0.4 16
                   , pep 1.5 22
                   , pep 2.6 15
                   , pep 3.8 21
                   , pep 5.0 17
                   , pep 5.9 9
                   ]


{-| Side-by-side summary proving ALL 3 sizes (Tiny, Medium, Giant) land at 3 + A TINY BIT!
-}
renderSummary : Int -> List E.Value
renderSummary tick =
    let
        row y label col rad =
            let
                barX =
                    136

                unitW =
                    54
            in
            [ drawCircle 38 y rad palette.ink True
            , drawCircle 38 y (rad - 1) col True
            , drawText label 66 (y - 3) palette.ink 0 1

            -- 3 width blocks + glowing tiny bit (all aligned to 3.14!)
            , drawRect barX (y - 7) (unitW * 3 + 10) 14 palette.ink
            , drawRect (barX + 1) (y - 6) (unitW - 1) 12 palette.teal
            , drawRect (barX + unitW + 1) (y - 6) (unitW - 1) 12 palette.amber
            , drawRect (barX + unitW * 2 + 1) (y - 6) (unitW - 1) 12 palette.terracotta
            , drawRect (barX + unitW * 3 + 1) (y - 6) 8 12 palette.goldBright
            , drawText "1" (barX + unitW * 0.5) (y - 3) palette.ink 1 1
            , drawText "2" (barX + unitW * 1.5) (y - 3) palette.ink 1 1
            , drawText "3" (barX + unitW * 2.5) (y - 3) palette.ink 1 1
            , drawText "= 3.14!" 326 (y - 3) palette.darkOlive 0 1
            ]

        piLineX =
            136 + 54 * pi
    in
    [ drawRect 0 0 384 22 palette.ink
    , drawRect 0 21 384 1 palette.sage
    , drawText "CH 1 COMPLETE: BIG OR SMALL = SAME PI!" 192 7 palette.goldBright 1 1
    , drawRect 0 22 384 158 palette.cream

    -- Vertical golden Pi alignment line through all 3 rows!
    , drawRect (piLineX - 1) 34 2 132 palette.gold
    , drawSprite "pi_small" piLineX 30 2 False False 1
    ]
        ++ row 62 "TINY" "#e8b970" 9
        ++ row 102 "MEDIUM" palette.woodLight 14
        ++ row 146 "GIANT" "#f4ce5c" 19
        ++ drawPipBanner
            "TINY OR GIANT - EVERY CIRCLE IS THE SAME!"
            "1 FULL TURN = 3 WIDTHS + A TINY BIT (3.14)!"
            True
            tick
            (drawButtonCap 59 218 "A" btnColorA
                ++ [ drawText "UNLOCK CH 2: CHOP THE BOX!" 73 219 palette.goldBright 0 1 ]
            )
