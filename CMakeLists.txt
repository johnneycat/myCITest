cmake_minimum_required(VERSION 3.16)
project(oneCopy C CXX)

# ================= 基础设置 =================
# 默认构建类型（可被命令行覆盖）
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE RelWithDebInfo CACHE STRING "" FORCE)
endif()

# Debug 下若未显式设置，则默认开启 ASan
if(NOT DEFINED ENABLE_ASAN AND CMAKE_BUILD_TYPE STREQUAL "Debug")
    set(ENABLE_ASAN ON)
endif()
option(ENABLE_ASAN "Enable AddressSanitizer" ${ENABLE_ASAN})

# ================= split-debug 工具 =================
find_program(CMAKE_OBJCOPY NAMES llvm-objcopy objcopy REQUIRED)
find_program(CMAKE_STRIP   NAMES llvm-strip   strip   REQUIRED)

# 拆分符号：为目标生成 .debug，并对发布件 strip + 回挂 debuglink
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

# ================= 目标与编译选项 =================
add_executable(app ${CMAKE_SOURCE_DIR}/main.cpp)

# 统一：保留帧指针（所有配置）
target_compile_options(app PRIVATE -fno-omit-frame-pointer)

# 非 Windows：写入 build-id
if(NOT WIN32)
    target_link_options(app PRIVATE -Wl,--build-id=sha1)
endif()

# 分配置优化等级（逐项 genex，避免参数拼接错误）
# Debug: -O0 -g
target_compile_options(app PRIVATE
        $<$<CONFIG:Debug>:-O0>
        $<$<CONFIG:Debug>:-g>
)
# RelWithDebInfo: -O2 -g
target_compile_options(app PRIVATE
        $<$<CONFIG:RelWithDebInfo>:-O2>
        $<$<CONFIG:RelWithDebInfo>:-g>
)
# Release: -O3 -g -DNDEBUG  （保留 -g 便于线上符号化）
target_compile_options(app PRIVATE
        $<$<CONFIG:Release>:-O3>
        $<$<CONFIG:Release>:-g>
        $<$<CONFIG:Release>:-DNDEBUG>
)

# ASan（仅 Debug/RelWithDebInfo 注入）
if(ENABLE_ASAN)
    message(STATUS "ASan ENABLED")
    if(MSVC)
        target_compile_options(app PRIVATE
                $<$<CONFIG:Debug>:/fsanitize=address> $<$<CONFIG:Debug>:/Zi>
                $<$<CONFIG:RelWithDebInfo>:/fsanitize=address> $<$<CONFIG:RelWithDebInfo>:/Zi>
        )
        target_link_options(app PRIVATE
                $<$<CONFIG:Debug>:/fsanitize=address> $<$<CONFIG:Debug>:/INCREMENTAL:NO>
                $<$<CONFIG:RelWithDebInfo>:/fsanitize=address> $<$<CONFIG:RelWithDebInfo>:/INCREMENTAL:NO>
        )
    else()
        target_compile_options(app PRIVATE
                $<$<CONFIG:Debug>:-fsanitize=address>
                $<$<CONFIG:RelWithDebInfo>:-fsanitize=address>
        )
        target_link_options(app PRIVATE
                $<$<CONFIG:Debug>:-fsanitize=address>
                $<$<CONFIG:RelWithDebInfo>:-fsanitize=address>
        )
        # 若运行环境缺少共享 libasan，可按需启用静态链接（体积会变大）：
        # target_link_options(app PRIVATE $<$<OR:$<CONFIG:Debug>,$<CONFIG:RelWithDebInfo>>:-static-libasan>)
    endif()
endif()

# 生成发布件与符号件
add_split_debug(app)

# 安装（可选）
include(GNUInstallDirs)
install(TARGETS app RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
