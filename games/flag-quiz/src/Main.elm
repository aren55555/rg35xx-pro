module Main exposing (main)

{-| GAYMBOIII Flag Quiz — 40 world flags across 4 increasing difficulty tiers on elm-canvas-v1.

  - Instant 4-button choices arranged in the exact RG35XX Pro physical ABXY diamond:
      Top:    X (Blue)
      Left:   Y (Green)
      Right:  A (Red)
      Bottom: B (Yellow)
  - Level 1 (Rookie Explorer) -> Level 2 (World Traveler) -> Level 3 (Globe Trotter) -> Level 4 (Flag Master)
  - L toggles optional background chiptune music; M opens GAYMBOIII OS Menu.
-}

import Browser
import Browser.Events
import Flags exposing (FlagDef)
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
    , l : Bool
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
    , l = False
    , start = False
    }


type alias Palette =
    { bg : String
    , headerBg : String
    , headerRule : String
    , cardBg : String
    , cardBorder : String
    , frameBg : String
    , frameBorder : String
    , textPrimary : String
    , textMuted : String
    , accent : String
    , pillBg : String
    }


type Phase
    = Title
    | Question
    | Reveal Bool Int Float -- (wasCorrect, pickedSlot 0..3, timer)
    | LevelComplete
    | GrandVictory


type alias Model =
    { phase : Phase
    , rng : Int
    , theme : String
    , level : Int -- 1..4
    , queue : List FlagDef
    , current : FlagDef
    , choices : List FlagDef -- always 4 entries: 0=X(Top), 1=Y(Left), 2=A(Right), 3=B(Bottom)
    , correctSlot : Int -- 0..3
    , questionNum : Int -- 1..10 within current level
    , levelTotal : Int
    , levelScore : Int
    , totalScore : Int
    , totalAnswered : Int
    , streak : Int
    , bestStreak : Int
    , elapsedSec : Float
    , pulseTime : Float
    , musicOn : Bool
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
                |> Result.withDefault 2026
                |> (\s ->
                        if s <= 0 then
                            2026

                        else
                            s
                   )

        theme =
            D.decodeValue (D.field "theme" D.string) flagsVal
                |> Result.withDefault "purple"

        model =
            initTitle seed theme False
    in
    ( model
    , Cmd.batch
        [ Ports.sprites Flags.emblemSpriteSheet
        , Ports.music "none"
        , emitFrame model []
        ]
    )


initTitle : Int -> String -> Bool -> Model
initTitle seed theme musicOn =
    let
        started =
            startGame seed theme musicOn
    in
    { started | phase = Title }


startGame : Int -> String -> Bool -> Model
startGame seed theme musicOn =
    let
        base =
            { phase = Question
            , rng = seed
            , theme = theme
            , level = 1
            , queue = []
            , current = defaultFlag
            , choices = []
            , correctSlot = 0
            , questionNum = 1
            , levelTotal = 10
            , levelScore = 0
            , totalScore = 0
            , totalAnswered = 0
            , streak = 0
            , bestStreak = 0
            , elapsedSec = 0
            , pulseTime = 0
            , musicOn = musicOn
            , pad = emptyPad
            , prevPad = emptyPad
            }
    in
    beginLevel 1 base


beginLevel : Int -> Model -> Model
beginLevel lvl m =
    let
        lvlFlags =
            Flags.flagsForLevel lvl

        ( shuffled, seed1 ) =
            shuffleList m.rng lvlFlags

        ( firstFlag, rest ) =
            case shuffled of
                h :: t ->
                    ( h, t )

                [] ->
                    ( defaultFlag, [] )

        ( choices, correctIdx, seed2 ) =
            buildChoices seed1 lvl firstFlag
    in
    { m
        | phase = Question
        , rng = seed2
        , level = lvl
        , queue = rest
        , current = firstFlag
        , choices = choices
        , correctSlot = correctIdx
        , questionNum = 1
        , levelTotal = max 1 (List.length lvlFlags)
        , levelScore = 0
    }


defaultFlag : FlagDef
defaultFlag =
    { id = "japan", name = "JAPAN", continent = "ASIA", level = 1, group = "disc" }



-- PRNG & SMART DISTRACTOR GENERATION


nextRand : Int -> ( Int, Int )
nextRand s =
    let
        n =
            modBy 2147483647 (s * 48271 + 12345)
    in
    ( n, max 1 n )


shuffleList : Int -> List a -> ( List a, Int )
shuffleList seed items =
    let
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


buildChoices : Int -> Int -> FlagDef -> ( List FlagDef, Int, Int )
buildChoices seed lvl target =
    let
        others =
            List.filter (\f -> f.id /= target.id) Flags.allFlags

        -- Difficulty scaling:
        -- Level 1-2: diverse distractors from unlocked tiers (clear contrast for younger players).
        -- Level 3-4: prioritize same-group look-alikes & same-continent flags for true Flag Master challenge!
        ( primaryPool, fallbackPool ) =
            if lvl >= 3 then
                ( List.filter (\f -> f.group == target.group || f.continent == target.continent) others
                , others
                )

            else
                ( List.filter (\f -> f.level <= lvl + 1 && f.group /= target.group) others
                , others
                )

        ( shufPrimary, s1 ) =
            shuffleList seed primaryPool

        ( shufFallback, s2 ) =
            shuffleList s1 fallbackPool

        distractors =
            (shufPrimary ++ shufFallback)
                |> uniqueById
                |> List.take 3

        ( finalChoices, s3 ) =
            shuffleList s2 (target :: distractors)

        correctSlot =
            findIndex (\f -> f.id == target.id) finalChoices
                |> Maybe.withDefault 0
    in
    ( finalChoices, correctSlot, s3 )


uniqueById : List FlagDef -> List FlagDef
uniqueById list =
    let
        go seen remaining acc =
            case remaining of
                [] ->
                    List.reverse acc

                h :: t ->
                    if List.member h.id seen then
                        go seen t acc

                    else
                        go (h.id :: seen) t (h :: acc)
    in
    go [] list []


findIndex : (a -> Bool) -> List a -> Maybe Int
findIndex pred list =
    let
        go i xs =
            case xs of
                [] ->
                    Nothing

                h :: t ->
                    if pred h then
                        Just i

                    else
                        go (i + 1) t
    in
    go 0 list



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
            \lBtn st ->
                { left = l
                , right = r
                , up = u
                , down = d
                , a = a
                , b = b
                , x = x
                , y = y
                , l = lBtn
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
        |> D.andThen (\f -> D.map2 f (boolField "l") (boolField "start"))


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

        xEdge =
            p.x && not prev.x

        yEdge =
            p.y && not prev.y

        aEdge =
            p.a && not prev.a

        bEdge =
            p.b && not prev.b

        lEdge =
            p.l && not prev.l

        startEdge =
            p.start && not prev.start

        -- Optional background music toggle on L shoulder button (keeps all 4 ABXY dedicated to answers).
        ( musicOn, musicCmd0, sfxMusic ) =
            if lEdge then
                let
                    nextOn =
                        not m0.musicOn

                    track =
                        if not nextOn then
                            "none"

                        else if m0.phase == GrandVictory then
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
                , elapsedSec =
                    case m0.phase of
                        Question ->
                            m0.elapsedSec + dt

                        Reveal _ _ _ ->
                            m0.elapsedSec + dt

                        _ ->
                            m0.elapsedSec
                , musicOn = musicOn
                , prevPad = p
            }
    in
    case m1.phase of
        Title ->
            if aEdge || startEdge then
                let
                    fresh =
                        startGame (m1.rng + round (m1.pulseTime * 1000)) m1.theme m1.musicOn
                in
                ( { fresh | pad = p, prevPad = p }
                , sfxMusic ++ [ "ui_launch" ]
                , musicCmd0
                )

            else
                ( m1, sfxMusic, musicCmd0 )

        Question ->
            -- Slot mapping matches physical RG35XX Pro ABXY diamond:
            --   0 = Top (X Blue), 1 = Left (Y Green), 2 = Right (A Red), 3 = Bottom (B Yellow)
            let
                picked =
                    if xEdge then
                        Just 0

                    else if yEdge then
                        Just 1

                    else if aEdge then
                        Just 2

                    else if bEdge then
                        Just 3

                    else
                        Nothing
            in
            case picked of
                Just slot ->
                    let
                        isRight =
                            slot == m1.correctSlot

                        newStreak =
                            if isRight then
                                m1.streak + 1

                            else
                                0

                        newBest =
                            max m1.bestStreak newStreak

                        sfx =
                            if isRight then
                                if modBy 5 newStreak == 0 then
                                    [ "diamond" ]

                                else
                                    [ "coin" ]

                            else
                                [ "ui_locked" ]

                        revealDur =
                            if isRight then
                                0.95

                            else
                                1.55
                    in
                    ( { m1
                        | phase = Reveal isRight slot revealDur
                        , levelScore =
                            m1.levelScore
                                + (if isRight then
                                    1

                                   else
                                    0
                                  )
                        , totalScore =
                            m1.totalScore
                                + (if isRight then
                                    1

                                   else
                                    0
                                  )
                        , totalAnswered = m1.totalAnswered + 1
                        , streak = newStreak
                        , bestStreak = newBest
                      }
                    , sfxMusic ++ sfx
                    , musicCmd0
                    )

                Nothing ->
                    ( m1, sfxMusic, musicCmd0 )

        Reveal wasRight pickedSlot timer ->
            let
                rem =
                    timer - dt
            in
            if rem <= 0 || startEdge then
                advanceAfterReveal m1 sfxMusic musicCmd0

            else
                ( { m1 | phase = Reveal wasRight pickedSlot rem }, sfxMusic, musicCmd0 )

        LevelComplete ->
            if aEdge || startEdge then
                let
                    nextLvl =
                        beginLevel (m1.level + 1) m1
                in
                ( { nextLvl | pad = p, prevPad = p }
                , sfxMusic ++ [ "ui_launch" ]
                , musicCmd0
                )

            else
                ( m1, sfxMusic, musicCmd0 )

        GrandVictory ->
            if aEdge || startEdge then
                let
                    fresh =
                        startGame (m1.rng + 7919) m1.theme m1.musicOn

                    freshMusic =
                        if m1.musicOn then
                            Ports.music "hub"

                        else
                            Ports.music "none"
                in
                ( { fresh | pad = p, prevPad = p }
                , sfxMusic ++ [ "ui_launch" ]
                , Cmd.batch [ musicCmd0, freshMusic ]
                )

            else
                ( m1, sfxMusic, musicCmd0 )


advanceAfterReveal : Model -> List String -> Cmd Msg -> ( Model, List String, Cmd Msg )
advanceAfterReveal m sfx0 cmd0 =
    case m.queue of
        nextFlag :: rest ->
            let
                ( choices, correctIdx, nextSeed ) =
                    buildChoices m.rng m.level nextFlag
            in
            ( { m
                | phase = Question
                , rng = nextSeed
                , current = nextFlag
                , queue = rest
                , choices = choices
                , correctSlot = correctIdx
                , questionNum = m.questionNum + 1
              }
            , sfx0
            , cmd0
            )

        [] ->
            if m.level < Flags.totalLevels then
                ( { m | phase = LevelComplete }
                , sfx0 ++ [ "clear" ]
                , cmd0
                )

            else
                ( { m | phase = GrandVictory }
                , sfx0 ++ [ "clear" ]
                , Cmd.batch
                    [ cmd0
                    , if m.musicOn then
                        Ports.music "win"

                      else
                        Cmd.none
                    ]
                )



-- RENDERING (384 x 240)


paletteFor : String -> Palette
paletteFor theme =
    case theme of
        "ruby" ->
            { bg = "#140509"
            , headerBg = "#2E0A12"
            , headerRule = "#DA2E50"
            , cardBg = "#260911"
            , cardBorder = "#9E243E"
            , frameBg = "#1C060C"
            , frameBorder = "#D83858"
            , textPrimary = "#FFF4F6"
            , textMuted = "#C27C8E"
            , accent = "#FF7896"
            , pillBg = "#521222"
            }

        "teal" ->
            { bg = "#041611"
            , headerBg = "#062A1F"
            , headerRule = "#1ACE9A"
            , cardBg = "#082920"
            , cardBorder = "#1A8C6A"
            , frameBg = "#051E17"
            , frameBorder = "#2CD4A0"
            , textPrimary = "#ECFFF8"
            , textMuted = "#66B89D"
            , accent = "#5AF4C6"
            , pillBg = "#0D4A38"
            }

        "forest" ->
            { bg = "#042312"
            , headerBg = "#073019"
            , headerRule = "#26BA62"
            , cardBg = "#082E18"
            , cardBorder = "#1C7440"
            , frameBg = "#042312"
            , frameBorder = "#34CE70"
            , textPrimary = "#EEFCF3"
            , textMuted = "#68AC80"
            , accent = "#5EE48A"
            , pillBg = "#0C4424"
            }

        "stealth" ->
            { bg = "#08090B"
            , headerBg = "#13151A"
            , headerRule = "#7C8292"
            , cardBg = "#14161C"
            , cardBorder = "#565B68"
            , frameBg = "#0E1014"
            , frameBorder = "#969CAE"
            , textPrimary = "#F6F8FC"
            , textMuted = "#8A90A0"
            , accent = "#CCD2DE"
            , pillBg = "#262932"
            }

        _ ->
            { bg = "#0C071A"
            , headerBg = "#190E36"
            , headerRule = "#7642E0"
            , cardBg = "#1B103A"
            , cardBorder = "#683CC2"
            , frameBg = "#130A2A"
            , frameBorder = "#9A66F6"
            , textPrimary = "#F4EEFF"
            , textMuted = "#967EC8"
            , accent = "#C49EFF"
            , pillBg = "#341B6C"
            }


emitFrame : Model -> List String -> Cmd Msg
emitFrame m sfx =
    let
        pal =
            paletteFor m.theme

        body =
            case m.phase of
                Title ->
                    drawTitleScreen m pal

                LevelComplete ->
                    drawLevelComplete m pal

                GrandVictory ->
                    drawGrandVictory m pal

                _ ->
                    drawQuizScreen m pal
    in
    Ports.frame
        (E.object
            [ ( "draws"
              , E.list identity
                    (if m.phase == Title then
                        [ rect 0 0 384 240 pal.bg ] ++ body

                     else
                        [ rect 0 0 384 240 pal.bg ] ++ drawTopBar m pal ++ body
                    )
              )
            , ( "sfx", E.list E.string sfx )
            , ( "muted", E.bool False )
            ]
        )


titleShowcaseFlags : List String
titleShowcaseFlags =
    [ "usa", "japan", "brazil", "canada", "uk", "moldova", "south-korea", "france", "sweden", "mexico" ]


drawTitleScreen : Model -> Palette -> List E.Value
drawTitleScreen m pal =
    let
        flagIdx =
            modBy (List.length titleShowcaseFlags) (floor (m.pulseTime / 1.25))

        flagId =
            getAt flagIdx titleShowcaseFlags
                |> Maybe.withDefault "usa"

        -- Framed showcase flag (120 x 80, exact 3:2) centered in middle of title screen.
        fw =
            120

        fh =
            80

        fx =
            (384 - fw) // 2

        fy =
            58

        pulse =
            0.5 + 0.5 * sin (m.pulseTime * 5.0)

        ctaBdr =
            if pulse > 0.5 then
                "#FFE044"

            else
                pal.frameBorder

        sndLabel =
            if m.musicOn then
                "[L] SND ON"

            else
                "[L] SND OFF"
    in
    [ -- Header strip
      rect 0 0 384 20 pal.headerBg
    , rect 0 20 384 1 pal.headerRule
    , text "GAYMBOIII" 8 7 pal.accent 0 1
    , text sndLabel 376 7 pal.textMuted 2 1

    -- Bold title + subtitle
    , text "WORLD FLAG QUIZ" 192 27 "#FFE044" 1 2
    , text (String.fromInt (List.length Flags.allFlags) ++ " FLAGS  -  4 INCREASING LEVELS") 192 46 pal.textMuted 1 1

    -- Framed animated showcase flag
    , rect (fx - 3) (fy - 3) (fw + 6) (fh + 6) pal.frameBorder
    , rect (fx - 1) (fy - 1) (fw + 2) (fh + 2) "#0A0B10"
    ]
        ++ Flags.drawFlag flagId fx fy fw fh
        ++ [ rect (fx - 3) (fy - 3) (fw + 6) 2 pal.frameBorder
           , rect (fx - 3) (fy + fh + 1) (fw + 6) 2 pal.frameBorder
           , rect (fx - 3) (fy - 3) 2 (fh + 6) pal.frameBorder
           , rect (fx + fw + 1) (fy - 3) 2 (fh + 6) pal.frameBorder

           -- Level ladder preview bar
           , text "LV1 ROOKIE > LV2 TRAVELER > LV3 GLOBE > LV4 MASTER" 192 148 pal.accent 1 1

           -- Pulsing Start CTA button pill
           , rect 118 164 148 28 ctaBdr
           , rect 120 166 144 24 pal.pillBg
           ]
        ++ drawButtonCap 154 173 "A" "#FF5656"
        ++ [ text "START QUIZ" 170 174 "#FFFFFF" 0 1

           -- Bottom controls legend showing color-coded ABXY answer buttons + M OS Menu
           , rect 18 202 348 1 pal.cardBorder
           ]
        ++ drawButtonCap 42 213 "X" "#60A2FF"
        ++ drawButtonCap 56 213 "Y" "#54EA74"
        ++ drawButtonCap 70 213 "A" "#FF5656"
        ++ drawButtonCap 84 213 "B" "#FFE044"
        ++ [ text "ANSWER" 100 214 pal.textPrimary 0 1 ]
        ++ drawButtonCap 188 213 "M" "#EAECEF"
        ++ [ text "OS MENU" 204 214 pal.textMuted 0 1
           , text "TIMER STARTS ON A" 366 214 pal.textMuted 2 1
           ]


drawTopBar : Model -> Palette -> List E.Value
drawTopBar m pal =
    let
        lvlTag =
            "LV " ++ String.fromInt m.level

        prog =
            String.fromInt m.questionNum ++ "/" ++ String.fromInt m.levelTotal

        streakStr =
            "STREAK " ++ String.fromInt m.streak

        streakCol =
            if m.streak >= 5 then
                "#FFE044"

            else if m.streak >= 3 then
                "#94F5C6"

            else
                pal.textMuted

        sndLabel =
            if m.musicOn then
                "[L] SND ON"

            else
                "[L] SND OFF"

        timeStr =
            "TIME " ++ formatElapsed m.elapsedSec
    in
    [ rect 0 0 384 20 pal.headerBg
    , rect 0 20 384 1 pal.headerRule
    , text "FLAG QUIZ" 8 7 pal.textPrimary 0 1
    , rect 67 5 31 11 pal.pillBg
    , text lvlTag 71 7 "#FFE044" 0 1
    , text prog 106 7 pal.accent 0 1
    , text streakStr 146 7 streakCol 0 1
    , text timeStr 218 7 pal.textPrimary 0 1
    , text sndLabel 376 7 pal.textMuted 2 1
    ]


drawQuizScreen : Model -> Palette -> List E.Value
drawQuizScreen m pal =
    let
        -- Flag showcase centered in upper half (156 x 104, exact 3:2 ratio)
        fw =
            156

        fh =
            104

        fx =
            (384 - fw) // 2

        fy =
            28

        frameBdr =
            case m.phase of
                Reveal True _ _ ->
                    "#54E87A"

                Reveal False _ _ ->
                    "#FF5656"

                _ ->
                    pal.frameBorder

        -- Status / reveal banner between flag and ABXY answer diamond
        bannerDraw =
            case m.phase of
                Reveal True _ _ ->
                    let
                        msg =
                            if m.streak >= 5 && modBy 5 m.streak == 0 then
                                "STREAK " ++ String.fromInt m.streak ++ "! (" ++ m.current.continent ++ ")"

                            else
                                "CORRECT! " ++ m.current.name ++ " (" ++ m.current.continent ++ ")"
                    in
                    [ text msg 192 137 "#94F5C6" 1 1 ]

                Reveal False _ _ ->
                    [ text ("IT WAS " ++ m.current.name ++ " (" ++ m.current.continent ++ ")") 192 137 "#FF8492" 1 1 ]

                _ ->
                    [ text (Flags.levelName m.level ++ " - WHICH COUNTRY?") 192 137 pal.textMuted 1 1 ]

        -- Physical RG35XX Pro ABXY Diamond Answer Cards (146 x 22 each)
        slotSpecs =
            [ { idx = 0, ch = "X", col = "#60A2FF", x = 119, y = 150 } -- Top:    X (Blue)
            , { idx = 1, ch = "Y", col = "#54EA74", x = 12, y = 178 } -- Left:   Y (Green)
            , { idx = 2, ch = "A", col = "#FF5656", x = 226, y = 178 } -- Right:  A (Red)
            , { idx = 3, ch = "B", col = "#FFE044", x = 119, y = 206 } -- Bottom: B (Yellow)
            ]

        drawChoiceCard spec =
            let
                cw =
                    146

                ch =
                    22

                label =
                    getAt spec.idx m.choices
                        |> Maybe.map .name
                        |> Maybe.withDefault "---"

                ( bg, bdr, txtCol ) =
                    case m.phase of
                        Reveal _ picked _ ->
                            if spec.idx == m.correctSlot then
                                ( "#165C3E", "#74FAAC", "#FFFFFF" )

                            else if spec.idx == picked then
                                ( "#681A24", "#FF6E7A", "#FFD4D8" )

                            else
                                ( pal.frameBg, pal.cardBorder, pal.textMuted )

                        _ ->
                            ( pal.cardBg, pal.cardBorder, pal.textPrimary )
            in
            [ rect spec.x spec.y cw ch bdr
            , rect (spec.x + 1) (spec.y + 1) (cw - 2) (ch - 2) bg
            ]
                ++ drawButtonCap (spec.x + 6) (spec.y + 6) spec.ch spec.col
                ++ [ text label (spec.x + 22) (spec.y + 8) txtCol 0 1 ]

        -- Mini 4-dot ABXY compass in center gap between Left (Y) and Right (A)
        compass =
            [ rect 190 181 4 4 "#60A2FF" -- X top
            , rect 183 187 4 4 "#54EA74" -- Y left
            , rect 197 187 4 4 "#FF5656" -- A right
            , rect 190 193 4 4 "#FFE044" -- B bottom
            ]
    in
    [ rect (fx - 3) (fy - 3) (fw + 6) (fh + 6) frameBdr
    , rect (fx - 1) (fy - 1) (fw + 2) (fh + 2) "#0A0B10"
    ]
        ++ Flags.drawFlag m.current.id fx fy fw fh
        ++ [ -- Re-stroke crisp 1px inner matte + 2px outer frame edges over flag perimeter.
             rect (fx - 3) (fy - 3) (fw + 6) 2 frameBdr
           , rect (fx - 3) (fy + fh + 1) (fw + 6) 2 frameBdr
           , rect (fx - 3) (fy - 3) 2 (fh + 6) frameBdr
           , rect (fx + fw + 1) (fy - 3) 2 (fh + 6) frameBdr
           ]
        ++ bannerDraw
        ++ List.concatMap drawChoiceCard slotSpecs
        ++ compass


drawLevelComplete : Model -> Palette -> List E.Value
drawLevelComplete m pal =
    let
        px =
            52

        py =
            42

        pw =
            280

        ph =
            166

        nextLvl =
            m.level + 1
    in
    [ rect px py pw ph pal.frameBorder
    , rect (px + 2) (py + 2) (pw - 4) (ph - 4) pal.frameBg
    , text ("LEVEL " ++ String.fromInt m.level ++ " COMPLETE!") 192 (py + 18) "#FFE044" 1 2
    , text (Flags.levelName m.level) 192 (py + 42) pal.accent 1 1
    , rect (px + 24) (py + 56) (pw - 48) 1 pal.cardBorder
    , text ("SCORE: " ++ String.fromInt m.levelScore ++ " / " ++ String.fromInt m.levelTotal) 192 (py + 68) "#94F5C6" 1 2
    , text ("BEST STREAK: " ++ String.fromInt m.bestStreak ++ "   TIME: " ++ formatElapsed m.elapsedSec) 192 (py + 94) pal.textPrimary 1 1
    , text ("UP NEXT: LV " ++ String.fromInt nextLvl ++ " " ++ Flags.levelName nextLvl) 192 (py + 114) pal.textMuted 1 1
    , rect (px + 24) (py + 132) (pw - 48) 1 pal.cardBorder
    ]
        ++ drawButtonCap 138 (py + 144) "A" "#FF5656"
        ++ [ text "NEXT LEVEL" 154 (py + 145) pal.textPrimary 0 1 ]


drawGrandVictory : Model -> Palette -> List E.Value
drawGrandVictory m pal =
    let
        px =
            44

        py =
            38

        pw =
            296

        ph =
            174

        acc =
            if m.totalAnswered > 0 then
                round (toFloat m.totalScore * 100 / toFloat m.totalAnswered)

            else
                100
    in
    [ rect px py pw ph "#FFE044"
    , rect (px + 2) (py + 2) (pw - 4) (ph - 4) pal.frameBg
    , text "WORLD FLAG" 192 (py + 16) "#FFE044" 1 2
    , text "MASTER!" 192 (py + 36) "#94F5C6" 1 2
    , rect (px + 24) (py + 58) (pw - 48) 1 pal.cardBorder
    , text ("FINAL SCORE: " ++ String.fromInt m.totalScore ++ " / " ++ String.fromInt m.totalAnswered) 192 (py + 68) pal.textPrimary 1 2
    , text ("ACCURACY: " ++ String.fromInt acc ++ "%   TIME: " ++ formatElapsed m.elapsedSec) 192 (py + 94) pal.accent 1 1
    , text ("BEST STREAK: " ++ String.fromInt m.bestStreak) 192 (py + 114) "#FFE044" 1 1
    , rect (px + 24) (py + 136) (pw - 48) 1 pal.cardBorder
    ]
        ++ drawButtonCap 140 (py + 148) "A" "#FF5656"
        ++ [ text "PLAY AGAIN" 156 (py + 149) pal.textPrimary 0 1 ]



-- HELPERS


formatElapsed : Float -> String
formatElapsed sec =
    let
        total =
            max 0 (floor sec)

        mins =
            total // 60

        secs =
            modBy 60 total

        secStr =
            if secs < 10 then
                "0" ++ String.fromInt secs

            else
                String.fromInt secs
    in
    String.fromInt mins ++ ":" ++ secStr


getAt : Int -> List a -> Maybe a
getAt idx xs =
    case xs of
        [] ->
            Nothing

        h :: t ->
            if idx == 0 then
                Just h

            else
                getAt (idx - 1) t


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
