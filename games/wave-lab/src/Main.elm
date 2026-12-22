module Main exposing (main)

{-| Wave Lab — Constructive & Destructive Audio Waveform Interference Lab
for the GAYMBOIII handheld (Anbernic RG35XX Pro) on the shared elm-canvas-v1 pipeline.

Features:
  - Live dual-oscillator audio driven in real time over Ports.audio (SynthLab).
  - 3 stacked real-time oscilloscope charts: WAVE 1, WAVE 2, and WAVE 3 (ADD / SUB).
  - Selectable waveform shapes (SINE, TRI, SQUARE, SAW), frequency (80..880 Hz),
    Wave 2 phase offset (0..345 deg), and Summator (+) / Subtractor (-) aggregator.
  - 5 curated interactive presets (Constructive, Destructive, Beats 3Hz, Subtractor,
    Octave Saw) plus instant mute, sync, and ADD/SUB toggle on color-coded ABXY caps.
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



-- TYPES


type Waveform
    = Sine
    | Triangle
    | Square
    | Saw


type AggOp
    = Add
    | Sub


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
    }


type alias Theme =
    { bg : String
    , headerBg : String
    , headerLine : String
    , panelBg : String
    , panelBorder : String
    , rowBg : String
    , rowSelBg : String
    , rowSelBorder : String
    , accent : String
    , textMuted : String
    , gridLine : String
    , zeroLine : String
    }


type alias Preset =
    { name : String
    , wave1 : Waveform
    , freq1 : Int
    , wave2 : Waveform
    , freq2 : Int
    , phase2 : Int
    , op : AggOp
    }


type alias Model =
    { theme : Theme
    , wave1 : Waveform
    , freq1 : Int
    , wave2 : Waveform
    , freq2 : Int
    , phase2 : Int
    , op : AggOp
    , soundOn : Bool
    , selectedRow : Int
    , presetIdx : Int
    , customEdited : Bool
    , simTime : Float
    , holdDir : Int
    , holdTimer : Float
    , holdCount : Int
    , pad : Pad
    , prevPad : Pad
    }


type Msg
    = Tick Float
    | Gamepads D.Value



-- PRESETS & CONSTANTS


presets : List Preset
presets =
    [ { name = "CONSTRUCTIVE"
      , wave1 = Sine
      , freq1 = 220
      , wave2 = Sine
      , freq2 = 220
      , phase2 = 0
      , op = Add
      }
    , { name = "DESTRUCTIVE"
      , wave1 = Sine
      , freq1 = 220
      , wave2 = Sine
      , freq2 = 220
      , phase2 = 180
      , op = Add
      }
    , { name = "BEATS 3HZ"
      , wave1 = Sine
      , freq1 = 220
      , wave2 = Sine
      , freq2 = 223
      , phase2 = 0
      , op = Add
      }
    , { name = "SUBTRACTOR"
      , wave1 = Square
      , freq1 = 220
      , wave2 = Sine
      , freq2 = 220
      , phase2 = 0
      , op = Sub
      }
    , { name = "OCTAVE SAW"
      , wave1 = Saw
      , freq1 = 220
      , wave2 = Triangle
      , freq2 = 440
      , phase2 = 0
      , op = Add
      }
    ]


minFreq : Int
minFreq =
    80


maxFreq : Int
maxFreq =
    880


numRows : Int
numRows =
    6



-- THEME PALETTES


themeForName : String -> Theme
themeForName raw =
    case String.toLower (String.trim raw) of
        "ruby" ->
            { bg = "#1A070B"
            , headerBg = "#270A10"
            , headerLine = "#5D1B29"
            , panelBg = "#120508"
            , panelBorder = "#4C1824"
            , rowBg = "#230B11"
            , rowSelBg = "#3E1420"
            , rowSelBorder = "#FF6E8A"
            , accent = "#FF6E8A"
            , textMuted = "#B0828D"
            , gridLine = "#260E15"
            , zeroLine = "#4D202C"
            }

        "teal" ->
            { bg = "#041611"
            , headerBg = "#07221A"
            , headerLine = "#13523F"
            , panelBg = "#03100C"
            , panelBorder = "#124938"
            , rowBg = "#08241C"
            , rowSelBg = "#104032"
            , rowSelBorder = "#44E6B4"
            , accent = "#44E6B4"
            , textMuted = "#77B5A2"
            , gridLine = "#0B2C22"
            , zeroLine = "#1A5241"
            }

        "forest" ->
            { bg = "#042312"
            , headerBg = "#073019"
            , headerLine = "#1A663A"
            , panelBg = "#031A0D"
            , panelBorder = "#165A32"
            , rowBg = "#082E18"
            , rowSelBg = "#104C28"
            , rowSelBorder = "#4CE084"
            , accent = "#5EE48A"
            , textMuted = "#68AC80"
            , gridLine = "#0A361C"
            , zeroLine = "#1A6238"
            }

        "stealth" ->
            { bg = "#0B0C0F"
            , headerBg = "#14161C"
            , headerLine = "#313644"
            , panelBg = "#08090C"
            , panelBorder = "#2B2F3B"
            , rowBg = "#15171E"
            , rowSelBg = "#252936"
            , rowSelBorder = "#A0A8BE"
            , accent = "#C7D0E4"
            , textMuted = "#8A92A6"
            , gridLine = "#181B23"
            , zeroLine = "#33394A"
            }

        _ ->
            { bg = "#0E091A"
            , headerBg = "#18102C"
            , headerLine = "#463075"
            , panelBg = "#090612"
            , panelBorder = "#3A2763"
            , rowBg = "#17102B"
            , rowSelBg = "#2D1E52"
            , rowSelBorder = "#B088FF"
            , accent = "#B088FF"
            , textMuted = "#9C8DBB"
            , gridLine = "#1B1233"
            , zeroLine = "#3E2D68"
            }



-- INIT


init : D.Value -> ( Model, Cmd Msg )
init flags =
    let
        themeName =
            D.decodeValue (D.field "theme" D.string) flags
                |> Result.withDefault "purple"

        first =
            getPreset 0

        model =
            { theme = themeForName themeName
            , wave1 = first.wave1
            , freq1 = first.freq1
            , wave2 = first.wave2
            , freq2 = first.freq2
            , phase2 = first.phase2
            , op = first.op
            , soundOn = True
            , selectedRow = 0
            , presetIdx = 0
            , customEdited = False
            , simTime = 0
            , holdDir = 0
            , holdTimer = 0
            , holdCount = 0
            , pad = emptyPad
            , prevPad = emptyPad
            }
    in
    ( model
    , Cmd.batch
        [ Ports.sprites (E.object [])
        , Ports.music "none"
        , sendSynthLab model
        , Ports.frame (encodeFrame model [])
        ]
    )



-- UPDATE


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ Browser.Events.onAnimationFrameDelta Tick
        , Ports.gamepads Gamepads
        ]


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Gamepads val ->
            let
                p =
                    decodePad val
            in
            ( { model | pad = p }, Cmd.none )

        Tick rawDtMs ->
            let
                dt =
                    clamp 0.001 0.05 (rawDtMs / 1000.0)

                justPressed get =
                    get model.pad && not (get model.prevPad)

                ( m1, sfx1, audioChanged1 ) =
                    handleNavigation justPressed model

                ( m2, sfx2, audioChanged2 ) =
                    handleAdjustments dt justPressed m1

                ( m3, sfx3, audioChanged3 ) =
                    handleActionButtons justPressed m2

                nextModel =
                    { m3
                        | simTime = m3.simTime + dt
                        , prevPad = model.pad
                    }

                allSfx =
                    sfx1 ++ sfx2 ++ sfx3

                cmds =
                    if audioChanged1 || audioChanged2 || audioChanged3 then
                        [ sendSynthLab nextModel
                        , Ports.frame (encodeFrame nextModel allSfx)
                        ]

                    else
                        [ Ports.frame (encodeFrame nextModel allSfx) ]
            in
            ( nextModel, Cmd.batch cmds )


handleNavigation : ((Pad -> Bool) -> Bool) -> Model -> ( Model, List String, Bool )
handleNavigation justPressed model =
    if justPressed .up then
        ( { model
            | selectedRow = modBy numRows (model.selectedRow - 1)
            , holdDir = 0
            , holdTimer = 0
            , holdCount = 0
          }
        , [ "ui_move" ]
        , False
        )

    else if justPressed .down then
        ( { model
            | selectedRow = modBy numRows (model.selectedRow + 1)
            , holdDir = 0
            , holdTimer = 0
            , holdCount = 0
          }
        , [ "ui_move" ]
        , False
        )

    else
        ( model, [], False )


handleAdjustments : Float -> ((Pad -> Bool) -> Bool) -> Model -> ( Model, List String, Bool )
handleAdjustments dt justPressed model =
    let
        -- L / R shoulder buttons perform coarse jumps on Freq (50 Hz) and Phase (45 deg).
        shoulderDir =
            if justPressed .r then
                1

            else if justPressed .l then
                -1

            else
                0
    in
    if shoulderDir /= 0 then
        let
            ( updated, changed ) =
                applyRowDelta model.selectedRow shoulderDir True model
        in
        if changed then
            ( { updated | customEdited = True }, [ "ui_tick" ], True )

        else
            ( model, [], False )

    else
        let
            dir =
                if model.pad.right && not model.pad.left then
                    1

                else if model.pad.left && not model.pad.right then
                    -1

                else
                    0

            tapLeft =
                justPressed .left

            tapRight =
                justPressed .right
        in
        if tapLeft || tapRight then
            let
                tapDir =
                    if tapRight then
                        1

                    else
                        -1

                ( updated, changed ) =
                    applyRowDelta model.selectedRow tapDir False model

                next =
                    { updated
                        | holdDir = tapDir
                        , holdTimer = 0.28
                        , holdCount = 0
                        , customEdited =
                            if changed then
                                True

                            else
                                updated.customEdited
                    }
            in
            if changed then
                ( next, [ "ui_tick" ], True )

            else
                ( next, [], False )

        else if dir /= 0 && dir == model.holdDir && isRepeatableRow model.selectedRow then
            let
                rem =
                    model.holdTimer - dt
            in
            if rem <= 0 then
                let
                    nextCount =
                        model.holdCount + 1

                    coarse =
                        nextCount >= 8

                    ( updated, changed ) =
                        applyRowDelta model.selectedRow dir coarse model

                    interval =
                        if coarse then
                            0.055

                        else
                            0.085

                    next =
                        { updated
                            | holdTimer = interval
                            , holdCount = nextCount
                            , customEdited =
                                if changed then
                                    True

                                else
                                    updated.customEdited
                        }
                in
                ( next, [], changed )

            else
                ( { model | holdTimer = rem }, [], False )

        else if dir == 0 then
            ( { model | holdDir = 0, holdTimer = 0, holdCount = 0 }, [], False )

        else
            ( model, [], False )


isRepeatableRow : Int -> Bool
isRepeatableRow row =
    row == 1 || row == 3 || row == 4


applyRowDelta : Int -> Int -> Bool -> Model -> ( Model, Bool )
applyRowDelta row dir coarse model =
    case row of
        0 ->
            ( { model | wave1 = stepWaveform dir model.wave1 }, True )

        1 ->
            let
                step =
                    if coarse then
                        10

                    else
                        2

                nf =
                    clamp minFreq maxFreq (model.freq1 + dir * step)
            in
            ( { model | freq1 = nf }, nf /= model.freq1 )

        2 ->
            ( { model | wave2 = stepWaveform dir model.wave2 }, True )

        3 ->
            let
                step =
                    if coarse then
                        10

                    else
                        2

                nf =
                    clamp minFreq maxFreq (model.freq2 + dir * step)
            in
            ( { model | freq2 = nf }, nf /= model.freq2 )

        4 ->
            let
                step =
                    if coarse then
                        45

                    else
                        15

                np =
                    modBy 360 (model.phase2 + dir * step)
            in
            ( { model | phase2 = np }, np /= model.phase2 )

        _ ->
            ( { model | op = toggleOp model.op }, True )


handleActionButtons : ((Pad -> Bool) -> Bool) -> Model -> ( Model, List String, Bool )
handleActionButtons justPressed model =
    if justPressed .a then
        let
            nextOn =
                not model.soundOn

            cue =
                if nextOn then
                    "ui_open"

                else
                    "ui_back"
        in
        ( { model | soundOn = nextOn }, [ cue ], True )

    else if justPressed .x then
        let
            nextIdx =
                modBy (List.length presets) (model.presetIdx + 1)

            p =
                getPreset nextIdx
        in
        ( { model
            | presetIdx = nextIdx
            , wave1 = p.wave1
            , freq1 = p.freq1
            , wave2 = p.wave2
            , freq2 = p.freq2
            , phase2 = p.phase2
            , op = p.op
            , soundOn = True
            , customEdited = False
          }
        , [ "select" ]
        , True
        )

    else if justPressed .b then
        -- SYNC Wave 2 frequency & phase to Wave 1 for instant constructive/destructive tests.
        ( { model
            | freq2 = model.freq1
            , phase2 = 0
            , customEdited = True
          }
        , [ "ui_open" ]
        , True
        )

    else if justPressed .y then
        -- Quick toggle between ADD (+) summator and SUB (-) subtractor.
        ( { model
            | op = toggleOp model.op
            , customEdited = True
          }
        , [ "ui_tick" ]
        , True
        )

    else
        ( model, [], False )



-- WAVEFORM & PRESET HELPERS


getPreset : Int -> Preset
getPreset idx =
    presets
        |> List.drop (modBy (max 1 (List.length presets)) idx)
        |> List.head
        |> Maybe.withDefault
            { name = "CONSTRUCTIVE"
            , wave1 = Sine
            , freq1 = 220
            , wave2 = Sine
            , freq2 = 220
            , phase2 = 0
            , op = Add
            }


stepWaveform : Int -> Waveform -> Waveform
stepWaveform dir w =
    let
        idx =
            case w of
                Sine ->
                    0

                Triangle ->
                    1

                Square ->
                    2

                Saw ->
                    3
    in
    case modBy 4 (idx + dir) of
        0 ->
            Sine

        1 ->
            Triangle

        2 ->
            Square

        _ ->
            Saw


waveformLabel : Waveform -> String
waveformLabel w =
    case w of
        Sine ->
            "SINE"

        Triangle ->
            "TRI"

        Square ->
            "SQUARE"

        Saw ->
            "SAW"


waveformWire : Waveform -> String
waveformWire w =
    case w of
        Sine ->
            "sine"

        Triangle ->
            "triangle"

        Square ->
            "square"

        Saw ->
            "saw"


toggleOp : AggOp -> AggOp
toggleOp op =
    case op of
        Add ->
            Sub

        Sub ->
            Add


opWire : AggOp -> String
opWire op =
    case op of
        Add ->
            "add"

        Sub ->
            "sub"


evalWave : Waveform -> Float -> Float
evalWave w rawPhase =
    let
        p =
            rawPhase - toFloat (floor rawPhase)
    in
    case w of
        Sine ->
            sin (p * 2.0 * pi)

        Triangle ->
            if p < 0.25 then
                4.0 * p

            else if p < 0.75 then
                2.0 - 4.0 * p

            else
                4.0 * p - 4.0

        Saw ->
            if p < 0.5 then
                2.0 * p

            else
                2.0 * p - 2.0

        Square ->
            if p < 0.5 then
                1.0

            else
                -1.0


combineSamples : AggOp -> Float -> Float -> Float
combineSamples op s1 s2 =
    case op of
        Add ->
            0.5 * (s1 + s2)

        Sub ->
            0.5 * (s1 - s2)


sendSynthLab : Model -> Cmd Msg
sendSynthLab model =
    Ports.audio
        (E.object
            [ ( "synth_lab"
              , E.object
                    [ ( "enabled", E.bool model.soundOn )
                    , ( "wave1", E.string (waveformWire model.wave1) )
                    , ( "freq1", E.float (toFloat model.freq1) )
                    , ( "wave2", E.string (waveformWire model.wave2) )
                    , ( "freq2", E.float (toFloat model.freq2) )
                    , ( "phase2", E.float (toFloat model.phase2) )
                    , ( "op", E.string (opWire model.op) )
                    , ( "gain", E.float 0.34 )
                    ]
              )
            ]
        )



-- RENDERING (384 x 240)


encodeFrame : Model -> List String -> E.Value
encodeFrame model sfx =
    let
        t =
            model.theme

        -- Compute waveform points across 76 segments (3px spacing across 228px plot).
        samples =
            computeScopeSamples model

        peak3 =
            List.foldl (\pt acc -> max acc (abs pt.y3)) 0.0 samples

        peakPct =
            round (min 1.0 peak3 * 100.0)

        ( badgeText, badgeBg, badgeFg ) =
            interferenceBadge model peak3

        draws =
            [ -- Full background
              cmdRect 0 0 384 240 t.bg

            -- Top header bar (y=0..21)
            , cmdRect 0 0 384 21 t.headerBg
            , cmdRect 0 21 384 1 t.headerLine
            , cmdText "WAVE LAB" 8 7 "#FFFFFF" 0 1

            -- Live interference status badge (centered over charts)
            , cmdRect 76 4 122 14 badgeBg
            , cmdText badgeText 137 7 badgeFg 1 1

            -- Live audio status pill (top right)
            , cmdRect 296 3 82 15 (if model.soundOn then "#103A24" else "#38151C")
            , cmdCircle 305 10 3 (if model.soundOn then "#42F59B" else "#FF5656") True
            , cmdText
                (if model.soundOn then
                    "LIVE AUDIO"

                 else
                    "MUTED"
                )
                343
                7
                (if model.soundOn then
                    "#D6FFE9"

                 else
                    "#FFB8C0"
                )
                1
                1
            ]
                ++ drawBoxOutline 76 4 122 14 badgeFg
                ++ drawBoxOutline 296 3 82 15 (if model.soundOn then "#42F59B" else "#FF6B7B")
                ++ renderScopeChart t
                    { x = 6
                    , y = 24
                    , w = 238
                    , h = 60
                    , title = "WAVE 1"
                    , titleCol = "#3EE8FF"
                    , meta = waveformLabel model.wave1 ++ " " ++ String.fromInt model.freq1 ++ "HZ"
                    , traceCol = "#3EE8FF"
                    , pick = .y1
                    , cancelled = False
                    }
                    samples
                ++ renderScopeChart t
                    { x = 6
                    , y = 88
                    , w = 238
                    , h = 60
                    , title = "WAVE 2"
                    , titleCol = "#FFD24C"
                    , meta =
                        waveformLabel model.wave2
                            ++ " "
                            ++ String.fromInt model.freq2
                            ++ "HZ "
                            ++ String.fromInt model.phase2
                            ++ "D"
                    , traceCol = "#FFD24C"
                    , pick = .y2
                    , cancelled = False
                    }
                    samples
                ++ renderScopeChart t
                    { x = 6
                    , y = 152
                    , w = 238
                    , h = 62
                    , title =
                        case model.op of
                            Add ->
                                "W3 = W1 + W2"

                            Sub ->
                                "W3 = W1 - W2"
                    , titleCol =
                        if peak3 < 0.03 then
                            "#FF6B7B"

                        else
                            "#42F59B"
                    , meta = "AMP " ++ String.fromInt peakPct ++ "%"
                    , traceCol =
                        if peak3 < 0.03 then
                            "#FF6B7B"

                        else
                            "#42F59B"
                    , pick = .y3
                    , cancelled = peak3 < 0.03
                    }
                    samples
                ++ renderControlRack model
                ++ renderFooter t
    in
    E.object
        [ ( "draws", E.list identity draws )
        , ( "sfx", E.list E.string sfx )
        , ( "muted", E.bool False )
        ]


type alias ScopeSample =
    { idx : Int
    , y1 : Float
    , y2 : Float
    , y3 : Float
    }


computeScopeSamples : Model -> List ScopeSample
computeScopeSamples model =
    let
        numPts =
            77

        -- 2.5 cycles at 220 Hz across the 228px oscilloscope screen.
        windowSec =
            2.5 / 220.0

        f1 =
            toFloat model.freq1

        f2 =
            toFloat model.freq2

        df =
            f2 - f1

        phaseOff =
            toFloat model.phase2 / 360.0

        -- Exact 1:1 acoustic beat animation for small detuning (<= 12 Hz),
        -- gentle readable phase glide for larger intervals so high ratios never strobe.
        driftCycles =
            if df == 0 then
                0.0

            else if abs df <= 12.0 then
                df * model.simTime

            else if df > 0 then
                0.45 * model.simTime

            else
                -0.45 * model.simTime

        sampleAt i =
            let
                u =
                    toFloat i / toFloat (numPts - 1)

                tSec =
                    u * windowSec

                p1 =
                    f1 * tSec

                p2 =
                    f2 * tSec + phaseOff + driftCycles

                v1 =
                    evalWave model.wave1 p1

                v2 =
                    evalWave model.wave2 p2

                v3 =
                    combineSamples model.op v1 v2
            in
            { idx = i, y1 = v1, y2 = v2, y3 = v3 }
    in
    List.map sampleAt (List.range 0 (numPts - 1))


interferenceBadge : Model -> Float -> ( String, String, String )
interferenceBadge model peak3 =
    let
        df =
            abs (model.freq1 - model.freq2)
    in
    if peak3 < 0.03 then
        ( "DESTRUCTIVE!", "#3C121B", "#FF6B7B" )

    else if df == 0 && model.wave1 == model.wave2 && peak3 >= 0.92 then
        ( "CONSTRUCTIVE", "#0D3522", "#42F59B" )

    else if df > 0 && df <= 20 then
        ( "BEATS " ++ String.fromInt df ++ " HZ", "#38280B", "#FFD24C" )

    else if model.freq2 == model.freq1 * 2 || model.freq1 == model.freq2 * 2 then
        ( "OCTAVE MIX", "#0E2D3D", "#3EE8FF" )

    else if model.op == Sub then
        ( "SUBTRACT MIX", "#2C183D", "#D69CFF" )

    else
        ( "HARMONIC MIX", "#142B3D", "#78D8FF" )


type alias ChartSpec =
    { x : Int
    , y : Int
    , w : Int
    , h : Int
    , title : String
    , titleCol : String
    , meta : String
    , traceCol : String
    , pick : ScopeSample -> Float
    , cancelled : Bool
    }


renderScopeChart : Theme -> ChartSpec -> List ScopeSample -> List E.Value
renderScopeChart t spec samples =
    let
        plotX =
            spec.x + 5

        plotW =
            spec.w - 10

        plotTop =
            spec.y + 13

        plotH =
            spec.h - 16

        midY =
            plotTop + plotH // 2

        amp =
            toFloat (plotH // 2 - 3)

        stepX =
            toFloat plotW / toFloat (max 1 (List.length samples - 1))

        gridLines =
            [ -- Vertical quarter divisions
              cmdRect (plotX + plotW // 4) plotTop 1 plotH t.gridLine
            , cmdRect (plotX + plotW // 2) plotTop 1 plotH t.gridLine
            , cmdRect (plotX + (plotW * 3) // 4) plotTop 1 plotH t.gridLine

            -- Subtle +50% and -50% reference lines
            , cmdRect plotX (midY - round (amp * 0.5)) plotW 1 t.gridLine
            , cmdRect plotX (midY + round (amp * 0.5)) plotW 1 t.gridLine

            -- Center zero axis
            , cmdRect plotX midY plotW 1 t.zeroLine
            ]

        pts =
            List.map
                (\s ->
                    ( plotX + round (toFloat s.idx * stepX)
                    , midY - round (spec.pick s * amp)
                    )
                )
                samples

        traceLines =
            buildPolyline spec.traceCol 2 pts

        cancelBanner =
            if spec.cancelled then
                [ cmdRect (plotX + 48) (midY - 8) 132 15 "#2A0B12"
                , cmdText "CANCELLED (0%)" (plotX + 114) (midY - 4) "#FF9EA9" 1 1
                ]
                    ++ drawBoxOutline (plotX + 48) (midY - 8) 132 15 "#FF6B7B"

            else
                []
    in
    [ cmdRect spec.x spec.y spec.w spec.h t.panelBg
    , cmdRect (spec.x + 1) (spec.y + 1) (spec.w - 2) 11 t.headerBg
    , cmdText spec.title (spec.x + 6) (spec.y + 3) spec.titleCol 0 1
    , cmdText spec.meta (spec.x + spec.w - 6) (spec.y + 3) "#D7DCE6" 2 1
    ]
        ++ drawBoxOutline spec.x spec.y spec.w spec.h t.panelBorder
        ++ gridLines
        ++ traceLines
        ++ cancelBanner


buildPolyline : String -> Int -> List ( Int, Int ) -> List E.Value
buildPolyline col width pts =
    case pts of
        p1 :: p2 :: rest ->
            cmdLine (Tuple.first p1) (Tuple.second p1) (Tuple.first p2) (Tuple.second p2) width col
                :: buildPolyline col width (p2 :: rest)

        _ ->
            []


type alias RackRow =
    { idx : Int
    , label : String
    , val : String
    , dotCol : String
    }


renderControlRack : Model -> List E.Value
renderControlRack model =
    let
        t =
            model.theme

        rx =
            250

        rw =
            128

        rows : List RackRow
        rows =
            [ { idx = 0, label = "W1 WAVE", val = waveformLabel model.wave1, dotCol = "#3EE8FF" }
            , { idx = 1, label = "W1 FREQ", val = String.fromInt model.freq1 ++ " HZ", dotCol = "#3EE8FF" }
            , { idx = 2, label = "W2 WAVE", val = waveformLabel model.wave2, dotCol = "#FFD24C" }
            , { idx = 3, label = "W2 FREQ", val = String.fromInt model.freq2 ++ " HZ", dotCol = "#FFD24C" }
            , { idx = 4, label = "W2 PHASE", val = String.fromInt model.phase2 ++ " DEG", dotCol = "#FFD24C" }
            , { idx = 5
              , label = "WAVE 3 OP"
              , val =
                    case model.op of
                        Add ->
                            "ADD (+)"

                        Sub ->
                            "SUB (-)"
              , dotCol = "#42F59B"
              }
            ]

        renderRow row =
            let
                ry =
                    24 + row.idx * 28

                rh =
                    25

                sel =
                    row.idx == model.selectedRow

                bg =
                    if sel then
                        t.rowSelBg

                    else
                        t.rowBg

                border =
                    if sel then
                        t.rowSelBorder

                    else
                        t.panelBorder

                valStr =
                    if sel then
                        "< " ++ row.val ++ " >"

                    else
                        row.val

                valCol =
                    if sel then
                        "#FFFFFF"

                    else
                        "#D8DEEA"
            in
            [ cmdRect rx ry rw rh bg
            , cmdRect (rx + 1) (ry + 1) 3 (rh - 2) row.dotCol
            , cmdText row.label (rx + 8) (ry + 3) t.textMuted 0 1
            , cmdText valStr (rx + rw // 2 + 2) (ry + 14) valCol 1 1
            ]
                ++ drawBoxOutline rx ry rw rh border

        presetTitle =
            if model.customEdited then
                "CUSTOM MIX"

            else
                (getPreset model.presetIdx).name

        presetBox =
            [ cmdRect rx 193 rw 21 t.panelBg
            , cmdText "DEMO" (rx + 6) 196 t.textMuted 0 1
            , cmdText presetTitle (rx + rw - 6) 196 t.accent 2 1
            , cmdText "L/R FAST TUNE" (rx + rw // 2) 205 t.textMuted 1 1
            ]
                ++ drawBoxOutline rx 193 rw 21 t.panelBorder
    in
    List.concatMap renderRow rows ++ presetBox


renderFooter : Theme -> List E.Value
renderFooter t =
    [ cmdRect 0 217 384 23 t.headerBg
    , cmdRect 0 217 384 1 t.headerLine
    ]
        ++ drawBtnPrompt 10 223 "A" "#FF5656" "MUTE"
        ++ drawBtnPrompt 68 223 "X" "#60A2FF" "DEMO"
        ++ drawBtnPrompt 126 223 "B" "#FFE044" "SYNC"
        ++ drawBtnPrompt 184 223 "Y" "#54EA74" "ADD/SUB"
        ++ [ cmdText "D-PAD TUNE" 374 225 t.textMuted 2 1 ]


drawBtnPrompt : Int -> Int -> String -> String -> String -> List E.Value
drawBtnPrompt x y letter letterCol label =
    [ cmdRect x y 11 11 "#111319"
    , cmdText letter (x + 6) (y + 2) letterCol 1 1
    , cmdText label (x + 14) (y + 2) "#DDE2EE" 0 1
    ]
        ++ drawBoxOutline x y 11 11 "#4E5569"



-- DRAW PRIMITIVES (elm-canvas-v1)


cmdRect : Int -> Int -> Int -> Int -> String -> E.Value
cmdRect x y w h col =
    E.list identity
        [ E.string "r"
        , E.int x
        , E.int y
        , E.int w
        , E.int h
        , E.string col
        ]


drawBoxOutline : Int -> Int -> Int -> Int -> String -> List E.Value
drawBoxOutline x y w h col =
    [ cmdRect x y w 1 col
    , cmdRect x (y + h - 1) w 1 col
    , cmdRect x y 1 h col
    , cmdRect (x + w - 1) y 1 h col
    ]


cmdLine : Int -> Int -> Int -> Int -> Int -> String -> E.Value
cmdLine x1 y1 x2 y2 w col =
    E.list identity
        [ E.string "l"
        , E.int x1
        , E.int y1
        , E.int x2
        , E.int y2
        , E.int w
        , E.string col
        ]


cmdCircle : Int -> Int -> Int -> String -> Bool -> E.Value
cmdCircle x y r col filled =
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


cmdText : String -> Int -> Int -> String -> Int -> Int -> E.Value
cmdText str x y col anchor scale =
    E.list identity
        [ E.string "t"
        , E.string str
        , E.int x
        , E.int y
        , E.string col
        , E.int anchor
        , E.int scale
        ]



-- GAMEPAD DECODER


decodePad : D.Value -> Pad
decodePad val =
    let
        padDecoder =
            D.map8
                (\l r u d a b x y ->
                    { left = l
                    , right = r
                    , up = u
                    , down = d
                    , a = a
                    , b = b
                    , x = x
                    , y = y
                    , l = False
                    , r = False
                    , start = False
                    , select = False
                    }
                )
                (boolField "left")
                (boolField "right")
                (boolField "up")
                (boolField "down")
                (boolField "a")
                (boolField "b")
                (boolField "x")
                (boolField "y")
                |> D.andThen
                    (\p ->
                        D.map4
                            (\lb rb st sl ->
                                { p | l = lb, r = rb, start = st, select = sl }
                            )
                            (boolField "l")
                            (boolField "r")
                            (boolField "start")
                            (boolField "select")
                    )
    in
    D.decodeValue (D.index 0 padDecoder) val
        |> Result.withDefault emptyPad


boolField : String -> D.Decoder Bool
boolField name =
    D.oneOf [ D.field name D.bool, D.succeed False ]



-- VIEW (unused by elm-canvas-v1 headless host)


view : Model -> Html Msg
view _ =
    Html.text ""
