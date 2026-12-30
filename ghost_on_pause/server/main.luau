-- Ghost on pause: a paused player is a ghost (everyone drives through them, they through everyone) until they unpause;
-- each client then keeps the ghost until the trucks are apart. The clients' own rule (rvghost auto), run by the server.
-- Newcomers are ghosts for `join_ghost_seconds` (settings.toml) too, so nobody spawns inside a solid truck.
local ot = require("./opentruck")

local JOIN_GHOST_SECONDS: number = ot.settings.join_ghost_seconds

if not ot.ghost.takeOver() then
    error(`the ghost policy is already taken by plugin '{ot.ghost.owner()}'`)
end

local joined_at: { [number]: number } = {}

local function update(p: ot.Player)
    local since = joined_at[p.id]
    local fresh = since ~= nil and ot.now() - since < JOIN_GHOST_SECONDS
    p:setGhost(p.paused or fresh)
end

for _, p in ot.players() do
    update(p)
end
ot.onPause(update)
ot.onResume(update)

ot.onPlayerJoin(function(p)
    joined_at[p.id] = ot.now()
    update(p)
    -- We use AFTER in order to check if the player wasn't kicked by a diff plugin or system
    ot.after(JOIN_GHOST_SECONDS, function()
        if p.online then
            update(p)
        end
    end)
end)

ot.onPlayerLeave(function(p)
    joined_at[p.id] = nil
end)
