-- Prop editor, client part: place mode. The server part (server/main.luau) starts it (/place <model>) and makes the props;
-- this side shows a preview that follows the mouse cursor, turns it with hotkeys and asks the server to place it.
--   Q / E, mouse wheel   turn by the step (Shift: 1 deg)   R                    step: 1, 5, 15, 45, 90 deg
--   PageUp / PageDown    raise / lower (Shift: fine)
--   arrows               hold it and nudge it              F                    hold it here / follow the cursor again
--   G                    rest it on the ground here        T                    tilt with the ground / stay upright
--   Enter, left click    place                             Backspace            undo the last one
--   right click, Delete  remove the editor prop under the cursor
--   C                    solid (trucks collide, default) / ghost
--   Esc                  leave place mode
local ot = require("@opentruck")

local TURN_STEPS = { 1, 5, 15, 45, 90 }
local TURN_FINE = 1
local LIFT, LIFT_FINE = 0.25, 0.05
local NUDGE, NUDGE_FINE = 0.5, 0.05

type State = {
    active: boolean,
    model: string,
    path: string,
    heading: number,
    lift: number,
    right: number,
    ahead: number,
    upright: boolean,
    held: boolean,
    step: number,  -- index into TURN_STEPS
    solid: boolean,
}
local state: State = {
    active = false, model = "", path = "", heading = 0, lift = 0, right = 0, ahead = 0, upright = false, held = false, step = 3, solid = true,
}

local function short(path: string): string
    return string.match(path, "([^/]+)%.pmd$") or path
end

local function show()
    if not state.active then
        ot.ui.banner("mode", nil)
        return
    end
    local where = if state.held then "held" else "follows the cursor"
    local ground = if state.upright then "upright" else "tilts"
    local solid = if state.solid then "solid" else "ghost"
    ot.ui.banner("mode", `Placing {short(state.path)}: {math.floor(state.heading % 360 + 0.5)} deg (step {TURN_STEPS[state.step]}), lift {string.format("%.2f", state.lift)} m, {ground}, {solid}, {where}`, "info")
end

local function apply()
    ot.world.previewSet({
        heading = state.heading,
        lift = state.lift,
        right = state.right,
        ahead = state.ahead,
        ground = if state.upright then "upright" else "tilt",
    })
    show()
end

-- Stop following the cursor: the preview stays where it is now and the offsets start from there.
local function hold()
    if state.held then
        return
    end
    local pose = ot.world.previewPose()
    if not pose then
        return
    end
    state.held = true
    state.right, state.ahead = 0, 0
    ot.world.previewSet({ anchor = "fixed", pose = { x = pose.x, y = pose.y - state.lift, z = pose.z, heading = state.heading }, right = 0, ahead = 0 })
end

local function follow()
    state.held = false
    state.right, state.ahead = 0, 0
    ot.world.previewSet({ anchor = "aim", right = 0, ahead = 0 })
end

local function stop()
    state.active = false
    ot.world.previewClear()
    show()
end

local function start(model: string)
    local camera = ot.world.camera()
    state.heading = if camera then math.floor(camera.heading / 15 + 0.5) * 15 else 0
    state.lift, state.right, state.ahead, state.held = 0, 0, 0, false
    local ok, result = ot.world.preview(model, { anchor = "aim", heading = state.heading, ground = if state.upright then "upright" else "tilt" })
    if not ok then
        ot.ui.toast(`Can't place '{model}': {result}`, { kind = "bad" })
        return
    end
    state.model, state.path = model, result or model
    local captured, why = ot.input.capture(true, `placing {short(state.path)}`)
    if not captured then
        ot.world.previewClear()
        ot.ui.toast(`Place mode: {why}`, { kind = "bad" })
        return
    end
    state.active = true
    show()
    ot.ui.toast("Q/E or wheel: turn  R: turn step  PgUp/PgDn: lift  arrows: nudge  G: ground  T: tilt  C: solid  Enter/click: place  right click: remove  Backspace: undo", { seconds = 8 })
end

local function commit()
    local pose = ot.world.previewPose()
    if not pose then
        ot.ui.toast("Point at the ground first", { kind = "warn" })
        return
    end
    local ok, why = ot.net.send({ op = "place", model = state.path, pose = pose, solid = state.solid })
    if not ok then
        ot.ui.toast(`Not sent: {why}`, { kind = "bad" })
    end
end

ot.onKey(function(key, down, mods)
    if not down or not state.active then
        return
    end
    local turn = if mods.shift then TURN_FINE else TURN_STEPS[state.step]
    local lift = if mods.shift then LIFT_FINE else LIFT
    local nudge = if mods.shift then NUDGE_FINE else NUDGE
    if key == "Q" or key == "WheelUp" then
        state.heading += turn
    elseif key == "E" or key == "WheelDown" then
        state.heading -= turn
    elseif key == "PageUp" then
        state.lift += lift
    elseif key == "PageDown" then
        state.lift -= lift
    elseif key == "Up" or key == "Down" or key == "Left" or key == "Right" then
        hold()
        if key == "Up" then
            state.ahead += nudge
        elseif key == "Down" then
            state.ahead -= nudge
        elseif key == "Right" then
            state.right += nudge
        else
            state.right -= nudge
        end
    elseif key == "F" then
        if state.held then follow() else hold() end
    elseif key == "G" then
        if ot.world.previewGround(state.upright) then
            state.held, state.lift, state.right, state.ahead = true, 0, 0, 0
            ot.ui.toast("On the ground here (F follows the cursor again)", { seconds = 3 })
        else
            ot.ui.toast("No ground under it", { kind = "warn" })
        end
    elseif key == "R" then
        state.step = state.step % #TURN_STEPS + 1
    elseif key == "T" then
        state.upright = not state.upright
    elseif key == "C" then
        state.solid = not state.solid
    elseif key == "Enter" or key == "MouseLeft" then
        commit()
        return
    elseif key == "Backspace" then
        ot.net.send({ op = "undo" })
        return
    elseif key == "MouseRight" or key == "Delete" then
        local hit = ot.world.aim()
        if hit then
            ot.net.send({ op = "remove", x = hit.x, y = hit.y, z = hit.z })
        else
            ot.ui.toast("Point at the ground under a prop", { kind = "warn" })
        end
        return
    else
        return
    end
    apply()
end)

ot.onCaptureEnd(function(_why)
    stop()
end)

ot.onMessage(function(msg)
    if type(msg) ~= "table" then
        return
    end
    if msg.op == "start" and type(msg.model) == "string" then
        start(msg.model)  -- already placing: the new model replaces the preview, the capture stays
    elseif msg.op == "placed" then
        ot.ui.toast(`Placed #{msg.id}`, { kind = "good", seconds = 2 })
    elseif msg.op == "removed" then
        ot.ui.toast(`Removed #{msg.id}`, { seconds = 2 })
    elseif msg.op == "error" then
        ot.ui.toast(`Not placed: {msg.why}`, { kind = "bad" })
    end
end)
