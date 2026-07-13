cmake_minimum_required(VERSION 3.24)

project(SevenZipExtraCodecs LANGUAGES C CXX)

if(NOT WIN32)
  message(FATAL_ERROR "The external 7-Zip codec DLL targets are Windows-only.")
endif()
if(NOT MSVC)
  message(FATAL_ERROR "This project currently supports the MSVC toolchain only.")
endif()

set(SEVENZIP_SOURCE_DIR "" CACHE PATH "Root of the official ip7z/7zip source tree")
set(ZSTD_SOURCE_DIR "" CACHE PATH "Root of the facebook/zstd source tree")
set(FL2_SOURCE_DIR "" CACHE PATH "Root of the conor42/fast-lzma2 source tree")

if(NOT SEVENZIP_SOURCE_DIR)
  message(FATAL_ERROR "Set -DSEVENZIP_SOURCE_DIR=C:/path/to/7zip")
endif()
if(NOT ZSTD_SOURCE_DIR)
  message(FATAL_ERROR "Set -DZSTD_SOURCE_DIR=C:/path/to/zstd")
endif()
if(NOT FL2_SOURCE_DIR)
  message(FATAL_ERROR "Set -DFL2_SOURCE_DIR=C:/path/to/fast-lzma2")
endif()

set(SEVENZIP_CPP "${SEVENZIP_SOURCE_DIR}/CPP")
foreach(required_file
    "${SEVENZIP_CPP}/7zip/Compress/CodecExports.cpp"
    "${SEVENZIP_CPP}/7zip/Compress/DllExportsCompress.cpp"
    "${SEVENZIP_CPP}/7zip/Common/RegisterCodec.h"
    "${ZSTD_SOURCE_DIR}/build/cmake/CMakeLists.txt"
    "${FL2_SOURCE_DIR}/fast-lzma2.h")
  if(NOT EXISTS "${required_file}")
    message(FATAL_ERROR "Missing source file: ${required_file}")
  endif()
endforeach()

# The DLLs link the dynamic CRT; every static dependency must match.
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreadedDLL")

# --- zstd static library (upstream CMake build) ------------------------------
set(ZSTD_BUILD_PROGRAMS OFF CACHE BOOL "" FORCE)
set(ZSTD_BUILD_SHARED OFF CACHE BOOL "" FORCE)
set(ZSTD_BUILD_STATIC ON CACHE BOOL "" FORCE)
set(ZSTD_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(ZSTD_LEGACY_SUPPORT OFF CACHE BOOL "" FORCE)
set(ZSTD_MULTITHREAD_SUPPORT ON CACHE BOOL "" FORCE)
add_subdirectory("${ZSTD_SOURCE_DIR}/build/cmake" zstd-build EXCLUDE_FROM_ALL)

# --- fast-lzma2 static library ------------------------------------------------
add_library(fast_lzma2 STATIC
  "${FL2_SOURCE_DIR}/dict_buffer.c"
  "${FL2_SOURCE_DIR}/fl2_common.c"
  "${FL2_SOURCE_DIR}/fl2_compress.c"
  "${FL2_SOURCE_DIR}/fl2_decompress.c"
  "${FL2_SOURCE_DIR}/fl2_pool.c"
  "${FL2_SOURCE_DIR}/fl2_threading.c"
  "${FL2_SOURCE_DIR}/lzma2_dec.c"
  "${FL2_SOURCE_DIR}/lzma2_enc.c"
  "${FL2_SOURCE_DIR}/radix_bitpack.c"
  "${FL2_SOURCE_DIR}/radix_mf.c"
  "${FL2_SOURCE_DIR}/radix_struct.c"
  "${FL2_SOURCE_DIR}/range_enc.c"
  "${FL2_SOURCE_DIR}/util.c"
  "${FL2_SOURCE_DIR}/xxhash.c")
target_include_directories(fast_lzma2 PUBLIC "${FL2_SOURCE_DIR}")
target_compile_definitions(fast_lzma2 PRIVATE _CRT_SECURE_NO_WARNINGS)

# --- codec DLL targets ---------------------------------------------------------
function(add_codec_dll target)
  add_library(${target} SHARED
    ${ARGN}
    "${SEVENZIP_CPP}/7zip/Compress/CodecExports.cpp"
    "${SEVENZIP_CPP}/7zip/Compress/DllExportsCompress.cpp")
  target_compile_features(${target} PRIVATE cxx_std_17)
  # WIN32_LEAN_AND_MEAN must stay off: 7-Zip's MyCom.h needs the OLE
  # automation declarations (LPCOLESTR, SysFreeString, ...) it would exclude.
  target_compile_definitions(${target} PRIVATE
    UNICODE
    _UNICODE
    NOMINMAX
    _CRT_SECURE_NO_WARNINGS)
  target_compile_options(${target} PRIVATE /EHsc /utf-8)
  target_include_directories(${target} PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}/common"
    "${SEVENZIP_CPP}"
    "${SEVENZIP_SOURCE_DIR}/C")
  target_link_libraries(${target} PRIVATE oleaut32 ole32 advapi32)
  set_target_properties(${target} PROPERTIES
    PREFIX ""
    MSVC_RUNTIME_LIBRARY "MultiThreadedDLL"
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/bin")
endfunction()

add_codec_dll(ZstdCodec
  zstd-codec/ZstdCoder.cpp
  zstd-codec/ZstdCoder.h
  zstd-codec/ZstdRegister.cpp
  zstd-codec/ZstdCodec.def)
target_link_libraries(ZstdCodec PRIVATE libzstd_static)
target_include_directories(ZstdCodec PRIVATE "${ZSTD_SOURCE_DIR}/lib")

add_codec_dll(FastLzma2Codec
  fast-lzma2-codec/Flzma2Encoder.cpp
  fast-lzma2-codec/Flzma2Encoder.h
  fast-lzma2-codec/Flzma2Register.cpp
  fast-lzma2-codec/FastLzma2Codec.def)
target_link_libraries(FastLzma2Codec PRIVATE fast_lzma2)
