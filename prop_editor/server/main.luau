-- Prop editor, server part: who may place props (`allowed`) and the checks on everything a client sends. The client part
-- (client/main.luau) only asks; the props are made here with ot.props.spawn (saved: they stay across restarts, and players
-- can't move or delete them with `model` commands).
local ot = require("@opentruck")
local protocol = require("@shared/protocol")

-- These roles may always place props, compared lower-case ("Admin" there = admin here). For others the host types
-- `role allow <role> prop_editor.place`.
local ALLOWED_ROLES: { [string]: boolean } = { owner = true, admin = true }
local PER_PLAYER: number = ot.settings.per_player -- props one player may place per session
local RATE, BURST = 4, 8    -- place requests per second (token bucket)

type Session = { placed: { number }, tokens: number, at: number, model: string? }
local sessions: { [number]: Session } = {}

local function session(p: any): Session
    local found = sessions[p.id]
    if found then
        return found
    end
    local fresh: Session = { placed = {}, tokens = BURST, at = ot.now(), model = nil }
    sessions[p.id] = fresh
    return fresh
end

local function allowed(p: any): boolean
    return ALLOWED_ROLES[string.lower(p.role)] == true or p:can("prop_editor.place")
end

local function reply(p: any, msg: { [string]: any })
    ot.net.send(p, msg)
end

local function num(v: any, lo: number, hi: number): number?
    if type(v) ~= "number" or v ~= v or v < lo or v > hi then
        return nil
    end
    return v
end

-- A game model path the server will hand out: /..., .pmd, plain characters, no "..".
local function model_path(m: any): string?
    if type(m) ~= "string" or #m < 6 or #m > 160 then
        return nil
    end
    if not string.match(m, "^/[%w_/%.%-]+%.pmd$") or string.find(m, "..", 1, true) then
        return nil
    end
    return m
end

local function place(p: any, msg: { [string]: any })
    local s = session(p)
    local now = ot.now()
    s.tokens = math.min(BURST, s.tokens + (now - s.at) * RATE)
    s.at = now
    if s.tokens < 1 then
        return reply(p, { op = "error", why = "slow down" })
    end
    s.tokens -= 1
    if not allowed(p) then
        return reply(p, { op = "error", why = "only admins may place props" })
    end
    if #s.placed >= PER_PLAYER then
        return reply(p, { op = "error", why = `you placed {PER_PLAYER} props already (Backspace undoes)` })
    end
    local model = model_path(msg.model)
    local pose = msg.pose
    if not model or type(pose) ~= "table" then
        return reply(p, { op = "error", why = "bad request" })
    end
    if not ot.props.allowed(model) then
        return reply(p, { op = "error", why = "this server doesn't allow that model" })
    end
    local x, y, z = num(pose.x, -1e7, 1e7), num(pose.y, -1e4, 1e4), num(pose.z, -1e7, 1e7)
    local heading = num(pose.heading, -1e6, 1e6)
    local pitch = num(pose.pitch or 0, -protocol.MAX_TILT, protocol.MAX_TILT)
    local roll = num(pose.roll or 0, -protocol.MAX_TILT, protocol.MAX_TILT)
    if not (x and y and z and heading and pitch and roll) then
        return reply(p, { op = "error", why = "bad position or angles" })
    end
    if not p.hasPosition then
        return reply(p, { op = "error", why = "no position from you yet" })
    end
    if math.sqrt((x - p.x) ^ 2 + (z - p.z) ^ 2) > protocol.MAX_DISTANCE or math.abs(y - p.y) > protocol.MAX_HEIGHT then
        return reply(p, { op = "error", why = `too far from you (within {protocol.MAX_DISTANCE} m)` })
    end
    local id, err = ot.props.spawn({
        model = model,
        x = x,
        y = y,
        z = z,
        heading = heading % 360,
        pitch = pitch,
        roll = roll,
        solid = msg.solid ~= false,  -- trucks collide with it unless the editor said not to
        save = true,
    })
    if not id then
        return reply(p, { op = "error", why = err or "refused" })
    end
    table.insert(s.placed, id)
    ot.log(`{p.name} placed #{id} {model} at ({math.floor(x)}, {math.floor(y)}, {math.floor(z)})`)
    reply(p, { op = "placed", id = id })
end

local function undo(p: any)
    local s = session(p)
    if not allowed(p) then
        return reply(p, { op = "error", why = "only admins may place props" })
    end
    local id = table.remove(s.placed)
    if not id then
        return reply(p, { op = "error", why = "nothing to undo" })
    end
    ot.props.remove(id)
    ot.log(`{p.name} removed #{id} (undo)`)
    reply(p, { op = "removed", id = id })
end

-- Click to remove: the aim ray passes through props (they have no collider), so the client sends the ground point under
-- the cursor and the nearest of this plugin's props within PICK_RADIUS goes.
local function remove_at(p: any, msg: { [string]: any })
    if not allowed(p) then
        return reply(p, { op = "error", why = "only admins may remove props" })
    end
    local x, y, z = num(msg.x, -1e7, 1e7), num(msg.y, -1e4, 1e4), num(msg.z, -1e7, 1e7)
    if not (x and y and z) or not p.hasPosition then
        return reply(p, { op = "error", why = "bad request" })
    end
    if math.sqrt((x - p.x) ^ 2 + (z - p.z) ^ 2) > protocol.MAX_DISTANCE then
        return reply(p, { op = "error", why = `too far from you (within {protocol.MAX_DISTANCE} m)` })
    end
    local best, best_d = nil, protocol.PICK_RADIUS
    for _, prop in ot.props.list() do
        local d = math.sqrt((prop.x - x) ^ 2 + (prop.z - z) ^ 2)
        if prop.owner == ot.plugin.id and d <= best_d and math.abs(prop.y - y) < 10 then
            best, best_d = prop.id, d
        end
    end
    if not best then
        return reply(p, { op = "error", why = "no editor prop there" })
    end
    ot.props.remove(best)
    local s = session(p)
    for i, id in s.placed do
        if id == best then
            table.remove(s.placed, i)
            break
        end
    end
    ot.log(`{p.name} removed #{best} (click)`)
    reply(p, { op = "removed", id = best })
end

ot.onClientMessage(function(p, msg)
    if type(msg) ~= "table" then
        return
    end
    if msg.op == "place" then
        place(p, msg)
    elseif msg.op == "undo" then
        undo(p)
    elseif msg.op == "remove" then
        remove_at(p, msg)
    end
end)

ot.onCommand("place", function(p, args)
    if not allowed(p) then
        p:send("/place: only admins may place props")
        return
    end
    local s = session(p)
    local verb, rest = string.match(args, "^%s*(%a+)%s*(.-)%s*$")
    if verb == "remove" or verb == "clear" then  -- this plugin's props (also older sessions'): near you, or all
        local radius = if verb == "remove" then tonumber(rest) or 10 else math.huge
        if verb == "remove" and not p.hasPosition then
            p:send("/place remove: no position from you yet")
            return
        end
        local removed = 0
        for _, prop in ot.props.list() do
            if prop.owner == ot.plugin.id and (radius == math.huge or math.sqrt((prop.x - p.x) ^ 2 + (prop.z - p.z) ^ 2) <= radius) then
                ot.props.remove(prop.id)
                removed += 1
            end
        end
        table.clear(s.placed)
        ot.log(`{p.name}: /place {verb} removed {removed}`)
        p:send(`Removed {removed} prop(s){if verb == "remove" then ` within {radius} m` else ""}.`)
        return
    end
    local model = string.match(args, "^%s*(.-)%s*$") or ""
    if model == "" then
        model = s.model or ""
    end
    if model == "" or #model > 160 or string.find(model, "%c") then
        p:send("/place <model>: a catalog name (model search), token or /model/...pmd path")
        return
    end
    s.model = model
    local ok, err = ot.net.send(p, { op = "start", model = model })
    if not ok then
        p:send(`/place: {err}`)
    end
end, "<model> - place props where you aim (admins; Esc leaves). /place remove [m] - the editor's props near you (10 m), /place clear - all of them")

ot.onPlayerLeave(function(p)
    sessions[p.id] = nil
end)
