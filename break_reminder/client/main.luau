-- Break reminder, client part: banners from ot.fatigue.get(), toasts from onFatigueChange, and /rest (from the server part)
-- with ot.fatigue.reset().
local ot = require("@opentruck")

local function hours(minutes: number): string
    local m = math.abs(minutes)
    return string.format("%d:%02d", m // 60, m % 60)
end

local function update()
    local f = ot.fatigue.get()
    if not f then
        ot.ui.banner("sleep", nil)
        ot.ui.banner("break", nil)
        return
    end
    if f.sleep == "tired" then
        ot.ui.banner("sleep", `TIRED: awake {hours(f.awake)} h, find a place to sleep`, "bad")
    elseif f.sleep == "tiredSoon" then
        ot.ui.banner("sleep", `Getting tired: awake {hours(f.awake)} of {hours(f.limit)} h`, "warn")
    else
        ot.ui.banner("sleep", nil)
    end
    if f.brk == "overdue" then
        ot.ui.banner("break", `Mandatory break overdue by {hours(f.breakLeft)} h`, "bad")
    elseif f.brk == "soon" then
        ot.ui.banner("break", `Mandatory break in {hours(f.breakLeft)} h`, "warn")
    else
        ot.ui.banner("break", nil)
    end
end

local MESSAGES: { [string]: { text: string, kind: ot.Kind } } = {
    rested = { text = "Rested", kind = "good" },
    tiredSoon = { text = "You are getting tired", kind = "warn" },
    tired = { text = "You are tired: sleep soon", kind = "bad" },
    ok = { text = "Break taken", kind = "good" },
    soon = { text = "Mandatory break due soon", kind = "warn" },
    overdue = { text = "Mandatory break overdue", kind = "bad" },
}

ot.onFatigueChange(function(f, changed)
    local level = if changed == "sleep" then f.sleep else f.brk
    local msg = MESSAGES[level]
    if msg then
        ot.ui.toast(msg.text, { kind = msg.kind })
    end
    update()
end)

ot.onMessage(function(msg)
    if type(msg) == "table" and msg.op == "rest" then
        if ot.fatigue.reset() then
            ot.ui.toast("Rested and break taken", { kind = "good" })
        else
            ot.ui.toast("/rest: no profile loaded", { kind = "warn" })
        end
    end
end)

ot.every(10, update)  -- the hours shown move once a game minute
ot.onLoad(function()
    local f = ot.fatigue.get()
    if f then
        ot.log(`awake {f.awake}/{f.limit} ({f.sleep}), break left {f.breakLeft} ({f.brk})`)
    end
    update()
end)
