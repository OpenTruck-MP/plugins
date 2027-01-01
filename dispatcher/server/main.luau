-- Dispatcher: gives drivers their next job. /drivers, /loads and /dispatch for roles that may dispatcher.send
-- (`role allow <role> dispatcher.send`), /duty and /myjob for drivers.
local ot = require("./opentruck")
local loads = require("./loads")

type Order = { id: number, load: loads.Load, pay: number, by: string, driving: boolean } -- by = the dispatcher's key, "" = automatic

local orders: { [string]: Order } = {} -- driver's key -> the job they were given
local on_duty: { [string]: boolean } = {}
local lists: { [string]: { loads.Load } } = {} -- dispatcher's key -> their last /loads

local function round(n: number): number
    return math.floor(n + 0.5)
end

local function trip(load: loads.Load): string
    local dlc = if load.from.dlc ~= "" or load.to.dlc ~= "" then " [map DLC]" else ""
    return `{load.cargo}, {load.from.company} in {load.from.cityName} to {load.to.company} in {load.to.cityName}{dlc}`
end

local function by_key(key: string): ot.Player?
    for _, p in ot.players() do
        if key ~= "" and p.key == key then
            return p
        end
    end
    return nil
end

-- By id or name.
local function find_player(who: string): ot.Player?
    for _, p in ot.players() do
        if string.lower(p.name) == string.lower(who) then
            return p
        end
    end
    return ot.player(tonumber(who) or 0)
end

local function is_choice(what: string?): boolean
    return what == "auto" or what == "off" or tonumber(what or "") ~= nil
end

local function dispatcher_on(): boolean
    for _, p in ot.players() do
        if p:can("dispatcher.send") then
            return true
        end
    end
    return false
end

local function tell_dispatcher(order: Order, text: string)
    local p = by_key(order.by)
    if p then
        p:send(text)
    end
end

local function take_back(key: string)
    local order = orders[key]
    if order then
        orders[key] = nil
        ot.jobs.remove(order.id)
    end
end

-- Gives a driver this load. Returns why not, or nil when it worked.
local function give(driver: ot.Player, load: loads.Load, pay: number?, by: string): string?
    if driver.key == "" then
        return "they have no player key"
    elseif not driver.hasPosition then
        return "no position from them yet"
    elseif orders[driver.key] and orders[driver.key].driving then
        return "they're still on the last one"
    end
    local empty = loads.km(driver.x, driver.z, load.from)
    local full = loads.km(load.from.x, load.from.z, load.to)
    local total = pay or round(full * ot.settings.pay_per_km + empty * ot.settings.empty_pay_per_km)
    total = math.clamp(total, 0, ot.settings.max_pay)
    take_back(driver.key)
    local id, why = driver:offerJob({
        srcCompany = load.from.company,
        srcCity = load.from.city,
        dstCompany = load.to.company,
        dstCity = load.to.city,
        cargo = load.cargo,
        pay = total,
    })
    if not id then
        return why or "the server refused it"
    end
    orders[driver.key] = { id = id, load = load, pay = total, by = by, driving = false }
    driver:send(`New job: {trip(load)}.`)
    driver:send(`{round(empty)} km to the pickup, then about {round(full)} km. Pays {total} on top. Take it in the freight market.`)
    if not driver.job then
        driver:setGps(load.from.x, load.from.z)
    end
    return nil
end

-- For drivers on duty without a job, while no dispatcher is on.
local function find_work(driver: ot.Player)
    if not ot.settings.auto or not on_duty[driver.key] or orders[driver.key] or driver.job or not driver.hasPosition or dispatcher_on() then
        return
    end
    local load = loads.near(driver.x, driver.z)
    local why = if load then give(driver, load, nil, "") else "nothing fits near them"
    if why then
        ot.log(`no job for {driver.name}: {why}`)
    end
end

local function allowed(p: ot.Player): boolean
    if p:can("dispatcher.send") then
        return true
    end
    p:send("That's for dispatchers.")
    return false
end

ot.onCommand("drivers", function(p)
    if not allowed(p) then
        return
    end
    for _, driver in ot.players() do
        local near = if driver.hasPosition then ot.jobs.nearest(driver.x, driver.z, 1)[1] else nil
        local job, order = driver.job, orders[driver.key]
        local doing = if job
            then `{job.cargo} to {job.dstCity}`
            elseif order then `was given {order.load.cargo} from {order.load.from.cityName}`
            elseif on_duty[driver.key] then "on duty, free"
            elseif driver.jobsKnown then "free"
            else "no job info"
        p:send(`{driver.name} ({driver.id}) near {if near then near.cityName else "?"}: {doing}`)
    end
end, "- where the drivers are and what they haul (dispatcher)")

ot.onCommand("loads", function(p, args)
    if not allowed(p) then
        return
    end
    local from_name, to_name = string.match(args, "^(.-)%s+to%s+(.+)$")
    if not from_name or not to_name then
        p:send("Usage: /loads <city> to <city>, like /loads Phoenix to Los Angeles")
        return
    end
    local from, to = loads.city(from_name), loads.city(to_name)
    if #from == 0 or #to == 0 then
        p:send(`I don't know {if #from == 0 then from_name else to_name}.`)
        return
    end
    local found = loads.between(from, to, 5)
    lists[p.key] = found
    for i, load in found do
        p:send(`{i}. {trip(load)}`)
    end
    p:send(if #found == 0 then "Nothing goes that way." else "Give one to a driver: /dispatch <player> <number> [pay]")
end, "<city> to <city> - what could go that way (dispatcher)")

ot.onCommand("dispatch", function(p, args)
    if not allowed(p) then
        return
    end
    local who, what, pay_text = string.match(args, "^(.+)%s+(%S+)%s+(%d+)$")
    if not who or not is_choice(what) then -- no pay given
        who, what = string.match(args, "^(.+)%s+(%S+)$")
        pay_text = nil
    end
    if not who or not what or not is_choice(what) then
        p:send("Usage: /dispatch <player> <number from /loads, auto or off> [pay]")
        return
    end
    local driver = find_player(who)
    if not driver then
        p:send(`There's no player {who}.`)
        return
    elseif what == "off" then
        p:send(if orders[driver.key] then `{driver.name} doesn't have that job any more.` else `{driver.name} has no job from us.`)
        take_back(driver.key)
        return
    end
    local load: loads.Load?
    if what == "auto" then
        load = if driver.hasPosition then loads.near(driver.x, driver.z) else nil
    else
        local list = lists[p.key]
        load = if list then list[tonumber(what) or 0] else nil
    end
    if not load then
        p:send(if what == "auto" then `Nothing fits near {driver.name}.` else `There's no load {what}, use /loads first.`)
        return
    end
    local why = give(driver, load, if pay_text then tonumber(pay_text) else nil, p.key)
    p:send(if why then `Not sent: {why}` else `Sent to {driver.name}: {trip(load)}, pays {orders[driver.key].pay}`)
end, "<player> <number|auto|off> [pay] - give a driver a job (dispatcher)")

ot.onCommand("duty", function(p)
    if p.key == "" then
        p:send("You need a player key for that.")
        return
    end
    on_duty[p.key] = if on_duty[p.key] then nil else true
    p:send(if on_duty[p.key] then "You're on duty, a job comes soon. /duty again to stop." else "You're off duty.")
    find_work(p)
end, "- get jobs from the dispatcher, or stop")

ot.onCommand("myjob", function(p)
    local order = orders[p.key]
    if not order then
        p:send("You have no job from the dispatcher.")
        return
    end
    p:send(`{trip(order.load)}. Pays {order.pay} on top.`)
    if not p.job then
        p:setGps(order.load.from.x, order.load.from.z)
    end
end, "- your job from the dispatcher, and the GPS to its pickup")

ot.onJobStart(function(p, job)
    local order = orders[p.key]
    if order and job.id == order.id then
        order.driving = true
        tell_dispatcher(order, `{p.name} took {order.load.cargo} to {order.load.to.cityName}.`)
    end
end)

ot.onJobDeliver(function(p, job)
    local order = orders[p.key]
    if order and job.id == order.id then
        orders[p.key] = nil
        tell_dispatcher(order, `{p.name} delivered {job.cargo}, {round(job.damage * 100)}% damage, paid {job.paid}.`)
    end
end)

ot.onJobCancel(function(p, job)
    local order = orders[p.key]
    if order and job.id == order.id then
        take_back(p.key)
        tell_dispatcher(order, `{p.name} gave up {job.cargo} to {order.load.to.cityName}.`)
    end
end)

ot.onPlayerLeave(function(p)
    lists[p.key] = nil
    local order = orders[p.key]
    if order and not order.driving then -- the offer goes with them. In the middle of the job they can come back to it
        orders[p.key] = nil
    end
end)

ot.onLoad(function()
    if ot.settings.only_dispatched and not ot.rules.set("gameJobs", false) then
        ot.log("only_dispatched: another plugin decides about the game's jobs")
    end
end)

ot.every(20, function()
    for _, p in ot.players() do
        find_work(p)
    end
end)
