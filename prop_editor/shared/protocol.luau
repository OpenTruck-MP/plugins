-- What the prop editor's two halves send each other over ot.net (both require this file).
--   server -> client  { op = "start", model = string }        /place <model>: enter place mode with that model
--                     { op = "placed", id = number }          a place request worked
--                     { op = "removed", id = number }         an undo worked
--                     { op = "error", why = string }          a request was refused
--   client -> server  { op = "place", model = "/model/...pmd", pose = { x, y, z, heading, pitch, roll }, solid = boolean? }
--                     { op = "undo" }                         remove the last prop this player placed (this session)
--                     { op = "remove", x, y, z }              remove the editor's prop nearest that point (within PICK_RADIUS)
-- The server checks every field again: a client can send anything.
return {
    MAX_DISTANCE = 250,  -- metres (horizontal) between the player and what they place
    MAX_HEIGHT = 100,    -- metres above or below the player
    MAX_TILT = 45,       -- degrees of pitch / roll (ground tilt)
    PICK_RADIUS = 4,     -- metres (horizontal) from the clicked point to a prop for "remove"
}
