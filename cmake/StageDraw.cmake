
option(TH08_NATIVE_STAGE_DRAW "Use bounded native float math for the 3DS stage renderer" ON)
if(NOT TH08_NATIVE_STAGE_DRAW)
    return()
endif()
foreach(file BackgroundObjects.hpp BackgroundObjects.cpp GraphicsMath.hpp GraphicsMath.cpp AnmRenderer.cpp)
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${portable}/th08_web/cpp/game/${file}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/src/StageDrawNumber.inc")

# Keep the portable path for non-default arithmetic modes. Only this stage
# drawing translation unit uses native numbers; simulation is unchanged.
file(READ "${portable}/th08_web/cpp/game/BackgroundObjects.hpp" stage_header)
string(REPLACE "BackgroundObjects" "NativeStageObjects" stage_header "${stage_header}")
file(CONFIGURE OUTPUT "${game}/NativeStageObjects.hpp" CONTENT "${stage_header}" @ONLY)
file(READ "${portable}/th08_web/cpp/game/BackgroundObjects.cpp" original)
string(REPLACE "BackgroundObjects" "NativeStageObjects" optimized "${original}")
string(REPLACE "namespace th08 {" "namespace th08 {\n#include \"StageDrawNumber.inc\"" optimized "${optimized}")
string(REPLACE "number(" "draw_number(" optimized "${optimized}")
string(REPLACE "Extended" "StageDrawNumber" optimized "${optimized}")
foreach(op add sub div mul)
    if(op STREQUAL "add")
        set(symbol "+")
    elseif(op STREQUAL "sub")
        set(symbol "-")
    elseif(op STREQUAL "div")
        set(symbol "/")
    else()
        set(symbol "*")
    endif()
    string(REGEX REPLACE "Scalar::${op}\\(([^,()]+),([^,()]+)\\)" "(\\1 ${symbol} \\2)" optimized "${optimized}")
endforeach()
configure_file("${CMAKE_CURRENT_SOURCE_DIR}/src/StageDrawNumber.inc" "${game}/StageDrawNumber.inc" COPYONLY)
file(CONFIGURE OUTPUT "${game}/NativeStageObjects.cpp" CONTENT "${optimized}\nnamespace th08 {\nvoid draw_native_stage(BackgroundState& state, AnmRenderer& renderer, i32 layer) { NativeStageObjects(state,renderer).draw(layer); }\n}\n" @ONLY)

string(REPLACE "namespace th08 {" "namespace th08 {\nvoid draw_native_stage(BackgroundState&, AnmRenderer&, i32);" original "${original}")
string(REPLACE "void BackgroundObjects::draw(i32 layer){" "void BackgroundObjects::draw(i32 layer){\n    if(single_precision_nearest()){draw_native_stage(state,renderer,layer);return;}" original "${original}")
file(CONFIGURE OUTPUT "${game}/BackgroundObjects.cpp" CONTENT "${original}" @ONLY)

# Reuse exactly the same composed matrix across all vertices in a transformed
# quad (or both points used for billboard sizing).
set(graphics_fields "    static Matrix4 project_matrix(const Matrix4* projection, const Matrix4* view, const Matrix4* world);\n    static void project_prepared(Vec3& output, const Vec3& input, const Viewport* viewport, const Matrix4& transform);\n")
file(READ "${portable}/th08_web/cpp/game/GraphicsMath.hpp" graphics_header)
string(REPLACE "    static void project(" "${graphics_fields}    static void project(" graphics_header "${graphics_header}")
file(CONFIGURE OUTPUT "${game}/GraphicsMath.hpp" CONTENT "${graphics_header}" @ONLY)
file(READ "${portable}/th08_web/cpp/game/GraphicsMath.cpp" graphics_source)
string(REPLACE "void GraphicsMath::project(Vec3& output, const Vec3& input, const Viewport* viewport,\n                           const Matrix4* projection, const Matrix4* view, const Matrix4* world) {" "Matrix4 GraphicsMath::project_matrix(const Matrix4* projection, const Matrix4* view, const Matrix4* world) {" graphics_source "${graphics_source}")
string(REPLACE "    transform_coordinate(output,input,transform);" "    return transform;\n}\n\nvoid GraphicsMath::project(Vec3& output, const Vec3& input, const Viewport* viewport, const Matrix4* projection, const Matrix4* view, const Matrix4* world) {\n    project_prepared(output,input,viewport,project_matrix(projection,view,world));\n}\n\nvoid GraphicsMath::project_prepared(Vec3& output, const Vec3& input, const Viewport* viewport, const Matrix4& transform) {\n    transform_coordinate(output,input,transform);" graphics_source "${graphics_source}")

string(REPLACE "#include <initializer_list>" "#include <initializer_list>\n#include \"../../../portable/numeric/SpriteNumber.hpp\"" graphics_source "${graphics_source}")
string(REPLACE "        output.x=((number(output.x)+number(1))*Extended::from_int64(v.width)*number(.5f)+Extended::from_int64(v.x)).to_float();" [=[
        if(single_precision_nearest() && v.width<=65536 && v.height<=65536 &&
           v.x<=65536 && v.y<=65536 &&
           touhou::numeric::sprite_range({output.x,output.y,output.z,v.min_z,v.max_z})){
            output.x=((output.x+1.f)*float(v.width))*.5f+float(v.x);
            output.y=((1.f-output.y)*float(v.height))*.5f+float(v.y);
            output.z=(v.max_z-v.min_z)*output.z+v.min_z;
            return;
        }
        output.x=((number(output.x)+number(1))*Extended::from_int64(v.width)*number(.5f)+Extended::from_int64(v.x)).to_float();
]=] graphics_source "${graphics_source}")
file(CONFIGURE OUTPUT "${game}/GraphicsMath.cpp" CONTENT "${graphics_source}" @ONLY)
file(READ "${portable}/th08_web/cpp/game/AnmRenderer.cpp" anm_stage)
string(REGEX REPLACE "(^|[^a-zA-Z0-9_])quad([^a-zA-Z0-9_]|$)" "\\1spriteQuad\\2" anm_stage "${anm_stage}")
string(REPLACE "    for (u32 i=0; i<4; ++i) GraphicsMath::project(spriteQuad[i].pos,world_vertices[i],&viewport,&projection_matrix,&view_matrix,&world);" "    const auto transform=GraphicsMath::project_matrix(&projection_matrix,&view_matrix,&world);\n    for (u32 i=0; i<4; ++i) GraphicsMath::project_prepared(spriteQuad[i].pos,world_vertices[i],&viewport,transform);" anm_stage "${anm_stage}")
string(REPLACE "    GraphicsMath::project(projected,{},&viewport,&projection_matrix,&view_matrix,&world);" "    const auto transform=GraphicsMath::project_matrix(&projection_matrix,&view_matrix,&world);\n    GraphicsMath::project_prepared(projected,{},&viewport,transform);" anm_stage "${anm_stage}")
string(REPLACE "GraphicsMath::project(reference,scene_camera.right,&viewport,&projection_matrix,&view_matrix,&world);" "GraphicsMath::project_prepared(reference,scene_camera.right,&viewport,transform);" anm_stage "${anm_stage}")

string(REPLACE "#include <algorithm>" "#include <algorithm>\n#include <touhou_ctr/PixelMath.hpp>\n#if __has_include(<touhou_ctr/RotationCache.hpp>)\n#include <touhou_ctr/RotationCache.hpp>\n#endif" anm_stage "${anm_stage}")
string(REPLACE "namespace th08 {" [=[
namespace th08 {
namespace {
struct SpriteAngle { float sine,cosine; };
SpriteAngle sprite_angle(float angle)
{
    const auto evaluate=[](float v){return SpriteAngle{sine(v).to_float(),cosine(v).to_float()};};
#if __has_include(<touhou_ctr/RotationCache.hpp>)
    static TouhouCtr::RotationCache<> cache;
    const unsigned mode=(unsigned(arithmetic_precision())<<8)|unsigned(arithmetic_rounding());
    const auto value=cache.Get(angle,mode,evaluate);
    return {value.sine,value.cosine};
#else
    return evaluate(angle);
#endif
}
float round_sprite_coordinate(float value, bool native)
{
    if(native && std::fabs(value)<=0x1p20f)
        return TouhouCtr::RoundPixel(value)-.5f;
    return (number(value).round_to_integer()-number(.5f)).to_float();
}
}
]=] anm_stage "${anm_stage}")
string(REPLACE "const float sin = sine(vm.rotation.z).to_float(), cos = cosine(vm.rotation.z).to_float();" "const auto angle=sprite_angle(vm.rotation.z);\n        const float sin=angle.sine,cos=angle.cosine;" anm_stage "${anm_stage}")
string(REPLACE "const auto round = [](float value) { return (number(value).round_to_integer() - number(.5f)).to_float(); };" "const bool native_round=single_precision_nearest();\n        const auto round = [native_round](float value) { return round_sprite_coordinate(value,native_round); };" anm_stage "${anm_stage}")
string(REPLACE [=[
    if (number(max_x) < Extended::from_int64(viewport.x) || number(max_y) < Extended::from_int64(viewport.y) ||
        Extended::from_int64(viewport.x + viewport.width) < number(min_x) ||
        Extended::from_int64(viewport.y + viewport.height) < number(min_y)) return 0;
]=] [=[
    const auto right=viewport.x+viewport.width,bottom=viewport.y+viewport.height;
    if(viewport.x<=0x1000000 && viewport.y<=0x1000000 && right<=0x1000000 && bottom<=0x1000000){
        if(max_x<float(viewport.x)||max_y<float(viewport.y)||float(right)<min_x||float(bottom)<min_y)return 0;
    }else if(number(max_x)<Extended::from_int64(viewport.x)||number(max_y)<Extended::from_int64(viewport.y)||
             Extended::from_int64(right)<number(min_x)||Extended::from_int64(bottom)<number(min_y))return 0;
]=] anm_stage "${anm_stage}")

string(REPLACE [=[
    for (auto& vertex : spriteQuad) {
        vertex.pos.x = Scalar::add(vertex.pos.x,shake.x);
        vertex.pos.y = Scalar::add(vertex.pos.y,shake.y);
    }
]=] [=[
    for (auto& vertex : spriteQuad) {
        if(shake.x!=0 || vertex.pos.x==0)vertex.pos.x=Scalar::add(vertex.pos.x,shake.x);
        if(shake.y!=0 || vertex.pos.y==0)vertex.pos.y=Scalar::add(vertex.pos.y,shake.y);
    }
]=] anm_stage "${anm_stage}")
string(REPLACE "    spriteQuad[0].uv.x = spriteQuad[2].uv.x = Scalar::add" [=[
    const auto scroll=[](float uv,float offset){
        if(offset==0 && uv!=0)return uv;
        return Scalar::add(uv,offset);
    };
    spriteQuad[0].uv.x = spriteQuad[2].uv.x = scroll
]=] anm_stage "${anm_stage}")
string(REPLACE " = Scalar::add(sprite.uv" " = scroll(sprite.uv" anm_stage "${anm_stage}")

string(REPLACE [=[
        const float w = (number(vm.spriteSize.x) * number(vm.scale.x) / number(2)).to_float();
        const float h = (number(vm.spriteSize.y) * number(vm.scale.y) / number(2)).to_float();
        translate_rotation(spriteQuad[0], -w, -h, sin, cos, vm.pos.x, vm.pos.y);
        translate_rotation(spriteQuad[1], w, -h, sin, cos, vm.pos.x, vm.pos.y);
        translate_rotation(spriteQuad[2], -w, h, sin, cos, vm.pos.x, vm.pos.y);
        translate_rotation(spriteQuad[3], w, h, sin, cos, vm.pos.x, vm.pos.y);
]=] [=[
        const bool native=single_precision_nearest() && touhou::numeric::sprite_range(
            {vm.spriteSize.x,vm.spriteSize.y,vm.scale.x,vm.scale.y,vm.pos.x,vm.pos.y,sin,cos});
        const float w = native ? (vm.spriteSize.x*vm.scale.x)*.5f : (number(vm.spriteSize.x)*number(vm.scale.x)/number(2)).to_float();
        const float h = native ? (vm.spriteSize.y*vm.scale.y)*.5f : (number(vm.spriteSize.y)*number(vm.scale.y)/number(2)).to_float();
        if(native){
            const float wc=w*cos,ws=w*sin,hc=h*cos,hs=h*sin;
            // Negation commutes with an f32 product in the selected rounding
            // mode. Retain the original sum/difference and translation order.
            const auto rotate=[&](unsigned i,float xCos,float xSin,float yCos,float ySin){
                spriteQuad[i].pos.x=(xCos-ySin)+vm.pos.x;
                spriteQuad[i].pos.y=(xSin+yCos)+vm.pos.y;
            };
            rotate(0,-wc,-ws,-hc,-hs);
            rotate(1,wc,ws,-hc,-hs);
            rotate(2,-wc,-ws,hc,hs);
            rotate(3,wc,ws,hc,hs);
        }else{
            translate_rotation(spriteQuad[0], -w, -h, sin, cos, vm.pos.x, vm.pos.y);
            translate_rotation(spriteQuad[1], w, -h, sin, cos, vm.pos.x, vm.pos.y);
            translate_rotation(spriteQuad[2], -w, h, sin, cos, vm.pos.x, vm.pos.y);
            translate_rotation(spriteQuad[3], w, h, sin, cos, vm.pos.x, vm.pos.y);
        }
]=] anm_stage "${anm_stage}")
file(CONFIGURE OUTPUT "${game}/AnmRenderer.cpp" CONTENT "${anm_stage}" @ONLY)
