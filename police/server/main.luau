-- Police: /radar and /fine for roles that may police.duty (`role allow <role> police.duty`).
local ot = require("./opentruck")

local MAX_FINE = ot.settings.max_fine
local fined_at: { [string]: number } = {} -- player key -> ot.now()

type Seen = { player: ot.Player, metres: number }

local function distance(a: ot.Player, b: ot.Player): number
    return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

local function on_duty(p: ot.Player): boolean
    if not p:can("police.duty") then
        p:send("That's for the police here.")
        return false
    elseif not p.hasPosition then
        p:send("No position from you yet.")
        return false
    end
    return true
end

ot.onCommand("radar", function(p)
    if not on_duty(p) then
        return
    end
    local near: { Seen } = {}
    for _, other in ot.players() do
        if other ~= p and other.hasPosition and distance(p, other) <= ot.settings.radar_range then
            table.insert(near, { player = other, metres = distance(p, other) })
        end
    end
    table.sort(near, function(a: Seen, b: Seen)
        return a.metres < b.metres
    end)
    if #near == 0 then
        p:send("Nobody near you.")
    end
    for i = 1, math.min(#near, 5) do
        local other = near[i].player
        p:send(`{other.name} ({other.id}): {math.floor(math.abs(other.speed) * 3.6 + 0.5)} km/h, {math.floor(near[i].metres)} m away`)
    end
end, "- how fast the trucks near you are (police)")

ot.onCommand("fine", function(p, args)
    if not on_duty(p) then
        return
    end
    local id, amount_text, reason = string.match(args, "^(%d+)%s+(%d+)%s+(.+)$")
    local amount = tonumber(amount_text)
    if not id or not amount or not reason then
        p:send("Usage: /fine <player id> <amount> <reason>. /radar shows the ids")
        return
    end
    local target = ot.player(tonumber(id) or 0)
    if not target or target == p then
        p:send(if target then "You can't fine yourself." else `There's no player {id}.`)
        return
    elseif amount < 1 or amount > MAX_FINE then
        p:send(`A fine is 1 to {MAX_FINE}.`)
        return
    elseif not target.hasPosition or distance(p, target) > ot.settings.fine_range then
        p:send(`{target.name} is too far away, you need to be within {ot.settings.fine_range} m.`)
        return
    end
    local last = fined_at[target.key]
    if last and ot.now() - last < ot.settings.wait then
        p:send(`{target.name} was fined a moment ago.`)
        return
    end
    local paid, why = target:fine(amount, `{reason} (by {p.name})`)
    if not paid then
        p:send(`No fine: {why}`)
        return
    end
    fined_at[target.key] = ot.now()
    p:send(if paid < amount then `{target.name} only had {paid} of {amount}.` else `{target.name} paid {paid}.`)
    if ot.settings.announce then
        ot.say(`{target.name} was fined {amount}: {reason}`)
    end
end, "<player id> <amount> <reason> - fine someone near you (police)")
