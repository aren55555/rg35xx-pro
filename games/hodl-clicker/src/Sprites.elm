module Sprites exposing (audioBank, spriteSheet)

{-| Pixel-art sprite sheet (Ports.sprites) and custom chiptune soundtrack / SFX
definitions (Ports.audio) for HODL Clicker.
-}

import Json.Encode as E


palette : List ( String, String )
palette =
    [ ( "k", "#120c1c" ) -- dark outline
    , ( "w", "#fffdf5" ) -- bright white highlight
    , ( "g", "#f7931a" ) -- iconic Bitcoin orange-gold
    , ( "y", "#ffd147" ) -- bright gold highlight
    , ( "o", "#c7680b" ) -- deep gold shadow
    , ( "d", "#7a3904" ) -- dark bronze rim
    , ( "e", "#22e584" ) -- neon bull green
    , ( "r", "#ff3b5c" ) -- laser / rug red
    , ( "c", "#3be8ff" ) -- cyan glow
    , ( "p", "#b86bff" ) -- meme purple
    , ( "s", "#9aa4b8" ) -- silver / steel
    , ( "m", "#58637a" ) -- dark metal
    , ( "b", "#3a78ff" ) -- ocean / laptop blue
    , ( "t", "#e0a96d" ) -- crust / wood tan
    , ( "v", "#4c2266" ) -- volcano rock purple
    ]


type alias SpriteDef =
    { id : String
    , rows : List String
    }


allSprites : List SpriteDef
allSprites =
    [ btcCoinSprite
    , btcMiniSprite
    , genCursorSprite
    , genLaptopSprite
    , genPizzaSprite
    , genGpuSprite
    , genMicSprite
    , genBoatSprite
    , genVolcanoSprite
    , genLaserSprite
    , genLamboSprite
    , genGhostSprite
    , goldenMemeSprite
    , rocketSprite
    , trophyGoldSprite
    , trophyLockSprite
    ]


{-| 24x24 chunky gold Bitcoin coin with specular rim and crisp pixel 'B' with twin bars.
-}
btcCoinSprite : SpriteDef
btcCoinSprite =
    { id = "btc_coin"
    , rows =
        [ "........kkkkkkkk........"
        , "......kkddddddddkk......"
        , "....kkddyyyyyyyyddkk...."
        , "...kdyyywwwwyyyyggddk..."
        , "..kdyywwggggggggggoodk.."
        , "..kdywgggggwwggwwggodk.."
        , ".kdywggggggwwggwwgggodk."
        , ".kdyggwwwwwwwwwwwwggodk."
        , "kdyggggwwwwwwwwwwwwggodk"
        , "kdygggggwwwgggggwwwggodk"
        , "kdygggggwwwgggggwwwggodk"
        , "kdygggggwwwwwwwwwwggoodk"
        , "kdygggggwwwwwwwwwwwgoodk"
        , "kdygggggwwwgggggwwwgoodk"
        , "kdygggggwwwgggggwwwgoodk"
        , "kdyggggwwwwwwwwwwwwgoodk"
        , ".kdyggwwwwwwwwwwwwgoodk."
        , ".kdygggggggwwggwwggoodk."
        , "..kdyggggggwwggwwgoodk.."
        , "..kdoggggggggggggooodk.."
        , "...kdgooggggggggooodk..."
        , "....kkddooooooooddkk...."
        , "......kkddddddddkk......"
        , "........kkkkkkkk........"
        ]
    }


{-| 8x8 tiny Bitcoin icon.
-}
btcMiniSprite : SpriteDef
btcMiniSprite =
    { id = "btc_mini"
    , rows =
        [ "..kkkk.."
        , ".kyyygk."
        , "kywwggok"
        , "kgwwwgok"
        , "kgwwggok"
        , "kgwwwgok"
        , ".kgoook."
        , "..kkkk.."
        ]
    }


{-| 10x10 shaking paper-hands cursor.
-}
genCursorSprite : SpriteDef
genCursorSprite =
    { id = "gen_cursor"
    , rows =
        [ ".kk......."
        , ".kwk......"
        , ".kwwk....."
        , ".kwwwk...."
        , ".kwwwwk..."
        , ".kwwwwwk.."
        , ".kwwwkkkk."
        , ".kwkwwk..."
        , ".kk.kwwk.."
        , ".....kk..."
        ]
    }


{-| 10x10 overheating mom's laptop with flames.
-}
genLaptopSprite : SpriteDef
genLaptopSprite =
    { id = "gen_laptop"
    , rows =
        [ "..r..y..r."
        , ".ryr.ryr.."
        , ".kkkkkkkk."
        , ".kbbbbbbk."
        , ".kbccccbk."
        , ".kbeeeebk."
        , ".kkkkkkkk."
        , "kssssssssk"
        , "kmmmmmmmmk"
        , "kkkkkkkkkk"
        ]
    }


{-| 10x10 pepperoni Bitcoin pizza slice.
-}
genPizzaSprite : SpriteDef
genPizzaSprite =
    { id = "gen_pizza"
    , rows =
        [ ".kkkkkkkk."
        , "kttttttttk"
        , ".kgyyyygk."
        , ".kgrryggk."
        , "..kgyyyk.."
        , "..kgyrgk.."
        , "...kgyk..."
        , "...krgk..."
        , "....kk...."
        , ".........."
        ]
    }


{-| 10x10 twin-fan glowing RTX GPU card.
-}
genGpuSprite : SpriteDef
genGpuSprite =
    { id = "gen_gpu"
    , rows =
        [ "kkkkkkkkkk"
        , "kmmmmmmmmk"
        , "kmckkmckmk"
        , "kmckkmckmk"
        , "kmeemmeemk"
        , "kmckkmckmk"
        , "kmckkmckmk"
        , "kmmmmmmmmk"
        , "kkggkggkkk"
        , "..kk.kk..."
        ]
    }


{-| 10x10 shill podcast microphone.
-}
genMicSprite : SpriteDef
genMicSprite =
    { id = "gen_mic"
    , rows =
        [ "...kkkk..."
        , "..kssssk.."
        , "..ksppsk.."
        , "..kssssk.."
        , "..ksppsk.."
        , "..kmmmmk.."
        , ".k.kkkk.k."
        , "..kkmmkk.."
        , "....mm...."
        , "..kkkkkk.."
        ]
    }


{-| 10x10 sinking boat with hardware wallet.
-}
genBoatSprite : SpriteDef
genBoatSprite =
    { id = "gen_boat"
    , rows =
        [ "....kwk..."
        , "....kwwk.."
        , "....kwwwk."
        , "....k...k."
        , ".kttkkkkk."
        , "kttttttttk"
        , ".kootttok."
        , "bbkbbbbkbb"
        , "bccbbbccbb"
        , "bbbbbbbbbb"
        ]
    }


{-| 10x10 erupting volcano mining rig.
-}
genVolcanoSprite : SpriteDef
genVolcanoSprite =
    { id = "gen_volcano"
    , rows =
        [ "...ryyr..."
        , "..rgyygr.."
        , "...krrk..."
        , "..kvrrvk.."
        , "..kvggvk.."
        , ".kvvrrvvk."
        , ".kvvvvvvk."
        , "kvvvvvvvvk"
        , "kvvvksvvvk"
        , "kkkkkkkkkk"
        ]
    }


{-| 10x10 laser eyes cultist.
-}
genLaserSprite : SpriteDef
genLaserSprite =
    { id = "gen_laser"
    , rows =
        [ "..kkkkkk.."
        , ".kppppppk."
        , "kppppppppk"
        , "rrrrrprrrr"
        , "ryyyrpryyw"
        , "rrrrrprrrr"
        , "kppppppppk"
        , ".kpwwwwpk."
        , "..kppppk.."
        , "...kkkk..."
        ]
    }


{-| 10x10 neon moon lambo.
-}
genLamboSprite : SpriteDef
genLamboSprite =
    { id = "gen_lambo"
    , rows =
        [ ".........."
        , ".........."
        , "...kkkkk.."
        , "..kccccck."
        , ".keeeeeeek"
        , "ryeeeeeeek"
        , "keeeeeeeee"
        , ".kskkkskk."
        , "..k...k..."
        , ".........."
        ]
    }


{-| 10x10 hooded Satoshi ghost.
-}
genGhostSprite : SpriteDef
genGhostSprite =
    { id = "gen_ghost"
    , rows =
        [ "..kkkkkk.."
        , ".kppppppk."
        , "kpkkkkkkpk"
        , "kpkckkckpk"
        , "kpkkkkkkpk"
        , "kppggggppk"
        , "kppgwwgppk"
        , "kppppppppk"
        , "kp.kppk.pk"
        , "k...kk...k"
        ]
    }


{-| 14x14 sparkling Golden Meme Event drop!
-}
goldenMemeSprite : SpriteDef
goldenMemeSprite =
    { id = "golden_meme"
    , rows =
        [ "......ww......"
        , "....kkwwkk...."
        , "..kkyyyyyykk.."
        , ".kyywwwwwwyyk."
        , ".kywggggggwyk."
        , "kywggkggkggwyk"
        , "kywggggggggwyk"
        , "kywggrrrrggwyk"
        , "kywggyyyyggwyk"
        , ".kywggggggwyk."
        , ".kyyggggggyyk."
        , "..kkooooookk.."
        , "....kkkkkk...."
        , "......ww......"
        ]
    }


{-| 10x10 moon rocket.
-}
rocketSprite : SpriteDef
rocketSprite =
    { id = "rocket"
    , rows =
        [ "....kk...."
        , "...krrk..."
        , "..kwwwwk.."
        , "..kwccwk.."
        , "..kwwwwk.."
        , ".krwwwwrk."
        , "krkwwwwkrk"
        , "kk.kmmk.kk"
        , "...ryyr..."
        , "....rr...."
        ]
    }


{-| 10x10 unlocked gold trophy.
-}
trophyGoldSprite : SpriteDef
trophyGoldSprite =
    { id = "trophy_gold"
    , rows =
        [ ".kkkkkkkk."
        , "kgyyyyyygk"
        , "kgkwwwwkgk"
        , ".kgyyyygk."
        , "..kgyygk.."
        , "...kggk..."
        , "...kggk..."
        , "..kggggk.."
        , ".kddddddk."
        , ".kkkkkkkk."
        ]
    }


{-| 10x10 locked silhouette trophy.
-}
trophyLockSprite : SpriteDef
trophyLockSprite =
    { id = "trophy_lock"
    , rows =
        [ ".kkkkkkkk."
        , "kmmmmmmmmk"
        , "kmksssskmk"
        , ".kmmmmmmk."
        , "..kmmmmk.."
        , "...kmmk..."
        , "...kmmk..."
        , "..kmmmmk.."
        , ".kmmmmmmk."
        , ".kkkkkkkk."
        ]
    }


spriteSheet : E.Value
spriteSheet =
    E.object
        [ ( "palette"
          , E.object (List.map (\( k, v ) -> ( k, E.string v )) palette)
          )
        , ( "sprites"
          , E.list
                (\sp ->
                    E.object
                        [ ( "id", E.string sp.id )
                        , ( "rows", E.list E.string sp.rows )
                        , ( "pal", E.object [] )
                        ]
                )
                allSprites
          )
        ]



-- CUSTOM CHIPTUNE AUDIO BANK (Ports.audio)


audioBank : E.Value
audioBank =
    E.object
        [ ( "songs"
          , E.object
                [ ( "hodl_beat"
                  , E.object
                        [ ( "bpm", E.float 136 )
                        , ( "hihat_step", E.int 2 )
                        , ( "bass"
                          , E.list E.int
                                [ 48, 0, 55, 0, 48, 0, 55, 0
                                , 45, 0, 52, 0, 45, 0, 52, 0
                                , 41, 0, 48, 0, 41, 0, 48, 0
                                , 43, 0, 50, 0, 43, 47, 50, 0
                                ]
                          )
                        , ( "lead"
                          , E.list E.int
                                [ 72, 0, 76, 79, 0, 76, 79, 84
                                , 81, 0, 79, 76, 0, 72, 76, 0
                                , 77, 0, 81, 84, 0, 81, 79, 77
                                , 79, 0, 74, 71, 74, 0, 79, 0
                                ]
                          )
                        ]
                  )
                , ( "bull_run"
                  , E.object
                        [ ( "bpm", E.float 168 )
                        , ( "hihat_step", E.int 1 )
                        , ( "bass"
                          , E.list E.int
                                [ 48, 48, 60, 48, 55, 48, 60, 55
                                , 53, 53, 65, 53, 60, 53, 65, 60
                                , 55, 55, 67, 55, 62, 55, 67, 62
                                , 48, 52, 55, 60, 64, 67, 72, 0
                                ]
                          )
                        , ( "lead"
                          , E.list E.int
                                [ 84, 0, 88, 91, 96, 0, 91, 88
                                , 89, 0, 93, 96, 0, 93, 91, 89
                                , 91, 0, 95, 98, 103, 0, 98, 95
                                , 96, 91, 96, 100, 103, 0, 96, 0
                                ]
                          )
                        ]
                  )
                ]
          )
        , ( "sfx"
          , E.object
                [ ( "btc_click"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "square" )
                            , ( "freq0", E.float 680 )
                            , ( "freq1", E.float 1180 )
                            , ( "dur", E.float 0.055 )
                            , ( "vol", E.float 0.14 )
                            ]
                        ]
                  )
                , ( "btc_crit"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "square" )
                            , ( "notes", E.list E.int [ 84, 88, 91, 96 ] )
                            , ( "gap", E.float 0.032 )
                            , ( "dur", E.float 0.06 )
                            , ( "vol", E.float 0.16 )
                            ]
                        ]
                  )
                , ( "btc_buy"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "square" )
                            , ( "notes", E.list E.int [ 72, 79, 84 ] )
                            , ( "gap", E.float 0.045 )
                            , ( "dur", E.float 0.08 )
                            , ( "vol", E.float 0.16 )
                            ]
                        ]
                  )
                , ( "btc_upgrade"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "square" )
                            , ( "notes", E.list E.int [ 72, 76, 79, 84, 88 ] )
                            , ( "gap", E.float 0.05 )
                            , ( "dur", E.float 0.1 )
                            , ( "vol", E.float 0.18 )
                            ]
                        ]
                  )
                , ( "meme_spawn"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "triangle" )
                            , ( "notes", E.list E.int [ 79, 84, 91, 96 ] )
                            , ( "gap", E.float 0.055 )
                            , ( "dur", E.float 0.09 )
                            , ( "vol", E.float 0.22 )
                            ]
                        ]
                  )
                , ( "meme_catch"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "square" )
                            , ( "notes", E.list E.int [ 72, 76, 79, 83, 84, 91 ] )
                            , ( "gap", E.float 0.045 )
                            , ( "dur", E.float 0.11 )
                            , ( "vol", E.float 0.2 )
                            ]
                        ]
                  )
                , ( "rug_jk"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "sawtooth" )
                            , ( "freq0", E.float 520 )
                            , ( "freq1", E.float 130 )
                            , ( "dur", E.float 0.22 )
                            , ( "vol", E.float 0.18 )
                            ]
                        , E.object
                            [ ( "wave", E.string "square" )
                            , ( "freq0", E.float 330 )
                            , ( "freq1", E.float 1320 )
                            , ( "dur", E.float 0.18 )
                            , ( "delay", E.float 0.24 )
                            , ( "vol", E.float 0.18 )
                            ]
                        ]
                  )
                , ( "fork_boom"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "noise" )
                            , ( "freq0", E.float 1800 )
                            , ( "freq1", E.float 240 )
                            , ( "dur", E.float 0.28 )
                            , ( "vol", E.float 0.24 )
                            ]
                        , E.object
                            [ ( "wave", E.string "square" )
                            , ( "notes", E.list E.int [ 60, 67, 72, 79, 84, 91, 96 ] )
                            , ( "gap", E.float 0.055 )
                            , ( "dur", E.float 0.14 )
                            , ( "delay", E.float 0.08 )
                            , ( "vol", E.float 0.2 )
                            ]
                        ]
                  )
                , ( "trophy"
                  , E.list identity
                        [ E.object
                            [ ( "wave", E.string "triangle" )
                            , ( "notes", E.list E.int [ 76, 79, 84, 88 ] )
                            , ( "gap", E.float 0.06 )
                            , ( "dur", E.float 0.12 )
                            , ( "vol", E.float 0.22 )
                            ]
                        ]
                  )
                ]
          )
        ]
