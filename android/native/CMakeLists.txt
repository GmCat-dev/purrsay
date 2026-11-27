# Purrsay for Android: whisper.cpp + the Java bridge as one small library (libpurrsay.so).
# Built twice for arm64: a version for every 64-bit phone, and a faster one for phones with half-precision and dot-product
# instructions (most phones from 2018 on), which the app picks at start.
cmake_minimum_required(VERSION 3.20)
project(purrsay_native C CXX)
set(WHISPER_DIR "" CACHE PATH "whisper.cpp source folder")
set(PURRSAY_LIB "purrsay" CACHE STRING "library name")
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(WHISPER_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(WHISPER_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(WHISPER_BUILD_SERVER OFF CACHE BOOL "" FORCE)
set(GGML_OPENMP OFF CACHE BOOL "" FORCE)
set(GGML_NATIVE OFF CACHE BOOL "" FORCE)
add_subdirectory(${WHISPER_DIR} whisper EXCLUDE_FROM_ALL)
add_library(${PURRSAY_LIB} SHARED whisper_jni.c)
target_link_libraries(${PURRSAY_LIB} PRIVATE whisper log)
target_link_options(${PURRSAY_LIB} PRIVATE -Wl,--gc-sections -Wl,-z,max-page-size=16384)
