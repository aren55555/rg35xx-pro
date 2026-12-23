module Content exposing
    ( GeneratorDef
    , TrophyDef
    , UpgradeDef
    , UpgradeEffect(..)
    , UpgradeUnlock(..)
    , chainNameForForks
    , formatBtc
    , formatRate
    , generatorCost
    , generatorBulkCost
    , generators
    , newsForCps
    , trophies
    , upgrades
    )

{-| All Bitcoin meme generators, upgrades, trophies, shitpost news headlines,
and Cookie-Clicker-style exponential cost / number-formatting math.
-}


type alias GeneratorDef =
    { id : Int
    , name : String
    , shortName : String
    , sprite : String
    , baseCost : Float
    , baseCps : Float
    , blurb : String
    }


type UpgradeEffect
    = ClickMult Float
    | ClickMultAndCpsPct Float Float -- (clickMult, extra pct of CPS added to click)
    | GenMult Int Float -- (generator id, multiplier)
    | GlobalCpsMult Float
    | MemeBoost


type UpgradeUnlock
    = UnlockAlways
    | UnlockTotalClicks Int
    | UnlockLifetimeBtc Float
    | UnlockGenOwned Int Int -- (gen id, min owned)
    | UnlockMemesCaught Int


type alias UpgradeDef =
    { id : Int
    , name : String
    , desc : String
    , blurb : String
    , cost : Float
    , sprite : String
    , effect : UpgradeEffect
    , unlock : UpgradeUnlock
    }


type alias TrophyDef =
    { id : Int
    , name : String
    , subtitle : String
    }


generators : List GeneratorDef
generators =
    [ { id = 0
      , name = "PAPER HANDS"
      , shortName = "PAPER"
      , sprite = "gen_cursor"
      , baseCost = 15
      , baseCps = 0.2
      , blurb = "TAPS A FOR YOU. PANICS AT -1%."
      }
    , { id = 1
      , name = "MOM'S LAPTOP"
      , shortName = "LAPTOP"
      , sprite = "gen_laptop"
      , baseCost = 100
      , baseCps = 1.5
      , blurb = "FAN SOUNDS LIKE A BOEING 747."
      }
    , { id = 2
      , name = "PIZZA GUY"
      , shortName = "PIZZA"
      , sprite = "gen_pizza"
      , baseCost = 1100
      , baseCps = 10
      , blurb = "TRADED 2 PIES FOR 10K BTC."
      }
    , { id = 3
      , name = "GPU SAUNA"
      , shortName = "GPUS"
      , sprite = "gen_gpu"
      , baseCost = 12000
      , baseCps = 55
      , blurb = "47 RTX CARDS IN A STUDIO APT."
      }
    , { id = 4
      , name = "SHILL PODCAST"
      , shortName = "PODCAST"
      , sprite = "gen_mic"
      , baseCost = 130000
      , baseCps = 280
      , blurb = "BRO TRUST ME ZOOM OUT."
      }
    , { id = 5
      , name = "BOAT ACCIDENT"
      , shortName = "BOAT"
      , sprite = "gen_boat"
      , baseCost = 1400000
      , baseCps = 1500
      , blurb = "OOPS DROPPED MY LEDGER."
      }
    , { id = 6
      , name = "VOLCANO RIG"
      , shortName = "VOLCANO"
      , sprite = "gen_volcano"
      , baseCost = 20000000
      , baseCps = 8200
      , blurb = "POWERED BY LAVA AND COPIUM."
      }
    , { id = 7
      , name = "LASER EYES"
      , shortName = "LASERS"
      , sprite = "gen_laser"
      , baseCost = 330000000
      , baseCps = 46000
      , blurb = "VIOLATES FAA AIRSPACE."
      }
    , { id = 8
      , name = "MOON LAMBO"
      , shortName = "LAMBO"
      , sprite = "gen_lambo"
      , baseCost = 5100000000
      , baseCps = 275000
      , blurb = "ZERO-G DRIFTING TO MARS."
      }
    , { id = 9
      , name = "SATOSHI GHOST"
      , shortName = "SATOSHI"
      , sprite = "gen_ghost"
      , baseCost = 75000000000
      , baseCps = 1700000
      , blurb = "MINES FROM THE 5TH DIMENSION."
      }
    ]


upgrades : List UpgradeDef
upgrades =
    [ { id = 0
      , name = "DIAMOND HANDS"
      , desc = "2X CLICK POWER"
      , blurb = "NEVER SELLING EVEN AT ZERO."
      , cost = 50
      , sprite = "btc_mini"
      , effect = ClickMult 2
      , unlock = UnlockTotalClicks 10
      }
    , { id = 1
      , name = "STRONGER WRISTS"
      , desc = "PAPER HANDS 2X"
      , blurb = "STOPPED CHECKING 1M CHARTS."
      , cost = 100
      , sprite = "gen_cursor"
      , effect = GenMult 0 2
      , unlock = UnlockGenOwned 0 1
      }
    , { id = 2
      , name = "ORANGE PILL"
      , desc = "2X CLICK POWER"
      , blurb = "RUINED THANKSGIVING DINNER."
      , cost = 400
      , sprite = "btc_mini"
      , effect = ClickMult 2
      , unlock = UnlockTotalClicks 35
      }
    , { id = 3
      , name = "FROZEN PEAS PAD"
      , desc = "MOM'S LAPTOP 2X"
      , blurb = "DIY LIQUID COOLING TECH."
      , cost = 1000
      , sprite = "gen_laptop"
      , effect = GenMult 1 2
      , unlock = UnlockGenOwned 1 1
      }
    , { id = 4
      , name = "MECHANICAL KB"
      , desc = "2X CLICK +1% CPS"
      , blurb = "CLACK SO LOUD IT WAKES MOM."
      , cost = 3500
      , sprite = "btc_mini"
      , effect = ClickMultAndCpsPct 2 0.01
      , unlock = UnlockLifetimeBtc 1200
      }
    , { id = 5
      , name = "GARLIC KNOTS"
      , desc = "PIZZA GUY 2X"
      , blurb = "EXTRA DIP FOR EXTRA HASH."
      , cost = 11000
      , sprite = "gen_pizza"
      , effect = GenMult 2 2
      , unlock = UnlockGenOwned 2 1
      }
    , { id = 6
      , name = "WHALE ALERT BOT"
      , desc = "FASTER MEME DROPS"
      , blurb = "BEEP BOOP 99,999 BTC MOVED."
      , cost = 25000
      , sprite = "golden_meme"
      , effect = MemeBoost
      , unlock = UnlockLifetimeBtc 5000
      }
    , { id = 7
      , name = "COPIUM TANK"
      , desc = "3X CLICK +2% CPS"
      , blurb = "MEDICAL GRADE HOPIUM."
      , cost = 45000
      , sprite = "btc_mini"
      , effect = ClickMultAndCpsPct 3 0.02
      , unlock = UnlockLifetimeBtc 15000
      }
    , { id = 8
      , name = "FREE DORM POWER"
      , desc = "GPU SAUNA 2X"
      , blurb = "THE RA THINKS IT'S A FRIDGE."
      , cost = 120000
      , sprite = "gen_gpu"
      , effect = GenMult 3 2
      , unlock = UnlockGenOwned 3 1
      }
    , { id = 9
      , name = "BULL MARKET"
      , desc = "+25% ALL BTC/S"
      , blurb = "GREEN CANDLES ONLY, BRO."
      , cost = 350000
      , sprite = "rocket"
      , effect = GlobalCpsMult 1.25
      , unlock = UnlockLifetimeBtc 100000
      }
    , { id = 10
      , name = "SEED PHRASE TAT"
      , desc = "4X CLICK +3% CPS"
      , blurb = "12 WORDS ON LOWER BACK."
      , cost = 500000
      , sprite = "btc_mini"
      , effect = ClickMultAndCpsPct 4 0.03
      , unlock = UnlockLifetimeBtc 200000
      }
    , { id = 11
      , name = "2X MIC GAIN"
      , desc = "SHILL PODCAST 2X"
      , blurb = "NOT FINANCIAL ADVICE (TM)."
      , cost = 1300000
      , sprite = "gen_mic"
      , effect = GenMult 4 2
      , unlock = UnlockGenOwned 4 1
      }
    , { id = 12
      , name = "SCUBA DIVER"
      , desc = "BOAT ACCIDENT 2X"
      , blurb = "FOUND 3 WET TREZORS."
      , cost = 14000000
      , sprite = "gen_boat"
      , effect = GenMult 5 2
      , unlock = UnlockGenOwned 5 1
      }
    , { id = 13
      , name = "21M HARD CAP"
      , desc = "5X CLICK +5% CPS"
      , blurb = "MATH SAYS NUMBER GO UP."
      , cost = 25000000
      , sprite = "btc_mini"
      , effect = ClickMultAndCpsPct 5 0.05
      , unlock = UnlockLifetimeBtc 8000000
      }
    , { id = 14
      , name = "MAGMA OVERCLOCK"
      , desc = "VOLCANO RIG 2X"
      , blurb = "GEOTHERMAL MEME ENERGY."
      , cost = 200000000
      , sprite = "gen_volcano"
      , effect = GenMult 6 2
      , unlock = UnlockGenOwned 6 1
      }
    , { id = 15
      , name = "RETINA BURN"
      , desc = "LASER EYES 2X"
      , blurb = "CAN WELD STEEL WITH GLARE."
      , cost = 3300000000
      , sprite = "gen_laser"
      , effect = GenMult 7 2
      , unlock = UnlockGenOwned 7 1
      }
    , { id = 16
      , name = "NITROUS DOGE"
      , desc = "MOON LAMBO 2X"
      , blurb = "MUCH TORQUE. VERY SPOILER."
      , cost = 51000000000
      , sprite = "gen_lambo"
      , effect = GenMult 8 2
      , unlock = UnlockGenOwned 8 1
      }
    , { id = 17
      , name = "GENESIS BLOCK"
      , desc = "SATOSHI GHOST 3X"
      , blurb = "CHANCELLOR ON 2ND BAILOUT."
      , cost = 750000000000
      , sprite = "gen_ghost"
      , effect = GenMult 9 3
      , unlock = UnlockGenOwned 9 1
      }
    ]


trophies : List TrophyDef
trophies =
    [ { id = 0, name = "FIRST SATOSHI", subtitle = "CLICK BITCOIN ONCE" }
    , { id = 1, name = "CARPAL TUNNEL", subtitle = "CLICK 100 TIMES" }
    , { id = 2, name = "WHOLE COINER", subtitle = "OWN 10 GENERATORS" }
    , { id = 3, name = "PIZZA DAY", subtitle = "EARN 10K LIFETIME BTC" }
    , { id = 4, name = "DIAMOND MEME", subtitle = "CATCH A GOLDEN MEME" }
    , { id = 5, name = "GPU SCALPER", subtitle = "OWN A GPU SAUNA" }
    , { id = 6, name = "WHALE STATUS", subtitle = "REACH 1K BTC/SEC" }
    , { id = 7, name = "MILLIONAIRE", subtitle = "EARN 1M LIFETIME BTC" }
    , { id = 8, name = "VOLCANO LORD", subtitle = "OWN A VOLCANO RIG" }
    , { id = 9, name = "HARD FORKED", subtitle = "EXECUTE A HARD FORK" }
    , { id = 10, name = "BILLIONAIRE", subtitle = "EARN 1B LIFETIME BTC" }
    , { id = 11, name = "21M LEGEND", subtitle = "EARN 100B LIFETIME BTC" }
    ]


earlyNews : List String
earlyNews =
    [ "NEWS: MAN BUYS 2 PIZZAS FOR 10,000 BTC. SAYS WORTH IT."
    , "NEWS: MOM YELLS TO TURN OFF THAT LOUD SPACE HEATER."
    , "NEWS: EXPERTS CONFIRM THIS IS GOOD FOR BITCOIN."
    , "NEWS: WHITEPAPER READ BY 3 PEOPLE, CITED BY 40 MILLION."
    , "NEWS: YOU FOUND A USB STICK IN A LANDFILL. 0.0001 BTC!"
    , "NEWS: HAVE FUN STAYING POOR, SAYS GUY WITH $14 WALLET."
    , "NEWS: 1 BTC STILL EQUALS 1 BTC, SCIENTISTS BAFFLED."
    , "NEWS: LOCAL MAN EXPLAINS BLOCKCHAIN TO CONFUSED DOG."
    ]


midNews : List String
midNews =
    [ "NEWS: VRAM SHORTAGE FORCES GAMERS TO GO OUTSIDE."
    , "NEWS: TWEET WITH ROCKET EMOJI MOVES GDP OF SMALL NATION."
    , "NEWS: HARDWARE WALLET LOST IN BOATING ACCIDENT #492."
    , "NEWS: BITCOIN CEO ANNOUNCES PRICE DELAYED UNTIL MONDAY."
    , "NEWS: LASER EYES NOW COVERED BY VISION INSURANCE."
    , "NEWS: EL SALVADOR VOLCANO ASKS FOR PTO AND DENTAL."
    , "NEWS: PODCAST HOST SAYS 'ZOOM OUT' FOR 4 STRAIGHT HOURS."
    , "NEWS: STUDY FINDS 99% OF CHARTS ARE JUST TRIANGLES."
    ]


lateNews : List String
lateNews =
    [ "NEWS: DYSON SPHERE MINES THE 21,000,001ST BITCOIN."
    , "NEWS: ALIENS REFUSE CONTACT UNTIL GAS FEES DROP."
    , "NEWS: SATOSHI REVEALED TO BE 3 RACCOONS IN A HOODIE."
    , "NEWS: TIME TRAVELER FROM 2035 BEGS YOU TO STOP CLICKING."
    , "NEWS: HEAT DEATH DELAYED TO CONFIRM ONE MORE BLOCK."
    , "NEWS: ORANGE PILL EXCEEDS FDA DAILY RECOMMENDED DOSE."
    , "NEWS: LAMBO DEALERSHIP RUNS OUT OF NEON GREEN PAINT."
    , "NEWS: QUANTUM CAT IS BOTH RUGGED AND MOONING AT ONCE."
    ]


newsForCps : Float -> List String
newsForCps cps =
    if cps < 25 then
        earlyNews

    else if cps < 5000 then
        midNews ++ earlyNews

    else
        lateNews ++ midNews


chainNames : List String
chainNames =
    [ "GENESIS CHAIN"
    , "BTC CLASSIC"
    , "BTC CASH GOLD"
    , "BTC ULTRA PRO"
    , "BTC PEPE 9000"
    , "BTC QUANTUM MOON"
    , "BTC RACCOON V2"
    , "BTC INFINITY+"
    ]


chainNameForForks : Int -> String
chainNameForForks forks =
    let
        idx =
            min (List.length chainNames - 1) (max 0 forks)
    in
    chainNames
        |> List.drop idx
        |> List.head
        |> Maybe.withDefault "BTC INFINITY+"



-- COOKIE CLICKER EXPONENTIAL COST MATH (1.15^n)


generatorCost : GeneratorDef -> Int -> Float
generatorCost gen owned =
    toFloat (floor (gen.baseCost * (1.15 ^ toFloat owned)))


generatorBulkCost : GeneratorDef -> Int -> Int -> Float
generatorBulkCost gen owned qty =
    let
        go i acc =
            if i >= qty then
                acc

            else
                go (i + 1) (acc + generatorCost gen (owned + i))
    in
    go 0 0



-- NUMBER FORMATTING


formatBtc : Float -> String
formatBtc raw =
    let
        n =
            max 0 raw
    in
    if n < 1000 then
        String.fromInt (floor n)

    else if n < 1000000 then
        formatCompact (n / 1000) "K"

    else if n < 1000000000 then
        formatCompact (n / 1000000) "M"

    else if n < 1000000000000 then
        formatCompact (n / 1000000000) "B"

    else if n < 1000000000000000 then
        formatCompact (n / 1000000000000) "T"

    else
        formatCompact (n / 1000000000000000) "Q"


formatRate : Float -> String
formatRate raw =
    let
        n =
            max 0 raw
    in
    if n < 10 then
        formatOneDec n

    else if n < 1000 then
        String.fromInt (round n)

    else
        formatBtc n


formatCompact : Float -> String -> String
formatCompact val suffix =
    if val >= 100 then
        String.fromInt (floor val) ++ suffix

    else
        formatOneDec val ++ suffix


formatOneDec : Float -> String
formatOneDec val =
    let
        tenths =
            round (val * 10)

        whole =
            tenths // 10

        frac =
            modBy 10 tenths
    in
    if frac == 0 then
        String.fromInt whole

    else
        String.fromInt whole ++ "." ++ String.fromInt frac
