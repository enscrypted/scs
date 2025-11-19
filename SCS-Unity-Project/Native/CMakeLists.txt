cmake_minimum_required(VERSION 3.10)

project(whisper_native)

set(CMAKE_CXX_STANDARD 14)

# Android NDK setup
if(ANDROID)
    add_library(whisper SHARED whisper.cpp)
    
    # Link libraries
    find_library(log-lib log)
    target_link_libraries(whisper ${log-lib})
else()
    # Non-Android build (e.g. for local testing)
    add_library(whisper SHARED whisper.cpp)
endif()
