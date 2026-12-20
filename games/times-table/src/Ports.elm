port module Ports exposing (frame, gamepads, music, sprites)

{-| Standard elm-canvas-v1 port contract shared across all GAYMBOIII games.
-}

import Json.Decode as D
import Json.Encode as E


{-| Every animation frame: { draws, sfx, muted }.
-}
port frame : E.Value -> Cmd msg


{-| Sent once at startup: { palette, sprites }.
-}
port sprites : E.Value -> Cmd msg


{-| Background chiptune track name ("none", "hub", "win", ...).
-}
port music : String -> Cmd msg


{-| Gamepad snapshots: [{ left, right, up, down, start, a, b, x, y, l, r, select }].
-}
port gamepads : (D.Value -> msg) -> Sub msg
