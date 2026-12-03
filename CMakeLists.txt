cmake_minimum_required(VERSION 3.24.0)
project(Flarial)

set(CMAKE_CXX_STANDARD 23)

set(CLIENT_VERSION "2.00") # Update this for every new release

set(CLIENT_BUILD_TYPE "Release")
if (CMAKE_BUILD_TYPE STREQUAL "Debug")
    set(CLIENT_BUILD_TYPE "Debug")
    add_compile_definitions(__DEBUG__)
elseif (CMAKE_BUILD_TYPE STREQUAL "Test")
    set(CLIENT_BUILD_TYPE "Test")
    add_compile_definitions(__TEST__)
else()
    set(CLIENT_BUILD_TYPE "Release")
    add_compile_definitions(__RELEASE__)
endif()

execute_process(
        COMMAND git rev-parse --short HEAD
        OUTPUT_VARIABLE COMMIT_HASH
        OUTPUT_STRIP_TRAILING_WHITESPACE
)

add_compile_definitions(COMMIT_HASH="${COMMIT_HASH}")

# Optimize for speed
add_compile_options($<$<CONFIG:Release>:/O2>)
add_compile_options($<$<CONFIG:Release>:/Ot>)
add_compile_options($<$<CONFIG:Release>:/Ox>)
add_compile_options($<$<CONFIG:Release>:/Oy>)

# Enable intrinsic functions
add_compile_options($<$<CONFIG:Release>:/Oi>)

# Separate functions for the linker to improve the optimization process
add_compile_options($<$<CONFIG:Release>:/Gy>)

# Optimize global data to reduce the binary size
add_compile_options($<$<CONFIG:Release>:/Gw>)

# Enable string pooling to reduce binary size by consolidating duplicate strings
add_compile_options($<$<CONFIG:Release>:/GF>)

# Optimize floating point operations for speed (may introduce minor precision differences)
# add_compile_options($<$<CONFIG:Release>:/fp:fast>)

# Inline any suitable function to improve performance by reducing function call overhead
add_compile_options($<$<CONFIG:Release>:/Ob2>)

add_compile_options(/bigobj)
add_compile_options(/utf-8)
if (CMAKE_BUILD_TYPE STREQUAL "Release" OR CMAKE_BUILD_TYPE STREQUAL "Test")
    # Optimize for performance with debug info for symbolication
    add_compile_options(/O2 /Oi /Gy /Gw /GF /fp:fast /Gd /MT /Ob2 /Zi)
    # Generate PDB with optimizations preserved
    add_link_options(/DEBUG /OPT:REF /OPT:ICF)
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded")
    # Ignore debug runtime library to avoid conflicts
    add_link_options(/NODEFAULTLIB:MSVCRTD)
elseif (CMAKE_BUILD_TYPE STREQUAL "Debug")
    # Optimize for build time
    add_compile_options(/Od /Zi /MT)
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded")
    # Ignore debug runtime library to avoid conflicts
    add_link_options(/NODEFAULTLIB:MSVCRTD)
endif()

# Generate version and build date
string(TIMESTAMP BUILD_DATE "%Y-%m-%d %H:%M:%S" UTC)
set(FLARIAL_BUILD_DATE "${BUILD_DATE}")

add_compile_definitions(
        FLARIAL_VERSION=\"${CLIENT_VERSION}\"
        FLARIAL_BUILD_TYPE=\"${CLIENT_BUILD_TYPE}\"
        FLARIAL_BUILD_DATE=\"${FLARIAL_BUILD_DATE}\"
)

file(GLOB_RECURSE SOURCE_FILES "src/*.cpp" "src/*.hpp")
file(GLOB_RECURSE LIB_FILES "lib/*.cpp" "lib/*.h")
add_library(Flarial SHARED main.cpp ${SOURCE_FILES} ${LIB_FILES} src/Assets/Assets.rc
        src/SDK/Client/Network/Packet/AnimatePacket.hpp
        src/Client/Module/Modules/Subtitles/Subtitles.cpp
        src/Client/Module/Modules/Subtitles/Subtitles.hpp
        src/Client/Events/Game/SoundEnginePlayEvent.hpp
        src/SDK/Client/Network/Packet/TakeItemActorPacket.hpp)

target_include_directories(Flarial PRIVATE
        "."
        "src"
        "src/Client"
        "src/Client/Module"
        "lib"
        "lib/lua/lua-5.4.7/include"
)

add_library(miniz STATIC lib/miniz/miniz.c)
target_include_directories(miniz PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/lib/miniz")

target_link_libraries(Flarial PRIVATE miniz)

set_target_properties(miniz PROPERTIES
        MSVC_RUNTIME_LIBRARY "MultiThreaded"
)

add_subdirectory(lib/lua)
add_subdirectory(lib/freetype)


add_library(MinHook SHARED IMPORTED GLOBAL)
set_target_properties(MinHook PROPERTIES IMPORTED_IMPLIB "${CMAKE_CURRENT_SOURCE_DIR}/lib/minhook/minhook.lib")

add_library(FreeType SHARED IMPORTED GLOBAL)
set_target_properties(FreeType PROPERTIES IMPORTED_IMPLIB "${CMAKE_CURRENT_SOURCE_DIR}/lib/freetype/libs/freetype.lib")

add_library(libcurl SHARED IMPORTED GLOBAL)
set_target_properties(libcurl PROPERTIES
        MSVC_RUNTIME_LIBRARY "MultiThreaded"
)
set_target_properties(libcurl PROPERTIES IMPORTED_IMPLIB "${CMAKE_CURRENT_SOURCE_DIR}/lib/curl/libcurl.lib")

add_library(zlib SHARED IMPORTED GLOBAL)
set_target_properties(zlib PROPERTIES
        MSVC_RUNTIME_LIBRARY "MultiThreaded"
)
set_target_properties(zlib PROPERTIES IMPORTED_IMPLIB "${CMAKE_CURRENT_SOURCE_DIR}/lib/curl/zlib.lib")

include(FetchContent)

FetchContent_Declare(
        entt
        GIT_REPOSITORY https://github.com/skypjack/entt.git
        GIT_TAG        303801c23bf116404fc687bdc103a3a696c17d97
)

FetchContent_Declare(
        nes
        GIT_REPOSITORY https://github.com/DisabledMallis/NuvolaEventSystem.git
        GIT_TAG        main
)

FetchContent_Declare(
        libhat
        GIT_REPOSITORY https://github.com/BasedInc/libhat.git
        GIT_TAG        d6297514b05fd238f5b46d003325f108c22741e3
)

FetchContent_Declare(
        fmt
        GIT_REPOSITORY https://github.com/fmtlib/fmt.git
        GIT_TAG        407c905e45ad75fc29bf0f9bb7c5c2fd3475976f # 12.1.0
)

FetchContent_Declare(
        magic_enum
        GIT_REPOSITORY https://github.com/Neargye/magic_enum.git
        GIT_TAG        master
)

FetchContent_Declare(
        LuaBridge
        GIT_REPOSITORY https://github.com/kunitoki/LuaBridge3.git
        GIT_TAG        master
)

FetchContent_Declare(
        safetyhook
        GIT_REPOSITORY https://github.com/cursey/safetyhook.git
        GIT_TAG main
)

FetchContent_Declare(
       jsoncpp
       GIT_REPOSITORY https://github.com/EquinoxHouse/jsoncpp.git
       GIT_TAG mcbe
)

FetchContent_Declare(
        discord-rpc
        GIT_REPOSITORY https://git.eclipse.menu/EclipseMenu/discord-presence.git
        GIT_TAG 3b50b0854ec24f9b2d4cc8e28f9145f276bb998e
)

FetchContent_Declare(
        rift
        GIT_REPOSITORY https://git.eclipse.menu/EclipseMenu/RIFT.git
        GIT_TAG e8d2bbafc2f4478dac35070bb19e4c8cb88bbc46 # v2.0.2
)

set(FMT_MODULE OFF CACHE BOOL "" FORCE)
FetchContent_MakeAvailable(libhat entt nes fmt magic_enum LuaBridge safetyhook jsoncpp discord-rpc rift)

target_link_libraries(Flarial PRIVATE jsoncpp safetyhook libcurl ws2_32.lib crypt32.lib normaliz.lib wldap32.lib LuaBridge lua_static libhat fmt::fmt EnTT::EnTT NES windowscodecs.lib urlmon.lib dwrite.lib d3d12.lib dxgi.lib d3d11.lib d2d1.lib wininet.lib setupapi.lib version FreeType magic_enum runtimeobject discord-rpc rift)

target_link_libraries(Flarial PUBLIC MinHook)

if (EXISTS "${CMAKE_SOURCE_DIR}/compiledoom.txt")
    message(WARNING "Compiling with Doom Module, Flarial may freeze or crash.")
    add_compile_definitions(COMPILE_DOOM)
    file(GLOB_RECURSE DOOM_SOURCES "src/Client/Module/Modules/Doom/doomgeneric/*.c" "src/Client/Module/Modules/Doom/doomgeneric/*.h")
    add_library(DoomModule ${DOOM_SOURCES}
            src/SDK/Client/Network/Packet/TakeItemActorPacket.hpp)
    target_link_libraries(Flarial PRIVATE DoomModule)
endif ()

target_precompile_headers(Flarial PRIVATE "src/PCH.hpp")

if (CMAKE_BUILD_TYPE STREQUAL "Release")
set_property(TARGET Flarial PROPERTY UNITY_BUILD ON)
set_property(TARGET Flarial PROPERTY UNITY_BUILD_BATCH_SIZE 16)
endif ()
