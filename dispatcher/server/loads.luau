-- Finds loads: a company that sends something, and another one that takes it.
local ot = require("./opentruck")

export type Load = { from: ot.JobPoint, to: ot.JobPoint, cargo: string }
export type City = { id: string, text: string }

local KM_PER_METRE = 0.024 -- straight game metres to road km, roughly

local loads = {}
local points = ot.jobs.companies(not ot.settings.dlc)
local cargo_of: { [string]: ot.CompanyCargo } = {}

local function cargo(company: string): ot.CompanyCargo
    local known = cargo_of[company] or ot.jobs.cargo(company)
    cargo_of[company] = known
    return known
end

local function shuffle<T>(list: { T })
    for i = #list, 2, -1 do
        local k = math.random(i)
        list[i], list[k] = list[k], list[i]
    end
end

function loads.km(x: number, z: number, to: ot.JobPoint): number
    return math.sqrt((to.x - x) ^ 2 + (to.z - z) ^ 2) * KM_PER_METRE
end

-- Every city with something to haul, by name.
function loads.cities(): { City }
    local seen: { [string]: boolean } = {}
    local cities: { City } = {}
    for _, point in points do
        if not seen[point.city] then
            seen[point.city] = true
            table.insert(cities, { id = point.city, text = point.cityName })
        end
    end
    table.sort(cities, function(a: City, b: City)
        return a.text < b.text
    end)
    return cities
end

-- The job points of a city, by its name or its token ("Los Angeles", "los_angeles").
function loads.city(name: string): { ot.JobPoint }
    local wanted = string.lower(name)
    local found: { ot.JobPoint } = {}
    for _, point in points do
        if string.lower(point.cityName) == wanted or point.city == wanted then
            table.insert(found, point)
        end
    end
    return found
end

-- Up to `count` different loads from one list of places to another, in random order.
function loads.between(from: { ot.JobPoint }, to: { ot.JobPoint }, count: number): { Load }
    local sources, targets = table.clone(from), table.clone(to)
    shuffle(sources)
    shuffle(targets)
    local found: { Load } = {}
    local used: { [string]: boolean } = {}
    for _, source in sources do
        for _, target in targets do
            local both: { string } = {}
            if source.company ~= target.company or source.city ~= target.city then
                local accepts = cargo(target.company).accepts
                for _, what in cargo(source.company).sends do
                    if not used[what] and table.find(accepts, what) then
                        table.insert(both, what)
                    end
                end
            end
            if #both > 0 then
                local what = both[math.random(#both)]
                used[what] = true
                table.insert(found, { from = source, to = target, cargo = what })
                if #found >= count then
                    return found
                end
            end
        end
    end
    return found
end

-- A load for a driver at x/z, within the distances in the settings. nil = nothing fits.
function loads.near(x: number, z: number): Load?
    local s = ot.settings
    local sources: { ot.JobPoint } = {}
    for _, point in points do
        local empty = loads.km(x, z, point)
        if empty >= s.auto_empty_min_km and empty <= s.auto_empty_max_km then
            table.insert(sources, point)
        end
    end
    shuffle(sources)
    for i = 1, math.min(#sources, 20) do
        local targets: { ot.JobPoint } = {}
        for _, point in points do
            local trip = loads.km(sources[i].x, sources[i].z, point)
            if trip >= s.auto_min_km and trip <= s.auto_max_km then
                table.insert(targets, point)
            end
        end
        local found = loads.between({ sources[i] }, targets, 1)[1]
        if found then
            return found
        end
    end
    return nil
end

return loads
