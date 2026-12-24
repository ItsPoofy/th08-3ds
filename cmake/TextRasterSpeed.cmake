# Keep the source font and original blend table. Clip the common black
# outline by row and use compact samples from the same table.
set(dir "${game}")
    set(p "${dir}/JapaneseFonts.hpp")
    file(READ "${p}" s)
    string(PREPEND s "#include <array>\n")
    set(anchor "    std::vector<u8> blend;")
    string(FIND "${s}" "${anchor}" at)
    if(at LESS 0)
        message(FATAL_ERROR "JapaneseFonts blend member missing")
    endif()
    string(REPLACE "${anchor}" "${anchor}\n    std::array<u8,16*32> black_blend{};" s "${s}")
    file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)

    set(p "${dir}/JapaneseFonts.cpp")
    file(READ "${p}" s)
    set(anchor "blend.assign(data,data+size);return true;")
    string(FIND "${s}" "${anchor}" at)
    if(at LESS 0)
        message(FATAL_ERROR "JapaneseFonts load_blend anchor missing")
    endif()
    string(REPLACE "${anchor}" [=[
blend.assign(data,data+size);
    for(u32 i=0;i<black_blend.size();++i)black_blend[i]=blend[i*256u];
    return true;
]=] s "${s}")
    set(anchor "        for(u32 j=0;j<glyph->height;++j)")
    string(FIND "${s}" "${anchor}" at)
    if(at LESS 0)
        message(FATAL_ERROR "JapaneseFonts draw loop anchor missing")
    endif()
    string(REPLACE "${anchor}" [=[
        if((color&0xffffffu)==0 && image.width<=16384 && image.height<=16384 && image.pitch<=65536){
            const i64 ox=i64(x)+glyph->left,oy=i64(y)+glyph->top;
            const auto x0=std::max<i64>(0,-ox),x1=std::min<i64>(glyph->width,i64(image.width)-ox);
            const auto y0=std::max<i64>(0,-oy),y1=std::min<i64>(glyph->height,i64(image.height)-oy);
            if(x0<x1 && y0<y1){
                const u32 count=u32(x1-x0),rowBytes=image.pitch,width=glyph->width;
                auto* row=image.pixels+u32(oy+y0)*rowBytes+u32(ox+x0)*2u;
                const auto* cover=coverage+u32(y0)*width+u32(x0);
                for(u32 j=0;j<u32(y1-y0);++j){
                    auto* dest=row+j*rowBytes;
                    const auto* src=cover+j*width;
                    for(u32 i=0;i<count;++i){
                        const u32 alpha=src[i];
                        if(!alpha)continue;
                        auto* p=dest+i*2u;
                        const u32 before=short_word(p);
                        const auto* lookup=black_blend.data()+alpha*32u;
                        const u16 value=(lookup[(before>>10)&31u]<<10)|
                            (lookup[(before>>5)&31u]<<5)|lookup[before&31u];
                        p[0]=u8(value);p[1]=u8(value>>8);
                    }
                }
            }
            x=wrapping_add(x,glyph->advance);
            continue;
        }
        for(u32 j=0;j<glyph->height;++j)
]=] s "${s}")
    file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)

set(p "${game}/TextRaster.cpp")
    file(READ "${p}" s)
    set(anchor "    if(format!=25)return false;")
    string(FIND "${s}" "${anchor}" at)
    if(at LESS 0)
        message(FATAL_ERROR "Text format anchor missing")
    endif()
    string(REPLACE "${anchor}" [=[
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
]=] s "${s}")
    file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
