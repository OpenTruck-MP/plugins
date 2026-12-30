-- Chat tools: MOTD on join and /motd, a word filter (onChat), /roll, /where and /seen.
local ot = require("./opentruck")

local MOTD: string = ot.settings.motd
local BLOCKED_WORDS: { string } = {} -- lower case; matched anywhere in a word
for _, word in ot.settings.blocked_words do
    if word ~= "" then
        table.insert(BLOCKED_WORDS, string.lower(word))
    end
end
local last_seen: { [string]: number } = {} -- name -> ot.now() when they left

ot.onPlayerJoin(function(p)
    ot.after(3, function() -- after the client has its chat window up
        if p.online and MOTD ~= "" then
            p:send(MOTD)
        end
    end)
end)
ot.onPlayerLeave(function(p)
    last_seen[string.lower(p.name)] = ot.now()
end)

-- Filter: stars over blocked words; drop lines that are only shouting (> 20 letters, all caps).
ot.onChat(function(p, text)
    local letters = string.gsub(text, "[^%a]", "")
    if #letters > 20 and letters == string.upper(letters) then
        p:send("Please don't shout.")
        return false
    end
    local out = text
    for _, word in BLOCKED_WORDS do
        local from = 1
        while true do
            local start, stop = string.find(string.lower(out), word, from, true)
            if not start or not stop then
                break
            end
            out = string.sub(out, 1, start - 1) .. string.rep("*", stop - start + 1) .. string.sub(out, stop + 1)
            from = stop + 1
        end
    end
    return if out ~= text then out else nil
end)

ot.onCommand("motd", function(p)
    p:send(MOTD)
end, "- the message of the day")

ot.onCommand("roll", function(p, args)
    local sides = tonumber(args) or 6
    sides = math.clamp(math.floor(sides), 2, 1000)
    ot.say(`{p.name} rolls a d{sides}: {math.random(1, sides)}`)
end, "[sides] - roll a die for everyone to see")

ot.onCommand("where", function(p)
    if not p.hasPosition then
        p:send("No position from you yet.")
        return
    end
    p:send(`You are at {math.floor(p.x)}, {math.floor(p.z)}, {math.floor(p.speed * 3.6)} km/h`)
end, "- your position")

ot.onCommand("seen", function(p, args)
    local name = string.lower(args)
    for _, other in ot.players() do
        if string.lower(other.name) == name then
            p:send(`{other.name} is online now.`)
            return
        end
    end
    local at = last_seen[name]
    p:send(if at then `{args} left {math.floor((ot.now() - at) / 60)} min ago.` else `Haven't seen {args} since the server started.`)
end, "<name> - when someone was last online")

-- /barrier: a road barrier on the ground 15 m east of you (ot.props + ground = true, which raycasts in your game).
-- Not saved: they go when the plugin unloads. /barrier clear removes yours.
local BARRIER = "/model/barrier/road/tx_plastic_barrier02.pmd"
local barriers: { [number]: { number } } = {}
ot.onCommand("barrier", function(p, args)
    local mine = barriers[p.id] or {}
    barriers[p.id] = mine
    if args == "clear" then
        for _, id in mine do
            ot.props.remove(id)
        end
        p:send(`Removed {#mine} barrier(s).`)
        table.clear(mine)
        return
    end
    if not p.hasPosition then
        p:send("No position from you yet.")
        return
    end
    local id, err = ot.props.spawn({ model = BARRIER, x = p.x + 15, y = 0, z = p.z, heading = 90, ground = true })
    if id then
        table.insert(mine, id)
        p:send(`Barrier #{id} placed 15 m east of you.`)
    else
        p:send(`No barrier: {err}`)
    end
end, "[clear] - a road barrier 15 m east of you")
