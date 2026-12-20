-- Генерация случайного ввода для полной игровой сессии.
dofile("scripts/game.lua")

local keys = {}
function key_down(key) return keys[key] == true end
local dt = 1 / 60
local names = {"A", "D", "Left", "Right", "Space", "Esc", "Enter"}
local reward = {heavy = 300, basic = 150, fast = 100}
-- Фиксированные seed или один seed из командной строки для воспроизведения ошибки.
local seeds = arg[1] and {assert(math.tointeger(tonumber(arg[1])), "integer seed required")}
    or {1, 42, 1729, 2026, 65537, 123456789}
local steps = 18000

-- Сериализуем наблюдаемое игровое состояние для проверки неизменности.
local function snapshot()
    local parts = {state, score, wave, player.x, player.y, player.hp, player.cooldown, player.flash}
    for _, list in ipairs({enemies, player.shots, enemy_shots, combat_log}) do
        parts[#parts + 1] = #list
        for _, item in ipairs(list) do
            for _, field in ipairs({"kind", "x", "y", "hp", "speed", "cooldown", "flash", "message", "color"}) do
                parts[#parts + 1] = tostring(item[field])
            end
        end
    end
    return table.concat(parts, "|")
end

-- Draw the actual game with a headless graphics API and validate its arguments.
-- Исключаем NaN и бесконечность из графических координат.
local function finite(n)
    return type(n) == "number" and n == n and math.abs(n) < math.huge
end
-- RGB должен быть целым числом в диапазоне 24 бит.
local function color_ok(rgb)
    return math.type(rgb) == "integer" and rgb >= 0 and rgb <= 0xFFFFFF
end
function draw_line(x, y, x2, y2, rgb, width, alpha)
    assert(finite(x) and finite(y) and finite(x2) and finite(y2) and color_ok(rgb))
    assert(not width or width >= 1)
    assert(not alpha or math.type(alpha) == "integer" and alpha >= 0 and alpha <= 255)
end
function draw_triangle(x, y, x2, y2, x3, y3, rgb)
    assert(finite(x) and finite(y) and finite(x2) and finite(y2))
    assert(finite(x3) and finite(y3) and color_ok(rgb))
end
function draw_text(text, x, y, rgb)
    assert(type(text) == "string" and finite(x) and finite(y) and color_ok(rgb))
end

local total_restarts, total_pauses, total_kills = 0, 0, 0
-- Для каждого seed запускаем независимую сессию из 18000 шагов.
for _, seed in ipairs(seeds) do
    math.randomseed(seed)
    init()
    keys = {}
    local previous_escape, previous_enter = false, false
    for step = 1, steps do
        -- Комбинации клавиш меняются каждые 0.2 секунды симуляции.
        if step % 12 == 1 then
            keys.A = math.random(3) == 1
            keys.D = math.random(3) == 1
            keys.Left = math.random(6) == 1
            keys.Right = math.random(6) == 1
            keys.Space = math.random(5) ~= 1
            keys.Esc = math.random(20) == 1
            keys.Enter = state == "game_over" and math.random(3) == 1
        end
        -- Сохраняем состояние перед вызовом настоящего update.
        local before_state, before_score, before_wave, before_hp = state, score, wave, player.hp
        local before = snapshot()
        local alive = {}
        for _, enemy in ipairs(enemies) do alive[enemy] = true end
        local escape_edge = keys.Esc and not previous_escape
        local enter_edge = keys.Enter and not previous_enter
        previous_escape, previous_enter = keys.Esc, keys.Enter
        local input = {}
        for _, name in ipairs(names) do
            if keys[name] then input[#input + 1] = name end
        end
        -- Диагностика содержит всё необходимое для повторения сценария.
        local function check(ok, message)
            assert(ok, ("seed=%d step=%d input=[%s] state=%s hp=%d score=%d wave=%d: %s")
                :format(seed, step, table.concat(input, ","), state, player.hp, score, wave, message))
        end
        -- Защищённый вызов позволяет добавить контекст к ошибке функции.
        local ok, err = pcall(update, dt)
        check(ok, tostring(err))
        check(finite(player.x) and player.x >= 80 and player.x <= 888 and player.y == 582, "player bounds")
        check(player.hp >= 0 and player.hp <= 100, "health bounds")
        check(#player.shots <= 6 and #enemy_shots <= 8 and #enemies <= 14, "object limits")
        check(#combat_log <= 5, "log limit")
        check((player.hp == 0) == (state == "game_over"), "death state")
        -- Отдельно проверяем сброс сессии и монотонность прогресса.
        if before_state == "game_over" and enter_edge then
            total_restarts = total_restarts + 1
            check(state == "playing" and score == 0 and wave == 1 and player.hp == 100
                and #enemies == 14 and #player.shots == 0 and #enemy_shots == 0, "restart")
        else
            check(score >= before_score and wave >= before_wave and wave <= before_wave + 1, "progress")
            check(player.hp <= before_hp, "unexpected healing")
            for _, enemy in ipairs(enemies) do alive[enemy] = nil end
            -- Независимо вычисляем награду по исчезнувшим уничтоженным врагам.
            local gained = 0
            for enemy in pairs(alive) do
                check(enemy.hp == 0, "removed living enemy")
                gained = gained + reward[enemy.kind]
                total_kills = total_kills + 1
            end
            check(score == before_score + gained, "score accounting")
            if (before_state == "paused" and not escape_edge)
                or before_state == "game_over" then
                check(snapshot() == before, "frozen state changed")
            end
            if before_state == "playing" and state == "paused" then total_pauses = total_pauses + 1 end
        end
        for _, e in ipairs(enemies) do
            check(e.hp > 0 and finite(e.x) and finite(e.y)
                and e.x >= 36 and e.x <= 932 and e.y >= 90 and e.y <= 622, "enemy bounds")
        end
        for _, list in ipairs({player.shots, enemy_shots}) do
            for _, shot in ipairs(list) do
                check(finite(shot.x) and finite(shot.y) and shot.x >= 36 and shot.x <= 932
                    and shot.y > 90 and shot.y < 622, "projectile bounds")
            end
        end
        -- Периодически вызываем draw с подменённым графическим API.
        if step % 60 == 0 then
            local saved = snapshot()
            local drawn, draw_error = pcall(draw)
            check(drawn, tostring(draw_error))
            check(snapshot() == saved, "drawing changed game state")
        end
    end
    print(("seed=%d: %d steps passed"):format(seed, steps))
end
print(("Total: %d steps, %d restarts, %d pauses, %d kills"):format(
    #seeds * steps, total_restarts, total_pauses, total_kills))
-- Проверяем, что общий набор действительно достиг пауз, поражений и уничтожений.
if not arg[1] then
    assert(total_restarts > 0 and total_pauses > 0 and total_kills > 0, "insufficient scenario coverage")
end
