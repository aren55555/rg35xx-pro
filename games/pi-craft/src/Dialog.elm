module Dialog exposing
    ( DialogAction(..)
    , DialogLine
    , DialogState
    , activeLine
    , advance
    , currentTextLength
    , isLineComplete
    , start
    , tick
    , chapter1AfterCookie
    , chapter1AfterSmudge
    , chapter1AfterWagon
    , chapter1Intro
    , chapter1ThreeSticks
    , chapter2Clear
    , chapter2Intro
    , chapter3Clear
    , chapter3Intro
    , finaleScript
    , hubIntro
    , hubLockedDoor
    , hubPipTip
    )

{-| Short, kid-friendly 2-line RPG dialogue scripts and typewriter state machine.
Every line uses pure ASCII (for crisp 5x7 font rendering) and stays <= 42 chars.
-}

import Draw exposing (Speaker(..))


type DialogAction
    = ActionNone
    | ActionStartWheelRound Int
    | ActionWheelSpawnSmudge
    | ActionCompleteChapter1
    | ActionCompleteChapter2
    | ActionCompleteChapter3
    | ActionStartFinaleCeremony
    | ActionRevealPiSymbol
    | ActionShowFinaleTrophy


type alias DialogLine =
    { speaker : Speaker
    , line1 : String
    , line2 : String
    , onReveal : DialogAction
    }


type alias DialogState =
    { queue : List DialogLine
    , charCount : Int
    , onFinish : DialogAction
    }


start : List DialogLine -> DialogAction -> DialogState
start lines onFinish =
    { queue = lines
    , charCount = 0
    , onFinish = onFinish
    }


activeLine : DialogState -> Maybe DialogLine
activeLine st =
    List.head st.queue


currentTextLength : DialogLine -> Int
currentTextLength line =
    String.length line.line1 + String.length line.line2


isLineComplete : DialogState -> Bool
isLineComplete st =
    case st.queue of
        line :: _ ->
            st.charCount >= currentTextLength line

        [] ->
            True


tick : Int -> DialogState -> ( DialogState, Bool )
tick frameTick st =
    case st.queue of
        line :: _ ->
            let
                total =
                    currentTextLength line
            in
            if st.charCount < total then
                let
                    nextChars =
                        min total (st.charCount + 1)

                    playBlip =
                        modBy 3 frameTick == 0
                in
                ( { st | charCount = nextChars }, playBlip )

            else
                ( st, False )

        [] ->
            ( st, False )


{-| Advance dialogue on primary action press:
- If current line is still typing, finish it immediately.
- Otherwise move to next line, or return Nothing + completion action.
-}
advance : DialogState -> ( Maybe DialogState, DialogAction )
advance st =
    case st.queue of
        [] ->
            ( Nothing, st.onFinish )

        line :: rest ->
            let
                total =
                    currentTextLength line
            in
            if st.charCount < total then
                ( Just { st | charCount = total }, ActionNone )

            else
                case rest of
                    nextLine :: _ ->
                        ( Just { st | queue = rest, charCount = 0 }, nextLine.onReveal )

                    [] ->
                        ( Nothing, st.onFinish )



-- Story Dialogue Scripts


hubIntro : List DialogLine
hubIntro =
    [ { speaker = SpeakerPip
      , line1 = "HI! I'M PIP! CIRCLES HAVE A SECRET RULE."
      , line2 = ""
      , onReveal = ActionNone
      }
    , { speaker = SpeakerPip
      , line1 = "IT'S CALLED 3 AND A TINY BIT."
      , line2 = "LET'S GO SEE WHO FOUND IT!"
      , onReveal = ActionNone
      }
    ]


hubLockedDoor : Int -> List DialogLine
hubLockedDoor doorNum =
    let
        target =
            if doorNum == 2 then
                "DOOR 1 (WHEELS)"

            else
                "THE GLOWING DOOR"
    in
    [ { speaker = SpeakerPip
      , line1 = "OOPS! THAT TIME DOOR IS STILL LOCKED!"
      , line2 = "TRY " ++ target ++ " FIRST!"
      , onReveal = ActionNone
      }
    ]


hubPipTip : Bool -> Bool -> Bool -> List DialogLine
hubPipTip c1 c2 c3 =
    if not c1 then
        [ { speaker = SpeakerPip
          , line1 = "WALK INTO DOOR 1: WHEEL SHOP!"
          , line2 = "PRESS B ANYTIME FOR A HINT SPARKLE!"
          , onReveal = ActionNone
          }
        ]

    else if not c2 then
        [ { speaker = SpeakerPip
          , line1 = "GREAT JOB ON WHEELS! DOOR 2 IS OPEN!"
          , line2 = "GO MEET ARCHIMEDES IN THE PIE BAKERY!"
          , onReveal = ActionNone
          }
        ]

    else if not c3 then
        [ { speaker = SpeakerPip
          , line1 = "YOU TRAPPED THE CIRCLE WITH STRAIGHT"
          , line2 = "LINES! NOW TRY DOOR 3: STICK PARLOR!"
          , onReveal = ActionNone
          }
        ]

    else
        [ { speaker = SpeakerPip
          , line1 = "YOU'RE A TRUE CIRCLE MASTER!"
          , line2 = "REVISIT ANY DOOR WHENEVER YOU LIKE!"
          , onReveal = ActionNone
          }
        ]


chapter1Intro : List DialogLine
chapter1Intro =
    [ { speaker = SpeakerBuilder
      , line1 = "OH NO! MY WHEEL RIBBON KEEPS SNAPPING!"
      , line2 = "I TRIED 3 STICKS ACROSS THE WHEEL..."
      , onReveal = ActionNone
      }
    , { speaker = SpeakerBuilder
      , line1 = "GRAB STICKS ON THE LEFT AND WRAP THEM"
      , line2 = "AROUND THE OUTSIDE TO HELP ME!"
      , onReveal = ActionNone
      }
    ]


chapter1ThreeSticks : List DialogLine
chapter1ThreeSticks =
    [ { speaker = SpeakerBuilder
      , line1 = "WHOA! 3 STICKS ALMOST FIT..."
      , line2 = "JUST A TINY SMUDGE LEFT! GRAB IT!"
      , onReveal = ActionWheelSpawnSmudge
      }
    ]


chapter1AfterSmudge : List DialogLine
chapter1AfterSmudge =
    [ { speaker = SpeakerBuilder
      , line1 = "AWESOME! IT FITS PERFECTLY!"
      , line2 = "NOW TRY A GIANT WHEEL AND TINY COOKIE!"
      , onReveal = ActionNone
      }
    ]


chapter1AfterWagon : List DialogLine
chapter1AfterWagon =
    [ { speaker = SpeakerBuilder
      , line1 = "WHOA! EVEN THE GIANT WHEEL TOOK 3 STICKS"
      , line2 = "AND A SMUDGE! NOW TRY A TINY COOKIE!"
      , onReveal = ActionNone
      }
    ]


chapter1AfterCookie : List DialogLine
chapter1AfterCookie =
    [ { speaker = SpeakerPip
      , line1 = "BIG OR SMALL, EVERY CIRCLE TAKES"
      , line2 = "3 STICKS AND A TINY BIT!"
      , onReveal = ActionNone
      }
    , { speaker = SpeakerPip
      , line1 = "DOOR 2 IS UNLOCKED IN THE WORKSHOP!"
      , line2 = "LET'S VISIT ANCIENT GREECE!"
      , onReveal = ActionNone
      }
    ]


chapter2Intro : List DialogLine
chapter2Intro =
    [ { speaker = SpeakerArchimedes
      , line1 = "I DON'T HAVE A BENDY TAPE!"
      , line2 = "ONLY STRAIGHT RULERS!"
      , onReveal = ActionNone
      }
    , { speaker = SpeakerArchimedes
      , line1 = "WATCH! I'LL WRAP THIS PIE IN A"
      , line2 = "STRAIGHT-SIDED BOX. TOO SPIKY!"
      , onReveal = ActionNone
      }
    , { speaker = SpeakerArchimedes
      , line1 = "CHOP THE CORNERS TO MAKE MORE SIDES!"
      , line2 = "WATCH THE WOBBLE METER SHRINK!"
      , onReveal = ActionNone
      }
    ]


chapter2Clear : List DialogLine
chapter2Clear =
    [ { speaker = SpeakerArchimedes
      , line1 = "AHA! ENOUGH STRAIGHT LINES HUG A"
      , line2 = "CIRCLE SUPER TIGHT!"
      , onReveal = ActionNone
      }
    , { speaker = SpeakerPip
      , line1 = "THAT'S HOW WE TRAPPED THE SECRET NUMBER!"
      , line2 = "DOOR 3 IS NOW OPEN IN THE WORKSHOP!"
      , onReveal = ActionNone
      }
    ]


chapter3Intro : List DialogLine
chapter3Intro =
    [ { speaker = SpeakerTinkerer
      , line1 = "WANT TO SEE A MAGIC TRICK?"
      , line2 = "NO RULERS NEEDED!"
      , onReveal = ActionNone
      }
    , { speaker = SpeakerTinkerer
      , line1 = "RAIN TOOTHPICKS ON MY STRIPED FLOOR!"
      , line2 = "WATCH THE MAGIC GUESS BAR SETTLE!"
      , onReveal = ActionNone
      }
    ]


chapter3Clear : List DialogLine
chapter3Clear =
    [ { speaker = SpeakerTinkerer
      , line1 = "LOOK! EVEN SILLY RANDOM STICKS"
      , line2 = "FIND 3 AND A BIT!"
      , onReveal = ActionNone
      }
    , { speaker = SpeakerPip
      , line1 = "ALL 3 CHAPTERS COMPLETE! BACK TO THE"
      , line2 = "WORKSHOP FOR YOUR BIG SURPRISE!"
      , onReveal = ActionNone
      }
    ]


finaleScript : List DialogLine
finaleScript =
    [ { speaker = SpeakerPip
      , line1 = "YOU SOLVED THE CIRCLE SECRET"
      , line2 = "ACROSS TIME!"
      , onReveal = ActionNone
      }
    , { speaker = SpeakerPip
      , line1 = "GROWN-UPS CALL 3 AND A TINY BIT BY A"
      , line2 = "FUNNY NAME: PI!"
      , onReveal = ActionRevealPiSymbol
      }
    , { speaker = SpeakerPip
      , line1 = "IT'S ABOUT 3.14 --"
      , line2 = "AND IT KEEPS GOING FOREVER!"
      , onReveal = ActionNone
      }
    ]
