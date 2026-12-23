module Main exposing (main)

{-| GAYMBOIII Solar System — Real-Time Keplerian Orrery synced to device epoch
with smooth proportional dual-joystick time-travel.

Controls (RG35XX Pro ABXY button iconography):
  - LEFT STICK X  : Smooth proportional time scrub (backward / forward)
  - RIGHT STICK X : Turbo 8x time scrub (sweep years / decades smoothly)
  - D-PAD L / R   : Digital time scrub fallback
  - L / R         : Change scrub speed gear (HOURS / DAYS / MONTHS / YEARS)
  - X (Blue)      : Toggle zoom view (ALL PLANETS <-> INNER SYSTEM)
  - Y (Green)     : Previous planet focus
  - A (Red)       : Next planet focus
  - B (Yellow)    : Snap back to real-time NOW (LIVE 1X)
  - START         : Toggle LIVE 1X <-> CRUISE animation
  - SELECT        : Toggle orbit labels ON / OFF
-}

import Astronomy exposing (BodyPos, PlanetDef)
import Browser
import Browser.Events
import Html exposing (Html)
import Json.Decode as D
import Json.Encode as E
import PlanetView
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
    , ly : Float
    , rx : Float
    , ry : Float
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
    , ly = 0
    , rx = 0
    , ry = 0
    }


type ZoomMode
    = ZoomAll
    | ZoomInner
    | ZoomPlanet


type alias SpeedGear =
    { label : String
    , secPerSec : Float -- simulated seconds per real second at full stick tilt
    , rateUnit : String
    , unitDivisor : Float
    }


speedGears : List SpeedGear
speedGears =
    [ { label = "HOURS", secPerSec = 3600.0 * 24.0, rateUnit = "H/S", unitDivisor = 3600.0 }
    , { label = "DAYS", secPerSec = 86400.0 * 35.0, rateUnit = "D/S", unitDivisor = 86400.0 }
    , { label = "MONTHS", secPerSec = 86400.0 * 365.25, rateUnit = "D/S", unitDivisor = 86400.0 }
    , { label = "YEARS", secPerSec = 86400.0 * 365.25 * 14.0, rateUnit = "Y/S", unitDivisor = 86400.0 * 365.25 }
    ]


gearAt : Int -> SpeedGear
gearAt idx =
    speedGears
        |> List.drop (clamp 0 (List.length speedGears - 1) idx)
        |> List.head
        |> Maybe.withDefault { label = "DAYS", secPerSec = 86400.0 * 35.0, rateUnit = "D/S", unitDivisor = 86400.0 }


type alias Palette =
    { bg : String
    , headerBg : String
    , headerBorder : String
    , panelBg : String
    , panelAlt : String
    , panelBorder : String
    , orbitDim : String
    , orbitHi : String
    , accent : String
    , accentBright : String
    , gold : String
    , green : String
    , textPrimary : String
    , textMuted : String
    , footerBg : String
    }


type alias Model =
    { theme : String
    , animTime : Float
    , liveEpochSec : Float -- real device wall-clock epoch advancing at 1s/s
    , simEpochSec : Float -- displayed orrery epoch (starts == liveEpochSec)
    , isLive : Bool
    , cruisePlaying : Bool
    , gearIdx : Int -- 0=HOURS, 1=DAYS (default), 2=MONTHS, 3=YEARS
    , zoomMode : ZoomMode
    , zoomLerp : Float -- 0.0 = ZoomAll, 1.0 = ZoomInner (smooth transition)
    , focusedIdx : Int -- 0..7 planet index (default 2 = EARTH)
    , showLabels : Bool
    , activeRateSecPerSec : Float -- current scrubbing rate for HUD display
    , dpadHoldSec : Float
    , snapFlash : Float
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
        -- Real current device Unix epoch milliseconds (passed by elmhost.BuildFlags)
        epochMs =
            D.decodeValue (D.field "epochMs" D.float) flagsVal
                |> Result.withDefault 1798053237000.0

        startEpochSec =
            if epochMs > 100000000000.0 then
                epochMs / 1000.0

            else
                1798053237.0

        theme =
            D.decodeValue (D.field "theme" D.string) flagsVal
                |> Result.withDefault "purple"

        model =
            { theme = theme
            , animTime = 0
            , liveEpochSec = startEpochSec
            , simEpochSec = startEpochSec
            , isLive = True
            , cruisePlaying = False
            , gearIdx = 1
            , zoomMode = ZoomAll
            , zoomLerp = 0.0
            , focusedIdx = 2 -- Earth!
            , showLabels = True
            , activeRateSecPerSec = 1.0
            , dpadHoldSec = 0
            , snapFlash = 0
            , pad = emptyPad
            , prevPad = emptyPad
            }
    in
    ( model
    , Cmd.batch
        [ Ports.sprites (E.object [ ( "palette", E.object [] ), ( "sprites", E.list identity [] ) ])
        , Ports.audio audioBank
        , Ports.music "none"
        , emitFrame model []
        ]
    )


audioBank : E.Value
audioBank =
    E.object
        [ ( "sfx"
          , E.object
                [ ( "snap_now"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "triangle" )
                            , ( "notes", E.list E.int [ 72, 79, 84 ] )
                            , ( "gap", E.float 0.045 )
                            , ( "dur", E.float 0.1 )
                            , ( "vol", E.float 0.16 )
                            ]
                        ]
                  )
                , ( "zoom_swoosh"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "sine" )
                            , ( "freq0", E.float 320 )
                            , ( "freq1", E.float 640 )
                            , ( "dur", E.float 0.11 )
                            , ( "vol", E.float 0.14 )
                            ]
                        ]
                  )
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
                    stepFrame dt model

                finalModel =
                    { nextModel | prevPad = nextModel.pad }
            in
            ( finalModel, emitFrame finalModel sfx )


justPressed : (Pad -> Bool) -> Model -> Bool
justPressed getter model =
    getter model.pad && not (getter model.prevPad)


analogResponse : Float -> Float
analogResponse raw =
    let
        deadzone =
            0.14

        mag =
            abs raw
    in
    if mag <= deadzone then
        0

    else
        let
            norm =
                clamp 0 1 ((mag - deadzone) / (1.0 - deadzone))

            curved =
                norm ^ 2.1
        in
        if raw >= 0 then
            curved

        else
            -curved


stepFrame : Float -> Model -> ( Model, List String )
stepFrame dt model0 =
    let
        liveEpoch1 =
            model0.liveEpochSec + dt

        -- Handle discrete button actions
        ( gear1, sfxGear ) =
            if justPressed .r model0 then
                let
                    g =
                        min (List.length speedGears - 1) (model0.gearIdx + 1)
                in
                ( g, [ "ui_tick" ] )

            else if justPressed .l model0 then
                let
                    g =
                        max 0 (model0.gearIdx - 1)
                in
                ( g, [ "ui_tick" ] )

            else
                ( model0.gearIdx, [] )

        focusedPlanet =
            Astronomy.planets
                |> List.drop model0.focusedIdx
                |> List.head

        isFocusedInner =
            focusedPlanet |> Maybe.map .isInner |> Maybe.withDefault True

        ( zoom1, sfxZoom ) =
            if justPressed .x model0 then
                case model0.zoomMode of
                    ZoomAll ->
                        if isFocusedInner then
                            ( ZoomInner, [ "zoom_swoosh" ] )

                        else
                            ( ZoomPlanet, [ "zoom_swoosh" ] )

                    ZoomInner ->
                        ( ZoomPlanet, [ "zoom_swoosh" ] )

                    ZoomPlanet ->
                        ( ZoomAll, [ "zoom_swoosh" ] )

            else
                ( model0.zoomMode, [] )

        -- Auto-pick comfortable gear when entering/leaving Planet Moon View:
        -- HOURS gear makes Earth's rotation & lunar phases silky smooth on the sticks!
        gear2 =
            if zoom1 == ZoomPlanet && model0.zoomMode /= ZoomPlanet then
                0

            else if zoom1 == ZoomAll && model0.zoomMode == ZoomPlanet && gear1 == 0 then
                1

            else
                gear1

        -- Cycle focused planet with A (next) / Y (prev) or D-pad Up / Down
        planetCount =
            List.length Astronomy.planets

        ( focus1, sfxFocus ) =
            if justPressed .a model0 || justPressed .down model0 then
                ( modBy planetCount (model0.focusedIdx + 1), [ "ui_move" ] )

            else if justPressed .y model0 || justPressed .up model0 then
                ( modBy planetCount (model0.focusedIdx + planetCount - 1), [ "ui_move" ] )

            else
                ( model0.focusedIdx, [] )

        ( labels1, sfxLabel ) =
            if justPressed .select model0 then
                ( not model0.showLabels, [ "ui_tick" ] )

            else
                ( model0.showLabels, [] )

        -- Smooth zoom interpolation between ZoomAll (0.0) and ZoomInner (1.0)
        targetZoom =
            case zoom1 of
                ZoomInner ->
                    1.0

                _ ->
                    0.0

        zoomLerp1 =
            model0.zoomLerp + (targetZoom - model0.zoomLerp) * min 1.0 (dt * 9.0)

        -- Snap to real-time NOW on B (Yellow)
        snappingNow =
            justPressed .b model0

        sfxSnap =
            if snappingNow then
                [ "snap_now" ]

            else
                []

        -- Toggle cruise playback on START
        ( cruise1, sfxStart ) =
            if snappingNow then
                ( False, [] )

            else if justPressed .start model0 then
                ( not model0.cruisePlaying, [ "ui_open" ] )

            else
                ( model0.cruisePlaying, [] )

        -- Proportional dual-joystick + D-pad time scrubbing!
        gear =
            gearAt gear2

        lxCurve =
            analogResponse model0.pad.lx

        rxCurve =
            analogResponse model0.pad.rx

        dpadDir =
            if model0.pad.right && not model0.pad.left then
                1.0

            else if model0.pad.left && not model0.pad.right then
                -1.0

            else
                0.0

        nextDpadHold =
            if dpadDir /= 0 then
                min 2.0 (model0.dpadHoldSec + dt)

            else
                0

        dpadFactor =
            if dpadDir == 0 then
                0

            else
                dpadDir * (0.28 + 0.72 * min 1.0 (nextDpadHold / 0.85))

        -- Left stick = fine-to-fast at active gear; Right stick = 8x turbo sweep!
        analogRate =
            (lxCurve * gear.secPerSec) + (rxCurve * gear.secPerSec * 8.0)

        scrubRate =
            if abs analogRate > 1.0 then
                analogRate

            else if abs dpadFactor > 0.01 then
                dpadFactor * gear.secPerSec

            else
                0.0

        isScrubbing =
            abs scrubRate > 1.0

        -- Clamp simulated epoch cleanly within Gregorian 1600..2500 CE
        minEpoch =
            -11676096000.0

        maxEpoch =
            16725225600.0

        timeStep =
            if snappingNow then
                { simEpoch = liveEpoch1, isLive = True, activeRate = 1.0, cruise = False }

            else if isScrubbing then
                { simEpoch = clamp minEpoch maxEpoch (model0.simEpochSec + scrubRate * dt)
                , isLive = False
                , activeRate = scrubRate
                , cruise = False
                }

            else if cruise1 then
                let
                    cruiseRate =
                        gear.secPerSec * 0.45
                in
                { simEpoch = clamp minEpoch maxEpoch (model0.simEpochSec + cruiseRate * dt)
                , isLive = False
                , activeRate = cruiseRate
                , cruise = True
                }

            else if model0.isLive then
                { simEpoch = liveEpoch1, isLive = True, activeRate = 1.0, cruise = False }

            else
                -- Paused in time-travel mode: gently advance 1x real time from the chosen date
                { simEpoch = model0.simEpochSec + dt, isLive = False, activeRate = 1.0, cruise = False }

        snapFlash1 =
            if snappingNow then
                0.55

            else
                max 0 (model0.snapFlash - dt)
    in
    ( { model0
        | animTime = model0.animTime + dt
        , liveEpochSec = liveEpoch1
        , simEpochSec = timeStep.simEpoch
        , isLive = timeStep.isLive
        , cruisePlaying = timeStep.cruise
        , gearIdx = gear2
        , zoomMode = zoom1
        , zoomLerp = zoomLerp1
        , focusedIdx = focus1
        , showLabels = labels1
        , activeRateSecPerSec = timeStep.activeRate
        , dpadHoldSec = nextDpadHold
        , snapFlash = snapFlash1
      }
    , sfxGear ++ sfxZoom ++ sfxFocus ++ sfxLabel ++ sfxSnap ++ sfxStart
    )



-- THEME PALETTES


paletteFor : String -> Palette
paletteFor theme =
    case theme of
        "teal" ->
            { bg = "#040c0f"
            , headerBg = "#081c21"
            , headerBorder = "#1a5e63"
            , panelBg = "#07161a"
            , panelAlt = "#0d262c"
            , panelBorder = "#1b5459"
            , orbitDim = "#153a40"
            , orbitHi = "#2dd4bf"
            , accent = "#2dd4bf"
            , accentBright = "#67f2de"
            , gold = "#ffd147"
            , green = "#54ea74"
            , textPrimary = "#eefdf9"
            , textMuted = "#6fa4a8"
            , footerBg = "#03090c"
            }

        "ruby" ->
            { bg = "#0d0409"
            , headerBg = "#1e0914"
            , headerBorder = "#6e1f3e"
            , panelBg = "#170710"
            , panelAlt = "#260c1b"
            , panelBorder = "#591933"
            , orbitDim = "#331222"
            , orbitHi = "#ff6b94"
            , accent = "#ff5c8a"
            , accentBright = "#ff99b8"
            , gold = "#ffd147"
            , green = "#54ea74"
            , textPrimary = "#fff0f5"
            , textMuted = "#a87287"
            , footerBg = "#080205"
            }

        "stealth" ->
            { bg = "#06080d"
            , headerBg = "#10141f"
            , headerBorder = "#333e54"
            , panelBg = "#0c1018"
            , panelAlt = "#151b29"
            , panelBorder = "#2a3347"
            , orbitDim = "#1d2433"
            , orbitHi = "#7aa2ff"
            , accent = "#6d9cff"
            , accentBright = "#a3c0ff"
            , gold = "#ffd147"
            , green = "#54ea74"
            , textPrimary = "#f2f5fc"
            , textMuted = "#7d8aa6"
            , footerBg = "#04060a"
            }

        "forest" ->
            { bg = "#040d06"
            , headerBg = "#0a1f0e"
            , headerBorder = "#235c2d"
            , panelBg = "#08170b"
            , panelAlt = "#0f2914"
            , panelBorder = "#1e4d26"
            , orbitDim = "#16381c"
            , orbitHi = "#54ea74"
            , accent = "#38d955"
            , accentBright = "#7df292"
            , gold = "#ffd147"
            , green = "#54ea74"
            , textPrimary = "#eefdf0"
            , textMuted = "#70a378"
            , footerBg = "#030804"
            }

        _ ->
            { bg = "#060512"
            , headerBg = "#130d2b"
            , headerBorder = "#4c2c8c"
            , panelBg = "#0e0a21"
            , panelAlt = "#1a123b"
            , panelBorder = "#3e2473"
            , orbitDim = "#231947"
            , orbitHi = "#a259ff"
            , accent = "#a259ff"
            , accentBright = "#cea6ff"
            , gold = "#ffd147"
            , green = "#54ea74"
            , textPrimary = "#f6f2ff"
            , textMuted = "#8f7db8"
            , footerBg = "#04030c"
            }



-- ORBITAL PROJECTION (384x240 CANVAS; VIEWPORT x=0..248, y=19..221, CENTER=(124, 120))


centerX : Float
centerX =
    124.0


centerY : Float
centerY =
    120.0


projectAU : Float -> Float -> Float -> ( Float, Float )
projectAU zoomLerp xAU yAU =
    let
        rAU =
            sqrt (xAU * xAU + yAU * yAU)

        -- ZoomAll (0.0): compressed power law showing all 8 planets cleanly (rMax ~ 96px)
        rAll =
            if rAU <= 0.0001 then
                0

            else
                13.0 + 83.0 * ((rAU / 30.6) ^ 0.43)

        -- ZoomInner (1.0): linear true-scale AU view for Mercury, Venus, Earth+Moon, Mars (1.68 AU -> 94px)
        rInner =
            rAU * 55.0

        rPx =
            rAll * (1.0 - zoomLerp) + rInner * zoomLerp

        scale =
            if rAU <= 0.0001 then
                0

            else
                rPx / rAU
    in
    -- Negate Y so planets orbit counter-clockwise as viewed from North Ecliptic Pole!
    ( centerX + xAU * scale
    , centerY - yAU * scale
    )


inViewport : Float -> Float -> Bool
inViewport x y =
    x >= 4 && x <= 244 && y >= 22 && y <= 218



-- STATIC DETERMINISTIC TWINKLING STARFIELD


stars : List ( Float, Float, Int )
stars =
    let
        gen i s acc =
            if i <= 0 then
                acc

            else
                let
                    s1 =
                        modBy 2147483647 (s * 48271 + 12345)

                    s2 =
                        modBy 2147483647 (s1 * 48271 + 12345)

                    sx =
                        toFloat (4 + modBy 242 s1)

                    sy =
                        toFloat (22 + modBy 194 s2)

                    phase =
                        modBy 7 s2
                in
                gen (i - 1) s2 (( sx, sy, phase ) :: acc)
    in
    gen 52 99173 []



-- RENDERING


emitFrame : Model -> List String -> Cmd Msg
emitFrame model sfx =
    let
        pal =
            paletteFor model.theme

        planetPositions =
            List.map (\p -> ( p, Astronomy.computePlanetPos p model.simEpochSec )) Astronomy.planets

        earthPos =
            planetPositions
                |> List.filter (\( p, _ ) -> p.id == 2)
                |> List.head
                |> Maybe.map Tuple.second
                |> Maybe.withDefault { xAU = 1, yAU = 0, rAU = 1, lonDeg = 0 }

        focusedPair =
            planetPositions
                |> List.drop model.focusedIdx
                |> List.head
                |> Maybe.withDefault
                    ( List.head Astronomy.planets
                        |> Maybe.withDefault
                            { id = 2
                            , name = "EARTH"
                            , shortName = "EAR"
                            , a = 1
                            , e = 0.0167
                            , l0Deg = 100
                            , nDegPerDay = 0.9856
                            , wBarDeg = 102
                            , periodLabel = "365.25 DAYS"
                            , color = "#3B9EFF"
                            , rimColor = "#54EA74"
                            , radiusPx = 4
                            , hasRings = False
                            , isInner = True
                            , fact = "YOU ARE HERE!"
                            , totalMoons = 1
                            , moons = []
                            }
                    , earthPos
                    )

        viewportDraws =
            case model.zoomMode of
                ZoomPlanet ->
                    PlanetView.renderPlanetViewport
                        { panelBg = pal.panelBg
                        , panelAlt = pal.panelAlt
                        , panelBorder = pal.panelBorder
                        , orbitDim = pal.orbitDim
                        , orbitHi = pal.orbitHi
                        , accent = pal.accent
                        , accentBright = pal.accentBright
                        , gold = pal.gold
                        , green = pal.green
                        , textPrimary = pal.textPrimary
                        , textMuted = pal.textMuted
                        }
                        model.simEpochSec
                        model.animTime
                        model.showLabels
                        (Tuple.first focusedPair)
                        earthPos
                        ++ renderTimeStickGauge pal model

                _ ->
                    renderOrbits pal model
                        ++ renderAsteroidBelt model.zoomLerp
                        ++ renderSun model.animTime
                        ++ renderEarthSightline pal model.zoomLerp earthPos focusedPair
                        ++ renderPlanets pal model earthPos planetPositions
                        ++ renderViewportOverlays pal model

        draws =
            [ drawRect 0 0 384 240 pal.bg ]
                ++ renderStars model.animTime
                ++ viewportDraws
                ++ renderSidebar pal model earthPos focusedPair
                ++ renderHeader pal model
                ++ renderFooter pal model
    in
    Ports.frame
        (E.object
            [ ( "draws", E.list identity draws )
            , ( "sfx", E.list E.string sfx )
            , ( "muted", E.bool False )
            ]
        )


renderStars : Float -> List E.Value
renderStars t =
    List.map
        (\( sx, sy, ph ) ->
            let
                tw =
                    sin (t * 2.2 + toFloat ph * 1.3)

                col =
                    if tw > 0.65 then
                        "#C7D4FF"

                    else if tw > 0.0 then
                        "#5C688C"

                    else
                        "#2B324D"
            in
            drawRect sx sy 1 1 col
        )
        stars


renderOrbits : Palette -> Model -> List E.Value
renderOrbits pal model =
    let
        steps =
            40

        drawOrbit p =
            let
                isFocused =
                    p.id == model.focusedIdx

                col =
                    if isFocused then
                        pal.orbitHi

                    else
                        pal.orbitDim

                pts =
                    List.range 0 steps
                        |> List.map
                            (\i ->
                                let
                                    ea =
                                        toFloat i * (2 * pi / toFloat steps)

                                    ( xAU, yAU ) =
                                        Astronomy.orbitSampleAU p ea
                                in
                                projectAU model.zoomLerp xAU yAU
                            )

                segs =
                    List.map2 Tuple.pair pts (List.drop 1 pts)
                        |> List.filterMap
                            (\( ( x1, y1 ), ( x2, y2 ) ) ->
                                if inViewport x1 y1 && inViewport x2 y2 then
                                    Just (drawLine x1 y1 x2 y2 1 col)

                                else
                                    Nothing
                            )
            in
            segs
    in
    List.concatMap drawOrbit Astronomy.planets


renderAsteroidBelt : Float -> List E.Value
renderAsteroidBelt zoomLerp =
    let
        count =
            36
    in
    List.range 0 (count - 1)
        |> List.filterMap
            (\i ->
                let
                    ang =
                        toFloat i * (2 * pi / toFloat count) + 0.13

                    rAU =
                        2.55 + 0.25 * sin (toFloat i * 3.7)

                    ( px, py ) =
                        projectAU zoomLerp (rAU * cos ang) (rAU * sin ang)
                in
                if inViewport px py then
                    Just (drawRect px py 1 1 "#4A455C")

                else
                    Nothing
            )


renderSun : Float -> List E.Value
renderSun t =
    let
        pulse =
            1.0 + sin (t * 3.5) * 0.6
    in
    [ drawAlpha 0.22
    , drawCircle centerX centerY (12.0 + pulse) "#FF9A1F" True
    , drawAlpha 0.45
    , drawCircle centerX centerY (8.5 + pulse * 0.5) "#FFD147" True
    , drawAlpha 1.0
    , drawCircle centerX centerY 5.5 "#FFF3B0" True
    , drawCircle centerX centerY 3.0 "#FFFFFF" True
    ]


renderEarthSightline : Palette -> Float -> BodyPos -> ( PlanetDef, BodyPos ) -> List E.Value
renderEarthSightline pal zoomLerp earthPos ( focused, fPos ) =
    if focused.id == 2 then
        []

    else
        let
            ( ex, ey ) =
                projectAU zoomLerp earthPos.xAU earthPos.yAU

            ( fx, fy ) =
                projectAU zoomLerp fPos.xAU fPos.yAU
        in
        if inViewport ex ey && inViewport fx fy then
            [ drawAlpha 0.4
            , drawLine ex ey fx fy 1 pal.accentBright
            , drawAlpha 1.0
            ]

        else
            []


renderPlanets : Palette -> Model -> BodyPos -> List ( PlanetDef, BodyPos ) -> List E.Value
renderPlanets pal model earthPos positions =
    let
        drawOne ( p, pos ) =
            let
                ( px, py ) =
                    projectAU model.zoomLerp pos.xAU pos.yAU
            in
            if not (inViewport px py) then
                []

            else
                let
                    isFocused =
                        p.id == model.focusedIdx

                    r =
                        if model.zoomLerp > 0.5 && p.isInner then
                            p.radiusPx + 1.0

                        else
                            p.radiusPx

                    ringDraws =
                        if p.hasRings then
                            [ drawLine (px - r - 4) (py + 2) (px + r + 4) (py - 2) 1 "#F7E5A8"
                            , drawLine (px - r - 3) (py + 3) (px + r + 3) (py - 1) 1 "#C7A65C"
                            ]

                        else
                            []

                    moonDraws =
                        if p.id == 2 && model.zoomLerp > 0.35 then
                            let
                                mLon =
                                    Astronomy.computeMoonLonRad model.simEpochSec

                                mx =
                                    px + cos mLon * 9.5

                                my =
                                    py - sin mLon * 9.5
                            in
                            [ drawCircle px py 9.5 "#2C4566" False
                            , drawCircle mx my 1.8 "#DCE2F0" True
                            ]

                        else
                            []

                    reticle =
                        if isFocused then
                            let
                                rr =
                                    r + 4.0 + sin (model.animTime * 6.0) * 1.0
                            in
                            [ drawCircle px py rr pal.gold False ]

                        else
                            []

                    labelDraw =
                        if model.showLabels || isFocused then
                            let
                                col =
                                    if isFocused then
                                        pal.gold

                                    else
                                        pal.textMuted

                                ly =
                                    if py > 204 then
                                        py - r - 9

                                    else
                                        py + r + 3
                            in
                            [ drawText p.shortName px ly col 1 1 ]

                        else
                            []
                in
                ringDraws
                    ++ [ drawCircle px py r p.color True
                       , drawRect (px - r * 0.35) (py - r * 0.35) (max 1 (r * 0.45)) (max 1 (r * 0.45)) p.rimColor
                       ]
                    ++ moonDraws
                    ++ reticle
                    ++ labelDraw

        _ =
            earthPos
    in
    List.concatMap drawOne positions


renderViewportOverlays : Palette -> Model -> List E.Value
renderViewportOverlays pal model =
    let
        zoomBadge =
            case model.zoomMode of
                ZoomAll ->
                    "ALL 8 PLANETS"

                ZoomInner ->
                    "INNER (TRUE AU)"

                ZoomPlanet ->
                    "PLANET MOONS"
    in
    drawText zoomBadge 8 24 pal.accentBright 0 1 :: renderTimeStickGauge pal model


renderTimeStickGauge : Palette -> Model -> List E.Value
renderTimeStickGauge pal model =
    let
        barX =
            8.0

        barY =
            209.0

        barW =
            96.0

        centerBarX =
            barX + barW / 2

        rawStick =
            if abs model.pad.rx > 0.14 then
                model.pad.rx

            else if abs model.pad.lx > 0.14 then
                model.pad.lx

            else if model.pad.right then
                0.7

            else if model.pad.left then
                -0.7

            else
                0.0

        fillW =
            abs rawStick * (barW / 2 - 2)

        fillX =
            if rawStick >= 0 then
                centerBarX

            else
                centerBarX - fillW

        barCol =
            if abs model.pad.rx > 0.14 then
                btnColorA

            else
                pal.gold
    in
    [ drawText "TIME STICK" 8 199 pal.textMuted 0 1
    , drawRect barX barY barW 7 pal.panelBg
    , drawRect barX barY barW 1 pal.panelBorder
    , drawRect barX (barY + 6) barW 1 pal.panelBorder
    , drawRect centerBarX barY 1 7 pal.textMuted
    ]
        ++ (if fillW > 1 then
                [ drawRect fillX (barY + 1) fillW 5 barCol ]

            else
                []
           )


renderSidebar : Palette -> Model -> BodyPos -> ( PlanetDef, BodyPos ) -> List E.Value
renderSidebar pal model earthPos ( focused, fPos ) =
    let
        sx =
            250.0

        sw =
            132.0

        civil =
            Astronomy.civilFromEpochSec model.simEpochSec

        dateStr =
            Astronomy.formatDate civil

        timeStr =
            Astronomy.formatTimeUtc civil

        deltaStr =
            Astronomy.formatDelta (model.simEpochSec - model.liveEpochSec)

        gear =
            gearAt model.gearIdx

        ( modeText, modeBg, modeTxtCol ) =
            if abs model.activeRateSecPerSec > 2.0 then
                let
                    val =
                        model.activeRateSecPerSec / gear.unitDivisor

                    dir =
                        if val >= 0 then
                            "+"

                        else
                            ""

                    label =
                        dir ++ Astronomy.formatFixed1 val ++ " " ++ gear.rateUnit
                in
                ( label, "#3A2708", pal.gold )

            else if model.isLive then
                ( "LIVE REAL-TIME", "#0D3B22", pal.green )

            else
                ( "TIME TRAVEL", "#1E1645", pal.accentBright )

        -- Distance from Earth in AU
        dx =
            fPos.xAU - earthPos.xAU

        dy =
            fPos.yAU - earthPos.yAU

        earthDist =
            sqrt (dx * dx + dy * dy)

        earthDistStr =
            if focused.id == 2 then
                "0.00 AU HOME"

            else
                Astronomy.formatFixed2 earthDist ++ " AU"

        sunDistStr =
            Astronomy.formatFixed2 fPos.rAU ++ " AU"

        lonStr =
            Astronomy.formatFixed1 fPos.lonDeg ++ " DEG"

        snapBorder =
            if model.snapFlash > 0 then
                pal.green

            else
                pal.panelBorder
    in
    [ -- Sidebar backdrop & divider
      drawRect (sx - 2) 19 2 204 pal.panelBorder
    , drawRect sx 19 (sw + 2) 204 pal.panelBg

    -- Epoch / Clock Card
    , drawRect (sx + 4) 23 (sw - 6) 72 pal.panelAlt
    , drawRect (sx + 4) 23 (sw - 6) 1 snapBorder
    , drawRect (sx + 4) 94 (sw - 6) 1 snapBorder
    , drawRect (sx + 7) 26 (sw - 12) 12 modeBg
    , drawText modeText (sx + sw / 2) 29 modeTxtCol 1 1
    , drawText dateStr (sx + sw / 2) 43 pal.gold 1 1
    , drawText timeStr (sx + sw / 2) 55 pal.textPrimary 1 1
    , drawText ("OFFSET: " ++ deltaStr) (sx + sw / 2) 68 pal.accentBright 1 1
    , drawText ("GEAR [L/R]: " ++ gear.label) (sx + sw / 2) 81 pal.textMuted 1 1

    -- Focused Planet Telemetry Card (or Planet Moons / Earth Lunar Status Card in ZoomPlanet)
    ]
        ++ (if model.zoomMode == ZoomPlanet then
                PlanetView.renderPlanetSidebar
                    { panelBg = pal.panelBg
                    , panelAlt = pal.panelAlt
                    , panelBorder = pal.panelBorder
                    , orbitDim = pal.orbitDim
                    , orbitHi = pal.orbitHi
                    , accent = pal.accent
                    , accentBright = pal.accentBright
                    , gold = pal.gold
                    , green = pal.green
                    , textPrimary = pal.textPrimary
                    , textMuted = pal.textMuted
                    }
                    model.simEpochSec
                    sx
                    focused
                    earthPos

            else
                [ drawRect (sx + 4) 100 (sw - 6) 118 pal.panelAlt
                , drawRect (sx + 4) 100 (sw - 6) 1 pal.gold
                , drawRect (sx + 4) 217 (sw - 6) 1 pal.panelBorder
                , drawCircle (sx + 20) 115 (min 7 (focused.radiusPx + 1.5)) focused.color True
                , drawText focused.name (sx + 34) 111 pal.gold 0 1
                , drawText ("SUN:   " ++ sunDistStr) (sx + 10) 131 pal.textPrimary 0 1
                , drawText ("EARTH: " ++ earthDistStr) (sx + 10) 143 pal.accentBright 0 1
                , drawText ("LON:   " ++ lonStr) (sx + 10) 155 pal.textPrimary 0 1
                , drawText ("MOONS: " ++ String.fromInt focused.totalMoons) (sx + 10) 167 pal.textMuted 0 1
                , drawRect (sx + 8) 180 (sw - 14) 1 pal.panelBorder
                , drawText (String.left 20 focused.fact) (sx + sw / 2) 187 pal.gold 1 1
                ]
           )
        ++ drawButtonCap (round sx + 12) 202 "Y" btnColorY
        ++ drawButtonCap (round sx + 26) 202 "A" btnColorA
        ++ [ drawText "PLANET" (sx + 42) 203 pal.textMuted 0 1 ]


renderHeader : Palette -> Model -> List E.Value
renderHeader pal model =
    let
        statusDot =
            if model.isLive then
                pal.green

            else
                pal.gold

        rightHint =
            if model.cruisePlaying then
                "[START] PAUSE"

            else
                "[START] CRUISE"
    in
    [ drawRect 0 0 384 18 pal.headerBg
    , drawRect 0 18 384 1 pal.headerBorder
    , drawCircle 10 9 3 statusDot True
    , drawText "SOLAR SYSTEM" 18 6 pal.gold 0 1
    , drawText "REAL-TIME ORRERY" 120 6 pal.accentBright 0 1
    , drawText rightHint 378 6 pal.textMuted 2 1
    ]


renderFooter : Palette -> Model -> List E.Value
renderFooter pal model =
    let
        focusedInner =
            Astronomy.planets
                |> List.drop model.focusedIdx
                |> List.head
                |> Maybe.map .isInner
                |> Maybe.withDefault True

        xLabel =
            case model.zoomMode of
                ZoomPlanet ->
                    "SOLAR"

                ZoomInner ->
                    "MOONS"

                ZoomAll ->
                    if focusedInner then
                        "ZOOM "

                    else
                        "MOONS"
    in
    [ drawRect 0 223 384 17 pal.footerBg
    , drawRect 0 223 384 1 pal.panelBorder
    , drawText "STICKS:TIME" 6 229 pal.gold 0 1
    ]
        ++ drawButtonCap 76 227 "X" btnColorX
        ++ [ drawText xLabel 89 229 pal.textMuted 0 1 ]
        ++ drawButtonCap 122 227 "B" btnColorB
        ++ [ drawText "NOW" 135 229 pal.textMuted 0 1 ]
        ++ drawButtonCap 158 227 "Y" btnColorY
        ++ drawButtonCap 170 227 "A" btnColorA
        ++ [ drawText "PLANET  [L/R]SPD  [SEL]LBL" 184 229 pal.textMuted 0 1 ]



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
                |> andMap (floatField "ly")
                |> andMap (floatField "rx")
                |> andMap (floatField "ry")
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
