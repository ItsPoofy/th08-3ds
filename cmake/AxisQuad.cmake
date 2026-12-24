# Unrotated TH08 screen sprites duplicate coordinate pairs. Keep the original
# arithmetic, rounding and tie order; leave other draws unchanged.
function(th08_optimize_axis_quads p)
    file(READ "${p}" s)
    set(ns "namespace th08 {")
    string(FIND "${s}" "${ns}" ns_at)
    if(ns_at LESS 0)
        message(FATAL_ERROR "ANM renderer namespace not found")
    endif()
    string(REPLACE "${ns}" "${ns}\nnamespace { constexpr u32 AxisAlignedQuad = 4; }" s "${s}")
    set(key "    return draw_inner(vm, round ? 1 : 0);")
    string(FIND "${s}" "${key}" at)
    if(at LESS 0)
        message(FATAL_ERROR "Axis-aligned sprite entry not found")
    endif()
    string(REPLACE "${key}" "    return draw_inner(vm, (round ? 1 : 0) | AxisAlignedQuad);" s "${s}")
    set(a [=[
    for (auto& vertex : spriteQuad) {
        if(shake.x!=0 || vertex.pos.x==0)vertex.pos.x=Scalar::add(vertex.pos.x,shake.x);
        if(shake.y!=0 || vertex.pos.y==0)vertex.pos.y=Scalar::add(vertex.pos.y,shake.y);
    }
]=])
    string(FIND "${s}" "${a}" at)
    if(at LESS 0)
        message(FATAL_ERROR "Axis sprite shake anchor not found")
    endif()
    string(REPLACE "${a}" [=[
    if (flags & AxisAlignedQuad) {
        const auto moved=[](float v,float offset){return offset!=0 || v==0 ? Scalar::add(v,offset) : v;};
        spriteQuad[0].pos.x=spriteQuad[2].pos.x=moved(spriteQuad[0].pos.x,shake.x);
        spriteQuad[1].pos.x=spriteQuad[3].pos.x=moved(spriteQuad[1].pos.x,shake.x);
        spriteQuad[0].pos.y=spriteQuad[1].pos.y=moved(spriteQuad[0].pos.y,shake.y);
        spriteQuad[2].pos.y=spriteQuad[3].pos.y=moved(spriteQuad[2].pos.y,shake.y);
    } else {
        for (auto& vertex : spriteQuad) {
            if(shake.x!=0 || vertex.pos.x==0)vertex.pos.x=Scalar::add(vertex.pos.x,shake.x);
            if(shake.y!=0 || vertex.pos.y==0)vertex.pos.y=Scalar::add(vertex.pos.y,shake.y);
        }
    }
]=] s "${s}")
    set(bounds [=[
    float max_x = std::max(spriteQuad[0].pos.x, spriteQuad[1].pos.x), min_x = std::min(spriteQuad[0].pos.x, spriteQuad[1].pos.x);
    float max_y = std::max(spriteQuad[0].pos.y, spriteQuad[1].pos.y), min_y = std::min(spriteQuad[0].pos.y, spriteQuad[1].pos.y);
    for (u32 i = 2; i < 4; ++i) {
        max_x = std::max(spriteQuad[i].pos.x, max_x); min_x = std::min(spriteQuad[i].pos.x, min_x);
        max_y = std::max(spriteQuad[i].pos.y, max_y); min_y = std::min(spriteQuad[i].pos.y, min_y);
    }
]=])
    string(FIND "${s}" "${bounds}" at)
    if(at LESS 0)
        message(FATAL_ERROR "Axis sprite culling anchor not found")
    endif()
    string(REPLACE "${bounds}" [=[
    float max_x,min_x,max_y,min_y;
    if (flags & AxisAlignedQuad) {
        // Axis-aligned vertices have identical repeated coordinates even
        // after shake and rounding. Last-first matches original tie order.
        max_x=std::max(spriteQuad[1].pos.x,spriteQuad[0].pos.x);
        min_x=std::min(spriteQuad[1].pos.x,spriteQuad[0].pos.x);
        max_y=std::max(spriteQuad[2].pos.y,spriteQuad[0].pos.y);
        min_y=std::min(spriteQuad[2].pos.y,spriteQuad[0].pos.y);
    } else {
        max_x=std::max(spriteQuad[0].pos.x,spriteQuad[1].pos.x); min_x=std::min(spriteQuad[0].pos.x,spriteQuad[1].pos.x);
        max_y=std::max(spriteQuad[0].pos.y,spriteQuad[1].pos.y); min_y=std::min(spriteQuad[0].pos.y,spriteQuad[1].pos.y);
        for (u32 i=2;i<4;++i) {
            max_x=std::max(spriteQuad[i].pos.x,max_x); min_x=std::min(spriteQuad[i].pos.x,min_x);
            max_y=std::max(spriteQuad[i].pos.y,max_y); min_y=std::min(spriteQuad[i].pos.y,min_y);
        }
    }
]=] s "${s}")
    set(key "        if(offset==0 && uv!=0)return uv;")
    string(FIND "${s}" "${key}" at)
    if(at LESS 0)
        message(FATAL_ERROR "Scroll zero test anchor missing")
    endif()
    string(PREPEND s "#include <bit>\n")
    string(REPLACE "${key}" [=[
        // Either sign of zero has a zero magnitude. Keep the original add
        // for all zero UVs, even when the scroll is also zero.
        if((std::bit_cast<u32>(offset)<<1)==0 && (std::bit_cast<u32>(uv)<<1)!=0)return uv;
]=] s "${s}")
    set(key [=[
        }else{
            translate_rotation(spriteQuad[0], -w, -h, sin, cos, vm.pos.x, vm.pos.y);
            translate_rotation(spriteQuad[1], w, -h, sin, cos, vm.pos.x, vm.pos.y);
            translate_rotation(spriteQuad[2], -w, h, sin, cos, vm.pos.x, vm.pos.y);
            translate_rotation(spriteQuad[3], w, h, sin, cos, vm.pos.x, vm.pos.y);
        }
]=])
    string(FIND "${s}" "${key}" at)
    if(at LESS 0)
        message(FATAL_ERROR "Extended rotation anchor missing")
    endif()
    string(REPLACE "${key}" [=[
        }else if(single_precision_nearest() &&
                 touhou::numeric::sprite_range({w,h,sin,cos,vm.pos.x,vm.pos.y})){
            translate_rotation(spriteQuad[0], -w, -h, sin, cos, vm.pos.x, vm.pos.y);
            translate_rotation(spriteQuad[1], w, -h, sin, cos, vm.pos.x, vm.pos.y);
            translate_rotation(spriteQuad[2], -w, h, sin, cos, vm.pos.x, vm.pos.y);
            translate_rotation(spriteQuad[3], w, h, sin, cos, vm.pos.x, vm.pos.y);
        }else{
            // Every corner would take the Extended path: the bounds guard
            // ignores the signs of w/h. Reuse identical signed products,
            // without assuming negation commutes with directed rounding.
            struct ExtendedCornerBasis {
                u32 w,h,s,c,mode;
                Extended x[4],y[4];
            };
            constexpr unsigned capacity=128;
            static ExtendedCornerBasis entries[capacity]{};
            const auto W=std::bit_cast<u32>(w), H=std::bit_cast<u32>(h);
            const auto S=std::bit_cast<u32>(sin), C=std::bit_cast<u32>(cos);
            const auto mode=(u32(arithmetic_precision())<<8)|u32(arithmetic_rounding());
            const auto hash=((W^(H>>5)^(S>>11)^std::rotl(C,9)^mode)*0x9e3779b9u)>>(32-7);
            const bool finite=((W&0x7fffffffu)<0x7f800000u)&&((H&0x7fffffffu)<0x7f800000u)&&
                 ((S&0x7fffffffu)<0x7f800000u)&&((C&0x7fffffffu)<0x7f800000u);
            ExtendedCornerBasis temporary{};
            auto& e=finite?entries[hash]:temporary;
            // Exact keys include signed zero, the original rendering precision
            // and rounding. Store the Extended sums before translating.
            if(e.w!=W||e.h!=H||e.s!=S||e.c!=C||e.mode!=mode){
                const auto wp=number(w), wn=number(-w), hp=number(h), hn=number(-h);
                const auto sn=number(sin), cs=number(cos);
                const auto wpc=wp*cs, wnc=wn*cs, wps=wp*sn, wns=wn*sn;
                const auto hpc=hp*cs, hnc=hn*cs, hps=hp*sn, hns=hn*sn;
                e={W,H,S,C,mode,{wnc-hns,wpc-hns,wnc-hps,wpc-hps},
                                 {wns+hnc,wps+hnc,wns+hpc,wps+hpc}};
            }
            const auto ox=number(vm.pos.x), oy=number(vm.pos.y);
            for(unsigned i=0;i<4;++i){
                spriteQuad[i].pos.x=(e.x[i]+ox).to_float();
                spriteQuad[i].pos.y=(e.y[i]+oy).to_float();
            }
        }
]=] s "${s}")
    file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_optimize_axis_quads("${game}/AnmRenderer.cpp")