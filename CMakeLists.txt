cmake_minimum_required(VERSION 3.10)
project(SoftRenderer)

find_package(OpenCV REQUIRED)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_executable(SoftRenderer
    main.cpp
    rasterizer.cpp
    Triangle.cpp
)

target_link_libraries(SoftRenderer ${OpenCV_LIBS})