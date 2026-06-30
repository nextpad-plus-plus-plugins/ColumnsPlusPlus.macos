cmake_minimum_required(VERSION 3.20)
project(ColumnsPlusPlus VERSION 1.3.2 LANGUAGES CXX OBJCXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_OBJCXX_STANDARD 20)
set(CMAKE_CXX_VISIBILITY_PRESET hidden)
set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0")
set(CMAKE_OSX_ARCHITECTURES "arm64;x86_64")
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

# Host plugin interface + Scintilla (read-only; NO host changes)
set(NPP_MACOS_DIR      "${CMAKE_SOURCE_DIR}/../../notepad-plus-plus-macos")
set(NPP_PLUGIN_INCLUDE "${NPP_MACOS_DIR}/src")
set(SCINTILLA_INCLUDE  "${NPP_MACOS_DIR}/scintilla/include")

add_library(ColumnsPlusPlus SHARED
    src/ColumnsPlusPlus.mm
    src/CppData.mm
    src/ElasticTabstops.mm
    src/Rectangular.mm
    src/NumericFormat.mm
    src/Commands.mm
    src/Configuration.mm
    src/Dialogs.mm)

target_include_directories(ColumnsPlusPlus PRIVATE ${NPP_PLUGIN_INCLUDE} ${SCINTILLA_INCLUDE})
target_link_libraries(ColumnsPlusPlus PRIVATE "-framework Cocoa")
target_compile_options(ColumnsPlusPlus PRIVATE
    -Wall -Wno-unused-parameter -Wno-reorder-ctor -Wno-missing-braces -fvisibility=hidden
    $<$<COMPILE_LANGUAGE:OBJCXX>:-fobjc-arc>)

# Dylib MUST be named ColumnsPlusPlus.dylib (== the .macos folder base name), or
# the host silently skips the plugin. project() already matches; set OUTPUT_NAME
# explicitly to be safe.
set_target_properties(ColumnsPlusPlus PROPERTIES PREFIX "" SUFFIX ".dylib" OUTPUT_NAME "ColumnsPlusPlus")
target_link_options(ColumnsPlusPlus PRIVATE "-Wl,-current_version,${PROJECT_VERSION}")

# Install (real plugins dir). No toolbar icons (the Windows plugin ships none).
set(PLUGIN_INSTALL_DIR "$ENV{HOME}/Library/Application Support/Nextpad++/plugins/ColumnsPlusPlus")
install(TARGETS ColumnsPlusPlus DESTINATION "${PLUGIN_INSTALL_DIR}")
