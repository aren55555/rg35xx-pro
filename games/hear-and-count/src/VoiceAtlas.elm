module VoiceAtlas exposing (audioBank, cueFor, numberWords)

{-| Auto-generated 0..100 spoken number audio atlas definitions.
Voice: en-US-AvaNeural, 16 kHz mono G.711 mu-law WAV (assets/numbers.wav).
-}

import Json.Encode as E


cueFor : Int -> String
cueFor n =
    "num_" ++ String.fromInt (clamp 0 100 n)


numberWords : Int -> String
numberWords n =
    case n of
        0 ->
            "ZERO"
        1 ->
            "ONE"
        2 ->
            "TWO"
        3 ->
            "THREE"
        4 ->
            "FOUR"
        5 ->
            "FIVE"
        6 ->
            "SIX"
        7 ->
            "SEVEN"
        8 ->
            "EIGHT"
        9 ->
            "NINE"
        10 ->
            "TEN"
        11 ->
            "ELEVEN"
        12 ->
            "TWELVE"
        13 ->
            "THIRTEEN"
        14 ->
            "FOURTEEN"
        15 ->
            "FIFTEEN"
        16 ->
            "SIXTEEN"
        17 ->
            "SEVENTEEN"
        18 ->
            "EIGHTEEN"
        19 ->
            "NINETEEN"
        20 ->
            "TWENTY"
        21 ->
            "TWENTY-ONE"
        22 ->
            "TWENTY-TWO"
        23 ->
            "TWENTY-THREE"
        24 ->
            "TWENTY-FOUR"
        25 ->
            "TWENTY-FIVE"
        26 ->
            "TWENTY-SIX"
        27 ->
            "TWENTY-SEVEN"
        28 ->
            "TWENTY-EIGHT"
        29 ->
            "TWENTY-NINE"
        30 ->
            "THIRTY"
        31 ->
            "THIRTY-ONE"
        32 ->
            "THIRTY-TWO"
        33 ->
            "THIRTY-THREE"
        34 ->
            "THIRTY-FOUR"
        35 ->
            "THIRTY-FIVE"
        36 ->
            "THIRTY-SIX"
        37 ->
            "THIRTY-SEVEN"
        38 ->
            "THIRTY-EIGHT"
        39 ->
            "THIRTY-NINE"
        40 ->
            "FORTY"
        41 ->
            "FORTY-ONE"
        42 ->
            "FORTY-TWO"
        43 ->
            "FORTY-THREE"
        44 ->
            "FORTY-FOUR"
        45 ->
            "FORTY-FIVE"
        46 ->
            "FORTY-SIX"
        47 ->
            "FORTY-SEVEN"
        48 ->
            "FORTY-EIGHT"
        49 ->
            "FORTY-NINE"
        50 ->
            "FIFTY"
        51 ->
            "FIFTY-ONE"
        52 ->
            "FIFTY-TWO"
        53 ->
            "FIFTY-THREE"
        54 ->
            "FIFTY-FOUR"
        55 ->
            "FIFTY-FIVE"
        56 ->
            "FIFTY-SIX"
        57 ->
            "FIFTY-SEVEN"
        58 ->
            "FIFTY-EIGHT"
        59 ->
            "FIFTY-NINE"
        60 ->
            "SIXTY"
        61 ->
            "SIXTY-ONE"
        62 ->
            "SIXTY-TWO"
        63 ->
            "SIXTY-THREE"
        64 ->
            "SIXTY-FOUR"
        65 ->
            "SIXTY-FIVE"
        66 ->
            "SIXTY-SIX"
        67 ->
            "SIXTY-SEVEN"
        68 ->
            "SIXTY-EIGHT"
        69 ->
            "SIXTY-NINE"
        70 ->
            "SEVENTY"
        71 ->
            "SEVENTY-ONE"
        72 ->
            "SEVENTY-TWO"
        73 ->
            "SEVENTY-THREE"
        74 ->
            "SEVENTY-FOUR"
        75 ->
            "SEVENTY-FIVE"
        76 ->
            "SEVENTY-SIX"
        77 ->
            "SEVENTY-SEVEN"
        78 ->
            "SEVENTY-EIGHT"
        79 ->
            "SEVENTY-NINE"
        80 ->
            "EIGHTY"
        81 ->
            "EIGHTY-ONE"
        82 ->
            "EIGHTY-TWO"
        83 ->
            "EIGHTY-THREE"
        84 ->
            "EIGHTY-FOUR"
        85 ->
            "EIGHTY-FIVE"
        86 ->
            "EIGHTY-SIX"
        87 ->
            "EIGHTY-SEVEN"
        88 ->
            "EIGHTY-EIGHT"
        89 ->
            "EIGHTY-NINE"
        90 ->
            "NINETY"
        91 ->
            "NINETY-ONE"
        92 ->
            "NINETY-TWO"
        93 ->
            "NINETY-THREE"
        94 ->
            "NINETY-FOUR"
        95 ->
            "NINETY-FIVE"
        96 ->
            "NINETY-SIX"
        97 ->
            "NINETY-SEVEN"
        98 ->
            "NINETY-EIGHT"
        99 ->
            "NINETY-NINE"
        100 ->
            "ONE HUNDRED"
        _ ->
            String.fromInt n


sampleSlices : List ( String, Float, Float )
sampleSlices =
    [ ( "num_0", 40.0, 684.8 )
    , ( "num_1", 724.8, 1206.5 )
    , ( "num_2", 1246.5, 1717.1 )
    , ( "num_3", 1757.1, 2291.3 )
    , ( "num_4", 2331.3, 2757.7 )
    , ( "num_5", 2797.7, 3423.0 )
    , ( "num_6", 3463.0, 4068.6 )
    , ( "num_7", 4108.6, 4755.3 )
    , ( "num_8", 4795.3, 5192.0 )
    , ( "num_9", 5232.0, 5850.7 )
    , ( "num_10", 5890.7, 6364.6 )
    , ( "num_11", 6404.6, 7097.7 )
    , ( "num_12", 7137.7, 7759.6 )
    , ( "num_13", 7799.6, 8504.2 )
    , ( "num_14", 8544.2, 9282.8 )
    , ( "num_15", 9322.8, 10072.2 )
    , ( "num_16", 10112.2, 10893.2 )
    , ( "num_17", 10933.2, 11839.4 )
    , ( "num_18", 11879.4, 12586.1 )
    , ( "num_19", 12626.1, 13454.3 )
    , ( "num_20", 13494.3, 14094.6 )
    , ( "num_21", 14134.6, 14910.5 )
    , ( "num_22", 14950.5, 15836.2 )
    , ( "num_23", 15876.2, 16710.1 )
    , ( "num_24", 16750.1, 17539.4 )
    , ( "num_25", 17579.4, 18468.6 )
    , ( "num_26", 18508.6, 19435.1 )
    , ( "num_27", 19475.1, 20371.2 )
    , ( "num_28", 20411.2, 21083.0 )
    , ( "num_29", 21123.0, 22013.6 )
    , ( "num_30", 22053.6, 22543.9 )
    , ( "num_31", 22583.9, 23323.8 )
    , ( "num_32", 23363.8, 24157.2 )
    , ( "num_33", 24197.2, 24992.0 )
    , ( "num_34", 25032.0, 25760.5 )
    , ( "num_35", 25800.5, 26692.9 )
    , ( "num_36", 26732.9, 27662.8 )
    , ( "num_37", 27702.8, 28544.9 )
    , ( "num_38", 28584.9, 29187.2 )
    , ( "num_39", 29227.2, 30017.8 )
    , ( "num_40", 30057.8, 30554.3 )
    , ( "num_41", 30594.3, 31314.2 )
    , ( "num_42", 31354.2, 32135.3 )
    , ( "num_43", 32175.3, 32967.2 )
    , ( "num_44", 33007.2, 33713.4 )
    , ( "num_45", 33753.4, 34663.4 )
    , ( "num_46", 34703.4, 35601.8 )
    , ( "num_47", 35641.8, 36506.6 )
    , ( "num_48", 36546.6, 37124.1 )
    , ( "num_49", 37164.1, 37972.3 )
    , ( "num_50", 38012.3, 38557.6 )
    , ( "num_51", 38597.6, 39367.5 )
    , ( "num_52", 39407.5, 40201.9 )
    , ( "num_53", 40241.9, 41071.6 )
    , ( "num_54", 41111.6, 41848.6 )
    , ( "num_55", 41888.6, 42789.8 )
    , ( "num_56", 42829.8, 43742.5 )
    , ( "num_57", 43782.5, 44636.2 )
    , ( "num_58", 44676.2, 45268.0 )
    , ( "num_59", 45308.0, 46081.9 )
    , ( "num_60", 46121.9, 46777.2 )
    , ( "num_61", 46817.2, 47608.8 )
    , ( "num_62", 47648.8, 48523.0 )
    , ( "num_63", 48563.0, 49457.3 )
    , ( "num_64", 49497.3, 50414.4 )
    , ( "num_65", 50454.4, 51481.7 )
    , ( "num_66", 51521.7, 52488.0 )
    , ( "num_67", 52528.0, 53497.3 )
    , ( "num_68", 53537.3, 54214.2 )
    , ( "num_69", 54254.2, 55164.1 )
    , ( "num_70", 55204.1, 55888.0 )
    , ( "num_71", 55928.0, 56827.3 )
    , ( "num_72", 56867.3, 57807.2 )
    , ( "num_73", 57847.2, 58805.1 )
    , ( "num_74", 58845.1, 59734.8 )
    , ( "num_75", 59774.8, 60843.3 )
    , ( "num_76", 60883.3, 61927.4 )
    , ( "num_77", 61967.4, 63010.5 )
    , ( "num_78", 63050.5, 63841.8 )
    , ( "num_79", 63881.8, 64871.8 )
    , ( "num_80", 64911.8, 65382.0 )
    , ( "num_81", 65422.0, 66137.5 )
    , ( "num_82", 66177.5, 66962.6 )
    , ( "num_83", 67002.6, 67801.0 )
    , ( "num_84", 67841.0, 68550.7 )
    , ( "num_85", 68590.7, 69479.8 )
    , ( "num_86", 69519.8, 70433.8 )
    , ( "num_87", 70473.8, 71346.7 )
    , ( "num_88", 71386.7, 71976.6 )
    , ( "num_89", 72016.6, 72778.4 )
    , ( "num_90", 72818.4, 73448.1 )
    , ( "num_91", 73488.1, 74245.1 )
    , ( "num_92", 74285.1, 75136.8 )
    , ( "num_93", 75176.8, 76029.7 )
    , ( "num_94", 76069.7, 76835.8 )
    , ( "num_95", 76875.8, 77823.9 )
    , ( "num_96", 77863.9, 78808.7 )
    , ( "num_97", 78848.7, 79746.8 )
    , ( "num_98", 79786.8, 80448.7 )
    , ( "num_99", 80488.7, 81444.4 )
    , ( "num_100", 81484.4, 82292.0 )
    ]


audioBank : E.Value
audioBank =
    E.object
        [ ( "samples"
          , E.object
                (List.map
                    (\( cue, startMs, endMs ) ->
                        ( cue
                        , E.object
                            [ ( "path", E.string "assets/numbers.wav" )
                            , ( "start_ms", E.float startMs )
                            , ( "end_ms", E.float endMs )
                            , ( "gain", E.float 0.95 )
                            , ( "exclusive", E.bool True )
                            ]
                        )
                    )
                    sampleSlices
                )
          )
        , ( "sfx"
          , E.object
                [ ( "correct_chime"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "triangle" )
                            , ( "notes", E.list E.int [ 72, 76, 79, 84 ] )
                            , ( "gap", E.float 0.055 )
                            , ( "dur", E.float 0.12 )
                            , ( "vol", E.float 0.22 )
                            ]
                        ]
                  )
                , ( "wrong_boop"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "triangle" )
                            , ( "freq0", E.float 280 )
                            , ( "freq1", E.float 190 )
                            , ( "dur", E.float 0.16 )
                            , ( "vol", E.float 0.18 )
                            ]
                        ]
                  )
                , ( "victory_fanfare"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "square" )
                            , ( "notes", E.list E.int [ 72, 76, 79, 84, 88, 91, 96 ] )
                            , ( "gap", E.float 0.065 )
                            , ( "dur", E.float 0.16 )
                            , ( "vol", E.float 0.16 )
                            ]
                        ]
                  )
                ]
          )
        ]
