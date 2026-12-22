# Builds Toffee's own USB write queue into a simulation of the USB link.
# How to build and run it: research/toffee-ton.md. No Toffee code is copied into this repository.
cmake_minimum_required(VERSION 3.22)
project(toffee_queue_probe LANGUAGES CXX)

set(TOFFEE_SOURCE_DIR "" CACHE PATH "A Toffee checkout, on the commit to look at")
if(NOT EXISTS "${TOFFEE_SOURCE_DIR}/src/transport/serial_write_queue.cpp")
    message(FATAL_ERROR "Set TOFFEE_SOURCE_DIR to a Toffee checkout.")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_AUTOMOC ON)
find_package(Qt6 6.6 REQUIRED COMPONENTS Core SerialPort)

qt_add_executable(toffee_queue_probe main.cpp
    "${TOFFEE_SOURCE_DIR}/src/transport/serial_write_queue.cpp"
    "${TOFFEE_SOURCE_DIR}/src/transport/serial_write_queue.h")
target_include_directories(toffee_queue_probe PRIVATE
    "${TOFFEE_SOURCE_DIR}/src" "${TOFFEE_SOURCE_DIR}/src/transport")
target_link_options(toffee_queue_probe PRIVATE -static)
target_link_libraries(toffee_queue_probe PRIVATE Qt6::Core Qt6::SerialPort)
