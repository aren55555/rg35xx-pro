module Main exposing (main)

{-| GAYMBOIII HODL Clicker — an absurdist Bitcoin-meme Cookie Clicker built on elm-canvas-v1.

Controls (12-button gamepad):
  - A / Y         : Mine Bitcoin (mashable anytime!) / Start on title screen
  - UP / DOWN     : Scroll active right-hand tab (Miners, Upgrades, Fork/Trophies)
  - B             : Buy highlighted Miner or Upgrade / Confirm Hard Fork
  - L / R / L-R   : Switch right-hand tabs (MINERS / UPGR / FORK)
  - X             : Catch Golden Meme Drop (or post an absurd Hype Tweet!)
  - SELECT        : Cycle buy quantity (x1 / x10 / MAX)
  - START         : Toggle chiptune music (or Start on title screen)
-}

import Browser
import Browser.Events
import Content exposing (GeneratorDef, TrophyDef, UpgradeDef, UpgradeEffect(..), UpgradeUnlock(..))
import Dict exposing (Dict)
import Html exposing (Html)
import Json.Decode as D
import Json.Encode as E
import Ports
import Set exposing (Set)
import Sprites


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
    = Title
    | Playing


type RightTab
    = TabMiners
    | TabUpgrades
    | TabFork


type BuyMode
    = Buy1
    | Buy10
    | BuyMax


type BuffKind
    = BuffBullRun -- 7x CPS
    | BuffPumpClick -- 15x Click
    | BuffHalvingFrenzy -- 3x All
    | BuffBoughtDip -- 5x CPS after fake rug pull


type alias ActiveBuff =
    { kind : BuffKind
    , label : String
    , remaining : Float
    , duration : Float
    }


type alias GoldenMeme =
    { x : Float
    , y : Float
    , remaining : Float
    , duration : Float
    , label : String
    , variant : Int
    }


type alias FloatText =
    { text : String
    , x : Float
    , y : Float
    , vy : Float
    , color : String
    , life : Float
    , maxLife : Float
    }


type alias Spark =
    { x : Float
    , y : Float
    , vx : Float
    , vy : Float
    , color : String
    , life : Float
    }


type alias Toast =
    { title : String
    , subtitle : String
    , color : String
    , remaining : Float
    }


type alias Palette =
    { bg : String
    , headerBg : String
    , headerBorder : String
    , tickerBg : String
    , panelBg : String
    , panelAlt : String
    , panelBorder : String
    , rowBg : String
    , rowSelBg : String
    , rowSelBorder : String
    , accent : String
    , accentBright : String
    , gold : String
    , goldBright : String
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
    , btc : Float
    , runBtc : Float
    , lifetimeBtc : Float
    , totalClicks : Int
    , memesCaught : Int
    , owned : Dict Int Int
    , boughtUpgrades : Set Int
    , unlockedTrophies : Set Int
    , forkCount : Int
    , forkChips : Int
    , forkConfirmTimer : Float
    , tab : RightTab
    , minerCursor : Int
    , upgradeCursor : Int
    , trophyCursor : Int
    , buyMode : BuyMode
    , coinSquish : Float
    , coinFlash : Float
    , fomoHeat : Float -- 0..1 click combo meter
    , buff : Maybe ActiveBuff
    , fakeRugTimer : Float
    , goldenMeme : Maybe GoldenMeme
    , nextMemeTimer : Float
    , floaters : List FloatText
    , sparks : List Spark
    , toast : Maybe Toast
    , tickerIdx : Int
    , tickerScroll : Float
    , candles : List Float
    , candleTimer : Float
    , musicOn : Bool
    , activeTrack : String
    , pad : Pad
    , prevPad : Pad
    , repeatDir : Int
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
                |> Result.withDefault 21000000
                |> (\s ->
                        if s <= 0 then
                            21000000

                        else
                            s
                   )

        theme =
            D.decodeValue (D.field "theme" D.string) flagsVal
                |> Result.withDefault "purple"

        model =
            { phase = Title
            , theme = theme
            , rng = warmRng seed
            , time = 0
            , btc = 0
            , runBtc = 0
            , lifetimeBtc = 0
            , totalClicks = 0
            , memesCaught = 0
            , owned = Dict.empty
            , boughtUpgrades = Set.empty
            , unlockedTrophies = Set.empty
            , forkCount = 0
            , forkChips = 0
            , forkConfirmTimer = 0
            , tab = TabMiners
            , minerCursor = 0
            , upgradeCursor = 0
            , trophyCursor = 0
            , buyMode = Buy1
            , coinSquish = 0
            , coinFlash = 0
            , fomoHeat = 0
            , buff = Nothing
            , fakeRugTimer = 0
            , goldenMeme = Nothing
            , nextMemeTimer = 18
            , floaters = []
            , sparks = []
            , toast = Nothing
            , tickerIdx = 0
            , tickerScroll = 260.0
            , candles = [ 0.25, 0.32, 0.28, 0.4, 0.36, 0.48, 0.44, 0.55, 0.5, 0.62, 0.58, 0.72, 0.68, 0.78 ]
            , candleTimer = 0
            , musicOn = True
            , activeTrack = "none"
            , pad = emptyPad
            , prevPad = emptyPad
            , repeatDir = 0
            , repeatTimer = 0
            }
    in
    ( model
    , Cmd.batch
        [ Ports.sprites Sprites.spriteSheet
        , Ports.audio Sprites.audioBank
        , Ports.music "none"
        , emitFrame model []
        ]
    )



-- PRNG (Pure Elm LCG)


nextRand : Int -> ( Int, Int )
nextRand s =
    let
        n =
            modBy 2147483647 (s * 48271 + 12345)
    in
    ( n, max 1 n )


randFloat : Int -> ( Float, Int )
randFloat s =
    let
        ( n, s2 ) =
            nextRand s
    in
    ( toFloat (modBy 10000 n) / 10000.0, s2 )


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



-- ECONOMY & PROGRESSION MATH


ownedCount : Int -> Model -> Int
ownedCount genId model =
    Dict.get genId model.owned |> Maybe.withDefault 0


totalOwnedGenerators : Model -> Int
totalOwnedGenerators model =
    Dict.foldl (\_ v acc -> acc + v) 0 model.owned


copiumMilkMult : Model -> Float
copiumMilkMult model =
    1.0 + 0.04 * toFloat (Set.size model.unlockedTrophies)


forkChipMult : Model -> Float
forkChipMult model =
    1.0 + 0.25 * toFloat model.forkChips


pendingForkChips : Model -> Int
pendingForkChips model =
    let
        totalEarned =
            if model.lifetimeBtc < 100000 then
                0

            else
                floor ((model.lifetimeBtc / 100000.0) ^ (1.0 / 3.0))
    in
    max 0 (totalEarned - model.forkChips)


genUpgradeMult : Int -> Model -> Float
genUpgradeMult genId model =
    List.foldl
        (\u acc ->
            if Set.member u.id model.boughtUpgrades then
                case u.effect of
                    GenMult target m ->
                        if target == genId then
                            acc * m

                        else
                            acc

                    _ ->
                        acc

            else
                acc
        )
        1.0
        Content.upgrades


globalUpgradeCpsMult : Model -> Float
globalUpgradeCpsMult model =
    List.foldl
        (\u acc ->
            if Set.member u.id model.boughtUpgrades then
                case u.effect of
                    GlobalCpsMult m ->
                        acc * m

                    _ ->
                        acc

            else
                acc
        )
        1.0
        Content.upgrades


hasMemeBoost : Model -> Bool
hasMemeBoost model =
    List.any
        (\u ->
            Set.member u.id model.boughtUpgrades && u.effect == MemeBoost
        )
        Content.upgrades


buffCpsMult : Model -> Float
buffCpsMult model =
    case model.buff of
        Just b ->
            case b.kind of
                BuffBullRun ->
                    7.0

                BuffHalvingFrenzy ->
                    3.0

                BuffBoughtDip ->
                    5.0

                BuffPumpClick ->
                    1.0

        Nothing ->
            1.0


buffClickMult : Model -> Float
buffClickMult model =
    case model.buff of
        Just b ->
            case b.kind of
                BuffPumpClick ->
                    15.0

                BuffHalvingFrenzy ->
                    3.0

                _ ->
                    1.0

        Nothing ->
            1.0


fomoClickMult : Float -> Float
fomoClickMult heat =
    if heat >= 0.85 then
        3.0

    else if heat >= 0.5 then
        2.0

    else
        1.0


generatorCps : GeneratorDef -> Model -> Float
generatorCps gen model =
    gen.baseCps
        * genUpgradeMult gen.id model
        * globalUpgradeCpsMult model
        * copiumMilkMult model
        * forkChipMult model
        * buffCpsMult model


baseUnbuffedCps : Model -> Float
baseUnbuffedCps model =
    let
        rawSum =
            List.foldl
                (\gen acc ->
                    acc + toFloat (ownedCount gen.id model) * gen.baseCps * genUpgradeMult gen.id model
                )
                0
                Content.generators
    in
    rawSum * globalUpgradeCpsMult model * copiumMilkMult model * forkChipMult model


totalCps : Model -> Float
totalCps model =
    baseUnbuffedCps model * buffCpsMult model


clickPower : Model -> Float
clickPower model =
    let
        ( clickMult, cpsPct ) =
            List.foldl
                (\u ( cm, cp ) ->
                    if Set.member u.id model.boughtUpgrades then
                        case u.effect of
                            ClickMult m ->
                                ( cm * m, cp )

                            ClickMultAndCpsPct m pct ->
                                ( cm * m, cp + pct )

                            _ ->
                                ( cm, cp )

                    else
                        ( cm, cp )
                )
                ( 1.0, 0.0 )
                Content.upgrades

        base =
            (1.0 * clickMult * copiumMilkMult model * forkChipMult model)
                + (cpsPct * baseUnbuffedCps model)
    in
    max 1.0 (base * fomoClickMult model.fomoHeat * buffClickMult model)


visibleGenerators : Model -> List GeneratorDef
visibleGenerators model =
    let
        highestOwned =
            List.foldl
                (\g acc ->
                    if ownedCount g.id model > 0 || model.lifetimeBtc >= g.baseCost * 0.45 then
                        max acc g.id

                    else
                        acc
                )
                1
                Content.generators

        maxVisible =
            min (List.length Content.generators - 1) (max 2 (highestOwned + 1))
    in
    List.filter (\g -> g.id <= maxVisible) Content.generators


isUpgradeUnlocked : UpgradeDef -> Model -> Bool
isUpgradeUnlocked u model =
    case u.unlock of
        UnlockAlways ->
            True

        UnlockTotalClicks n ->
            model.totalClicks >= n

        UnlockLifetimeBtc amt ->
            model.lifetimeBtc >= amt

        UnlockGenOwned gid n ->
            ownedCount gid model >= n

        UnlockMemesCaught n ->
            model.memesCaught >= n


availableUpgrades : Model -> List UpgradeDef
availableUpgrades model =
    Content.upgrades
        |> List.filter (\u -> not (Set.member u.id model.boughtUpgrades) && isUpgradeUnlocked u model)


affordableUpgradeCount : Model -> Int
affordableUpgradeCount model =
    availableUpgrades model
        |> List.filter (\u -> model.btc >= u.cost)
        |> List.length


buyQuantityFor : GeneratorDef -> Model -> ( Int, Float )
buyQuantityFor gen model =
    let
        owned =
            ownedCount gen.id model
    in
    case model.buyMode of
        Buy1 ->
            ( 1, Content.generatorCost gen owned )

        Buy10 ->
            ( 10, Content.generatorBulkCost gen owned 10 )

        BuyMax ->
            let
                go n acc =
                    if n >= 50 then
                        ( n, acc )

                    else
                        let
                            nextCost =
                                Content.generatorCost gen (owned + n)
                        in
                        if acc + nextCost <= model.btc then
                            go (n + 1) (acc + nextCost)

                        else
                            ( n, acc )

                ( count, cost ) =
                    go 0 0
            in
            if count <= 0 then
                ( 1, Content.generatorCost gen owned )

            else
                ( count, cost )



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

                desiredTrack =
                    computeDesiredTrack nextModel

                trackCmd =
                    if desiredTrack /= nextModel.activeTrack then
                        Ports.music desiredTrack

                    else
                        Cmd.none

                finalModel =
                    { nextModel | activeTrack = desiredTrack, prevPad = nextModel.pad }
            in
            ( finalModel
            , Cmd.batch [ trackCmd, emitFrame finalModel sfx ]
            )


computeDesiredTrack : Model -> String
computeDesiredTrack model =
    if model.phase == Title || not model.musicOn then
        "none"

    else
        case model.buff of
            Just _ ->
                "bull_run"

            Nothing ->
                "hodl_beat"


justPressed : (Pad -> Bool) -> Model -> Bool
justPressed getter model =
    getter model.pad && not (getter model.prevPad)


stepFrame : Float -> Model -> ( Model, List String )
stepFrame dt model0 =
    let
        model1 =
            { model0 | time = model0.time + dt }
    in
    case model1.phase of
        Title ->
            stepTitle dt model1

        Playing ->
            stepPlaying dt model1


stepTitle : Float -> Model -> ( Model, List String )
stepTitle dt model =
    let
        ( candles2, candleTimer2, rng2 ) =
            updateCandles dt False model.candles model.candleTimer model.rng

        model1 =
            { model
                | candles = candles2
                , candleTimer = candleTimer2
                , rng = rng2
            }
    in
    if justPressed .a model1 || justPressed .start model1 || justPressed .y model1 then
        ( { model1
            | phase = Playing
            , toast =
                Just
                    { title = "GENESIS BLOCK MINED!"
                    , subtitle = "MASH [A] TO MINE, [B] TO BUY RIGS!"
                    , color = "#ffd147"
                    , remaining = 4.0
                    }
          }
        , [ "btc_upgrade" ]
        )

    else
        ( model1, [] )


stepPlaying : Float -> Model -> ( Model, List String )
stepPlaying dt model0 =
    let
        -- 1. Passive BTC income
        cps =
            totalCps model0

        earned =
            cps * dt

        -- 2. Timers & animations
        coinSquish1 =
            max 0 (model0.coinSquish - dt * 6.5)

        coinFlash1 =
            max 0 (model0.coinFlash - dt * 10.0)

        fomoHeat1 =
            max 0 (model0.fomoHeat - dt * 0.28)

        fakeRug1 =
            max 0 (model0.fakeRugTimer - dt)

        forkConfirm1 =
            max 0 (model0.forkConfirmTimer - dt)

        buff1 =
            case model0.buff of
                Just b ->
                    if b.remaining - dt <= 0 then
                        Nothing

                    else
                        Just { b | remaining = b.remaining - dt }

                Nothing ->
                    Nothing

        toast1 =
            case model0.toast of
                Just t ->
                    if t.remaining - dt <= 0 then
                        Nothing

                    else
                        Just { t | remaining = t.remaining - dt }

                Nothing ->
                    Nothing

        floaters1 =
            model0.floaters
                |> List.filterMap
                    (\f ->
                        if f.life - dt <= 0 then
                            Nothing

                        else
                            Just { f | y = f.y + f.vy * dt, life = f.life - dt }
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
                                    , vy = sp.vy + 120 * dt
                                    , life = sp.life - dt
                                }
                    )

        -- News marquee scrolling
        headlines =
            Content.newsForCps cps

        curHeadline =
            headlines
                |> List.drop (modBy (max 1 (List.length headlines)) model0.tickerIdx)
                |> List.head
                |> Maybe.withDefault "NEWS: 1 BTC = 1 BTC"

        headlinePx =
            toFloat (String.length curHeadline * 6)

        nextScroll =
            model0.tickerScroll + dt * 36.0

        ( tickerIdx1, tickerScroll1 ) =
            if nextScroll > 392.0 + headlinePx then
                ( model0.tickerIdx + 1, 0 )

            else
                ( model0.tickerIdx, nextScroll )

        ( candles1, candleTimer1, rng1 ) =
            updateCandles dt (buff1 /= Nothing) model0.candles model0.candleTimer model0.rng

        model1 =
            { model0
                | btc = model0.btc + earned
                , runBtc = model0.runBtc + earned
                , lifetimeBtc = model0.lifetimeBtc + earned
                , coinSquish = coinSquish1
                , coinFlash = coinFlash1
                , fomoHeat = fomoHeat1
                , fakeRugTimer = fakeRug1
                , forkConfirmTimer = forkConfirm1
                , buff = buff1
                , toast = toast1
                , floaters = floaters1
                , sparks = sparks1
                , tickerIdx = tickerIdx1
                , tickerScroll = tickerScroll1
                , candles = candles1
                , candleTimer = candleTimer1
                , rng = rng1
            }

        -- 3. Golden Meme Event lifecycle
        ( model2, sfxMemeSpawn ) =
            stepGoldenMeme dt model1

        -- 4. Gamepad inputs (simultaneous click + shop + tabs + meme catch!)
        ( model3, sfxInput ) =
            handleGameplayInput dt model2

        -- 5. Trophies check
        ( model4, sfxTrophy ) =
            checkTrophies model3
    in
    ( model4, sfxMemeSpawn ++ sfxInput ++ sfxTrophy )


updateCandles : Float -> Bool -> List Float -> Float -> Int -> ( List Float, Float, Int )
updateCandles dt bullRun candles timer rng =
    let
        stepPeriod =
            if bullRun then
                0.22

            else
                0.55
    in
    if timer + dt < stepPeriod then
        ( candles, timer + dt, rng )

    else
        let
            ( r, rng2 ) =
                randFloat rng

            lastVal =
                candles |> List.reverse |> List.head |> Maybe.withDefault 0.5

            delta =
                if bullRun then
                    (r - 0.18) * 0.22

                else
                    (r - 0.44) * 0.2

            nextVal =
                clamp 0.14 0.92 (lastVal + delta)

            nextCandles =
                List.drop 1 candles ++ [ nextVal ]
        in
        ( nextCandles, 0, rng2 )


stepGoldenMeme : Float -> Model -> ( Model, List String )
stepGoldenMeme dt model =
    case model.goldenMeme of
        Just gm ->
            if gm.remaining - dt <= 0 then
                let
                    ( nextWait, rng2 ) =
                        nextMemeInterval model
                in
                ( { model | goldenMeme = Nothing, nextMemeTimer = nextWait, rng = rng2 }, [] )

            else
                ( { model | goldenMeme = Just { gm | remaining = gm.remaining - dt } }, [] )

        Nothing ->
            if model.nextMemeTimer - dt <= 0 then
                let
                    ( xPos, rng1 ) =
                        randInt 38 142 model.rng

                    ( yPos, rng2 ) =
                        randInt 78 164 rng1

                    ( variant, rng3 ) =
                        randInt 0 5 rng2

                    dur =
                        if hasMemeBoost model then
                            13.0

                        else
                            9.5

                    label =
                        case variant of
                            0 ->
                                "GOLDEN BULL!"

                            1 ->
                                "LASER PUMP!"

                            2 ->
                                "WHALE DROP!"

                            3 ->
                                "HALVING DROP!"

                            4 ->
                                "FREE RIG!"

                            _ ->
                                "MYSTERY MEME!"
                in
                ( { model
                    | goldenMeme =
                        Just
                            { x = toFloat xPos
                            , y = toFloat yPos
                            , remaining = dur
                            , duration = dur
                            , label = label
                            , variant = variant
                            }
                    , rng = rng3
                  }
                , [ "meme_spawn" ]
                )

            else
                ( { model | nextMemeTimer = model.nextMemeTimer - dt }, [] )


nextMemeInterval : Model -> ( Float, Int )
nextMemeInterval model =
    let
        ( r, rng2 ) =
            randFloat model.rng

        base =
            26.0 + r * 16.0

        scaled =
            if hasMemeBoost model then
                base * 0.65

            else
                base
    in
    ( scaled, rng2 )


handleGameplayInput : Float -> Model -> ( Model, List String )
handleGameplayInput dt model0 =
    let
        -- Start toggles music
        ( model1, sfxStart ) =
            if justPressed .start model0 then
                let
                    on =
                        not model0.musicOn
                in
                ( { model0
                    | musicOn = on
                    , toast =
                        Just
                            { title =
                                if on then
                                    "CHIPTUNE BGM: ON"

                                else
                                    "CHIPTUNE BGM: OFF"
                            , subtitle = "PRESS [START] TO TOGGLE MUSIC"
                            , color = "#3be8ff"
                            , remaining = 2.0
                            }
                  }
                , [ "ui_tick" ]
                )

            else
                ( model0, [] )

        -- Select cycles Buy Quantity x1 -> x10 -> MAX
        ( model2, sfxSel ) =
            if justPressed .select model1 then
                let
                    nextMode =
                        case model1.buyMode of
                            Buy1 ->
                                Buy10

                            Buy10 ->
                                BuyMax

                            BuyMax ->
                                Buy1
                in
                ( { model1 | buyMode = nextMode }, [ "ui_tick" ] )

            else
                ( model1, [] )

        -- L / R or Left / Right switches right-hand tabs
        tabDir =
            if justPressed .r model2 || justPressed .right model2 then
                1

            else if justPressed .l model2 || justPressed .left model2 then
                -1

            else
                0

        ( model3, sfxTab ) =
            if tabDir /= 0 then
                let
                    nextTab =
                        cycleTab tabDir model2.tab
                in
                ( { model2 | tab = nextTab, forkConfirmTimer = 0 }, [ "ui_open" ] )

            else
                ( model2, [] )

        -- Up / Down list scrolling with repeat
        ( model4, sfxNav ) =
            handleVerticalNav dt model3

        -- A or Y clicks/mines the Bitcoin!
        ( model5, sfxClick ) =
            if justPressed .a model4 || justPressed .y model4 then
                performMineClick model4

            else
                ( model4, [] )

        -- X catches Golden Meme (or posts a Hype Tweet!)
        ( model6, sfxX ) =
            if justPressed .x model5 then
                handleXAction model5

            else
                ( model5, [] )

        -- B buys highlighted Miner / Upgrade or confirms Hard Fork!
        ( model7, sfxBuy ) =
            if justPressed .b model6 then
                handleBAction model6

            else
                ( model6, [] )
    in
    ( model7, sfxStart ++ sfxSel ++ sfxTab ++ sfxNav ++ sfxClick ++ sfxX ++ sfxBuy )


cycleTab : Int -> RightTab -> RightTab
cycleTab dir tab =
    case ( tab, dir > 0 ) of
        ( TabMiners, True ) ->
            TabUpgrades

        ( TabUpgrades, True ) ->
            TabFork

        ( TabFork, True ) ->
            TabMiners

        ( TabMiners, False ) ->
            TabFork

        ( TabUpgrades, False ) ->
            TabMiners

        ( TabFork, False ) ->
            TabUpgrades


handleVerticalNav : Float -> Model -> ( Model, List String )
handleVerticalNav dt model =
    let
        heldDir =
            if model.pad.down && not model.pad.up then
                1

            else if model.pad.up && not model.pad.down then
                -1

            else
                0

        justUp =
            justPressed .up model

        justDown =
            justPressed .down model

        ( stepDir, nextRepDir, nextRepTimer ) =
            if justDown then
                ( 1, 1, 0.28 )

            else if justUp then
                ( -1, -1, 0.28 )

            else if heldDir /= 0 && heldDir == model.repeatDir then
                if model.repeatTimer - dt <= 0 then
                    ( heldDir, heldDir, 0.09 )

                else
                    ( 0, heldDir, model.repeatTimer - dt )

            else
                ( 0, heldDir, 0.28 )
    in
    if stepDir == 0 then
        ( { model | repeatDir = nextRepDir, repeatTimer = nextRepTimer }, [] )

    else
        let
            modelRep =
                { model | repeatDir = nextRepDir, repeatTimer = nextRepTimer }
        in
        case model.tab of
            TabMiners ->
                let
                    maxIdx =
                        max 0 (List.length (visibleGenerators model) - 1)

                    nextCur =
                        clamp 0 maxIdx (model.minerCursor + stepDir)
                in
                if nextCur /= model.minerCursor then
                    ( { modelRep | minerCursor = nextCur }, [ "ui_move" ] )

                else
                    ( modelRep, [] )

            TabUpgrades ->
                let
                    maxIdx =
                        max 0 (List.length (availableUpgrades model) - 1)

                    nextCur =
                        clamp 0 maxIdx (model.upgradeCursor + stepDir)
                in
                if nextCur /= model.upgradeCursor then
                    ( { modelRep | upgradeCursor = nextCur }, [ "ui_move" ] )

                else
                    ( modelRep, [] )

            TabFork ->
                let
                    maxIdx =
                        max 0 (List.length Content.trophies - 1)

                    nextCur =
                        clamp 0 maxIdx (model.trophyCursor + stepDir)
                in
                if nextCur /= model.trophyCursor then
                    ( { modelRep | trophyCursor = nextCur }, [ "ui_move" ] )

                else
                    ( modelRep, [] )


performMineClick : Model -> ( Model, List String )
performMineClick model =
    let
        ( roll, rng1 ) =
            randFloat model.rng

        isCrit =
            roll < 0.1

        gain =
            clickPower model
                * (if isCrit then
                    3.0

                   else
                    1.0
                  )

        ( dxInt, rng2 ) =
            randInt -44 44 rng1

        ( dyInt, rng3 ) =
            randInt -18 8 rng2

        label =
            if isCrit then
                "CRIT +" ++ Content.formatBtc gain ++ "!"

            else
                "+" ++ Content.formatBtc gain

        color =
            if isCrit then
                "#ff3b5c"

            else
                "#ffd147"

        newFloater =
            { text = label
            , x = 90 + toFloat dxInt
            , y = 112 + toFloat dyInt
            , vy =
                if isCrit then
                    -42

                else
                    -32
            , color = color
            , life = 0.85
            , maxLife = 0.85
            }

        ( newSparks, rng4 ) =
            spawnClickSparks
                (if isCrit then
                    8

                 else
                    4
                )
                isCrit
                rng3

        -- Push the live candle slightly up on click!
        nextCandles =
            case List.reverse model.candles of
                lastC :: restRev ->
                    List.reverse (min 0.94 (lastC + 0.035) :: restRev)

                [] ->
                    model.candles

        sfx =
            if isCrit then
                [ "btc_crit" ]

            else
                [ "btc_click" ]
    in
    ( { model
        | btc = model.btc + gain
        , runBtc = model.runBtc + gain
        , lifetimeBtc = model.lifetimeBtc + gain
        , totalClicks = model.totalClicks + 1
        , coinSquish = 1.0
        , coinFlash =
            if isCrit then
                1.0

            else
                0.45
        , fomoHeat = min 1.0 (model.fomoHeat + 0.12)
        , floaters = List.take 8 (newFloater :: model.floaters)
        , sparks = List.take 24 (newSparks ++ model.sparks)
        , candles = nextCandles
        , rng = rng4
      }
    , sfx
    )


spawnClickSparks : Int -> Bool -> Int -> ( List Spark, Int )
spawnClickSparks count isCrit rng0 =
    let
        go i acc r =
            if i <= 0 then
                ( acc, r )

            else
                let
                    ( vxInt, r1 ) =
                        randInt -75 75 r

                    ( vyInt, r2 ) =
                        randInt -110 -25 r1

                    ( colPick, r3 ) =
                        randInt 0 2 r2

                    col =
                        if isCrit then
                            if colPick == 0 then
                                "#ff3b5c"

                            else
                                "#ffd147"

                        else if colPick == 0 then
                            "#ffd147"

                        else if colPick == 1 then
                            "#f7931a"

                        else
                            "#fffdf5"

                    sp =
                        { x = 90
                        , y = 132
                        , vx = toFloat vxInt
                        , vy = toFloat vyInt
                        , color = col
                        , life = 0.45
                        }
                in
                go (i - 1) (sp :: acc) r3
    in
    go count [] rng0


handleXAction : Model -> ( Model, List String )
handleXAction model =
    case model.goldenMeme of
        Just gm ->
            catchGoldenMeme gm model

        Nothing ->
            let
                taunts =
                    [ "GM FRENS!"
                    , "WAGMI!"
                    , "1 BTC = 1 BTC"
                    , "FEW UNDERSTAND"
                    , "WEN LAMBO?"
                    , "NUMBER GO UP!"
                    , "HFSP!"
                    , "BUY THE DIP!"
                    , "ZOOM OUT BRO!"
                    ]

                ( idx, rng1 ) =
                    randInt 0 (List.length taunts - 1) model.rng

                phrase =
                    taunts |> List.drop idx |> List.head |> Maybe.withDefault "WAGMI!"

                floater =
                    { text = phrase
                    , x = 90
                    , y = 88
                    , vy = -24
                    , color = "#3be8ff"
                    , life = 1.05
                    , maxLife = 1.05
                    }
            in
            ( { model
                | fomoHeat = min 1.0 (model.fomoHeat + 0.08)
                , floaters = List.take 14 (floater :: model.floaters)
                , rng = rng1
              }
            , [ "ui_tick" ]
            )


catchGoldenMeme : GoldenMeme -> Model -> ( Model, List String )
catchGoldenMeme gm model =
    let
        ( nextWait, rng1 ) =
            nextMemeInterval model

        ( sparks, rng2 ) =
            spawnClickSparks 12 True rng1

        baseModel =
            { model
                | goldenMeme = Nothing
                , nextMemeTimer = nextWait
                , memesCaught = model.memesCaught + 1
                , sparks = List.take 32 (sparks ++ model.sparks)
                , rng = rng2
            }
    in
    case gm.variant of
        0 ->
            -- BULL RUN! 7x CPS for 18s
            ( { baseModel
                | buff =
                    Just
                        { kind = BuffBullRun
                        , label = "BULL RUN 7X"
                        , remaining = 18
                        , duration = 18
                        }
                , toast =
                    Just
                        { title = "BULL RUN! 7X BTC/SEC!"
                        , subtitle = "GREEN CANDLES ONLY FOR 18 SEC!"
                        , color = "#22e584"
                        , remaining = 3.5
                        }
              }
            , [ "meme_catch" ]
            )

        1 ->
            -- PUMP & CLICK! 15x Click Power for 12s
            ( { baseModel
                | buff =
                    Just
                        { kind = BuffPumpClick
                        , label = "LASER CLICK 15X"
                        , remaining = 12
                        , duration = 12
                        }
                , toast =
                    Just
                        { title = "LASER CLICK! 15X CLICKS!"
                        , subtitle = "MASH [A] AND [Y] LIKE A MANIAC!"
                        , color = "#ff3b5c"
                        , remaining = 3.5
                        }
              }
            , [ "meme_catch" ]
            )

        2 ->
            -- WHALE AIRDROP! Instant bonus BTC
            let
                bonus =
                    max 25 (max (baseModel.btc * 0.15) (baseUnbuffedCps baseModel * 180))
            in
            ( { baseModel
                | btc = baseModel.btc + bonus
                , runBtc = baseModel.runBtc + bonus
                , lifetimeBtc = baseModel.lifetimeBtc + bonus
                , toast =
                    Just
                        { title = "WHALE AIRDROP! +" ++ Content.formatBtc bonus ++ " BTC!"
                        , subtitle = "FAT-FINGERED DIRECTLY INTO YOUR WALLET!"
                        , color = "#ffd147"
                        , remaining = 3.5
                        }
              }
            , [ "meme_catch", "cash" ]
            )

        3 ->
            -- HALVING FRENZY! 3x All for 24s
            ( { baseModel
                | buff =
                    Just
                        { kind = BuffHalvingFrenzy
                        , label = "HALVING 3X ALL"
                        , remaining = 24
                        , duration = 24
                        }
                , toast =
                    Just
                        { title = "REVERSE HALVING! 3X ALL!"
                        , subtitle = "MATH IS BROKEN! BLOCK REWARDS TRIPLED!"
                        , color = "#b86bff"
                        , remaining = 3.5
                        }
              }
            , [ "meme_catch" ]
            )

        4 ->
            -- SEC APPROVED! Free copy of highest unlocked generator (or Paper Hands)
            let
                vis =
                    visibleGenerators baseModel

                targetGen =
                    vis
                        |> List.reverse
                        |> List.drop 1
                        |> List.head
                        |> Maybe.withDefault
                            (List.head Content.generators
                                |> Maybe.withDefault
                                    { id = 0
                                    , name = "PAPER HANDS"
                                    , shortName = "PAPER"
                                    , sprite = "gen_cursor"
                                    , baseCost = 15
                                    , baseCps = 0.2
                                    , blurb = ""
                                    }
                            )

                curOwned =
                    ownedCount targetGen.id baseModel

                bonusBtc =
                    max 15 (baseUnbuffedCps baseModel * 30)
            in
            ( { baseModel
                | owned = Dict.insert targetGen.id (curOwned + 1) baseModel.owned
                , btc = baseModel.btc + bonusBtc
                , runBtc = baseModel.runBtc + bonusBtc
                , lifetimeBtc = baseModel.lifetimeBtc + bonusBtc
                , toast =
                    Just
                        { title = "ETF APPROVED! FREE " ++ targetGen.shortName ++ "!"
                        , subtitle = "+1 " ++ targetGen.name ++ " & +" ++ Content.formatBtc bonusBtc ++ " BTC!"
                        , color = "#3be8ff"
                        , remaining = 3.5
                        }
              }
            , [ "meme_catch", "btc_buy" ]
            )

        _ ->
            -- RUG PULL... JK! BOUGHT THE DIP! 5x CPS for 16s
            ( { baseModel
                | fakeRugTimer = 0.85
                , buff =
                    Just
                        { kind = BuffBoughtDip
                        , label = "DIP BUY 5X"
                        , remaining = 16
                        , duration = 16
                        }
                , toast =
                    Just
                        { title = "RUG PULL... JK! BOUGHT DIP!"
                        , subtitle = "DIAMOND HANDS REWARDED: 5X BTC/SEC!"
                        , color = "#22e584"
                        , remaining = 3.8
                        }
              }
            , [ "rug_jk" ]
            )


handleBAction : Model -> ( Model, List String )
handleBAction model =
    case model.tab of
        TabMiners ->
            let
                vis =
                    visibleGenerators model

                idx =
                    clamp 0 (max 0 (List.length vis - 1)) model.minerCursor
            in
            case vis |> List.drop idx |> List.head of
                Just gen ->
                    let
                        ( qty, cost ) =
                            buyQuantityFor gen model
                    in
                    if model.btc >= cost then
                        let
                            curOwned =
                                ownedCount gen.id model

                            floater =
                                { text = "+" ++ String.fromInt qty ++ " " ++ gen.shortName
                                , x = 90
                                , y = 76
                                , vy = -22
                                , color = "#22e584"
                                , life = 1.0
                                , maxLife = 1.0
                                }
                        in
                        ( { model
                            | btc = max 0 (model.btc - cost)
                            , owned = Dict.insert gen.id (curOwned + qty) model.owned
                            , floaters = List.take 14 (floater :: model.floaters)
                          }
                        , [ "btc_buy" ]
                        )

                    else
                        ( model, [ "ui_locked" ] )

                Nothing ->
                    ( model, [ "ui_locked" ] )

        TabUpgrades ->
            let
                avail =
                    availableUpgrades model

                idx =
                    clamp 0 (max 0 (List.length avail - 1)) model.upgradeCursor
            in
            case avail |> List.drop idx |> List.head of
                Just upg ->
                    if model.btc >= upg.cost then
                        let
                            nextBought =
                                Set.insert upg.id model.boughtUpgrades

                            nextAvailCount =
                                List.length avail - 1

                            nextCur =
                                clamp 0 (max 0 (nextAvailCount - 1)) idx
                        in
                        ( { model
                            | btc = max 0 (model.btc - upg.cost)
                            , boughtUpgrades = nextBought
                            , upgradeCursor = nextCur
                            , toast =
                                Just
                                    { title = "UPGRADE: " ++ upg.name
                                    , subtitle = upg.desc ++ " - " ++ upg.blurb
                                    , color = "#ffd147"
                                    , remaining = 3.2
                                    }
                          }
                        , [ "btc_upgrade" ]
                        )

                    else
                        ( model, [ "ui_locked" ] )

                Nothing ->
                    ( model, [ "ui_locked" ] )

        TabFork ->
            let
                pending =
                    pendingForkChips model
            in
            if pending <= 0 then
                ( { model
                    | toast =
                        Just
                            { title = "NEED 100K LIFETIME BTC"
                            , subtitle = "KEEP MINING TO UNLOCK HARD FORK!"
                            , color = "#ff3b5c"
                            , remaining = 2.6
                            }
                  }
                , [ "ui_locked" ]
                )

            else if model.forkConfirmTimer <= 0 then
                ( { model
                    | forkConfirmTimer = 4.0
                    , toast =
                        Just
                            { title = "PRESS [B] AGAIN TO FORK!"
                            , subtitle = "RESETS RIGS FOR +" ++ String.fromInt pending ++ " CHIPS (+" ++ String.fromInt (pending * 25) ++ "%)"
                            , color = "#ffd147"
                            , remaining = 4.0
                            }
                  }
                , [ "ui_open" ]
                )

            else
                let
                    newForkCount =
                        model.forkCount + 1

                    newChips =
                        model.forkChips + pending

                    chainName =
                        Content.chainNameForForks newForkCount
                in
                ( { model
                    | btc = 0
                    , runBtc = 0
                    , owned = Dict.empty
                    , boughtUpgrades = Set.empty
                    , forkCount = newForkCount
                    , forkChips = newChips
                    , forkConfirmTimer = 0
                    , minerCursor = 0
                    , upgradeCursor = 0
                    , buff = Nothing
                    , goldenMeme = Nothing
                    , nextMemeTimer = 15
                    , toast =
                        Just
                            { title = "HARD FORK: " ++ chainName ++ "!"
                            , subtitle = "NOW +" ++ String.fromInt (newChips * 25) ++ "% PERMANENT OUTPUT!"
                            , color = "#b86bff"
                            , remaining = 4.5
                            }
                  }
                , [ "fork_boom" ]
                )


checkTrophies : Model -> ( Model, List String )
checkTrophies model =
    let
        cps =
            totalCps model

        checks =
            [ ( 0, model.totalClicks >= 1 )
            , ( 1, model.totalClicks >= 100 )
            , ( 2, totalOwnedGenerators model >= 10 )
            , ( 3, model.lifetimeBtc >= 10000 )
            , ( 4, model.memesCaught >= 1 )
            , ( 5, ownedCount 3 model >= 1 )
            , ( 6, cps >= 1000 )
            , ( 7, model.lifetimeBtc >= 1000000 )
            , ( 8, ownedCount 6 model >= 1 )
            , ( 9, model.forkCount >= 1 )
            , ( 10, model.lifetimeBtc >= 1000000000 )
            , ( 11, model.lifetimeBtc >= 100000000000 )
            ]

        newlyUnlocked =
            checks
                |> List.filterMap
                    (\( tid, cond ) ->
                        if cond && not (Set.member tid model.unlockedTrophies) then
                            Just tid

                        else
                            Nothing
                    )
    in
    case newlyUnlocked of
        [] ->
            ( model, [] )

        firstId :: _ ->
            let
                nextSet =
                    List.foldl Set.insert model.unlockedTrophies newlyUnlocked

                trophyName =
                    Content.trophies
                        |> List.filter (\t -> t.id == firstId)
                        |> List.head
                        |> Maybe.map .name
                        |> Maybe.withDefault "MEME LEGEND"
            in
            ( { model
                | unlockedTrophies = nextSet
                , toast =
                    Just
                        { title = "TROPHY: " ++ trophyName ++ "!"
                        , subtitle = "+4% PERMANENT COPIUM BONUS!"
                        , color = "#ffd147"
                        , remaining = 3.2
                        }
              }
            , [ "trophy" ]
            )



-- THEME PALETTES (matching GAYMBOIII OS colorways)


paletteFor : String -> Palette
paletteFor theme =
    case theme of
        "teal" ->
            { bg = "#061916"
            , headerBg = "#0a2722"
            , headerBorder = "#1b6b5c"
            , tickerBg = "#04120f"
            , panelBg = "#08201c"
            , panelAlt = "#0d2d27"
            , panelBorder = "#1d5d50"
            , rowBg = "#0b2621"
            , rowSelBg = "#144239"
            , rowSelBorder = "#3ee6c4"
            , accent = "#2dd4bf"
            , accentBright = "#5eead4"
            , gold = "#f7931a"
            , goldBright = "#ffd147"
            , green = "#22e584"
            , red = "#ff3b5c"
            , textPrimary = "#f0fdf9"
            , textMuted = "#7fb2a8"
            , footerBg = "#051411"
            }

        "ruby" ->
            { bg = "#19070e"
            , headerBg = "#2b0c18"
            , headerBorder = "#7d2240"
            , tickerBg = "#12040a"
            , panelBg = "#210912"
            , panelAlt = "#2f0e1b"
            , panelBorder = "#691d36"
            , rowBg = "#270b16"
            , rowSelBg = "#451326"
            , rowSelBorder = "#ff6b94"
            , accent = "#ff477e"
            , accentBright = "#ff85a9"
            , gold = "#f7931a"
            , goldBright = "#ffd147"
            , green = "#22e584"
            , red = "#ff3b5c"
            , textPrimary = "#fff1f5"
            , textMuted = "#b87a8d"
            , footerBg = "#14050b"
            }

        "stealth" ->
            { bg = "#0d0f14"
            , headerBg = "#161a24"
            , headerBorder = "#3a4358"
            , tickerBg = "#080a0e"
            , panelBg = "#12161f"
            , panelAlt = "#1b202e"
            , panelBorder = "#31394d"
            , rowBg = "#161b26"
            , rowSelBg = "#262f42"
            , rowSelBorder = "#8fb3ff"
            , accent = "#6d9cff"
            , accentBright = "#a3c0ff"
            , gold = "#f7931a"
            , goldBright = "#ffd147"
            , green = "#22e584"
            , red = "#ff3b5c"
            , textPrimary = "#f4f6fb"
            , textMuted = "#8893ab"
            , footerBg = "#090b10"
            }

        "forest" ->
            { bg = "#09170b"
            , headerBg = "#102813"
            , headerBorder = "#2c6b34"
            , tickerBg = "#061007"
            , panelBg = "#0d200f"
            , panelAlt = "#143017"
            , panelBorder = "#26592d"
            , rowBg = "#102613"
            , rowSelBg = "#1c4521"
            , rowSelBorder = "#5ae86b"
            , accent = "#38d955"
            , accentBright = "#78f08c"
            , gold = "#f7931a"
            , goldBright = "#ffd147"
            , green = "#22e584"
            , red = "#ff3b5c"
            , textPrimary = "#f0fdf1"
            , textMuted = "#80b085"
            , footerBg = "#071208"
            }

        _ ->
            -- Classic GAYMBOIII Dark Purple
            { bg = "#120a21"
            , headerBg = "#1e1136"
            , headerBorder = "#5c33a6"
            , tickerBg = "#0b0614"
            , panelBg = "#170d2b"
            , panelAlt = "#231440"
            , panelBorder = "#4c298a"
            , rowBg = "#1b1033"
            , rowSelBg = "#321c5c"
            , rowSelBorder = "#b86bff"
            , accent = "#9e54ff"
            , accentBright = "#caa0ff"
            , gold = "#f7931a"
            , goldBright = "#ffd147"
            , green = "#22e584"
            , red = "#ff3b5c"
            , textPrimary = "#f7f2ff"
            , textMuted = "#9b85bf"
            , footerBg = "#0d0719"
            }



-- RENDERING (384x240 LOGICAL PIXEL CANVAS)


emitFrame : Model -> List String -> Cmd Msg
emitFrame model sfx =
    let
        pal =
            paletteFor model.theme

        draws =
            case model.phase of
                Title ->
                    renderTitle pal model

                Playing ->
                    renderPlaying pal model
    in
    Ports.frame
        (E.object
            [ ( "draws", E.list identity draws )
            , ( "sfx", E.list E.string sfx )
            , ( "muted", E.bool False )
            ]
        )


renderTitle : Palette -> Model -> List E.Value
renderTitle pal model =
    let
        bob =
            sin (model.time * 3.2) * 4.5

        coinScale =
            2.65 + sin (model.time * 4.0) * 0.12

        orbitRadius =
            64.0

        orbitIcons =
            [ "gen_cursor", "gen_pizza", "gen_gpu", "gen_volcano", "gen_laser", "gen_lambo", "rocket", "gen_ghost" ]

        orbitDraws =
            orbitIcons
                |> List.indexedMap
                    (\i sp ->
                        let
                            ang =
                                model.time * 0.8 + toFloat i * (2 * pi / 8)

                            ox =
                                192 + cos ang * orbitRadius * 1.55

                            oy =
                                126 + sin ang * orbitRadius * 0.65
                        in
                        drawSprite sp ox oy 2 False False 1.4
                    )

        ctaPulse =
            if modBy 2 (floor (model.time * 2.8)) == 0 then
                pal.goldBright

            else
                pal.textPrimary
    in
    [ drawRect 0 0 384 240 pal.bg ]
        ++ renderCandlesBackground pal 0 0 384 240 model.candles
        ++ [ drawAlpha 0.18
           , drawCircle 192 126 54 pal.gold True
           , drawAlpha 1.0
           ]
        ++ orbitDraws
        ++ [ drawSprite "btc_coin" 192 (124 + bob) 2 False False coinScale
           , drawRect 0 0 384 44 pal.headerBg
           , drawRect 0 44 384 2 pal.gold
           , drawText "HODL CLICKER" 192 8 pal.goldBright 1 3
           , drawText "NUMBER GO UP SIMULATOR" 192 33 pal.accentBright 1 1
           , drawRect 42 184 300 22 pal.panelBg
           , drawRect 42 184 300 1 pal.gold
           , drawRect 42 205 300 1 pal.gold
           ]
        ++ drawButtonCap 118 190 "A" btnColorA
        ++ [ drawText "START MINING" 135 191 ctaPulse 0 1
           , drawText "1 BTC = 1 BTC   *   NOT FINANCIAL ADVICE" 192 218 pal.textMuted 1 1
           ]


renderPlaying : Palette -> Model -> List E.Value
renderPlaying pal model =
    let
        cps =
            totalCps model

        cPow =
            clickPower model

        bgOverlay =
            if model.fakeRugTimer > 0 then
                [ drawAlpha 0.45
                , drawRect 0 0 384 240 pal.red
                , drawAlpha 1.0
                , drawRect 26 94 332 42 "#24040a"
                , drawRect 26 94 332 2 pal.red
                , drawRect 26 134 332 2 pal.red
                , drawText "RUG PULL DETECTED!!" 192 103 pal.red 1 2
                , drawText "...JK! DIAMOND HANDS BUY THE DIP!" 192 122 pal.goldBright 1 1
                ]

            else
                []
    in
    [ drawRect 0 0 384 240 pal.bg ]
        ++ renderHeader pal cps model
        ++ renderTicker pal cps model
        ++ renderLeftPane pal cps cPow model
        ++ renderRightPane pal model
        ++ [ drawRect 180 31 2 194 pal.panelBorder ]
        ++ renderFooter pal model
        ++ bgOverlay


renderHeader : Palette -> Float -> Model -> List E.Value
renderHeader pal cps model =
    let
        leftTitle =
            case model.buff of
                Just b ->
                    let
                        secs =
                            String.fromInt (ceiling b.remaining) ++ "S"
                    in
                    [ drawRect 4 2 172 15 pal.panelAlt
                    , drawRect 4 2 172 1 pal.green
                    , drawRect 4 16 172 1 pal.green
                    , drawSprite "rocket" 12 9 2 False False 1.0
                    , drawText (b.label ++ " " ++ secs) 22 6 pal.green 0 1
                    ]

                Nothing ->
                    [ drawSprite "btc_mini" 10 9 2 False False 1.2
                    , drawText "HODL CLICKER" 20 6 pal.goldBright 0 1
                    ]

        forkLabel =
            if model.forkChips > 0 then
                "CHIPS:" ++ String.fromInt model.forkChips ++ "  "

            else
                ""

        rateText =
            forkLabel ++ Content.formatRate cps ++ " BTC/S"

        bgmTag =
            if model.musicOn then
                "BGM:ON"

            else
                "BGM:OFF"
    in
    [ drawRect 0 0 384 18 pal.headerBg
    , drawRect 0 18 384 1 pal.headerBorder
    ]
        ++ leftTitle
        ++ [ drawText rateText 330 6 pal.accentBright 2 1
           , drawText bgmTag 380 6 pal.textMuted 2 1
           ]


renderTicker : Palette -> Float -> Model -> List E.Value
renderTicker pal cps model =
    let
        headlines =
            Content.newsForCps cps

        curHeadline =
            headlines
                |> List.drop (modBy (max 1 (List.length headlines)) model.tickerIdx)
                |> List.head
                |> Maybe.withDefault "NEWS: 1 BTC = 1 BTC"

        tx =
            386.0 - model.tickerScroll
    in
    [ drawRect 0 19 384 11 pal.tickerBg
    , drawRect 0 30 384 1 pal.panelBorder
    , drawText curHeadline tx 21 pal.gold 0 1
    ]


renderLeftPane : Palette -> Float -> Float -> Model -> List E.Value
renderLeftPane pal cps cPow model =
    let
        btcText =
            Content.formatBtc model.btc ++ " BTC"

        btcScale =
            if String.length btcText <= 11 then
                2.0

            else
                1.0

        btcY =
            if btcScale > 1.5 then
                37

            else
                41

        subLine =
            "+" ++ Content.formatRate cps ++ "/S  +" ++ Content.formatBtc cPow ++ "/TAP"

        -- Giant Bitcoin squish & bob
        bob =
            sin (model.time * 3.0) * 3.0

        coinScale =
            2.35 + model.coinSquish * 0.42

        coinX =
            90.0

        coinY =
            132.0 + bob

        -- Orbiting owned generators around the coin!
        ownedSprites =
            Content.generators
                |> List.filterMap
                    (\g ->
                        if ownedCount g.id model > 0 then
                            Just g.sprite

                        else
                            Nothing
                    )

        orbitCount =
            List.length ownedSprites

        orbitDraws =
            ownedSprites
                |> List.indexedMap
                    (\i sp ->
                        let
                            ang =
                                model.time * 0.95 + toFloat i * (2 * pi / toFloat (max 1 orbitCount))

                            ox =
                                coinX + cos ang * 56.0

                            oy =
                                132.0 + sin ang * 44.0
                        in
                        drawSprite sp ox oy 2 False False 1.15
                    )

        -- FOMO combo bar
        fomoColor =
            if model.fomoHeat >= 0.85 then
                pal.red

            else if model.fomoHeat >= 0.5 then
                pal.goldBright

            else
                pal.accent

        fomoLabel =
            if model.fomoHeat >= 0.85 then
                "MEGA FOMO 3X!"

            else if model.fomoHeat >= 0.5 then
                "FOMO BOOST 2X!"

            else
                "FOMO METER"

        -- Mine button badge lights up on press
        minePressed =
            model.pad.a || model.pad.y

        mineBg =
            if minePressed then
                pal.gold

            else
                pal.panelAlt

        mineTextCol =
            if minePressed then
                "#120c1c"

            else
                pal.goldBright

        -- Golden meme drop overlay
        memeDraws =
            case model.goldenMeme of
                Just gm ->
                    let
                        pulse =
                            1.3 + sin (model.time * 12.0) * 0.18

                        pct =
                            clamp 0 1 (gm.remaining / max 0.1 gm.duration)

                        gx =
                            gm.x

                        gy =
                            gm.y + sin (model.time * 5.0) * 4.0
                    in
                    [ drawAlpha 0.32
                    , drawCircle gx gy 18 pal.goldBright True
                    , drawAlpha 1.0
                    , drawSprite "golden_meme" gx gy 2 False False pulse
                    , drawRect (gx - 31) (gy + 12) 62 14 "#120c1c"
                    , drawRect (gx - 31) (gy + 12) 62 1 pal.goldBright
                    , drawRect (gx - 30) (gy + 24) (60 * pct) 2 pal.green
                    ]
                        ++ drawButtonCap (round (gx - 26)) (round (gy + 14)) "X" btnColorX
                        ++ [ drawText "CATCH!" (gx - 12) (gy + 15) pal.goldBright 0 1 ]

                Nothing ->
                    []

        -- Sparks & floating numbers
        sparkDraws =
            List.map
                (\sp -> drawRect sp.x sp.y 3 3 sp.color)
                model.sparks

        floaterDraws =
            List.map
                (\fl -> drawText fl.text fl.x fl.y fl.color 1 1)
                model.floaters

        auraColor =
            case model.buff of
                Just b ->
                    case b.kind of
                        BuffPumpClick ->
                            pal.red

                        BuffBullRun ->
                            pal.green

                        _ ->
                            pal.accentBright

                Nothing ->
                    pal.gold
    in
    renderCandlesBackground pal 0 31 180 194 model.candles
        ++ [ -- Top BTC readout panel
             drawRect 4 33 172 34 pal.panelBg
           , drawRect 4 33 172 1 pal.panelBorder
           , drawRect 4 66 172 1 pal.panelBorder
           , drawText btcText 90 btcY pal.goldBright 1 btcScale
           , drawText subLine 90 56 pal.textMuted 1 1

           -- Subtle coin glow ring
           , drawAlpha 0.18
           , drawCircle coinX 132 42 auraColor True
           , drawAlpha 0.35
           , drawCircle coinX 132 46 auraColor False
           , drawAlpha 1.0
           ]
        ++ orbitDraws
        ++ [ drawSprite "btc_coin" coinX coinY 2 False (model.coinFlash > 0.1) coinScale ]
        ++ sparkDraws
        ++ floaterDraws
        ++ memeDraws
        ++ [ -- FOMO Meter bar
             drawRect 12 189 156 12 pal.panelBg
           , drawRect 12 189 156 1 pal.panelBorder
           , drawRect 13 190 (154 * model.fomoHeat) 10 fomoColor
           , drawText fomoLabel 90 192 pal.textPrimary 1 1

           -- Big A/Y MINE button badge with color-coded physical RG35XX Pro caps
           , drawRect 12 204 156 17 mineBg
           , drawRect 12 204 156 1 pal.goldBright
           , drawRect 12 220 156 1 pal.goldBright
           , drawRect 12 204 1 17 pal.goldBright
           , drawRect 167 204 1 17 pal.goldBright
           ]
        ++ drawButtonCap 24 208 "A" btnColorA
        ++ drawButtonCap 38 208 "Y" btnColorY
        ++ [ drawText "MINE BITCOIN!" 54 209 mineTextCol 0 1 ]


renderCandlesBackground : Palette -> Float -> Float -> Float -> Float -> List Float -> List E.Value
renderCandlesBackground pal x0 y0 w h candles =
    let
        count =
            max 1 (List.length candles)

        slotW =
            w / toFloat count

        pairs =
            List.map2 Tuple.pair candles (List.drop 1 candles ++ [ 0.6 ])
    in
    drawAlpha 0.22
        :: List.indexedMap
            (\i ( prevV, curV ) ->
                let
                    cx =
                        x0 + toFloat i * slotW + 2

                    cw =
                        max 3 (slotW - 4)

                    topV =
                        max prevV curV

                    botV =
                        min prevV curV

                    cy =
                        y0 + h * (1.0 - topV)

                    ch =
                        max 6 (h * (topV - botV) + 10)

                    col =
                        if curV >= prevV then
                            pal.green

                        else
                            pal.red
                in
                drawRect cx cy cw ch col
            )
            pairs
        ++ [ drawAlpha 1.0 ]


renderRightPane : Palette -> Model -> List E.Value
renderRightPane pal model =
    let
        upgReady =
            affordableUpgradeCount model

        upgLabel =
            if upgReady > 0 then
                "UPGR(" ++ String.fromInt upgReady ++ ")"

            else
                "UPGR"

        pendingChips =
            pendingForkChips model

        forkLabel =
            if pendingChips > 0 then
                "FORK!"

            else
                "FORK"

        drawTab x w label active hasAlert =
            let
                bg =
                    if active then
                        pal.rowSelBg

                    else
                        pal.panelBg

                border =
                    if active then
                        pal.goldBright

                    else
                        pal.panelBorder

                txtCol =
                    if active then
                        pal.goldBright

                    else if hasAlert then
                        pal.green

                    else
                        pal.textMuted
            in
            [ drawRect x 32 w 15 bg
            , drawRect x 32 w 1 border
            , drawRect x 46 w 1 border
            , drawRect x 32 1 15 border
            , drawRect (x + w - 1) 32 1 15 border
            , drawText label (x + w / 2) 36 txtCol 1 1
            ]

        tabHeader =
            drawTab 184 64 "MINERS" (model.tab == TabMiners) False
                ++ drawTab 250 66 upgLabel (model.tab == TabUpgrades) (upgReady > 0)
                ++ drawTab 318 63 forkLabel (model.tab == TabFork) (pendingChips > 0)

        tabBody =
            case model.tab of
                TabMiners ->
                    renderMinersTab pal model

                TabUpgrades ->
                    renderUpgradesTab pal model

                TabFork ->
                    renderForkTab pal model
    in
    [ drawRect 182 31 202 194 pal.panelBg ]
        ++ tabHeader
        ++ tabBody


renderMinersTab : Palette -> Model -> List E.Value
renderMinersTab pal model =
    let
        vis =
            visibleGenerators model

        totalVis =
            List.length vis

        cur =
            clamp 0 (max 0 (totalVis - 1)) model.minerCursor

        windowSize =
            4

        startIdx =
            clamp 0 (max 0 (totalVis - windowSize)) (cur - 1)

        slice =
            vis
                |> List.drop startIdx
                |> List.take windowSize

        modeLabel =
            case model.buyMode of
                Buy1 ->
                    "QTY:X1"

                Buy10 ->
                    "QTY:X10"

                BuyMax ->
                    "QTY:MAX"

        selectedGen =
            vis |> List.drop cur |> List.head

        blurbText =
            selectedGen |> Maybe.map .blurb |> Maybe.withDefault "BUY RIGS TO AUTO-MINE BTC!"

        rows =
            slice
                |> List.indexedMap
                    (\slotIdx gen ->
                        let
                            absIdx =
                                startIdx + slotIdx

                            isSel =
                                absIdx == cur

                            y =
                                60 + toFloat slotIdx * 34

                            owned =
                                ownedCount gen.id model

                            ( qty, cost ) =
                                buyQuantityFor gen model

                            canAfford =
                                model.btc >= cost

                            eachCps =
                                generatorCps gen model

                            rowBg =
                                if isSel then
                                    pal.rowSelBg

                                else
                                    pal.rowBg

                            bdr =
                                if isSel then
                                    if canAfford then
                                        pal.goldBright

                                    else
                                        pal.rowSelBorder

                                else
                                    pal.panelBorder

                            nameCol =
                                if canAfford then
                                    pal.goldBright

                                else if owned > 0 then
                                    pal.textPrimary

                                else
                                    pal.textMuted

                            costCol =
                                if canAfford then
                                    pal.green

                                else
                                    pal.red

                            qtyPrefix =
                                if qty > 1 then
                                    "X" ++ String.fromInt qty ++ " "

                                else
                                    ""

                            costStr =
                                qtyPrefix ++ Content.formatBtc cost ++ " BTC"

                            cpsStr =
                                "+" ++ Content.formatRate eachCps ++ "/S"
                        in
                        [ drawRect 185 y 195 31 rowBg
                        , drawRect 185 y 195 1 bdr
                        , drawRect 185 (y + 30) 195 1 bdr
                        , drawRect 185 y 1 31 bdr
                        , drawRect 379 y 1 31 bdr
                        , drawSprite gen.sprite 197 (y + 15) 2 False False 1.6
                        , drawText gen.name 210 (y + 5) nameCol 0 1
                        , drawText ("X" ++ String.fromInt owned) 375 (y + 5) pal.accentBright 2 1
                        , drawText costStr 210 (y + 18) costCol 0 1
                        , drawText cpsStr 375 (y + 18) pal.textMuted 2 1
                        ]
                            ++ (if isSel && canAfford then
                                    [ drawRect 308 (y + 3) 36 11 pal.green ]
                                        ++ drawButtonCap 310 (round y + 4) "B" btnColorB
                                        ++ [ drawText "BUY" 323 (y + 5) "#0a1c12" 0 1 ]

                                else
                                    []
                               )
                    )
                |> List.concat

        scrollHint =
            String.fromInt (cur + 1) ++ "/" ++ String.fromInt totalVis
    in
    [ drawText ("RIGS " ++ scrollHint) 186 50 pal.textMuted 0 1
    , drawText (modeLabel ++ " [SEL]") 379 50 pal.accentBright 2 1
    ]
        ++ rows
        ++ [ -- Flavor blurb box at bottom of right pane
             drawRect 185 198 195 23 pal.panelAlt
           , drawRect 185 198 195 1 pal.panelBorder
           , drawText blurbText 282 206 pal.textPrimary 1 1
           ]


renderUpgradesTab : Palette -> Model -> List E.Value
renderUpgradesTab pal model =
    let
        avail =
            availableUpgrades model

        totalAvail =
            List.length avail

        boughtCount =
            Set.size model.boughtUpgrades

        totalUpgrades =
            List.length Content.upgrades

        header =
            [ drawText ("BOUGHT " ++ String.fromInt boughtCount ++ "/" ++ String.fromInt totalUpgrades) 186 50 pal.textMuted 0 1 ]
                ++ drawButtonCap 345 48 "B" btnColorB
                ++ [ drawText "BUY" 359 50 pal.goldBright 0 1 ]
    in
    if totalAvail == 0 then
        header
            ++ [ drawRect 188 86 189 68 pal.panelAlt
               , drawRect 188 86 189 1 pal.panelBorder
               , drawText "NO UPGRADES READY!" 282 104 pal.goldBright 1 1
               , drawText "CLICK MORE & BUY RIGS" 282 122 pal.textMuted 1 1
               , drawText "TO UNLOCK MEME TECH!" 282 134 pal.textMuted 1 1
               ]

    else
        let
            cur =
                clamp 0 (totalAvail - 1) model.upgradeCursor

            windowSize =
                4

            startIdx =
                clamp 0 (max 0 (totalAvail - windowSize)) (cur - 1)

            slice =
                avail |> List.drop startIdx |> List.take windowSize

            selectedUpg =
                avail |> List.drop cur |> List.head

            blurbText =
                selectedUpg |> Maybe.map .blurb |> Maybe.withDefault ""

            rows =
                slice
                    |> List.indexedMap
                        (\slotIdx upg ->
                            let
                                absIdx =
                                    startIdx + slotIdx

                                isSel =
                                    absIdx == cur

                                y =
                                    60 + toFloat slotIdx * 34

                                canAfford =
                                    model.btc >= upg.cost

                                rowBg =
                                    if isSel then
                                        pal.rowSelBg

                                    else
                                        pal.rowBg

                                bdr =
                                    if isSel then
                                        if canAfford then
                                            pal.goldBright

                                        else
                                            pal.rowSelBorder

                                    else
                                        pal.panelBorder

                                costCol =
                                    if canAfford then
                                        pal.green

                                    else
                                        pal.red
                            in
                            [ drawRect 185 y 195 31 rowBg
                            , drawRect 185 y 195 1 bdr
                            , drawRect 185 (y + 30) 195 1 bdr
                            , drawRect 185 y 1 31 bdr
                            , drawRect 379 y 1 31 bdr
                            , drawSprite upg.sprite 197 (y + 15) 2 False False 1.5
                            , drawText upg.name 210 (y + 5) pal.goldBright 0 1
                            , drawText upg.desc 210 (y + 18) pal.accentBright 0 1
                            , drawText (Content.formatBtc upg.cost) 375 (y + 5) costCol 2 1
                            ]
                                ++ (if isSel && canAfford then
                                        [ drawRect 337 (y + 16) 38 11 pal.green ]
                                            ++ drawButtonCap 339 (round y + 17) "B" btnColorB
                                            ++ [ drawText "GET" 352 (y + 18) "#0a1c12" 0 1 ]

                                    else
                                        []
                                   )
                        )
                    |> List.concat
        in
        header
            ++ rows
            ++ [ drawRect 185 198 195 23 pal.panelAlt
               , drawRect 185 198 195 1 pal.panelBorder
               , drawText blurbText 282 206 pal.textPrimary 1 1
               ]


renderForkTab : Palette -> Model -> List E.Value
renderForkTab pal model =
    let
        chainName =
            Content.chainNameForForks model.forkCount

        pending =
            pendingForkChips model

        milkPct =
            Set.size model.unlockedTrophies * 4

        forkBtnBg =
            if model.forkConfirmTimer > 0 then
                pal.red

            else if pending > 0 then
                pal.green

            else
                pal.rowBg

        forkBtnText =
            if model.forkConfirmTimer > 0 then
                "[B] CONFIRM HARD FORK!"

            else if pending > 0 then
                "[B] HARD FORK (+" ++ String.fromInt pending ++ " CHIPS)"

            else
                "FORK AT 100K LIFETIME BTC"

        forkBtnCol =
            if pending > 0 then
                "#0a1c12"

            else
                pal.textMuted

        -- Scrollable Trophy List below the Fork Card
        totalTrophies =
            List.length Content.trophies

        cur =
            clamp 0 (max 0 (totalTrophies - 1)) model.trophyCursor

        windowSize =
            3

        startIdx =
            clamp 0 (max 0 (totalTrophies - windowSize)) (cur - 1)

        slice =
            Content.trophies |> List.drop startIdx |> List.take windowSize

        trophyRows =
            slice
                |> List.indexedMap
                    (\slotIdx tr ->
                        let
                            absIdx =
                                startIdx + slotIdx

                            isSel =
                                absIdx == cur

                            unlocked =
                                Set.member tr.id model.unlockedTrophies

                            y =
                                134 + toFloat slotIdx * 29

                            bg =
                                if isSel then
                                    pal.rowSelBg

                                else
                                    pal.rowBg

                            bdr =
                                if isSel then
                                    pal.rowSelBorder

                                else
                                    pal.panelBorder

                            sp =
                                if unlocked then
                                    "trophy_gold"

                                else
                                    "trophy_lock"

                            nameCol =
                                if unlocked then
                                    pal.goldBright

                                else
                                    pal.textMuted
                        in
                        [ drawRect 185 y 195 26 bg
                        , drawRect 185 y 195 1 bdr
                        , drawRect 185 (y + 25) 195 1 bdr
                        , drawSprite sp 197 (y + 13) 2 False False 1.4
                        , drawText tr.name 209 (y + 4) nameCol 0 1
                        , drawText tr.subtitle 209 (y + 15) pal.textMuted 0 1
                        ]
                    )
                |> List.concat
    in
    [ -- Chain & Prestige Card
      drawRect 185 50 195 66 pal.panelAlt
    , drawRect 185 50 195 1 pal.gold
    , drawRect 185 115 195 1 pal.gold
    , drawText chainName 282 54 pal.goldBright 1 1
    , drawText ("LIFE: " ++ Content.formatBtc model.lifetimeBtc ++ " BTC") 190 66 pal.textPrimary 0 1
    , drawText ("TAPS: " ++ String.fromInt model.totalClicks) 375 66 pal.accentBright 2 1
    , drawText ("CHIPS: " ++ String.fromInt model.forkChips ++ " (+" ++ String.fromInt (model.forkChips * 25) ++ "%)") 190 78 pal.textPrimary 0 1
    , drawText ("MILK: +" ++ String.fromInt milkPct ++ "%") 375 78 pal.goldBright 2 1
    , drawText ("MEMES CAUGHT: " ++ String.fromInt model.memesCaught) 190 90 pal.textMuted 0 1
    , drawRect 190 100 185 13 forkBtnBg
    , drawText forkBtnText 282 103 forkBtnCol 1 1

    -- Trophies header
    , drawText ("TROPHIES " ++ String.fromInt (Set.size model.unlockedTrophies) ++ "/" ++ String.fromInt totalTrophies) 186 122 pal.goldBright 0 1
    , drawText "[UP/DN] SCROLL" 379 122 pal.textMuted 2 1
    ]
        ++ trophyRows


renderFooter : Palette -> Model -> List E.Value
renderFooter pal model =
    case model.toast of
        Just t ->
            let
                combined =
                    t.title ++ " - " ++ t.subtitle

                line =
                    if String.length combined <= 62 then
                        combined

                    else
                        String.left 62 t.title
            in
            [ drawRect 0 224 384 16 "#180d2e"
            , drawRect 0 224 384 1 t.color
            , drawText line 192 229 t.color 1 1
            ]

        Nothing ->
            [ drawRect 0 224 384 16 pal.footerBg
            , drawRect 0 224 384 1 pal.panelBorder
            ]
                ++ drawButtonCap 6 227 "A" btnColorA
                ++ drawButtonCap 18 227 "Y" btnColorY
                ++ [ drawText "MINE" 31 229 pal.textMuted 0 1 ]
                ++ drawButtonCap 60 227 "B" btnColorB
                ++ [ drawText "BUY" 73 229 pal.textMuted 0 1 ]
                ++ drawButtonCap 96 227 "X" btnColorX
                ++ [ drawText "MEME  [L/R]TAB [SEL]QTY [ST]BGM" 109 229 pal.textMuted 0 1 ]


-- PHYSICAL RG35XX PRO FACE-BUTTON CAP ICONOGRAPHY (matching btnprompt.go & Flag Quiz)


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


drawButtonCap : Int -> Int -> String -> String -> List E.Value
drawButtonCap x y ch col =
    [ drawRect (toFloat (x + 1)) (toFloat y) 9 9 "#5E6270"
    , drawRect (toFloat x) (toFloat (y + 1)) 11 7 "#5E6270"
    , drawRect (toFloat (x + 1)) (toFloat (y + 1)) 9 7 "#121318"
    , drawText ch (toFloat (x + 3)) (toFloat (y + 1)) col 0 1
    ]



-- DRAW PRIMITIVE ENCODERS


drawRect : Float -> Float -> Float -> Float -> String -> E.Value
drawRect x y w h col =
    E.list identity
        [ E.string "r"
        , E.float x
        , E.float y
        , E.float w
        , E.float h
        , E.string col
        ]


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



-- GAMEPAD DECODER & SUBSCRIPTIONS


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
