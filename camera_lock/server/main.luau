-- Camera lock, server part: /cam force <camera>|off, /cam allow <camera> ...|all. Each player sets only their own camera;
-- the client part (client/main.luau) applies it with ot.camera and toasts the result.
local ot = require("@opentruck")

local USAGE = "/cam force <camera>|off  |  /cam allow <camera> ...|all   (cameras: interior chase top roof leanout bumper wheel cinematic)"

ot.onCommand("cam", function(p, args)
    local verb, matched = string.match(args, "^%s*(%a+)%s*(.-)%s*$")
    local rest: string = matched or ""
    local msg: { [string]: any }? = nil
    if verb == "force" and rest ~= "" then
        msg = { op = "force", mode = if rest == "off" then nil else rest }
    elseif verb == "allow" and rest ~= "" then
        local modes = {}
        for mode in string.gmatch(rest, "%a+") do
            table.insert(modes, mode)
        end
        msg = { op = "allow", modes = if rest == "all" then nil else modes }
    end
    if not msg then
        p:send(USAGE)
        return
    end
    local ok, err = ot.net.send(p, msg)
    if not ok then
        p:send(`/cam: {err}`)
    end
end, "force or limit your camera (camera_lock plugin)")
