cmake_minimum_required(VERSION 3.16)
project(oneCopy C CXX)

# 构建类型：默认采用 RelWithDebInfo（带 -g，便于符号化）
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE RelWithDebInfo CACHE STRING "" FORCE)
endif()

# ASAN -DENABLE_ASAN=ON
option(ENABLE_ASAN "Enable AddressSanitizer" OFF)

# 编译/链接选项：保留帧指针 + 生成 build-id
# 注：ASan 开启时会再追加相关选项（见下）
add_compile_options(-O2 -g -fno-omit-frame-pointer)
add_link_options(-Wl,--build-id)

# 按平台启用 ASan（与 split-debug 不冲突）
if(ENABLE_ASAN)
    message(STATUS "ASan ENABLED")
    if(MSVC)
        # MSVC/clang-cl：使用 /fsanitize=address
        add_compile_options(/fsanitize=address /Zi)
        add_link_options(/fsanitize=address)
        # 建议禁用增量链接，避免调试信息异常
        add_link_options(/INCREMENTAL:NO)
    else()
        # GCC/Clang（Linux/MinGW）：开启 ASan，保留帧指针与符号
        add_compile_options(-fsanitize=address -fno-omit-frame-pointer -g)
        add_link_options(-fsanitize=address)
        # 若目标运行环境缺少共享 libasan，可考虑静态链接：
        # add_link_options(-static-libasan)
    endif()
endif()

# 查找 objcopy/strip（优先 LLVM 版本，退回 GNU binutils）
find_program(CMAKE_OBJCOPY NAMES llvm-objcopy objcopy REQUIRED)
find_program(CMAKE_STRIP   NAMES llvm-strip   strip   REQUIRED)

# 函数：对目标做 split-debug（只编译一次，产出 .debug + strip 发布件）
function(add_split_debug TARGET_NAME)
    get_target_property(_type ${TARGET_NAME} TYPE)
    if(NOT _type)
        message(FATAL_ERROR "Target ${TARGET_NAME} not found. Call add_split_debug AFTER add_executable/add_library.")
    endif()
    if(NOT _type STREQUAL "EXECUTABLE" AND
            NOT _type STREQUAL "SHARED_LIBRARY" AND
            NOT _type STREQUAL "MODULE_LIBRARY")
        message(FATAL_ERROR "add_split_debug only supports executables/shared/module targets")
    endif()

    add_custom_command(TARGET ${TARGET_NAME} POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E echo "[split-debug] ${TARGET_NAME}"
            COMMAND ${CMAKE_OBJCOPY} --only-keep-debug
            $<TARGET_FILE:${TARGET_NAME}>
            $<TARGET_FILE:${TARGET_NAME}>.debug
            COMMAND ${CMAKE_STRIP} --strip-unneeded
            $<TARGET_FILE:${TARGET_NAME}>
            COMMAND ${CMAKE_OBJCOPY} --add-gnu-debuglink=$<TARGET_FILE:${TARGET_NAME}>.debug
            $<TARGET_FILE:${TARGET_NAME}>
            COMMENT "[split-debug] Splitting debug info for ${TARGET_NAME}"
            VERBATIM
    )
endfunction()

# 先定义可执行文件（注意顺序）
add_executable(app
        ${CMAKE_SOURCE_DIR}/main.cpp
)

# 再对目标做 split-debug
add_split_debug(app)

# 可选安装规则
include(GNUInstallDirs)
install(TARGETS app RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
