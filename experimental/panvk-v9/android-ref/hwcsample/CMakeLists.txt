# Build (LivingWall, NDK; HWCPIPE_DIR = libGPUCounters checkout, e.g. Vulkan-Samples'
# third_party/hwcpipe at e4cfb55):
#   cmake -S . -B build -G Ninja -DHWCPIPE_DIR=... \
#     -DCMAKE_TOOLCHAIN_FILE=$NDK/build/cmake/android.toolchain.cmake \
#     -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-30 -DCMAKE_BUILD_TYPE=Release
#   ninja -C build -j4
cmake_minimum_required(VERSION 3.16)
project(hwcsample CXX)
set(CMAKE_CXX_STANDARD 17)
add_subdirectory(${HWCPIPE_DIR} hwcpipe)
add_executable(hwcsample hwcsample.cpp)
target_link_libraries(hwcsample PRIVATE hwcpipe)
target_link_options(hwcsample PRIVATE -static-libstdc++)
