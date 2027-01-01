-- The dispatcher's page in F2. Drivers get their job and duty, who may dispatcher.send also gets the loads and the drivers.
local ot = require("./opentruck")
local loads = require("./loads")
local orders = require("./orders")

type Desk = { found: { loads.Load }, load: loads.Load?, driver: string?, note: string } -- driver = the key of the picked one

local MAX_LOADS, MAX_DRIVERS = 8, 50
local MAX_ROWS = 600 -- of a page, cities count too

local menu = {}
local cities = loads.cities()
local desks: { [string]: Desk } = {} -- by the dispatcher's key
local shown: { [number]: string } = {} -- player id -> what their page said last
local told = false

local function desk_of(p: ot.Player): Desk
    local desk: Desk = desks[p.key] or { found = {}, note = "" }
    desks[p.key] = desk
    return desk
end

local function picked_driver(desk: Desk): ot.Player?
    for _, p in ot.players() do
        if desk.driver and p.key == desk.driver then
            return p
        end
    end
    return nil
end

local function add(items: { ot.MenuItem }, item: ot.MenuItem)
    table.insert(items, item)
end

-- A list to pick from, or a field to type the name in when two lists and the drivers don't fit on a page.
local function city_field(id: string, text: string, drivers: number): ot.MenuItem
    if 2 * #cities + MAX_LOADS + drivers > MAX_ROWS then
        return { type = "input", id = id, text = text, hint = "City", max = 40 }
    end
    return { type = "select", id = id, text = text, options = cities :: any, hint = "City" }
end

local function add_desk(items: { ot.MenuItem }, desk: Desk)
    local load_rows: { ot.MenuRow } = {}
    for i, load in desk.found do
        load_rows[i] = { id = tostring(i), text = orders.trip(load), button = "Pick", disabled = load == desk.load }
    end
    local driver_rows: { ot.MenuRow } = {}
    for _, driver in ot.players() do
        if driver.key ~= "" and #driver_rows < MAX_DRIVERS then
            table.insert(driver_rows, {
                id = tostring(driver.id),
                text = driver.name,
                detail = orders.doing(driver),
                button = "Pick",
                disabled = driver.key == desk.driver,
            })
        end
    end
    local driver = picked_driver(desk)
    local order = if driver then orders.of[driver.key] else nil
    local parts: { ot.MenuItem } = {
        { type = "text", text = "1. Find a load", style = "title" },
        city_field("from", "From", #driver_rows),
        city_field("to", "To", #driver_rows),
        { type = "button", id = "find", text = "Find loads" },
        { type = "list", id = "loads", rows = load_rows, hint = "No loads yet" },
        { type = "text", text = "2. Pick a driver", style = "title" },
        { type = "list", id = "drivers", rows = driver_rows, search = true, hint = "Nobody with a player key is here" },
        { type = "text", text = "3. Send it", style = "title" },
        { type = "text", text = `Load: {if desk.load then orders.trip(desk.load) else "none picked"}` },
        { type = "text", text = `Driver: {if driver then driver.name else "none picked"}` },
        { type = "toggle", id = "own_pay", text = "Set the pay myself", value = false },
        { type = "number", id = "pay", text = "Pay", value = 500, min = 0, max = ot.settings.max_pay, step = 100 },
        { type = "button", id = "send", text = "Send the load", style = "accent", disabled = not driver or not desk.load },
        { type = "button", id = "auto", text = "Find one near them", disabled = not driver, sameLine = true },
        { type = "button", id = "off", text = "Take their job back", style = "warn", disabled = not order, sameLine = true },
        { type = "text", text = desk.note, style = "dim" },
        { type = "line" },
    }
    table.move(parts, 1, #parts, #items + 1, items)
end

local function add_own(items: { ot.MenuItem }, p: ot.Player)
    local order = orders.of[p.key]
    add(items, { type = "text", text = "Your job", style = "title" })
    if p.key == "" then
        add(items, { type = "text", text = "You need a player key to get jobs here." })
        return
    end
    add(items, {
        type = "text",
        text = if order
            then `{orders.trip(order.load)}. Pays {order.pay} on top.{if orders.hauling(p) then "" else " Take it in the freight market."}`
            else "You have no job from the dispatcher.",
    })
    if order and not p.job then
        add(items, { type = "button", id = "gps", text = "GPS to the pickup" })
    end
    local on = orders.on_duty[p.key]
    add(items, { type = "button", id = "duty", text = if on then "Go off duty" else "Go on duty", style = if on then "plain" else "accent" })
    add(items, { type = "text", text = if on then "You're on duty: you get jobs." else "On duty you get jobs.", style = "dim" })
end

-- Sends the page when something on it changed.
local function show(p: ot.Player)
    if not p.hasMenus then
        shown[p.id] = nil
        return
    end
    local staff = p.key ~= "" and p:can("dispatcher.send")
    local items: { ot.MenuItem } = {}
    if staff then
        add_desk(items, desk_of(p))
    end
    add_own(items, p)
    local parts = { p.key, tostring(staff) }
    for _, item in items do
        table.insert(parts, `{item.id}|{item.text}|{item.disabled}`)
        for _, row in item.rows or {} do
            table.insert(parts, `{row.id}|{row.text}|{row.detail}|{row.disabled}`)
        end
    end
    local now = table.concat(parts, "\n")
    if shown[p.id] == now then
        return
    end
    local ok, why = ot.menu.show(p, { title = "Dispatcher", items = items, can = if staff then "dispatcher.send" else nil })
    if ok then
        shown[p.id] = now
    elseif not told then
        told = true
        ot.log(`can't show the page: {why}`)
    end
end

function menu.refresh()
    for _, p in ot.players() do
        show(p)
    end
end

function menu.forget(p: ot.Player)
    shown[p.id] = nil
    desks[p.key] = nil
end

local function pressed_desk(p: ot.Player, event: ot.MenuEvent)
    local desk = desk_of(p)
    local id, driver = event.id, picked_driver(desk)
    desk.note = ""
    if id == "find" then
        local from, to = loads.city(event.values.from or ""), loads.city(event.values.to or "")
        desk.found = loads.between(from, to, MAX_LOADS)
        desk.load = nil
        desk.note = if #from == 0 or #to == 0 then "Pick both cities first." elseif #desk.found == 0 then "Nothing goes that way." else ""
    elseif id == "loads" then
        desk.load = desk.found[tonumber(event.row) or 0]
    elseif id == "drivers" then
        local who = ot.player(tonumber(event.row) or 0)
        desk.driver = if who and who.key ~= "" then who.key else nil
    elseif not driver then
        desk.note = "That driver is gone."
    elseif id == "off" then
        orders.take_back(driver.key)
        desk.note = `{driver.name} doesn't have that job any more.`
    elseif id == "send" or id == "auto" then
        local load = if id == "send" then desk.load elseif driver.hasPosition then loads.near(driver.x, driver.z) else nil
        if not load then
            desk.note = if id == "send" then "Pick a load first." else `Nothing fits near {driver.name}.`
            return
        end
        local why = orders.give(driver, load, if event.values.own_pay then event.values.pay else nil, p.key)
        desk.note = if why then `Not sent: {why}` else `Sent to {driver.name}: {orders.trip(load)}, pays {orders.of[driver.key].pay}`
        if not why then
            desk.load = nil
        end
    end
end

function menu.pressed(p: ot.Player, event: ot.MenuEvent)
    local order = orders.of[p.key]
    if event.id == "duty" then
        if p.key ~= "" then
            orders.toggle_duty(p)
        end
    elseif event.id == "gps" then
        if order then
            p:setGps(order.load.from.x, order.load.from.z)
        end
    elseif p:can("dispatcher.send") then
        pressed_desk(p, event)
    end
    menu.refresh()
end

return menu
