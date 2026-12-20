dofile("scripts/game.lua")
function key_down() return false end
local dt = 1 / 60
init()
assert(player.hp == 100)
local target = enemies[1]
enemies = {target}
target.cooldown = 100
for hp = 4, 0, -1 do
    player.shots = {{x = target.x, y = target.y + 20}}
    update(dt)
    assert(target.hp == hp and #player.shots == 0)
end
assert(#enemies == 0)
for hp = 90, 0, -10 do
    enemy_shots = {{x = player.x, y = player.y - 30, speed = 240}}
    update(dt)
    assert(player.hp == hp and #enemy_shots == 0 and player.flash > 0)
end
enemy_shots = {{x = player.x, y = player.y, speed = 240}}
update(dt)
assert(player.hp == 0)
init()
assert(player.hp == 100 and player.flash == 0)
enemy_shots = {{x = player.x + 100, y = player.y, speed = 240}}
update(dt)
assert(player.hp == 100 and #enemy_shots == 1)
math.randomseed(1729)
for step = 1, 5000 do
    enemy_shots = {{x = player.x + math.random(-60,60), y = player.y - 30, speed = 240}}
    update(dt)
    assert(player.hp >= 0 and player.hp <= 100, "seed=1729 step=" .. step)
end
