-- Break reminder, server part: /rest resets the caller's own sleep and break timers (the client part calls
-- ot.fatigue.reset). A server could instead send it when a player stops at a rest area, for example.
local ot = require("@opentruck")

ot.onCommand("rest", function(p, _args)
    local ok, err = ot.net.send(p, { op = "rest" })
    if not ok then
        p:send(`/rest: {err}`)
    end
end, "reset your sleep and mandatory break timers (break_reminder plugin)")
