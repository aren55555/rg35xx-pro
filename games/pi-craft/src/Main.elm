module Main exposing (main)

{-| PI-CRAFT: What IS Pi?
Direct, hands-on retro adventure for a 7-year-old on GAYMBOIII (384x240 @ 60 FPS):
  - Chapter 1: ROLL & MEASURE (Roll Cookie, Bike Wheel & Giant Pizza -> always 3 widths + a tiny bit = 3.14!)
  - Chapter 2: CHOP THE BOX (Square = 4 widths -> chop corners 4->8->16->32 -> shrinks to 3.14!)
  - Chapter 3: RIBBON SHOP (Test 2/3/PI/4 ribbons on Cake & Pond, then cut your own 3.14 rope for Ferris Wheel!)
  - Finale: CIRCLE MASTER BADGE!
-}

import Audio
import Browser
import Browser.Events
import Draw
    exposing
        ( btnColorA
        , btnColorB
        , drawArc
        , drawBox
        , drawButtonCap
        , drawCircle
        , drawLine
        , drawPipBanner
        , drawRect
        , drawSprite
        , drawText
        , palette
        )
import Html exposing (Html)
import Json.Decode as D
import Json.Encode as E
import PieChapter
import Ports
import RibbonChapter
import RollChapter
import Sprites



-- INPUT


type alias Pad =
    { left : Bool
    , right : Bool
    , up : Bool
    , down : Bool
    , a : Bool
    , b : Bool
    , start : Bool
    , select : Bool
    , lx : Float
    , ly : Float
    }


emptyPad : Pad
emptyPad =
    { left = False
    , right = False
    , up = False
    , down = False
    , a = False
    , b = False
    , start = False
    , select = False
    , lx = 0
    , ly = 0
    }


decodeFirstPad : D.Decoder Pad
decodeFirstPad =
    let
        boolField name =
            D.oneOf [ D.field name D.bool, D.succeed False ]

        floatField name =
            D.oneOf [ D.field name D.float, D.succeed 0 ]
    in
    D.index 0
        (D.succeed Pad
            |> andMap (boolField "left")
            |> andMap (boolField "right")
            |> andMap (boolField "up")
            |> andMap (boolField "down")
            |> andMap (boolField "a")
            |> andMap (boolField "b")
            |> andMap (boolField "start")
            |> andMap (boolField "select")
            |> andMap (floatField "lx")
            |> andMap (floatField "ly")
        )


andMap : D.Decoder a -> D.Decoder (a -> b) -> D.Decoder b
andMap =
    D.map2 (|>)



-- GAME MODES & MODEL


type Mode
    = ModeTitle
    | ModeHub
    | ModeRoll
    | ModePie
    | ModeRibbon
    | ModeFinale


type alias Progress =
    { ch1Done : Bool
    , ch2Done : Bool
    , ch3Done : Bool
    , badgeEarned : Bool
    }


type alias Confetti =
    { x : Float
    , y : Float
    , vy : Float
    , col : String
    , phase : Int
    }


type alias Model =
    { mode : Mode
    , tick : Int
    , musicTrack : String
    , progress : Progress
    , hubCursor : Int -- 0 = Roll & Measure, 1 = Chop the Box, 2 = Ribbon Shop
    , hubLockWiggle : Int
    , roll : RollChapter.State
    , pie : PieChapter.State
    , ribbon : RibbonChapter.State
    , confetti : List Confetti
    , pad : Pad
    , prevPad : Pad
    }


type Msg
    = Tick Float
    | Gamepads D.Value


main : Program D.Value Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , subscriptions = subscriptions
        , view = view
        }


init : D.Value -> ( Model, Cmd Msg )
init flagsVal =
    let
        seed =
            D.decodeValue (D.field "seed" D.int) flagsVal
                |> Result.withDefault 314159

        model =
            { mode = ModeTitle
            , tick = 0
            , musicTrack = "workshop"
            , progress =
                { ch1Done = False
                , ch2Done = False
                , ch3Done = False
                , badgeEarned = False
                }
            , hubCursor = 0
            , hubLockWiggle = 0
            , roll = RollChapter.init
            , pie = PieChapter.init
            , ribbon = RibbonChapter.init
            , confetti = makeConfetti seed 36
            , pad = emptyPad
            , prevPad = emptyPad
            }
    in
    ( model
    , Cmd.batch
        [ Ports.sprites Sprites.encodeSprites
        , Ports.audio Audio.encodeAudioBank
        , Ports.music "workshop"
        , Ports.frame (encodeFrame model [])
        ]
    )


makeConfetti : Int -> Int -> List Confetti
makeConfetti seed count =
    let
        colors =
            [ palette.gold, palette.terracotta, palette.teal, palette.sage, palette.highlight, "#e08cd4" ]

        colorAt idx =
            colors
                |> List.drop (modBy (List.length colors) idx)
                |> List.head
                |> Maybe.withDefault palette.gold

        mk i =
            let
                h =
                    abs (modBy 100000 ((seed + i * 7919) * 37))
            in
            { x = 8 + toFloat (modBy 368 (h + i * 29))
            , y = toFloat (modBy 240 (h // 3 + i * 17))
            , vy = 0.7 + toFloat (modBy 10 i) * 0.11
            , col = colorAt i
            , phase = modBy 60 (i * 11)
            }
    in
    List.map mk (List.range 0 (count - 1))


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ Browser.Events.onAnimationFrameDelta Tick
        , Ports.gamepads Gamepads
        ]


view : Model -> Html Msg
view _ =
    Html.text ""



-- INPUT EDGE HELPERS


pressedA : Model -> Bool
pressedA m =
    m.pad.a && not m.prevPad.a


pressedB : Model -> Bool
pressedB m =
    m.pad.b && not m.prevPad.b


pressedStart : Model -> Bool
pressedStart m =
    m.pad.start && not m.prevPad.start


pressedSelect : Model -> Bool
pressedSelect m =
    m.pad.select && not m.prevPad.select


heldLeft : Pad -> Bool
heldLeft p =
    p.left || p.lx < -0.35


heldRight : Pad -> Bool
heldRight p =
    p.right || p.lx > 0.35


heldUp : Pad -> Bool
heldUp p =
    p.up || p.ly < -0.35


heldDown : Pad -> Bool
heldDown p =
    p.down || p.ly > 0.35


pressedLeft : Model -> Bool
pressedLeft m =
    heldLeft m.pad && not (heldLeft m.prevPad)


pressedRight : Model -> Bool
pressedRight m =
    heldRight m.pad && not (heldRight m.prevPad)


pressedUp : Model -> Bool
pressedUp m =
    heldUp m.pad && not (heldUp m.prevPad)


pressedDown : Model -> Bool
pressedDown m =
    heldDown m.pad && not (heldDown m.prevPad)



-- UPDATE


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Gamepads val ->
            let
                pad =
                    D.decodeValue decodeFirstPad val
                        |> Result.withDefault emptyPad
            in
            ( { model | pad = pad }, Cmd.none )

        Tick _ ->
            let
                prevTrack =
                    model.musicTrack

                ( nextModel, sfx ) =
                    stepGame model

                finalModel =
                    { nextModel
                        | tick = model.tick + 1
                        , prevPad = model.pad
                    }

                musicCmd =
                    if finalModel.musicTrack /= prevTrack then
                        Ports.music finalModel.musicTrack

                    else
                        Cmd.none
            in
            ( finalModel
            , Cmd.batch
                [ musicCmd
                , Ports.frame (encodeFrame finalModel sfx)
                ]
            )


stepGame : Model -> ( Model, List String )
stepGame model =
    case model.mode of
        ModeTitle ->
            if pressedA model || pressedStart model then
                ( { model | mode = ModeHub, musicTrack = "workshop" }, [ "door" ] )

            else
                ( model, [] )

        ModeHub ->
            stepHub model

        ModeRoll ->
            if pressedSelect model then
                ( { model | mode = ModeHub, musicTrack = "workshop" }, [ "door" ] )

            else
                let
                    ( nextRoll, sfx, outcome ) =
                        RollChapter.step
                            { left = heldLeft model.pad
                            , right = heldRight model.pad
                            , aHeld = model.pad.a
                            , aPressed = pressedA model
                            , bPressed = pressedB model
                            , startPressed = pressedStart model
                            }
                            model.roll
                in
                case outcome of
                    RollChapter.Ongoing ->
                        ( { model | roll = nextRoll }, sfx )

                    RollChapter.Completed ->
                        let
                            p =
                                model.progress
                        in
                        ( { model
                            | mode = ModeHub
                            , musicTrack = "workshop"
                            , progress = { p | ch1Done = True }
                            , hubCursor = 1
                            , roll = nextRoll
                          }
                        , sfx
                        )

        ModePie ->
            if pressedSelect model then
                ( { model | mode = ModeHub, musicTrack = "workshop" }, [ "door" ] )

            else
                let
                    ( nextPie, sfx, outcome ) =
                        PieChapter.step
                            { left = heldLeft model.pad
                            , right = heldRight model.pad
                            , aPressed = pressedA model
                            , bPressed = pressedB model
                            , startPressed = pressedStart model
                            }
                            model.pie
                in
                case outcome of
                    PieChapter.Ongoing ->
                        ( { model | pie = nextPie }, sfx )

                    PieChapter.Completed ->
                        let
                            p =
                                model.progress
                        in
                        ( { model
                            | mode = ModeHub
                            , musicTrack = "workshop"
                            , progress = { p | ch2Done = True }
                            , hubCursor = 2
                            , pie = nextPie
                          }
                        , sfx
                        )

        ModeRibbon ->
            if pressedSelect model then
                ( { model | mode = ModeHub, musicTrack = "workshop" }, [ "door" ] )

            else
                let
                    ( nextRib, sfx, outcome ) =
                        RibbonChapter.step
                            { left = heldLeft model.pad
                            , right = heldRight model.pad
                            , upPressed = pressedUp model
                            , downPressed = pressedDown model
                            , aPressed = pressedA model
                            , startPressed = pressedStart model
                            }
                            model.ribbon
                in
                case outcome of
                    RibbonChapter.Ongoing ->
                        ( { model | ribbon = nextRib }, sfx )

                    RibbonChapter.Completed ->
                        let
                            p =
                                model.progress
                        in
                        ( { model
                            | mode = ModeFinale
                            , musicTrack = "finale"
                            , progress = { p | ch3Done = True, badgeEarned = True }
                            , ribbon = nextRib
                          }
                        , sfx
                        )

        ModeFinale ->
            let
                nextConfetti =
                    List.map
                        (\c ->
                            let
                                ny =
                                    c.y + c.vy
                            in
                            { c
                                | y =
                                    if ny > 244 then
                                        -4

                                    else
                                        ny
                            }
                        )
                        model.confetti
            in
            if pressedA model || pressedStart model then
                -- Play again: fresh quest!
                ( { model
                    | mode = ModeHub
                    , musicTrack = "workshop"
                    , progress =
                        { ch1Done = False
                        , ch2Done = False
                        , ch3Done = False
                        , badgeEarned = True
                        }
                    , hubCursor = 0
                    , roll = RollChapter.init
                    , pie = PieChapter.init
                    , ribbon = RibbonChapter.init
                    , confetti = nextConfetti
                  }
                , [ "door" ]
                )

            else if pressedB model then
                ( { model | mode = ModeHub, musicTrack = "workshop", confetti = nextConfetti }, [ "door" ] )

            else
                ( { model | confetti = nextConfetti }, [] )


stepHub : Model -> ( Model, List String )
stepHub model =
    let
        nextCursor =
            if pressedLeft model then
                modBy 3 (model.hubCursor + 2)

            else if pressedRight model then
                modBy 3 (model.hubCursor + 1)

            else
                model.hubCursor

        moved =
            nextCursor /= model.hubCursor

        base =
            { model
                | hubCursor = nextCursor
                , hubLockWiggle = max 0 (model.hubLockWiggle - 1)
            }

        prog =
            model.progress
    in
    if pressedA model || pressedStart model then
        case nextCursor of
            0 ->
                ( { base | mode = ModeRoll, musicTrack = "wheel", roll = RollChapter.init }, [ "door" ] )

            1 ->
                if prog.ch1Done then
                    ( { base | mode = ModePie, musicTrack = "pie", pie = PieChapter.init }, [ "door" ] )

                else
                    ( { base | hubLockWiggle = 24 }, [ "boing" ] )

            _ ->
                if prog.ch2Done then
                    ( { base | mode = ModeRibbon, musicTrack = "parlor", ribbon = RibbonChapter.init }, [ "door" ] )

                else
                    ( { base | hubLockWiggle = 24 }, [ "boing" ] )

    else
        ( base
        , if moved then
            [ "tick" ]

          else
            []
        )



-- RENDERING


encodeFrame : Model -> List String -> E.Value
encodeFrame model sfx =
    let
        draws =
            case model.mode of
                ModeTitle ->
                    renderTitle model

                ModeHub ->
                    renderHub model

                ModeRoll ->
                    RollChapter.render model.tick model.roll

                ModePie ->
                    PieChapter.render model.tick model.pie

                ModeRibbon ->
                    RibbonChapter.render model.tick model.ribbon

                ModeFinale ->
                    renderFinale model
    in
    E.object
        [ ( "draws", E.list identity draws )
        , ( "sfx", E.list E.string sfx )
        , ( "muted", E.bool False )
        ]


renderTitle : Model -> List E.Value
renderTitle model =
    let
        -- Live animated mini rolling-circle demo right on the Title Screen!
        cycle =
            modBy 180 model.tick

        demoRoll =
            if cycle < 110 then
                toFloat cycle / 110.0

            else
                1.0

        demoR =
            16

        demoD =
            demoR * 2

        demoX0 =
            136

        demoY =
            142

        demoCx =
            demoX0 + demoRoll * demoD * pi

        demoRot =
            demoRoll * 2 * pi

        pulseCol =
            if modBy 36 model.tick < 18 then
                palette.goldBright

            else
                palette.gold

        pipSpr =
            if modBy 50 model.tick < 25 then
                "pip_idle"

            else
                "pip_happy"
    in
    [ drawRect 0 0 384 240 palette.darkOlive
    , drawRect 6 6 372 228 palette.ink
    , drawRect 8 8 368 224 palette.cream
    , drawRect 12 12 360 216 palette.creamDark
    , drawRect 14 14 356 212 palette.cream

    -- Title + Golden Pi emblem
    , drawSprite "pi_symbol" 64 42 2 False False 2
    , drawSprite "pi_symbol" 320 42 2 False False 2
    , drawText "PI-CRAFT" 194 26 palette.amber 1 4
    , drawText "PI-CRAFT" 192 24 palette.ink 1 4
    , drawRect 46 58 292 15 palette.darkOlive
    , drawText "PI = 3 WIDTHS + A TINY BIT (3.14!)" 192 62 palette.goldBright 1 1

    -- Center live rolling-circle stage!
    , drawRect 32 82 320 90 palette.darkOlive
    , drawRect 34 84 316 86 "#2b4234"
    , drawSprite pipSpr 78 (134 + sin (toFloat model.tick * 0.1) * 2) 2 False False 3
    , drawText "PIP" 78 158 palette.cream 1 1

    -- Mini floor width track (1, 2, 3, + tiny bit!)
    , drawRect demoX0 demoY demoD 12 palette.teal
    , drawRect (demoX0 + demoD) demoY demoD 12 palette.amber
    , drawRect (demoX0 + demoD * 2) demoY demoD 12 palette.terracotta
    , drawRect (demoX0 + demoD * 3) demoY (demoD * 0.14159) 12 palette.goldBright
    , drawRect (demoX0 + demoD * 3 + demoD * 0.14159) demoY (demoD * 0.86) 12 "#1f3026"
    , drawText "1" (demoX0 + demoD * 0.5) (demoY + 3) palette.ink 1 1
    , drawText "2" (demoX0 + demoD * 1.5) (demoY + 3) palette.ink 1 1
    , drawText "3" (demoX0 + demoD * 2.5) (demoY + 3) palette.ink 1 1
    , drawText "3.14!" (demoX0 + demoD * pi) (demoY + 15) palette.goldBright 1 1

    -- Golden unrolled trail & rolling wheel
    , drawRect demoX0 (demoY - 3) (demoCx - demoX0) 3 palette.goldBright
    , drawCircle demoCx (demoY - demoR) (demoR + 1) palette.ink True
    , drawCircle demoCx (demoY - demoR) demoR palette.woodLight True
    , drawCircle demoCx (demoY - demoR) (demoR - 4) "#2b4234" True
    , drawLine demoCx (demoY - demoR) (demoCx + (demoR - 2) * cos (pi / 2 + demoRot)) (demoY - demoR + (demoR - 2) * sin (pi / 2 + demoRot)) 2 palette.goldBright
    , drawCircle (demoCx + demoR * cos (pi / 2 + demoRot)) (demoY - demoR + demoR * sin (pi / 2 + demoRot)) 3 palette.goldBright True
    ]
        ++ drawBox 96 182 192 32 palette.darkOlive palette.ink palette.gold
        ++ drawButtonCap 128 193 "A" btnColorA
        ++ [ drawText "START QUEST!" 146 194 pulseCol 0 1 ]
        ++ (if model.progress.badgeEarned then
                [ drawSprite "badge" 58 198 2 False False 2
                , drawSprite "badge" 326 198 2 False False 2
                ]

            else
                []
           )


renderHub : Model -> List E.Value
renderHub model =
    let
        prog =
            model.progress

        stars =
            (if prog.ch1Done then
                1

             else
                0
            )
                + (if prog.ch2Done then
                    1

                   else
                    0
                  )
                + (if prog.ch3Done then
                    1

                   else
                    0
                  )

        cardX idx =
            case idx of
                0 ->
                    68

                1 ->
                    192

                _ ->
                    316

        drawDoorCard idx title sub unlocked done accent =
            let
                cx =
                    cardX idx

                selected =
                    model.hubCursor == idx

                wiggle =
                    if selected && model.hubLockWiggle > 0 then
                        sin (toFloat model.hubLockWiggle * 1.4) * 3

                    else
                        0

                x =
                    cx - 52 + wiggle

                border =
                    if selected then
                        palette.goldBright

                    else if unlocked then
                        palette.sage

                    else
                        "#4a5850"

                fill =
                    if unlocked then
                        accent

                    else
                        "#27362d"

                iconDraws =
                    if not unlocked then
                        [ drawSprite "padlock" (cx + wiggle) 76 2 False False 3 ]

                    else
                        case idx of
                            0 ->
                                -- Roll & Measure icon
                                [ drawCircle (cx + wiggle - 10) 72 14 palette.ink True
                                , drawCircle (cx + wiggle - 10) 72 12 palette.woodLight True
                                , drawLine (cx + wiggle - 22) 72 (cx + wiggle + 2) 72 2 palette.tealBright
                                , drawRect (cx + wiggle - 24) 86 52 5 palette.goldBright
                                ]

                            1 ->
                                -- Chop the Box icon
                                [ drawRect (cx + wiggle - 15) 60 30 30 palette.ink
                                , drawRect (cx + wiggle - 13) 62 26 26 palette.terracotta
                                , drawCircle (cx + wiggle) 75 12 "#e5a657" True
                                , drawCircle (cx + wiggle) 75 9 palette.berry True
                                ]

                            _ ->
                                -- Ribbon Shop icon
                                [ drawCircle (cx + wiggle) 74 15 palette.ink True
                                , drawCircle (cx + wiggle) 74 13 "#f29ab0" True
                                ]
                                    ++ drawArc (cx + wiggle) 74 15 (-pi / 2) (-pi / 2 + 6.0) 14 3 palette.tealBright
                                    ++ drawArc (cx + wiggle) 74 15 (-pi / 2 + 6.0) (-pi / 2 + 2 * pi) 6 4 palette.goldBright
            in
            drawBox x 34 104 94 palette.darkOlive palette.ink border
                ++ [ drawRect (x + 6) 40 92 60 fill
                   , drawText title (cx + wiggle) 105 (if selected then palette.goldBright else palette.cream) 1 1
                   , drawText sub (cx + wiggle) 116 palette.sage 1 1
                   ]
                ++ iconDraws
                ++ (if done then
                        [ drawSprite "star_done" (x + 92) 44 2 False False 2 ]

                    else
                        []
                   )

        heroX =
            cardX model.hubCursor

        bob =
            sin (toFloat model.tick * 0.12) * 2

        ( tip1, tip2 ) =
            if model.hubLockWiggle > 0 then
                ( "THAT DOOR IS LOCKED! FINISH THE GLOWING DOOR FIRST!"
                , "USE [<] [>] TO PICK AN OPEN CHAPTER!"
                )

            else
                case model.hubCursor of
                    0 ->
                        ( "CH 1: ROLL CIRCLES TO SEE WHY PI = 3 WIDTHS + A BIT!"
                        , "TINY COOKIE, BIKE WHEEL, AND GIANT PIZZA!"
                        )

                    1 ->
                        ( "CH 2: START WITH A 4-WIDTH SQUARE & CHOP CORNERS!"
                        , "WATCH 4 WIDTHS SHRINK DOWN TO PI (3.14)!"
                        )

                    _ ->
                        ( "CH 3: USE PI IN THE RIBBON SHOP!"
                        , "WRAP A CAKE, A KOI POND, AND A FERRIS WHEEL!"
                        )
    in
    [ drawRect 0 0 384 22 palette.ink
    , drawRect 0 21 384 1 palette.sage
    , drawText "PI-CRAFT WORKSHOP" 10 7 palette.gold 0 1
    , drawText ("STARS: " ++ String.fromInt stars ++ "/3") 374 7 palette.cream 2 1
    , drawRect 0 22 384 158 "#d8cda8"
    , drawRect 0 132 384 48 "#c4b68b"
    ]
        ++ drawDoorCard 0 "1:ROLL & MEASURE" "SEE PI LIVE" True prog.ch1Done "#4f6f52"
        ++ drawDoorCard 1 "2:CHOP THE BOX" "4 -> 3.14!" prog.ch1Done prog.ch2Done "#5e6a4b"
        ++ drawDoorCard 2 "3:RIBBON SHOP" "USE YOUR PI!" prog.ch2Done prog.ch3Done "#49696b"
        ++ [ -- Explorer Kid + PIP standing right in front of the selected door!
             drawCircle (heroX - 10) 168 8 "#a8986d" True
           , drawSprite "hero_idle" (heroX - 10) (156 + bob) 2 False False 2
           , drawCircle (heroX + 14) 168 8 "#a8986d" True
           , drawSprite "pip_happy" (heroX + 14) (156 - bob) 2 False False 2
           ]
        ++ drawPipBanner
            tip1
            tip2
            True
            model.tick
            (drawButtonCap 59 218 "A" btnColorA
                ++ [ drawText "ENTER CHAPTER!" 73 219 palette.goldBright 0 1
                   , drawText "[<] [>] SWITCH DOOR" 214 219 palette.cream 0 1
                   ]
            )


renderFinale : Model -> List E.Value
renderFinale model =
    let
        t =
            toFloat model.tick

        rot =
            t * 0.02

        bob =
            sin (t * 0.12) * 3

        confettiDraws =
            List.map
                (\c -> drawRect (c.x + sin (t * 0.08 + toFloat c.phase) * 4) c.y 4 4 c.col)
                model.confetti
    in
    [ drawRect 0 0 384 240 palette.darkOlive
    , drawRect 6 6 372 228 palette.ink
    , drawRect 8 8 368 224 "#243b2c"
    ]
        ++ confettiDraws
        ++ drawBox 22 14 340 212 palette.cream palette.ink palette.gold
        ++ [ drawRect 30 22 324 24 palette.darkOlive
           , drawText "BADGE UNLOCKED: CIRCLE MASTER!" 192 30 palette.goldBright 1 1

           -- Golden Pi Circle Badge
           , drawCircle 192 94 40 palette.ink True
           , drawCircle 192 94 36 palette.darkOlive True
           ]
        ++ drawArc 192 94 36 rot (rot + 2.0) 14 5 palette.teal
        ++ drawArc 192 94 36 (rot + 2.0) (rot + 4.0) 14 5 palette.amber
        ++ drawArc 192 94 36 (rot + 4.0) (rot + 6.0) 14 5 palette.terracotta
        ++ drawArc 192 94 36 (rot + 6.0) (rot + 2 * pi) 6 6 palette.goldBright
        ++ [ drawSprite "pi_symbol" 192 94 2 False False 3
           , drawSprite "pip_happy" 84 (98 + bob) 2 False False 3
           , drawSprite "hero_idle" 300 (98 - bob) 2 True False 3
           , drawSprite "sparkle" 142 60 2 False False 2
           , drawSprite "sparkle" 242 60 2 False False 2

           -- Crystal-clear takeaway banner!
           , drawRect 34 142 316 38 palette.darkOlive
           , drawText "PI = 3 WIDTHS + A TINY BIT (ABOUT 3.14!)" 192 149 palette.goldBright 1 1
           , drawText "TINY COOKIE OR GIANT PLANET - SAME PI!" 192 164 palette.cream 1 1
           ]
        ++ drawBox 44 188 136 28 palette.darkOlive palette.ink palette.gold
        ++ drawButtonCap 58 197 "A" btnColorA
        ++ [ drawText "PLAY AGAIN" 74 198 palette.goldBright 0 1 ]
        ++ drawBox 204 188 136 28 palette.darkOlive palette.ink palette.sage
        ++ drawButtonCap 218 197 "B" btnColorB
        ++ [ drawText "WORKSHOP" 234 198 palette.cream 0 1 ]
