-- Проверяем конечный автомат игровых состояний и фронты нажатий.
dofile("scripts/game.lua")
local keys = {}
function key_down(key) return keys[key] == true end
local dt = 1 / 60
init()
keys = {Space=true}
update(dt)
-- Сохраняем координаты и таймеры перед паузой.
local x, y = player.x, player.shots[1].y
local enemy_x, cooldown = enemies[1].x, enemies[1].cooldown
keys = {Esc=true, D=true}
for _ = 1, 120 do update(dt) end
assert(state == "paused" and player.x == x and player.shots[1].y == y)
assert(enemies[1].x == enemy_x and enemies[1].cooldown == cooldown)
assert(score == 0 and wave == 1 and player.hp == 100)
keys = {}
update(dt)
keys = {Esc=true}
update(dt)
assert(state == "playing")
update(dt)
assert(player.shots[1].y < y)
-- Удерживаем Enter до поражения, проверяя отсутствие автоматического рестарта.
keys = {Enter=true}
player.hp = 10
enemy_shots = {{x=player.x, y=player.y, speed=240}}
update(dt)
assert(state == "game_over" and player.hp == 0)
-- После поражения счёт и состояние должны быть заморожены.
local final_score = score
for _ = 1, 120 do update(dt) end
assert(state == "game_over" and score == final_score)
keys = {}
update(dt)
keys = {Enter=true}
update(dt)
assert(state == "playing" and player.hp == 100 and score == 0 and wave == 1)
assert(#enemies == 14 and #enemy_shots == 0 and #player.shots == 0)
