# Минимальная версия CMake и язык проекта.
cmake_minimum_required(VERSION 3.20)
project(GalacticAttack LANGUAGES C)

# Основная цель: исполняемый файл из C-ядра.
add_executable(GalacticAttack src/main.c)
# Раздельный выбор зависимостей для Web и нативных систем.
if(EMSCRIPTEN)
    include(cmake/web.cmake)
else()
    find_package(SDL3 3.2 CONFIG REQUIRED)
    find_package(SDL3_ttf 3.2 CONFIG REQUIRED)
    find_package(Lua 5.4 EXACT REQUIRED)
    target_include_directories(GalacticAttack PRIVATE ${LUA_INCLUDE_DIR})
    target_link_libraries(GalacticAttack PRIVATE SDL3::SDL3 SDL3_ttf::SDL3_ttf ${LUA_LIBRARIES})
endif()

# Цель run собирает приложение и запускает его в терминале.
if(NOT CMAKE_CROSSCOMPILING AND NOT EMSCRIPTEN)
    add_custom_target(run COMMAND GalacticAttack DEPENDS GalacticAttack
        USES_TERMINAL VERBATIM)
endif()

# Ресурсы копируются в каталог сборки при конфигурации и изменении исходника.
configure_file(scripts/game.lua scripts/game.lua COPYONLY)
foreach(file JetBrainsMono-Regular.ttf OFL.txt)
    configure_file(assets/fonts/${file} assets/fonts/${file} COPYONLY)
endforeach()

# CTest регистрирует нативные тесты; Lua проверяется без окна.
include(CTest)
if(BUILD_TESTING AND NOT EMSCRIPTEN)
    find_program(LUA54_EXECUTABLE NAMES lua5.4 lua54 REQUIRED)
    add_test(NAME player COMMAND "${LUA54_EXECUTABLE}" tests/player.lua)
    add_test(NAME enemies COMMAND "${LUA54_EXECUTABLE}" tests/enemies.lua)
    add_test(NAME combat COMMAND "${LUA54_EXECUTABLE}" tests/combat.lua)
    add_test(NAME waves COMMAND "${LUA54_EXECUTABLE}" tests/waves.lua)
    add_test(NAME states COMMAND "${LUA54_EXECUTABLE}" tests/states.lua)
    add_test(NAME properties COMMAND "${LUA54_EXECUTABLE}" tests/properties.lua)
    set_tests_properties(player enemies combat waves states properties PROPERTIES WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}")
    # Отдельная C-программа проверяет расчёт времени.
    add_executable(test_timestep tests/timestep.c)
    target_include_directories(test_timestep PRIVATE src)
    set_target_properties(test_timestep PROPERTIES C_STANDARD 17 C_STANDARD_REQUIRED ON C_EXTENSIONS OFF)
    add_test(NAME timestep COMMAND test_timestep)
    # Интеграционный тест запускает реальное ядро с тестовыми скриптами.
    add_test(NAME lua_runtime COMMAND ${CMAKE_COMMAND}
        "-DPROGRAM=$<TARGET_FILE:GalacticAttack>"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/tests/lua_runtime.cmake")
endif()
# Требуем стандарт C17 без расширений компилятора.
set_target_properties(GalacticAttack PROPERTIES
    C_STANDARD 17
    C_STANDARD_REQUIRED ON
    C_EXTENSIONS OFF
)

# Включаем дополнительные предупреждения GCC и Clang.
if(CMAKE_C_COMPILER_ID MATCHES "GNU|Clang")
    target_compile_options(GalacticAttack PRIVATE -Wall -Wextra -Wpedantic)
endif()
