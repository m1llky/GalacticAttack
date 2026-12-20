-- Загружаем настоящее игровое поведение без SDL.
dofile("scripts/game.lua")

-- Изолируем движение и стрельбу игрока, отключив врагов в тесте.
local start = init
function init()
    start()
    for _, enemy in ipairs(enemies) do
        enemy.hp = 0
    end
end

-- Подменяем системный ввод управляемой таблицей.
local keys = {}
function key_down(key)
    return keys[key] == true
end

-- Выполняем заданное число шагов и сравниваем координаты.
local function check(input, steps, expected)
    keys = input
    for _ = 1, steps do
        update(1 / 60)
    end
    assert(player.x == expected and player.y == 582,
           ("expected (%d,582), got (%g,%g)"):format(expected, player.x, player.y))
end

init()
check({}, 1, 484)
check({A=true}, 1, 477)
check({Right=true}, 1, 484)
check({D=true, Right=true}, 1, 491)
check({Left=true, D=true}, 10, 491)
check({Left=true}, 120, 80)
check({D=true}, 1, 87)
check({D=true}, 180, 888)
check({A=true, Left=true}, 1, 881)
init()
check({}, 1, 484)

-- Проверяем границы на 5000 воспроизводимых случайных шагах.
local seed = 1729
math.randomseed(seed)
for i = 1, 5000 do
    keys = {A=math.random(2)==1, D=math.random(2)==1}
    update(1 / 60)
    assert(player.x - 34 >= 36 + 10 and player.x + 34 <= 932 - 10 and player.y == 582,
           ("seed=%d step=%d A=%s D=%s x=%g y=%g"):format(
               seed, i, tostring(keys.A), tostring(keys.D), player.x, player.y))
end
print("Player bounds: 5000 steps, seed=" .. seed)

init()
check({Space=true}, 1, 484)
-- Проверяем координаты выстрела, независимость X и задержку между выстрелами.
local shots = player.shots
assert(#shots == 1 and shots[1].x == 484 and shots[1].y == 554)
check({D=true}, 1, 491)
assert(shots[1].x == 484 and shots[1].y == 542)
check({Space=true}, 8, 491)
assert(#shots == 1, "Releasing Space must not reset cooldown")
check({Space=true}, 1, 491)
assert(#shots == 2 and shots[2].x == 491)
check({}, 29, 491)
assert(#shots == 1 and shots[1].x == 491)
check({}, 10, 491)
assert(#shots == 0)

init()
keys = {Space=true}
-- Измеряем скорострельность за десять секунд симуляции.
local fired = 0
for step = 1, 600 do
    update(1 / 60)
    local count = #player.shots
    assert(count <= 6, "Shot limit exceeded at step " .. step)
    if player.shots[count].y == 554 then
        fired = fired + 1
        assert(step == 1 + (fired - 1) * 10, "Unexpected shot at step " .. step)
    end
end
assert(fired == 60)
init()
assert(#player.shots == 0 and player.cooldown == 0)
