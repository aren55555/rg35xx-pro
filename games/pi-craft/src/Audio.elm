module Audio exposing (encodeAudioBank)

{-| Cozy retro Game Boy-inspired chiptune music tracks and bespoke SFX cues
registered once at startup via Ports.audio.
-}

import Json.Encode as E


encodeAudioBank : E.Value
encodeAudioBank =
    E.object
        [ ( "songs"
          , E.object
                [ ( "workshop", encodeSong 108 workshopBass workshopLead 0 )
                , ( "wheel", encodeSong 118 wheelBass wheelLead 4 )
                , ( "pie", encodeSong 124 pieBass pieLead 4 )
                , ( "parlor", encodeSong 114 parlorBass parlorLead 2 )
                , ( "finale", encodeSong 132 finaleBass finaleLead 2 )
                ]
          )
        , ( "sfx"
          , E.object
                [ ( "blip", encodeSfxBlip )
                , ( "thunk", encodeSfxThunk )
                , ( "boing", encodeSfxBoing )
                , ( "ding", encodeSfxDing )
                , ( "slice", encodeSfxSlice )
                , ( "smudge", encodeSfxSmudge )
                , ( "clack", encodeSfxClack )
                , ( "sparkle", encodeSfxSparkle )
                , ( "door", encodeSfxDoor )
                , ( "fanfare", encodeSfxFanfare )
                , ( "stamp", encodeSfxStamp )
                , ( "tick", encodeSfxTick )
                ]
          )
        ]


encodeSong : Float -> List Int -> List Int -> Int -> E.Value
encodeSong bpm bass lead hihat =
    E.object
        [ ( "bpm", E.float bpm )
        , ( "bass", E.list E.int bass )
        , ( "lead", E.list E.int lead )
        , ( "hihat_step", E.int hihat )
        ]



-- Cozy Time-Travel Workshop (warm C major storybook groove)


workshopBass : List Int
workshopBass =
    [ 48, 0, 55, 0, 48, 0, 55, 0
    , 45, 0, 52, 0, 45, 0, 52, 0
    , 41, 0, 48, 0, 43, 0, 50, 0
    , 48, 0, 55, 0, 48, 0, 0, 0
    ]


workshopLead : List Int
workshopLead =
    [ 72, 0, 76, 0, 79, 0, 76, 0
    , 74, 0, 72, 0, 69, 0, 0, 0
    , 77, 0, 76, 0, 74, 0, 71, 0
    , 72, 0, 76, 0, 79, 0, 0, 0
    ]



-- Chapter 1: Ancient Wheel Shop (sunny pentatonic desert caravan groove)


wheelBass : List Int
wheelBass =
    [ 50, 0, 57, 0, 50, 0, 57, 0
    , 48, 0, 55, 0, 48, 0, 55, 0
    , 45, 0, 52, 0, 48, 0, 55, 0
    , 50, 0, 57, 0, 50, 0, 52, 0
    ]


wheelLead : List Int
wheelLead =
    [ 74, 0, 76, 79, 81, 0, 79, 0
    , 76, 0, 74, 0, 72, 0, 0, 0
    , 69, 0, 72, 74, 76, 0, 79, 0
    , 76, 0, 74, 0, 74, 0, 0, 0
    ]



-- Chapter 2: Archimedes' Pie Bakery (bouncy Greek G major melody)


pieBass : List Int
pieBass =
    [ 43, 0, 50, 0, 47, 0, 50, 0
    , 48, 0, 55, 0, 48, 0, 55, 0
    , 45, 0, 52, 0, 50, 0, 57, 0
    , 43, 0, 50, 0, 43, 0, 0, 0
    ]


pieLead : List Int
pieLead =
    [ 71, 74, 79, 0, 78, 79, 81, 0
    , 79, 76, 72, 0, 74, 0, 76, 0
    , 74, 71, 69, 0, 71, 74, 76, 0
    , 74, 0, 71, 0, 67, 0, 0, 0
    ]



-- Chapter 3: Cozy Floorboard Parlor (playful F major bounce)


parlorBass : List Int
parlorBass =
    [ 41, 0, 48, 0, 45, 0, 48, 0
    , 46, 0, 53, 0, 46, 0, 53, 0
    , 43, 0, 50, 0, 48, 0, 55, 0
    , 41, 0, 48, 0, 41, 0, 48, 0
    ]


parlorLead : List Int
parlorLead =
    [ 69, 0, 72, 77, 0, 76, 72, 0
    , 74, 0, 70, 74, 0, 72, 69, 0
    , 67, 0, 70, 74, 76, 0, 72, 0
    , 77, 0, 74, 0, 72, 0, 0, 0
    ]



-- Finale: Golden Circle Badge Ceremony (celebratory C major sparkle)


finaleBass : List Int
finaleBass =
    [ 48, 0, 55, 0, 52, 0, 55, 0
    , 53, 0, 60, 0, 55, 0, 62, 0
    , 52, 0, 59, 0, 57, 0, 60, 0
    , 55, 0, 62, 0, 48, 0, 0, 0
    ]


finaleLead : List Int
finaleLead =
    [ 72, 76, 79, 84, 0, 79, 84, 0
    , 77, 81, 84, 86, 0, 83, 86, 0
    , 84, 83, 81, 79, 0, 76, 79, 0
    , 84, 0, 86, 0, 84, 0, 0, 0
    ]



-- Bespoke Chiptune SFX Cues


sfxStep : String -> Float -> Float -> Float -> Float -> Float -> E.Value
sfxStep wave freq0 freq1 dur vol delay =
    E.object
        [ ( "wave", E.string wave )
        , ( "freq0", E.float freq0 )
        , ( "freq1", E.float freq1 )
        , ( "dur", E.float dur )
        , ( "vol", E.float vol )
        , ( "delay", E.float delay )
        ]


sfxArp : String -> List Int -> Float -> Float -> Float -> Float -> E.Value
sfxArp wave notes dur vol gap delay =
    E.object
        [ ( "wave", E.string wave )
        , ( "notes", E.list E.int notes )
        , ( "dur", E.float dur )
        , ( "vol", E.float vol )
        , ( "gap", E.float gap )
        , ( "delay", E.float delay )
        ]


encodeSfxBlip : E.Value
encodeSfxBlip =
    E.list identity
        [ sfxStep "triangle" 560 660 0.032 0.14 0 ]


encodeSfxThunk : E.Value
encodeSfxThunk =
    E.list identity
        [ sfxStep "triangle" 240 95 0.11 0.34 0
        , sfxStep "noise" 900 320 0.045 0.16 0
        ]


encodeSfxBoing : E.Value
encodeSfxBoing =
    E.list identity
        [ sfxStep "triangle" 180 410 0.12 0.28 0
        , sfxStep "sine" 410 240 0.14 0.24 0.11
        ]


encodeSfxDing : E.Value
encodeSfxDing =
    E.list identity
        [ sfxStep "square" 1046 1318 0.09 0.18 0
        , sfxStep "sine" 1568 1568 0.18 0.22 0.04
        ]


encodeSfxSlice : E.Value
encodeSfxSlice =
    E.list identity
        [ sfxStep "noise" 3200 700 0.07 0.2 0
        , sfxStep "square" 880 440 0.08 0.16 0.02
        , sfxStep "triangle" 660 990 0.09 0.18 0.06
        ]


encodeSfxSmudge : E.Value
encodeSfxSmudge =
    E.list identity
        [ sfxArp "square" [ 72, 76, 79, 84 ] 0.11 0.2 0.06 0
        , sfxStep "sine" 1046 1568 0.22 0.2 0.18
        ]


encodeSfxClack : E.Value
encodeSfxClack =
    E.list identity
        [ sfxStep "triangle" 360 190 0.05 0.2 0
        , sfxStep "noise" 1400 600 0.03 0.1 0
        ]


encodeSfxSparkle : E.Value
encodeSfxSparkle =
    E.list identity
        [ sfxArp "triangle" [ 79, 84, 88 ] 0.09 0.18 0.05 0 ]


encodeSfxDoor : E.Value
encodeSfxDoor =
    E.list identity
        [ sfxArp "triangle" [ 60, 67, 72 ] 0.1 0.22 0.055 0 ]


encodeSfxFanfare : E.Value
encodeSfxFanfare =
    E.list identity
        [ sfxArp "square" [ 72, 76, 79, 84, 88 ] 0.16 0.22 0.085 0
        , sfxArp "triangle" [ 60, 64, 67, 72, 76 ] 0.18 0.22 0.085 0
        ]


encodeSfxStamp : E.Value
encodeSfxStamp =
    E.list identity
        [ sfxArp "triangle" [ 64, 67, 71, 72 ] 0.08 0.22 0.055 0 ]


encodeSfxTick : E.Value
encodeSfxTick =
    E.list identity
        [ sfxStep "triangle" 740 820 0.025 0.12 0 ]
