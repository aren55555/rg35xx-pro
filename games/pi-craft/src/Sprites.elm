module Sprites exposing (encodeSprites)

{-| Cozy retro Game Boy-inspired pixel art sprites and expressive character portraits.
-}

import Json.Encode as E


encodeSprites : E.Value
encodeSprites =
    E.object
        [ ( "palette"
          , E.object
                [ ( "k", E.string "#1b2620" ) -- deep ink outline
                , ( "d", E.string "#304a38" ) -- dark forest olive
                , ( "g", E.string "#5a8257" ) -- mid olive green
                , ( "l", E.string "#94b882" ) -- light sage green
                , ( "c", E.string "#f4eed7" ) -- warm cream
                , ( "w", E.string "#fffdf0" ) -- bright highlight
                , ( "y", E.string "#f4c842" ) -- golden yellow
                , ( "o", E.string "#d98932" ) -- warm amber / gold shadow
                , ( "b", E.string "#8f5932" ) -- oak wood brown
                , ( "t", E.string "#c98f58" ) -- light wood / tan
                , ( "s", E.string "#f2c6a0" ) -- warm skin tone
                , ( "r", E.string "#d45a4a" ) -- warm coral / terracotta
                , ( "p", E.string "#5cb5ae" ) -- cozy teal accent
                , ( "m", E.string "#8a9ea3" ) -- soft robot silver
                , ( "h", E.string "#c9d9db" ) -- bright robot highlight
                ]
          )
        , ( "sprites"
          , E.list encodeSprite
                [ spriteHeroIdle
                , spriteHeroWalk
                , spritePipIdle
                , spritePipHappy
                , spriteBuilderNpc
                , spriteArchimedesNpc
                , spriteTinkererNpc
                , spritePipPortrait
                , spritePipPortraitTalk
                , spriteBuilderPortrait
                , spriteBuilderPortraitTalk
                , spriteArchimedesPortrait
                , spriteArchimedesPortraitTalk
                , spriteTinkererPortrait
                , spriteTinkererPortraitTalk
                , spritePiSymbol
                , spritePiSmall
                , spritePadlock
                , spriteStarDone
                , spriteSparkle
                , spriteSmudge
                , spriteRuler
                , spriteBadge
                ]
          )
        ]


type alias SpriteDef =
    { id : String
    , rows : List String
    }


encodeSprite : SpriteDef -> E.Value
encodeSprite def =
    E.object
        [ ( "id", E.string def.id )
        , ( "rows", E.list E.string def.rows )
        ]



-- Playable Explorer Kid (12x14)


spriteHeroIdle : SpriteDef
spriteHeroIdle =
    { id = "hero_idle"
    , rows =
        [ "...kkkkkk..."
        , "..krrrrrrk.."
        , ".krryyyrrrk."
        , ".kkkkkkkkkk."
        , "..kssssssk.."
        , "..kskssskk.."
        , "..kssssssk.."
        , "...kkkkkk..."
        , "..kpprrppk.."
        , ".ksppppppsk."
        , ".kkppppppkk."
        , "..kbbbbbbk.."
        , "..kbb..bbk.."
        , "..kkk..kkk.."
        ]
    }


spriteHeroWalk : SpriteDef
spriteHeroWalk =
    { id = "hero_walk"
    , rows =
        [ "...kkkkkk..."
        , "..krrrrrrk.."
        , ".krryyyrrrk."
        , ".kkkkkkkkkk."
        , "..kssssssk.."
        , "..kskssskk.."
        , "..kssssssk.."
        , "...kkkkkk..."
        , ".kkpprrppkk."
        , ".ksppppppsk."
        , "..kppppppk.."
        , "..kbbbbbbk.."
        , ".kbb....bbk."
        , ".kkk....kkk."
        ]
    }



-- PIP the Friendly Guide Robot (12x14)


spritePipIdle : SpriteDef
spritePipIdle =
    { id = "pip_idle"
    , rows =
        [ ".....yy....."
        , ".....kk....."
        , "..kkkkkkkk.."
        , ".khhhhhhhhk."
        , ".khddddddhk."
        , ".khdyddydhk."
        , ".khddddddhk."
        , ".kmmmmmmmmk."
        , "..kkkkkkkk.."
        , ".kmmppppmmk."
        , ".kmmpyypmmk."
        , "..kmmmmmmk.."
        , "...kk..kk..."
        , "..kkk..kkk.."
        ]
    }


spritePipHappy : SpriteDef
spritePipHappy =
    { id = "pip_happy"
    , rows =
        [ "....yyyy...."
        , ".....kk....."
        , "..kkkkkkkk.."
        , ".khhhhhhhhk."
        , ".khddddddhk."
        , ".khwyddwyhk."
        , ".khddwwddhk."
        , ".kmmmmmmmmk."
        , "k.kkkkkkkk.k"
        , "kkmmppppmmkk"
        , "..mmpyypmm.."
        , "..kmmmmmmk.."
        , "...kk..kk..."
        , "..kkk..kkk.."
        ]
    }



-- Overworld NPCs (12x14)


spriteBuilderNpc : SpriteDef
spriteBuilderNpc =
    { id = "builder_npc"
    , rows =
        [ "..kkkkkkkk.."
        , ".kcccccccck."
        , ".kcyyyyyyck."
        , ".kcssssssck."
        , ".kcskssskck."
        , ".kcssssssck."
        , ".kksssssskk."
        , "..kttttttk.."
        , ".kttccccctk."
        , ".kstccccctk."
        , "..kcccccck.."
        , "..kcccccck.."
        , "...kk..kk..."
        , "..bbb..bbb.."
        ]
    }


spriteArchimedesNpc : SpriteDef
spriteArchimedesNpc =
    { id = "archimedes_npc"
    , rows =
        [ "..kkkkkkkk.."
        , ".kggllllggk."
        , ".kssssssssk."
        , ".kskssssksk."
        , ".kssssssssk."
        , ".kwwwwwwwwk."
        , "..kwwwwwwk.."
        , "..kcccccck.."
        , ".kccwccwcck."
        , ".ksccccccsk."
        , "..kcccccck.."
        , "..kccggcck.."
        , "...kk..kk..."
        , "..bbb..bbb.."
        ]
    }


spriteTinkererNpc : SpriteDef
spriteTinkererNpc =
    { id = "tinkerer_npc"
    , rows =
        [ "..kkkkkkkk.."
        , ".kbbbbbbbbk."
        , "kbbbyyyybbbk"
        , ".kkkkkkkkkk."
        , ".kskwkkwksk."
        , ".kssssssssk."
        , "..kssssssk.."
        , "..kccrrcck.."
        , ".kddddddddk."
        , ".ksddyyddsk."
        , "..kddddddk.."
        , "..kbbbbbbk.."
        , "...kk..kk..."
        , "..kkk..kkk.."
        ]
    }



-- Expressive 16x16 Character Dialogue Portraits


spritePipPortrait : SpriteDef
spritePipPortrait =
    { id = "pip_portrait"
    , rows =
        [ ".......yy......."
        , "......yyyy......"
        , ".......kk......."
        , "..kkkkkkkkkkkk.."
        , ".khhhhhhhhhhhhk."
        , ".khhddddddddhhk."
        , ".khddyyyyyyddhk."
        , ".khddyddddyddhk."
        , ".khddyyddyyddhk."
        , ".khddddddddddhk."
        , ".khdddwwwwdddhk."
        , ".khhddddddddhhk."
        , ".kmmmmmmmmmmmmk."
        , "..kkkkkkkkkkkk.."
        , "...kmmppppmmk..."
        , "..kmmmpyypmmmk.."
        ]
    }


spritePipPortraitTalk : SpriteDef
spritePipPortraitTalk =
    { id = "pip_portrait_talk"
    , rows =
        [ "......yyyy......"
        , ".....ywwwwy....."
        , ".......kk......."
        , "..kkkkkkkkkkkk.."
        , ".khhhhhhhhhhhhk."
        , ".khhddddddddhhk."
        , ".khddwyddwyddhk."
        , ".khddyyddyyddhk."
        , ".khddddddddddhk."
        , ".khddwwwwwwddhk."
        , ".khddwddddwddhk."
        , ".khhddwwwwddhhk."
        , ".kmmmmmmmmmmmmk."
        , "..kkkkkkkkkkkk.."
        , "...kmmppppmmk..."
        , "..kmmmpyypmmmk.."
        ]
    }


spriteBuilderPortrait : SpriteDef
spriteBuilderPortrait =
    { id = "builder_portrait"
    , rows =
        [ "...kkkkkkkkkk..."
        , "..kcccccccccck.."
        , ".kccyyyyyyyycck."
        , ".kccppppppppcck."
        , ".kccsssssssscck."
        , ".kcssssssssscck."
        , ".kcssksssskssck."
        , ".kcssksssskssck."
        , ".kcssssssssssck."
        , ".kcssssbbssssck."
        , ".kcssskkkksssck."
        , ".kccsssssssscck."
        , "..kccsssssscck.."
        , ".kkcckkkkkkcckk."
        , "kttccccyyccccttk"
        , "kttccccccccccctk"
        ]
    }


spriteBuilderPortraitTalk : SpriteDef
spriteBuilderPortraitTalk =
    { id = "builder_portrait_talk"
    , rows =
        [ "...kkkkkkkkkk..."
        , "..kcccccccccck.."
        , ".kccyyyyyyyycck."
        , ".kccppppppppcck."
        , ".kccsssssssscck."
        , ".kcssssssssscck."
        , ".kcssksssskssck."
        , ".kcssksssskssck."
        , ".kcssssssssssck."
        , ".kcssskkkksssck."
        , ".kcsskrrrrkssck."
        , ".kccsskkkksscck."
        , "..kccsssssscck.."
        , ".kkcckkkkkkcckk."
        , "kttccccyyccccttk"
        , "kttccccccccccctk"
        ]
    }


spriteArchimedesPortrait : SpriteDef
spriteArchimedesPortrait =
    { id = "archimedes_portrait"
    , rows =
        [ "...kkkkkkkkkk..."
        , "..kwwggggggwwk.."
        , ".kwwllllllllwwk."
        , ".kwsssssssssswk."
        , ".kwsskksskksswk."
        , ".kwsskssssksswk."
        , ".kwsssssssssswk."
        , ".kwwsssssssswwk."
        , ".kwwwssbbsswwwk."
        , ".kwwwwwwwwwwwwk."
        , "..kwwwwwwwwwwk.."
        , "..kwwcwwwwcwwk.."
        , "...kwwwwwwwwk..."
        , "..kkcccccccckk.."
        , ".kcccggyyggccck."
        , ".kcccccccccccck."
        ]
    }


spriteArchimedesPortraitTalk : SpriteDef
spriteArchimedesPortraitTalk =
    { id = "archimedes_portrait_talk"
    , rows =
        [ "...kkkkkkkkkk..."
        , "..kwwggggggwwk.."
        , ".kwwllllllllwwk."
        , ".kwsssssssssswk."
        , ".kwsskksskksswk."
        , ".kwsskssssksswk."
        , ".kwsssssssssswk."
        , ".kwwsssssssswwk."
        , ".kwwwskkkkswwwk."
        , ".kwwwkrrrrkwwwk."
        , "..kwwwkkkkwwwk.."
        , "..kwwwwwwwwwwk.."
        , "...kwwwwwwwwk..."
        , "..kkcccccccckk.."
        , ".kcccggyyggccck."
        , ".kcccccccccccck."
        ]
    }


spriteTinkererPortrait : SpriteDef
spriteTinkererPortrait =
    { id = "tinkerer_portrait"
    , rows =
        [ "...kkkkkkkkkk..."
        , "..kbbbbbbbbbbk.."
        , "..kbbbyyyybbbk.."
        , ".kkkkkkkkkkkkkk."
        , "..kssssssssssk.."
        , ".ksskkwkkwkkssk."
        , ".ksskwwkkwwkssk."
        , ".ksskkkkkkkkssk."
        , ".kssssssssssssk."
        , "..ksssbbbbsssk.."
        , "..kssskkkksssk.."
        , "...kssssssssk..."
        , "..kkccrrrrcckk.."
        , ".kdddccrrccdddk."
        , ".kddddddddddddk."
        , ".kddddyyyyddddk."
        ]
    }


spriteTinkererPortraitTalk : SpriteDef
spriteTinkererPortraitTalk =
    { id = "tinkerer_portrait_talk"
    , rows =
        [ "...kkkkkkkkkk..."
        , "..kbbbbbbbbbbk.."
        , "..kbbbyyyybbbk.."
        , ".kkkkkkkkkkkkkk."
        , "..kssssssssssk.."
        , ".ksskkwkkwkkssk."
        , ".ksskwwkkwwkssk."
        , ".ksskkkkkkkkssk."
        , ".kssssssssssssk."
        , "..kssskkkksssk.."
        , "..ksskrrrrkssk.."
        , "...ksskkkkssk..."
        , "..kkccrrrrcckk.."
        , ".kdddccrrccdddk."
        , ".kddddddddddddk."
        , ".kddddyyyyddddk."
        ]
    }



-- Iconic Golden Pi Symbol (15x15)


spritePiSymbol : SpriteDef
spritePiSymbol =
    { id = "pi_symbol"
    , rows =
        [ "..kkkkkkkkkkk.."
        , ".kwwwwwwwwwwwk."
        , "kwyyyyyyyyyyywk"
        , "kyyoooooooooyyk"
        , ".kkkyykkkyykkk."
        , "...kyok.kyok..."
        , "...kyok.kyok..."
        , "...kyok.kyok..."
        , "...kyok.kyok..."
        , "...kyok.kyok..."
        , "..kyyok.kyyok.."
        , "..kyok...kyyok."
        , ".kyyok....kyyok"
        , ".kyok......kyyk"
        , "..kk........kk."
        ]
    }


spritePiSmall : SpriteDef
spritePiSmall =
    { id = "pi_small"
    , rows =
        [ ".kkkkkkk."
        , "kwyyyyywk"
        , ".kkykykk."
        , "..ky.ky.."
        , "..ky.ky.."
        , "..ky.ky.."
        , ".ky...ky."
        , ".ky...kyk"
        , "..k....k."
        ]
    }



-- World & UI Icons


spritePadlock : SpriteDef
spritePadlock =
    { id = "padlock"
    , rows =
        [ "...kkkk..."
        , "..kmmmmk.."
        , ".kmk..kmk."
        , ".kmk..kmk."
        , "kkkkkkkkkk"
        , "kyyyyyyyyk"
        , "kyyokkyyyk"
        , "kyyokkyyyk"
        , "kyyoookyyk"
        , "kooooooook"
        , "kkkkkkkkkk"
        , ".........."
        ]
    }


spriteStarDone : SpriteDef
spriteStarDone =
    { id = "star_done"
    , rows =
        [ "....k...."
        , "...kyk..."
        , "kkkywykkk"
        , "kyywwwyyk"
        , ".kyyyyyk."
        , "..kyyyk.."
        , ".kyykyyk."
        , ".kko.okk."
        , "..k...k.."
        ]
    }


spriteSparkle : SpriteDef
spriteSparkle =
    { id = "sparkle"
    , rows =
        [ "...w..."
        , "...y..."
        , "..ywy.."
        , "wywwwyw"
        , "..ywy.."
        , "...y..."
        , "...w..."
        ]
    }


spriteSmudge : SpriteDef
spriteSmudge =
    { id = "smudge"
    , rows =
        [ "..kkkkk.."
        , ".kwwwwwk."
        , "kwyyyyywk"
        , "kyyyyyyyk"
        , "kyyoooyyk"
        , ".kkoookk."
        , "...kkk..."
        ]
    }


spriteRuler : SpriteDef
spriteRuler =
    { id = "ruler"
    , rows =
        [ "kkkkkkkkkkkkkk"
        , "ktyktyktyktytk"
        , "kttttttttttttk"
        , "kttbbttttbbttk"
        , "kkkkkkkkkkkkkk"
        ]
    }


spriteBadge : SpriteDef
spriteBadge =
    { id = "badge"
    , rows =
        [ "....kkkkkkkk...."
        , "..kkyyyyyyyykk.."
        , ".kyywwwwwwwwyyk."
        , ".kywyyyyyyyywyk."
        , "kywyykkkkkkyywyk"
        , "kywykwwwwwwkywyk"
        , "kywyykyyykyyywyk"
        , "kywyykyyykyyywyk"
        , "kywyykyyykyyywyk"
        , "kywyykyyykyyywyk"
        , "kywykyyyyykyywyk"
        , "kywyyyyyyyyyywyk"
        , ".kywoooooooowyk."
        , ".kkoooooooooook."
        , "..kkrrrrrbrrkk.."
        , "...krrr..rrrk..."
        ]
    }
