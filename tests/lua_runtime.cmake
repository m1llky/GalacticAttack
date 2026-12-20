# Изолированная копия программы и ресурсов, чтобы не менять рабочую сборку.
set(dir "${CMAKE_CURRENT_BINARY_DIR}/lua-test")
file(MAKE_DIRECTORY "${dir}/scripts")
file(COPY "${PROGRAM}" DESTINATION "${dir}")
file(COPY "${CMAKE_CURRENT_BINARY_DIR}/assets/fonts" DESTINATION "${dir}/assets")
get_filename_component(name "${PROGRAM}" NAME)
# Виртуальный видеодрайвер и программный рендерер позволяют запускать тест без окна.
set(ENV{SDL_VIDEO_DRIVER} dummy)
set(ENV{SDL_RENDER_DRIVER} software)

# Run from outside the executable directory. Each case must fail predictably.
# Каждый сценарий должен завершиться кодом 1 с ожидаемой диагностикой.
function(check_failure script expected)
    file(WRITE "${dir}/scripts/game.lua" "${script}")
    execute_process(COMMAND "${dir}/${name}" TIMEOUT 5
        RESULT_VARIABLE code ERROR_VARIABLE log)
    if(NOT code STREQUAL "1" OR NOT log MATCHES "${expected}")
        message(FATAL_ERROR "Expected ${expected}, got exit ${code}: ${log}")
    endif()
endfunction()

# Ошибки синтаксиса, исполнения, отсутствующей функции и аргументов API.
check_failure("function init(" "scripts/game.lua:1:")
check_failure("error('load failed')" "scripts/game.lua:1: load failed")
check_failure("function init() error('init failed') end" "Lua init: .*init failed")
check_failure("function init() end function draw() end" "Lua update: .*nil")
check_failure("function init() key_down('bad') end" "Lua init: .*invalid option")
check_failure("function init() end
function update(dt) end
function draw() draw_line(0, 0, 1, 1, 0, -1) end" "Lua draw: .*invalid line width")
check_failure("function init() end
function update(dt) end
function draw() draw_text('bad', 0, 0, -1) end" "Lua draw: .*expected 0xRRGGBB")

# Exercise the deployed script before forcing a controlled exit after two frames.
# Проверяем реальный игровой скрипт и два шага симуляции перед контролируемой ошибкой.
file(READ "${CMAKE_CURRENT_BINARY_DIR}/scripts/game.lua" game)
check_failure("${game}
local start, step, render = init, update, draw
local frames
function init()
    start()
    frames = 0
end
function update(dt)
    assert(dt == 1/60)
    for _, key in ipairs({'A', 'D', 'Left', 'Right', 'Space', 'Esc', 'Enter'}) do
        assert(key_down(key) == false)
    end
    step(dt)
    frames = frames + 1
end
function draw()
    render()
    if frames >= 2 then error('two frames complete') end
end" "Lua draw: .*two frames complete")
