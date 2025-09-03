#调试构建
#开启 ASan（建议 Debug 构建便于排查）：
cmake -S . -B build-asan -DCMAKE_BUILD_TYPE=Debug -DENABLE_ASAN=ON
cmake --build build-asan -j
# 运行前可选：
# export ASAN_SYMBOLIZER_PATH=$(command -v llvm-symbolizer)
# export ASAN_OPTIONS=detect_leaks=1:halt_on_error=1:symbolize=1

#灰度构建
cmake -S . -B build-staging -DCMAKE_BUILD_TYPE=RelWithDebInfo -DENABLE_ASAN=ON
cmake --build build-staging -j

#发布构建（不启用 ASan）：
cmake -S . -B build -DCMAKE_BUILD_TYPE=RelWithDebInfo
cmake --build build -j