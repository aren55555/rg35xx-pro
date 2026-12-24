module Main exposing (main)

{-| PI-CRAFT: The 3-and-a-Bit Quest
Cozy retro Game Boy-inspired adventure & mini-game collection for GAYMBOIII (384x240 @ 60 FPS)
teaching pi (3 and a tiny bit) across Ancient Wheels, Archimedes' Pie, and Buffon's Parlor.
-}

import Audio
import Browser
import Browser.Events
import Dialog exposing (DialogAction(..), DialogState)
import Draw
    exposing
        ( btnColorA
        , btnColorB
        , drawAlpha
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
        , palette
        )
import Html exposing (Html)
import Json.Decode as D
import Json.Encode as E
import Ports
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



-- GAME MODES & STATE


type Mode
    = ModeTitle
    | ModeHub
    | ModeWheel
    | ModePie
    | ModeParlor
    | ModeFinale


type alias Progress =
    { ch1Done : Bool
    , ch2Done : Bool
    , ch3Done : Bool
    , badgeEarned : Bool
    , seenHubIntro : Bool
    }


type alias HubState =
    { px : Float
    , py : Float
    , facingLeft : Bool
    , moving : Bool
    , lockedWiggleDoor : Int
    , lockedWiggleTimer : Int
    , hintTimer : Int
    }


type HeldItem
    = HoldingNothing
    | HoldingStick
    | HoldingSmudge


type alias WheelState =
    { round : Int -- 0 = Chariot Wheel, 1 = Giant Wagon Wheel, 2 = Tiny Cookie
    , px : Float
    , py : Float
    , facingLeft : Bool
    , moving : Bool
    , held : HeldItem
    , placedSticks : Int -- 0..3
    , smudgeReady : Bool
    , smudgePlaced : Bool
    , wrapAnim : Int -- 0..18 countdown when wrapping a stick
    , measureFlash : Int -- visual across-stick diameter flash at round start
    , wheelSpin : Float
    , celebrateTimer : Int
    , wiggleTimer : Int
    , popMsg : String
    , popTimer : Int
    , hintTimer : Int
    }


type alias Crumb =
    { x : Float
    , y : Float
    , vx : Float
    , vy : Float
    , life : Int
    , col : String
    }


type alias PieState =
    { stage : Int -- 0 = 4 sides, 1 = 8, 2 = 16, 3 = 32
    , rot : Float
    , sliceAnim : Int -- 0..20 countdown for ruler sweep
    , wobbleLevel : Float -- smoothly animated 1.0 -> 0.0
    , crumbs : List Crumb
    , celebrateTimer : Int
    , finishedTriggered : Bool
    , hintTimer : Int
    }


type alias TossedStick =
    { x : Float
    , y : Float
    , angle : Float
    , col : String
    , crosses : Bool
    , dropAnim : Int -- 10 -> 0 airborne tumble
    , flashTimer : Int -- 24 -> 0 golden flash on crack hit
    }


type alias ParlorState =
    { cursorX : Float
    , cursorY : Float
    , sticks : List TossedStick
    , hits : Int
    , displayGuess : Float
    , targetGuess : Float
    , tossCooldown : Int
    , finishedTriggered : Bool
    , celebrateTimer : Int
    , hintTimer : Int
    }


type alias Confetti =
    { x : Float
    , y : Float
    , vy : Float
    , col : String
    , phase : Int
    }


type alias FinaleState =
    { piRevealed : Bool
    , showTrophy : Bool
    , revealAnim : Int
    , confetti : List Confetti
    }


type alias Model =
    { mode : Mode
    , tick : Int
    , rng : Int
    , musicTrack : String
    , progress : Progress
    , dialog : Maybe DialogState
    , hub : HubState
    , wheel : WheelState
    , pie : PieState
    , parlor : ParlorState
    , finale : FinaleState
    , pad : Pad
    , prevPad : Pad
    }


type Msg
    = Tick Float
    | Gamepads D.Value



-- MAIN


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
                |> (\s ->
                        if s <= 0 then
                            314159

                        else
                            s
                   )

        model =
            { mode = ModeTitle
            , tick = 0
            , rng = seed
            , musicTrack = "workshop"
            , progress =
                { ch1Done = False
                , ch2Done = False
                , ch3Done = False
                , badgeEarned = False
                , seenHubIntro = False
                }
            , dialog = Nothing
            , hub = initHub
            , wheel = initWheel 0
            , pie = initPie
            , parlor = initParlor
            , finale = initFinale seed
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


initHub : HubState
initHub =
    { px = 192
    , py = 152
    , facingLeft = False
    , moving = False
    , lockedWiggleDoor = 0
    , lockedWiggleTimer = 0
    , hintTimer = 0
    }


initWheel : Int -> WheelState
initWheel roundIdx =
    { round = roundIdx
    , px = 112
    , py = 148
    , facingLeft = False
    , moving = False
    , held = HoldingNothing
    , placedSticks = 0
    , smudgeReady = False
    , smudgePlaced = False
    , wrapAnim = 0
    , measureFlash = 90
    , wheelSpin = 0
    , celebrateTimer = 0
    , wiggleTimer = 0
    , popMsg = ""
    , popTimer = 0
    , hintTimer = 0
    }


initPie : PieState
initPie =
    { stage = 0
    , rot = pi / 4
    , sliceAnim = 0
    , wobbleLevel = 1.0
    , crumbs = []
    , celebrateTimer = 0
    , finishedTriggered = False
    , hintTimer = 0
    }


initParlor : ParlorState
initParlor =
    { cursorX = 140
    , cursorY = 100
    , sticks = []
    , hits = 0
    , displayGuess = 3.0
    , targetGuess = 3.0
    , tossCooldown = 0
    , finishedTriggered = False
    , celebrateTimer = 0
    , hintTimer = 0
    }


initFinale : Int -> FinaleState
initFinale seed =
    { piRevealed = False
    , showTrophy = False
    , revealAnim = 0
    , confetti = makeConfetti seed 36
    }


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

        step i ( r, acc ) =
            let
                ( r1, fx ) =
                    nextRandFloat r

                ( r2, fy ) =
                    nextRandFloat r1

                ( r3, fv ) =
                    nextRandFloat r2

                item =
                    { x = 8 + fx * 368
                    , y = fy * 240
                    , vy = 0.7 + fv * 1.1
                    , col = colorAt i
                    , phase = modBy 60 (i * 11)
                    }
            in
            ( r3, item :: acc )
    in
    List.foldl step ( seed, [] ) (List.range 0 (count - 1))
        |> Tuple.second


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ Browser.Events.onAnimationFrameDelta Tick
        , Ports.gamepads Gamepads
        ]


view : Model -> Html Msg
view _ =
    Html.text ""



-- DETERMINISTIC RNG


nextRand : Int -> ( Int, Int )
nextRand s =
    let
        n =
            modBy 2147483647 (s * 48271 + 12345)
                |> (\v ->
                        if v <= 0 then
                            v + 2147483646

                        else
                            v
                   )
    in
    ( n, n )


nextRandFloat : Int -> ( Int, Float )
nextRandFloat s =
    let
        ( n, v ) =
            nextRand s
    in
    ( n, toFloat (modBy 100000 v) / 100000.0 )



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


justPressedA : Model -> Bool
justPressedA m =
    m.pad.a && not m.prevPad.a


justPressedB : Model -> Bool
justPressedB m =
    m.pad.b && not m.prevPad.b


justPressedStart : Model -> Bool
justPressedStart m =
    m.pad.start && not m.prevPad.start


justPressedSelect : Model -> Bool
justPressedSelect m =
    m.pad.select && not m.prevPad.select


moveAxes : Pad -> ( Float, Float )
moveAxes pad =
    let
        ax =
            if pad.left then
                -1

            else if pad.right then
                1

            else if abs pad.lx > 0.25 then
                pad.lx

            else
                0

        ay =
            if pad.up then
                -1

            else if pad.down then
                1

            else if abs pad.ly > 0.25 then
                pad.ly

            else
                0
    in
    ( ax, ay )


stepGame : Model -> ( Model, List String )
stepGame model =
    -- Always keep ambient animations running softly behind dialogue!
    let
        mAnim =
            tickAmbientAnimations model
    in
    case mAnim.dialog of
        Just dlg ->
            stepDialogue mAnim dlg

        Nothing ->
            case mAnim.mode of
                ModeTitle ->
                    stepTitle mAnim

                ModeHub ->
                    stepHub mAnim

                ModeWheel ->
                    stepWheel mAnim

                ModePie ->
                    stepPie mAnim

                ModeParlor ->
                    stepParlor mAnim

                ModeFinale ->
                    stepFinale mAnim


tickAmbientAnimations : Model -> Model
tickAmbientAnimations model =
    case model.mode of
        ModeFinale ->
            let
                fin =
                    model.finale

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
                        fin.confetti
            in
            { model
                | finale =
                    { fin
                        | confetti = nextConfetti
                        , revealAnim =
                            if fin.piRevealed && fin.revealAnim < 30 then
                                fin.revealAnim + 1

                            else
                                fin.revealAnim
                    }
            }

        ModeWheel ->
            let
                w =
                    model.wheel
            in
            { model
                | wheel =
                    { w
                        | wheelSpin =
                            if w.smudgePlaced then
                                w.wheelSpin + 0.045

                            else
                                w.wheelSpin
                        , wrapAnim = max 0 (w.wrapAnim - 1)
                        , measureFlash = max 0 (w.measureFlash - 1)
                    }
            }

        ModePie ->
            let
                p =
                    model.pie

                targetWobble =
                    pieTargetWobble p.stage
            in
            { model
                | pie =
                    { p
                        | wobbleLevel = p.wobbleLevel + (targetWobble - p.wobbleLevel) * 0.14
                        , sliceAnim = max 0 (p.sliceAnim - 1)
                        , crumbs = tickCrumbs p.crumbs
                    }
            }

        ModeParlor ->
            let
                pr =
                    model.parlor
            in
            { model
                | parlor =
                    { pr
                        | displayGuess = pr.displayGuess + (pr.targetGuess - pr.displayGuess) * 0.16
                        , sticks =
                            List.map
                                (\s ->
                                    { s
                                        | dropAnim = max 0 (s.dropAnim - 1)
                                        , flashTimer = max 0 (s.flashTimer - 1)
                                    }
                                )
                                pr.sticks
                    }
            }

        _ ->
            model


stepDialogue : Model -> DialogState -> ( Model, List String )
stepDialogue model dlg =
    if justPressedA model || justPressedStart model then
        let
            ( nextDlg, action ) =
                Dialog.advance dlg

            ( mAfter, actionSfx ) =
                applyDialogAction action { model | dialog = nextDlg }
        in
        ( mAfter, "blip" :: actionSfx )

    else
        let
            ( tickedDlg, blip ) =
                Dialog.tick model.tick dlg
        in
        ( { model | dialog = Just tickedDlg }
        , if blip then
            [ "blip" ]

          else
            []
        )


applyDialogAction : DialogAction -> Model -> ( Model, List String )
applyDialogAction action model =
    case action of
        ActionNone ->
            ( model, [] )

        ActionStartWheelRound r ->
            ( { model | wheel = initWheel r }, [ "door" ] )

        ActionWheelSpawnSmudge ->
            let
                w =
                    model.wheel
            in
            ( { model | wheel = { w | smudgeReady = True } }, [ "sparkle" ] )

        ActionCompleteChapter1 ->
            let
                prog =
                    model.progress

                nextProg =
                    { prog | ch1Done = True }
            in
            enterHubWithProgress nextProg model [ "fanfare" ]

        ActionCompleteChapter2 ->
            let
                prog =
                    model.progress

                nextProg =
                    { prog | ch2Done = True }
            in
            enterHubWithProgress nextProg model [ "fanfare" ]

        ActionCompleteChapter3 ->
            let
                prog =
                    model.progress

                nextProg =
                    { prog | ch3Done = True }
            in
            if not prog.badgeEarned then
                startFinale { model | progress = nextProg }

            else
                enterHubWithProgress nextProg model [ "fanfare" ]

        ActionStartFinaleCeremony ->
            startFinale model

        ActionRevealPiSymbol ->
            let
                fin =
                    model.finale
            in
            ( { model | finale = { fin | piRevealed = True, revealAnim = 1 } }, [ "smudge" ] )

        ActionShowFinaleTrophy ->
            let
                fin =
                    model.finale

                prog =
                    model.progress
            in
            ( { model
                | finale = { fin | piRevealed = True, showTrophy = True }
                , progress = { prog | badgeEarned = True }
              }
            , [ "fanfare" ]
            )


enterHubWithProgress : Progress -> Model -> List String -> ( Model, List String )
enterHubWithProgress prog model extraSfx =
    ( { model
        | mode = ModeHub
        , musicTrack = "workshop"
        , progress = prog
        , hub = initHub
        , dialog = Nothing
      }
    , extraSfx
    )


startFinale : Model -> ( Model, List String )
startFinale model =
    ( { model
        | mode = ModeFinale
        , musicTrack = "finale"
        , finale = initFinale (model.rng + model.tick)
        , dialog = Just (Dialog.start Dialog.finaleScript ActionShowFinaleTrophy)
      }
    , [ "fanfare" ]
    )



-- TITLE SCREEN


stepTitle : Model -> ( Model, List String )
stepTitle model =
    if justPressedA model || justPressedStart model then
        let
            prog =
                model.progress

            introDlg =
                if not prog.seenHubIntro then
                    Just (Dialog.start Dialog.hubIntro ActionNone)

                else
                    Nothing
        in
        ( { model
            | mode = ModeHub
            , musicTrack = "workshop"
            , progress = { prog | seenHubIntro = True }
            , hub = initHub
            , dialog = introDlg
          }
        , [ "door" ]
        )

    else
        ( model, [] )



-- HUB: TIME-TRAVEL WORKSHOP


door1X : Float
door1X =
    76


door2X : Float
door2X =
    192


door3X : Float
door3X =
    308


pipHubX : Float
pipHubX =
    192


pipHubY : Float
pipHubY =
    114


stepHub : Model -> ( Model, List String )
stepHub model =
    let
        h =
            model.hub

        ( ax, ay ) =
            moveAxes model.pad

        speed =
            2.2

        moving =
            abs ax > 0.05 || abs ay > 0.05

        nx =
            clamp 30 354 (h.px + ax * speed)

        ny =
            clamp 66 164 (h.py + ay * speed)

        facingLeft =
            if ax < -0.1 then
                True

            else if ax > 0.1 then
                False

            else
                h.facingLeft

        -- Gentle separation from PIP
        dxPip =
            nx - pipHubX

        dyPip =
            ny - pipHubY

        distPip =
            sqrt (dxPip * dxPip + dyPip * dyPip)

        ( fx, fy ) =
            if distPip < 18 && distPip > 0.1 then
                ( pipHubX + (dxPip / distPip) * 18
                , pipHubY + (dyPip / distPip) * 18
                )

            else
                ( nx, ny )

        nextHub =
            { h
                | px = clamp 30 354 fx
                , py = clamp 66 164 fy
                , facingLeft = facingLeft
                , moving = moving
                , lockedWiggleTimer = max 0 (h.lockedWiggleTimer - 1)
                , hintTimer = max 0 (h.hintTimer - 1)
            }

        nearDoor =
            if fy <= 82 then
                if abs (fx - door1X) < 30 then
                    1

                else if abs (fx - door2X) < 30 then
                    2

                else if abs (fx - door3X) < 30 then
                    3

                else
                    0

            else
                0

        walkIntoDoor =
            fy <= 69 && ay < -0.2 && nearDoor > 0

        aPressed =
            justPressedA model

        bPressed =
            justPressedB model
    in
    if bPressed then
        ( { model | hub = { nextHub | hintTimer = 110 } }, [ "sparkle" ] )

    else if nearDoor > 0 && (aPressed || walkIntoDoor) then
        tryEnterDoor nearDoor { model | hub = nextHub }

    else if aPressed && distPip < 36 then
        let
            prog =
                model.progress
        in
        ( { model
            | hub = nextHub
            , dialog = Just (Dialog.start (Dialog.hubPipTip prog.ch1Done prog.ch2Done prog.ch3Done) ActionNone)
          }
        , [ "blip" ]
        )

    else
        ( { model | hub = nextHub }, [] )


tryEnterDoor : Int -> Model -> ( Model, List String )
tryEnterDoor doorNum model =
    let
        prog =
            model.progress

        h =
            model.hub
    in
    case doorNum of
        1 ->
            ( { model
                | mode = ModeWheel
                , musicTrack = "wheel"
                , wheel = initWheel 0
                , dialog = Just (Dialog.start Dialog.chapter1Intro ActionNone)
              }
            , [ "door" ]
            )

        2 ->
            if prog.ch1Done then
                ( { model
                    | mode = ModePie
                    , musicTrack = "pie"
                    , pie = initPie
                    , dialog = Just (Dialog.start Dialog.chapter2Intro ActionNone)
                  }
                , [ "door" ]
                )

            else
                ( { model
                    | hub = { h | py = 80, lockedWiggleDoor = 2, lockedWiggleTimer = 24 }
                    , dialog = Just (Dialog.start (Dialog.hubLockedDoor 2) ActionNone)
                  }
                , [ "boing" ]
                )

        3 ->
            if prog.ch2Done then
                ( { model
                    | mode = ModeParlor
                    , musicTrack = "parlor"
                    , parlor = initParlor
                    , dialog = Just (Dialog.start Dialog.chapter3Intro ActionNone)
                  }
                , [ "door" ]
                )

            else
                ( { model
                    | hub = { h | py = 80, lockedWiggleDoor = 3, lockedWiggleTimer = 24 }
                    , dialog = Just (Dialog.start (Dialog.hubLockedDoor 3) ActionNone)
                  }
                , [ "boing" ]
                )

        _ ->
            ( model, [] )



-- CHAPTER 1: THE WHEEL MAKER (BABYLON & EGYPT)


wheelCenterX : Float
wheelCenterX =
    208


wheelCenterY : Float
wheelCenterY =
    102


rackX : Float
rackX =
    56


rackY : Float
rackY =
    104


wheelRadius : Int -> Float
wheelRadius roundIdx =
    case roundIdx of
        0 ->
            38

        1 ->
            50

        _ ->
            24


wheelTitle : Int -> String
wheelTitle roundIdx =
    case roundIdx of
        0 ->
            "CHARIOT WHEEL"

        1 ->
            "GIANT WAGON WHEEL"

        _ ->
            "TINY COOKIE"


stepWheel : Model -> ( Model, List String )
stepWheel model =
    let
        w =
            model.wheel
    in
    if justPressedSelect model then
        enterHubWithProgress model.progress model [ "door" ]

    else if w.celebrateTimer > 0 then
        let
            nextTimer =
                w.celebrateTimer - 1

            updatedW =
                { w | celebrateTimer = nextTimer }
        in
        if nextTimer == 0 then
            if w.round == 0 then
                ( { model
                    | wheel = updatedW
                    , dialog = Just (Dialog.start Dialog.chapter1AfterSmudge (ActionStartWheelRound 1))
                  }
                , []
                )

            else if w.round == 1 then
                ( { model
                    | wheel = updatedW
                    , dialog = Just (Dialog.start Dialog.chapter1AfterWagon (ActionStartWheelRound 2))
                  }
                , []
                )

            else
                ( { model
                    | wheel = updatedW
                    , dialog = Just (Dialog.start Dialog.chapter1AfterCookie ActionCompleteChapter1)
                  }
                , []
                )

        else
            ( { model | wheel = updatedW }, [] )

    else
        let
            ( ax, ay ) =
                moveAxes model.pad

            speed =
                2.3

            moving =
                abs ax > 0.05 || abs ay > 0.05

            rad =
                wheelRadius w.round

            rawX =
                clamp 24 344 (w.px + ax * speed)

            rawY =
                clamp 36 164 (w.py + ay * speed)

            -- Keep player walking cleanly around the outside of the workbench circle
            dx =
                rawX - wheelCenterX

            dy =
                rawY - wheelCenterY

            dist =
                sqrt (dx * dx + dy * dy)

            minDist =
                rad + 14

            ( fx, fy ) =
                if dist < minDist && dist > 0.1 then
                    ( wheelCenterX + (dx / dist) * minDist
                    , wheelCenterY + (dy / dist) * minDist
                    )

                else
                    ( rawX, rawY )

            facingLeft =
                if ax < -0.1 then
                    True

                else if ax > 0.1 then
                    False

                else
                    w.facingLeft

            nextW =
                { w
                    | px = clamp 24 344 fx
                    , py = clamp 36 164 fy
                    , facingLeft = facingLeft
                    , moving = moving
                    , wiggleTimer = max 0 (w.wiggleTimer - 1)
                    , popTimer = max 0 (w.popTimer - 1)
                    , hintTimer = max 0 (w.hintTimer - 1)
                }

            distRack =
                sqrt ((nextW.px - rackX) ^ 2 + (nextW.py - rackY) ^ 2)

            distWheel =
                sqrt ((nextW.px - wheelCenterX) ^ 2 + (nextW.py - wheelCenterY) ^ 2)

            nearRack =
                distRack <= 56 || nextW.px <= 96

            nearWheel =
                distWheel <= rad + 42

            aPressed =
                justPressedA model

            bPressed =
                justPressedB model
        in
        if bPressed then
            if nextW.held /= HoldingNothing then
                ( { model
                    | wheel =
                        { nextW
                            | held = HoldingNothing
                            , popMsg = "PUT BACK!"
                            , popTimer = 45
                        }
                  }
                , [ "clack" ]
                )

            else if nextW.placedSticks > 0 && not nextW.smudgePlaced then
                ( { model
                    | wheel =
                        { nextW
                            | placedSticks = nextW.placedSticks - 1
                            , smudgeReady = False
                            , popMsg = "STICK UNDONE!"
                            , popTimer = 45
                        }
                  }
                , [ "clack" ]
                )

            else
                ( { model | wheel = { nextW | hintTimer = 110 } }, [ "sparkle" ] )

        else if aPressed then
            case nextW.held of
                HoldingNothing ->
                    if nearRack then
                        if nextW.placedSticks < 3 then
                            ( { model
                                | wheel =
                                    { nextW
                                        | held = HoldingStick
                                        , popMsg = "GOT AN ACROSS-STICK!"
                                        , popTimer = 50
                                    }
                              }
                            , [ "thunk" ]
                            )

                        else if nextW.smudgeReady && not nextW.smudgePlaced then
                            ( { model
                                | wheel =
                                    { nextW
                                        | held = HoldingSmudge
                                        , popMsg = "GOT THE GLOWING BIT!"
                                        , popTimer = 50
                                    }
                              }
                            , [ "sparkle" ]
                            )

                        else
                            ( { model | wheel = nextW }, [] )

                    else if nearWheel then
                        -- Playful boing wiggle if tapping wheel empty-handed!
                        let
                            msg =
                                if nextW.placedSticks >= 3 then
                                    "GRAB THE GLOWING BIT!"

                                else
                                    "GRAB A STICK ON THE LEFT!"
                        in
                        ( { model
                            | wheel =
                                { nextW
                                    | wiggleTimer = 22
                                    , popMsg = msg
                                    , popTimer = 65
                                    , hintTimer = 70
                                }
                          }
                        , [ "boing" ]
                        )

                    else
                        ( { model | wheel = { nextW | hintTimer = 70 } }, [ "sparkle" ] )

                HoldingStick ->
                    if nearWheel then
                        let
                            newCount =
                                nextW.placedSticks + 1

                            placedW =
                                { nextW
                                    | held = HoldingNothing
                                    , placedSticks = newCount
                                    , wrapAnim = 18
                                    , popMsg = "STICK " ++ String.fromInt newCount ++ " WRAPPED!"
                                    , popTimer = 55
                                }
                        in
                        if newCount >= 3 then
                            if nextW.round == 0 then
                                ( { model
                                    | wheel = placedW
                                    , dialog = Just (Dialog.start Dialog.chapter1ThreeSticks ActionWheelSpawnSmudge)
                                  }
                                , [ "thunk" ]
                                )

                            else
                                ( { model
                                    | wheel =
                                        { placedW
                                            | smudgeReady = True
                                            , popMsg = "JUST A SMUDGE LEFT!"
                                            , popTimer = 75
                                        }
                                  }
                                , [ "thunk", "sparkle" ]
                                )

                        else
                            ( { model | wheel = placedW }, [ "thunk" ] )

                    else
                        ( { model
                            | wheel =
                                { nextW
                                    | popMsg = "WALK TO THE CIRCLE!"
                                    , popTimer = 55
                                    , hintTimer = 70
                                }
                          }
                        , [ "boing" ]
                        )

                HoldingSmudge ->
                    if nearWheel then
                        ( { model
                            | wheel =
                                { nextW
                                    | held = HoldingNothing
                                    , smudgePlaced = True
                                    , celebrateTimer = 78
                                    , popMsg = "3 STICKS + A TINY BIT!"
                                    , popTimer = 78
                                }
                          }
                        , [ "smudge", "fanfare" ]
                        )

                    else
                        ( { model
                            | wheel =
                                { nextW
                                    | popMsg = "SNAP IT IN THE GAP!"
                                    , popTimer = 55
                                    , hintTimer = 70
                                }
                          }
                        , [ "boing" ]
                        )

        else
            ( { model | wheel = nextW }, [] )



-- CHAPTER 2: ARCHIMEDES' PIE (ANCIENT GREECE)


pieSidesForStage : Int -> Int
pieSidesForStage stage =
    case stage of
        0 ->
            4

        1 ->
            8

        2 ->
            16

        _ ->
            32


pieTargetWobble : Int -> Float
pieTargetWobble stage =
    case stage of
        0 ->
            1.0

        1 ->
            0.55

        2 ->
            0.18

        _ ->
            0.0


tickCrumbs : List Crumb -> List Crumb
tickCrumbs crumbs =
    crumbs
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


spawnCornerCrumbs : Float -> Float -> Float -> Int -> Float -> List Crumb
spawnCornerCrumbs cx cy radius sides rot =
    let
        n =
            min 16 (max 4 sides)

        step =
            2 * pi / toFloat n

        mk i =
            let
                a =
                    rot + step * toFloat i
            in
            { x = cx + radius * cos a
            , y = cy + radius * sin a
            , vx = cos a * 1.9
            , vy = sin a * 1.9 - 0.8
            , life = 28
            , col =
                if modBy 2 i == 0 then
                    palette.goldBright

                else
                    palette.cream
            }
    in
    List.map mk (List.range 0 (n - 1))


stepPie : Model -> ( Model, List String )
stepPie model =
    let
        p =
            model.pie
    in
    if justPressedSelect model then
        enterHubWithProgress model.progress model [ "door" ]

    else if p.celebrateTimer > 0 then
        let
            nextT =
                p.celebrateTimer - 1

            nextP =
                { p | celebrateTimer = nextT, rot = p.rot + 0.02 }
        in
        if nextT == 0 && not p.finishedTriggered then
            ( { model
                | pie = { nextP | finishedTriggered = True }
                , dialog = Just (Dialog.start Dialog.chapter2Clear ActionCompleteChapter2)
              }
            , []
            )

        else
            ( { model | pie = nextP }, [] )

    else
        let
            ( ax, _ ) =
                moveAxes model.pad

            rotSpeed =
                0.035

            nextRot =
                p.rot + ax * rotSpeed

            nextP =
                { p
                    | rot = nextRot
                    , hintTimer = max 0 (p.hintTimer - 1)
                }
        in
        if justPressedA model then
            if p.stage < 3 then
                let
                    oldSides =
                        pieSidesForStage p.stage

                    oldPolyR =
                        46 / cos (pi / toFloat oldSides)

                    newStage =
                        p.stage + 1

                    crumbs =
                        spawnCornerCrumbs 186 102 oldPolyR oldSides nextRot

                    isFinal =
                        newStage == 3
                in
                ( { model
                    | pie =
                        { nextP
                            | stage = newStage
                            , sliceAnim = 22
                            , crumbs = crumbs
                            , celebrateTimer =
                                if isFinal then
                                    72

                                else
                                    0
                        }
                  }
                , if isFinal then
                    [ "slice", "smudge" ]

                  else
                    [ "slice" ]
                )

            else
                ( { model | pie = nextP }, [ "sparkle" ] )

        else if justPressedB model then
            if p.stage > 0 && p.stage < 3 then
                ( { model | pie = { nextP | stage = p.stage - 1 } }, [ "boing" ] )

            else
                ( { model | pie = { nextP | hintTimer = 95 } }, [ "sparkle" ] )

        else
            ( { model | pie = nextP }, [] )



-- CHAPTER 3: THE CRAZY STICK TOSS (BUFFON'S PARLOR)


parlorLeft : Float
parlorLeft =
    14


parlorRight : Float
parlorRight =
    264


parlorTop : Float
parlorTop =
    28


parlorBottom : Float
parlorBottom =
    172


plankSpacing : Float
plankSpacing =
    24


toothpickLen : Float
toothpickLen =
    24


targetStickCount : Int
targetStickCount =
    22


targetHitCount : Int
targetHitCount =
    14


stickCrossesCrack : Float -> Float -> Bool
stickCrossesCrack sy ang =
    let
        halfDy =
            abs ((toothpickLen / 2) * sin ang)

        yMin =
            sy - halfDy

        yMax =
            sy + halfDy

        k0 =
            floor ((yMin - parlorTop - 0.001) / plankSpacing)

        k1 =
            floor ((yMax - parlorTop + 0.001) / plankSpacing)
    in
    k0 /= k1


toothpickColor : Int -> String
toothpickColor idx =
    case modBy 6 idx of
        0 ->
            "#ff6b6b"

        1 ->
            "#4ecdc4"

        2 ->
            "#ffe66d"

        3 ->
            "#95e87a"

        4 ->
            "#ff9f43"

        _ ->
            "#c792ea"


generateToothpick : Int -> Int -> Int -> Float -> Float -> ( Int, TossedStick )
generateToothpick rng currentCount currentHits cx cy =
    let
        -- Natural random candidate around cursor
        mkCandidate r0 =
            let
                ( r1, fx ) =
                    nextRandFloat r0

                ( r2, fy ) =
                    nextRandFloat r1

                ( r3, fa ) =
                    nextRandFloat r2

                sx =
                    clamp (parlorLeft + 14) (parlorRight - 14) (cx + (fx - 0.5) * 86)

                sy =
                    clamp (parlorTop + 12) (parlorBottom - 12) (cy + (fy - 0.5) * 62)

                ang =
                    fa * pi

                crosses =
                    stickCrossesCrack sy ang
            in
            { rng = r3, x = sx, y = sy, ang = ang, crosses = crosses }

        rem =
            targetStickCount - currentCount

        needed =
            targetHitCount - currentHits

        wantCross =
            if currentCount >= 12 && needed >= rem then
                Just True

            else if currentCount >= 12 && needed <= 0 then
                Just False

            else
                Nothing

        -- Try up to 16 natural candidates near cursor so every stick is 100% geometrically honest!
        pickCandidate attempts r =
            let
                cand =
                    mkCandidate r
            in
            case wantCross of
                Nothing ->
                    cand

                Just desired ->
                    if cand.crosses == desired || attempts <= 1 then
                        cand

                    else
                        pickCandidate (attempts - 1) cand.rng

        picked =
            pickCandidate 16 rng

        -- Fallback guarantee if cursor sat on an extreme edge on the very last toss
        ( finalY, finalAng, finalCrosses ) =
            case wantCross of
                Just True ->
                    if not picked.crosses then
                        let
                            nearestCrack =
                                parlorTop + toFloat (max 1 (min 5 (round ((picked.y - parlorTop) / plankSpacing)))) * plankSpacing
                        in
                        ( nearestCrack + 2, pi * 0.42, True )

                    else
                        ( picked.y, picked.ang, picked.crosses )

                Just False ->
                    if picked.crosses then
                        let
                            plankIdx =
                                clamp 0 5 (floor ((picked.y - parlorTop) / plankSpacing))

                            midPlank =
                                parlorTop + (toFloat plankIdx + 0.5) * plankSpacing
                        in
                        ( midPlank, 0.14, False )

                    else
                        ( picked.y, picked.ang, picked.crosses )

                Nothing ->
                    ( picked.y, picked.ang, picked.crosses )
    in
    ( picked.rng
    , { x = picked.x
      , y = finalY
      , angle = finalAng
      , col = toothpickColor currentCount
      , crosses = finalCrosses
      , dropAnim = 9
      , flashTimer =
            if finalCrosses then
                28

            else
                0
      }
    )


stepParlor : Model -> ( Model, List String )
stepParlor model =
    let
        pr =
            model.parlor
    in
    if justPressedSelect model then
        enterHubWithProgress model.progress model [ "door" ]

    else if pr.celebrateTimer > 0 then
        let
            nextT =
                pr.celebrateTimer - 1

            nextPr =
                { pr | celebrateTimer = nextT }
        in
        if nextT == 0 && not pr.finishedTriggered then
            ( { model
                | parlor = { nextPr | finishedTriggered = True }
                , dialog = Just (Dialog.start Dialog.chapter3Clear ActionCompleteChapter3)
              }
            , []
            )

        else
            ( { model | parlor = nextPr }, [] )

    else
        let
            ( ax, ay ) =
                moveAxes model.pad

            speed =
                2.6

            nx =
                clamp (parlorLeft + 18) (parlorRight - 18) (pr.cursorX + ax * speed)

            ny =
                clamp (parlorTop + 14) (parlorBottom - 14) (pr.cursorY + ay * speed)

            nextPr =
                { pr
                    | cursorX = nx
                    , cursorY = ny
                    , tossCooldown = max 0 (pr.tossCooldown - 1)
                    , hintTimer = max 0 (pr.hintTimer - 1)
                }

            count =
                List.length pr.sticks
        in
        if justPressedB model then
            ( { model | parlor = { nextPr | hintTimer = 95 } }, [ "sparkle" ] )

        else if justPressedA model && nextPr.tossCooldown == 0 && count < targetStickCount then
            let
                ( nextRng, newStick ) =
                    generateToothpick model.rng count pr.hits nx ny

                newCount =
                    count + 1

                newHits =
                    if newStick.crosses then
                        pr.hits + 1

                    else
                        pr.hits

                rawEstimate =
                    if newHits > 0 then
                        clamp 2.0 4.5 (2.0 * toFloat newCount / toFloat newHits)

                    else
                        4.2

                isDone =
                    newCount >= targetStickCount

                sfx =
                    if newStick.crosses then
                        if isDone then
                            [ "ding", "smudge" ]

                        else
                            [ "ding" ]

                    else if isDone then
                        [ "clack", "smudge" ]

                    else
                        [ "clack" ]
            in
            ( { model
                | rng = nextRng
                , parlor =
                    { nextPr
                        | sticks = pr.sticks ++ [ newStick ]
                        , hits = newHits
                        , targetGuess = rawEstimate
                        , tossCooldown = 7
                        , celebrateTimer =
                            if isDone then
                                75

                            else
                                0
                    }
              }
            , sfx
            )

        else
            ( { model | parlor = nextPr }, [] )



-- FINALE: BADGE CEREMONY


stepFinale : Model -> ( Model, List String )
stepFinale model =
    if model.finale.showTrophy then
        if justPressedA model || justPressedStart model then
            -- Play again: fresh quest!
            ( { model
                | mode = ModeHub
                , musicTrack = "workshop"
                , progress =
                    { ch1Done = False
                    , ch2Done = False
                    , ch3Done = False
                    , badgeEarned = True
                    , seenHubIntro = True
                    }
                , hub = initHub
                , wheel = initWheel 0
                , pie = initPie
                , parlor = initParlor
                , dialog = Just (Dialog.start Dialog.hubIntro ActionNone)
              }
            , [ "door" ]
            )

        else if justPressedB model then
            enterHubWithProgress model.progress model [ "door" ]

        else
            ( model, [] )

    else
        ( model, [] )



-- RENDERING


encodeFrame : Model -> List String -> E.Value
encodeFrame model sfx =
    let
        sceneDraws =
            case model.mode of
                ModeTitle ->
                    renderTitle model

                ModeHub ->
                    renderHub model

                ModeWheel ->
                    renderWheel model

                ModePie ->
                    renderPie model

                ModeParlor ->
                    renderParlor model

                ModeFinale ->
                    renderFinale model

        dialogDraws =
            case model.dialog of
                Just dlg ->
                    case Dialog.activeLine dlg of
                        Just line ->
                            drawDialogueBox
                                line.speaker
                                line.line1
                                line.line2
                                dlg.charCount
                                (Dialog.isLineComplete dlg)
                                model.tick

                        Nothing ->
                            []

                Nothing ->
                    []
    in
    E.object
        [ ( "draws", E.list identity (sceneDraws ++ dialogDraws) )
        , ( "sfx", E.list E.string sfx )
        , ( "muted", E.bool False )
        ]


renderTopBar : String -> String -> List E.Value
renderTopBar leftTitle rightInfo =
    [ drawRect 0 0 384 22 palette.ink
    , drawRect 0 21 384 1 palette.sage
    , drawText leftTitle 10 7 palette.gold 0 1
    , drawText rightInfo 374 7 palette.cream 2 1
    ]



-- RENDER: TITLE SCREEN


renderTitle : Model -> List E.Value
renderTitle model =
    let
        t =
            toFloat model.tick

        rot =
            t * 0.015

        bob =
            sin (t * 0.08) * 3

        pulseCol =
            if modBy 40 model.tick < 20 then
                palette.goldBright

            else
                palette.gold

        pipSprite =
            if modBy 60 model.tick < 30 then
                "pip_idle"

            else
                "pip_happy"
    in
    [ -- Cozy sunlit parchment/olive layered backdrop
      drawRect 0 0 384 240 palette.darkOlive
    , drawRect 6 6 372 228 palette.ink
    , drawRect 8 8 368 224 palette.cream
    , drawRect 12 12 360 216 palette.creamDark
    , drawRect 14 14 356 212 palette.cream

    -- Decorative corner rivets
    , drawRect 18 18 4 4 palette.midOlive
    , drawRect 362 18 4 4 palette.midOlive
    , drawRect 18 218 4 4 palette.midOlive
    , drawRect 362 218 4 4 palette.midOlive

    -- Title banner
    , drawText "PI-CRAFT" 194 28 palette.amber 1 4
    , drawText "PI-CRAFT" 192 26 palette.ink 1 4
    , drawRect 76 60 232 14 palette.darkOlive
    , drawText "THE 3-AND-A-BIT QUEST" 192 64 palette.goldBright 1 1

    -- Center cozy showcase stage
    , drawRect 36 84 312 88 palette.darkOlive
    , drawRect 38 86 308 84 palette.midOlive

    -- Left: PIP waving
    , drawSprite pipSprite 86 (130 + bob) 2 False False 3
    , drawText "PIP" 86 158 palette.cream 1 1

    -- Center: Animated 3-sticks-and-a-bit circle!
    , drawCircle 192 128 31 palette.ink True
    , drawCircle 192 128 28 palette.cream True
    , drawCircle 192 128 18 palette.creamDark True
    ]
        ++ drawArc 192 128 28 rot (rot + 2.0) 14 5 palette.woodLight
        ++ drawArc 192 128 28 (rot + 2.0) (rot + 4.0) 14 5 palette.amber
        ++ drawArc 192 128 28 (rot + 4.0) (rot + 6.0) 14 5 palette.terracotta
        ++ drawArc 192 128 28 (rot + 6.0) (rot + 2 * pi) 6 6 pulseCol
        ++ [ drawText "3+BIT!" 192 124 palette.ink 1 1
           , drawSprite "sparkle" (192 + 34 * cos (rot + 6.14)) (128 + 34 * sin (rot + 6.14)) 2 False False 1

           -- Right: Mini Archimedes Pie & Toothpicks preview
           , drawCircle 296 122 20 palette.amber True
           , drawCircle 296 122 15 palette.berry True
           ]
        ++ drawPolygon 296 122 23 8 (rot * 0.7) 2 palette.goldBright
        ++ [ drawLine 274 152 296 146 2 "#ff6b6b"
           , drawLine 292 148 314 156 2 "#4ecdc4"
           , drawLine 284 158 308 144 2 palette.goldBright
           , drawText "3 CHAPTERS" 296 160 palette.cream 1 1
           ]
        ++ drawBox 88 182 208 32 palette.darkOlive palette.ink palette.gold
        ++ drawButtonCap 116 193 "A" btnColorA
        ++ [ drawText "START ADVENTURE!" 134 194 pulseCol 0 1 ]
        ++ (if model.progress.badgeEarned then
                [ drawSprite "badge" 54 198 2 False False 2
                , drawSprite "badge" 330 198 2 False False 2
                ]

            else
                []
           )



-- RENDER: HUB (TIME-TRAVEL WORKSHOP)


renderHub : Model -> List E.Value
renderHub model =
    let
        h =
            model.hub

        prog =
            model.progress

        starsDone =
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

        nextDoorX =
            if not prog.ch1Done then
                door1X

            else if not prog.ch2Done then
                door2X

            else if not prog.ch3Done then
                door3X

            else
                pipHubX

        nextDoorY =
            if prog.ch1Done && prog.ch2Done && prog.ch3Done then
                pipHubY - 18

            else
                58

        heroSpr =
            if h.moving && modBy 16 model.tick < 8 then
                "hero_walk"

            else
                "hero_idle"

        pipSpr =
            if modBy 50 model.tick < 25 then
                "pip_idle"

            else
                "pip_happy"

        pipBob =
            sin (toFloat model.tick * 0.08) * 1.5

        -- Cozy floor tile strips
        floorTiles =
            List.concatMap
                (\row ->
                    List.map
                        (\col ->
                            let
                                isAlt =
                                    modBy 2 (row + col) == 0

                                tileCol =
                                    if isAlt then
                                        "#d5caa4"

                                    else
                                        "#cbc099"
                            in
                            drawRect (18 + toFloat col * 29) (64 + toFloat row * 22) 29 22 tileCol
                        )
                        (List.range 0 11)
                )
                (List.range 0 4)

        drawDoor doorNum cx label unlocked done accent =
            let
                wiggle =
                    if h.lockedWiggleDoor == doorNum && h.lockedWiggleTimer > 0 then
                        sin (toFloat h.lockedWiggleTimer * 1.4) * 3

                    else
                        0

                dx =
                    cx + wiggle

                glow =
                    unlocked && (modBy 36 model.tick < 18)

                frameCol =
                    if unlocked then
                        if glow then
                            palette.goldBright

                        else
                            palette.gold

                    else
                        "#5a685e"

                innerCol =
                    if unlocked then
                        accent

                    else
                        palette.darkOlive

                near =
                    h.py <= 84 && abs (h.px - cx) < 30
            in
            [ -- Arch frame
              drawRect (dx - 24) 27 48 40 palette.ink
            , drawRect (dx - 22) 29 44 38 frameCol
            , drawRect (dx - 19) 32 38 35 innerCol

            -- Portal swirl lines when unlocked
            ]
                ++ (if unlocked then
                        [ drawCircle dx 49 11 palette.goldBright False
                        , drawCircle dx 49 5 palette.highlight False
                        ]

                    else
                        [ drawSprite "padlock" dx 50 2 False False 2 ]
                   )
                ++ (if done then
                        [ drawSprite "star_done" (dx + 16) 35 2 False False 2 ]

                    else
                        []
                   )
                ++ [ drawRect (dx - 34) 69 68 11 palette.ink
                   , drawText label dx 71 (if near then palette.goldBright else palette.cream) 1 1
                   ]

        bottomTray =
            if model.dialog == Nothing then
                drawBox 8 178 368 58 palette.darkOlive palette.ink palette.sage
                    ++ [ drawText "TIME-TRAVEL WORKSHOP" 20 186 palette.gold 0 1
                       , drawText
                            (if not prog.ch1Done then
                                "WALK INTO DOOR 1: WHEEL SHOP!"

                             else if not prog.ch2Done then
                                "DOOR 2 OPEN! VISIT ARCHIMEDES' PIE BAKERY!"

                             else if not prog.ch3Done then
                                "DOOR 3 OPEN! TRY THE CRAZY STICK PARLOR!"

                             else
                                "CIRCLE MASTER! REVISIT ANY DOOR ANYTIME!"
                            )
                            20
                            200
                            palette.cream
                            0
                            1
                       , drawText "DPAD MOVE" 20 220 palette.sage 0 1
                       ]
                    ++ drawButtonCap 108 219 "A" btnColorA
                    ++ [ drawText "ENTER / TALK" 122 220 palette.cream 0 1 ]
                    ++ drawButtonCap 222 219 "B" btnColorB
                    ++ [ drawText "HINT SPARKLE" 236 220 palette.cream 0 1 ]

            else
                []

        hintDraw =
            if h.hintTimer > 0 then
                let
                    hy =
                        nextDoorY + sin (toFloat model.tick * 0.25) * 4
                in
                [ drawSprite "sparkle" nextDoorX hy 2 False False 2
                , drawSprite "sparkle" (nextDoorX - 10) (hy + 4) 2 False False 1
                , drawSprite "sparkle" (nextDoorX + 10) (hy + 4) 2 False False 1
                ]

            else
                []
    in
    renderTopBar "WORKSHOP HUB" ("STARS: " ++ String.fromInt starsDone ++ "/3")
        ++ [ -- Workshop walls & floor border
             drawRect 0 22 384 156 palette.woodDark
           , drawRect 8 24 368 42 "#59483b"
           , drawRect 16 64 352 110 palette.ink
           ]
        ++ floorTiles
        ++ [ -- Cozy woven rug in center
             drawRect 134 96 116 58 palette.ink
           , drawRect 136 98 112 54 palette.midOlive
           , drawRect 140 102 104 46 palette.sage
           , drawRect 144 106 96 38 palette.midOlive
           ]
        ++ drawDoor 1 door1X "1:WHEELS" True prog.ch1Done palette.amber
        ++ drawDoor 2 door2X "2:PIE" prog.ch1Done prog.ch2Done palette.teal
        ++ drawDoor 3 door3X "3:STICKS" prog.ch2Done prog.ch3Done palette.terracotta
        ++ (if prog.badgeEarned then
                [ -- Trophy pedestal on the left!
                  drawRect 34 118 28 20 palette.ink
                , drawRect 36 120 24 16 palette.woodLight
                , drawSprite "badge" 48 114 2 False False 2
                ]

            else
                []
           )
        ++ [ -- PIP robot & Explorer Kid (depth-sorted by Y)
             drawCircle pipHubX (pipHubY + 12) 9 palette.darkOlive True
           , drawSprite pipSpr pipHubX (pipHubY + pipBob) 2 False False 2
           , drawCircle h.px (h.py + 12) 8 palette.darkOlive True
           , drawSprite heroSpr h.px h.py 2 h.facingLeft False 2
           ]
        ++ hintDraw
        ++ bottomTray



-- RENDER: CHAPTER 1 (THE WHEEL MAKER)


renderWheel : Model -> List E.Value
renderWheel model =
    let
        w =
            model.wheel

        rad =
            wheelRadius w.round

        wiggleX =
            if w.wiggleTimer > 0 then
                sin (toFloat w.wiggleTimer * 1.5) * 4

            else
                0

        cx =
            wheelCenterX + wiggleX

        cy =
            wheelCenterY

        -- Base wheel / cookie drawing
        circleVisual =
            if w.round == 2 then
                -- Cute chocolate-chip cookie!
                [ drawCircle cx cy (rad + 2) palette.ink True
                , drawCircle cx cy rad "#d89c52" True
                , drawCircle cx cy (rad - 3) "#e7b56b" True
                , drawCircle (cx - 8) (cy - 7) 3 palette.woodDark True
                , drawCircle (cx + 9) (cy - 4) 3 palette.woodDark True
                , drawCircle (cx - 5) (cy + 9) 3 palette.woodDark True
                , drawCircle (cx + 6) (cy + 8) 2.5 palette.woodDark True
                , drawCircle (cx + 1) (cy - 1) 2.5 palette.woodDark True
                ]

            else
                -- Wooden chariot or giant wagon wheel with spokes
                let
                    numSpokes =
                        if w.round == 0 then
                            6

                        else
                            8

                    spokeLine i =
                        let
                            a =
                                w.wheelSpin + toFloat i * (2 * pi / toFloat numSpokes)
                        in
                        drawLine cx cy (cx + (rad - 4) * cos a) (cy + (rad - 4) * sin a) 2 palette.woodDark
                in
                [ drawCircle cx cy (rad + 2) palette.ink True
                , drawCircle cx cy rad palette.woodLight True
                , drawCircle cx cy (rad - 6) "#e5d5a7" True
                ]
                    ++ List.map spokeLine (List.range 0 (numSpokes - 1))
                    ++ [ drawCircle cx cy 6 palette.woodDark True
                       , drawCircle cx cy 3 palette.gold True
                       ]

        -- Placed wrapped across-sticks (each covers exactly 2.0 radians = 114.59 degrees!)
        startA =
            -pi / 2 + w.wheelSpin

        wrapFrac =
            if w.wrapAnim > 0 then
                1.0 - toFloat w.wrapAnim / 18.0

            else
                1.0

        stickArc idx col =
            if w.placedSticks > idx then
                let
                    a0 =
                        startA + toFloat idx * 2.0

                    span =
                        if w.placedSticks == idx + 1 then
                            2.0 * wrapFrac

                        else
                            2.0
                in
                drawArc cx cy (rad + 3) a0 (a0 + span) 14 5 palette.ink
                    ++ drawArc cx cy (rad + 3) a0 (a0 + span) 14 3 col

            else
                []

        -- The famous 0.283 rad (16.2 deg) gap = "the smudge"!
        gapStart =
            startA + 6.0

        gapEnd =
            startA + 2 * pi

        gapPulse =
            if modBy 24 model.tick < 12 then
                palette.goldBright

            else
                palette.gold

        smudgeGapDraws =
            if w.smudgePlaced then
                drawArc cx cy (rad + 3) gapStart gapEnd 6 6 palette.goldBright

            else if w.placedSticks >= 3 then
                let
                    midA =
                        (gapStart + gapEnd) / 2
                in
                drawArc cx cy (rad + 3) gapStart gapEnd 6 5 gapPulse
                    ++ [ drawSprite "sparkle" (cx + (rad + 10) * cos midA) (cy + (rad + 10) * sin midA) 2 False False 1 ]

            else
                []

        -- Initial diameter proof line: 1 Across-Stick = distance straight across!
        diameterProof =
            if w.measureFlash > 0 then
                [ drawLine (cx - rad) cy (cx + rad) cy 5 palette.ink
                , drawLine (cx - rad) cy (cx + rad) cy 3 palette.goldBright
                , drawRect (cx - 48) (cy - 14) 96 11 palette.ink
                , drawText "1 ACROSS-STICK" cx (cy - 12) palette.goldBright 1 1
                ]

            else
                []

        -- Left Stick Rack (shows real straight sticks matching diameter, OR the glowing smudge!)
        stickVisualH =
            min 80 (rad * 1.45)

        rackDraws =
            [ drawRect 22 48 68 112 palette.ink
            , drawRect 24 50 64 108 "#ccb989"
            ]
                ++ (if w.placedSticks < 3 then
                        let
                            remaining =
                                3 - w.placedSticks

                            drawRackStick i =
                                let
                                    sx =
                                        38 + toFloat i * 16

                                    sy0 =
                                        106 - stickVisualH / 2
                                in
                                [ drawRect (sx - 3) sy0 6 stickVisualH palette.ink
                                , drawRect (sx - 2) (sy0 + 1) 4 (stickVisualH - 2) palette.amber
                                ]
                        in
                        [ drawRect 26 52 60 11 palette.darkOlive
                        , drawText "STICKS" 56 54 palette.goldBright 1 1
                        ]
                            ++ List.concatMap drawRackStick (List.range 0 (remaining - 1))

                    else if not w.smudgePlaced then
                        let
                            smudgeBob =
                                sin (toFloat model.tick * 0.16) * 3
                        in
                        [ drawRect 26 52 60 11 palette.darkOlive
                        , drawText "THE BIT!" 56 54 palette.goldBright 1 1
                        , drawCircle rackX (106 + smudgeBob) 14 gapPulse False
                        , drawSprite "smudge" rackX (106 + smudgeBob) 2 False False 2
                        , drawSprite "sparkle" (rackX - 12) (92 + smudgeBob) 2 False False 1
                        , drawSprite "sparkle" (rackX + 12) (118 + smudgeBob) 2 False False 1
                        ]

                    else
                        [ drawRect 26 52 60 11 palette.darkOlive
                        , drawText "ALL DONE!" 56 54 palette.goldBright 1 1
                        , drawSprite "star_done" rackX 106 2 False False 3
                        ]
                   )

        -- Player holding stick or smudge overhead
        heroSpr =
            if w.moving && modBy 16 model.tick < 8 then
                "hero_walk"

            else
                "hero_idle"

        heldDraws =
            case w.held of
                HoldingNothing ->
                    []

                HoldingStick ->
                    [ drawRect (w.px - 18) (w.py - 22) 36 6 palette.ink
                    , drawRect (w.px - 17) (w.py - 21) 34 4 palette.gold
                    ]

                HoldingSmudge ->
                    [ drawSprite "smudge" w.px (w.py - 20) 2 False False 2
                    , drawSprite "sparkle" (w.px + 10) (w.py - 25) 2 False False 1
                    ]

        -- Hint sparkle pointing to where the kid should go next
        hintDraws =
            if w.hintTimer > 0 then
                let
                    ( hx, hy ) =
                        case w.held of
                            HoldingNothing ->
                                ( rackX, rackY - 12 )

                            _ ->
                                ( cx, cy - rad - 12 )
                in
                [ drawSprite "sparkle" hx (hy + sin (toFloat model.tick * 0.25) * 3) 2 False False 2 ]

            else
                []

        popDraws =
            if w.popTimer > 0 && w.popMsg /= "" then
                let
                    pw =
                        toFloat (String.length w.popMsg * 6 + 12)
                in
                [ drawRect (192 - pw / 2) 28 pw 13 palette.ink
                , drawRect (192 - pw / 2 + 1) 29 (pw - 2) 11 palette.goldBright
                , drawText w.popMsg 192 31 palette.ink 1 1
                ]

            else
                []

        -- Visual 3-sticks + 1-bit progress bar in bottom tray
        bottomTray =
            if model.dialog == Nothing then
                let
                    slot x label filled col =
                        [ drawRect x 186 72 16 palette.ink
                        , drawRect (x + 1) 187 70 14 (if filled then col else "#324437")
                        , drawText label (x + 36) 191 (if filled then palette.ink else palette.sage) 1 1
                        ]

                    actionLabel =
                        if w.smudgePlaced then
                            "COMPLETE!"

                        else
                            case w.held of
                                HoldingNothing ->
                                    if w.placedSticks >= 3 then
                                        "GRAB BIT"

                                    else
                                        "GRAB STICK"

                                HoldingStick ->
                                    "WRAP STICK"

                                HoldingSmudge ->
                                    "SNAP BIT!"
                in
                drawBox 8 178 368 58 palette.darkOlive palette.ink palette.amber
                    ++ slot 20 "STICK 1" (w.placedSticks >= 1) palette.woodLight
                    ++ slot 98 "STICK 2" (w.placedSticks >= 2) palette.amber
                    ++ slot 176 "STICK 3" (w.placedSticks >= 3) palette.terracotta
                    ++ [ drawRect 256 186 104 16 palette.ink
                       , drawRect 257 187 102 14 (if w.smudgePlaced then palette.goldBright else "#324437")
                       , drawText "+ TINY BIT!" 308 191 (if w.smudgePlaced then palette.ink else palette.gold) 1 1
                       , drawText "DPAD MOVE" 20 218 palette.sage 0 1
                       ]
                    ++ drawButtonCap 96 217 "A" btnColorA
                    ++ [ drawText actionLabel 110 218 palette.goldBright 0 1 ]
                    ++ drawButtonCap 196 217 "B" btnColorB
                    ++ [ drawText "UNDO/HINT" 210 218 palette.cream 0 1
                       , drawText "SEL:HUB" 316 218 palette.sage 0 1
                       ]

            else
                []
    in
    renderTopBar ("CH 1: " ++ wheelTitle w.round) ("CIRCLE " ++ String.fromInt (w.round + 1) ++ "/3")
        ++ [ -- Sandstone workshop floor
             drawRect 0 22 384 156 "#dfcfa0"
           , drawRect 0 22 384 12 palette.woodDark
           , drawRect 0 34 384 2 palette.ink

           -- Workbench mat under circle
           , drawCircle cx cy (rad + 11) "#c9b683" True
           ]
        ++ rackDraws
        ++ circleVisual
        ++ stickArc 0 palette.woodLight
        ++ stickArc 1 palette.amber
        ++ stickArc 2 palette.terracotta
        ++ smudgeGapDraws
        ++ diameterProof
        ++ [ -- Builder NPC on the right
             drawCircle 344 108 9 "#bca875" True
           , drawSprite "builder_npc" 344 96 2 True False 2
           , drawText "BUILDER" 344 116 palette.ink 1 1

           -- Explorer Kid
           , drawCircle w.px (w.py + 12) 8 "#bca875" True
           , drawSprite heroSpr w.px w.py 2 w.facingLeft False 2
           ]
        ++ heldDraws
        ++ hintDraws
        ++ popDraws
        ++ bottomTray



-- RENDER: CHAPTER 2 (ARCHIMEDES' PIE)


renderPie : Model -> List E.Value
renderPie model =
    let
        p =
            model.pie

        sides =
            pieSidesForStage p.stage

        cx =
            186

        cy =
            102

        pieR =
            46

        polyR =
            pieR / cos (pi / toFloat sides)

        wobbleAngle =
            if p.stage < 3 then
                sin (toFloat model.tick * 0.14) * 0.08 * p.wobbleLevel

            else
                0

        rot =
            p.rot + wobbleAngle

        polyColor =
            case p.stage of
                0 ->
                    palette.terracotta

                1 ->
                    palette.amber

                2 ->
                    palette.sage

                _ ->
                    palette.goldBright

        -- Rising warm pie steam puffs
        steamY i =
            52 - toFloat (modBy 24 (model.tick + i * 9)) * 0.8

        steamDraws =
            [ drawAlpha 0.65
            , drawCircle (cx - 14) (steamY 0) 3 palette.highlight True
            , drawCircle (cx + 12) (steamY 1) 2.5 palette.highlight True
            , drawAlpha 1.0
            ]

        -- Delicious berry pie with golden scalloped crust & lattice
        pieDraws =
            [ drawCircle cx cy (pieR + 2) palette.ink True
            , drawCircle cx cy pieR "#e5a657" True
            , drawCircle cx cy (pieR - 6) palette.berry True
            , drawLine (cx - 28) (cy - 18) (cx + 28) (cy - 18) 3 "#e5a657"
            , drawLine (cx - 34) cy (cx + 34) cy 3 "#e5a657"
            , drawLine (cx - 28) (cy + 18) (cx + 28) (cy + 18) 3 "#e5a657"
            , drawLine (cx - 18) (cy - 28) (cx - 18) (cy + 28) 3 "#e5a657"
            , drawLine cx (cy - 34) cx (cy + 34) 3 "#e5a657"
            , drawLine (cx + 18) (cy - 28) (cx + 18) (cy + 28) 3 "#e5a657"
            , drawCircle cx cy (pieR - 5) "#c9853b" False
            ]

        -- Highlight spiky corners to chop when stage < 3
        cornerSparkles =
            if p.stage < 3 then
                let
                    step =
                        2 * pi / toFloat sides

                    showSparkle =
                        modBy 24 model.tick < 14 || p.hintTimer > 0

                    dot i =
                        let
                            a =
                                rot + step * toFloat i

                            vx =
                                cx + polyR * cos a

                            vy =
                                cy + polyR * sin a
                        in
                        if showSparkle && i < 8 then
                            drawCircle vx vy 3 palette.goldBright True

                        else
                            drawCircle vx vy 2 palette.ink True
                in
                List.map dot (List.range 0 (min 15 (sides - 1)))

            else
                -- Smooth celebration sparkles around 32-gon!
                List.map
                    (\i ->
                        let
                            a =
                                rot + toFloat i * (2 * pi / 6)
                        in
                        drawSprite "sparkle" (cx + (pieR + 10) * cos a) (cy + (pieR + 10) * sin a) 2 False False 1
                    )
                    (List.range 0 5)

        -- Ruler slice sweep flash on chop!
        sliceDraws =
            if p.sliceAnim > 0 then
                let
                    sweepX =
                        cx - 70 + toFloat (22 - p.sliceAnim) * 6.5
                in
                [ drawLine sweepX 40 (sweepX - 24) 164 3 palette.goldBright
                , drawSprite "ruler" sweepX 102 2 False False 2
                ]

            else
                []

        crumbDraws =
            List.map (\c -> drawRect (c.x - 2) (c.y - 2) 4 4 c.col) p.crumbs

        -- Vertical WOBBLE METER on the right (x=302..366, y=36..164)
        meterH =
            88

        fillH =
            meterH * clamp 0 1 p.wobbleLevel

        meterShake =
            if p.stage == 0 && modBy 10 model.tick < 5 then
                1

            else
                0

        wobbleLabel =
            case p.stage of
                0 ->
                    "HIGH!"

                1 ->
                    "MED"

                2 ->
                    "TINY"

                _ ->
                    "SMOOTH!"

        wobbleMeterDraws =
            drawBox (298 + meterShake) 34 72 132 palette.darkOlive palette.ink palette.sage
                ++ [ drawText "WOBBLE" (334 + meterShake) 40 palette.cream 1 1
                   , drawRect (320 + meterShake) 52 28 (meterH + 4) palette.ink
                   , drawRect (322 + meterShake) 54 24 meterH "#1f2e24"
                   , drawRect (322 + meterShake) (54 + meterH - fillH) 24 fillH polyColor
                   , drawText wobbleLabel (334 + meterShake) 150 polyColor 1 1
                   ]

        -- Left Archimedes & sides badge
        archBob =
            if p.sliceAnim > 0 then
                -4

            else
                sin (toFloat model.tick * 0.08) * 1.5

        leftDraws =
            drawBox 14 34 78 46 palette.darkOlive palette.ink palette.gold
                ++ [ drawText "SIDES" 53 41 palette.sage 1 1
                   , drawText (String.fromInt sides) 53 54 palette.goldBright 1 2
                   , drawSprite "archimedes_npc" 52 (122 + archBob) 2 False False 3
                   , drawSprite "ruler" 74 (116 + archBob) 2 False False 2
                   , drawText "ARCHIMEDES" 52 154 palette.ink 1 1
                   ]

        bottomTray =
            if model.dialog == Nothing then
                let
                    pill idx x label =
                        let
                            active =
                                p.stage == idx

                            passed =
                                p.stage > idx

                            bg =
                                if active then
                                    palette.goldBright

                                else if passed then
                                    palette.sage

                                else
                                    "#2d4033"

                            fg =
                                if active || passed then
                                    palette.ink

                                else
                                    palette.sage
                        in
                        [ drawRect x 186 76 16 palette.ink
                        , drawRect (x + 1) 187 74 14 bg
                        , drawText label (x + 38) 191 fg 1 1
                        ]
                in
                drawBox 8 178 368 58 palette.darkOlive palette.ink palette.sage
                    ++ pill 0 22 "4:SQUARE"
                    ++ pill 1 108 "8:OCTA"
                    ++ pill 2 194 "16-GON"
                    ++ pill 3 280 "32:HUG!"
                    ++ drawButtonCap 20 217 "A" btnColorA
                    ++ [ drawText "CHOP CORNERS!" 34 218 palette.goldBright 0 1 ]
                    ++ drawButtonCap 138 217 "B" btnColorB
                    ++ [ drawText "UNDO" 152 218 palette.cream 0 1
                       , drawText "DPAD SPIN" 204 218 palette.sage 0 1
                       , drawText "SEL:HUB" 316 218 palette.sage 0 1
                       ]

            else
                []
    in
    renderTopBar "CH 2: ARCHIMEDES' PIE" (String.fromInt sides ++ " STRAIGHT SIDES")
        ++ [ -- Sunny Greek marble bakery backdrop
             drawRect 0 22 384 156 palette.cream
           , drawRect 0 22 10 156 palette.creamDark
           , drawRect 374 22 10 156 palette.creamDark
           , drawRect 10 22 2 156 palette.sage
           , drawRect 372 22 2 156 palette.sage
           ]
        ++ pieDraws
        ++ steamDraws
        ++ drawPolygon cx cy polyR sides rot 4 palette.ink
        ++ drawPolygon cx cy polyR sides rot 2 polyColor
        ++ cornerSparkles
        ++ sliceDraws
        ++ crumbDraws
        ++ leftDraws
        ++ wobbleMeterDraws
        ++ bottomTray



-- RENDER: CHAPTER 3 (THE CRAZY STICK TOSS / BUFFON'S PARLOR)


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


renderParlor : Model -> List E.Value
renderParlor model =
    let
        pr =
            model.parlor

        count =
            List.length pr.sticks

        -- Cozy striped oak floorboards (6 planks, cracks every 24px!)
        plankDraws =
            List.map
                (\i ->
                    let
                        y =
                            parlorTop + toFloat i * plankSpacing

                        plankCol =
                            if modBy 2 i == 0 then
                                "#cfa068"

                            else
                                "#c29058"
                    in
                    drawRect parlorLeft y (parlorRight - parlorLeft) plankSpacing plankCol
                )
                (List.range 0 5)

        crackDraws =
            List.map
                (\i ->
                    let
                        y =
                            parlorTop + toFloat i * plankSpacing
                    in
                    drawRect parlorLeft (y - 1) (parlorRight - parlorLeft) 2 palette.woodDark
                )
                (List.range 0 6)

        -- Render every tossed toothpick at its real geometric position & angle
        renderStick s =
            let
                halfL =
                    toothpickLen / 2

                spinAngle =
                    s.angle + toFloat s.dropAnim * 0.45

                liftY =
                    toFloat s.dropAnim * 2.2

                dx =
                    halfL * cos spinAngle

                dy =
                    halfL * sin spinAngle

                x1 =
                    s.x - dx

                y1 =
                    s.y - liftY - dy

                x2 =
                    s.x + dx

                y2 =
                    s.y - liftY + dy

                col =
                    if s.flashTimer > 0 && modBy 6 s.flashTimer < 3 then
                        palette.highlight

                    else if s.crosses && s.dropAnim == 0 then
                        palette.goldBright

                    else
                        s.col
            in
            [ drawLine x1 y1 x2 y2 4 palette.ink
            , drawLine x1 y1 x2 y2 2 col
            ]
                ++ (if s.flashTimer > 0 then
                        [ drawSprite "sparkle" s.x (s.y - 6) 2 False False 1 ]

                    else
                        []
                   )

        stickDraws =
            List.concatMap renderStick pr.sticks

        -- Aiming cursor ring
        cursorDraws =
            if count < targetStickCount then
                [ drawCircle pr.cursorX pr.cursorY 9 palette.ink False
                , drawCircle pr.cursorX pr.cursorY 8 palette.goldBright False
                , drawLine (pr.cursorX - 4) pr.cursorY (pr.cursorX + 4) pr.cursorY 1 palette.highlight
                , drawLine pr.cursorX (pr.cursorY - 4) pr.cursorX (pr.cursorY + 4) 1 palette.highlight
                ]
                    ++ (if pr.hintTimer > 0 then
                            [ drawSprite "sparkle" pr.cursorX (pr.cursorY - 14) 2 False False 2 ]

                        else
                            []
                       )

            else
                []

        -- Right panel: Tinkerer + Counters + MAGIC GUESS bouncing gauge!
        meterRatio =
            clamp 0 1 ((pr.displayGuess - 2.0) / 2.5)

        piMarkerRatio =
            (3.14159 - 2.0) / 2.5

        gaugeX =
            280

        gaugeW =
            88

        needleX =
            gaugeX + meterRatio * gaugeW

        piMarkerX =
            gaugeX + piMarkerRatio * gaugeW

        guessText =
            if pr.hits >= 2 then
                formatTwoDecimals pr.displayGuess

            else
                "?.??"

        rightPanel =
            drawBox 272 28 104 144 palette.darkOlive palette.ink palette.sage
                ++ [ drawSprite "tinkerer_npc" 324 46 2 False False 2
                   , drawText ("STICKS: " ++ String.fromInt count ++ "/" ++ String.fromInt targetStickCount) 324 68 palette.cream 1 1
                   , drawText ("HITS:   " ++ String.fromInt pr.hits) 324 81 palette.goldBright 1 1
                   , drawRect 278 96 92 1 palette.midOlive
                   , drawText "MAGIC GUESS" 324 103 palette.teal 1 1
                   , drawText guessText 324 117 palette.goldBright 1 2

                   -- Friendly horizontal bouncing gauge (2.0 .. 4.5)
                   , drawRect (gaugeX - 1) 139 (gaugeW + 2) 12 palette.ink
                   , drawRect gaugeX 140 gaugeW 10 "#1d2c22"
                   , drawRect (piMarkerX - 4) 140 8 10 palette.midOlive
                   , drawRect (needleX - 2) 138 4 14 palette.goldBright
                   , drawText
                        (if count >= targetStickCount then
                            "3 AND A BIT!"

                         else
                            "KEEP TOSSING!"
                        )
                        324
                        157
                        (if count >= targetStickCount then
                            palette.goldBright

                         else
                            palette.sage
                        )
                        1
                        1
                   ]

        bottomTray =
            if model.dialog == Nothing then
                let
                    progressW =
                        338 * (toFloat count / toFloat targetStickCount)
                in
                drawBox 8 178 368 58 palette.darkOlive palette.ink palette.woodLight
                    ++ [ drawText "TOSS TOOTHPICKS! CRACK HITS FLASH + DING!" 20 185 palette.cream 0 1
                       , drawRect 20 198 342 10 palette.ink
                       , drawRect 22 200 progressW 6 palette.gold
                       , drawText "DPAD AIM" 20 218 palette.sage 0 1
                       ]
                    ++ drawButtonCap 96 217 "A" btnColorA
                    ++ [ drawText "TOSS STICK!" 110 218 palette.goldBright 0 1 ]
                    ++ drawButtonCap 206 217 "B" btnColorB
                    ++ [ drawText "HINT" 220 218 palette.cream 0 1
                       , drawText "SEL:HUB" 316 218 palette.sage 0 1
                       ]

            else
                []
    in
    renderTopBar "CH 3: CRAZY STICK TOSS" ("STICKS: " ++ String.fromInt count ++ "/" ++ String.fromInt targetStickCount)
        ++ [ -- Parlor frame around floorboards
             drawRect 0 22 384 156 palette.woodDark
           , drawRect (parlorLeft - 2) (parlorTop - 2) (parlorRight - parlorLeft + 4) (parlorBottom - parlorTop + 4) palette.ink
           ]
        ++ plankDraws
        ++ crackDraws
        ++ stickDraws
        ++ cursorDraws
        ++ rightPanel
        ++ bottomTray



-- RENDER: FINALE (BADGE CEREMONY)


renderFinale : Model -> List E.Value
renderFinale model =
    let
        fin =
            model.finale

        t =
            toFloat model.tick

        rot =
            t * 0.02

        pipBob =
            sin (t * 0.12) * 3

        confettiDraws =
            List.map
                (\c ->
                    let
                        cx =
                            c.x + sin (t * 0.08 + toFloat c.phase) * 4
                    in
                    drawRect cx c.y 4 4 c.col
                )
                fin.confetti

        piRevealDraws =
            if fin.piRevealed then
                let
                    scale =
                        if fin.revealAnim < 10 then
                            1.5 + toFloat fin.revealAnim * 0.15

                        else
                            3.0
                in
                [ drawCircle 244 92 38 palette.ink True
                , drawCircle 244 92 34 palette.darkOlive True
                ]
                    ++ drawArc 244 92 34 rot (rot + 2.0) 12 4 palette.woodLight
                    ++ drawArc 244 92 34 (rot + 2.0) (rot + 4.0) 12 4 palette.amber
                    ++ drawArc 244 92 34 (rot + 4.0) (rot + 6.0) 12 4 palette.terracotta
                    ++ drawArc 244 92 34 (rot + 6.0) (rot + 2 * pi) 6 5 palette.goldBright
                    ++ [ drawSprite "pi_symbol" 244 92 2 False False scale
                       , drawSprite "sparkle" 204 58 2 False False 2
                       , drawSprite "sparkle" 284 124 2 False False 2
                       ]

            else
                []

        trophyOverlay =
            if fin.showTrophy then
                drawBox 22 14 340 212 palette.cream palette.ink palette.gold
                    ++ [ drawRect 30 22 324 24 palette.darkOlive
                       , drawText "BADGE UNLOCKED: CIRCLE MASTER" 192 30 palette.goldBright 1 1

                       -- Big Golden Circle Badge with pixel-art Pi emblem
                       , drawCircle 192 96 42 palette.ink True
                       , drawCircle 192 96 38 palette.gold True
                       , drawCircle 192 96 32 palette.darkOlive True
                       ]
                    ++ drawArc 192 96 38 rot (rot + 2.0) 14 4 palette.woodLight
                    ++ drawArc 192 96 38 (rot + 2.0) (rot + 4.0) 14 4 palette.amber
                    ++ drawArc 192 96 38 (rot + 4.0) (rot + 6.0) 14 4 palette.terracotta
                    ++ drawArc 192 96 38 (rot + 6.0) (rot + 2 * pi) 6 5 palette.highlight
                    ++ [ drawSprite "pi_symbol" 192 96 2 False False 3
                       , drawSprite "pip_happy" 84 (100 + pipBob) 2 False False 3
                       , drawSprite "hero_idle" 300 (100 - pipBob) 2 True False 3
                       , drawSprite "sparkle" 142 62 2 False False 2
                       , drawSprite "sparkle" 242 62 2 False False 2

                       -- Secret Name Reveal Banner
                       , drawRect 36 146 312 34 palette.darkOlive
                       , drawText "SECRET NAME: PI = 3 AND A LITTLE BIT" 192 153 palette.goldBright 1 1
                       , drawText "(ABOUT 3.14 -- IT GOES ON FOREVER!)" 192 167 palette.cream 1 1
                       ]
                    ++ drawBox 44 188 136 28 palette.darkOlive palette.ink palette.gold
                    ++ drawButtonCap 58 197 "A" btnColorA
                    ++ [ drawText "PLAY AGAIN" 74 198 palette.goldBright 0 1 ]
                    ++ drawBox 204 188 136 28 palette.darkOlive palette.ink palette.sage
                    ++ drawButtonCap 218 197 "B" btnColorB
                    ++ [ drawText "WORKSHOP" 234 198 palette.cream 0 1 ]

            else
                [ drawText "CIRCLE MASTER CEREMONY" 192 26 palette.goldBright 1 2
                , drawSprite "pip_happy" (if fin.piRevealed then 126 else 192) (106 + pipBob) 2 False False 4
                ]
                    ++ piRevealDraws
    in
    [ drawRect 0 0 384 240 palette.darkOlive
    , drawRect 6 6 372 228 palette.ink
    , drawRect 8 8 368 224 "#243b2c"
    ]
        ++ confettiDraws
        ++ trophyOverlay
