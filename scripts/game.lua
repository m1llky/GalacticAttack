local left, right = 36, 932
local wing, speed = 34, 420
local side_gap = 10
local min_x, max_x = left + wing + side_gap, right - wing - side_gap
local cyan, border = 0x67E8F9, 0x29434F
local top, nose = 90, 28
local shot_speed, shot_length, shot_limit = 720, 16, 6
local fire_steps = 10 -- Six shots per second at 60 simulation steps per second.
player = {y = 582}

function init()
    player.x = (left + right) / 2
    player.shots = {}
    player.cooldown = 0
    print("Galactic Attack: " .. _VERSION .. " initialized")
end

function update(dt)
    local west = key_down("A") or key_down("Left")
    local east = key_down("D") or key_down("Right")
    local direction = (east and 1 or 0) - (west and 1 or 0)
    player.x = math.max(min_x, math.min(max_x, player.x + direction * speed * dt))

    local shots = player.shots
    for i = #shots, 1, -1 do
        local shot = shots[i]
        shot.y = shot.y - shot_speed * dt
        if shot.y <= top then
            table.remove(shots, i)
        end
    end

    player.cooldown = math.max(0, player.cooldown - 1)
    if key_down("Space") and player.cooldown == 0 and #shots < shot_limit then
        -- The tail starts at the nose. Each shot keeps its original firing line.
        shots[#shots + 1] = {x = player.x, y = player.y - nose}
        player.cooldown = fire_steps
    end
end

local function draw_ship(x, y)
    -- Mirror the swept wings and twin engine nozzles around the cockpit.
    for side = -1, 1, 2 do
        local tip = x + side * (wing - 1)
        local root = x + side * 10
        local engine = x + side * 17
        draw_triangle(x, y - nose, root, y + 14, x, y + 7, border)
        draw_triangle(root, y - 4, tip, y + 16, root, y + 10, 0x0C151E)
        draw_line(x, y - nose, root, y - 4, cyan, 2)
        draw_line(root, y - 4, tip, y + 16, cyan, 2)
        draw_line(tip, y + 16, engine, y + 10, cyan, 2)
        draw_line(engine, y + 10, root, y + 14, cyan, 2)
        draw_line(root, y + 14, x, y + 7, cyan, 2)
        draw_line(root, y - 4, root, y + 14, cyan, 1.5)
        draw_line(root, y + 14, root, y + 21, cyan, 2)
        draw_line(root, y + 21, engine, y + 10, cyan, 2)
        draw_line(x, y - 15, x + side * 4, y + 2, 0xD7F4FF, 1.5)
    end
    draw_triangle(x, y - 15, x - 4, y + 2, x + 4, y + 2, 0xD7F4FF)
end

function draw()
    draw_text("GALACTIC ATTACK", 36, 24, 0x67E8F9)
    draw_text("ORBITAL DEFENSE", 540, 24, 0xD7F4FF)
    draw_text("SYSTEM ONLINE", 1071, 24, 0x45DFB0)

    draw_line(left, 74, 1244, 74, border)
    draw_line(left, 638, 1244, 638, border)
    draw_line(left, top, left, 622, border)
    draw_line(right, top, right, 622, border)
    for _, shot in ipairs(player.shots) do
        local head = math.max(top, shot.y - shot_length)
        draw_line(shot.x, shot.y, shot.x, head, cyan, 4)
        draw_line(shot.x, math.min(head + 6, shot.y), shot.x, head, 0xD7F4FF, 2)
    end
    draw_ship(player.x, player.y)
    draw_text("[ A / D ]   [ LEFT / RIGHT ]   MOVE", 36, 660, 0x91B4C6)
    draw_text("[ SPACE ]   FIRE", 620, 660, 0x91B4C6)
end
