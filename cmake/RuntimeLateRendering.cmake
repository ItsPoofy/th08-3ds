# Keep original software corner handling; use exact native f32 only for
# bounded sprite extents under the original single-precision nearest mode.
function(th08_rotation_fallback_extents)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "4aaf99473510ac79d0e7c5998b81622beec7c09e6e207486a6c8ebbaf4121e8a")
  message(FATAL_ERROR "TH08 rotation extent preimage changed")
 endif()
 string(REPLACE [=[        const float w = native ? (vm.spriteSize.x*vm.scale.x)*.5f : (number(vm.spriteSize.x)*number(vm.scale.x)/number(2)).to_float();
        const float h = native ? (vm.spriteSize.y*vm.scale.y)*.5f : (number(vm.spriteSize.y)*number(vm.scale.y)/number(2)).to_float();
]=] [=[        // Width/height are independent of angle and position. A tiny trig
        // operand can require the original corner path without requiring
        // software arithmetic for bounded sprite dimensions and scales.
        const bool native_extent=native || (single_precision_nearest() &&
            touhou::numeric::sprite_range({vm.spriteSize.x,vm.spriteSize.y,vm.scale.x,vm.scale.y}));
        const float w = native_extent ? (vm.spriteSize.x*vm.scale.x)*.5f : (number(vm.spriteSize.x)*number(vm.scale.x)/number(2)).to_float();
        const float h = native_extent ? (vm.spriteSize.y*vm.scale.y)*.5f : (number(vm.spriteSize.y)*number(vm.scale.y)/number(2)).to_float();
]=] s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "33a8e2a2530a00552099d697becd7d7057a3d6e1ade708952844999ffb8fa49a")
  message(FATAL_ERROR "TH08 rotation extent postimage changed")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
cmake_language(DEFER CALL th08_rotation_fallback_extents)

# Accelerate exact translation of cached original corner sums only.
function(th08_rotation_cached_translation)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "33a8e2a2530a00552099d697becd7d7057a3d6e1ade708952844999ffb8fa49a")
  message(FATAL_ERROR "TH08 cached translation preimage changed")
 endif()
 string(REPLACE [=[#include "../../../portable/numeric/SpriteNumber.hpp"
#include <algorithm>
]=] [=[#include "../../../portable/numeric/SpriteNumber.hpp"
#include "../../../portable/numeric/ExactFloat.hpp"
#include <algorithm>
]=] s "${s}")
 string(REPLACE [=[                Extended x[4],y[4];
            };
]=] [=[                Extended x[4],y[4];
                float nativeX[4],nativeY[4];
                bool nativeTranslation;
            };
]=] s "${s}")
 string(REPLACE [=[            // and rounding. Store the Extended sums before translating.
            if(e.w!=W||e.h!=H||e.s!=S||e.c!=C||e.mode!=mode){
]=] [=[            // and rounding. Store the Extended sums before translating.
            const auto translation_bound=[](float v){
                const u32 mag=std::bit_cast<u32>(v)&0x7fffffffu;
                constexpr u32 low=std::bit_cast<u32>(0x1p-64f),high=std::bit_cast<u32>(0x1p40f);
                return mag==0||mag-low<=high-low;
            };
            if(e.w!=W||e.h!=H||e.s!=S||e.c!=C||e.mode!=mode){
]=] s "${s}")
 string(REPLACE [=[                                 {wns+hnc,wps+hnc,wns+hpc,wps+hpc}};
            }
]=] [=[                                 {wns+hnc,wps+hnc,wns+hpc,wps+hpc}};
                // Cache f32 copies only when every original basis component
                // is exactly representable and has a safe exponent range.
                e.nativeTranslation=single_precision_nearest();
                for(unsigned i=0;i<4&&e.nativeTranslation;++i)
                    e.nativeTranslation=touhou::numeric::to_float(e.x[i],e.nativeX[i])&&
                        touhou::numeric::to_float(e.y[i],e.nativeY[i])&&
                        translation_bound(e.nativeX[i])&&translation_bound(e.nativeY[i]);
            }
]=] s "${s}")
 string(REPLACE [=[            }
            const auto ox=number(vm.pos.x), oy=number(vm.pos.y);
            for(unsigned i=0;i<4;++i){
                spriteQuad[i].pos.x=(e.x[i]+ox).to_float();
                spriteQuad[i].pos.y=(e.y[i]+oy).to_float();
            }
]=] [=[            }
            if(e.nativeTranslation&&translation_bound(vm.pos.x)&&translation_bound(vm.pos.y)){
                // Each input is zero or within [2^-64,2^40]. Nonzero sum
                // stays in normal f32 range, even under cancellation (2^-87
                // lattice). Nearest-even addition and signed zero are exact.
                for(unsigned i=0;i<4;++i){
                    spriteQuad[i].pos.x=e.nativeX[i]+vm.pos.x;
                    spriteQuad[i].pos.y=e.nativeY[i]+vm.pos.y;
                }
            }else{
                const auto ox=number(vm.pos.x), oy=number(vm.pos.y);
                for(unsigned i=0;i<4;++i){
                    spriteQuad[i].pos.x=(e.x[i]+ox).to_float();
                    spriteQuad[i].pos.y=(e.y[i]+oy).to_float();
                }
            }
]=] s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "c048801b42832f0efcbb8d204110d1d8bc9afb8786893a04b2069525198daee7")
  message(FATAL_ERROR "TH08 cached translation postimage changed")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
cmake_language(DEFER CALL th08_rotation_cached_translation)

# Bound verified zero-source text filtering, including destination wrapping.
function(th08_dialogue_bounded_filter)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/TextRaster.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "01c5544046e573108411907f5e9b22d1d6c0bb394f4c8df9fc357dded319c12a")
  message(FATAL_ERROR "TH08 bounded filter preimage changed: TextRaster.cpp")
 endif()
 string(REPLACE [==[    if(!fonts.draw_clear_outline(*font,buffer,center,2,shift,text,size)||
       !fonts.draw(*font,buffer,center,2,color,text,size))return false;
    TextureRect clip{};
    if(bold&&sprite_width==512&&shade_height<=65&&glyph_bounds(fonts,*font,text,size,center,2,shift,shade_height,clip)){
        if(!invert_alpha_impl(scratch,0,0,shade_width,shade_height,outline==0xffffffff,&clip))return false;
    }else if(!scratch.invert_alpha(0,0,shade_width,shade_height,outline==0xffffffff))return false;
    const i32 source_width=sprite_width*2>1024?1024:sprite_width*2;
    return TextureResample::triangle(output,{0,y,sprite_width,y+font_width},buffer,{0,0,source_width,font_height*2})==0;
}
}
]==] [==[    if(!fonts.draw_clear_outline(*font,buffer,center,2,shift,text,size)||
       !fonts.draw(*font,buffer,center,2,color,text,size))return false;
    TextureRect clip{};
    const TextureRect* ink=nullptr;
    if(bold&&sprite_width==512&&shade_height<=65&&glyph_bounds(fonts,*font,text,size,center,2,shift,shade_height,clip)){
        ink=&clip;
        if(!invert_alpha_impl(scratch,0,0,shade_width,shade_height,outline==0xffffffff,&clip))return false;
    }else if(!scratch.invert_alpha(0,0,shade_width,shade_height,outline==0xffffffff))return false;
    const i32 source_width=sprite_width*2>1024?1024:sprite_width*2;
    return TextureResample::triangle(output,{0,y,sprite_width,y+font_width},buffer,{0,0,source_width,font_height*2},true,true,false,ink)==0;
}
}
]==] s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "f332e7bc293cfa6a1721ada0b579392b01ebb0be40d5a0c61357f6b806fba23d")
  message(FATAL_ERROR "TH08 bounded filter postimage changed: TextRaster.cpp")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/TextureResample.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "ecb78e6bf5a808a58ed64462dfc02dc13cabed721d860170be66af305aa1f197")
  message(FATAL_ERROR "TH08 bounded filter preimage changed: TextureResample.cpp")
 endif()
 string(REPLACE [==[#include "TriangleCoefficients.hpp"
#include <cstdlib>
#include <array>
#include <memory>
namespace th08 {
namespace {
]==] [==[#include "TriangleCoefficients.hpp"
#include <cstdlib>
#include <array>
#include <algorithm>
#include <memory>
namespace th08 {
namespace {
]==] s "${s}")
 string(REPLACE [==[    }
    return 0;
}
i32 TextureResample::triangle(PixelSurface& output,const TextureRect& dest,const PixelSurface& input,const TextureRect& source,bool wrap_x,bool wrap_y,bool dither) noexcept {
    if(!valid(output,dest)||!valid(input,source))return invalid;
    const auto in=TexturePixels::describe(input.format),out=TexturePixels::describe(output.format);
    const auto ic=channels(in),oc=channels(out);
]==] [==[    }
    return 0;
}
i32 TextureResample::triangle(PixelSurface& output,const TextureRect& dest,const PixelSurface& input,const TextureRect& source,bool wrap_x,bool wrap_y,bool dither,const TextureRect* zero_outside) noexcept {
    if(!valid(output,dest)||!valid(input,source))return invalid;
    const auto in=TexturePixels::describe(input.format),out=TexturePixels::describe(output.format);
    const auto ic=channels(in),oc=channels(out);
]==] s "${s}")
 string(REPLACE [==[            const std::unique_ptr<Pair,FreePairs> acc(static_cast<Pair*>(std::calloc(512u*15,sizeof(Pair))));
            if(acc){
                const auto src=[&](u32 x,u32 y){return input.pixels+(source.top+y)*input.pitch+(source.left+x)*2;};
                if(plan.direct){
                    for(u32 y=0;y<30;++y){
                        const auto* row=src(0,y);
                        const u32 cy=y/2,oy=(cy+(y&1?1:14))%15;
                        auto* center=acc.get()+cy*512;
                        auto* adjacent=acc.get()+oy*512;
                        for(u32 x=0;x<1024;x+=2){
                            if(!(x&15u)&&!(word(row+x*2)|word(row+x*2+4)|word(row+x*2+8)|word(row+x*2+12)|
                                          word(row+x*2+16)|word(row+x*2+20)|word(row+x*2+24)|word(row+x*2+28))){x+=14;continue;}
                            const u32 packed=word(row+x*2);
]==] [==[            const std::unique_ptr<Pair,FreePairs> acc(static_cast<Pair*>(std::calloc(512u*15,sizeof(Pair))));
            if(acc){
                const auto src=[&](u32 x,u32 y){return input.pixels+(source.top+y)*input.pitch+(source.left+x)*2;};
                // A caller may establish that all source samples outside a rectangle are
                // zero. Use it only for the independently verified wrapped dyadic plan.
                u32 sx0=0,sx1=1024,sy0=0,sy1=30;
                const bool bounded=plan.direct&&zero_outside&&source.left==0&&source.top==0&&
                    zero_outside->left>=0&&zero_outside->right>=zero_outside->left&&zero_outside->right<=1024&&
                    !(zero_outside->left&15)&&!(zero_outside->right&15)&&
                    zero_outside->top>=0&&zero_outside->bottom>=zero_outside->top;
                if(bounded){
                    sx0=u32(zero_outside->left);sx1=u32(zero_outside->right);
                    sy0=std::min(30u,u32(zero_outside->top));sy1=std::min(30u,u32(zero_outside->bottom));
                }
                if(plan.direct){
                    for(u32 y=sy0;y<sy1;++y){
                        const auto* row=src(0,y);
                        const u32 cy=y/2,oy=(cy+(y&1?1:14))%15;
                        auto* center=acc.get()+cy*512;
                        auto* adjacent=acc.get()+oy*512;
                        for(u32 x=sx0;x<sx1;x+=2){
                            if(!(x&15u)&&!(word(row+x*2)|word(row+x*2+4)|word(row+x*2+8)|word(row+x*2+12)|
                                          word(row+x*2+16)|word(row+x*2+20)|word(row+x*2+24)|word(row+x*2+28))){x+=14;continue;}
                            const u32 packed=word(row+x*2);
]==] s "${s}")
 string(REPLACE [==[                    const u32 product=((bits&0x7fffffu)|0x800000u)*15u;
                    return ((product>>(145u-(bits>>23)))+16u)>>5;
                };
                for(u32 y=0;y<15;++y){
                    auto* row=output.pixels+(dest.top+y)*output.pitch+dest.left*2;
                    for(u32 x=0;x<512;++x){
                        const auto* group=acc.get()+y*512+x;
                        const auto p=group[0];
                        if(!(p.rg|p.ba)){
                            // The original zero output is exact. Clear four
                            // consecutive zero destinations in one operation
                            // only when all eight packed lane words are zero.
                            if(!(x&3u)&&!(group[1].rg|group[1].ba|group[2].rg|group[2].ba|group[3].rg|group[3].ba)){
                                std::memset(row+x*2,0,8);x+=3;continue;
                            }
                            const u16 zero=0;std::memcpy(row+x*2,&zero,2);continue;
]==] [==[                    const u32 product=((bits&0x7fffffu)|0x800000u)*15u;
                    return ((product>>(145u-(bits>>23)))+16u)>>5;
                };
                // Each nonzero source contributes to its center and one adjacent
                // destination. Extend the rectangle by one destination and preserve
                // the wrapped edge on either axis; every other output is exact zero.
                const u32 dx0=sx0? sx0/2-1:0,dx1=std::min(512u,sx1/2+1);
                const u32 dy0=sy0>=2?sy0/2-1:0,dy1=std::min(15u,(sy1+1)/2+1);
                const bool empty=bounded&&(sx0==sx1||sy0==sy1);
                const bool wrapLeft=bounded&&sx1==1024&&dx0!=0,wrapRight=bounded&&sx0==0&&dx1!=512;
                const bool wrapTop=bounded&&sy1==30,wrapBottom=bounded&&sy0==0;
                for(u32 y=0;y<15;++y){
                    auto* row=output.pixels+(dest.top+y)*output.pitch+dest.left*2;
                    if(empty||(bounded&&(y<dy0||y>=dy1)&&!(y==0&&wrapTop)&&!(y==14&&wrapBottom))){std::memset(row,0,1024);continue;}
                    const auto writeSpan=[&](u32 begin,u32 end){
                    for(u32 x=begin;x<end;++x){
                        const auto* group=acc.get()+y*512+x;
                        const auto p=group[0];
                        if(!(p.rg|p.ba)){
                            // The original zero output is exact. Clear four
                            // consecutive zero destinations in one operation
                            // only when all eight packed lane words are zero.
                            if(!(x&3u)&&x+4<=end&&!(group[1].rg|group[1].ba|group[2].rg|group[2].ba|group[3].rg|group[3].ba)){
                                std::memset(row+x*2,0,8);x+=3;continue;
                            }
                            const u16 zero=0;std::memcpy(row+x*2,&zero,2);continue;
]==] s "${s}")
 string(REPLACE [==[                        const u32 a=((p.ba>>13)*15+128)>>8;
                        const u16 v=u16((a<<12)|(r<<8)|(g<<4)|b);
                        std::memcpy(row+x*2,&v,2);
                    }
                }
                return 0;
]==] [==[                        const u32 a=((p.ba>>13)*15+128)>>8;
                        const u16 v=u16((a<<12)|(r<<8)|(g<<4)|b);
                        std::memcpy(row+x*2,&v,2);
                    }};
                    if(dx0){
                        if(wrapLeft)writeSpan(0,1);
                        const u32 from=wrapLeft?1:0;
                        if(dx0>from)std::memset(row+from*2,0,(dx0-from)*2);
                    }
                    writeSpan(dx0,dx1);
                    if(dx1<512){
                        const u32 end=wrapRight?511:512;
                        if(dx1<end)std::memset(row+dx1*2,0,(end-dx1)*2);
                        if(wrapRight)writeSpan(511,512);
                    }
                }
                return 0;
]==] s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "b2e3a0a93876cc5965efc810c2db3df1444962364261c5d5cfe6fdd16badeeee")
  message(FATAL_ERROR "TH08 bounded filter postimage changed: TextureResample.cpp")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/TextureResample.hpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "8324fbbb8deb05dad38b566bc98fb1b74c32402219382cf5e58110c429ba845c")
  message(FATAL_ERROR "TH08 bounded filter preimage changed: TextureResample.hpp")
 endif()
 string(REPLACE [==[struct TextureResample {
    static bool valid(const PixelSurface&,const TextureRect&) noexcept;
    static i32 point(PixelSurface&,const TextureRect&,const PixelSurface&,const TextureRect&) noexcept;
    static i32 triangle(PixelSurface&,const TextureRect&,const PixelSurface&,const TextureRect&,
                        bool wrap_x=true,bool wrap_y=true,bool dither=false) noexcept;
};
}
]==] [==[struct TextureResample {
    static bool valid(const PixelSurface&,const TextureRect&) noexcept;
    static i32 point(PixelSurface&,const TextureRect&,const PixelSurface&,const TextureRect&) noexcept;
    // Optional bound promises zero source texels outside its rectangle (absolute source coordinates).
    static i32 triangle(PixelSurface&,const TextureRect&,const PixelSurface&,const TextureRect&,
                        bool wrap_x=true,bool wrap_y=true,bool dither=false,const TextureRect* zero_outside=nullptr) noexcept;
};
}
]==] s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "650b91d0d6e991185e89c3cc85f442890585320c0b646536b0e3ef059aab354c")
  message(FATAL_ERROR "TH08 bounded filter postimage changed: TextureResample.hpp")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
cmake_language(DEFER CALL th08_dialogue_bounded_filter)
