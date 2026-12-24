port module Ports exposing (audio, frame, gamepads, music, sprites)

{-| Standard elm-canvas-v1 port contract with custom chiptune audio bank support via Ports.audio.
-}

import Json.Decode as D
import Json.Encode as E


port frame : E.Value -> Cmd msg


port sprites : E.Value -> Cmd msg


port music : String -> Cmd msg


port audio : E.Value -> Cmd msg


port gamepads : (D.Value -> msg) -> Sub msg
