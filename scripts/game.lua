function init()
    print("Galactic Attack: " .. _VERSION .. " initialized")
end

function update(dt)
end

function draw()
    draw_text("GALACTIC ATTACK", 36, 24, 0x67E8F9)
    draw_text("ORBITAL DEFENSE", 540, 24, 0xD7F4FF)
    draw_text("SYSTEM ONLINE", 1071, 24, 0x45DFB0)
end
