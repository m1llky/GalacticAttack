cmake_minimum_required(VERSION 3.20)
project(GalacticAttack LANGUAGES C)

add_executable(GalacticAttack src/main.c)
set_target_properties(GalacticAttack PROPERTIES
    C_STANDARD 17
    C_STANDARD_REQUIRED ON
    C_EXTENSIONS OFF
)

if(CMAKE_C_COMPILER_ID MATCHES "GNU|Clang")
    target_compile_options(GalacticAttack PRIVATE -Wall -Wextra -Wpedantic)
endif()
