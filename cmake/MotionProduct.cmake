option(TH08_NATIVE_MOTION_PRODUCT "Use the exact native product on ordinary motion" ON)
if(NOT TH08_NATIVE_COLLISION OR NOT TH08_NATIVE_MOTION_PRODUCT)
    return()
endif()
foreach(file BulletMotion BulletCreation EnemyFamiliars)
    file(READ "${game}/${file}.cpp" motion_source)
    string(REPLACE "#include \"GameMath.hpp\"" "#include \"GameMath.hpp\"\n#include <cmath>\n#include <bit>" motion_source "${motion_source}")
    string(REPLACE "namespace th08 {" "namespace th08 {\n#include \"LegacySingleProduct.inc\"" motion_source "${motion_source}")
    if(file STREQUAL "EnemyFamiliars")
        string(REPLACE "const auto x=(cosine(angle)*number(radius)).to_float();" "const auto x=single_product(std::cos(double(angle)),radius);" motion_source "${motion_source}")
        string(REPLACE "const auto y=(sine(angle)*number(radius)).to_float();" "const auto y=single_product(std::sin(double(angle)),radius);" motion_source "${motion_source}")
    else()
        string(REPLACE "void direction(Vec3& vector,float angle,float speed){" [=[
void direction(Vec3& vector,float angle,float speed){
    if(single_precision_nearest()){
        vector.x=single_product(std::cos(double(angle)),speed);
        vector.y=single_product(std::sin(double(angle)),speed);
        return;
    }
]=] motion_source "${motion_source}")
    endif()
    file(CONFIGURE OUTPUT "${game}/${file}.cpp" CONTENT "${motion_source}" @ONLY)
endforeach()
