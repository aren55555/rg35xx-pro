module RibbonChapter exposing
    ( Outcome(..)
    , State
    , init
    , render
    , step
    )

{-| Chapter 3: RIBBON SHOP (Use Your Pi Superpower!)
Lets the child apply what they learned across 3 playful orders:
  - Order 1 (Birthday Cake): Choose 2, 3, 3 + A BIT (PI), or 4 widths and watch the ribbon wrap!
    Too short leaves a visible gap; too long dangles a goofy floppy tail; PI fits perfectly!
  - Order 2 (Koi Pond): Same visual wrap test with shuffled options!
  - Order 3 (Giant Ferris Wheel): Stretch & cut your own glowing light-rope (0..4.5 widths)
    with Left/Right and press [A] to wrap-test it around the Ferris Wheel!
-}

import Draw
    exposing
        ( btnColorA
        , drawArc
        , drawBox
        , drawButtonCap
        , drawCircle
        , drawLine
        , drawPipBanner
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


type WrapResult
    = NoTestYet
    | Wrapping Float Float -- currentWidths, targetWidths
    | ResultTooShort Float
    | ResultTooLong Float
    | ResultPerfect


type alias ChoiceOption =
    { label : String
    , widths : Float
    }


type alias State =
    { order : Int -- 0 = Birthday Cake, 1 = Koi Pond, 2 = Ferris Wheel (custom stretch!)
    , cursor : Int -- 0..3 for orders 0 & 1
    , customWidths : Float -- 1.0 .. 4.5 for order 2
    , wrapResult : WrapResult
    , wiggleTimer : Int
    , wheelSpin : Float
    }


init : State
init =
    { order = 0
    , cursor = 0
    , customWidths = 2.0
    , wrapResult = NoTestYet
    , wiggleTimer = 0
    , wheelSpin = 0
    }


optionsForOrder : Int -> List ChoiceOption
optionsForOrder orderIdx =
    case orderIdx of
        0 ->
            [ { label = "2 WIDTHS", widths = 2.0 }
            , { label = "3 WIDTHS", widths = 3.0 }
            , { label = "3 + A BIT (PI)", widths = pi }
            , { label = "4 WIDTHS", widths = 4.0 }
            ]

        _ ->
            [ { label = "3 WIDTHS", widths = 3.0 }
            , { label = "4 WIDTHS", widths = 4.0 }
            , { label = "2 WIDTHS", widths = 2.0 }
            , { label = "3 + A BIT (PI)", widths = pi }
            ]


optionAt : Int -> Int -> ChoiceOption
optionAt orderIdx idx =
    optionsForOrder orderIdx
        |> List.drop idx
        |> List.head
        |> Maybe.withDefault { label = "3 + A BIT (PI)", widths = pi }


type alias Input =
    { left : Bool
    , right : Bool
    , upPressed : Bool
    , downPressed : Bool
    , aPressed : Bool
    , startPressed : Bool
    }


step : Input -> State -> ( State, List String, Outcome )
step inp st =
    let
        base =
            { st
                | wiggleTimer = max 0 (st.wiggleTimer - 1)
                , wheelSpin =
                    if st.wrapResult == ResultPerfect then
                        st.wheelSpin + 0.035

                    else
                        st.wheelSpin
            }
    in
    case st.wrapResult of
        Wrapping cur target ->
            let
                nextCur =
                    min target (cur + 0.14)
            in
            if nextCur >= target then
                if target < 3.04 then
                    ( { base | wrapResult = ResultTooShort target, wiggleTimer = 24 }, [ "boing" ], Ongoing )

                else if target > 3.26 then
                    ( { base | wrapResult = ResultTooLong target, wiggleTimer = 24 }, [ "boing" ], Ongoing )

                else
                    ( { base | wrapResult = ResultPerfect }, [ "smudge", "fanfare" ], Ongoing )

            else
                ( { base | wrapResult = Wrapping nextCur target }, [], Ongoing )

        ResultPerfect ->
            if inp.aPressed || inp.startPressed then
                if st.order < 2 then
                    ( { order = st.order + 1
                      , cursor = 0
                      , customWidths = 2.0
                      , wrapResult = NoTestYet
                      , wiggleTimer = 0
                      , wheelSpin = 0
                      }
                    , [ "door" ]
                    , Ongoing
                    )

                else
                    ( base, [ "fanfare" ], Completed )

            else
                ( base, [], Ongoing )

        _ ->
            if st.order < 2 then
                -- Choice orders (Cake & Koi Pond)
                let
                    nextCursor =
                        if inp.upPressed then
                            modBy 4 (st.cursor + 3)

                        else if inp.downPressed then
                            modBy 4 (st.cursor + 1)

                        else
                            st.cursor

                    moved =
                        nextCursor /= st.cursor

                    movedState =
                        { base
                            | cursor = nextCursor
                            , wrapResult =
                                if moved then
                                    NoTestYet

                                else
                                    base.wrapResult
                        }
                in
                if inp.aPressed || inp.startPressed then
                    let
                        chosen =
                            optionAt st.order nextCursor
                    in
                    ( { movedState | wrapResult = Wrapping 0 chosen.widths }, [ "thunk" ], Ongoing )

                else
                    ( movedState
                    , if moved then
                        [ "tick" ]

                      else
                        []
                    , Ongoing
                    )

            else
                -- Order 3: Custom stretchy light-rope for Giant Ferris Wheel!
                let
                    delta =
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

                    nextW =
                        clamp 1.0 4.4 (st.customWidths + delta)

                    changed =
                        abs (nextW - st.customWidths) > 0.001

                    movedState =
                        { base
                            | customWidths = nextW
                            , wrapResult =
                                if changed then
                                    NoTestYet

                                else
                                    base.wrapResult
                        }
                in
                if inp.aPressed || inp.startPressed then
                    ( { movedState | wrapResult = Wrapping 0 nextW }, [ "thunk" ], Ongoing )

                else
                    ( movedState, [], Ongoing )



-- RENDERING


render : Int -> State -> List E.Value
render tick st =
    if st.order < 2 then
        renderChoiceOrder tick st

    else
        renderCustomOrder tick st


renderChoiceOrder : Int -> State -> List E.Value
renderChoiceOrder tick st =
    let
        orderName =
            if st.order == 0 then
                "BIRTHDAY CAKE"

            else
                "KOI POND"

        wiggle =
            if st.wiggleTimer > 0 then
                sin (toFloat st.wiggleTimer * 1.5) * 4

            else
                0

        cx =
            104 + wiggle

        cy =
            100

        rad =
            if st.order == 0 then
                40

            else
                44

        circleArt =
            if st.order == 0 then
                -- Cute Birthday Cake top-down with frosting & candle!
                [ drawCircle cx cy (rad + 2) palette.ink True
                , drawCircle cx cy rad "#f29ab0" True
                , drawCircle cx cy (rad - 6) "#fff3e6" True
                , drawCircle (cx - 14) (cy - 12) 3 palette.teal True
                , drawCircle (cx + 15) (cy - 10) 3 palette.gold True
                , drawCircle (cx - 12) (cy + 14) 3 palette.amber True
                , drawCircle (cx + 14) (cy + 12) 3 "#f29ab0" True
                , drawCircle cx cy 6 palette.terracotta True
                , drawCircle cx cy 3 palette.goldBright True
                ]

            else
                -- Cozy Koi Pond with lily pads & bright orange koi!
                [ drawCircle cx cy (rad + 2) palette.ink True
                , drawCircle cx cy rad "#7b8a82" True
                , drawCircle cx cy (rad - 5) "#3b8ea5" True
                , drawCircle (cx - 14) (cy - 12) 9 palette.midOlive True
                , drawCircle (cx + 16) (cy + 10) 7 palette.sage True
                , drawCircle (cx + 8) (cy - 12) 4 palette.amber True
                , drawCircle (cx + 12) (cy - 10) 3 palette.terracotta True
                ]

        widthBar =
            [ drawLine (cx - rad) cy (cx + rad) cy 4 palette.ink
            , drawLine (cx - rad) cy (cx + rad) cy 2 palette.tealBright
            , drawRect (cx - 24) (cy - 5) 48 10 palette.ink
            , drawText "1 WIDTH" cx (cy - 3) palette.tealBright 1 1
            ]

        wrapDraws =
            renderWrappedRibbon cx cy rad st.wrapResult tick

        -- Right choice cards (x = 196..372)
        drawChoiceCard idx opt =
            let
                y =
                    32 + toFloat idx * 35

                selected =
                    st.cursor == idx

                bg =
                    if selected then
                        palette.darkOlive

                    else
                        "#354a3c"

                border =
                    if selected then
                        palette.goldBright

                    else
                        palette.sage

                -- Mini visual width strip inside each button!
                miniX =
                    206

                miniY =
                    y + 16

                unit =
                    34

                w1 =
                    min unit (opt.widths * unit)

                w2 =
                    max 0 (min unit ((opt.widths - 1) * unit))

                w3 =
                    max 0 (min unit ((opt.widths - 2) * unit))

                wBit =
                    max 0 (min ((pi - 3.0) * unit) ((opt.widths - 3) * unit))

                wOver =
                    max 0 ((opt.widths - pi) * unit)
            in
            drawBox 196 y 176 31 bg palette.ink border
                ++ [ drawText
                        (if selected then
                            "> " ++ opt.label

                         else
                            "  " ++ opt.label
                        )
                        204
                        (y + 5)
                        (if selected then
                            palette.goldBright

                         else
                            palette.cream
                        )
                        0
                        1
                   , drawRect miniX miniY (unit * 4) 9 "#1a2820"
                   , drawRect miniX miniY w1 9 palette.teal
                   , drawRect (miniX + unit) miniY w2 9 palette.amber
                   , drawRect (miniX + unit * 2) miniY w3 9 palette.terracotta
                   , drawRect (miniX + unit * 3) miniY wBit 9 palette.goldBright
                   , drawRect (miniX + pi * unit) miniY wOver 9 "#d95565"
                   ]

        choicesDraws =
            List.indexedMap drawChoiceCard (optionsForOrder st.order)
                |> List.concat

        ( line1, line2, aLabel ) =
            case st.wrapResult of
                ResultTooShort w ->
                    if w < 2.5 then
                        ( "BOING! 2 WIDTHS IS WAY TOO SHORT - HUGE GAP!"
                        , "PICK A LONGER RIBBON AND TRY AGAIN!"
                        , "TEST RIBBON"
                        )

                    else
                        ( "SO CLOSE! 3 WIDTHS LEAVES A TINY GAP!"
                        , "CIRCLES NEED 3 WIDTHS + A TINY BIT!"
                        , "TEST RIBBON"
                        )

                ResultTooLong _ ->
                    ( "WHOA! 4 WIDTHS IS TOO LONG - FLOPPY EXTRA TAIL!"
                    , "CIRCLES ARE LESS THAN 4 WIDTHS! TRY AGAIN!"
                    , "TEST RIBBON"
                    )

                ResultPerfect ->
                    ( "PERFECT FIT! PI = 3 WIDTHS + A TINY BIT!"
                    , "NO GAP AND NO EXTRA TAIL!"
                    , if st.order == 0 then
                        "NEXT: KOI POND!"

                      else
                        "FINAL: FERRIS WHEEL!"
                    )

                _ ->
                    ( "HOW MUCH RIBBON FITS AROUND THIS " ++ orderName ++ "?"
                    , "PICK A LENGTH AND WATCH IT WRAP!"
                    , "WRAP TEST!"
                    )

        bottomBar =
            drawPipBanner
                line1
                line2
                (st.wrapResult == ResultPerfect)
                tick
                (drawButtonCap 59 218 "A" btnColorA
                    ++ [ drawText aLabel 73 219 palette.goldBright 0 1
                       , drawText "UP/DN PICK" 226 219 palette.cream 0 1
                       , drawText "SEL:HUB" 320 219 palette.sage 0 1
                       ]
                )
    in
    [ drawRect 0 0 384 22 palette.ink
    , drawRect 0 21 384 1 palette.sage
    , drawText "CH 3: RIBBON SHOP" 10 7 palette.gold 0 1
    , drawText ("ORDER " ++ String.fromInt (st.order + 1) ++ "/3: " ++ orderName) 374 7 palette.cream 2 1
    , drawRect 0 22 384 158 "#e6dbb9"
    ]
        ++ circleArt
        ++ widthBar
        ++ wrapDraws
        ++ choicesDraws
        ++ bottomBar


renderCustomOrder : Int -> State -> List E.Value
renderCustomOrder tick st =
    let
        wiggle =
            if st.wiggleTimer > 0 then
                sin (toFloat st.wiggleTimer * 1.5) * 4

            else
                0

        cx =
            192 + wiggle

        cy =
            76

        rad =
            38

        -- Giant Ferris Wheel with spokes & cheerful passenger pods!
        spoke i =
            let
                a =
                    st.wheelSpin + toFloat i * (2 * pi / 8)

                px =
                    cx + rad * cos a

                py =
                    cy + rad * sin a

                podCol =
                    if modBy 2 i == 0 then
                        palette.terracotta

                    else
                        palette.teal
            in
            [ drawLine cx cy px py 2 palette.woodDark
            , drawCircle px py 4 palette.ink True
            , drawCircle px py 2.5 podCol True
            ]

        ferrisDraws =
            [ -- Support legs
              drawLine cx cy (cx - 24) (cy + rad + 12) 4 palette.ink
            , drawLine cx cy (cx + 24) (cy + rad + 12) 4 palette.ink
            , drawCircle cx cy (rad + 1) palette.ink False
            , drawCircle cx cy rad palette.woodLight False
            ]
                ++ List.concatMap spoke (List.range 0 7)
                ++ [ drawCircle cx cy 6 palette.ink True
                   , drawCircle cx cy 4 palette.gold True
                   , drawLine (cx - rad) cy (cx + rad) cy 4 palette.ink
                   , drawLine (cx - rad) cy (cx + rad) cy 2 palette.tealBright
                   , drawRect (cx - 24) (cy - 5) 48 10 palette.ink
                   , drawText "1 WIDTH" cx (cy - 3) palette.tealBright 1 1
                   ]

        wrapDraws =
            renderWrappedRibbon cx cy rad st.wrapResult tick

        -- Left readout card: YOUR ROPE length
        ropeReadout =
            drawBox 14 36 106 54 palette.darkOlive palette.ink palette.gold
                ++ [ drawText "YOUR LIGHT ROPE" 67 44 palette.cream 1 1
                   , drawText (formatTwoDecimals st.customWidths) 67 58 palette.goldBright 1 2
                   , drawText "WIDTHS" 67 78 palette.sage 1 1
                   ]

        -- Right goal card
        goalCard =
            drawBox 264 36 106 54 palette.darkOlive palette.ink palette.teal
                ++ [ drawText "GOAL:" 317 44 palette.tealBright 1 1
                   , drawText "CUT JUST ENOUGH" 317 58 palette.cream 1 1
                   , drawText "FOR 1 FULL LOOP!" 317 70 palette.goldBright 1 1
                   ]

        -- Interactive stretchy ruler (hides Pi marker until solved so the kid aims for 3 + a bit!)
        rulerDraws =
            drawWidthRuler 36 140 312 st.customWidths 4.5 (st.wrapResult == ResultPerfect) palette.cream

        ( line1, line2, aLabel ) =
            case st.wrapResult of
                ResultTooShort _ ->
                    ( "TOO SHORT! THERE'S A GAP ON THE FERRIS WHEEL!"
                    , "HOLD [>] TO STRETCH JUST PAST 3 WIDTHS!"
                    , "WRAP TEST!"
                    )

                ResultTooLong _ ->
                    ( "TOO LONG! EXTRA ROPE IS DANGLING OFF!"
                    , "HOLD [<] TO TRIM CLOSER TO 3 + A TINY BIT!"
                    , "WRAP TEST!"
                    )

                ResultPerfect ->
                    ( "YOU NAILED IT! " ++ formatTwoDecimals st.customWidths ++ " WIDTHS = PI!"
                    , "YOU KNOW HOW TO MEASURE ANY CIRCLE!"
                    , "GET YOUR BADGE!"
                    )

                _ ->
                    ( "FINAL CHALLENGE: CUT THE ROPE YOURSELF!"
                    , "USE [<] [>] TO AIM FOR 3 WIDTHS + A TINY BIT!"
                    , "WRAP IT!"
                    )

        bottomBar =
            drawPipBanner
                line1
                line2
                (st.wrapResult == ResultPerfect)
                tick
                (drawButtonCap 59 218 "A" btnColorA
                    ++ [ drawText aLabel 73 219 palette.goldBright 0 1
                       , drawText "[<] [>] STRETCH" 204 219 palette.cream 0 1
                       , drawText "SEL:HUB" 320 219 palette.sage 0 1
                       ]
                )
    in
    [ drawRect 0 0 384 22 palette.ink
    , drawRect 0 21 384 1 palette.sage
    , drawText "CH 3: RIBBON SHOP" 10 7 palette.gold 0 1
    , drawText "ORDER 3/3: FERRIS WHEEL" 374 7 palette.cream 2 1
    , drawRect 0 22 384 158 "#243b2c"
    ]
        ++ ferrisDraws
        ++ wrapDraws
        ++ ropeReadout
        ++ goalCard
        ++ rulerDraws
        ++ bottomBar


{-| Visually wraps the chosen ribbon length around the circle:
  - 1 width = 2.0 radians around the rim.
  - Shows distinct colored width segments (1, 2, 3, + tiny bit).
  - If too short (< pi), highlights the pulsing GAP.
  - If too long (> pi), draws a goofy dangling extra tail!
-}
renderWrappedRibbon : Float -> Float -> Float -> WrapResult -> Int -> List E.Value
renderWrappedRibbon cx cy rad res tick =
    let
        activeWidths =
            case res of
                NoTestYet ->
                    0

                Wrapping cur _ ->
                    cur

                ResultTooShort w ->
                    w

                ResultTooLong w ->
                    w

                ResultPerfect ->
                    pi
    in
    if activeWidths <= 0.01 then
        []

    else
        let
            startA =
                -pi / 2

            arcRad =
                rad + 4

            drawSeg sStart sEnd col =
                let
                    a0 =
                        startA + sStart * 2.0

                    a1 =
                        startA + min activeWidths sEnd * 2.0
                in
                if activeWidths > sStart then
                    drawArc cx cy arcRad a0 a1 14 5 palette.ink
                        ++ drawArc cx cy arcRad a0 a1 14 3 col

                else
                    []

            segs =
                drawSeg 0 1 palette.teal
                    ++ drawSeg 1 2 palette.amber
                    ++ drawSeg 2 3 palette.terracotta
                    ++ drawSeg 3 pi palette.goldBright

            -- Show pulsing GAP when too short!
            gapDraws =
                case res of
                    ResultTooShort w ->
                        let
                            gapCol =
                                if modBy 20 tick < 10 then
                                    "#ff5656"

                                else
                                    palette.goldBright

                            a0 =
                                startA + w * 2.0

                            a1 =
                                startA + 2 * pi
                        in
                        drawArc cx cy arcRad a0 a1 10 4 gapCol
                            ++ [ drawRect (cx - 26) (cy - rad - 18) 52 11 palette.ink
                               , drawText "GAP!" cx (cy - rad - 16) gapCol 1 1
                               ]

                    ResultTooLong w ->
                        -- Goofy dangling extra ribbon tail sticking straight off the top!
                        let
                            extraPx =
                                min 46 ((w - pi) * 44)

                            sway =
                                sin (toFloat tick * 0.25) * 5
                        in
                        [ drawLine cx (cy - arcRad) (cx + extraPx) (cy - arcRad - 10 + sway) 5 palette.ink
                        , drawLine cx (cy - arcRad) (cx + extraPx) (cy - arcRad - 10 + sway) 3 "#ff5656"
                        , drawRect (cx - 32) (cy - rad - 22) 64 11 palette.ink
                        , drawText "TOO LONG!" cx (cy - rad - 20) "#ff5656" 1 1
                        ]

                    ResultPerfect ->
                        [ drawSprite "sparkle" (cx - rad - 8) (cy - 10) 2 False False 2
                        , drawSprite "sparkle" (cx + rad + 8) (cy - 10) 2 False False 2
                        , drawSprite "sparkle" cx (cy - rad - 12) 2 False False 2
                        ]

                    _ ->
                        []
        in
        segs ++ gapDraws
