# Measuring tool for Toffee's PC audio path (issue #129). Builds Toffee's own capture and
# ADPCM code from a Toffee checkout, with Toffee's MinGW and static Qt. See research/toffee-ton.md.
cmake_minimum_required(VERSION 3.22)
project(toffee_audio_probe LANGUAGES CXX)

if(NOT MINGW)
    message(FATAL_ERROR "Build with Toffee's MinGW and static Qt, see research/toffee-local-build.md.")
endif()

set(TOFFEE_SOURCE_DIR "" CACHE PATH "Toffee checkout whose audio path is measured")
if(NOT EXISTS "${TOFFEE_SOURCE_DIR}/src/audio/audio_capture.cpp")
    message(FATAL_ERROR "Set TOFFEE_SOURCE_DIR to a Toffee checkout.")
endif()
execute_process(COMMAND git -C "${TOFFEE_SOURCE_DIR}" rev-parse HEAD
                OUTPUT_VARIABLE TOFFEE_COMMIT OUTPUT_STRIP_TRAILING_WHITESPACE)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

add_executable(toffee_audio_probe
    main.cpp
    "${TOFFEE_SOURCE_DIR}/src/audio/audio_capture.cpp"
    "${TOFFEE_SOURCE_DIR}/src/audio/audio_capture.h"
    "${TOFFEE_SOURCE_DIR}/src/audio/wasapi_guids.cpp")
target_include_directories(toffee_audio_probe PRIVATE "${TOFFEE_SOURCE_DIR}/src")
target_compile_definitions(toffee_audio_probe PRIVATE TOFFEE_COMMIT="${TOFFEE_COMMIT}")
target_compile_options(toffee_audio_probe PRIVATE -Wall -Wextra)
target_link_options(toffee_audio_probe PRIVATE -static)
target_link_libraries(toffee_audio_probe PRIVATE Qt6::Core ole32 uuid winmm)
