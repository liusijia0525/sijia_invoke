# For more information about using CMake with Android Studio, read the
# documentation: https://d.android.com/studio/projects/add-native-code.html

# Sets the minimum version of CMake required to build the native library.

cmake_minimum_required(VERSION 3.4.1)

# Declares and names the project.

project(sijia_invoke)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

set(CMAKE_VERBOSE_MAKEFILE ON)

if(DEFINED PACKAGE_FIND_FILE)
    include(${PACKAGE_FIND_FILE})
endif()

include_directories(${NATIVERENDER_ROOT_PATH}
                    ${NATIVERENDER_ROOT_PATH}/include)

# Creates and names a library, sets it as either STATIC
# or SHARED, and provides the relative paths to its source code.
# You can define multiple libraries, and CMake builds them for you.
# Gradle automatically packages shared libraries with your APK.

add_library(
        # Sets the name of the library.
        sijia_invoke

        # Sets the library as a shared library.
        SHARED

        # Provides a relative path to your source file(s).
        sijia_invoke.h
        sijia_invoke.cpp
        sijia_invoke_bridge.h
        sijia_invoke_bridge.cpp
        sijia_message_loop.h
        sijia_message_loop.cpp
        sijia_napi_util.h
        sijia_napi_util.cpp
        sijia_invoke_log.h
)

# Specifies libraries CMake should link to your target library. You
# can link multiple libraries, such as libraries you define in this
# build script, prebuilt third-party libraries, or system libraries.

target_link_libraries(
        # Sets the name of the library.
        sijia_invoke

        # Sets the library as a public library.
        PUBLIC

        # Links the target library to the library
        libace_ndk.z.so
        libace_napi.z.so
        libhilog_ndk.z.so
        libuv.so
)
