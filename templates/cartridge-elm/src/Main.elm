module Main exposing (main)

{-| Minimal GAYMBOIII elm-canvas-v1 starter cartridge.
Logical canvas: 384x240 @ 60 FPS.
Move the star with the D-Pad, press A to chime & burst, press B to recenter.
-}

import Browser
import Browser.Events
import Html exposing (Html)
import Json.Decode as D
import Json.Encode as E
import Ports


type alias Pad =
    { left : Bool
    , right : Bool
    , up : Bool
    , down : Bool
    , a : Bool
    , b : Bool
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
    , start = False
    }


type alias Model =
    { x : Float
    , y : Float
    , score : Int
    , theme : String
    , tick : Int
    , pad : Pad
    , prevA : Bool
    , prevB : Bool
    }


type Msg
    = Tick Float
    | Gamepads D.Value


main : Program D.Value Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , subscriptions = subscriptions
        , view = view
        }


init : D.Value -> ( Model, Cmd Msg )
init flagsVal =
    let
        theme =
            D.decodeValue (D.field "theme" D.string) flagsVal
                |> Result.withDefault "purple"

        model =
            { x = 192
            , y = 120
            , score = 0
            , theme = theme
            , tick = 0
            , pad = emptyPad
            , prevA = False
            , prevB = False
            }
    in
    ( model
    , Cmd.batch
        [ Ports.sprites encodeSprites
        , Ports.music "none"
        , Ports.frame (encodeFrame model [])
        ]
    )


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ Browser.Events.onAnimationFrameDelta Tick
        , Ports.gamepads Gamepads
        ]


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Gamepads val ->
            let
                pad =
                    D.decodeValue decodeFirstPad val
                        |> Result.withDefault emptyPad
            in
            ( { model | pad = pad }, Cmd.none )

        Tick _ ->
            let
                speed =
                    2.6

                nx =
                    model.x
                        + (if model.pad.right then
                            speed

                           else
                            0
                          )
                        - (if model.pad.left then
                            speed

                           else
                            0
                          )
                        |> clamp 18 366

                ny =
                    model.y
                        + (if model.pad.down then
                            speed

                           else
                            0
                          )
                        - (if model.pad.up then
                            speed

                           else
                            0
                          )
                        |> clamp 36 212

                aPressed =
                    model.pad.a && not model.prevA

                bPressed =
                    model.pad.b && not model.prevB

                step =
                    if bPressed then
                        { x = 192, y = 120, score = model.score, sfx = [ "ui_back" ] }

                    else if aPressed then
                        { x = nx, y = ny, score = model.score + 1, sfx = [ "coin" ] }

                    else
                        { x = nx, y = ny, score = model.score, sfx = [] }

                next =
                    { model
                        | x = step.x
                        , y = step.y
                        , score = step.score
                        , tick = model.tick + 1
                        , prevA = model.pad.a
                        , prevB = model.pad.b
                    }
            in
            ( next, Ports.frame (encodeFrame next step.sfx) )


view : Model -> Html Msg
view _ =
    Html.text ""


themeColors : String -> { bg : String, header : String, accent : String }
themeColors theme =
    case theme of
        "ruby" ->
            { bg = "#1b0912", header = "#341222", accent = "#ff5c8a" }

        "teal" ->
            { bg = "#08191e", header = "#10323c", accent = "#38e8d8" }

        "forest" ->
            { bg = "#042312", header = "#073019", accent = "#5ee48a" }

        "stealth" ->
            { bg = "#101216", header = "#1e222a", accent = "#9aa7bd" }

        _ ->
            { bg = "#120926", header = "#24124a", accent = "#b37aff" }


encodeSprites : E.Value
encodeSprites =
    E.object
        [ ( "palette"
          , E.object
                [ ( "y", E.string "#ffd84d" )
                , ( "w", E.string "#fff6cc" )
                , ( "o", E.string "#e68a00" )
                ]
          )
        , ( "sprites"
          , E.list identity
                [ E.object
                    [ ( "id", E.string "star" )
                    , ( "rows"
                      , E.list E.string
                            [ "...yy..."
                            , "...wy..."
                            , ".yywyyy."
                            , "ywwyyyyo"
                            , ".yyyyyo."
                            , "..yyyy.."
                            , ".yy..yy."
                            , ".o....o."
                            ]
                      )
                    ]
                ]
          )
        ]


encodeFrame : Model -> List String -> E.Value
encodeFrame model sfx =
    let
        c =
            themeColors model.theme

        draws =
            [ E.list identity [ E.string "r", E.float 0, E.float 0, E.float 384, E.float 240, E.string c.bg ]
            , E.list identity [ E.string "r", E.float 0, E.float 0, E.float 384, E.float 24, E.string c.header ]
            , E.list identity [ E.string "t", E.string "HELLO CARTRIDGE", E.float 10, E.float 8, E.string "#f3ecff", E.int 0, E.int 1 ]
            , E.list identity [ E.string "t", E.string ("SCORE " ++ String.fromInt model.score), E.float 374, E.float 8, E.string c.accent, E.int 2, E.int 1 ]
            , E.list identity [ E.string "c", E.float model.x, E.float model.y, E.float 16, E.string c.accent, E.bool False ]
            , E.list identity [ E.string "s", E.string "star", E.float model.x, E.float model.y, E.int 2, E.bool False, E.bool False, E.int 2 ]
            , E.list identity [ E.string "t", E.string "[DPAD] MOVE   [A] CHIME   [B] CENTER   [M] MENU", E.float 192, E.float 224, E.string "#a694cc", E.int 1, E.int 1 ]
            ]
    in
    E.object
        [ ( "draws", E.list identity draws )
        , ( "sfx", E.list E.string sfx )
        , ( "muted", E.bool False )
        ]


decodeFirstPad : D.Decoder Pad
decodeFirstPad =
    D.index 0
        (D.map7 Pad
            (D.field "left" D.bool)
            (D.field "right" D.bool)
            (D.field "up" D.bool)
            (D.field "down" D.bool)
            (D.field "a" D.bool)
            (D.field "b" D.bool)
            (D.field "start" D.bool)
        )
