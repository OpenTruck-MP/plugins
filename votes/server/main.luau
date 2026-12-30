-- Votes: /vote starts one, /yes and /no answer it. One vote at a time, one answer per player key, guests don't count.
local ot = require("./opentruck")

local SECONDS = math.clamp(ot.settings.seconds, 10, 600)
local PERCENT = math.clamp(ot.settings.percent, 0, 99)
local MIN_YES = math.max(ot.settings.min_yes, 1)
local WAIT = ot.settings.wait * 60

-- against = the key of the player it would kick, "" = nobody
type Vote = { text: string, answers: { [string]: boolean }, against: string, pass: () -> (), timer: number }
local vote: Vote? = nil
local last_start: { [string]: number } = {} -- who -> ot.now() when they started one

local function who(p: ot.Player): string -- the key, so leaving and coming back isn't a second vote
    return if p.key ~= "" then p.key else `id {p.id}`
end

local function count(v: Vote): (number, number)
    local yes, no = 0, 0
    for _, answer in v.answers do
        if answer then
            yes += 1
        else
            no += 1
        end
    end
    return yes, no
end

local function finish()
    local v = vote
    if not v then
        return
    end
    vote = nil
    ot.cancel(v.timer)
    local yes, no = count(v)
    if yes < MIN_YES then
        ot.say(`Vote failed: {v.text}. {yes} yes, {no} no, it needs {MIN_YES} yes.`)
    elseif yes * 100 <= PERCENT * (yes + no) then
        ot.say(`Vote failed: {v.text}. {yes} yes, {no} no.`)
    else
        ot.say(`Vote passed: {v.text}. {yes} yes, {no} no.`)
        v.pass()
    end
end

local function may_vote(p: ot.Player, v: Vote): boolean
    return not p.guest and who(p) ~= v.against
end

local function answer(p: ot.Player, yes: boolean)
    local v = vote
    if not v then
        p:send("There's no vote right now.")
    elseif p.guest then
        p:send("You're new here, so you can't vote yet.")
    elseif who(p) == v.against then
        p:send("You can't vote about yourself.")
    else
        v.answers[who(p)] = yes
        p:send(if yes then "You voted yes." else "You voted no.")
        for _, other in ot.players() do -- everyone answered: no need to wait
            if may_vote(other, v) and v.answers[who(other)] == nil then
                return
            end
        end
        finish()
    end
end

local function find(name: string): ot.Player? -- an id, a name or the start of one
    name = string.lower(name)
    local id = tonumber(name)
    local by_id = if id then ot.player(id) else nil
    if by_id then
        return by_id
    end
    local found: ot.Player? = nil
    for _, p in ot.players() do
        local other = string.lower(p.name)
        if other == name then
            return p
        elseif string.sub(other, 1, #name) == name then
            if found then
                return nil -- two match
            end
            found = p
        end
    end
    return found
end

type Topic = { text: string, pass: () -> () }
local SIMPLE: { [string]: Topic } = {
    rain = { text = "make it rain", pass = function()
        ot.weather.set(true)
    end },
    clear = { text = "stop the rain", pass = function()
        ot.weather.set(false)
    end },
    day = { text = "make it day", pass = function()
        ot.time.set(10)
    end },
    night = { text = "make it night", pass = function()
        ot.time.set(22)
    end },
}

local allowed: { [string]: boolean } = {}
local usage = {}
for _, topic in ot.settings.topics do
    if topic == "kick" or SIMPLE[topic] then
        allowed[topic] = true
        table.insert(usage, if topic == "kick" then "/vote kick <player>" else `/vote {topic}`)
    else
        ot.log(`there's no topic "{topic}", see topics in the settings`)
    end
end

ot.onCommand("vote", function(p, args)
    local topic, rest = string.match(args, "^(%S*)%s*(.*)$")
    topic, rest = string.lower(topic or ""), rest or ""
    if not allowed[topic] then
        p:send(if #usage > 0 then `Usage: {table.concat(usage, ", ")}` else "There's nothing to vote about here.")
        return
    end
    if p.guest then
        p:send("You're new here, so you can't start a vote yet.")
        return
    end
    if vote then
        p:send(`There's a vote already: {vote.text}. /yes or /no`)
        return
    end
    local last = last_start[who(p)]
    if last and ot.now() - last < WAIT then
        p:send(`You can start another vote in {math.ceil((WAIT - (ot.now() - last)) / 60)} min.`)
        return
    end

    local new: Vote
    if topic == "kick" then
        local target = if rest ~= "" then find(rest) else nil
        if not target then
            p:send(if rest == "" then "Usage: /vote kick <player>" else `No player '{rest}' (or more than one matches).`)
            return
        elseif target == p then
            p:send("You can't vote yourself out.")
            return
        elseif ot.settings.protect_roles and target.role ~= "" then
            p:send(`{target.name} is staff here.`)
            return
        end
        local key = who(target)
        new = { text = `kick {target.name}`, answers = {}, against = key, timer = 0, pass = function()
            for _, other in ot.players() do -- they may have left and come back
                if who(other) == key then
                    other:kick("The players voted you out")
                end
            end
        end }
    else
        local simple = SIMPLE[topic]
        new = { text = simple.text, answers = {}, against = "", timer = 0, pass = simple.pass }
    end
    new.timer = ot.after(SECONDS, finish)
    vote = new
    last_start[who(p)] = ot.now()
    ot.log(`{p.name} ({who(p)}) started a vote: {new.text}`)
    ot.say(`{p.name} wants to {new.text}. /yes or /no, {SECONDS} seconds`)
    answer(p, true)
end, "- start a vote")

ot.onCommand("yes", function(p)
    answer(p, true)
end)
ot.onCommand("no", function(p)
    answer(p, false)
end)
