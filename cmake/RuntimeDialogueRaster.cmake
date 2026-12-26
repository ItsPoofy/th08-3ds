# Original glyph bounds restrict transparent scratch shading without changing bytes.
function(th08_dialogue_bounded_invert)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/TextRaster.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "e91e9c60a43a4833c67ad4ed4514fa8d926621c2152d178bbe56b08b95e10f47")
  message(FATAL_ERROR "Dialogue bounded invert preimage changed")
 endif()
 string(REPLACE [=[#include <cstring>
#include "Arithmetic.hpp"
#include "TextRaster.hpp"
namespace th08 {
bool TextRasterBuffer::create(i32 w,i32 h,u32 fmt){
    const auto description=TexturePixels::describe(fmt);
    if(w<=0||h<=0||w>16384||h>16384||fmt<21||fmt>26||!description.bytes)return false;
    const u32 row=(u32(w)*description.bytes+3)&~3u;if(u64(row)*(u32(h)+1)>256*1024*1024)return false;
    width=w;height=h;format=fmt;pitch=row;pixels.assign(u64(pitch)*(height+1),0);return true;
}
bool TextRasterBuffer::invert_alpha(i32 x,i32 y,i32 sprite_width,i32 font_height,bool soft){
    (void)x;const i64 area=i64(sprite_width)*font_height*2,offset=i64(y)*sprite_width*2;
    if(area<0||offset<0||u64(offset+area)>pixels.size())return false;
    auto* region=pixels.data()+offset;
    if(format==21){for(i64 i=3;i<area;i+=4)region[i]^=255;return true;}
    if(format==26){for(i64 i=1;i<area;i+=2)region[i]^=240;return true;}
    if(format!=25)return false;
    if (area>0 && area<=262144) {
        // All channel products fit u32 and are nonnegative here. Two
        // truncating divisions equal one by their positive product.
        struct Quotient {
            u32 scale,divisor;
            explicit Quotient(u32 d):scale(u32(((u64(1)<<32)+d-1)/d)),divisor(d){}
            u32 apply(u32 n) const {
                const u32 approximate=u32((u64(n)*scale)>>32);
                return approximate-u32(approximate*divisor>n);
            }
        };
        const Quotient by_two(u32(area)*2u),by_three(u32(area)*3u),by_four(u32(area)*4u);
        for (u32 i=0;i<u32(area);i+=2) {
            // Opaque texels always invert to transparent black. Accumulate
            // adjacent aligned blocks into one clearing operation; mixed texels
            // still follow the exact original per-pixel shade calculation.
            constexpr u32 alpha_mask=0x80008000u;
            const auto opaque32=[&](u32 at){
                u32 a,b,c,d,e,f,g,h;
                std::memcpy(&a,region+at,4);std::memcpy(&b,region+at+4,4);
                std::memcpy(&c,region+at+8,4);std::memcpy(&d,region+at+12,4);
                std::memcpy(&e,region+at+16,4);std::memcpy(&f,region+at+20,4);
                std::memcpy(&g,region+at+24,4);std::memcpy(&h,region+at+28,4);
                return ((a&b&c&d&e&f&g&h)&alpha_mask)==alpha_mask;
            };
            if (!(i&31u) && i+32u<=u32(area) && opaque32(i)){
                u32 end=i+32;
                while(end+32u<=u32(area)&&opaque32(end))end+=32;
                std::memset(region+i,0,end-i);
                i=end-2;
                continue;
            }
            if (!(i&7u) && i+8u<=u32(area)) {
                u32 a,b;std::memcpy(&a,region+i,4);std::memcpy(&b,region+i+4,4);
                if ((a&b&alpha_mask)==alpha_mask) {
                    std::memset(region+i,0,8);
                    i+=6;
                    continue;
                }
            }
            u16 pixel;std::memcpy(&pixel,region+i,2);
            pixel^=0x8000u;
            if (!(pixel&0x8000u)) {region[i]=region[i+1]=0;continue;}
            u32 r=(pixel>>10)&31,g=(pixel>>5)&31,b=pixel&31;
            const bool red=r>=b;
            const auto& q=soft?by_four:red?by_three:by_two;
            const u32 base=(!soft&&red)?i*2u:i;
            if (red) r-=q.apply(r*base);
            else b-=q.apply(b*base);
            g-=q.apply(g*base);
            pixel=u16(0x8000u|(r<<10)|(g<<5)|b);
            std::memcpy(region+i,&pixel,2);
        }
        return true;
    }

    for(i32 i=0;i<area;i+=2){u16 pixel;std::memcpy(&pixel,region+i,2);pixel^=0x8000;
        if(!(pixel&0x8000)){region[i]=region[i+1]=0;continue;}
        i32 r=(pixel>>10)&31,g=(pixel>>5)&31,b=pixel&31;
        const i32 multiplier=!soft&&r>=b?2:1,divisor=soft?4:r>=b?3:2;
        const auto shade=[&](i32 n){return n-i32(u32(n)*u32(i)*u32(multiplier))/i32(area)/divisor;};
        if(r>=b)r=shade(r);else b=shade(b);g=shade(g);
        pixel=0x8000|((r>=32?31:r)&31)<<10|((g>=32?31:g)&31)<<5|((b>=32?31:b)&31);std::memcpy(region+i,&pixel,2);
    }
    return true;
}
bool TextRaster::render(PixelSurface& output,i32 x,i32 y,i32 sprite_width,i32 sprite_height,i32 font_height,i32 font_width,u32 color,u32 outline,const u8* text,u32 size,bool bold){
    (void)sprite_height;if(font_height<=0||font_height>32||font_width<=0||sprite_width<=0||sprite_width>1024||x<-16384||x>16384)return false;
    const auto* font=fonts.find(font_height*2-(bold?2:0),bold?600:400);if(!font)return false;
    // At exactly this 1024-wide scratch extent, both inversions cover every
    // sampled texel, returning it to zero when the proven blank glyph draws
    // nothing. Triangle weights then leave +0 and A4R4G4B4 writes exact zero.
    if(bold && sprite_width==512 && font_height<=29 && font_width<=64 &&
       output.format==26 && text && size==1 && text[0]==0x20 &&
       y>=0 && y<=16384 && single_precision_nearest() &&
       TextureResample::valid(output,{0,y,sprite_width,y+font_width}) &&
       fonts.blank_single_space(*font,text)){
        for(i32 row=0;row<font_width;++row)
            std::memset(output.pixels+u32(y+row)*output.pitch,0,1024);
        return true;
    }
    // packed_text_scratch: write the original background bytes exactly once.
    // Fixed create(1024,64,25) dimensions and format; remaining bytes are
    // zero even if an older row touched the same scratch allocation.
    constexpr std::size_t scratch_pitch=2048,scratch_size=scratch_pitch*65;
    scratch.width=1024;scratch.height=64;scratch.format=25;scratch.pitch=scratch_pitch;
    scratch.pixels.resize(scratch_size);
    auto buffer=scratch.surface();const i32 shade_width=bold?sprite_width*2:1024,shade_height=font_height*2+6;
    const auto shade_bytes=std::size_t(shade_width)*shade_height*2;
    auto* raw=scratch.pixels.data();
    if(shade_bytes>scratch_size){std::memset(raw,0,scratch_size);return false;}
    const u32 initial[4]{0x80008000u,0x80008000u,0x80008000u,0x80008000u};
    std::size_t at=0;
    for(;at+sizeof(initial)<=shade_bytes;at+=sizeof(initial))
        std::memcpy(raw+at,initial,sizeof(initial));
    for(;at<shade_bytes;at+=2){raw[at]=0;raw[at+1]=0x80;}
    std::memset(raw+shade_bytes,0,scratch_size-shade_bytes);

    const i32 center=x*2+2,shift=outline==0xffffffff?1:2;
    if(!fonts.draw_clear_outline(*font,buffer,center,2,shift,text,size)||
       !fonts.draw(*font,buffer,center,2,color,text,size))return false;
    if(!scratch.invert_alpha(0,0,shade_width,shade_height,outline==0xffffffff))return false;
    const i32 source_width=sprite_width*2>1024?1024:sprite_width*2;
    return TextureResample::triangle(output,{0,y,sprite_width,y+font_width},buffer,{0,0,source_width,font_height*2})==0;
}
}
]=] [=[#include <cstring>
#include <algorithm>
#include "Arithmetic.hpp"
#include "TextRaster.hpp"
namespace th08 {
bool TextRasterBuffer::create(i32 w,i32 h,u32 fmt){
    const auto description=TexturePixels::describe(fmt);
    if(w<=0||h<=0||w>16384||h>16384||fmt<21||fmt>26||!description.bytes)return false;
    const u32 row=(u32(w)*description.bytes+3)&~3u;if(u64(row)*(u32(h)+1)>256*1024*1024)return false;
    width=w;height=h;format=fmt;pitch=row;pixels.assign(u64(pitch)*(height+1),0);return true;
}
static bool invert_alpha_impl(TextRasterBuffer& buffer,i32 x,i32 y,i32 sprite_width,i32 font_height,bool soft,const TextureRect* clip){
    auto& pixels=buffer.pixels;const auto format=buffer.format;
    (void)x;const i64 area=i64(sprite_width)*font_height*2,offset=i64(y)*sprite_width*2;
    if(area<0||offset<0||u64(offset+area)>pixels.size())return false;
    auto* region=pixels.data()+offset;
    if(format==21){for(i64 i=3;i<area;i+=4)region[i]^=255;return true;}
    if(format==26){for(i64 i=1;i<area;i+=2)region[i]^=240;return true;}
    if(format!=25)return false;
    if (area>0 && area<=262144) {
        // All channel products fit u32 and are nonnegative here. Two
        // truncating divisions equal one by their positive product.
        struct Quotient {
            u32 scale,divisor;
            explicit Quotient(u32 d):scale(u32(((u64(1)<<32)+d-1)/d)),divisor(d){}
            u32 apply(u32 n) const {
                const u32 approximate=u32((u64(n)*scale)>>32);
                return approximate-u32(approximate*divisor>n);
            }
        };
        const Quotient by_two(u32(area)*2u),by_three(u32(area)*3u),by_four(u32(area)*4u);
        const auto shadeSpan=[&](u32 begin,u32 limit){
        for (u32 i=begin;i<limit;i+=2) {
            // Opaque texels always invert to transparent black. Accumulate
            // adjacent aligned blocks into one clearing operation; mixed texels
            // still follow the exact original per-pixel shade calculation.
            constexpr u32 alpha_mask=0x80008000u;
            const auto opaque32=[&](u32 at){
                u32 a,b,c,d,e,f,g,h;
                std::memcpy(&a,region+at,4);std::memcpy(&b,region+at+4,4);
                std::memcpy(&c,region+at+8,4);std::memcpy(&d,region+at+12,4);
                std::memcpy(&e,region+at+16,4);std::memcpy(&f,region+at+20,4);
                std::memcpy(&g,region+at+24,4);std::memcpy(&h,region+at+28,4);
                return ((a&b&c&d&e&f&g&h)&alpha_mask)==alpha_mask;
            };
            if (!(i&31u) && i+32u<=limit && opaque32(i)){
                u32 end=i+32;
                while(end+32u<=limit&&opaque32(end))end+=32;
                std::memset(region+i,0,end-i);
                i=end-2;
                continue;
            }
            if (!(i&7u) && i+8u<=limit) {
                u32 a,b;std::memcpy(&a,region+i,4);std::memcpy(&b,region+i+4,4);
                if ((a&b&alpha_mask)==alpha_mask) {
                    std::memset(region+i,0,8);
                    i+=6;
                    continue;
                }
            }
            u16 pixel;std::memcpy(&pixel,region+i,2);
            pixel^=0x8000u;
            if (!(pixel&0x8000u)) {region[i]=region[i+1]=0;continue;}
            u32 r=(pixel>>10)&31,g=(pixel>>5)&31,b=pixel&31;
            const bool red=r>=b;
            const auto& q=soft?by_four:red?by_three:by_two;
            const u32 base=(!soft&&red)?i*2u:i;
            if (red) r-=q.apply(r*base);
            else b-=q.apply(b*base);
            g-=q.apply(g*base);
            pixel=u16(0x8000u|(r<<10)|(g<<5)|b);
            std::memcpy(region+i,&pixel,2);
        }};
        if(clip){
            // All texels outside the conservative glyph rectangle still have
            // their initial opaque-black value; the original inversion clears
            // them. Keep the shade index relative to the full original area.
            const u32 stride=u32(sprite_width)*2u;
            const u32 top=u32(clip->top)*stride,bottom=u32(clip->bottom)*stride;
            const u32 l=u32(clip->left)*2u,r=u32(clip->right)*2u;
            std::memset(region,0,top);
            for(u32 row=top;row<bottom;row+=stride){
                if(l)std::memset(region+row,0,l);
                shadeSpan(row+l,row+r);
                if(r<stride)std::memset(region+row+r,0,stride-r);
            }
            std::memset(region+bottom,0,u32(area)-bottom);
        }else shadeSpan(0,u32(area));
        return true;
    }

    for(i32 i=0;i<area;i+=2){u16 pixel;std::memcpy(&pixel,region+i,2);pixel^=0x8000;
        if(!(pixel&0x8000)){region[i]=region[i+1]=0;continue;}
        i32 r=(pixel>>10)&31,g=(pixel>>5)&31,b=pixel&31;
        const i32 multiplier=!soft&&r>=b?2:1,divisor=soft?4:r>=b?3:2;
        const auto shade=[&](i32 n){return n-i32(u32(n)*u32(i)*u32(multiplier))/i32(area)/divisor;};
        if(r>=b)r=shade(r);else b=shade(b);g=shade(g);
        pixel=0x8000|((r>=32?31:r)&31)<<10|((g>=32?31:g)&31)<<5|((b>=32?31:b)&31);std::memcpy(region+i,&pixel,2);
    }
    return true;
}
bool TextRasterBuffer::invert_alpha(i32 x,i32 y,i32 sprite_width,i32 font_height,bool soft){
    return invert_alpha_impl(*this,x,y,sprite_width,font_height,soft,nullptr);
}
static bool glyph_bounds(const JapaneseFonts& fonts,const JapaneseFont& font,const u8* text,u32 size,i32 x,i32 y,i32 shift,i32 rows,TextureRect& box){
    if(!text||!fonts.encoding.loaded())return false;
    i64 left=1024,right=0,top=rows,bottom=0;
    auto* cursor=text;const auto* end=text+size;
    while(cursor<end){
        auto* glyph=font.find(fonts.encoding.next(cursor,end));
        if(!glyph)glyph=font.find(0x30fb);
        if(!glyph)return false;
        if(glyph->width&&glyph->height){
            const i64 gx=i64(x)+glyph->left,gy=i64(y)+glyph->top;
            left=std::min(left,gx-shift);right=std::max(right,gx+glyph->width+shift);
            top=std::min(top,gy-shift);bottom=std::max(bottom,gy+glyph->height+shift);
        }
        x=wrapping_add(x,glyph->advance);
    }
    left=std::clamp<i64>(left,0,1024);right=std::clamp<i64>(right,0,1024);
    top=std::clamp<i64>(top,0,rows);bottom=std::clamp<i64>(bottom,0,rows);
    if(left>=right||top>=bottom){box={0,0,0,0};return true;}
    box={i32(left)&~15,i32(top),(i32(right)+15)&~15,i32(bottom)};
    return true;
}
bool TextRaster::render(PixelSurface& output,i32 x,i32 y,i32 sprite_width,i32 sprite_height,i32 font_height,i32 font_width,u32 color,u32 outline,const u8* text,u32 size,bool bold){
    (void)sprite_height;if(font_height<=0||font_height>32||font_width<=0||sprite_width<=0||sprite_width>1024||x<-16384||x>16384)return false;
    const auto* font=fonts.find(font_height*2-(bold?2:0),bold?600:400);if(!font)return false;
    // At exactly this 1024-wide scratch extent, both inversions cover every
    // sampled texel, returning it to zero when the proven blank glyph draws
    // nothing. Triangle weights then leave +0 and A4R4G4B4 writes exact zero.
    if(bold && sprite_width==512 && font_height<=29 && font_width<=64 &&
       output.format==26 && text && size==1 && text[0]==0x20 &&
       y>=0 && y<=16384 && single_precision_nearest() &&
       TextureResample::valid(output,{0,y,sprite_width,y+font_width}) &&
       fonts.blank_single_space(*font,text)){
        for(i32 row=0;row<font_width;++row)
            std::memset(output.pixels+u32(y+row)*output.pitch,0,1024);
        return true;
    }
    // packed_text_scratch: write the original background bytes exactly once.
    // Fixed create(1024,64,25) dimensions and format; remaining bytes are
    // zero even if an older row touched the same scratch allocation.
    constexpr std::size_t scratch_pitch=2048,scratch_size=scratch_pitch*65;
    scratch.width=1024;scratch.height=64;scratch.format=25;scratch.pitch=scratch_pitch;
    scratch.pixels.resize(scratch_size);
    auto buffer=scratch.surface();const i32 shade_width=bold?sprite_width*2:1024,shade_height=font_height*2+6;
    const auto shade_bytes=std::size_t(shade_width)*shade_height*2;
    auto* raw=scratch.pixels.data();
    if(shade_bytes>scratch_size){std::memset(raw,0,scratch_size);return false;}
    const u32 initial[4]{0x80008000u,0x80008000u,0x80008000u,0x80008000u};
    std::size_t at=0;
    for(;at+sizeof(initial)<=shade_bytes;at+=sizeof(initial))
        std::memcpy(raw+at,initial,sizeof(initial));
    for(;at<shade_bytes;at+=2){raw[at]=0;raw[at+1]=0x80;}
    std::memset(raw+shade_bytes,0,scratch_size-shade_bytes);

    const i32 center=x*2+2,shift=outline==0xffffffff?1:2;
    if(!fonts.draw_clear_outline(*font,buffer,center,2,shift,text,size)||
       !fonts.draw(*font,buffer,center,2,color,text,size))return false;
    TextureRect clip{};
    if(bold&&sprite_width==512&&shade_height<=65&&glyph_bounds(fonts,*font,text,size,center,2,shift,shade_height,clip)){
        if(!invert_alpha_impl(scratch,0,0,shade_width,shade_height,outline==0xffffffff,&clip))return false;
    }else if(!scratch.invert_alpha(0,0,shade_width,shade_height,outline==0xffffffff))return false;
    const i32 source_width=sprite_width*2>1024?1024:sprite_width*2;
    return TextureResample::triangle(output,{0,y,sprite_width,y+font_width},buffer,{0,0,source_width,font_height*2})==0;
}
}
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_dialogue_bounded_invert()
