-- Dispatcher: gives drivers their next job. /drivers, /loads and /dispatch for roles that may dispatcher.send
-- (`role allow <role> dispatcher.send`), /duty and /myjob for drivers.
-- The same is on a page in F2 (menu.luau).
local ot = require("./opentruck")
local loads = require("./loads")
local menu = require("./menu")
local orders = require("./orders")

local lists: { [string]: { loads.Load } } = {} -- dispatcher's key -> their last /loads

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
        p:send(`{driver.name} ({driver.id}) {orders.doing(driver)}`)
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
        p:send(`{i}. {orders.trip(load)}`)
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
        p:send(if orders.of[driver.key] then `{driver.name} doesn't have that job any more.` else `{driver.name} has no job from us.`)
        orders.take_back(driver.key)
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
    local why = orders.give(driver, load, if pay_text then tonumber(pay_text) else nil, p.key)
    p:send(if why then `Not sent: {why}` else `Sent to {driver.name}: {orders.trip(load)}, pays {orders.of[driver.key].pay}`)
end, "<player> <number|auto|off> [pay] - give a driver a job (dispatcher)")

ot.onCommand("duty", function(p)
    if p.key == "" then
        p:send("You need a player key for that.")
        return
    end
    p:send(if not orders.on_duty[p.key] then "You're on duty, a job comes soon. /duty again to stop." else "You're off duty.")
    orders.toggle_duty(p)
end, "- get jobs from the dispatcher, or stop")

ot.onCommand("myjob", function(p)
    local order = orders.of[p.key]
    if not order then
        p:send("You have no job from the dispatcher.")
        return
    end
    p:send(`{orders.trip(order.load)}. Pays {order.pay} on top.`)
    if not p.job then
        p:setGps(order.load.from.x, order.load.from.z)
    end
end, "- your job from the dispatcher, and the GPS to its pickup")

ot.onJobStart(function(p, job)
    local order = orders.of[p.key]
    if order and job.id == order.id then
        order.driving = true
        orders.tell_dispatcher(order, `{p.name} took {order.load.cargo} to {order.load.to.cityName}.`)
    end
end)

ot.onJobDeliver(function(p, job)
    local order = orders.of[p.key]
    if order and job.id == order.id then
        orders.of[p.key] = nil
        orders.tell_dispatcher(order, `{p.name} delivered {job.cargo}, {orders.round(job.damage * 100)}% damage, paid {job.paid}.`)
    end
end)

ot.onJobCancel(function(p, job)
    local order = orders.of[p.key]
    if order and job.id == order.id then
        orders.take_back(p.key)
        orders.tell_dispatcher(order, `{p.name} gave up {job.cargo} to {order.load.to.cityName}.`)
    end
end)

ot.onMenu(menu.pressed)

ot.onPlayerLeave(function(p)
    menu.forget(p)
    lists[p.key] = nil
    local order = orders.of[p.key]
    if order and not order.driving then -- the offer goes with them. In the middle of the job they can come back to it
        orders.of[p.key] = nil
    end
end)

ot.onLoad(function()
    if ot.settings.only_dispatched and not ot.rules.set("gameJobs", false) then
        ot.log("only_dispatched: another plugin decides about the game's jobs")
    end
end)

ot.every(20, function()
    for _, p in ot.players() do
        orders.find_work(p)
    end
end)

ot.every(5, menu.refresh)
