-- Map dots by role: every player with a server role (roles.txt) shows on the world map and minimap in their role's colour;
-- plain members keep the default blue. Staff (anyone with a role) can hide their own dot with /maphide.
-- Roles arrive a second or so after joining (key proof) and can change later, so the colours are refreshed every few seconds;
-- the server only tells the clients when something actually changed.
local ot = require("./opentruck")

local hidden: { [string]: boolean } = {} -- key (or name) -> hidden by /maphide, kept across rejoins until the plugin reloads

local function who(p: ot.Player): string
    return if p.key ~= "" then p.key else p.name
end

local function update(p: ot.Player)
    p:setMapColor(if p.role ~= "" then p.roleColor else nil)
    p:setMapHidden(hidden[who(p)] == true)
end

local function update_all()
    for _, p in ot.players() do
        update(p)
    end
end

update_all()
ot.every(5, update_all)
ot.onPlayerJoin(function(p)
    update(p)
    ot.after(2, function() -- after the key proof: role known
        if p.online then
            update(p)
        end
    end)
end)

ot.onCommand("maphide", function(p, args)
    if p.role == "" then
        p:send("/maphide is for staff only")
        return
    end
    local key = who(p)
    if args == "on" then
        hidden[key] = true
    elseif args == "off" then
        hidden[key] = nil
    else
        hidden[key] = if hidden[key] then nil else true
    end
    update(p)
    p:send(if hidden[key] then "You are hidden on other players' maps" else "You are shown on other players' maps")
end, "[on|off]: hide your dot on other players' maps (staff)")
