-- The jobs drivers were given, and who wants one.
local ot = require("./opentruck")
local loads = require("./loads")

export type Order = { id: number, load: loads.Load, pay: number, by: string, driving: boolean } -- by = the dispatcher's key, "" = automatic

local of: { [string]: Order } = {} -- driver's key -> the job they were given
local on_duty: { [string]: boolean } = {}
local orders = { of = of, on_duty = on_duty }

function orders.round(n: number): number
    return math.floor(n + 0.5)
end

function orders.trip(load: loads.Load): string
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

local function dispatcher_on(): boolean
    for _, p in ot.players() do
        if p:can("dispatcher.send") then
            return true
        end
    end
    return false
end

function orders.tell_dispatcher(order: Order, text: string)
    local p = by_key(order.by)
    if p then
        p:send(text)
    end
end

function orders.take_back(key: string)
    local order = of[key]
    if order then
        of[key] = nil
        ot.jobs.remove(order.id)
    end
end

-- Are they on the road with the job from us? Also when they came back in the middle of it, then there was no start.
function orders.hauling(driver: ot.Player): boolean
    local order, job = of[driver.key], driver.job
    return order ~= nil and (order.driving or (job ~= nil and job.id == order.id))
end

-- Gives a driver this load. Returns why not, or nil when it worked.
function orders.give(driver: ot.Player, load: loads.Load, pay: number?, by: string): string?
    if driver.key == "" then
        return "they have no player key"
    elseif not driver.hasPosition then
        return "no position from them yet"
    elseif orders.hauling(driver) then
        return "they're still on the last one"
    end
    local empty = loads.km(driver.x, driver.z, load.from)
    local full = loads.km(load.from.x, load.from.z, load.to)
    local total = pay or orders.round(full * ot.settings.pay_per_km + empty * ot.settings.empty_pay_per_km)
    total = math.clamp(total, 0, ot.settings.max_pay)
    orders.take_back(driver.key)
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
    of[driver.key] = { id = id, load = load, pay = total, by = by, driving = false }
    driver:send(`New job: {orders.trip(load)}.`)
    driver:send(`{orders.round(empty)} km to the pickup, then about {orders.round(full)} km. Pays {total} on top. Take it in the freight market.`)
    if not driver.job then
        driver:setGps(load.from.x, load.from.z)
    end
    return nil
end

-- For drivers on duty without a job, while no dispatcher is on.
function orders.find_work(driver: ot.Player)
    if not ot.settings.auto or not on_duty[driver.key] or of[driver.key] or driver.job or not driver.hasPosition or dispatcher_on() then
        return
    end
    local load = loads.near(driver.x, driver.z)
    local why = if load then orders.give(driver, load, nil, "") else "nothing fits near them"
    if why then
        ot.log(`no job for {driver.name}: {why}`)
    end
end

-- What a driver is doing, for the dispatcher.
function orders.doing(driver: ot.Player): string
    local near = if driver.hasPosition then ot.jobs.nearest(driver.x, driver.z, 1)[1] else nil
    local job, order = driver.job, of[driver.key]
    local doing = if job
        then `{job.cargo} to {job.dstCity}`
        elseif order then `was given {order.load.cargo} from {order.load.from.cityName}`
        elseif on_duty[driver.key] then "on duty, free"
        elseif driver.jobsKnown then "free"
        else "no job info"
    return `near {if near then near.cityName else "?"}: {doing}`
end

-- Returns whether they're on duty now.
function orders.toggle_duty(driver: ot.Player): boolean
    on_duty[driver.key] = if on_duty[driver.key] then nil else true
    orders.find_work(driver)
    return on_duty[driver.key] == true
end

return orders
