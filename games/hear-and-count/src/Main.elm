module Main exposing (main)

{-| GAYMBOIII Hear & Count — a spoken-number listening game (0..100 inclusive)
with configurable 2-4 choices, range presets, and round length.

Controls:
  - Setup Screen:
      UP / DOWN     : Move between CHOICES (2-4), RANGE (0-10..0-100), ROUND, START
      LEFT / RIGHT  : Adjust selected setting
      A / START     : Start game (or cycle setting on rows 0..2 with LEFT/RIGHT, START anytime)
      X             : Play a sample spoken number ("forty-five") to test volume
  - Playing:
      D-PAD         : Select among the 2, 3, or 4 number cards
      A             : Pick highlighted number
      X / Y         : Hear the spoken number again
      B             : Return to Setup screen to reconfigure choices/range
  - Summary:
      A / START     : Play another round with same settings
      B             : Back to Setup screen
-}

import Browser
import Browser.Events
import Html exposing (Html)
import Json.Decode as D
import Json.Encode as E
import Ports
import Set exposing (Set)
import VoiceAtlas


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


type Phase
    = Setup
    | Playing
    | Summary


type RangePreset
    = Range10
    | Range20
    | Range50
    | Range100


type RoundPreset
    = Round10
    | Round20
    | RoundEndless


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
    , panelBg : String
    , panelAlt : String
    , panelBorder : String
    , cardBg : String
    , cardSelBg : String
    , cardSelBorder : String
    , cardWrongBg : String
    , cardRightBg : String
    , accent : String
    , accentBright : String
    , gold : String
    , green : String
    , red : String
    , textPrimary : String
    , textMuted : String
    , footerBg : String
    }


type alias Model =
    { phase : Phase
    , theme : String
    , rng : Int
    , time : Float

    -- Configurable settings
    , choiceCount : Int -- 2, 3, or 4
    , rangePreset : RangePreset
    , roundPreset : RoundPreset
    , setupCursor : Int -- 0=choices, 1=range, 2=round, 3=start

    -- Current question state
    , target : Int
    , prevTarget : Int
    , options : List Int
    , cursor : Int
    , wrongPicks : Set Int
    , missedCurrent : Bool
    , revealTimer : Float -- > 0 when correct answer is celebrating before next question
    , autoReplayTimer : Float -- > 0 to auto-replay spoken number after a wrong guess
    , shakeTimer : Float
    , speakAnimTimer : Float -- pulses speaker soundwaves while voice plays

    -- Round progress & stats
    , questionNum : Int
    , correctFirstTry : Int
    , totalSolved : Int
    , streak : Int
    , bestStreak : Int
    , missedNumbers : List Int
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
                |> Result.withDefault 4500
                |> (\s ->
                        if s <= 0 then
                            4500

                        else
                            s
                   )

        theme =
            D.decodeValue (D.field "theme" D.string) flagsVal
                |> Result.withDefault "purple"

        model =
            { phase = Setup
            , theme = theme
            , rng = warmRng seed
            , time = 0
            , choiceCount = 3
            , rangePreset = Range100
            , roundPreset = Round10
            , setupCursor = 3
            , target = 45
            , prevTarget = -1
            , options = [ 45, 54, 14 ]
            , cursor = 0
            , wrongPicks = Set.empty
            , missedCurrent = False
            , revealTimer = 0
            , autoReplayTimer = 0
            , shakeTimer = 0
            , speakAnimTimer = 0
            , questionNum = 1
            , correctFirstTry = 0
            , totalSolved = 0
            , streak = 0
            , bestStreak = 0
            , missedNumbers = []
            , sparks = []
            , pad = emptyPad
            , prevPad = emptyPad
            }
    in
    ( model
    , Cmd.batch
        [ Ports.sprites spriteSheet
        , Ports.audio VoiceAtlas.audioBank
        , Ports.music "none"
        , emitFrame model []
        ]
    )



-- PRNG & HELPERS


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


warmRng : Int -> Int
warmRng s =
    s
        |> nextRand
        |> Tuple.second
        |> nextRand
        |> Tuple.second
        |> nextRand
        |> Tuple.second


shuffleList : Int -> List a -> ( List a, Int )
shuffleList seed items =
    let
        step item ( acc, r ) =
            let
                ( k, r2 ) =
                    nextRand r
            in
            ( ( k, item ) :: acc, r2 )

        ( tagged, rFinal ) =
            List.foldl step ( [], seed ) items
    in
    ( tagged |> List.sortBy Tuple.first |> List.map Tuple.second, rFinal )


rangeMax : RangePreset -> Int
rangeMax preset =
    case preset of
        Range10 ->
            10

        Range20 ->
            20

        Range50 ->
            50

        Range100 ->
            100


rangeLabel : RangePreset -> String
rangeLabel preset =
    case preset of
        Range10 ->
            "0 - 10"

        Range20 ->
            "0 - 20"

        Range50 ->
            "0 - 50"

        Range100 ->
            "0 - 100"


cycleRange : Int -> RangePreset -> RangePreset
cycleRange dir preset =
    case ( preset, dir > 0 ) of
        ( Range10, True ) ->
            Range20

        ( Range20, True ) ->
            Range50

        ( Range50, True ) ->
            Range100

        ( Range100, True ) ->
            Range10

        ( Range10, False ) ->
            Range100

        ( Range20, False ) ->
            Range10

        ( Range50, False ) ->
            Range20

        ( Range100, False ) ->
            Range50


roundGoal : RoundPreset -> Maybe Int
roundGoal preset =
    case preset of
        Round10 ->
            Just 10

        Round20 ->
            Just 20

        RoundEndless ->
            Nothing


roundLabel : RoundPreset -> String
roundLabel preset =
    case preset of
        Round10 ->
            "10 QUESTIONS"

        Round20 ->
            "20 QUESTIONS"

        RoundEndless ->
            "ENDLESS"


cycleRound : Int -> RoundPreset -> RoundPreset
cycleRound dir preset =
    case ( preset, dir > 0 ) of
        ( Round10, True ) ->
            Round20

        ( Round20, True ) ->
            RoundEndless

        ( RoundEndless, True ) ->
            Round10

        ( Round10, False ) ->
            RoundEndless

        ( Round20, False ) ->
            Round10

        ( RoundEndless, False ) ->
            Round20



-- QUESTION GENERATOR (0..100 INCLUSIVE, SMART CONFUSABLE DISTRACTORS)


generateQuestion : Int -> RangePreset -> Int -> Int -> ( Int, List Int, Int )
generateQuestion choiceCount preset prevTarget rng0 =
    let
        hi =
            rangeMax preset

        -- Pick target uniformly from [0..hi], retrying once if same as previous
        ( rawTarget, rng1 ) =
            randInt 0 hi rng0

        ( target, rng2 ) =
            if rawTarget == prevTarget then
                let
                    ( alt, r ) =
                        randInt 0 hi rng1
                in
                ( alt, r )

            else
                ( rawTarget, rng1 )

        neededDistractors =
            clamp 1 3 (choiceCount - 1)

        -- Candidate tricky distractors (teens/tens, digit-swap, +/-1, +/-10)
        smartCandidates =
            buildSmartCandidates target hi

        ( shuffledSmart, rng3 ) =
            shuffleList rng2 smartCandidates

        -- Include at most 1-2 smart distractors, filling remaining with distinct randoms
        maxSmart =
            if choiceCount <= 2 then
                1

            else
                min 2 neededDistractors

        initialPicked =
            shuffledSmart
                |> List.take maxSmart

        fillDistractors picked r attempts =
            if List.length picked >= neededDistractors || attempts <= 0 then
                ( picked, r )

            else
                let
                    ( cand, r2 ) =
                        randInt 0 hi r
                in
                if cand /= target && not (List.member cand picked) then
                    fillDistractors (cand :: picked) r2 (attempts - 1)

                else
                    fillDistractors picked r2 (attempts - 1)

        ( distractors, rng4 ) =
            fillDistractors initialPicked rng3 64

        ( shuffledOptions, rng5 ) =
            shuffleList rng4 (target :: distractors)
    in
    ( target, shuffledOptions, rng5 )


buildSmartCandidates : Int -> Int -> List Int
buildSmartCandidates target hi =
    let
        teenTenPair =
            case target of
                13 ->
                    [ 30 ]

                14 ->
                    [ 40 ]

                15 ->
                    [ 50 ]

                16 ->
                    [ 60 ]

                17 ->
                    [ 70 ]

                18 ->
                    [ 80 ]

                19 ->
                    [ 90 ]

                30 ->
                    [ 13 ]

                40 ->
                    [ 14 ]

                50 ->
                    [ 15 ]

                60 ->
                    [ 16 ]

                70 ->
                    [ 17 ]

                80 ->
                    [ 18 ]

                90 ->
                    [ 19 ]

                _ ->
                    []

        digitSwap =
            if target >= 12 && target <= 99 then
                let
                    t =
                        target // 10

                    o =
                        modBy 10 target

                    swapped =
                        o * 10 + t
                in
                if o /= 0 && swapped /= target then
                    [ swapped ]

                else
                    []

            else
                []

        neighbors =
            [ target - 1, target + 1, target - 10, target + 10 ]

        raw =
            teenTenPair ++ digitSwap ++ neighbors
    in
    raw
        |> List.filter (\n -> n >= 0 && n <= hi && n /= target)
        |> dedupeInts


dedupeInts : List Int -> List Int
dedupeInts list =
    List.foldr
        (\x acc ->
            if List.member x acc then
                acc

            else
                x :: acc
        )
        []
        list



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


stepFrame : Float -> Model -> ( Model, List String )
stepFrame dt model0 =
    let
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
                                    , vy = sp.vy + 140 * dt
                                    , life = sp.life - dt
                                }
                    )

        model1 =
            { model0
                | time = model0.time + dt
                , speakAnimTimer = max 0 (model0.speakAnimTimer - dt)
                , shakeTimer = max 0 (model0.shakeTimer - dt)
                , sparks = sparks1
            }
    in
    case model1.phase of
        Setup ->
            stepSetup model1

        Playing ->
            stepPlaying dt model1

        Summary ->
            stepSummary model1


stepSetup : Model -> ( Model, List String )
stepSetup model =
    if justPressed .start model then
        startRound model

    else if justPressed .x model then
        -- Sample voice preview ("forty-five") so players can test volume
        ( { model | speakAnimTimer = 1.0 }
        , [ VoiceAtlas.cueFor 45 ]
        )

    else if justPressed .up model then
        let
            nextCur =
                if model.setupCursor <= 0 then
                    3

                else
                    model.setupCursor - 1
        in
        ( { model | setupCursor = nextCur }, [ "ui_move" ] )

    else if justPressed .down model then
        let
            nextCur =
                modBy 4 (model.setupCursor + 1)
        in
        ( { model | setupCursor = nextCur }, [ "ui_move" ] )

    else if justPressed .left model then
        adjustSetup -1 model

    else if justPressed .right model then
        adjustSetup 1 model

    else if justPressed .a model then
        if model.setupCursor == 3 then
            startRound model

        else
            adjustSetup 1 model

    else
        ( model, [] )


adjustSetup : Int -> Model -> ( Model, List String )
adjustSetup dir model =
    case model.setupCursor of
        0 ->
            let
                nextChoices =
                    case ( model.choiceCount, dir > 0 ) of
                        ( 2, True ) ->
                            3

                        ( 3, True ) ->
                            4

                        ( 4, True ) ->
                            2

                        ( 2, False ) ->
                            4

                        ( 3, False ) ->
                            2

                        _ ->
                            3
            in
            ( { model | choiceCount = nextChoices }, [ "ui_tick" ] )

        1 ->
            ( { model | rangePreset = cycleRange dir model.rangePreset }, [ "ui_tick" ] )

        2 ->
            ( { model | roundPreset = cycleRound dir model.roundPreset }, [ "ui_tick" ] )

        _ ->
            ( model, [] )


startRound : Model -> ( Model, List String )
startRound model =
    let
        ( target, opts, rng2 ) =
            generateQuestion model.choiceCount model.rangePreset -1 model.rng
    in
    ( { model
        | phase = Playing
        , rng = rng2
        , target = target
        , prevTarget = -1
        , options = opts
        , cursor = 0
        , wrongPicks = Set.empty
        , missedCurrent = False
        , revealTimer = 0
        , autoReplayTimer = 0
        , shakeTimer = 0
        , speakAnimTimer = 1.05
        , questionNum = 1
        , correctFirstTry = 0
        , totalSolved = 0
        , streak = 0
        , bestStreak = 0
        , missedNumbers = []
        , sparks = []
      }
    , [ VoiceAtlas.cueFor target ]
    )


stepPlaying : Float -> Model -> ( Model, List String )
stepPlaying dt model0 =
    -- Return to setup anytime with B
    if justPressed .b model0 then
        ( { model0 | phase = Setup, revealTimer = 0, autoReplayTimer = 0 }, [ "ui_back" ] )

    else if model0.revealTimer > 0 then
        -- Celebrating a correct answer; advance when timer expires (or on A tap after 0.35s)
        let
            nextReveal =
                model0.revealTimer - dt

            skipNow =
                nextReveal < 0.8 && justPressed .a model0
        in
        if nextReveal <= 0 || skipNow then
            advanceToNextQuestion model0

        else
            ( { model0 | revealTimer = nextReveal }, [] )

    else
        -- Handle auto-replay timer after a wrong pick
        let
            ( model1, replaySfx ) =
                if model0.autoReplayTimer > 0 then
                    if model0.autoReplayTimer - dt <= 0 then
                        ( { model0 | autoReplayTimer = 0, speakAnimTimer = 1.0 }
                        , [ VoiceAtlas.cueFor model0.target ]
                        )

                    else
                        ( { model0 | autoReplayTimer = model0.autoReplayTimer - dt }, [] )

                else
                    ( model0, [] )
        in
        -- Manual replay with X or Y
        if justPressed .x model1 || justPressed .y model1 then
            ( { model1 | speakAnimTimer = 1.05, autoReplayTimer = 0 }
            , [ VoiceAtlas.cueFor model1.target ]
            )

        else
            -- Navigation across 2, 3, or 4 option cards
            let
                ( nextCursor, navSfx ) =
                    navigateOptions model1
            in
            if nextCursor /= model1.cursor then
                ( { model1 | cursor = nextCursor }, replaySfx ++ navSfx )

            else if justPressed .a model1 then
                let
                    ( pickedModel, pickSfx ) =
                        submitChoice model1
                in
                ( pickedModel, replaySfx ++ pickSfx )

            else
                ( model1, replaySfx )


navigateOptions : Model -> ( Int, List String )
navigateOptions model =
    let
        count =
            max 1 (List.length model.options)

        cur =
            clamp 0 (count - 1) model.cursor
    in
    if count == 4 then
        -- 2x2 grid: 0 1 / 2 3
        let
            row =
                cur // 2

            col =
                modBy 2 cur

            next =
                if justPressed .left model then
                    row * 2 + modBy 2 (col + 1)

                else if justPressed .right model then
                    row * 2 + modBy 2 (col + 1)

                else if justPressed .up model then
                    modBy 2 (row + 1) * 2 + col

                else if justPressed .down model then
                    modBy 2 (row + 1) * 2 + col

                else
                    cur
        in
        if next /= cur then
            ( next, [ "ui_move" ] )

        else
            ( cur, [] )

    else
        -- Horizontal row (2 or 3 options)
        let
            next =
                if justPressed .left model then
                    modBy count (cur + count - 1)

                else if justPressed .right model then
                    modBy count (cur + 1)

                else
                    cur
        in
        if next /= cur then
            ( next, [ "ui_move" ] )

        else
            ( cur, [] )


submitChoice : Model -> ( Model, List String )
submitChoice model =
    case model.options |> List.drop model.cursor |> List.head of
        Nothing ->
            ( model, [] )

        Just chosen ->
            if Set.member chosen model.wrongPicks then
                ( model, [ "ui_locked" ] )

            else if chosen == model.target then
                let
                    firstTry =
                        not model.missedCurrent

                    nextCorrect =
                        if firstTry then
                            model.correctFirstTry + 1

                        else
                            model.correctFirstTry

                    nextStreak =
                        if firstTry then
                            model.streak + 1

                        else
                            0

                    ( newSparks, rng2 ) =
                        spawnCelebrationSparks model.rng
                in
                ( { model
                    | revealTimer = 1.15
                    , autoReplayTimer = 0
                    , correctFirstTry = nextCorrect
                    , totalSolved = model.totalSolved + 1
                    , streak = nextStreak
                    , bestStreak = max model.bestStreak nextStreak
                    , sparks = newSparks ++ model.sparks
                    , rng = rng2
                  }
                , [ "correct_chime" ]
                )

            else
                let
                    nextMissedList =
                        if not model.missedCurrent && not (List.member model.target model.missedNumbers) then
                            model.missedNumbers ++ [ model.target ]

                        else
                            model.missedNumbers
                in
                ( { model
                    | wrongPicks = Set.insert chosen model.wrongPicks
                    , missedCurrent = True
                    , streak = 0
                    , shakeTimer = 0.25
                    , autoReplayTimer = 0.4
                    , missedNumbers = nextMissedList
                  }
                , [ "wrong_boop" ]
                )


advanceToNextQuestion : Model -> ( Model, List String )
advanceToNextQuestion model =
    case roundGoal model.roundPreset of
        Just goal ->
            if model.questionNum >= goal then
                ( { model | phase = Summary, revealTimer = 0 }, [ "victory_fanfare" ] )

            else
                spawnNextQuestion model

        Nothing ->
            spawnNextQuestion model


spawnNextQuestion : Model -> ( Model, List String )
spawnNextQuestion model =
    let
        ( target, opts, rng2 ) =
            generateQuestion model.choiceCount model.rangePreset model.target model.rng
    in
    ( { model
        | rng = rng2
        , prevTarget = model.target
        , target = target
        , options = opts
        , cursor = 0
        , wrongPicks = Set.empty
        , missedCurrent = False
        , revealTimer = 0
        , autoReplayTimer = 0
        , speakAnimTimer = 1.05
        , questionNum = model.questionNum + 1
      }
    , [ VoiceAtlas.cueFor target ]
    )


stepSummary : Model -> ( Model, List String )
stepSummary model =
    if justPressed .a model || justPressed .start model then
        startRound model

    else if justPressed .b model then
        ( { model | phase = Setup }, [ "ui_back" ] )

    else
        ( model, [] )


spawnCelebrationSparks : Int -> ( List Spark, Int )
spawnCelebrationSparks rng0 =
    let
        go i acc r =
            if i <= 0 then
                ( acc, r )

            else
                let
                    ( vx, r1 ) =
                        randInt -110 110 r

                    ( vy, r2 ) =
                        randInt -130 -35 r1

                    ( cIdx, r3 ) =
                        randInt 0 3 r2

                    col =
                        case cIdx of
                            0 ->
                                "#ffd147"

                            1 ->
                                "#22e584"

                            2 ->
                                "#3be8ff"

                            _ ->
                                "#ff70a6"

                    sp =
                        { x = 192
                        , y = 78
                        , vx = toFloat vx
                        , vy = toFloat vy
                        , color = col
                        , life = 0.65
                        }
                in
                go (i - 1) (sp :: acc) r3
    in
    go 14 [] rng0



-- THEME PALETTES


paletteFor : String -> Palette
paletteFor theme =
    case theme of
        "teal" ->
            { bg = "#061b18"
            , headerBg = "#0a2a24"
            , headerBorder = "#1c6e5f"
            , panelBg = "#0a231e"
            , panelAlt = "#0f332c"
            , panelBorder = "#1f6154"
            , cardBg = "#0f2e28"
            , cardSelBg = "#174b41"
            , cardSelBorder = "#ffd147"
            , cardWrongBg = "#191c1e"
            , cardRightBg = "#124d31"
            , accent = "#2dd4bf"
            , accentBright = "#67f2de"
            , gold = "#ffd147"
            , green = "#22e584"
            , red = "#ff4d6d"
            , textPrimary = "#f0fdf9"
            , textMuted = "#7eb5aa"
            , footerBg = "#041411"
            }

        "ruby" ->
            { bg = "#1b0810"
            , headerBg = "#2d0e1b"
            , headerBorder = "#7d2444"
            , panelBg = "#230b15"
            , panelAlt = "#341020"
            , panelBorder = "#691f3a"
            , cardBg = "#2b0d1a"
            , cardSelBg = "#4a162d"
            , cardSelBorder = "#ffd147"
            , cardWrongBg = "#1d1418"
            , cardRightBg = "#124d31"
            , accent = "#ff5c8a"
            , accentBright = "#ff99b8"
            , gold = "#ffd147"
            , green = "#22e584"
            , red = "#ff4d6d"
            , textPrimary = "#fff1f5"
            , textMuted = "#bd8296"
            , footerBg = "#14050b"
            }

        "stealth" ->
            { bg = "#0d1017"
            , headerBg = "#161b26"
            , headerBorder = "#3b465e"
            , panelBg = "#131823"
            , panelAlt = "#1c2333"
            , panelBorder = "#313b52"
            , cardBg = "#171d2b"
            , cardSelBg = "#26324a"
            , cardSelBorder = "#ffd147"
            , cardWrongBg = "#16181e"
            , cardRightBg = "#124d31"
            , accent = "#6d9cff"
            , accentBright = "#a3c0ff"
            , gold = "#ffd147"
            , green = "#22e584"
            , red = "#ff4d6d"
            , textPrimary = "#f4f6fb"
            , textMuted = "#8a96b0"
            , footerBg = "#090b10"
            }

        "forest" ->
            { bg = "#09180b"
            , headerBg = "#112b15"
            , headerBorder = "#2c6e36"
            , panelBg = "#0e2211"
            , panelAlt = "#15341a"
            , panelBorder = "#265c2e"
            , cardBg = "#122a16"
            , cardSelBg = "#1e4a25"
            , cardSelBorder = "#ffd147"
            , cardWrongBg = "#161c17"
            , cardRightBg = "#145734"
            , accent = "#38d955"
            , accentBright = "#7df292"
            , gold = "#ffd147"
            , green = "#22e584"
            , red = "#ff4d6d"
            , textPrimary = "#f0fdf1"
            , textMuted = "#80b386"
            , footerBg = "#061108"
            }

        _ ->
            { bg = "#130b24"
            , headerBg = "#1f123b"
            , headerBorder = "#5d35ad"
            , panelBg = "#180f2e"
            , panelAlt = "#241645"
            , panelBorder = "#4d2b8f"
            , cardBg = "#1e1238"
            , cardSelBg = "#341f63"
            , cardSelBorder = "#ffd147"
            , cardWrongBg = "#1a1524"
            , cardRightBg = "#124d31"
            , accent = "#a259ff"
            , accentBright = "#cea6ff"
            , gold = "#ffd147"
            , green = "#22e584"
            , red = "#ff4d6d"
            , textPrimary = "#f7f3ff"
            , textMuted = "#9d88c4"
            , footerBg = "#0d071a"
            }



-- PIXEL SPRITES


spriteSheet : E.Value
spriteSheet =
    E.object
        [ ( "palette"
          , E.object
                [ ( "k", E.string "#100a1a" )
                , ( "w", E.string "#fffdf5" )
                , ( "c", E.string "#3be8ff" )
                , ( "b", E.string "#4b7bff" )
                , ( "s", E.string "#a7b4cc" )
                , ( "m", E.string "#5d6a85" )
                , ( "g", E.string "#ffd147" )
                , ( "o", E.string "#f59e0b" )
                , ( "e", E.string "#22e584" )
                ]
          )
        , ( "sprites"
          , E.list identity
                [ E.object
                    [ ( "id", E.string "speaker" )
                    , ( "rows"
                      , E.list E.string
                            [ "........kk......"
                            , ".......kwk......"
                            , "......kwwk......"
                            , ".....kwwwk..c..."
                            , ".kkkkwwwwk...c.."
                            , "kssskwwwwk..c.c."
                            , "ksmskwwwwk...c.c"
                            , "ksmskwwwwk..c..c"
                            , "ksmskwwwwk..c..c"
                            , "ksmskwwwwk...c.c"
                            , "kssskwwwwk..c.c."
                            , ".kkkkwwwwk...c.."
                            , ".....kwwwk..c..."
                            , "......kwwk......"
                            , ".......kwk......"
                            , "........kk......"
                            ]
                      )
                    , ( "pal", E.object [] )
                    ]
                , E.object
                    [ ( "id", E.string "star_gold" )
                    , ( "rows"
                      , E.list E.string
                            [ ".....kk....."
                            , "....kggk...."
                            , "....kggk...."
                            , ".kkkkggkkkk."
                            , "kggggwwggggk"
                            , ".kggwwwwggk."
                            , "..kggggggk.."
                            , "..kggoogkk.."
                            , ".kggk..kggk."
                            , ".kgo....ogk."
                            , ".kk......kk."
                            , "............"
                            ]
                      )
                    , ( "pal", E.object [] )
                    ]
                , E.object
                    [ ( "id", E.string "star_dim" )
                    , ( "rows"
                      , E.list E.string
                            [ ".....kk....."
                            , "....kmmk...."
                            , "....kmmk...."
                            , ".kkkkmmkkkk."
                            , "kmmmmssmmmmk"
                            , ".kmmssssmmk."
                            , "..kmmmmmmk.."
                            , "..kmmmmmmk.."
                            , ".kmmk..kmmk."
                            , ".kmk....kmk."
                            , ".kk......kk."
                            , "............"
                            ]
                      )
                    , ( "pal", E.object [] )
                    ]
                ]
          )
        ]



-- RENDERING (384x240 LOGICAL PIXEL CANVAS)


emitFrame : Model -> List String -> Cmd Msg
emitFrame model sfx =
    let
        pal =
            paletteFor model.theme

        draws =
            case model.phase of
                Setup ->
                    renderSetup pal model

                Playing ->
                    renderPlaying pal model

                Summary ->
                    renderSummary pal model
    in
    Ports.frame
        (E.object
            [ ( "draws", E.list identity draws )
            , ( "sfx", E.list E.string sfx )
            , ( "muted", E.bool False )
            ]
        )


renderSetup : Palette -> Model -> List E.Value
renderSetup pal model =
    let
        drawSettingRow idx y label valueText =
            let
                isSel =
                    model.setupCursor == idx

                bg =
                    if isSel then
                        pal.cardSelBg

                    else
                        pal.cardBg

                bdr =
                    if isSel then
                        pal.gold

                    else
                        pal.panelBorder

                valCol =
                    if isSel then
                        pal.gold

                    else
                        pal.accentBright
            in
            [ drawRect 38 y 308 26 bg
            , drawRect 38 y 308 1 bdr
            , drawRect 38 (y + 25) 308 1 bdr
            , drawRect 38 y 1 26 bdr
            , drawRect 345 y 1 26 bdr
            , drawText label 52 (y + 9) pal.textPrimary 0 1
            , drawText ("< " ++ valueText ++ " >") 332 (y + 9) valCol 2 1
            ]

        startSel =
            model.setupCursor == 3

        startBg =
            if startSel then
                pal.green

            else
                pal.panelAlt

        startBdr =
            if startSel then
                pal.gold

            else
                pal.panelBorder

        startTxtCol =
            if startSel then
                "#062112"

            else
                pal.textPrimary

        wavePulse =
            if model.speakAnimTimer > 0 then
                [ drawCircle 62 32 (16 + sin (model.time * 18) * 3) pal.gold False
                , drawCircle 62 32 (23 + sin (model.time * 18) * 3) pal.accentBright False
                ]

            else
                []
    in
    [ drawRect 0 0 384 240 pal.bg
    , drawRect 0 0 384 56 pal.headerBg
    , drawRect 0 56 384 2 pal.gold
    , drawSprite "speaker" 62 30 2 False False 2.0
    ]
        ++ wavePulse
        ++ [ drawText "HEAR & COUNT" 208 12 pal.gold 1 2
           , drawText "LISTEN TO THE NUMBER & PICK IT!" 208 36 pal.accentBright 1 1
           ]
        ++ drawSettingRow 0 68 "CHOICES (2-4)" (String.fromInt model.choiceCount ++ " OPTIONS")
        ++ drawSettingRow 1 100 "NUMBER RANGE" (rangeLabel model.rangePreset)
        ++ drawSettingRow 2 132 "ROUND LENGTH" (roundLabel model.roundPreset)
        ++ [ drawRect 82 172 220 30 startBg
           , drawRect 82 172 220 2 startBdr
           , drawRect 82 200 220 2 startBdr
           , drawRect 82 172 2 30 startBdr
           , drawRect 300 172 2 30 startBdr
           , drawText "START GAME" 192 180 startTxtCol 1 2

           -- Footer
           , drawRect 0 222 384 18 pal.footerBg
           , drawRect 0 222 384 1 pal.panelBorder
           , drawText "[UP/DN] MOVE  [L/R] CHANGE  [X] TEST VOICE  [A] GO" 192 228 pal.textMuted 1 1
           ]


renderPlaying : Palette -> Model -> List E.Value
renderPlaying pal model =
    let
        progText =
            case roundGoal model.roundPreset of
                Just g ->
                    "Q " ++ String.fromInt model.questionNum ++ "/" ++ String.fromInt g

                Nothing ->
                    "SOLVED " ++ String.fromInt model.totalSolved

        streakText =
            "STREAK " ++ String.fromInt model.streak

        streakCol =
            if model.streak >= 3 then
                pal.gold

            else
                pal.accentBright

        shakeX =
            if model.shakeTimer > 0 then
                sin (model.time * 55) * 3.5

            else
                0

        isSpeaking =
            model.speakAnimTimer > 0

        speakerScale =
            if isSpeaking then
                2.5 + sin (model.time * 20) * 0.2

            else
                2.4

        waveRings =
            if isSpeaking then
                let
                    p1 =
                        16 + (1.0 - model.speakAnimTimer) * 20

                    p2 =
                        24 + (1.0 - model.speakAnimTimer) * 20
                in
                [ drawAlpha 0.65
                , drawCircle 78 62 (min 34 p1) pal.gold False
                , drawAlpha 0.35
                , drawCircle 78 62 (min 40 p2) pal.accentBright False
                , drawAlpha 1.0
                ]

            else
                []

        stagePrompt =
            if model.revealTimer > 0 then
                let
                    wordStr =
                        String.fromInt model.target ++ " = " ++ VoiceAtlas.numberWords model.target ++ "!"
                in
                [ drawText "NICE JOB!" 236 41 pal.green 1 2
                , drawText wordStr 236 66 pal.gold 1 1
                , drawText "NEXT NUMBER COMING..." 236 82 pal.textMuted 1 1
                ]

            else if model.autoReplayTimer > 0 then
                [ drawText "NOT QUITE - LISTEN!" 236 45 pal.red 1 1
                , drawText "REPLAYING NUMBER..." 236 62 pal.gold 1 1
                , drawRect 170 76 132 16 pal.panelBg
                , drawRect 170 76 132 1 pal.accent
                , drawText "[X] SAY IT AGAIN" 236 81 pal.accentBright 1 1
                ]

            else
                let
                    btnBg =
                        if model.pad.x || model.pad.y then
                            pal.gold

                        else
                            pal.panelBg

                    btnTxt =
                        if model.pad.x || model.pad.y then
                            "#100a1a"

                        else
                            pal.gold
                in
                [ drawText "WHICH NUMBER WAS SPOKEN?" 236 42 pal.textPrimary 1 1
                , drawText ("RANGE " ++ rangeLabel model.rangePreset) 236 56 pal.textMuted 1 1
                , drawRect 166 72 140 19 btnBg
                , drawRect 166 72 140 1 pal.gold
                , drawRect 166 90 140 1 pal.gold
                , drawRect 166 72 1 19 pal.gold
                , drawRect 305 72 1 19 pal.gold
                , drawText "[X] SAY IT AGAIN" 236 78 btnTxt 1 1
                ]

        cards =
            renderOptionCards pal shakeX model

        sparkDraws =
            List.map (\sp -> drawRect sp.x sp.y 3 3 sp.color) model.sparks
    in
    [ drawRect 0 0 384 240 pal.bg

    -- Top HUD bar
    , drawRect 0 0 384 18 pal.headerBg
    , drawRect 0 18 384 1 pal.headerBorder
    , drawText ("HEAR & COUNT  " ++ rangeLabel model.rangePreset) 8 6 pal.gold 0 1
    , drawText progText 224 6 pal.textPrimary 1 1
    , drawText streakText 376 6 streakCol 2 1

    -- Speaker stage card
    , drawRect 14 25 356 76 pal.panelAlt
    , drawRect 14 25 356 1 pal.panelBorder
    , drawRect 14 100 356 1 pal.panelBorder
    , drawRect 14 25 1 76 pal.panelBorder
    , drawRect 369 25 1 76 pal.panelBorder
    , drawAlpha 0.2
    , drawCircle 78 63 26 pal.accent True
    , drawAlpha 1.0
    ]
        ++ waveRings
        ++ [ drawSprite "speaker" 78 63 2 False False speakerScale ]
        ++ stagePrompt
        ++ cards
        ++ sparkDraws
        ++ [ -- Footer control hints
             drawRect 0 222 384 18 pal.footerBg
           , drawRect 0 222 384 1 pal.panelBorder
           , drawText "[D-PAD] MOVE   [A] PICK   [X] HEAR AGAIN   [B] OPTIONS" 192 228 pal.textMuted 1 1
           ]


renderOptionCards : Palette -> Float -> Model -> List E.Value
renderOptionCards pal shakeX model =
    let
        count =
            List.length model.options

        renderOne idx num x y w h textScale =
            let
                isSel =
                    idx == model.cursor && model.revealTimer <= 0

                isWrong =
                    Set.member num model.wrongPicks

                isRevealedRight =
                    model.revealTimer > 0 && num == model.target

                dx =
                    if isWrong && idx == model.cursor then
                        shakeX

                    else
                        0

                bg =
                    if isRevealedRight then
                        pal.cardRightBg

                    else if isWrong then
                        pal.cardWrongBg

                    else if isSel then
                        pal.cardSelBg

                    else
                        pal.cardBg

                bdr =
                    if isRevealedRight then
                        pal.green

                    else if isWrong then
                        pal.red

                    else if isSel then
                        pal.cardSelBorder

                    else
                        pal.panelBorder

                bdrThick =
                    if isSel || isRevealedRight then
                        2

                    else
                        1

                numCol =
                    if isRevealedRight then
                        pal.green

                    else if isWrong then
                        pal.textMuted

                    else if isSel then
                        pal.gold

                    else
                        pal.textPrimary

                cx =
                    x + dx + w / 2

                textH =
                    7 * textScale

                ty =
                    y + (h - textH) / 2 - (if isSel then 5 else 0)
            in
            [ drawRect (x + dx) y w h bg
            , drawRect (x + dx) y w bdrThick bdr
            , drawRect (x + dx) (y + h - bdrThick) w bdrThick bdr
            , drawRect (x + dx) y bdrThick h bdr
            , drawRect (x + dx + w - bdrThick) y bdrThick h bdr
            , drawText (String.fromInt num) cx ty numCol 1 textScale
            ]
                ++ (if isSel && not isWrong then
                        [ drawRect (cx - 28) (y + h - 13) 56 10 pal.gold
                        , drawText "[A] PICK" cx (y + h - 11) "#100a1a" 1 1
                        ]

                    else if isWrong then
                        [ drawText "NOPE" (x + dx + w - 8) (y + 5) pal.red 2 1 ]

                    else if isRevealedRight then
                        [ drawText "YES!" cx (y + h - 12) pal.green 1 1 ]

                    else
                        []
                   )
    in
    case count of
        2 ->
            model.options
                |> List.indexedMap
                    (\i n ->
                        renderOne i n (28 + toFloat i * 178) 114 150 92 4
                    )
                |> List.concat

        3 ->
            model.options
                |> List.indexedMap
                    (\i n ->
                        renderOne i n (14 + toFloat i * 122) 114 112 92 4
                    )
                |> List.concat

        _ ->
            -- 4 options in a crisp 2x2 grid
            model.options
                |> List.indexedMap
                    (\i n ->
                        let
                            col =
                                modBy 2 i

                            row =
                                i // 2

                            x =
                                18 + toFloat col * 180

                            y =
                                108 + toFloat row * 56
                        in
                        renderOne i n x y 168 49 3
                    )
                |> List.concat


renderSummary : Palette -> Model -> List E.Value
renderSummary pal model =
    let
        total =
            max 1 model.totalSolved

        pct =
            (model.correctFirstTry * 100) // total

        stars =
            if pct >= 90 then
                3

            else if pct >= 65 then
                2

            else
                1

        starDraws =
            [ 1, 2, 3 ]
                |> List.map
                    (\i ->
                        let
                            sp =
                                if i <= stars then
                                    "star_gold"

                                else
                                    "star_dim"

                            sx =
                                192 + toFloat (i - 2) * 44
                        in
                        drawSprite sp sx 64 2 False False 2.6
                    )

        missedSection =
            if List.isEmpty model.missedNumbers then
                [ drawText "PERFECT EARS! ZERO MISSES!" 192 152 pal.green 1 1 ]

            else
                let
                    topMissed =
                        model.missedNumbers
                            |> List.take 3
                            |> List.map (\n -> String.fromInt n ++ " " ++ VoiceAtlas.numberWords n)
                            |> String.join "   "
                in
                [ drawText "PRACTICE THESE NUMBERS:" 192 144 pal.textMuted 1 1
                , drawText (String.left 60 topMissed) 192 158 pal.gold 1 1
                ]
    in
    [ drawRect 0 0 384 240 pal.bg
    , drawRect 0 0 384 36 pal.headerBg
    , drawRect 0 36 384 2 pal.gold
    , drawText "ROUND COMPLETE!" 192 11 pal.gold 1 2
    ]
        ++ starDraws
        ++ [ drawRect 32 92 320 84 pal.panelAlt
           , drawRect 32 92 320 1 pal.panelBorder
           , drawRect 32 175 320 1 pal.panelBorder
           , drawText ("FIRST TRY: " ++ String.fromInt model.correctFirstTry ++ "/" ++ String.fromInt total ++ " (" ++ String.fromInt pct ++ "%)") 192 104 pal.textPrimary 1 1
           , drawText ("BEST STREAK: " ++ String.fromInt model.bestStreak ++ "   *   " ++ String.fromInt model.choiceCount ++ " OPTIONS (" ++ rangeLabel model.rangePreset ++ ")") 192 122 pal.accentBright 1 1
           ]
        ++ missedSection
        ++ [ drawRect 36 188 148 24 pal.green
           , drawText "[A] PLAY AGAIN" 110 197 "#062112" 1 1
           , drawRect 200 188 148 24 pal.panelAlt
           , drawRect 200 188 148 1 pal.accent
           , drawRect 200 211 148 1 pal.accent
           , drawText "[B] OPTIONS" 274 197 pal.accentBright 1 1
           ]



-- DRAW PRIMITIVES & GAMEPAD DECODING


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


drawAlpha : Float -> E.Value
drawAlpha a =
    E.list identity [ E.string "a", E.float a ]


decodePad : D.Value -> Pad
decodePad val =
    let
        boolField name =
            D.oneOf [ D.field name D.bool, D.succeed False ]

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
