-- Проверяем последовательные волны реальной игры.
dofile("scripts/game.lua")
function key_down() return false end
local dt = 1 / 60
init()
assert(wave == 1 and score == 0 and #enemies == 14)
-- Уничтожаем 15 строев, размещая снаряды у целей через обычный update.
for round = 1, 15 do
    local old_score = score
    while #enemies > 0 do
        local target = enemies[#enemies]
        target.cooldown = 100
        player.shots = {{x = target.x, y = target.y + 16}}
        update(dt)
        assert(score >= old_score and wave == round)
    end
    -- Полная волна даёт 2250 очков.
    assert(score == old_score + 2250)
    -- Проверяем двухсекундный переход и сохранение прочности.
    player.hp = 80
    for _ = 1, 118 do update(dt) end
    assert(wave == round)
    update(dt)
    assert(wave == round + 1 and #enemies == 14 and player.hp == 80)
    assert(#enemy_shots == 0 and #player.shots == 0)
    assert(#combat_log <= 5 and combat_log[#combat_log].message == "WAVE " .. wave .. " INBOUND")
    -- Измеряем рост скорости снаряда и верхнюю границу сложности.
    enemies[1].cooldown = 0
    update(dt)
    assert(enemy_shots[1].speed == 200 * (1 + math.min(round, 10) * 0.1))
end
init()
assert(wave == 1 and score == 0 and player.hp == 100)
