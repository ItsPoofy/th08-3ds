cmake_minimum_required(VERSION 3.20)
project(th08-3ds LANGUAGES C CXX)

set(TH08_PRISMRIVER_SOURCE "${CMAKE_CURRENT_SOURCE_DIR}/external/Prismriver" CACHE PATH
    "Prismriver checkout to use for the 3DS build")
add_subdirectory("${TH08_PRISMRIVER_SOURCE}" prismriver)
include("${TH08_PRISMRIVER_SOURCE}/cmake/OpenDSP.cmake")
include("${TH08_PRISMRIVER_SOURCE}/cmake/AssetConversion.cmake")
set(portable "${CMAKE_CURRENT_SOURCE_DIR}/external/th08")
set(core "${CMAKE_CURRENT_BINARY_DIR}/core")
set(game "${core}/th08_web/cpp/game")
file(GLOB_RECURSE core_files RELATIVE "${portable}" CONFIGURE_DEPENDS
    "${portable}/th08_web/cpp/game/*" "${portable}/portable/*.hpp" "${portable}/portable/*.inc")
foreach(file IN LISTS core_files)
    if(NOT file MATCHES "th08_web/cpp/game/(Types.hpp|Arithmetic.cpp|ResultEnums.hpp|Lzss.hpp|Lzss.cpp|Camera.cpp|TexturePixels.hpp|TexturePixels.cpp|TextureStore.cpp|GameplayScene.cpp|GameApplication.cpp|AnmLibrary.cpp|AnmRenderer.hpp|AnmRenderer.cpp)$")
        configure_file("${portable}/${file}" "${core}/${file}" COPYONLY)
    endif()
endforeach()
set(types "${portable}/th08_web/cpp/game/Types.hpp")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${types}")
file(READ "${types}" types_header)
# Newlib gives int32_t a different type from the engine's int literals.
string(REPLACE "u32=std::uint32_t" "u32=unsigned int" types_header "${types_header}")
string(REPLACE "i32=std::int32_t" "i32=int" types_header "${types_header}")
string(APPEND types_header "\nstatic_assert(sizeof(th08::u32) == 4 && sizeof(th08::i32) == 4);\n")
set(types_output "${game}/Types.hpp")
file(CONFIGURE OUTPUT "${types_output}" CONTENT "${types_header}" @ONLY)
set(arithmetic "${portable}/th08_web/cpp/game/Arithmetic.cpp")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${arithmetic}")
file(READ "${arithmetic}" arithmetic_source)
string(REPLACE "i32 fast;if(touhou::numeric::truncate_low_word"
    "std::int32_t fast;if(touhou::numeric::truncate_low_word" arithmetic_source "${arithmetic_source}")
string(REPLACE "extern u8 softfloat_roundingMode" "extern std::uint_fast8_t softfloat_roundingMode"
    arithmetic_source "${arithmetic_source}")
string(REPLACE "const Extended*, u8, bool" "const Extended*, std::uint_fast8_t, bool"
    arithmetic_source "${arithmetic_source}")
file(CONFIGURE OUTPUT "${game}/Arithmetic.cpp" CONTENT "${arithmetic_source}" @ONLY)
set(result_enums "${portable}/th08_web/cpp/game/ResultEnums.hpp")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${result_enums}")
file(READ "${result_enums}" result_source)
# The result state embeds an enum whose Windows layout uses four bytes.
string(REPLACE "enum ResultScreenState" "enum ResultScreenState : int" result_source "${result_source}")
file(CONFIGURE OUTPUT "${game}/ResultEnums.hpp" CONTENT "${result_source}" @ONLY)
# Keep the encoder's 96 KiB search tree off the 3DS main thread stack.
foreach(file Lzss.hpp Lzss.cpp)
    set(codec "${portable}/th08_web/cpp/game/${file}")
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${codec}")
    file(READ "${codec}" codec_source)
    string(REPLACE "#include <vector>" "#include <vector>\n#include <memory>" codec_source "${codec_source}")
    string(REPLACE "} tree[8193];" "};\n    std::unique_ptr<Node[]> tree;" codec_source "${codec_source}")
    string(REPLACE "std::memset(tree,0,sizeof(tree));" "tree=std::make_unique<Node[]>(8193);" codec_source "${codec_source}")
    file(CONFIGURE OUTPUT "${game}/${file}" CONTENT "${codec_source}" @ONLY)
endforeach()
# The original modes rebuild identical camera matrices several times per frame.
set(camera "${portable}/th08_web/cpp/game/Camera.cpp")
set(camera_cache "${CMAKE_CURRENT_SOURCE_DIR}/src/CameraCache.inc")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${camera}" "${camera_cache}")
file(READ "${camera}" camera_source)
file(READ "${camera_cache}" camera_extra)
string(REPLACE "void Camera::screen(" "static void CalculateScreen(" camera_source "${camera_source}")
string(REPLACE "void Camera::scene(" "static void CalculateScene(" camera_source "${camera_source}")
file(CONFIGURE OUTPUT "${game}/Camera.cpp" CONTENT "${camera_source}\n${camera_extra}" @ONLY)
# The generated ANM entries reference converted sheets instead of retail texels.
foreach(file TexturePixels.hpp TexturePixels.cpp TextureStore.cpp)
    set(pixel "${portable}/th08_web/cpp/game/${file}")
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${pixel}")
    file(READ "${pixel}" pixel_source)
    if(file STREQUAL "TexturePixels.hpp")
        string(REPLACE "#include <vector>" "#include <vector>\n#include <string>" pixel_source "${pixel_source}")
        string(REPLACE "std::vector<u8> pixels;" "std::vector<u8> pixels;\n    std::string prepared;" pixel_source "${pixel_source}")
    elseif(file STREQUAL "TexturePixels.cpp")
        string(FIND "${pixel_source}" "bool TexturePixels::from_anm(" begin)
        string(FIND "${pixel_source}" "std::vector<u8> TexturePixels::rgba()" end)
        string(SUBSTRING "${pixel_source}" 0 ${begin} prefix)
        string(SUBSTRING "${pixel_source}" ${end} -1 suffix)
        set(pixel_source "${prefix}${suffix}")
        string(REPLACE "width=w;height=h;format=pixel_format;" "prepared.clear();width=w;height=h;format=pixel_format;" pixel_source "${pixel_source}")
    else()
        string(REPLACE "||image.pixels.empty()" "||(image.pixels.empty()&&image.prepared.empty())" pixel_source "${pixel_source}")
    endif()
    file(CONFIGURE OUTPUT "${game}/${file}" CONTENT "${pixel_source}" @ONLY)
endforeach()
option(TH08_PREWARM_TEXTURES "Upload prepared sheets while loading ANM resources" ON)
set(anm_library "${portable}/th08_web/cpp/game/AnmLibrary.cpp")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${anm_library}")
file(READ "${anm_library}" anm_library_source)
if(TH08_PREWARM_TEXTURES)
    string(REPLACE "entry.textures[index].texture=handle;\n    return entry.resource.configure_texture" "entry.textures[index].texture=handle;\n    textures.prepare(handle);\n    return entry.resource.configure_texture" anm_library_source "${anm_library_source}")
endif()
file(CONFIGURE OUTPUT "${game}/AnmLibrary.cpp" CONTENT "${anm_library_source}" @ONLY)
set(application "${portable}/th08_web/cpp/game/GameApplication.cpp")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${application}")
file(READ "${application}" application_source)
string(REPLACE "thbgm.dat" "soundtrack-header.bin" application_source "${application_source}")
file(CONFIGURE OUTPUT "${game}/GameApplication.cpp" CONTENT "${application_source}" @ONLY)
# Newlib exposes quad as a macro in some translation units.
foreach(file AnmRenderer.hpp AnmRenderer.cpp)
    set(anm "${portable}/th08_web/cpp/game/${file}")
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${anm}")
    file(READ "${anm}" anm_source)
    string(REGEX REPLACE "(^|[^a-zA-Z0-9_])quad([^a-zA-Z0-9_]|$)" "\\1spriteQuad\\2" anm_source "${anm_source}")
    file(CONFIGURE OUTPUT "${game}/${file}" CONTENT "${anm_source}" @ONLY)
endforeach()
include(cmake/StageDraw.cmake)
include(cmake/RetailBackgroundEffects.cmake)
# TH08 1.00d AnmManager::FlushVertexBuffer selects per-vertex diffuse
# for both ARG2 inputs. World quads leave the constant texture factor
# selected, which otherwise makes subsequent sprite batches transparent.
file(READ "${game}/AnmRenderer.cpp" anm_sprite_source)
set(anm_flush "    backend.triangles(pending.data(), pending.size());")
string(FIND "${anm_sprite_source}" "${anm_flush}" anm_flush_at)
if(anm_flush_at LESS 0)
    message(FATAL_ERROR "ANM sprite flush no longer matches the 1.00d state fix")
endif()
string(REPLACE "${anm_flush}"
    "    RenderCommands(backend).SetDiffuseArg(TextureArg::Diffuse);\n${anm_flush}"
    anm_sprite_source "${anm_sprite_source}")
file(CONFIGURE OUTPUT "${game}/AnmRenderer.cpp" CONTENT "${anm_sprite_source}" @ONLY)
include(cmake/TextFilter.cmake)
include(cmake/TextRasterSpeed.cmake)
include(cmake/TextOutline.cmake)
include(cmake/AxisQuad.cmake)
include(cmake/CollisionMath.cmake)
include(cmake/CancellationSlots.cmake)
include(cmake/ItemCounts.cmake)
include(cmake/MotionProduct.cmake)
include(cmake/RetailEcl.cmake)
include(cmake/Runtime.cmake)
include(cmake/Menu.cmake)
include(cmake/GameplayBugFixes.cmake)
include(cmake/RetailBombPresentation.cmake)
include(cmake/RetailScreenControl.cmake)
file(GLOB game_sources CONFIGURE_DEPENDS "${game}/*.cpp")
list(REMOVE_ITEM game_sources "${game}/RuntimeExports.cpp")

# ARMv6 has no compiler 128-bit integer. Build SoftFloat's word-based primitives.
set(softfloat_source "${portable}/th08_web/cpp/third_party/softfloat.c")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${softfloat_source}")
file(READ "${softfloat_source}" softfloat)
string(REPLACE "#define SOFTFLOAT_INTRINSIC_INT128 1"
    "#if defined(__SIZEOF_INT128__)\n#define SOFTFLOAT_INTRINSIC_INT128 1\n#endif" softfloat "${softfloat}")
file(CONFIGURE OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/softfloat-arm.c" CONTENT "${softfloat}" @ONLY)
add_library(th08_softfloat STATIC "${CMAKE_CURRENT_BINARY_DIR}/softfloat-arm.c")
target_compile_definitions(th08_softfloat PRIVATE SOFTFLOAT_FAST_INT64 INLINE_LEVEL=5)
target_compile_options(th08_softfloat PRIVATE -fgnu89-inline -ffunction-sections -fdata-sections)
add_library(th08_engine STATIC ${game_sources})
target_compile_features(th08_engine PUBLIC cxx_std_20)
target_compile_definitions(th08_engine PUBLIC TH_NATIVE_PLATFORM=1)
target_include_directories(th08_engine PUBLIC "${game}" PRIVATE "${TH08_PRISMRIVER_SOURCE}/include" src)
target_compile_options(th08_engine PRIVATE -O3 -ffp-contract=off -fno-strict-aliasing -ffunction-sections -fdata-sections)
target_link_libraries(th08_engine PUBLIC th08_softfloat)

find_package(Python3 REQUIRED COMPONENTS Interpreter)
set(cp932 "${CMAKE_CURRENT_BINARY_DIR}/cp932_map.hpp")
add_custom_command(OUTPUT "${cp932}"
    COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/tools/generate_cp932.py" "${cp932}"
    DEPENDS tools/generate_cp932.py VERBATIM)
set(TH08_MENU_FONT "${CMAKE_CURRENT_SOURCE_DIR}/../../Local Files/th7-3ds/DFPPOP1-SB.ttf" CACHE FILEPATH "Title lettering")
set(menu_font "${CMAKE_CURRENT_BINARY_DIR}/menu_font.hpp")
add_custom_command(OUTPUT "${menu_font}"
    COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/tools/menu_font.py" "${menu_font}" "${TH08_MENU_FONT}"
    DEPENDS tools/menu_font.py tools/menu_ja.txt VERBATIM)
set(TH08_MENU_ART "${CMAKE_CURRENT_SOURCE_DIR}/../../Local Files/th8-3ds" CACHE PATH "Photoshop screen exports")
set(menu_backgrounds "${CMAKE_CURRENT_BINARY_DIR}/menu_backgrounds.hpp")
set(menu_screens "${TH08_MENU_ART}/th08-title.png" "${TH08_MENU_ART}/th08-selection.png"
                 "${TH08_MENU_ART}/th08-records.png" "${TH08_MENU_ART}/th08-music.png")
add_custom_command(OUTPUT "${menu_backgrounds}"
    COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/tools/menu_backgrounds.py" "${menu_backgrounds}" "${TH08_MENU_FONT}" ${menu_screens}
    DEPENDS tools/menu_backgrounds.py tools/menu_ja.txt "${TH08_MENU_FONT}" ${menu_screens} VERBATIM)
set(TH08_CURSOR_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../Local Files/th6-3ds/assets/pc/data" CACHE PATH "TH06 cursor source")
set(TH08_SPELL_FONT "C:/Windows/Fonts/msgothic.ttc" CACHE FILEPATH "TH08 spell names")
set(TH08_ENGLISH "${TH08_MENU_ART}/english" CACHE PATH "thpatch lang_en root")
set(TH08_SPELL_HUD "${TH08_MENU_ART}/../th7-3ds/assets/spell-hud.bin" CACHE FILEPATH "TH07 modern spell HUD")
set(TH08_RING "${TH08_MENU_ART}/../th6-3ds/assets/pc/textures/boss-lifebar.bin" CACHE FILEPATH "TH06/07 modern boss ring")
set(ui_atlas "${CMAKE_CURRENT_BINARY_DIR}/ui_atlas.hpp")
set(ui_export "${TH08_MENU_ART}/TH08 UI.html")
set(ui_labels "${CMAKE_CURRENT_BINARY_DIR}/menu_labels.json")
add_custom_command(OUTPUT "${ui_labels}"
    COMMAND node "${CMAKE_CURRENT_SOURCE_DIR}/tools/menu_labels.cjs" "${ui_export}" "${ui_labels}"
    DEPENDS tools/menu_labels.cjs "${ui_export}" VERBATIM)
add_custom_command(OUTPUT "${ui_atlas}"
    COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/tools/ui_atlas.py" "${ui_export}" "${ui_atlas}" "${ui_labels}"
        "${TH08_CURSOR_DIR}" "${TH08_SPELL_FONT}" "${TH08_ENGLISH}" "${TH08_RING}" "${TH08_SPELL_HUD}"
    DEPENDS "${TH08_CURSOR_DIR}/ascii.png" "${TH08_CURSOR_DIR}/ascii_a.png" "${TH08_SPELL_FONT}"
        "${TH08_ENGLISH}/themes.js" "${TH08_ENGLISH}/th08/spells.js" "${TH08_ENGLISH}/th08/musiccmt.js"
        "${TH08_RING}" "${TH08_SPELL_HUD}" tools/ui_atlas.py "${ui_labels}" "${ui_export}" VERBATIM)
set(TH08_HUD_FONT "${CMAKE_CURRENT_SOURCE_DIR}/../../Local Files/th7-3ds/romfs/dialogue.ttc" CACHE FILEPATH "Sidebar lettering")
set(menu_buttons "${CMAKE_CURRENT_BINARY_DIR}/menu_buttons.hpp")
add_custom_command(OUTPUT "${menu_buttons}"
    COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/tools/menu_buttons.py"
        "${ui_export}" "${TH08_MENU_FONT}" "${TH08_HUD_FONT}" "${menu_buttons}"
    DEPENDS "${TH08_HUD_FONT}" ../th07-3ds/tools/menu_art.py ../th06-3ds/tools/render_ui_label.py tools/menu_buttons.py updates.json tools/menu_ja.txt "${ui_export}" "${TH08_MENU_FONT}" VERBATIM)
set(dialogue_header "${CMAKE_CURRENT_BINARY_DIR}/dialogue_en.hpp")
file(GLOB dialogue_scripts "${TH08_ENGLISH}/th08/msg*.dat.jdiff")
file(GLOB dialogue_sources "${TH08_MENU_ART}/assets/msg*.dat")
add_custom_command(OUTPUT "${dialogue_header}"
    COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_SOURCE_DIR}/tools/dialogue.py"
        "${TH08_ENGLISH}/th08" "${TH08_MENU_ART}/assets" "${dialogue_header}"
    DEPENDS tools/dialogue.py ${dialogue_scripts} ${dialogue_sources} VERBATIM)
add_executable(th08 "${dialogue_header}" "${menu_buttons}" "${ui_atlas}" "${menu_backgrounds}" src/Menu.cpp "${menu_font}" src/Practice.cpp src/main.cpp src/Render.cpp
    src/Assets.cpp src/PreparedTexture.cpp src/Font.cpp src/Audio.cpp "${cp932}")
target_include_directories(th08 PRIVATE "${CMAKE_CURRENT_BINARY_DIR}" "${DEVKITPRO}/portlibs/3ds/include")
target_link_directories(th08 PRIVATE "${DEVKITPRO}/portlibs/3ds/lib")
# An older pinned renderer still builds; when testing a sibling Prismriver
# checkout, use its shared texture writer rather than a second fast path.
set(tiled_header "${TH08_PRISMRIVER_SOURCE}/include/touhou_ctr/TiledTexture.hpp")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${tiled_header}")
file(STRINGS "${tiled_header}" shared_tiling REGEX "^bool WriteTiledImage")
if(shared_tiling)
    target_compile_definitions(th08 PRIVATE TH08_SHARED_TEXTURE_WRITER)
endif()
target_compile_options(th08 PRIVATE -O3)
target_link_options(th08 PRIVATE -Werror=odr -Werror=lto-type-mismatch)
add_subdirectory(external/Bunbunmaru)
touhou_ctr_converter(th08 8)
target_link_libraries(th08 PRIVATE bunbunmaru th08_engine Prismriver::Renderer citro3d touhou_opendsp ctru z m)
set_property(TARGET th08 th08_engine PROPERTY INTERPROCEDURAL_OPTIMIZATION TRUE)
touhou_ctr_add_sprite_shader(th08 COLOR rgba LINEAR_EYE_FOG)
ctr_generate_smdh(OUTPUT th08.smdh NAME "Touhou 8" DESCRIPTION "Imperishable Night for Nintendo 3DS"
    AUTHOR "ItsPoofy" ICON "${CMAKE_CURRENT_SOURCE_DIR}/packaging/icon.png")
ctr_create_3dsx(th08 SMDH th08.smdh)

option(TH08_PERF_TEST "Build replay validation fixture" OFF)
option(TH08_MENU_AUDIT "Drive menu input and capture screens without writing saves" OFF)
if(TH08_MENU_AUDIT)
    target_compile_definitions(th08 PRIVATE TH08_MENU_AUDIT)
endif()
if(TH08_PERF_TEST)
    set(probe_title "${portable}/th08_web/cpp/game/TitleMenus.cpp")
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${probe_title}")
    file(READ "${probe_title}" probe_source)
    string(REPLACE "state.startMenuIdleFrames > 1500" "state.startMenuIdleFrames > 120" probe_source "${probe_source}")
    string(PREPEND probe_source "#include <cstdio>\n")
    string(REPLACE "context.currentDemoReplay %= ARRAY_SIZE_SIGNED(g_DemoReplayFiles);" [=[
            context.currentDemoReplay %= ARRAY_SIZE_SIGNED(g_DemoReplayFiles);
            if(auto* selection=std::fopen("sdmc:/3ds/th08/perf-replay.txt","r")) {
                int replay=-1;
                if(std::fscanf(selection,"%d",&replay)==1 && replay>=0 && replay<ARRAY_SIZE_SIGNED(g_DemoReplayFiles))
                    context.currentDemoReplay=replay;
                std::fclose(selection);
            }
]=] probe_source "${probe_source}")
    file(CONFIGURE OUTPUT "${game}/TitleMenus.cpp" CONTENT "${probe_source}" @ONLY)
    target_compile_definitions(th08 PRIVATE TH08_PERF_TEST)
endif()
