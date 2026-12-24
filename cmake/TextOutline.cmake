function(th08_configure_fused_outline)
    set(f "${game}")
    file(READ "${f}/JapaneseFonts.hpp" h)
    file(READ "${f}/JapaneseFonts.cpp" s)
    file(READ "${f}/TextRaster.cpp" t)
    set(k "    bool draw(const JapaneseFont&,PixelSurface&,i32 x,i32 y,u32 color,const u8* text,u32 size) const;")
    string(FIND "${h}" "${k}" at)
    if(at LESS 0)
        message(FATAL_ERROR "Missing JapaneseFonts header draw declaration")
    endif()
    string(REPLACE "${k}" "${k}\n    bool draw_clear_outline(const JapaneseFont&, PixelSurface&, i32 x, i32 y, i32 shift, const u8* text, u32 size) const;" h "${h}")
    set(k "bool JapaneseFonts::draw(const JapaneseFont& font,PixelSurface& image,i32 x,i32 y,u32 color,const u8* text,u32 size) const {")
    string(FIND "${s}" "${k}" at)
    if(at LESS 0)
        message(FATAL_ERROR "Missing JapaneseFonts draw implementation")
    endif()
    set(method [=[
bool JapaneseFonts::draw_clear_outline(const JapaneseFont& font, PixelSurface& image, i32 x,
                                      i32 y, i32 shift, const u8* text, u32 size) const {
    // Internal TextRaster entry point: the scratch image has zero RGB before
    // its four black outline passes. Each covered pixel only clears alpha;
    // repeating this operation or changing the order cannot change it.
    const auto fallback=[&] {
        return draw(font,image,x+shift,y,0,text,size)&&draw(font,image,x-shift,y,0,text,size)&&
               draw(font,image,x,y-shift,0,text,size)&&draw(font,image,x,y+shift,0,text,size);
    };
    if(!text || !encoding.loaded() || blend.size()!=131072 || image.format!=25 ||
       image.width>16384 || image.height>16384 || image.pitch>65536 ||
       !TextureResample::valid(image,{0,0,i32(image.width),i32(image.height)})) return fallback();
    for(unsigned a=1;a<16;++a)
        if(black_blend[a*32]!=0) return fallback();
    const i32 pitch=i32(image.pitch);
    const i32 hdelta=shift*2, vdelta=shift*pitch;
    const auto* cursor=text;
    const auto* end=text+size;
    while(cursor<end){
        auto* glyph=font.find(encoding.next(cursor,end));
        if(!glyph)glyph=font.find(0x30fb);
        if(!glyph)return false;
        if(!glyph->width || !glyph->height){x=wrapping_add(x,glyph->advance);continue;}
        const auto* src=font.coverage(*glyph);
        const i64 gx=i64(x)+glyph->left, gy=i64(y)+glyph->top;
        if(gx>=shift && gy>=shift && gx+glyph->width+shift<=image.width &&
           gy+glyph->height+shift<=image.height){
            auto* row=image.pixels+u32(gy)*image.pitch+u32(gx)*2;
            for(unsigned j=0;j<glyph->height;++j,row+=pitch)
                for(unsigned i=0;i<glyph->width;++i,++src){
                    if(!*src)continue;
                    auto* p=row+i*2;
                    const u16 zero=0;
                    std::memcpy(p-hdelta,&zero,2);
                    std::memcpy(p+hdelta,&zero,2);
                    std::memcpy(p-vdelta,&zero,2);
                    std::memcpy(p+vdelta,&zero,2);
                }
        }else{
            const auto clear=[&](i64 px,i64 py){
                if(px>=0&&px<image.width&&py>=0&&py<image.height){
                    const u16 zero=0;
                    std::memcpy(image.pixels+u32(py)*image.pitch+u32(px)*2,&zero,2);
                }
            };
            for(unsigned j=0;j<glyph->height;++j)
                for(unsigned i=0;i<glyph->width;++i,++src)if(*src){
                    clear(gx+i-shift,gy+j);clear(gx+i+shift,gy+j);
                    clear(gx+i,gy+j-shift);clear(gx+i,gy+j+shift);
                }
        }
        x=wrapping_add(x,glyph->advance);
    }
    return true;
}
]=])
    string(REPLACE "${k}" "${method}\n${k}" s "${s}")
    set(k [=[    if(!fonts.draw(*font,buffer,center+shift,2,0,text,size)||!fonts.draw(*font,buffer,center-shift,2,0,text,size)||
       !fonts.draw(*font,buffer,center,2-shift,0,text,size)||!fonts.draw(*font,buffer,center,2+shift,0,text,size)||
       !fonts.draw(*font,buffer,center,2,color,text,size))return false;]=])
    string(FIND "${t}" "${k}" at)
    if(at LESS 0)
        message(FATAL_ERROR "Missing outline raster call sites")
    endif()
    string(REPLACE "${k}" [=[    if(!fonts.draw_clear_outline(*font,buffer,center,2,shift,text,size)||
       !fonts.draw(*font,buffer,center,2,color,text,size))return false;]=] t "${t}")
    file(CONFIGURE OUTPUT "${f}/JapaneseFonts.hpp" CONTENT "${h}" @ONLY)
    file(CONFIGURE OUTPUT "${f}/JapaneseFonts.cpp" CONTENT "${s}" @ONLY)
    set(anchor "        for (u32 i=0;i<u32(area);i+=2) {")
    string(FIND "${t}" "${anchor}" pos)
    if(pos LESS 0)
        message(FATAL_ERROR "Missing 1555 alpha inversion loop")
    endif()
    string(REPLACE "${anchor}" [=[        for (u32 i=0;i<u32(area);i+=2) {
            // If all four source texels currently have alpha, inversion
            // discards all their channels. Preserve individual shade offsets
            // for every mixed block and never read outside the validated area.
            if (!(i&7u) && i+8u<=u32(area)) {
                u32 a,b;
                std::memcpy(&a,region+i,4);
                std::memcpy(&b,region+i+4,4);
                constexpr u32 alpha_mask=0x80008000u;
                if ((a&b&alpha_mask)==alpha_mask) {
                    std::memset(region+i,0,8);
                    i+=6;
                    continue;
                }
            }]=] t "${t}")
    file(CONFIGURE OUTPUT "${f}/TextRaster.cpp" CONTENT "${t}" @ONLY)
endfunction()
th08_configure_fused_outline()

# Fully transparent glyphs can overwrite the row without rasterizing it.
function(th08_configure_exact_blank_glyph)
    set(dir "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game")
    set(h "${dir}/JapaneseFonts.hpp")
    file(READ "${h}" hs)
    if(NOT hs MATCHES "blank_single_space")
        set(k "    bool load_blend(const u8*,u32);")
        string(FIND "${hs}" "${k}" i)
        if(i LESS 0)
            message(FATAL_ERROR "Japanese font readiness API missing")
        endif()
        string(REPLACE "${k}" [=[    bool load_blend(const u8*,u32);
    bool blank_single_space(const JapaneseFont& font,const u8* text) const {
        if(!encoding.loaded()||blend.size()!=131072)return false;
        const auto* cursor=text;
        const auto* glyph=font.find(encoding.next(cursor,text+1));
        // Missing/printing fallback glyph always goes through original path.
        return cursor==text+1 && glyph && (!glyph->width || !glyph->height);
    }]=] hs "${hs}")
        file(CONFIGURE OUTPUT "${h}" CONTENT "${hs}" @ONLY)
    endif()
    set(p "${dir}/TextRaster.cpp")
    file(READ "${p}" s)
    if(s MATCHES "proven blank glyph")
        return()
    endif()
    string(PREPEND s "#include <cstring>\n#include \"Arithmetic.hpp\"\n")
    set(k "    if(!scratch.create(1024,64,25))return false;")
    string(FIND "${s}" "${k}" at)
    if(at LESS 0)
        message(FATAL_ERROR "TextRaster scratch anchor missing")
    endif()
    string(REPLACE "${k}" [=[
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
    if(!scratch.create(1024,64,25))return false;]=] s "${s}")
    file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_configure_exact_blank_glyph()

function(th08_configure_packed_text_scratch)
    set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/TextRaster.cpp")
    file(READ "${p}" s)
    if(s MATCHES "packed_text_scratch")
        return()
    endif()
    set(k [=[    if(!scratch.create(1024,64,25))return false;
    auto buffer=scratch.surface();const i32 shade_width=bold?sprite_width*2:1024,shade_height=font_height*2+6;
    const auto shade_bytes=std::size_t(shade_width)*shade_height*2;
    if(shade_bytes>scratch.pixels.size())return false;
    for(std::size_t alpha_byte=1;alpha_byte<shade_bytes;alpha_byte+=2)
        scratch.pixels[alpha_byte]=0x80;]=])
    string(FIND "${s}" "${k}" i)
    if(i LESS 0)
        message(FATAL_ERROR "Text scratch initialization anchor moved")
    endif()
    string(REPLACE "${k}" [=[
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
    std::memset(raw+shade_bytes,0,scratch_size-shade_bytes);]=] s "${s}")
    set(k [=[            // If all four source texels currently have alpha, inversion
            // discards all their channels. Preserve individual shade offsets
            // for every mixed block and never read outside the validated area.
            if (!(i&7u) && i+8u<=u32(area)) {
                u32 a,b;
                std::memcpy(&a,region+i,4);
                std::memcpy(&b,region+i+4,4);
                constexpr u32 alpha_mask=0x80008000u;
                if ((a&b&alpha_mask)==alpha_mask) {
                    std::memset(region+i,0,8);
                    i+=6;
                    continue;
                }
            }]=])
    string(FIND "${s}" "${k}" i)
    if(i LESS 0)
        message(FATAL_ERROR "Packed alpha skip anchor moved")
    endif()
    string(REPLACE "${k}" [=[            // Opaque texels always invert to transparent black. Accumulate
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
            }]=] s "${s}")
    file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_configure_packed_text_scratch()

# Clip colored glyphs once before walking their bounded rows.
function(th08_colored_glyph_rows)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/JapaneseFonts.cpp")
 file(READ "${p}" s)
 set(k [=[        for(u32 j=0;j<glyph->height;++j)
{const i64 row=i64(y)+glyph->top+j;if(row<0||row>=image.height)continue;
            for(u32 i=0;i<glyph->width;++i){const i64 column=i64(x)+glyph->left+i;const u32 index=coverage[j*glyph->width+i];if(!index||column<0||column>=image.width)continue;
                auto* p=image.pixels+row*image.pitch+column*2;const u32 before=short_word(p),base=index*8192;
                const u16 value=(blend[base+((before>>10)&31)*256+red]<<10)|(blend[base+((before>>5)&31)*256+green]<<5)|blend[base+(before&31)*256+blue];
                p[0]=u8(value);p[1]=u8(value>>8);
            }
        }]=])
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Colored glyph raster anchor changed")
 endif()
 string(REPLACE "${k}" [=[        if(image.width<=16384&&image.height<=16384&&image.pitch<=65536){
            // Same clipping and glyph visit order as the original inner
            // loop, but clip the rectangle once and use bounded row offsets.
            const i64 ox=i64(x)+glyph->left,oy=i64(y)+glyph->top;
            const i64 x0=std::max<i64>(0,-ox),x1=std::min<i64>(glyph->width,i64(image.width)-ox);
            const i64 y0=std::max<i64>(0,-oy),y1=std::min<i64>(glyph->height,i64(image.height)-oy);
            if(x0<x1&&y0<y1){
                auto* row=image.pixels+u32(oy+y0)*image.pitch+u32(ox+x0)*2u;
                const auto* cover=coverage+u32(y0)*glyph->width+u32(x0);
                const u32 count=u32(x1-x0);
                for(u32 j=0;j<u32(y1-y0);++j){
                    auto* dest=row+j*image.pitch;const auto* src=cover+j*glyph->width;
                    for(u32 i=0;i<count;++i){
                        const u32 index=src[i];if(!index)continue;
                        auto* p=dest+i*2u;const u32 before=short_word(p),base=index*8192;
                        const u16 value=(blend[base+((before>>10)&31)*256+red]<<10)|(blend[base+((before>>5)&31)*256+green]<<5)|blend[base+(before&31)*256+blue];
                        p[0]=u8(value);p[1]=u8(value>>8);
                    }
                }
            }
        }else{
            for(u32 j=0;j<glyph->height;++j)
{const i64 row=i64(y)+glyph->top+j;if(row<0||row>=image.height)continue;
                for(u32 i=0;i<glyph->width;++i){const i64 column=i64(x)+glyph->left+i;const u32 index=coverage[j*glyph->width+i];if(!index||column<0||column>=image.width)continue;
                    auto* p=image.pixels+row*image.pitch+column*2;const u32 before=short_word(p),base=index*8192;
                    const u16 value=(blend[base+((before>>10)&31)*256+red]<<10)|(blend[base+((before>>5)&31)*256+green]<<5)|blend[base+(before&31)*256+blue];
                    p[0]=u8(value);p[1]=u8(value>>8);
                }
            }
        }]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_colored_glyph_rows()
