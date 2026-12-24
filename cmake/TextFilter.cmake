
option(TH08_NATIVE_TEXT_FILTER "Use exact single-precision text filter coefficients" ON)
if(NOT TH08_NATIVE_TEXT_FILTER)
    return()
endif()
set(coefficient_file "${portable}/th08_web/cpp/game/TriangleCoefficients.cpp")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${coefficient_file}" "${CMAKE_CURRENT_SOURCE_DIR}/src/StageDrawNumber.inc")
configure_file("${CMAKE_CURRENT_SOURCE_DIR}/src/StageDrawNumber.inc" "${game}/StageDrawNumber.inc" COPYONLY)
file(READ "${coefficient_file}" coefficient_original)
string(REPLACE "namespace th08 {" "namespace th08 {\nnamespace  { u8* native_filter(u32,u32,bool) noexcept; }" coefficient_original "${coefficient_original}")
string(REPLACE "destination_size,bool wrap) noexcept {" "destination_size,bool wrap) noexcept {\n    if(single_precision_nearest())return native_filter(source_size,destination_size,wrap);" coefficient_exact "${coefficient_original}")

# In this kernel sizes are <=65536 and the float intermediates remain in range.
# Native VFP computes the same ordered single-precision operations. Keep x87
# emulation for other precisions and rounding modes.
file(READ "${coefficient_file}" coefficient_native)
string(REPLACE "namespace th08 {" "namespace th08 {\n#include \"StageDrawNumber.inc\"\nnamespace {" coefficient_native "${coefficient_native}")
string(REPLACE "Extended integer(" "Extended native_integer(" coefficient_native "${coefficient_native}")
string(REGEX REPLACE "([^a-zA-Z_])integer\\(" "\\1native_integer(" coefficient_native "${coefficient_native}")
string(REPLACE "Extended" "StageDrawNumber" coefficient_native "${coefficient_native}")
string(REPLACE "number(" "draw_number(" coefficient_native "${coefficient_native}")
string(REPLACE "TriangleCoefficients::create" "native_filter" coefficient_native "${coefficient_native}")
# Skip the duplicate includes and isolate the native implementation in the
# anonymous namespace introduced above.
string(FIND "${coefficient_native}" "namespace th08 {" coefficient_beg)
string(SUBSTRING "${coefficient_native}" ${coefficient_beg} -1 coefficient_native)
file(CONFIGURE OUTPUT "${game}/TriangleCoefficients.cpp" CONTENT "${coefficient_exact}\n${coefficient_native}\n}" @ONLY)


# TH08 text starts with a freshly zero-filled little-endian A1R5G5B5
# buffer. The first alpha inversion maps each zero word to 0x8000;
# the RGB shading terms are all zero.
set(raster_file "${portable}/th08_web/cpp/game/TextRaster.cpp")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${raster_file}")
file(READ "${raster_file}" raster_source)
set(initial_alpha "    if(!scratch.invert_alpha(0,0,shade_width,shade_height,false))return false;")
string(FIND "${raster_source}" "${initial_alpha}" initial_alpha_at)
if(initial_alpha_at LESS 0)
    message(FATAL_ERROR "Initial TH08 text alpha pass did not match")
endif()
string(REPLACE "${initial_alpha}" [=[
    const auto shade_bytes=std::size_t(shade_width)*shade_height*2;
    if(shade_bytes>scratch.pixels.size())return false;
    for(std::size_t alpha_byte=1;alpha_byte<shade_bytes;alpha_byte+=2)
        scratch.pixels[alpha_byte]=0x80;
]=] raster_source "${raster_source}")
file(CONFIGURE OUTPUT "${game}/TextRaster.cpp" CONTENT "${raster_source}" @ONLY)

# The filter accumulators start at zero. An all-zero A1R5G5B5 source
# contributes zero to every channel, but still advances the X-weight table.
set(resample_file "${portable}/th08_web/cpp/game/TextureResample.cpp")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${resample_file}")
file(READ "${resample_file}" resample_source)
set(zero_pixel_anchor [=[
            u32 packed=0;std::memcpy(&packed,source_row+sx*in.bytes,in.bytes);float rgba[4];
            for(u32 c=0;c<4;++c)rgba[c]=levels[c][(packed>>ic.shifts[c])&ic.masks[c]];
            const auto* x_end=x_block+word(x_block);
]=])
string(FIND "${resample_source}" "${zero_pixel_anchor}" zero_pixel_at)
if(zero_pixel_at LESS 0)
    message(FATAL_ERROR "TH08 text texture filter loop did not match")
endif()
string(REPLACE "${zero_pixel_anchor}" [=[
            u32 packed=0;std::memcpy(&packed,source_row+sx*in.bytes,in.bytes);
            const auto* x_end=x_block+word(x_block);
            if(native_accumulation&&input.format==25&&packed==0){
                x_block=x_end;
                continue;
            }
            float rgba[4];
            for(u32 c=0;c<4;++c)rgba[c]=levels[c][(packed>>ic.shifts[c])&ic.masks[c]];
]=] resample_source "${resample_source}")

# Text atlas packing is A4R4G4B4. Both original positive x87 truncation
# stores preserve the inclusive boundary n-bias/32. Retain five fractional
# bits of the exact significand product before adding the original bias.
set(pack_anchor "    arithmetic_mode(precision,Rounding::TowardZero);")
string(FIND "${resample_source}" "${pack_anchor}" pack_at)
if(pack_at LESS 0)
    message(FATAL_ERROR "TH08 text output pack loop did not match")
endif()
string(REPLACE "${pack_anchor}" [=[
    arithmetic_mode(precision,Rounding::TowardZero);
    if(precision==Precision::Single&&input.format==25&&output.format==26){
        const auto nibble=[](float value,u32 bias){
            if(value<0x1p-9f)return 0u;
            if(!(value<1.f))return 15u;
            u32 bits;
            std::memcpy(&bits,&value,4);
            const u32 product=((bits&0x7fffffu)|0x800000u)*15u;
            return ((product>>(145u-(bits>>23)))+bias)>>5;
        };
        static constexpr u8 thresholds[4][4]={{31,15,27,11},{7,23,3,19},{25,9,29,13},{1,17,5,21}};
        for(u32 y=0;y<h;++y){
            const auto* v=pixels+y*w*4;
            auto* row=output.pixels+(dest.top+y)*output.pitch+dest.left*2;
            for(u32 x=0;x<w;++x,v+=4){
                // Every positive zero quantizes to zero for all 16 dither
                // thresholds; still overwrite the previous row texels.
                u32 bits[4];
                std::memcpy(bits,v,sizeof(bits));
                if((bits[0]|bits[1]|bits[2]|bits[3])==0){
                    const u16 zero=0;
                    std::memcpy(row+x*2,&zero,2);
                    continue;
                }
                const u32 bias=dither?thresholds[y&3][x&3]:16;
                const u16 packed=static_cast<u16>((nibble(v[0],bias)<<8)|
                    (nibble(v[1],bias)<<4)|nibble(v[2],bias)|(nibble(v[3],bias)<<12));
                std::memcpy(row+x*2,&packed,2);
            }
        }
        arithmetic_mode(precision,rounding);release();return 0;
    }
]=] resample_source "${resample_source}")

# Decode the A1R5G5B5 scratch atlas at the original Single/RN precision.
# The 32 normalized RGB levels and one-bit alpha match the generic path.
set(levels_anchor [=[
    float levels[4][256];for(u32 c=0;c<4;++c){const auto mask=ic.masks[c];if(!mask){levels[c][0]=1;continue;}const float unit=1.0f/mask;for(u32 n=0;n<=mask;++n)levels[c][n]=(Extended::from_int(n)*number(unit)).to_float();}
]=])
string(FIND "${resample_source}" "${levels_anchor}" at)
if(at LESS 0)
    message(FATAL_ERROR "Text levels anchor missing")
endif()
string(REPLACE "${levels_anchor}" [=[
    const bool specialized=input.format==25&&single_precision_nearest();
    static constexpr auto five=[]{
        std::array<float,32> table{};
        for(unsigned i=0;i<table.size();++i)table[i]=float(i)*(1.f/31.f);
        return table;
    }();
    float levels[4][256];
if(!specialized)for(u32 c=0;c<4;++c){const auto mask=ic.masks[c];if(!mask){levels[c][0]=1;continue;}const float unit=1.0f/mask;for(u32 n=0;n<=mask;++n)levels[c][n]=(Extended::from_int(n)*number(unit)).to_float();}
]=] resample_source "${resample_source}")
string(REPLACE "            u32 packed=0;std::memcpy(&packed,source_row+sx*in.bytes,in.bytes);" [=[
            u32 packed=0;
            if(specialized){u16 texel;std::memcpy(&texel,source_row+sx*2,2);packed=texel;}
            else std::memcpy(&packed,source_row+sx*in.bytes,in.bytes);
]=] resample_source "${resample_source}")
string(REPLACE "            for(u32 c=0;c<4;++c)rgba[c]=levels[c][(packed>>ic.shifts[c])&ic.masks[c]];" [=[
            if(specialized){
                rgba[0]=five[(packed>>10)&31];rgba[1]=five[(packed>>5)&31];
                rgba[2]=five[packed&31];rgba[3]=float(packed>>15);
            }else for(u32 c=0;c<4;++c)rgba[c]=levels[c][(packed>>ic.shifts[c])&ic.masks[c]];
]=] resample_source "${resample_source}")

    set(begin "    const auto* y_block=vertical+4;")
    set(pixel "        for(u32 sx=0;sx<sw;++sx){")
    foreach(k IN ITEMS begin pixel)
        string(FIND "${resample_source}" "${${k}}" at)
        if(at LESS 0)
            message(FATAL_ERROR "Triangle zero-spans anchor missing: ${k}")
        endif()
    endforeach()
    string(REPLACE "${begin}" [=[
    // This is the same existing transparent-texel shortcut, applied to
    // four adjacent zero texels. Keep the exact filter source order.
    const bool skip_spans=specialized&&native_accumulation&&sw>=32&&sw<=1024;
    const u8* groups[257];
    if(skip_spans){
        const u8* p=horizontal+4;
        groups[0]=p;
        for(u32 column=0;column<sw;++column){
            p+=word(p);
            if(((column+1)&3)==0)groups[(column+1)/4]=p;
        }
    }
    const auto* y_block=vertical+4;
]=] resample_source "${resample_source}")
    string(REPLACE "${pixel}" [=[
        for(u32 sx=0;sx<sw;++sx){
            if(skip_spans && (sx&3)==0 && sx+4<=sw){
                const auto* at=source_row+sx*2;
                if((word(at)|word(at+4))==0){
                    if((sx&15u)==0 && sx+16u<=sw &&
                       (word(at+8)|word(at+12)|word(at+16)|
                        word(at+20)|word(at+24)|word(at+28))==0){
                        sx+=15u;
                        x_block=groups[(sx+1u)/4u];
                        continue;
                    }
                    sx+=3;
                    x_block=groups[(sx+1)/4];
                    continue;
                }
            }
]=] resample_source "${resample_source}")
file(CONFIGURE OUTPUT "${game}/TextureResample.cpp" CONTENT "${resample_source}" @ONLY)

function(th08_configure_exact_wrapped_filter)
    set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/TextureResample.cpp")
    file(READ "${p}" s)
    if(s MATCHES "dyadic_text_filter")
        return()
    endif()
    set(k "    auto* pixels=static_cast<float*>(std::calloc(size_t(w)*h*4,sizeof(float)));")
    string(FIND "${s}" "${k}" i)
    if(i LESS 0)
        message(FATAL_ERROR "Float filter allocation anchor missing")
    endif()
    string(REPLACE "${k}" [=[
    // dyadic_text_filter: exact original two-to-one coefficients only, with
    // original float order for exact-half RGB quantization. There are at
    // most sixteen nonnegative terms, with coefficient sum one. Binary32
    // error (< 2e-5 at x15) is smaller than the nearest nonzero rational gap
    // 1/(2*7936), so only a tie can change the output nibble.
    if(horizontal && vertical && wrap_x && wrap_y && !dither &&
       input.format==25 && output.format==26 && single_precision_nearest() &&
       sw==1024 && w==512 && sh==30 && h==15){
        struct Tap {u16 index, weight;};
        struct Forward {Tap t[2];u8 n;};
        struct Reverse {Tap t[4];u8 n;};
        struct Plan{
            Forward x[1024], y[30];
            Reverse xr[512], yr[15];
            bool valid=false;
        };
        static Plan plan{};
        static bool tested=false;
        if(!tested){
            tested=true;
            const auto axis=[](Forward* forward,Reverse* reverse,const u8* table,u32 src,u32 dst){
                const auto* block=table+4;
                for(u32 s=0;s<src;++s){
                    const u32 len=word(block);
                    if(len!=12&&len!=20)return false;
                    auto& a=forward[s];
                    a.n=(len-4)/8;
                    for(unsigned j=0;j<a.n;++j){
                        FilterWeight t;std::memcpy(&t,block+4+j*8,8);
                        if(t.index>=dst || !(t.weight>0 && t.weight<=1))return false;
                        const auto n=u16(t.weight*16);
                        if(float(n)*0x1p-4f!=t.weight || n==0)return false;
                        auto& r=reverse[t.index];
                        if(r.n>=4 || (r.n && r.t[r.n-1].index==s))return false;
                        a.t[j]={u16(t.index),n};r.t[r.n++]={u16(s),n};
                    }
                    block+=len;
                }
                for(u32 d=0;d<dst;++d){
                    unsigned sum=0;
                    for(unsigned j=0;j<reverse[d].n;++j)sum+=reverse[d].t[j].weight;
                    if(sum!=16)return false;
                }
                return true;
            };
            plan.valid=axis(plan.x,plan.xr,horizontal,1024,512)&&axis(plan.y,plan.yr,vertical,30,15);
        }
        if(plan.valid){
            struct Pair {u32 rg,ba;};
            struct FreePairs{void operator()(Pair* p)const{std::free(p);}};
            const std::unique_ptr<Pair,FreePairs> acc(static_cast<Pair*>(std::calloc(512u*15,sizeof(Pair))));
            if(acc){
                const auto src=[&](u32 x,u32 y){return input.pixels+(source.top+y)*input.pitch+(source.left+x)*2;};
                for(u32 y=0;y<30;++y){
                    const auto* row=src(0,y);
                    const auto& yy=plan.y[y];
                    for(u32 x=0;x<1024;++x){
                        if(!(x&15u)&&!(word(row+x*2)|word(row+x*2+4)|word(row+x*2+8)|word(row+x*2+12)|
                                      word(row+x*2+16)|word(row+x*2+20)|word(row+x*2+24)|word(row+x*2+28))){
                            x+=15;continue;
                        }
                        u16 v;std::memcpy(&v,row+x*2,2);
                        if(!v)continue;
                        const u32 rg=((v>>10)&31)|(((v>>5)&31)<<13),ba=(v&31)|(u32(v>>15)<<13);
                        const auto& xx=plan.x[x];
                        const auto apply=[&](Tap a,Tap b){
                            auto& p=acc.get()[a.index*512+b.index];
                            const unsigned coeff=a.weight*b.weight;
                            p.rg+=rg*coeff;p.ba+=ba*coeff;
                        };
                        apply(yy.t[0],xx.t[0]);
                        if(xx.n==2)apply(yy.t[0],xx.t[1]);
                        if(yy.n==2){apply(yy.t[1],xx.t[0]);if(xx.n==2)apply(yy.t[1],xx.t[1]);}
                    }
                }
                static constexpr auto quantize=[]{
                    std::array<u8,7937> q{};
                    for(unsigned v=0;v<q.size();++v){
                        const unsigned top=v*30+7936;
                        q[v]=top%15872?u8(top/15872):255;
                    }
                    return q;
                }();
                const auto tied=[&](u32 x,u32 y,unsigned shift){
                    float value=0;
                    const auto& yy=plan.yr[y];const auto& xx=plan.xr[x];
                    for(unsigned j=0;j<yy.n;++j)for(unsigned k=0;k<xx.n;++k){
                        const Tap vy=yy.t[j],vx=xx.t[k];u16 texel;
                        std::memcpy(&texel,src(vx.index,vy.index),2);
                        const float component=float((texel>>shift)&31)*(1.f/31.f);
                        const float coeff=float(vy.weight*vx.weight)*0x1p-8f;
                        value=(coeff*component)+value;
                    }
                    if(value<0x1p-9f)return 0u;
                    if(!(value<1.f))return 15u;
                    u32 bits;std::memcpy(&bits,&value,4);
                    const u32 product=((bits&0x7fffffu)|0x800000u)*15u;
                    return ((product>>(145u-(bits>>23)))+16u)>>5;
                };
                for(u32 y=0;y<15;++y){
                    auto* row=output.pixels+(dest.top+y)*output.pitch+dest.left*2;
                    for(u32 x=0;x<512;++x){
                        const auto p=acc.get()[y*512+x];
                        if(!(p.rg|p.ba)){const u16 zero=0;std::memcpy(row+x*2,&zero,2);continue;}
                        unsigned r=quantize[p.rg&8191],g=quantize[p.rg>>13],b=quantize[p.ba&8191];
                        if(r==255)r=tied(x,y,10);
                        if(g==255)g=tied(x,y,5);
                        if(b==255)b=tied(x,y,0);
                        const u32 a=((p.ba>>13)*15+128)>>8;
                        const u16 v=u16((a<<12)|(r<<8)|(g<<4)|b);
                        std::memcpy(row+x*2,&v,2);
                    }
                }
                return 0;
            }
        }
    }
    auto* pixels=static_cast<float*>(std::calloc(size_t(w)*h*4,sizeof(float)));]=] s "${s}")
    file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_configure_exact_wrapped_filter()

# Clear exact zero output quads without changing the triangle filter.
function(th08_clear_dyadic_empty_quads)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/TextureResample.cpp")
 file(READ "${p}" s)
 set(k [=[                        const auto p=acc.get()[y*512+x];
                        if(!(p.rg|p.ba)){const u16 zero=0;std::memcpy(row+x*2,&zero,2);continue;}]=])
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Dyadic blank output anchor moved")
 endif()
 string(REPLACE "${k}" [=[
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
                        }
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_clear_dyadic_empty_quads()

function(th08_direct_dyadic_taps)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/TextureResample.cpp")
 file(READ "${p}" s)
 set(k "            bool valid=false;")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Dyadic plan anchor changed")
 endif()
 string(REPLACE "${k}" "            bool valid=false,direct=false;" s "${s}")
 set(k "            plan.valid=axis(plan.x,plan.xr,horizontal,1024,512)&&axis(plan.y,plan.yr,vertical,30,15);")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Dyadic axis plan anchor changed")
 endif()
 string(REPLACE "${k}" [=[
            plan.valid=axis(plan.x,plan.xr,horizontal,1024,512)&&axis(plan.y,plan.yr,vertical,30,15);
            // Each two-to-one wrapped source texel contributes 7/16 to
            // its central destination and 1/16 to its adjacent destination.
            // Verify the actual generated plan before using fixed taps.
            const auto direct=[](const Forward* forward,u32 count,u32 dst){
                for(u32 n=0;n<count;++n){
                    const auto& f=forward[n];if(f.n!=2)return false;
                    const u32 c=n/2,o=(c+(n&1?1:dst-1))%dst;
                    const bool a=f.t[0].index==c&&f.t[0].weight==7&&f.t[1].index==o&&f.t[1].weight==1;
                    const bool b=f.t[1].index==c&&f.t[1].weight==7&&f.t[0].index==o&&f.t[0].weight==1;
                    if(!(a||b))return false;
                }
                return true;
            };
            plan.direct=plan.valid&&direct(plan.x,1024,512)&&direct(plan.y,30,15);
]=] s "${s}")
 set(k "                for(u32 y=0;y<30;++y){")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Dyadic scatter anchor changed")
 endif()
 string(REPLACE "${k}" [=[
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
                            if(!packed)continue;
                            const u32 v0=packed&65535u,v1=packed>>16;
                            const u32 rg0=((v0>>10)&31)|(((v0>>5)&31)<<13),ba0=(v0&31)|((v0>>15)<<13);
                            const u32 rg1=((v1>>10)&31)|(((v1>>5)&31)<<13),ba1=(v1&31)|((v1>>15)<<13);
                            const u32 c=x/2;
                            const u32 rg=(rg0+rg1)*7,ba=(ba0+ba1)*7;
                            // Both adjacent source texels share the central destination.
                            // Packed lane sums remain below 8192, so integer addition
                            // is exact regardless of the order of these contributions.
                            center[c].rg+=rg*7;center[c].ba+=ba*7;
                            adjacent[c].rg+=rg;adjacent[c].ba+=ba;
                            if(v0){const u32 l=(c+511)&511;
                                center[l].rg+=rg0*7;center[l].ba+=ba0*7;
                                adjacent[l].rg+=rg0;adjacent[l].ba+=ba0;
                            }
                            if(v1){const u32 r=(c+1)&511;
                                center[r].rg+=rg1*7;center[r].ba+=ba1*7;
                                adjacent[r].rg+=rg1;adjacent[r].ba+=ba1;
                            }
                        }
                    }
                }else for(u32 y=0;y<30;++y){
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_direct_dyadic_taps()
