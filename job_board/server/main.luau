-- Job board: keeps `slots` server contracts on offer and swaps the oldest for a new one every `rotate_minutes` (settings.toml).
-- Contracts start at a job point near a random online player (ot.jobs.nearest, the server's company table) and go to a
-- company that accepts the cargo, MIN_KM..MAX_KM away. Base-game map only: the server doesn't know who owns which map
-- DLC, and a player without it can't take the job. Without a table or anyone online it falls back to FALLBACK.
-- /depot lists the job points nearest to you. Its jobs are not saved; they go away when the plugin unloads, so admin
-- jobs (`job post`) are never touched.
local ot = require("./opentruck")

local SLOTS: number = ot.settings.slots
local ROTATE_MINUTES: number = math.max(1, ot.settings.rotate_minutes)
local NEAR_POINTS = 8 -- pick the source among this many job points nearest the player
local KM_PER_METRE = 0.024 -- straight game metres -> road km, roughly (docs/11 "Distance")
local MIN_KM: number, MAX_KM: number = ot.settings.min_km, ot.settings.max_km

-- Base-game companies and cargo (opentruck-work\jobs\catalog.json, docs/11), when nothing better is known.
local FALLBACK: { ot.JobSpec } = {
    { srcCompany = "sf_port", srcCity = "san_francisc", dstCompany = "port_la", dstCity = "los_angeles", cargo = "beverages" },
    { srcCompany = "port_la", srcCity = "los_angeles", dstCompany = "sf_port", dstCity = "san_francisc", cargo = "cans" },
}

local posted: { number } = {} -- our job ids, oldest first
local next_fallback = 1
local points: { ot.JobPoint } = {} -- base-game job points
local cargo_of: { [string]: ot.CompanyCargo } = {}

local function cargo(company: string): ot.CompanyCargo
    local known = cargo_of[company]
    if not known then
        known = ot.jobs.cargo(company)
        cargo_of[company] = known
    end
    return known
end

local function pick<T>(list: { T }): T?
    return if #list > 0 then list[math.random(#list)] else nil
end

local function accepts(company: string, what: string): boolean
    return table.find(cargo(company).accepts, what) ~= nil
end

-- A contract from a job point near (x, z), or nil.
local function contract_near(x: number, z: number): ot.JobSpec?
    local sources = ot.jobs.nearest(x, z, NEAR_POINTS, true)
    for _ = 1, 10 do
        local src = pick(sources)
        local what = src and pick(cargo(src.company).sends)
        if src and what then
            local targets: { ot.JobPoint } = {}
            for _, dst in points do
                local km = math.sqrt((dst.x - src.x) ^ 2 + (dst.z - src.z) ^ 2) * KM_PER_METRE
                if dst.city ~= src.city and km >= MIN_KM and km <= MAX_KM and accepts(dst.company, what) then
                    table.insert(targets, dst)
                end
            end
            local dst = pick(targets)
            if dst then
                return { srcCompany = src.company, srcCity = src.city, dstCompany = dst.company, dstCity = dst.city, cargo = what }
            end
        end
    end
    return nil
end

local function next_contract(): ot.JobSpec
    local located: { ot.Player } = {}
    for _, p in ot.players() do
        if p.hasPosition then
            table.insert(located, p)
        end
    end
    local p = pick(located)
    local spec = p and #points > 0 and contract_near(p.x, p.z)
    if spec then
        return spec
    end
    spec = FALLBACK[next_fallback]
    next_fallback = next_fallback % #FALLBACK + 1
    return spec
end

local function post_next()
    local spec = next_contract()
    local id, err = ot.jobs.post(spec)
    if id then
        table.insert(posted, id)
        ot.broadcast(`New contract: {spec.cargo} {spec.srcCompany}.{spec.srcCity} -> {spec.dstCompany}.{spec.dstCity}`)
    else
        ot.log(`could not post {spec.cargo}: {err}`)
    end
end

ot.onLoad(function()
    points = ot.jobs.companies(true)
    ot.log(`{#points} base-game job points`)
    -- the first contracts wait a little, so players who are online by then (and their positions) count
    ot.after(30, function()
        for _ = 1, SLOTS do
            post_next()
        end
    end)
end)

ot.every(ROTATE_MINUTES * 60, function()
    local oldest = table.remove(posted, 1)
    if oldest then
        ot.jobs.remove(oldest)
    end
    post_next()
end)

ot.onCommand("depot", function(p, args)
    if not p.hasPosition then
        p:send("No position from your game yet")
        return
    end
    local count = math.clamp(tonumber(args) or 3, 1, 10)
    local near = ot.jobs.nearest(p.x, p.z, count)
    if #near == 0 then
        p:send("This server has no company table")
        return
    end
    for i, point in near do
        local dlc = if point.dlc ~= "" then ` [{point.dlc}]` else ""
        p:send(`{i}. {point.company} in {point.cityName}, {math.floor((point.distance or 0) + 0.5)} m{dlc}`)
    end
end, "/depot [n]: the job points (companies) nearest to you")
