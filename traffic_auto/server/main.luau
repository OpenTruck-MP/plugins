-- Traffic auto, the native --traffic auto rule (traffic.cpp) in Luau: each player gets their own (unsynced) AI traffic
-- while nobody else is within NEAR metres, and it is held at 0 until everyone else is more than FAR metres away.
local ot = require("./opentruck")

local NEAR, FAR = 1500, 2000 -- metres on the ground (x/z)

if not ot.traffic.takeOver() then
    error(`traffic policy is already taken by plugin '{ot.traffic.owner()}'`)
end

ot.onPositions(function(players)
    for _, p in players do
        local nearest = math.huge
        for _, other in players do
            if other ~= p then
                nearest = math.min(nearest, math.sqrt((other.x - p.x) ^ 2 + (other.z - p.z) ^ 2))
            end
        end
        local want: "local" | "off"
        if p.traffic == "local" then
            want = if nearest < NEAR then "off" else "local"
        else
            want = if nearest > FAR then "local" else "off"
        end
        if want ~= p.traffic then
            p:setTraffic(want)
            ot.log(`{p.name} -> {want} (nearest player {if nearest == math.huge then "none" else math.floor(nearest) .. " m"})`)
        end
    end
end)
