-- Проверяем настоящую обработку попаданий с управляемыми исходными данными.
dofile("scripts/game.lua")
function key_down() return false end
local dt = 1 / 60
init()
assert(player.hp == 100)
-- Изолируем тяжёлого противника и последовательно снимаем пять HP.
local target = enemies[1]
enemies = {target}
target.cooldown = 100
for hp = 4, 0, -1 do
    player.shots = {{x = target.x, y = target.y + 20}}
    update(dt)
    assert(target.hp == hp and #player.shots == 0)
end
assert(#enemies == 0)
assert(combat_log[#combat_log].message == "WAVE CLEARED")
-- Создаём вражеские снаряды у игрока и проверяем десять попаданий.
for hp = 90, 0, -10 do
    enemy_shots = {{x = player.x, y = player.y - 30, speed = 240}}
    update(dt)
    assert(player.hp == hp and #enemy_shots == 0 and player.flash > 0)
end
enemy_shots = {{x = player.x, y = player.y, speed = 240}}
update(dt)
assert(player.hp == 0)
assert(#combat_log == 5 and combat_log[5].message == "SIGNAL LOST")
init()
assert(player.hp == 100 and player.flash == 0)
assert(#combat_log == 2 and combat_log[1].message == "SYSTEM ONLINE")
enemy_shots = {{x = player.x + 100, y = player.y, speed = 240}}
update(dt)
assert(player.hp == 100 and #enemy_shots == 1)
-- Rendering must leave gameplay state intact, including after a hit.
-- Подменяем графическое API, считаем полупрозрачные линии.
local strokes = 0
function draw_line(_, _, _, _, _, _, alpha)
    if alpha then
        assert(alpha >= 0 and alpha <= 255)
        strokes = strokes + 1
    end
end
function draw_triangle() end
function draw_text() end
enemy_shots = {{x = player.x, y = player.y, speed = 240}}
update(dt)
local hp_before, score_before = player.hp, score
draw()
assert(strokes > 0 and player.hp == hp_before and score == score_before)
-- Генерируем координаты попаданий; прочность обязана оставаться в допустимом диапазоне.
math.randomseed(1729)
for step = 1, 5000 do
    enemy_shots = {{x = player.x + math.random(-60,60), y = player.y - 30, speed = 240}}
    update(dt)
    assert(player.hp >= 0 and player.hp <= 100, "seed=1729 step=" .. step)
end
