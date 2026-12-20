cmake_minimum_required(VERSION 3.20)
project(GalacticAttack LANGUAGES C)

find_package(SDL3 3.2 CONFIG REQUIRED)

add_executable(GalacticAttack src/main.c)
target_link_libraries(GalacticAttack PRIVATE SDL3::SDL3)
set_target_properties(GalacticAttack PROPERTIES
    C_STANDARD 17
    C_STANDARD_REQUIRED ON
    C_EXTENSIONS OFF
)

if(CMAKE_C_COMPILER_ID MATCHES "GNU|Clang")
    target_compile_options(GalacticAttack PRIVATE -Wall -Wextra -Wpedantic)
endif()
