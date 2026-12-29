-- Ghost alert: a HUD banner while other players drive through us, and a toast when that starts or ends.
local ot = require("@opentruck")

local REASONS: { [string]: string } = {
    server = "the server made you a ghost",
    paused = "you are paused",
    clearing = "you still overlap another truck",
}

local function show(ghost: boolean, why: string?)
    if ghost then
        local reason = if why then REASONS[why] or why else "ghost"
        ot.ui.banner("ghost", `GHOST: other players drive through you ({reason})`, "warn")
    else
        ot.ui.banner("ghost", nil)
    end
end

ot.onGhostChange(function(ghost, why)
    show(ghost, why)
    ot.ui.toast(if ghost then "You are now a ghost" else "You are solid again", { kind = if ghost then "warn" else "good" })
end)

local me = ot.me()
show(me.ghost, me.ghostWhy)
