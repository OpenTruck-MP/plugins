-- Camera lock, client part: applies what the server part sends (ot.camera.force / allow) and reports camera switches.
local ot = require("@opentruck")

ot.onMessage(function(msg)
    if type(msg) ~= "table" then
        return
    end
    local ok, why
    if msg.op == "force" then
        ok, why = ot.camera.force(msg.mode)
        if ok then
            ot.ui.toast(if msg.mode then `Camera locked to {msg.mode}` else "Camera unlocked", { kind = "good" })
        end
    elseif msg.op == "allow" then
        ok, why = ot.camera.allow(msg.modes)
        if ok then
            ot.ui.toast(if msg.modes then `Cameras allowed: {table.concat(msg.modes, ", ")}` else "All cameras allowed", { kind = "good" })
        end
    else
        return
    end
    if not ok then
        ot.ui.toast(`Camera: {why}`, { kind = "warn" })
    end
end)

ot.onCameraSwitch(function(mode, previous, byPlugin)
    ot.log(`camera {previous} -> {mode}{if byPlugin then " (plugin)" else ""}`)
end)

ot.onLoad(function()
    ot.log(`camera now: {ot.camera.get() or "none"}`)
end)
