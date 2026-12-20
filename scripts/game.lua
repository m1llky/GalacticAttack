-- Геометрия поля: логические координаты, начало слева сверху, Y направлена вниз.
local left, right = 36, 932
-- Полуширина корабля и скорость в логических единицах за секунду.
local wing, speed = 34, 420
local side_gap = 10
-- Ограничения центра игрока оставляют зазор между крылом и стенкой.
local min_x, max_x = left + wing + side_gap, right - wing - side_gap
-- Цвета задаются как целые числа 0xRRGGBB.
local cyan, border = 0x67E8F9, 0x29434F
local top, bottom, nose = 90, 622, 28
-- Параметры лазера: скорость, длина, предел числа объектов.
local shot_speed, shot_length, shot_limit = 720, 16, 6
local fire_steps = 10 -- Six shots per second at 60 simulation steps per second.
-- Глобальная таблица доступна тестам; init заполняет изменяемые поля.
player = {y = 582}

local danger = 0xFB7185
local enemy_shot_limit = 8
-- Half-contours run from the rear centre to the muzzle, mirrored when drawn.
-- Таблица характеристик трёх видов врагов. hull хранит половину контура.
local types = {
    heavy = {
        hp = 5, points = 300, travel = 42, interval = 3.8, shot_speed = 200,
        hull = {{0,-17},{17,-17},{22,-10},{31,-10},{33,6},{26,15},
                {19,15},{16,5},{10,5},{6,17},{0,20}},
    },
    basic = {
        hp = 2, points = 150, travel = 65, interval = 4.5, shot_speed = 240,
        hull = {{0,-12},{9,-8},{22,-14},{18,4},{11,10},{7,4},{0,15}},
    },
    fast = {
        hp = 1, points = 100, travel = 84, interval = 5.4, shot_speed = 300,
        hull = {{0,-5},{16,-14},{11,-1},{0,16}},
    },
}

-- Время движения строя и счётчик ожидания новой волны.
local formation_time
local wave_delay
-- Состояние клавиш предыдущего шага для определения фронта нажатия.
local escape_held, enter_held
local green, muted, white, panel = 0x45DFB0, 0x91B4C6, 0xD7F4FF, 0x0C151E
-- Локальные декоративные объекты, не участвующие в столкновениях.
local stars, particles
-- Создаём 64 звезды с детерминированными координатами; очищаем частицы.
local function init_effects()
    stars, particles = {}, {}
    for i = 1, 64 do
        stars[i] = {
            x = left + 6 + (i * 197 % 884),
            y = top + (i * 131 % (bottom - top)),
            speed = 9 + i % 3 * 8,
            color = i % 3 == 0 and 0x29434F or 0x182A36,
        }
    end
end

-- Выбрасываем частицы с разными направлениями, скоростью и временем жизни.
local function burst(x, y, color, count)
    for i = 1, count do
        if #particles >= 160 then break end
        local angle = i * 2.399963
        local speed = 45 + i % 5 * 24
        particles[#particles + 1] = {
            x = x, y = y, vx = math.cos(angle) * speed,
            vy = math.sin(angle) * speed, life = 0.35 + i % 4 * 0.07,
            color = color,
        }
    end
end

-- Перемещаем звёзды с зацикливанием и удаляем исчезнувшие частицы.
local function update_effects(dt)
    for _, star in ipairs(stars) do
        star.y = top + (star.y - top + star.speed * dt) % (bottom - top)
    end
    for i = #particles, 1, -1 do
        local p = particles[i]
        p.life = p.life - dt
        p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
        if p.life <= 0 or p.x < left + 3 or p.x > right - 3
            or p.y < top + 3 or p.y > bottom - 3 then
            table.remove(particles, i)
        end
    end
end
-- FIFO-журнал: сохраняем только пять последних сообщений.
local function log_event(message, color)
    if #combat_log == 5 then table.remove(combat_log, 1) end
    combat_log[#combat_log + 1] = {message = message, color = color}
end
-- Множитель сложности от 1 до 2, рост на 0.1 за волну.
local function difficulty()
    return 1 + math.min(wave - 1, 10) * 0.1
end
-- Симметрично размещаем ряд врагов; задаём начальную фазу и таймер огня.
local function spawn_row(kind, count, y, spacing, delay)
    for i = 1, count do
        local x = (left + right) / 2 + (i - (count + 1) / 2) * spacing
        enemies[#enemies + 1] = {
            kind = kind, hp = types[kind].hp, x = x, y = y,
            home_x = x, home_y = y, delay = delay + (i - 1) * 0.09,
            cooldown = 0.8 + ((#enemies * 5) % 14) * 0.28,
        }
    end
end

-- Новый строй, очищение снарядов и таймеров; счёт и HP сохраняются.
local function start_wave()
    player.shots = {}
    player.cooldown = 0
    enemies, enemy_shots = {}, {}
    formation_time = 0
    wave_delay = 0
    spawn_row("heavy", 3, 144, 180, 0.6)
    spawn_row("basic", 5, 226, 138, 0.3)
    spawn_row("fast", 6, 304, 126, 0)
    log_event("WAVE " .. wave .. " INBOUND", cyan)
end

-- Полный сброс игровой сессии, вызывается ядром и при перезапуске.
function init()
    state = "playing"
    escape_held, enter_held = false, false
    player.hp = 100
    player.flash = 0
    player.x = (left + right) / 2
    score, wave = 0, 1
    combat_log = {}
    init_effects()
    log_event("SYSTEM ONLINE", green)
    start_wave()
    print("Galactic Attack: " .. _VERSION .. " initialized")
end

-- Плавное движение вокруг исходной позиции с задержанными разворотами.
local function patrol(enemy, spec)
    -- Follow the same turn with a short delay, easing into motion at spawn.
    local t = formation_time
    -- Фаза синусоиды растёт быстрее с повышением сложности.
    local phase = (t - enemy.delay * (1 - math.exp(-t))) * 0.86 * difficulty()
    -- Амплитуда плавно увеличивается за первые 0.8 секунды.
    local ease = math.min(1, t / 0.8)
    local travel = spec.travel * ease * (2 - ease)
    enemy.x = enemy.home_x + travel * math.sin(phase)
    enemy.y = enemy.home_y + travel * 0.07 * (1 - math.cos(phase))
end

-- Обновляем вражеские снаряды, затем положение и таймеры живых врагов.
local function update_enemies(dt)
    formation_time = formation_time + dt
    -- Обратный обход позволяет безопасно удалять элементы из массива.
    for i = #enemy_shots, 1, -1 do
        local shot = enemy_shots[i]
        shot.y = shot.y + shot.speed * dt
        if shot.y >= bottom then
            table.remove(enemy_shots, i)
        end
    end
    for _, enemy in ipairs(enemies) do
        if enemy.hp > 0 then
            local spec = types[enemy.kind]
            patrol(enemy, spec)
            enemy.cooldown = enemy.cooldown - dt
            if enemy.cooldown <= 0 and #enemy_shots < enemy_shot_limit then
                enemy_shots[#enemy_shots + 1] = {
                    x = enemy.x, y = enemy.y + spec.hull[#spec.hull][2],
                    speed = spec.shot_speed * difficulty(),
                }
                enemy.cooldown = spec.interval / difficulty()
            end
        end
    end
end

-- Пересечение прямоугольника цели с отрезком снаряда по X и Y.
local function hit(shot, target, half_width, above, below, length, direction)
    return math.abs(shot.x - target.x) <= half_width + 2
        and math.min(shot.y, shot.y + direction * length) <= target.y + below
        and math.max(shot.y, shot.y + direction * length) >= target.y - above
end

-- Обрабатываем попадания обеих сторон, начисляем очки и удаляем объекты.
local function resolve_hits()
    for i = #player.shots, 1, -1 do
        local shot = player.shots[i]
        -- Choose the nearest target along the upward firing direction.
        local target
        for _, enemy in ipairs(enemies) do
            local hull = types[enemy.kind].hull
            -- Размеры области столкновения извлекаются из контура врага.
            local width, above = 0, 0
            for _, point in ipairs(hull) do
                width = math.max(width, point[1])
                above = math.max(above, -point[2])
            end
            if enemy.hp > 0 and hit(shot, enemy, width, above, hull[#hull][2], shot_length, -1)
                and (not target or enemy.y > target.y) then
                target = enemy
            end
        end
        if target then
            target.hp = target.hp - 1
            target.flash = 0.12
            burst(shot.x, target.y, danger, target.hp == 0 and 18 or 5)
            table.remove(player.shots, i)
            -- Награда выдаётся только в момент уничтожения, затем цель удаляется.
            if target.hp == 0 then
                score = score + types[target.kind].points
                log_event(target.kind:upper() .. " +" .. types[target.kind].points, green)
                for j, enemy in ipairs(enemies) do
                    if enemy == target then
                        table.remove(enemies, j)
                        break
                    end
                end
            end
        end
    end
    for i = #enemy_shots, 1, -1 do
        if hit(enemy_shots[i], player, wing, nose, 21, 12, 1) then
            -- Ограничиваем урон оставшейся прочностью, чтобы HP не стал отрицательным.
            local damage = math.min(player.hp, 10)
            player.hp = player.hp - damage
            if damage > 0 then log_event("HULL -" .. damage .. " HP", danger) end
            player.flash = 0.15
            burst(enemy_shots[i].x, player.y, danger, 10)
            table.remove(enemy_shots, i)
        end
    end
end

-- Один фиксированный шаг симуляции. Ввод управляет переходами состояний.
function update(dt)
    local escape, enter = key_down("Esc"), key_down("Enter")
    local pause_pressed = escape and not escape_held
    local restart_pressed = enter and not enter_held
    escape_held, enter_held = escape, enter

    -- После поражения реагируем лишь на новое нажатие Enter.
    if state == "game_over" then
        if restart_pressed then
            init()
            escape_held, enter_held = escape, enter
        end
        return
    end
    -- Esc переключает паузу один раз на нажатие.
    if pause_pressed then
        state = state == "paused" and "playing" or "paused"
        return
    end
    if state == "paused" then return end
    -- Все таймеры и эффекты заморожены во время паузы и после поражения.
    update_effects(dt)

    player.flash = math.max(0, player.flash - dt)
    for _, enemy in ipairs(enemies) do
        enemy.flash = math.max(0, (enemy.flash or 0) - dt)
    end
    update_enemies(dt)
    -- Противоположные направления компенсируются, дублирующие клавиши не ускоряют корабль.
    local west = key_down("A") or key_down("Left")
    local east = key_down("D") or key_down("Right")
    local direction = (east and 1 or 0) - (west and 1 or 0)
    player.x = math.max(min_x, math.min(max_x, player.x + direction * speed * dt))

    -- Лазеры сохраняют координату X выстрела и перемещаются вверх.
    local shots = player.shots
    for i = #shots, 1, -1 do
        local shot = shots[i]
        shot.y = shot.y - shot_speed * dt
        if shot.y <= top then
            table.remove(shots, i)
        end
    end

    -- Счётчик шагов ограничивает скорострельность шестью выстрелами в секунду.
    player.cooldown = math.max(0, player.cooldown - 1)
    if key_down("Space") and player.cooldown == 0 and #shots < shot_limit then
        -- The tail starts at the nose. Each shot keeps its original firing line.
        shots[#shots + 1] = {x = player.x, y = player.y - nose}
        player.cooldown = fire_steps
    end
    -- Сначала учитываем попадания, затем проверяем поражение и завершение волны.
    resolve_hits()
    if player.hp == 0 then
        state = "game_over"
        log_event("SIGNAL LOST", danger)
        return
    end
    -- 120 шагов ожидания соответствуют двум секундам.
    if #enemies == 0 and player.hp > 0 then
        if wave_delay == 0 then log_event("WAVE CLEARED", green) end
        wave_delay = wave_delay + 1
        if wave_delay >= 120 then
            wave = wave + 1
            start_wave()
        end
    end
end

-- Контур врага строится зеркально из таблицы hull; вспышка показывает попадание.
local function draw_enemy(enemy)
    local danger = (enemy.flash or 0) > 0 and 0xD7F4FF or danger
    local x, y = enemy.x, enemy.y
    local hull = types[enemy.kind].hull
    for side = -1, 1, 2 do
        for i = 2, #hull do
            local a, b = hull[i - 1], hull[i]
            draw_line(x + side * a[1], y + a[2], x + side * b[1], y + b[2], danger, 2)
        end
        if enemy.kind == "heavy" then
            draw_line(x + side * 8, y - 9, x + side * 17, y - 2, danger, 2)
            draw_line(x + side * 25, y - 4, x + side * 25, y + 9, danger, 4)
        elseif enemy.kind == "basic" then
            draw_line(x + side * 9, y - 8, x + side * 7, y + 4, danger, 2)
        end
    end
    draw_triangle(x - 5, y - 3, x + 5, y - 3, x, y + 6, danger)
end

-- Симметричный корабль игрока: корпус, крылья, кабина и двигатели.
local function draw_ship(x, y)
    local cyan = player.flash > 0 and danger or cyan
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

-- Прямоугольник составляем из двух треугольников через имеющийся API.
local function fill_rect(x, y, w, h, color)
    draw_triangle(x, y, x + w, y, x + w, y + h, color)
    draw_triangle(x, y, x + w, y + h, x, y + h, color)
end

-- Панель состояния отображает текущее здоровье, очки, волну, врагов и журнал.
local function draw_hud()
    fill_rect(952, 90, 292, 532, panel)
    local x = 970
    draw_text("HULL INTEGRITY", x, 106, muted)
    local health_color = player.hp <= 30 and danger or green
    draw_text(player.hp .. " / 100", x, 140, health_color)
    -- Десять сегментов по 10 HP, с поддержкой частичного заполнения.
    for i = 0, 9 do
        local fraction = math.max(0, math.min(1, (player.hp - i * 10) / 10))
        fill_rect(x + i * 26, 176, 21, 12, border)
        if fraction > 0 then
            fill_rect(x + i * 26, 176, 21 * fraction, 12, health_color)
        end
    end
    draw_line(x, 204, 1226, 204, border)
    draw_text("SCORE", x, 218, muted)
    draw_text(tostring(score), x, 250, white)
    draw_text("WAVE", x, 298, muted)
    draw_text(tostring(wave), x, 330, cyan)
    draw_text("HOSTILES", 1097, 298, muted)
    local alive = 0
    for _, enemy in ipairs(enemies) do
        if enemy.hp > 0 then alive = alive + 1 end
    end
    draw_text(tostring(alive), 1097, 330, alive > 0 and danger or green)
    draw_line(x, 373, 1226, 373, border)
    draw_text("COMBAT LOG", x, 390, muted)
    for i, entry in ipairs(combat_log) do
        draw_text(entry.message, x, 430 + (i - 1) * 34, entry.color)
    end
end

-- Тонкая сетка с шагом 64 и движущийся звёздный фон.
local function draw_space()
    for x = left + 64, right - 1, 64 do
        draw_line(x, top, x, bottom, 0x101D28)
    end
    for y = top + 64, bottom - 1, 64 do
        draw_line(left, y, right, y, 0x101D28)
    end
    for _, star in ipairs(stars) do
        draw_line(star.x, star.y, star.x, math.min(bottom, star.y + 2), star.color)
    end
end

-- Прозрачность уменьшается с оставшимся временем жизни частицы.
local function draw_particles()
    for _, p in ipairs(particles) do
        local alpha = math.floor(math.min(1, p.life / 0.45) * 255)
        draw_line(p.x, p.y, p.x - p.vx * 0.018, p.y - p.vy * 0.018, p.color, 2, alpha)
    end
end

-- Формируем кадр из примитивов. Отрисовка не обновляет игровое состояние.
function draw()
    draw_text("GALACTIC ATTACK", 36, 24, 0x67E8F9)
    draw_text("ORBITAL DEFENSE", 540, 24, 0xD7F4FF)
    local status = state == "game_over" and "SIGNAL LOST"
        or state == "paused" and "SYSTEM PAUSED" or "SYSTEM ONLINE"
    draw_text(status, 1071, 24, state == "game_over" and danger or 0x45DFB0)

    draw_line(left, 74, 1244, 74, border)
    draw_line(left, 638, 1244, 638, border)
    draw_line(left, top, left, bottom, border)
    draw_line(right, top, right, bottom, border)
    -- В активной игре рисуем поле; в остальных состояниях выводим центральное сообщение.
    if state == "playing" then
        draw_space()
        for _, enemy in ipairs(enemies) do
            if enemy.hp > 0 then
                draw_enemy(enemy)
            end
        end
        for _, shot in ipairs(enemy_shots) do
            draw_line(shot.x, shot.y, shot.x, math.min(bottom, shot.y + 12), danger, 9, 40)
            draw_line(shot.x, shot.y, shot.x, math.min(bottom, shot.y + 12), danger, 4)
        end
        -- Широкая прозрачная линия создаёт ореол, узкая светлая — сердцевину лазера.
        for _, shot in ipairs(player.shots) do
            local head = math.max(top, shot.y - shot_length)
            draw_line(shot.x, shot.y, shot.x, head, cyan, 10, 40)
            draw_line(shot.x, shot.y, shot.x, head, cyan, 4)
            draw_line(shot.x, math.min(head + 6, shot.y), shot.x, head, 0xD7F4FF, 2)
        end
        draw_ship(player.x, player.y)
        draw_particles()
    elseif state == "paused" then
        draw_text("GAME PAUSED", (left + right) / 2, 320, 0x67E8F9, true)
        draw_text("PRESS ESC TO RESUME", (left + right) / 2, 368, 0x91B4C6, true)
    else
        local center = (left + right) / 2
        draw_text("GAME OVER", center, 266, danger, true)
        draw_text("FINAL SCORE  " .. score, center, 310, 0xD7F4FF, true)
        draw_text("WAVE  " .. wave, center, 344, 0xD7F4FF, true)
        draw_text("PRESS ENTER TO RESTART", center, 400, 0x67E8F9, true)
    end
    draw_hud()
    if #enemies == 0 and state == "playing" then
        draw_text("WAVE CLEARED", (left + right) / 2, 345, 0x45DFB0, true)
    end
    draw_text("[ A / D ]   [ LEFT / RIGHT ]   MOVE", 36, 660, 0x91B4C6)
    draw_text("[ SPACE ]   FIRE", 620, 660, 0x91B4C6)
    draw_text("[ ESC ] PAUSE", 1000, 660, 0x91B4C6)
end
