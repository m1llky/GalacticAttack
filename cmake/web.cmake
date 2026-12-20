# Проверяем разрядность целевой архитектуры.
if(NOT CMAKE_SIZEOF_VOID_P EQUAL 4)
    message(FATAL_ERROR "The web target requires WASM32")
endif()

# The SDK's contrib.lua port uses Lua 5.5. Keep the same 5.4 API as native builds.
include(FetchContent)
if(POLICY CMP0135)
    cmake_policy(SET CMP0135 NEW)
endif()
# Загружаем официальный архив Lua и проверяем SHA-256.
FetchContent_Declare(lua54
    URL https://www.lua.org/ftp/lua-5.4.8.tar.gz
    URL_HASH SHA256=4f18ddae154e793e46eeab727c59ef1c0c0c2b744e7b94219710d76f530629ae)
FetchContent_MakeAvailable(lua54)
# Компилируем библиотеку Lua, исключая самостоятельные программы lua и luac.
file(GLOB lua_sources "${lua54_SOURCE_DIR}/src/*.c")
list(REMOVE_ITEM lua_sources "${lua54_SOURCE_DIR}/src/lua.c" "${lua54_SOURCE_DIR}/src/luac.c")
add_library(lua54 STATIC ${lua_sources})
target_include_directories(lua54 PUBLIC "${lua54_SOURCE_DIR}/src")
target_link_libraries(GalacticAttack PRIVATE lua54)

# Порты Emscripten предоставляют SDL3 и SDL3_ttf для WASM.
set(ports --use-port=sdl3 --use-port=sdl3_ttf)
set(shell "${CMAKE_CURRENT_SOURCE_DIR}/web/index.html")
# Результат сборки — HTML, JavaScript, WASM и архив ресурсов.
set_target_properties(GalacticAttack PROPERTIES
    OUTPUT_NAME index SUFFIX ".html" RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/site")
target_compile_options(GalacticAttack PRIVATE ${ports})
# Упаковываем скрипты и шрифты в виртуальную файловую систему.
target_link_options(GalacticAttack PRIVATE ${ports} -sALLOW_MEMORY_GROWTH=1
    --shell-file "${shell}" "SHELL:--preload-file scripts" "SHELL:--preload-file assets")
# Изменения ресурсов должны приводить к повторной компоновке.
set_property(TARGET GalacticAttack APPEND PROPERTY LINK_DEPENDS
    "${shell}" "${CMAKE_BINARY_DIR}/scripts/game.lua"
    "${CMAKE_BINARY_DIR}/assets/fonts/JetBrainsMono-Regular.ttf"
    "${CMAKE_BINARY_DIR}/assets/fonts/OFL.txt")
# Локальный HTTP-сервер слушает только loopback.
add_custom_target(run
    COMMAND emrun --hostname 127.0.0.1 --port 8080 index.html
    WORKING_DIRECTORY "${CMAKE_BINARY_DIR}/site"
    DEPENDS GalacticAttack USES_TERMINAL VERBATIM)
