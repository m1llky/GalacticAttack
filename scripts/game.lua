local keys = {"A", "D", "Left", "Right", "Space", "Esc"}
local active = {}

function init()
    print("Galactic Attack: " .. _VERSION .. " initialized")
end

function update(dt)
    for _, key in ipairs(keys) do
        active[key] = key_down(key)
    end
end

function draw()
    draw_text("GALACTIC ATTACK", 36, 24, 0x67E8F9)
    draw_text("ORBITAL DEFENSE", 540, 24, 0xD7F4FF)
    draw_text("SYSTEM ONLINE", 1071, 24, 0x45DFB0)

    -- Input diagnostics until gameplay controls are connected.
    for i, key in ipairs(keys) do
        local color = active[key] and 0x45DFB0 or 0x91B4C6
        draw_text("[ " .. key .. " ]", 36 + (i - 1) * 156, 660, color)
    end
end
