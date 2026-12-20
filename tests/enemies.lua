-- Проверка создания, движения и огня всех типов противников.
dofile("scripts/game.lua")

function key_down() return false end
local dt = 1 / 60
-- Независимые ожидаемые параметры для сравнения с реальной логикой.
local expected = {
    heavy = {count = 3, hp = 5, width = 33, muzzle = 20, speed = 200},
    basic = {count = 5, hp = 2, width = 22, muzzle = 15, speed = 240},
    fast = {count = 6, hp = 1, width = 16, muzzle = 16, speed = 300},
}

init()
-- Проверяем начальный состав и запрет стрельбы при нулевом HP.
local counts = {}
player.y = 900 -- Isolate enemy behavior from player collisions.
for _, e in ipairs(enemies) do
    counts[e.kind] = (counts[e.kind] or 0) + 1
    assert(e.hp == expected[e.kind].hp)
    e.hp, e.cooldown = 0, 0
end
update(dt)
assert(#enemy_shots == 0, "Destroyed enemies fired")

-- По одному активируем врагов каждого типа и проверяем траектории снарядов.
for kind, spec in pairs(expected) do
    assert(counts[kind] == spec.count, kind)
    local shooter
    for _, e in ipairs(enemies) do
        if e.kind == kind then shooter = e; break end
    end
    shooter.hp = spec.hp
    update(dt)
    assert(#enemy_shots == 1, kind)
    local shot = enemy_shots[1]
    assert(shot.x == shooter.x and shot.y == shooter.y + spec.muzzle)
    local x, y = shot.x, shot.y
    update(dt)
    assert(#enemy_shots == 1 and shot.x == x and shot.y == y + spec.speed * dt)
    assert(shooter.x ~= x)
    shooter.hp = 0
    for _ = 1, 180 do update(dt) end
    assert(#enemy_shots == 0, "Projectile not removed")
end

init()
for _, e in ipairs(enemies) do e.cooldown = 0 end
update(dt)
assert(#enemy_shots == 8)
init()
assert(#enemy_shots == 0)
-- Check several complete turns without disabling any ships.
-- Проверяем несколько циклов разворота без пересечения кораблей.
local staggered = false
for step = 1, 1200 do
    local before = {}
    for i, e in ipairs(enemies) do before[i] = e.x end
    update(dt)
    for i, e in ipairs(enemies) do
        local dx = e.x - before[i]
        assert(math.abs(dx) <= 1.5, "Movement jump at step " .. step)
        local prev = enemies[i - 1]
        if prev and prev.kind == e.kind then
            assert(e.x - prev.x > 2 * expected[e.kind].width, "Overlapping ships")
            if dx * (prev.x - before[i - 1]) < 0 then staggered = true end
        end
    end
end
assert(staggered, "All ships reversed direction at once")
init()
-- Случайно меняем живых противников и проверяем ограничения поля и объектов.
local seed = 1729
math.randomseed(seed)
for step = 1, 5000 do
    local index = math.random(#enemies)
    enemies[index].hp = math.random(0, 1)
    update(dt)
    local context = ("seed=%d step=%d index=%d"):format(seed, step, index)
    assert(#enemy_shots <= 8, context)
    for _, e in ipairs(enemies) do
        local w = expected[e.kind].width
        assert(e.x - w >= 36 and e.x + w <= 932 and e.y >= 120 and e.y <= 316, context)
    end
    for _, shot in ipairs(enemy_shots) do
        assert(shot.x >= 36 and shot.x <= 932 and shot.y < 622, context)
    end
end
print("Enemy bounds and fire: 5000 steps, seed=" .. seed)
