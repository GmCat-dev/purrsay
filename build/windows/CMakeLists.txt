# Builds Purrsay.exe, the small Windows launcher (no console window), with its icon.
cmake_minimum_required(VERSION 3.20)
project(purrsay_launcher C RC)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded")
add_executable(Purrsay WIN32 launcher.c launcher.rc)
target_compile_definitions(Purrsay PRIVATE UNICODE _UNICODE _CRT_SECURE_NO_WARNINGS _WINSOCK_DEPRECATED_NO_WARNINGS)
target_link_libraries(Purrsay ws2_32 shell32 user32)
