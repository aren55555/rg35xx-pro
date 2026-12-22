module Main exposing (main)

{-| GAYMBOIII Times Table — a 10x10 multiplication grid game built on elm-canvas-v1.

  - Row 1 (1..10) and Column 1 (1..10) are prefilled.
  - The remaining 81 cells (2x2 through 10x10) are presented in shuffled random order.
  - Players spin 2- or 3-digit place-value wheels (Up/Down digit, Left/Right place, A check, B zero).
  - X toggles optional upbeat chiptune music.
-}

import Browser
import Browser.Events
import Dict exposing (Dict)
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


type alias Pad =
    { left : Bool
    , right : Bool
    , up : Bool
    , down : Bool
    , a : Bool
    , b : Bool
    , x : Bool
    , y : Bool
    , start : Bool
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
    , start = False
    }


type alias Palette =
    { bg : String
    , headerBg : String
    , headerRule : String
    , panelBg : String
    , panelBorder : String
    , cellEmpty : String
    , cellHeader : String
    , cellHeaderHi : String
    , cellCross : String
    , cellSolved : String
    , cellSolvedText : String
    , cellActiveBg : String
    , cellActiveBdr : String
    , wheelBg : String
    , wheelSelBg : String
    , wheelSelBdr : String
    , textPrimary : String
    , textMuted : String
    , accent : String
    }


type FeedbackKind
    = FeedbackNone
    | FeedbackGood String
    | FeedbackWrong String


type Phase
    = Playing
    | Victory


type alias Model =
    { phase : Phase
    , rng : Int
    , theme : String
    , queue : List ( Int, Int )
    , current : ( Int, Int )
    , solved : Dict ( Int, Int ) Int
    , lastSolved : Maybe ( Int, Int )
    , lastSolvedTimer : Float
    , digits : ( Int, Int, Int ) -- (hundreds, tens, ones)
    , cursor : Int -- 0 = leftmost visible wheel
    , streak : Int
    , bestStreak : Int
    , attempts : Int
    , correct : Int
    , cellMisses : Int
    , elapsedSec : Float
    , feedback : FeedbackKind
    , feedbackTimer : Float
    , shakeTimer : Float
    , pulseTime : Float
    , musicOn : Bool
    , pad : Pad
    , prevPad : Pad
    , repeatDir : Int -- -1 down, +1 up, 0 none
    , repeatTimer : Float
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
                |> Result.withDefault 1337
                |> (\s ->
                        if s <= 0 then
                            1337

                        else
                            s
                   )

        theme =
            D.decodeValue (D.field "theme" D.string) flagsVal
                |> Result.withDefault "purple"

        model =
            startNewTable seed theme False
    in
    ( model
    , Cmd.batch
        [ Ports.sprites (E.object [ ( "palette", E.object [] ), ( "sprites", E.list identity [] ) ])
        , Ports.music "none"
        , emitFrame model []
        ]
    )


startNewTable : Int -> String -> Bool -> Model
startNewTable seed theme musicOn =
    let
        allCells =
            List.range 2 10
                |> List.concatMap
                    (\r ->
                        List.range 2 10
                            |> List.map (\c -> ( r, c ))
                    )

        ( shuffled, nextSeed ) =
            shuffleList seed allCells

        ( firstCell, rest ) =
            case shuffled of
                h :: t ->
                    ( h, t )

                [] ->
                    ( ( 2, 2 ), [] )
    in
    { phase = Playing
    , rng = nextSeed
    , theme = theme
    , queue = rest
    , current = firstCell
    , solved = Dict.empty
    , lastSolved = Nothing
    , lastSolvedTimer = 0
    , digits = ( 0, 0, 0 )
    , cursor = 0
    , streak = 0
    , bestStreak = 0
    , attempts = 0
    , correct = 0
    , cellMisses = 0
    , elapsedSec = 0
    , feedback = FeedbackNone
    , feedbackTimer = 0
    , shakeTimer = 0
    , pulseTime = 0
    , musicOn = musicOn
    , pad = emptyPad
    , prevPad = emptyPad
    , repeatDir = 0
    , repeatTimer = 0
    }



-- PRNG & SHUFFLE (Pure Elm LCG)


nextRand : Int -> ( Int, Int )
nextRand s =
    let
        -- Park-Miller / Lehmer-friendly LCG staying well inside 53-bit JS integer precision
        n =
            modBy 2147483647 (s * 48271 + 12345)
    in
    ( n, max 1 n )


shuffleList : Int -> List a -> ( List a, Int )
shuffleList seed items =
    let
        -- Warm up the LCG so even small seeds (e.g. 1, 42) produce uniform random shuffles.
        warmSeed =
            seed
                |> nextRand
                |> Tuple.second
                |> nextRand
                |> Tuple.second
                |> nextRand
                |> Tuple.second
                |> nextRand
                |> Tuple.second

        step item ( acc, s ) =
            let
                ( r, s2 ) =
                    nextRand s
            in
            ( ( r, item ) :: acc, s2 )

        ( tagged, finalSeed ) =
            List.foldl step ( [], warmSeed ) items
    in
    ( tagged
        |> List.sortBy Tuple.first
        |> List.map Tuple.second
    , finalSeed
    )



-- SUBSCRIPTIONS & VIEW


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ Browser.Events.onAnimationFrameDelta Frame
        , Ports.gamepads Gamepads
        ]


view : Model -> Html Msg
view _ =
    Html.text ""



-- UPDATE


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Gamepads val ->
            let
                pad0 =
                    D.decodeValue (D.index 0 padDecoder) val
                        |> Result.withDefault model.pad
            in
            ( { model | pad = pad0 }, Cmd.none )

        Frame rawDtMs ->
            let
                dt =
                    clamp 0.001 0.05 (rawDtMs / 1000)

                ( nextModel, sfx, musicCmd ) =
                    stepGame dt model
            in
            ( nextModel
            , Cmd.batch
                [ emitFrame nextModel sfx
                , musicCmd
                ]
            )


padDecoder : D.Decoder Pad
padDecoder =
    D.map8
        (\l r u d a b x y ->
            \st ->
                { left = l
                , right = r
                , up = u
                , down = d
                , a = a
                , b = b
                , x = x
                , y = y
                , start = st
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
        |> D.andThen (\f -> D.map f (boolField "start"))


boolField : String -> D.Decoder Bool
boolField name =
    D.oneOf [ D.field name D.bool, D.succeed False ]


stepGame : Float -> Model -> ( Model, List String, Cmd Msg )
stepGame dt m0 =
    let
        p =
            m0.pad

        prev =
            m0.prevPad

        -- Ignore face-button aliases (e.g. simulator legacy A->Up / B,X,Y->Down) so pressing A/B/X
        -- never spins the active digit wheel on the same frame as Check / Zero / Sound toggle.
        dpadUp =
            p.up && not p.a

        prevDpadUp =
            prev.up && not prev.a

        dpadDown =
            p.down && not p.b && not p.x && not p.y

        prevDpadDown =
            prev.down && not prev.b && not prev.x && not prev.y

        upEdge =
            dpadUp && not prevDpadUp

        downEdge =
            dpadDown && not prevDpadDown

        leftEdge =
            p.left && not prev.left

        rightEdge =
            p.right && not prev.right

        aEdge =
            (p.a && not prev.a) || (p.start && not prev.start)

        bEdge =
            p.b && not prev.b

        xEdge =
            p.x && not prev.x

        -- Toggle background music with X (Blue)
        ( musicOn, musicCmd0, sfxMusic ) =
            if xEdge then
                let
                    nextOn =
                        not m0.musicOn

                    track =
                        if not nextOn then
                            "none"

                        else if m0.phase == Victory then
                            "win"

                        else
                            "hub"
                in
                ( nextOn, Ports.music track, [ "ui_tick" ] )

            else
                ( m0.musicOn, Cmd.none, [] )

        m1 =
            { m0
                | pulseTime = m0.pulseTime + dt
                , feedbackTimer = max 0 (m0.feedbackTimer - dt)
                , shakeTimer = max 0 (m0.shakeTimer - dt)
                , lastSolvedTimer = max 0 (m0.lastSolvedTimer - dt)
                , feedback =
                    if m0.feedbackTimer - dt <= 0 then
                        FeedbackNone

                    else
                        m0.feedback
                , musicOn = musicOn
                , prevPad = p
            }
    in
    case m1.phase of
        Victory ->
            if aEdge then
                let
                    fresh =
                        startNewTable (m1.rng + 7919) m1.theme m1.musicOn

                    freshMusic =
                        if m1.musicOn then
                            Ports.music "hub"

                        else
                            Ports.music "none"
                in
                ( { fresh | prevPad = p, pad = p }
                , sfxMusic ++ [ "ui_launch" ]
                , Cmd.batch [ musicCmd0, freshMusic ]
                )

            else
                ( m1, sfxMusic, musicCmd0 )

        Playing ->
            let
                mTime =
                    { m1 | elapsedSec = m1.elapsedSec + dt }

                places =
                    digitCountFor mTime.current

                -- Handle Up/Down hold-repeat for fast wheel spinning
                ( spinDelta, nextRepDir, nextRepTimer ) =
                    if upEdge then
                        ( 1, 1, 0.3 )

                    else if downEdge then
                        ( -1, -1, 0.3 )

                    else if dpadUp && mTime.repeatDir == 1 then
                        if mTime.repeatTimer - dt <= 0 then
                            ( 1, 1, 0.11 )

                        else
                            ( 0, 1, mTime.repeatTimer - dt )

                    else if dpadDown && mTime.repeatDir == -1 then
                        if mTime.repeatTimer - dt <= 0 then
                            ( -1, -1, 0.11 )

                        else
                            ( 0, -1, mTime.repeatTimer - dt )

                    else
                        ( 0, 0, 0 )

                mCur =
                    let
                        c0 =
                            clamp 0 (places - 1) mTime.cursor
                    in
                    if leftEdge then
                        { mTime | cursor = modBy places (c0 - 1 + places) }

                    else if rightEdge then
                        { mTime | cursor = modBy places (c0 + 1) }

                    else
                        { mTime | cursor = c0 }

                sfxNav =
                    if leftEdge || rightEdge then
                        [ "ui_tick" ]

                    else
                        []

                ( mDigits, sfxSpin ) =
                    if spinDelta /= 0 then
                        ( { mCur
                            | digits = spinDigit places mCur.cursor spinDelta mCur.digits
                            , repeatDir = nextRepDir
                            , repeatTimer = nextRepTimer
                          }
                        , [ "ui_move" ]
                        )

                    else if bEdge then
                        ( { mCur
                            | digits = zeroDigit places mCur.cursor mCur.digits
                            , repeatDir = 0
                            , repeatTimer = 0
                          }
                        , [ "ui_back" ]
                        )

                    else
                        ( { mCur | repeatDir = nextRepDir, repeatTimer = nextRepTimer }, [] )
            in
            if aEdge then
                let
                    ( mSub, sfxSub, cmdSub ) =
                        submitAnswer mDigits
                in
                ( mSub
                , sfxMusic ++ sfxNav ++ sfxSpin ++ sfxSub
                , Cmd.batch [ musicCmd0, cmdSub ]
                )

            else
                ( mDigits
                , sfxMusic ++ sfxNav ++ sfxSpin
                , musicCmd0
                )


digitCountFor : ( Int, Int ) -> Int
digitCountFor ( r, c ) =
    if r * c >= 100 then
        3

    else
        2


wheelValue : Int -> ( Int, Int, Int ) -> Int
wheelValue places ( h, t, o ) =
    if places == 3 then
        h * 100 + t * 10 + o

    else
        t * 10 + o


spinDigit : Int -> Int -> Int -> ( Int, Int, Int ) -> ( Int, Int, Int )
spinDigit places cursor delta ( h, t, o ) =
    let
        bump d =
            modBy 10 (d + delta + 10)
    in
    if places == 3 then
        case cursor of
            0 ->
                ( bump h, t, o )

            1 ->
                ( h, bump t, o )

            _ ->
                ( h, t, bump o )

    else
        case cursor of
            0 ->
                ( 0, bump t, o )

            _ ->
                ( 0, t, bump o )


zeroDigit : Int -> Int -> ( Int, Int, Int ) -> ( Int, Int, Int )
zeroDigit places cursor ( h, t, o ) =
    if places == 3 then
        case cursor of
            0 ->
                ( 0, t, o )

            1 ->
                ( h, 0, o )

            _ ->
                ( h, t, 0 )

    else
        case cursor of
            0 ->
                ( 0, 0, o )

            _ ->
                ( 0, t, 0 )


submitAnswer : Model -> ( Model, List String, Cmd Msg )
submitAnswer m =
    let
        ( r, c ) =
            m.current

        expected =
            r * c

        places =
            digitCountFor m.current

        guess =
            wheelValue places m.digits
    in
    if guess == expected then
        let
            newSolved =
                Dict.insert m.current expected m.solved

            newStreak =
                m.streak + 1

            newBest =
                max m.bestStreak newStreak

            sfx =
                if List.isEmpty m.queue then
                    [ "clear" ]

                else if modBy 5 newStreak == 0 then
                    [ "diamond" ]

                else
                    [ "coin" ]

            msgText =
                if modBy 10 newStreak == 0 then
                    "SUPER " ++ String.fromInt newStreak ++ "X!"

                else if modBy 5 newStreak == 0 then
                    "STREAK " ++ String.fromInt newStreak ++ "!"

                else
                    "NICE!"
        in
        case m.queue of
            nextCell :: rest ->
                ( { m
                    | solved = newSolved
                    , lastSolved = Just m.current
                    , lastSolvedTimer = 0.85
                    , current = nextCell
                    , queue = rest
                    , digits = ( 0, 0, 0 )
                    , cursor = 0
                    , streak = newStreak
                    , bestStreak = newBest
                    , attempts = m.attempts + 1
                    , correct = m.correct + 1
                    , cellMisses = 0
                    , feedback = FeedbackGood msgText
                    , feedbackTimer = 0.95
                    , shakeTimer = 0
                  }
                , sfx
                , Cmd.none
                )

            [] ->
                ( { m
                    | phase = Victory
                    , solved = newSolved
                    , lastSolved = Just m.current
                    , lastSolvedTimer = 1.2
                    , streak = newStreak
                    , bestStreak = newBest
                    , attempts = m.attempts + 1
                    , correct = m.correct + 1
                    , cellMisses = 0
                    , feedback = FeedbackGood "ALL 81 SOLVED!"
                    , feedbackTimer = 2.0
                  }
                , sfx
                , if m.musicOn then
                    Ports.music "win"

                  else
                    Cmd.none
                )

    else
        let
            misses =
                m.cellMisses + 1

            hintText =
                if misses >= 2 then
                    let
                        low =
                            (expected // 10) * 10
                    in
                    "HINT: " ++ String.fromInt low ++ "-" ++ String.fromInt (low + 9)

                else if guess < expected then
                    "TRY HIGHER!"

                else
                    "TRY LOWER!"
        in
        ( { m
            | streak = 0
            , attempts = m.attempts + 1
            , cellMisses = misses
            , feedback = FeedbackWrong hintText
            , feedbackTimer = 1.4
            , shakeTimer = 0.25
          }
        , [ "ui_locked" ]
        , Cmd.none
        )



-- RENDERING (384 x 240)


paletteFor : String -> Palette
paletteFor theme =
    case theme of
        "ruby" ->
            { bg = "#140509"
            , headerBg = "#2E0A12"
            , headerRule = "#DA2E50"
            , panelBg = "#1F070E"
            , panelBorder = "#C62848"
            , cellEmpty = "#280B13"
            , cellHeader = "#4A1220"
            , cellHeaderHi = "#D82B4F"
            , cellCross = "#39101C"
            , cellSolved = "#174234"
            , cellSolvedText = "#94F5C6"
            , cellActiveBg = "#6E1832"
            , cellActiveBdr = "#FF8FA6"
            , wheelBg = "#18060B"
            , wheelSelBg = "#5E1428"
            , wheelSelBdr = "#FFA4B8"
            , textPrimary = "#FFF4F6"
            , textMuted = "#C27C8E"
            , accent = "#FF6B8A"
            }

        "teal" ->
            { bg = "#041611"
            , headerBg = "#062A1F"
            , headerRule = "#1ACE9A"
            , panelBg = "#061F18"
            , panelBorder = "#1A8C6A"
            , cellEmpty = "#09271E"
            , cellHeader = "#0D4535"
            , cellHeaderHi = "#149E76"
            , cellCross = "#0B362A"
            , cellSolved = "#124E3E"
            , cellSolvedText = "#A4FFE0"
            , cellActiveBg = "#0E624A"
            , cellActiveBdr = "#7CFAD4"
            , wheelBg = "#041813"
            , wheelSelBg = "#0D5844"
            , wheelSelBdr = "#8CFCE0"
            , textPrimary = "#ECFFF8"
            , textMuted = "#66B89D"
            , accent = "#4AF0BE"
            }

        "forest" ->
            { bg = "#042312"
            , headerBg = "#073019"
            , headerRule = "#26BA62"
            , panelBg = "#062A16"
            , panelBorder = "#1A6E3C"
            , cellEmpty = "#09361D"
            , cellHeader = "#104E2A"
            , cellHeaderHi = "#1C8448"
            , cellCross = "#0D4424"
            , cellSolved = "#186438"
            , cellSolvedText = "#B0FBC8"
            , cellActiveBg = "#147A3E"
            , cellActiveBdr = "#86F4AE"
            , wheelBg = "#042312"
            , wheelSelBg = "#126E38"
            , wheelSelBdr = "#96F8BA"
            , textPrimary = "#EEFCF3"
            , textMuted = "#68AC80"
            , accent = "#5EE48A"
            }

        "stealth" ->
            { bg = "#08090B"
            , headerBg = "#13151A"
            , headerRule = "#7C8292"
            , panelBg = "#0F1115"
            , panelBorder = "#565B68"
            , cellEmpty = "#16181E"
            , cellHeader = "#262932"
            , cellHeaderHi = "#565C6B"
            , cellCross = "#1E2028"
            , cellSolved = "#18382A"
            , cellSolvedText = "#9CF2C4"
            , cellActiveBg = "#323642"
            , cellActiveBdr = "#D8DCE8"
            , wheelBg = "#0B0C10"
            , wheelSelBg = "#2C303A"
            , wheelSelBdr = "#E2E6F2"
            , textPrimary = "#F6F8FC"
            , textMuted = "#8A90A0"
            , accent = "#C6CCD8"
            }

        _ ->
            { bg = "#0C071A"
            , headerBg = "#190E36"
            , headerRule = "#7642E0"
            , panelBg = "#140B2C"
            , panelBorder = "#683CC2"
            , cellEmpty = "#1B103A"
            , cellHeader = "#301B64"
            , cellHeaderHi = "#6C34D6"
            , cellCross = "#261550"
            , cellSolved = "#174238"
            , cellSolvedText = "#9CF5CE"
            , cellActiveBg = "#4E24A4"
            , cellActiveBdr = "#D6B6FF"
            , wheelBg = "#100824"
            , wheelSelBg = "#441E92"
            , wheelSelBdr = "#DFC4FF"
            , textPrimary = "#F4EEFF"
            , textMuted = "#967EC8"
            , accent = "#BA90FF"
            }


emitFrame : Model -> List String -> Cmd Msg
emitFrame m sfx =
    let
        pal =
            paletteFor m.theme

        draws =
            List.concat
                [ [ rect 0 0 384 240 pal.bg ]
                , drawTopBar m pal
                , drawGrid m pal
                , drawRightPanel m pal
                ]
    in
    Ports.frame
        (E.object
            [ ( "draws", E.list identity draws )
            , ( "sfx", E.list E.string sfx )
            , ( "muted", E.bool False )
            ]
        )


drawTopBar : Model -> Palette -> List E.Value
drawTopBar m pal =
    let
        solvedCount =
            Dict.size m.solved

        progStr =
            String.fromInt solvedCount ++ "/81"

        streakStr =
            "STREAK " ++ String.fromInt m.streak

        streakCol =
            if m.streak >= 5 then
                "#FFE044"

            else if m.streak >= 3 then
                "#94F5C6"

            else
                pal.textMuted

        musicStr =
            if m.musicOn then
                "SND ON"

            else
                "SND OFF"
    in
    [ rect 0 0 384 20 pal.headerBg
    , rect 0 20 384 1 pal.headerRule
    , text "TIMES TABLE" 8 7 pal.textPrimary 0 1
    , text progStr 126 7 pal.accent 0 1
    , text streakStr 194 7 streakCol 0 1
    ]
        ++ drawButtonCap 318 6 "X" "#60A2FF"
        ++ [ text musicStr 332 7 pal.textMuted 0 1 ]


drawGrid : Model -> Palette -> List E.Value
drawGrid m pal =
    let
        gridX =
            7

        gridY =
            24

        cellW =
            22

        cellH =
            20

        stepX =
            23

        stepY =
            21

        ( curR, curC ) =
            m.current

        pulse =
            0.5 + 0.5 * sin (m.pulseTime * 6.5)

        drawCell r c =
            let
                x =
                    gridX + (c - 1) * stepX

                y =
                    gridY + (r - 1) * stepY

                cx =
                    x + cellW // 2

                ty =
                    y + 7

                isHeader =
                    r == 1 || c == 1

                isActive =
                    m.phase == Playing && r == curR && c == curC

                isCross =
                    m.phase == Playing && not isActive && (r == curR || c == curC)

                isJustSolved =
                    m.lastSolved == Just ( r, c ) && m.lastSolvedTimer > 0

                solvedVal =
                    Dict.get ( r, c ) m.solved
            in
            if isHeader then
                let
                    isHi =
                        m.phase == Playing && ((r == 1 && c == curC) || (c == 1 && r == curR))

                    bg =
                        if isHi then
                            pal.cellHeaderHi

                        else
                            pal.cellHeader

                    fg =
                        if isHi then
                            "#FFE044"

                        else
                            pal.textPrimary

                    label =
                        String.fromInt (r * c)
                in
                [ rect x y cellW cellH bg
                , text label cx ty fg 1 1
                ]

            else if isActive then
                let
                    bdr =
                        if pulse > 0.5 then
                            "#FFE044"

                        else
                            pal.cellActiveBdr
                in
                [ rect x y cellW cellH bdr
                , rect (x + 1) (y + 1) (cellW - 2) (cellH - 2) pal.cellActiveBg
                , text "?" cx ty "#FFE044" 1 1
                ]

            else
                case solvedVal of
                    Just val ->
                        let
                            bg =
                                if isJustSolved then
                                    "#28865E"

                                else
                                    pal.cellSolved

                            fg =
                                if isJustSolved then
                                    "#FFFFFF"

                                else
                                    pal.cellSolvedText
                        in
                        [ rect x y cellW cellH bg
                        , text (String.fromInt val) cx ty fg 1 1
                        ]

                    Nothing ->
                        let
                            bg =
                                if isCross then
                                    pal.cellCross

                                else
                                    pal.cellEmpty
                        in
                        [ rect x y cellW cellH bg ]
    in
    List.range 1 10
        |> List.concatMap
            (\r ->
                List.range 1 10
                    |> List.concatMap (\c -> drawCell r c)
            )


drawRightPanel : Model -> Palette -> List E.Value
drawRightPanel m pal =
    let
        px =
            243

        py =
            24

        pw =
            134

        ph =
            209

        centerX =
            px + pw // 2
    in
    [ rect px py pw ph pal.panelBorder
    , rect (px + 1) (py + 1) (pw - 2) (ph - 2) pal.panelBg
    ]
        ++ (case m.phase of
                Victory ->
                    drawVictoryPanel m pal px py pw centerX

                Playing ->
                    drawInputPanel m pal px py pw centerX
           )


drawInputPanel : Model -> Palette -> Int -> Int -> Int -> Int -> List E.Value
drawInputPanel m pal px py pw centerX =
    let
        ( r, c ) =
            m.current

        places =
            digitCountFor m.current

        ( h, t, o ) =
            m.digits

        shakeX =
            if m.shakeTimer > 0 then
                round (sin (m.shakeTimer * 58) * 3)

            else
                0

        eqText =
            String.fromInt r ++ " X " ++ String.fromInt c

        wheelValues =
            if places == 3 then
                [ ( 0, h, "100" ), ( 1, t, "10" ), ( 2, o, "1" ) ]

            else
                [ ( 0, t, "10" ), ( 1, o, "1" ) ]

        wheelW =
            if places == 3 then
                34

            else
                44

        wheelH =
            40

        gap =
            if places == 3 then
                6

            else
                10

        totalW =
            places * wheelW + (places - 1) * gap

        startX =
            centerX - totalW // 2 + shakeX

        wheelY =
            82

        drawWheel ( idx, val, placeLabel ) =
            let
                wx =
                    startX + idx * (wheelW + gap)

                wcx =
                    wx + wheelW // 2

                sel =
                    idx == m.cursor

                bdr =
                    if m.shakeTimer > 0 then
                        "#FF5656"

                    else if sel then
                        pal.wheelSelBdr

                    else
                        pal.panelBorder

                bg =
                    if sel then
                        pal.wheelSelBg

                    else
                        pal.wheelBg

                digitCol =
                    if sel then
                        "#FFFFFF"

                    else
                        pal.textPrimary

                arrows =
                    if sel then
                        [ text "^" wcx (wheelY - 10) "#FFE044" 1 1
                        , text "v" wcx (wheelY + wheelH + 3) "#FFE044" 1 1
                        ]

                    else
                        []
            in
            [ rect wx wheelY wheelW wheelH bdr
            , rect (wx + 1) (wheelY + 1) (wheelW - 2) (wheelH - 2) bg
            , text (String.fromInt val) wcx (wheelY + 10) digitCol 1 3
            , text placeLabel wcx (wheelY + wheelH + 14) pal.textMuted 1 1
            ]
                ++ arrows

        feedbackDraw =
            case m.feedback of
                FeedbackGood s ->
                    [ text s centerX 150 "#94F5C6" 1 1 ]

                FeedbackWrong s ->
                    [ text s centerX 150 "#FF6E7A" 1 1 ]

                FeedbackNone ->
                    [ text "SPIN WHEELS" centerX 150 pal.textMuted 1 1 ]
    in
    [ text "SOLVE" centerX (py + 9) pal.textMuted 1 1
    , text eqText centerX (py + 22) "#FFE044" 1 2
    , rect (px + 12) (py + 42) (pw - 24) 1 pal.panelBorder
    ]
        ++ List.concatMap drawWheel wheelValues
        ++ feedbackDraw
        ++ [ rect (px + 10) 164 (pw - 20) 1 pal.panelBorder
           , text "[^ v] DIGIT" centerX 172 pal.textMuted 1 1
           , text "[< >] PLACE" centerX 184 pal.textMuted 1 1
           ]
        ++ drawButtonCap (px + 16) 199 "A" "#FF5656"
        ++ [ text "CHECK" (px + 31) 200 pal.textPrimary 0 1 ]
        ++ drawButtonCap (px + 78) 199 "B" "#FFE044"
        ++ [ text "ZERO" (px + 93) 200 pal.textPrimary 0 1 ]
        ++ drawButtonCap (px + 38) 216 "M" "#EAECEF"
        ++ [ text "OS MENU" (px + 53) 217 pal.textMuted 0 1 ]


drawVictoryPanel : Model -> Palette -> Int -> Int -> Int -> Int -> List E.Value
drawVictoryPanel m pal px py pw centerX =
    let
        acc =
            if m.attempts > 0 then
                round (toFloat m.correct * 100 / toFloat m.attempts)

            else
                100

        mins =
            floor m.elapsedSec // 60

        secs =
            modBy 60 (floor m.elapsedSec)

        secPad =
            if secs < 10 then
                "0" ++ String.fromInt secs

            else
                String.fromInt secs

        timeStr =
            String.fromInt mins ++ ":" ++ secPad
    in
    [ text "TABLE" centerX (py + 18) "#FFE044" 1 2
    , text "COMPLETE!" centerX (py + 38) "#94F5C6" 1 2
    , rect (px + 12) (py + 62) (pw - 24) 1 pal.panelBorder
    , text "ACCURACY" centerX (py + 76) pal.textMuted 1 1
    , text (String.fromInt acc ++ "%") centerX (py + 88) pal.textPrimary 1 2
    , text "BEST STREAK" centerX (py + 114) pal.textMuted 1 1
    , text (String.fromInt m.bestStreak) centerX (py + 126) "#FFE044" 1 2
    , text ("TIME " ++ timeStr) centerX (py + 152) pal.accent 1 1
    , rect (px + 12) (py + 170) (pw - 24) 1 pal.panelBorder
    ]
        ++ drawButtonCap (px + 20) (py + 184) "A" "#FF5656"
        ++ [ text "PLAY AGAIN" (px + 35) (py + 185) pal.textPrimary 0 1 ]



-- DRAW HELPERS


drawButtonCap : Int -> Int -> String -> String -> List E.Value
drawButtonCap x y ch col =
    [ rect (x + 1) y 9 9 "#5E6270"
    , rect x (y + 1) 11 7 "#5E6270"
    , rect (x + 1) (y + 1) 9 7 "#121318"
    , text ch (x + 3) (y + 1) col 0 1
    ]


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


text : String -> Int -> Int -> String -> Int -> Int -> E.Value
text s x y col anchor scale =
    E.list identity
        [ E.string "t"
        , E.string s
        , E.int x
        , E.int y
        , E.string col
        , E.int anchor
        , E.int scale
        ]
