cmake_minimum_required(VERSION 3.20)

# Universal binary for macOS 11+, the same floor as Nextpad++ itself.
# Both must be set before project().
set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0" CACHE STRING "")
set(CMAKE_OSX_ARCHITECTURES "arm64;x86_64" CACHE STRING "")

project(JsonStringConverter VERSION 1.0.0 LANGUAGES CXX OBJCXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_OBJCXX_STANDARD 17)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

# The plugin. The host loads plugins/<Folder>/<Folder>.dylib, so the file
# must be named exactly JsonStringConverter.dylib.
add_library(JsonStringConverter SHARED
    src/Plugin.mm
    src/JsonCore.cpp
)
# vendor/ holds the host's plugin interface header, unmodified.
target_include_directories(JsonStringConverter PRIVATE vendor src)
target_compile_definitions(JsonStringConverter PRIVATE JSC_VERSION="${PROJECT_VERSION}")
target_compile_options(JsonStringConverter PRIVATE -Wall -Wextra -fvisibility=hidden -fobjc-arc)
target_link_libraries(JsonStringConverter PRIVATE "-framework Cocoa")
set_target_properties(JsonStringConverter PROPERTIES PREFIX "" SUFFIX ".dylib")
# Plugins Admin reads the installed version from the dylib's current_version.
target_link_options(JsonStringConverter PRIVATE "-Wl,-current_version,${PROJECT_VERSION}")

# cmake --install build: copies the plugin into Nextpad++. Quit the editor first.
install(TARGETS JsonStringConverter
        DESTINATION "$ENV{HOME}/Library/Application Support/Nextpad++/plugins/JsonStringConverter")

# Core tests (pure C++, no host needed): ctest --test-dir build
enable_testing()
add_executable(jsc-core-tests tests/test_core.cpp src/JsonCore.cpp)
target_include_directories(jsc-core-tests PRIVATE src)
target_compile_options(jsc-core-tests PRIVATE -Wall -Wextra)
add_test(NAME core COMMAND jsc-core-tests)
