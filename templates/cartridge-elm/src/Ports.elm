port module Ports exposing (frame, gamepads, music, sprites)

{-| Standard elm-canvas-v1 port contract shared across all GAYMBOIII cartridges.
-}

import Json.Decode as D
import Json.Encode as E


{-| Every animation frame (60 FPS): { draws, sfx, muted }.
-}
port frame : E.Value -> Cmd msg


{-| Sent once at startup: { palette, sprites }.
-}
port sprites : E.Value -> Cmd msg


{-| Background chiptune track name ("none", "hub", "win", ...).
-}
port music : String -> Cmd msg


{-| Gamepad snapshots: [{ left, right, up, down, a, b, x, y, l, r, start, select }].
-}
port gamepads : (D.Value -> msg) -> Sub msg
