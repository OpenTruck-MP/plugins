-- Evening storm: rain for `minutes` (settings.toml) at the top of every real hour, and never two rains in a row otherwise.
-- Everything else is the server's own roll (--rain-chance).
local ot = require("./opentruck")

local STORM_MINUTES: number = ot.settings.minutes
local last_hour = -1

ot.every(30, function()
    local hour = math.floor(os.time() / 3600)
    if hour ~= last_hour and os.time() % 3600 < 60 then
        last_hour = hour
        ot.weather.set(true, STORM_MINUTES)
        ot.broadcast("A storm is rolling in")
    end
end)

ot.onWeatherRoll(function(roll)
    -- ot.weather.get() is still the weather that is ending now
    if ot.weather.get().rain and roll.rain then
        ot.log(`roll: rain again for {math.floor(roll.minutes)} min -> clear instead`)
        return false -- clear, native length
    end
    return nil
end)
