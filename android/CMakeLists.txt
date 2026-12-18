cmake_minimum_required(VERSION 3.4.1)

project("sijia_invoke")

# support 16 KB page sizes
# set(CMAKE_SHARED_LINKER_FLAGS "${CMAKE_SHARED_LINKER_FLAGS} -Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384")

add_library(
        sijia_invoke
        SHARED
        src/main/cpp/FFI/sijia_invoke.h
        src/main/cpp/FFI/sijia_invoke.cpp
        src/main/cpp/FFI/sijia_invoke_bridge.h
        src/main/cpp/FFI/sijia_invoke_bridge.cpp
        src/main/cpp/FFI/sijia_invoke_log.h
)

find_library(log-lib log)

target_link_libraries(sijia_invoke ${log-lib})