-- Welcome: greets players, announces joins/leaves, refuses a blocked name, and logs a player count every minute.
local ot = require("./opentruck")
local greeting = require("../shared/greeting")

local BLOCKED: { [string]: boolean } = {}
for _, name in ot.settings.blocked_names do
    BLOCKED[name] = true
end
local joins = 0

ot.onLoad(function()
    ot.log(`loaded {ot.plugin.name} {ot.plugin.version} (api {ot.api})`)
end)

ot.onJoinRequest(function(request)
    if BLOCKED[request.name] then
        return "That name is not allowed on this server"
    end
    return nil
end)

ot.onPlayerJoin(function(p)
    joins += 1
    p:send(greeting(p.name))
    ot.broadcast(`{p.name} joined ({#ot.players()} online)`)
    ot.after(2, function()
        if p.online then
            ot.log(`{p.name} has been here 2 s, key {if p.key ~= "" then p.key else "(none yet)"}`)
        end
    end)
end)

ot.onPlayerLeave(function(p, why)
    ot.broadcast(`{p.name} left ({why})`)
end)

ot.every(60, function()
    ot.log(`{#ot.players()} online, {joins} joins since load`)
end)

ot.onUnload(function()
    ot.log("bye")
end)
