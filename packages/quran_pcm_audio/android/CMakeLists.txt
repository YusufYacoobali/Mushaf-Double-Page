cmake_minimum_required(VERSION 3.18.1)
project(mushaf_mp3 C)

# CocoaPods needs the shared source inside the plugin's ios directory.
set(CODEC "${CMAKE_CURRENT_SOURCE_DIR}/../ios/Classes/MP3")
add_library(mushaf_mp3 SHARED src/main/cpp/mp3_jni.c "${CODEC}/MushafMp3.c")
target_include_directories(mushaf_mp3 PRIVATE "${CODEC}")
target_compile_features(mushaf_mp3 PRIVATE c_std_11)
target_compile_options(mushaf_mp3 PRIVATE -fvisibility=hidden)
target_link_options(mushaf_mp3 PRIVATE "-Wl,-z,max-page-size=16384")
target_link_libraries(mushaf_mp3 PRIVATE m)
