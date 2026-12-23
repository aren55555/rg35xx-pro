module Main exposing (main)

{-| GAYMBOIII More Cowbell — a creative musical jam toy on elm-canvas-v1.

  - Spins an animated 12" vinyl record playing a quantized 142 BPM chiptune
    rendition of "(Don't Fear) The Reaper" (Am -> G -> F -> G arpeggio).
  - Pressing ANY button on the handheld (A, B, X, Y, D-Pad, L, R, Start, Select,
    or flicking either analog stick) strikes the metallic rock cowbell!
-}

import Browser
import Browser.Events
import Html exposing (Html)
import Json.Decode as D
import Json.Encode as E
import Ports


main : Program D.Value Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , subscriptions = subscriptions
        , view = view
        }



-- PHYSICAL RG35XX PRO FACE-BUTTON COLORS (matching cmd/runtime/btnprompt.go)


btnColorX : String
btnColorX =
    "#60A2FF"


btnColorY : String
btnColorY =
    "#54EA74"


btnColorA : String
btnColorA =
    "#FF5656"


btnColorB : String
btnColorB =
    "#FFE044"



-- TYPES


type alias Pad =
    { left : Bool
    , right : Bool
    , up : Bool
    , down : Bool
    , a : Bool
    , b : Bool
    , x : Bool
    , y : Bool
    , l : Bool
    , r : Bool
    , start : Bool
    , select : Bool
    , lx : Float
    , rx : Float
    }


emptyPad : Pad
emptyPad =
    { left = False
    , right = False
    , up = False
    , down = False
    , a = False
    , b = False
    , x = False
    , y = False
    , l = False
    , r = False
    , start = False
    , select = False
    , lx = 0
    , rx = 0
    }


type alias RingPulse =
    { x : Float
    , y : Float
    , r : Float
    , maxR : Float
    , color : String
    , life : Float
    , maxLife : Float
    }


type alias FloatWord =
    { text : String
    , x : Float
    , y : Float
    , vy : Float
    , color : String
    , life : Float
    }


type alias Spark =
    { x : Float
    , y : Float
    , vx : Float
    , vy : Float
    , color : String
    , life : Float
    }


type alias Palette =
    { bg : String
    , headerBg : String
    , headerBorder : String
    , deckBg : String
    , deckRim : String
    , panelBg : String
    , panelAlt : String
    , panelBorder : String
    , accent : String
    , accentBright : String
    , gold : String
    , orange : String
    , green : String
    , textPrimary : String
    , textMuted : String
    , footerBg : String
    }


type alias Model =
    { theme : String
    , rng : Int
    , time : Float
    , trackStarted : Bool
    , vinylAngle : Float -- radians (33 1/3 RPM = 3.49 rad/s)
    , hits : Int
    , onBeatHits : Int
    , fever : Float -- 0..1 "I GOT A FEVER!" meter
    , bellTilt : Float -- -1..1 cowbell recoil wobble
    , bellFlash : Float -- 0..1 white hit flash
    , bellScale : Float -- 0..1 punch bounce
    , armJiggle : Float -- tonearm rattle on big hits
    , lastHitLabel : String
    , lastHitColor : String
    , lastHitTimer : Float
    , rings : List RingPulse
    , words : List FloatWord
    , sparks : List Spark
    , pad : Pad
    , prevPad : Pad
    }


type Msg
    = Frame Float
    | Gamepads D.Value



-- INIT


init : D.Value -> ( Model, Cmd Msg )
init flagsVal =
    let
        seed =
            D.decodeValue (D.field "seed" D.int) flagsVal
                |> Result.withDefault 1976
                |> (\s ->
                        if s <= 0 then
                            1976

                        else
                            s
                   )

        theme =
            D.decodeValue (D.field "theme" D.string) flagsVal
                |> Result.withDefault "purple"

        model =
            { theme = theme
            , rng = seed
            , time = 0
            , trackStarted = False
            , vinylAngle = 0
            , hits = 0
            , onBeatHits = 0
            , fever = 0.08
            , bellTilt = 0
            , bellFlash = 0
            , bellScale = 0
            , armJiggle = 0
            , lastHitLabel = ""
            , lastHitColor = "#FFD147"
            , lastHitTimer = 0
            , rings = []
            , words = []
            , sparks = []
            , pad = emptyPad
            , prevPad = emptyPad
            }
    in
    ( model
    , Cmd.batch
        [ Ports.sprites spriteSheet
        , Ports.audio audioBank
        , Ports.music "none"
        , emitFrame model []
        ]
    )



-- AUDIO BANK: QUANTIZED POLYPHONIC "(DON'T FEAR) THE REAPER" LOOP (142 BPM) + 4 ROCK COWBELL SAMPLES


audioBank : E.Value
audioBank =
    E.object
        [ ( "samples"
          , E.object
                [ ( "reaper_loop"
                  , E.object
                        [ ( "path", E.string "assets/reaper_loop.wav" )
                        , ( "gain", E.float 0.72 )
                        , ( "exclusive", E.bool True )
                        , ( "loop", E.bool True )
                        ]
                  )
                , ( "cowbell_0"
                  , E.object
                        [ ( "path", E.string "assets/cowbell.wav" )
                        , ( "start_ms", E.float 30.0 )
                        , ( "end_ms", E.float 369.8 )
                        , ( "gain", E.float 1.35 )
                        , ( "exclusive", E.bool False )
                        ]
                  )
                , ( "cowbell_1"
                  , E.object
                        [ ( "path", E.string "assets/cowbell.wav" )
                        , ( "start_ms", E.float 399.8 )
                        , ( "end_ms", E.float 762.0 )
                        , ( "gain", E.float 1.35 )
                        , ( "exclusive", E.bool False )
                        ]
                  )
                , ( "cowbell_2"
                  , E.object
                        [ ( "path", E.string "assets/cowbell.wav" )
                        , ( "start_ms", E.float 792.0 )
                        , ( "end_ms", E.float 1238.5 )
                        , ( "gain", E.float 1.35 )
                        , ( "exclusive", E.bool False )
                        ]
                  )
                , ( "cowbell_3"
                  , E.object
                        [ ( "path", E.string "assets/cowbell.wav" )
                        , ( "start_ms", E.float 1268.4 )
                        , ( "end_ms", E.float 1579.5 )
                        , ( "gain", E.float 1.35 )
                        , ( "exclusive", E.bool False )
                        ]
                  )
                ]
          )
        ]



-- PIXEL SPRITES (CHUNKED STEEL COWBELL + HICKORY DRUMSTICK)


spriteSheet : E.Value
spriteSheet =
    E.object
        [ ( "palette"
          , E.object
                [ ( "k", E.string "#0e0c14" )
                , ( "s", E.string "#b8c2d6" )
                , ( "w", E.string "#f4f7ff" )
                , ( "m", E.string "#6b758c" )
                , ( "d", E.string "#3b4254" )
                , ( "g", E.string "#ffd147" )
                , ( "o", E.string "#d98a16" )
                ]
          )
        , ( "sprites"
          , E.list identity
                [ E.object
                    [ ( "id", E.string "cowbell" )
                    , ( "rows"
                      , E.list E.string
                            [ "......kkkk......"
                            , ".....kggggk....."
                            , ".....ko..ok....."
                            , "....kkkkkkkk...."
                            , "...kwwssssmmk..."
                            , "...kwsssssmmk..."
                            , "..kwwsssssmmdk.."
                            , "..kwssssssmmmk.."
                            , "..kwssssssmmmk.."
                            , ".kwwssssssmmmdk."
                            , ".kwsssssssmmmmk."
                            , ".kwsssssssmmmdk."
                            , "kwwsssssssmmmmdk"
                            , "kddddddddddddddk"
                            , "kmmddddddddddmmk"
                            , ".kkkkkkkkkkkkkk."
                            ]
                      )
                    , ( "pal", E.object [] )
                    ]
                ]
          )
        ]



-- UPDATE


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Gamepads val ->
            ( { model | pad = decodePad val }, Cmd.none )

        Frame dtMs ->
            let
                dt =
                    clamp 0.001 0.05 (dtMs / 1000.0)

                ( nextModel, sfx ) =
                    stepFrame (dtMs > 0) dt model

                finalModel =
                    { nextModel | prevPad = nextModel.pad }
            in
            ( finalModel, emitFrame finalModel sfx )


nextRand : Int -> ( Int, Int )
nextRand s =
    let
        n =
            modBy 2147483647 (s * 48271 + 12345)
    in
    ( n, max 1 n )


randInt : Int -> Int -> Int -> ( Int, Int )
randInt lo hi s =
    let
        ( n, s2 ) =
            nextRand s

        span =
            max 1 (hi - lo + 1)
    in
    ( lo + modBy span n, s2 )


justPressed : (Pad -> Bool) -> Model -> Bool
justPressed getter model =
    getter model.pad && not (getter model.prevPad)


stepFrame : Bool -> Float -> Model -> ( Model, List String )
stepFrame isRealFrame dt model0 =
    let
        -- 33 1/3 RPM = 3.49066 rad/sec!
        nextAngle =
            model0.vinylAngle + dt * 3.49066

        -- Decay animations smoothly
        rings1 =
            model0.rings
                |> List.filterMap
                    (\rg ->
                        if rg.life - dt <= 0 then
                            Nothing

                        else
                            let
                                nextLife =
                                    rg.life - dt

                                prog =
                                    1.0 - (nextLife / rg.maxLife)
                            in
                            Just { rg | life = nextLife, r = 12.0 + prog * rg.maxR }
                    )

        words1 =
            model0.words
                |> List.filterMap
                    (\w ->
                        if w.life - dt <= 0 then
                            Nothing

                        else
                            Just { w | y = w.y + w.vy * dt, life = w.life - dt }
                    )

        sparks1 =
            model0.sparks
                |> List.filterMap
                    (\sp ->
                        if sp.life - dt <= 0 then
                            Nothing

                        else
                            Just
                                { sp
                                    | x = sp.x + sp.vx * dt
                                    , y = sp.y + sp.vy * dt
                                    , vy = sp.vy + 160 * dt
                                    , life = sp.life - dt
                                }
                    )

        startSfx =
            if isRealFrame && not model0.trackStarted then
                [ "reaper_loop" ]

            else
                []

        model1 =
            { model0
                | time = model0.time + dt
                , trackStarted = model0.trackStarted || isRealFrame
                , vinylAngle = nextAngle
                , fever = max 0.06 (model0.fever - dt * 0.085)
                , bellTilt = model0.bellTilt * (1.0 - min 1.0 (dt * 14.0))
                , bellFlash = max 0 (model0.bellFlash - dt * 9.0)
                , bellScale = max 0 (model0.bellScale - dt * 8.0)
                , armJiggle = max 0 (model0.armJiggle - dt * 7.0)
                , lastHitTimer = max 0 (model0.lastHitTimer - dt)
                , rings = rings1
                , words = words1
                , sparks = sparks1
            }

        -- ANY button press (all 12 buttons + stick flicks) triggers cowbell!
        stickFlick =
            (abs model1.pad.lx > 0.65 && abs model1.prevPad.lx <= 0.65)
                || (abs model1.pad.rx > 0.65 && abs model1.prevPad.rx <= 0.65)

        triggerTone =
            if justPressed .a model1 then
                Just ( "cowbell_0", btnColorA )

            else if justPressed .x model1 then
                Just ( "cowbell_1", btnColorX )

            else if justPressed .b model1 then
                Just ( "cowbell_2", btnColorB )

            else if justPressed .y model1 then
                Just ( "cowbell_3", btnColorY )

            else if
                justPressed .up model1
                    || justPressed .down model1
                    || justPressed .left model1
                    || justPressed .right model1
                    || justPressed .l model1
                    || justPressed .r model1
                    || justPressed .start model1
                    || justPressed .select model1
                    || stickFlick
            then
                let
                    cue =
                        "cowbell_" ++ String.fromInt (modBy 4 model1.hits)
                in
                Just ( cue, "#FFD147" )

            else
                Nothing
    in
    case triggerTone of
        Just ( cue, accentCol ) ->
            let
                ( m2, bellSfx ) =
                    triggerCowbellHit cue accentCol model1
            in
            ( m2, startSfx ++ bellSfx )

        Nothing ->
            ( model1, startSfx )


triggerCowbellHit : String -> String -> Model -> ( Model, List String )
triggerCowbellHit cue accentCol model =
    let
        -- Check beat alignment against 142 BPM quarter-note grid (0.42553s/beat)
        beatDur =
            60.0 / 142.0

        beatPos =
            model.time / beatDur

        frac =
            beatPos - toFloat (floor beatPos)

        distToBeat =
            min frac (1.0 - frac)

        onBeat =
            distToBeat < 0.24

        nextHits =
            model.hits + 1

        nextOnBeat =
            if onBeat then
                model.onBeatHits + 1

            else
                model.onBeatHits

        feverGain =
            if onBeat then
                0.13

            else
                0.085

        phrases =
            [ "CLANG!", "DING!", "MORE!", "COWBELL!", "TONK!", "FEVER!" ]

        ( pIdx, rng1 ) =
            randInt 0 (List.length phrases - 1) model.rng

        ( dx, rng2 ) =
            randInt -26 26 rng1

        phrase =
            if onBeat && modBy 3 nextHits == 0 then
                "GROOVY!"

            else
                phrases |> List.drop pIdx |> List.head |> Maybe.withDefault "CLANG!"

        newWord =
            { text = phrase
            , x = 56 + toFloat dx
            , y = 46
            , vy = -34
            , color = accentCol
            , life = 0.72
            }

        newRing =
            { x = 44
            , y = 56
            , r = 12
            , maxR = 44
            , color = accentCol
            , life = 0.42
            , maxLife = 0.42
            }

        ( newSparks, rng3 ) =
            spawnSparks 7 accentCol rng2

        tiltDir =
            if modBy 2 nextHits == 0 then
                1.0

            else
                -1.0
    in
    ( { model
        | hits = nextHits
        , onBeatHits = nextOnBeat
        , fever = min 1.0 (model.fever + feverGain)
        , bellTilt = tiltDir
        , bellFlash = 1.0
        , bellScale = 1.0
        , armJiggle = 1.0
        , lastHitLabel =
            if onBeat then
                "IN THE POCKET!"

            else
                "MORE COWBELL!"
        , lastHitColor = accentCol
        , lastHitTimer = 0.65
        , rings = List.take 6 (newRing :: model.rings)
        , words = List.take 8 (newWord :: model.words)
        , sparks = List.take 24 (newSparks ++ model.sparks)
        , rng = rng3
      }
    , [ cue ]
    )


spawnSparks : Int -> String -> Int -> ( List Spark, Int )
spawnSparks count accentCol rng0 =
    let
        go i acc r =
            if i <= 0 then
                ( acc, r )

            else
                let
                    ( vx, r1 ) =
                        randInt -90 90 r

                    ( vy, r2 ) =
                        randInt -115 -20 r1

                    ( pick, r3 ) =
                        randInt 0 2 r2

                    col =
                        if pick == 0 then
                            accentCol

                        else if pick == 1 then
                            "#FFD147"

                        else
                            "#FFFDF5"

                    sp =
                        { x = 44
                        , y = 56
                        , vx = toFloat vx
                        , vy = toFloat vy
                        , color = col
                        , life = 0.42
                        }
                in
                go (i - 1) (sp :: acc) r3
    in
    go count [] rng0



-- THEME PALETTES


paletteFor : String -> Palette
paletteFor theme =
    case theme of
        "teal" ->
            { bg = "#061817"
            , headerBg = "#0a2724"
            , headerBorder = "#1c6b60"
            , deckBg = "#112423"
            , deckRim = "#234f4b"
            , panelBg = "#08201d"
            , panelAlt = "#0e302c"
            , panelBorder = "#1d5c54"
            , accent = "#2dd4bf"
            , accentBright = "#67f2de"
            , gold = "#ffd147"
            , orange = "#f7931a"
            , green = "#54ea74"
            , textPrimary = "#f0fdf9"
            , textMuted = "#7cb0a8"
            , footerBg = "#041211"
            }

        "ruby" ->
            { bg = "#18070e"
            , headerBg = "#2b0c18"
            , headerBorder = "#7d2242"
            , deckBg = "#241119"
            , deckRim = "#592238"
            , panelBg = "#200912"
            , panelAlt = "#2f0e1c"
            , panelBorder = "#661c38"
            , accent = "#ff5c8a"
            , accentBright = "#ff99b8"
            , gold = "#ffd147"
            , orange = "#f7931a"
            , green = "#54ea74"
            , textPrimary = "#fff1f5"
            , textMuted = "#b87a8f"
            , footerBg = "#120409"
            }

        "stealth" ->
            { bg = "#0c0f16"
            , headerBg = "#151a26"
            , headerBorder = "#39445c"
            , deckBg = "#171c26"
            , deckRim = "#364054"
            , panelBg = "#111621"
            , panelAlt = "#1a2130"
            , panelBorder = "#2f394f"
            , accent = "#6d9cff"
            , accentBright = "#a3c0ff"
            , gold = "#ffd147"
            , orange = "#f7931a"
            , green = "#54ea74"
            , textPrimary = "#f4f6fb"
            , textMuted = "#8894ad"
            , footerBg = "#080a0f"
            }

        "forest" ->
            { bg = "#08170b"
            , headerBg = "#102914"
            , headerBorder = "#2b6b35"
            , deckBg = "#122415"
            , deckRim = "#295431"
            , panelBg = "#0c2010"
            , panelAlt = "#143219"
            , panelBorder = "#24592c"
            , accent = "#38d955"
            , accentBright = "#7df292"
            , gold = "#ffd147"
            , orange = "#f7931a"
            , green = "#54ea74"
            , textPrimary = "#f0fdf1"
            , textMuted = "#7fb086"
            , footerBg = "#061108"
            }

        _ ->
            { bg = "#120a21"
            , headerBg = "#1e1138"
            , headerBorder = "#5c33a8"
            , deckBg = "#1b1429"
            , deckRim = "#47336e"
            , panelBg = "#170e2c"
            , panelAlt = "#231542"
            , panelBorder = "#4c298a"
            , accent = "#a259ff"
            , accentBright = "#cea6ff"
            , gold = "#ffd147"
            , orange = "#f7931a"
            , green = "#54ea74"
            , textPrimary = "#f7f2ff"
            , textMuted = "#9b85bf"
            , footerBg = "#0c0617"
            }



-- RENDERING (384x240 LOGICAL PIXEL CANVAS)


emitFrame : Model -> List String -> Cmd Msg
emitFrame model sfx =
    let
        pal =
            paletteFor model.theme

        beatDur =
            60.0 / 142.0

        beatIdx =
            modBy 4 (floor (model.time / beatDur))

        beatFrac =
            (model.time / beatDur) - toFloat (floor (model.time / beatDur))

        beatPulse =
            max 0 (1.0 - beatFrac * 3.5)

        draws =
            [ drawRect 0 0 384 240 pal.bg ]
                ++ renderHeader pal beatIdx model
                ++ renderTurntable pal beatPulse model
                ++ renderCowbellStage model
                ++ renderSidebar pal beatIdx model
                ++ renderFooter pal
    in
    Ports.frame
        (E.object
            [ ( "draws", E.list identity draws )
            , ( "sfx", E.list E.string sfx )
            , ( "muted", E.bool False )
            ]
        )


renderHeader : Palette -> Int -> Model -> List E.Value
renderHeader pal beatIdx model =
    let
        feverBadge =
            if model.fever >= 0.9 then
                "MAX FEVER!!"

            else
                "142 BPM  *  33 RPM"

        badgeCol =
            if model.fever >= 0.9 then
                pal.gold

            else
                pal.accentBright

        beatDots =
            [ 0, 1, 2, 3 ]
                |> List.map
                    (\i ->
                        let
                            col =
                                if i == beatIdx then
                                    pal.gold

                                else
                                    pal.panelBorder
                        in
                        drawCircle (210 + toFloat i * 11) 9 3 col True
                    )
    in
    [ drawRect 0 0 384 18 pal.headerBg
    , drawRect 0 18 384 1 pal.headerBorder
    , drawText "MORE COWBELL!" 8 6 pal.gold 0 1
    , drawText feverBadge 376 6 badgeCol 2 1
    ]
        ++ beatDots


renderTurntable : Palette -> Float -> Model -> List E.Value
renderTurntable pal beatPulse model =
    let
        cx =
            110.0

        cy =
            122.0

        ang =
            model.vinylAngle

        -- Deck border glows gold at high fever!
        deckBdr =
            if model.fever >= 0.88 && modBy 2 (floor (model.time * 8.0)) == 0 then
                pal.gold

            else
                pal.deckRim

        -- Rotating specular vinyl sheen lines (two opposing glossy arcs rotating smoothly)
        sheenLine offsetRad col =
            let
                a =
                    ang + offsetRad

                x1 =
                    cx + cos a * 28.0

                y1 =
                    cy + sin a * 28.0

                x2 =
                    cx + cos a * 73.0

                y2 =
                    cy + sin a * 73.0
            in
            drawLine x1 y1 x2 y2 2 col

        -- Rotating label markers so 33 RPM spin is unmistakably visible!
        lblDx =
            cos ang * 19.0

        lblDy =
            sin ang * 19.0

        lblPerpX =
            cos (ang + pi / 2) * 14.0

        lblPerpY =
            sin (ang + pi / 2) * 14.0

        -- Strobe dots around the silver platter rim (16 rotating dots!)
        strobeDots =
            List.range 0 15
                |> List.map
                    (\i ->
                        let
                            a =
                                ang + toFloat i * (2 * pi / 16.0)

                            dx =
                                cx + cos a * 80.5

                            dy =
                                cy + sin a * 80.5
                        in
                        drawRect dx dy 2 2 "#94A3B8"
                    )

        -- Tonearm resting on the spinning vinyl, rattling slightly when cowbell hits!
        jiggle =
            sin (model.time * 48.0) * model.armJiggle * 2.4

        pivotX =
            202.0

        pivotY =
            42.0

        elbowX =
            195.0 + jiggle * 0.5

        elbowY =
            126.0

        headX =
            162.0 + jiggle

        headY =
            162.0 + jiggle * 0.4

        platterGlow =
            if model.fever >= 0.5 then
                [ drawAlpha (0.14 + model.fever * 0.2)
                , drawCircle cx cy (85.0 + beatPulse * 3.0) pal.gold True
                , drawAlpha 1.0
                ]

            else
                []
    in
    [ -- Turntable plinth
      drawRect 10 24 214 192 pal.deckBg
    , drawRect 10 24 214 2 deckBdr
    , drawRect 10 214 214 2 deckBdr
    , drawRect 10 24 2 192 deckBdr
    , drawRect 222 24 2 192 deckBdr

    -- Corner feet / screws & glowing strobe LED
    , drawCircle 19 33 2.5 "#525D75" True
    , drawCircle 215 33 2.5 "#525D75" True
    , drawCircle 19 207 2.5 "#525D75" True
    , drawCircle 215 207 2.5 "#525D75" True
    , drawRect 18 184 8 6 "#380D14"
    , drawRect 20 186 4 2 btnColorA
    ]
        ++ platterGlow
        ++ [ -- Metallic platter base
             drawCircle cx cy 82.0 "#3B4254" True
           , drawCircle cx cy 78.0 "#111118" True
           ]
        ++ strobeDots
        ++ [ -- Vinyl grooves (concentric rings)
             drawCircle cx cy 72.0 "#1D1E2B" False
           , drawCircle cx cy 64.0 "#191A26" False
           , drawCircle cx cy 56.0 "#1E202E" False
           , drawCircle cx cy 48.0 "#191A26" False
           , drawCircle cx cy 40.0 "#1E202E" False
           , drawCircle cx cy 32.0 "#191A26" False

           -- Rotating specular vinyl reflections
           , drawAlpha 0.32
           , sheenLine 0.4 "#9099B8"
           , sheenLine (0.4 + pi) "#9099B8"
           , sheenLine 0.58 "#4E5570"
           , sheenLine (0.58 + pi) "#4E5570"
           , drawAlpha 1.0

           -- Vintage Orange/Gold Record Center Label (spinning!)
           , drawCircle cx cy 25.0 pal.orange True
           , drawCircle cx cy 21.0 pal.gold True
           , drawLine (cx - lblDx) (cy - lblDy) (cx + lblDx) (cy + lblDy) 4 "#1E142B"
           , drawCircle (cx + lblPerpX) (cy + lblPerpY) 2.5 "#FFFDF5" True
           , drawCircle (cx - lblPerpX) (cy - lblPerpY) 2.0 "#D9480F" True
           , drawCircle cx cy 4.0 "#CBD5E1" True
           , drawCircle cx cy 1.8 "#121318" True

           -- Tonearm base + S-arm + cartridge headshell
           , drawCircle pivotX pivotY 11.0 "#333A4D" True
           , drawCircle pivotX pivotY 7.0 "#64748B" True
           , drawLine pivotX pivotY elbowX elbowY 3 "#CBD5E1"
           , drawLine elbowX elbowY headX headY 3 "#E2E8F0"
           , drawRect (headX - 4) (headY - 3) 8 6 "#1E293B"
           , drawRect (headX - 2) (headY - 1) 4 2 pal.gold
           ]


renderCowbellStage : Model -> List E.Value
renderCowbellStage model =
    let
        bx =
            44.0 + model.bellTilt * 3.5

        by =
            56.0 - model.bellScale * 4.0

        sc =
            2.1 + model.bellScale * 0.45

        -- Animated hickory drumstick whacking the cowbell on hit!
        stickAng =
            0.35 - model.bellScale * 0.65

        sx1 =
            bx + 28.0

        sy1 =
            by - 22.0

        sx2 =
            sx1 - cos stickAng * 24.0

        sy2 =
            sy1 + sin stickAng * 24.0

        ringDraws =
            List.map
                (\rg ->
                    let
                        a =
                            clamp 0 0.8 (rg.life / rg.maxLife)
                    in
                    [ drawAlpha a
                    , drawCircle rg.x rg.y rg.r rg.color False
                    , drawAlpha 1.0
                    ]
                )
                model.rings
                |> List.concat

        sparkDraws =
            List.map (\sp -> drawRect sp.x sp.y 3 3 sp.color) model.sparks

        wordDraws =
            List.map (\w -> drawText w.text w.x w.y w.color 1 1) model.words
    in
    ringDraws
        ++ [ drawSprite "cowbell" bx by 2 (model.bellTilt < 0) (model.bellFlash > 0.25) sc
           , drawLine sx1 sy1 sx2 sy2 2 "#E0A96D"
           , drawCircle sx2 sy2 2.2 "#FFF3D1" True
           ]
        ++ sparkDraws
        ++ wordDraws


renderSidebar : Palette -> Int -> Model -> List E.Value
renderSidebar pal beatIdx model =
    let
        sx =
            234.0

        sw =
            144.0

        cx =
            sx + sw / 2

        feverPct =
            round (model.fever * 100.0)

        feverCol =
            if model.fever >= 0.85 then
                btnColorA

            else if model.fever >= 0.5 then
                pal.gold

            else
                pal.accent

        quote =
            if model.fever >= 0.92 then
                "PURE COWBELL NIRVANA!"

            else if model.fever >= 0.65 then
                "EXPLORE THE SPACE!"

            else if model.fever >= 0.35 then
                "KEEP IT COMING BABY!"

            else if model.hits > 0 then
                "NEEDS MORE COWBELL!"

            else
                "I GOT A FEVER..."

        pocketPct =
            if model.hits <= 0 then
                0

            else
                (model.onBeatHits * 100) // model.hits

        hitBanner =
            if model.lastHitTimer > 0 then
                [ drawText model.lastHitLabel cx 189 model.lastHitColor 1 1 ]

            else
                [ drawText "TAP ANY BUTTON!" cx 189 pal.gold 1 1 ]

        _ =
            beatIdx
    in
    [ -- Now Spinning Record Sleeve Card
      drawRect sx 24 sw 58 pal.panelAlt
    , drawRect sx 24 sw 1 pal.gold
    , drawRect sx 81 sw 1 pal.panelBorder
    , drawText "NOW SPINNING" cx 30 pal.accentBright 1 1
    , drawText "(DON'T FEAR)" cx 43 pal.gold 1 1
    , drawText "THE REAPER" cx 55 pal.textPrimary 1 1
    , drawText "BLUE OYSTER CULT 8-BIT" cx 69 pal.textMuted 1 1

    -- Fever Prescription / Cowbell Stats Card
    , drawRect sx 88 sw 128 pal.panelAlt
    , drawRect sx 88 sw 1 pal.panelBorder
    , drawRect sx 215 sw 1 pal.panelBorder
    , drawText "FEVER METER" cx 95 pal.textPrimary 1 1
    , drawRect (sx + 10) 107 (sw - 20) 14 pal.panelBg
    , drawRect (sx + 10) 107 (sw - 20) 1 pal.panelBorder
    , drawRect (sx + 11) 108 ((sw - 22) * model.fever) 12 feverCol
    , drawText (String.fromInt feverPct ++ "%") cx 110 "#FFFFFF" 1 1
    , drawText quote cx 128 pal.gold 1 1
    , drawRect (sx + 10) 141 (sw - 20) 1 pal.panelBorder
    , drawText "COWBELL HITS" cx 148 pal.textMuted 1 1
    , drawText (String.fromInt model.hits) cx 159 pal.gold 1 2
    , drawText ("GROOVE: " ++ String.fromInt pocketPct ++ "% ON-BEAT") cx 177 pal.accentBright 1 1
    ]
        ++ hitBanner
        ++ drawButtonCap (round sx + 30) 202 "X" btnColorX
        ++ drawButtonCap (round sx + 48) 202 "Y" btnColorY
        ++ drawButtonCap (round sx + 66) 202 "A" btnColorA
        ++ drawButtonCap (round sx + 84) 202 "B" btnColorB
        ++ [ drawText "JAM!" (sx + 101) 203 pal.textMuted 0 1 ]


renderFooter : Palette -> List E.Value
renderFooter pal =
    [ drawRect 0 223 384 17 pal.footerBg
    , drawRect 0 223 384 1 pal.panelBorder
    , drawText "ANY BUTTON =" 12 229 pal.textMuted 0 1
    ]
        ++ drawButtonCap 90 227 "X" btnColorX
        ++ drawButtonCap 103 227 "Y" btnColorY
        ++ drawButtonCap 116 227 "A" btnColorA
        ++ drawButtonCap 129 227 "B" btnColorB
        ++ [ drawText "+ D-PAD / L / R = MORE COWBELL!" 145 229 pal.gold 0 1 ]



-- CHAMFERED RG35XX PRO FACE-BUTTON CAP (matching cmd/runtime/btnprompt.go)


drawButtonCap : Int -> Int -> String -> String -> List E.Value
drawButtonCap x y ch col =
    [ drawRect (toFloat (x + 1)) (toFloat y) 9 9 "#5E6270"
    , drawRect (toFloat x) (toFloat (y + 1)) 11 7 "#5E6270"
    , drawRect (toFloat (x + 1)) (toFloat (y + 1)) 9 7 "#121318"
    , drawText ch (toFloat (x + 3)) (toFloat (y + 1)) col 0 1
    ]



-- DRAW PRIMITIVES & GAMEPAD DECODER


drawRect : Float -> Float -> Float -> Float -> String -> E.Value
drawRect x y w h col =
    E.list identity [ E.string "r", E.float x, E.float y, E.float w, E.float h, E.string col ]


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


drawText : String -> Float -> Float -> String -> Int -> Float -> E.Value
drawText str x y col align scale =
    E.list identity
        [ E.string "t"
        , E.string str
        , E.float x
        , E.float y
        , E.string col
        , E.int align
        , E.float scale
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
    E.list identity [ E.string "a", E.float a ]


decodePad : D.Value -> Pad
decodePad val =
    let
        boolField name =
            D.oneOf [ D.field name D.bool, D.succeed False ]

        floatField name =
            D.oneOf [ D.field name D.float, D.succeed 0.0 ]

        padDecoder =
            D.succeed Pad
                |> andMap (boolField "left")
                |> andMap (boolField "right")
                |> andMap (boolField "up")
                |> andMap (boolField "down")
                |> andMap (boolField "a")
                |> andMap (boolField "b")
                |> andMap (boolField "x")
                |> andMap (boolField "y")
                |> andMap (boolField "l")
                |> andMap (boolField "r")
                |> andMap (boolField "start")
                |> andMap (boolField "select")
                |> andMap (floatField "lx")
                |> andMap (floatField "rx")
    in
    D.decodeValue (D.index 0 padDecoder) val
        |> Result.withDefault emptyPad


andMap : D.Decoder a -> D.Decoder (a -> b) -> D.Decoder b
andMap =
    D.map2 (|>)


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ Browser.Events.onAnimationFrameDelta Frame
        , Ports.gamepads Gamepads
        ]


view : Model -> Html Msg
view _ =
    Html.text ""
