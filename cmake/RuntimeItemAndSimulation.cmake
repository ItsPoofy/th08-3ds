function(th08_popup_alpha_bound)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AsciiManager.cpp")
 file(READ "${p}" s)
 set(k "    const i32 distance=(number(x)*number(x)+number(y)*number(y)).truncate_int();")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Popup alpha anchor moved")
 endif()
 string(REPLACE "${k}" [=[
    // In this bounded finite range, either axis >=65 means distance^2
    // >=4225 and <=2*1024^2, so truncation and every x87 rounding mode
    // give the already-clamped 208. All other values use the original path.
    const float ax=std::fabs(x),ay=std::fabs(y);
    if(ax<=1024.f&&ay<=1024.f&&(ax>=65.f||ay>=65.f))return 208;
    const i32 distance=(number(x)*number(x)+number(y)*number(y)).truncate_int();
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_popup_alpha_bound()

function(th08_item_homing_native_pairs)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/ItemUpdate.cpp")
 file(READ "${p}" s)
 set(k "    const float x=Scalar::sub(player.x,p.x),y=Scalar::sub(player.y,p.y);")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Item aim anchor changed")
 endif()
 string(REPLACE "${k}" [=[
    // The four bounded coordinates share one precision/range check.
    // Their separately rounded differences match Scalar::sub; unusual
    // values and every other arithmetic mode keep the original path.
    const bool native=single_precision_nearest()&&touhou::numeric::sprite_range({player.x,player.y,p.x,p.y});
    const float x=native?player.x-p.x:Scalar::sub(player.x,p.x);
    const float y=native?player.y-p.y:Scalar::sub(player.y,p.y);
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/PlayerCollision.cpp")
 file(READ "${p}" s)
 set(k "    return overlap(xy(movement.bounds[4]),xy(movement.bounds[5]),vector_box(xy(p),xy(size)));")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Item collision anchor changed")
 endif()
 string(REPLACE "${k}" [=[
    // The same native vector_box range and comparison order, evaluating
    // the second axis only when the first overlaps. Keep NaN branch
    // semantics and the original vector_box fallback.
    if(single_precision_nearest()&&touhou::numeric::sprite_range({p.x,p.y,size.x,size.y})){
        const float hx=size.x*.5f;
        if(movement.bounds[4].x>p.x+hx||movement.bounds[5].x<p.x-hx)return false;
        const float hy=size.y*.5f;
        return !(movement.bounds[4].y>p.y+hy||movement.bounds[5].y<p.y-hy);
    }
    return overlap(xy(movement.bounds[4]),xy(movement.bounds[5]),vector_box(xy(p),xy(size)));
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_item_homing_native_pairs()

function(th08_score_popup_position)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AsciiManager.cpp")
 file(READ "${p}" s)
 string(PREPEND s "#include <bit>\n")
 set(k "for(const auto& p:s.score_popups)if(p.in_use){small.pos.x=(number(p.position.x)-integer(p.characters*4)).to_float();")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Score popup placement anchor missing")
 endif()
 string(REPLACE "${k}" [=[
for(const auto& p:s.score_popups)if(p.in_use){
        // Each digit advances by 8; the bounded start and at most 255
        // byte-counted digits cannot overflow or reach the subnormal range.
        // This is the same separately rounded subtraction/add sequence.
        const auto magnitude=std::bit_cast<u32>(p.position.x)&0x7fffffffu;
        const bool nativePosition=single_precision_nearest()&&(magnitude==0||
            (magnitude>=std::bit_cast<u32>(0x1p-20f)&&magnitude<=std::bit_cast<u32>(1024.f)));
        small.pos.x=nativePosition?p.position.x-float(p.characters*4):(number(p.position.x)-integer(p.characters*4)).to_float();
]=] s "${s}")
 set(k "small.pos.x=add(small.pos.x,8);")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Score digit advance anchor missing")
 endif()
 # Exactly one score advance anchor (time popup uses the other expression).
 string(REPLACE "${k}" "small.pos.x=nativePosition?small.pos.x+8.f:add(small.pos.x,8);" s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_score_popup_position()

function(th08_positive_round_group)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.cpp")
 file(READ "${p}" s)
 set(k [=[
        const auto round = [native_round](float value) { return round_sprite_coordinate(value,native_round); };
        spriteQuad[0].pos.x = spriteQuad[2].pos.x = round(spriteQuad[0].pos.x);
        spriteQuad[1].pos.x = spriteQuad[3].pos.x = round(spriteQuad[1].pos.x);
        spriteQuad[0].pos.y = spriteQuad[1].pos.y = round(spriteQuad[0].pos.y);
        spriteQuad[2].pos.y = spriteQuad[3].pos.y = round(spriteQuad[2].pos.y);
]=])
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Grouped pixel rounding anchor missing")
 endif()
 string(REPLACE "${k}" [=[
        // Identical RoundPixel positive path; one shared guard for all corners.
        constexpr auto bound=std::bit_cast<u32>(0x1p20f);
        const bool positive_round=native_round&&
            std::bit_cast<u32>(spriteQuad[0].pos.x)<=bound&&
            std::bit_cast<u32>(spriteQuad[1].pos.x)<=bound&&
            std::bit_cast<u32>(spriteQuad[0].pos.y)<=bound&&
            std::bit_cast<u32>(spriteQuad[2].pos.y)<=bound;
        const auto snap=[&](auto round){
            spriteQuad[0].pos.x=spriteQuad[2].pos.x=round(spriteQuad[0].pos.x);
            spriteQuad[1].pos.x=spriteQuad[3].pos.x=round(spriteQuad[1].pos.x);
            spriteQuad[0].pos.y=spriteQuad[1].pos.y=round(spriteQuad[0].pos.y);
            spriteQuad[2].pos.y=spriteQuad[3].pos.y=round(spriteQuad[2].pos.y);
        };
        if(positive_round) snap([](float value){constexpr float bias=0x1p23f;return ((value+bias)-bias)-.5f;});
        else snap([native_round](float value){return round_sprite_coordinate(value,native_round);});
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_positive_round_group()

function(th08_popup_tick_native_y)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AsciiManager.cpp")
 file(READ "${p}" s)
 set(k "    for(auto& p:state.score_popups)if(p.in_use){p.position.y=(number(p.position.y)-number(.5f)*number(timing.rate)).to_float();p.timer.tick(timing);if(p.timer.current>60)p.in_use=0;}")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Score popup tick anchor missing")
 endif()
 string(REPLACE "${k}" [=[
    constexpr u32 minimum=std::bit_cast<u32>(0x1p-20f),maximum=std::bit_cast<u32>(1024.f);
    const auto rateBits=std::bit_cast<u32>(timing.rate);
    const bool nativeRate=single_precision_nearest()&&(rateBits==0||(rateBits>=minimum&&rateBits<=std::bit_cast<u32>(1.f)));
    const float halfRate=nativeRate?timing.rate*.5f:0.f;
    for(auto& p:state.score_popups)if(p.in_use){
        const auto mag=std::bit_cast<u32>(p.position.y)&0x7fffffffu;
        p.position.y=nativeRate&&(mag==0||(mag>=minimum&&mag<=maximum))?p.position.y-halfRate:(number(p.position.y)-number(.5f)*number(timing.rate)).to_float();
        p.timer.tick(timing);if(p.timer.current>60)p.in_use=0;
    }
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_popup_tick_native_y()

function(th08_integrity_byte_sum)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/GameValues.cpp")
 file(READ "${p}" s)
 set(k [=[i32 GameValues::checksum(){
    u32 sum=u32(checksum_bytes(reinterpret_cast<const u8*>(globals.rng1),0x80));
    sum+=u32(checksum_bytes(reinterpret_cast<const u8*>(globals.rng8),20));
    sum+=u32(checksum_bytes(reinterpret_cast<const u8*>(&game_config),sizeof(game_config)));
    sum+=u32(checksum_bytes(reinterpret_cast<const u8*>(&display_config),sizeof(display_config)));
    sum+=u32(checksum_bytes(reinterpret_cast<const u8*>(&high_score),sizeof(high_score)));return signed_bits(sum);
}]=])
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Integrity checksum anchor missing")
 endif()
 string(REPLACE "${k}" [=[
namespace {
template<unsigned Size>
u32 integrity_byte_sum(const u8* data) noexcept {
    // Every byte is still included. Accumulate even and odd lanes
    // independently without a carry between 16-bit lanes.
    static_assert(Size%4==0 && Size/4*510u<65536u);
    u32 lanes=0;
    for(unsigned i=0;i<Size;i+=4){
        u32 word;std::memcpy(&word,data+i,4);
        lanes+=(word&0x00ff00ffu)+((word>>8)&0x00ff00ffu);
    }
    return (lanes&65535u)+(lanes>>16);
}
}
i32 GameValues::checksum(){
    static_assert(offsetof(GameGlobals,integrity_value)-offsetof(GameGlobals,rng1)==0x80);
    // These five object ranges exclude integrity_value; checksum_bytes
    // itself stays unchanged for callers with an arbitrary byte range.
    u32 sum=integrity_byte_sum<0x80>(reinterpret_cast<const u8*>(&globals)+offsetof(GameGlobals,rng1));
    sum+=integrity_byte_sum<20>(reinterpret_cast<const u8*>(globals.rng8));
    sum+=integrity_byte_sum<sizeof(game_config)>(reinterpret_cast<const u8*>(&game_config));
    sum+=integrity_byte_sum<sizeof(display_config)>(reinterpret_cast<const u8*>(&display_config));
    sum+=integrity_byte_sum<sizeof(high_score)>(reinterpret_cast<const u8*>(&high_score));
    globals.integrity_value+=u32(globals.rng8[2])*(0x80u+20u+sizeof(game_config)+sizeof(display_config)+sizeof(high_score));
    return signed_bits(sum);
}
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_integrity_byte_sum()

function(th08_delayed_item_cache)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/ItemSystem.cpp")
 file(READ "${p}" s)
 set(k "        auto& base=static_cast<AnmVmBase&>(vm);")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Item cache hit changed")
 endif()
 string(REPLACE "${k}" [=[
        // A literal sprite followed by a future instruction initializes
        // the same base VM and ticks once at unit-speed timing. Preserve
        // the pending instruction and executor's normal advance count.
        auto* following=reinterpret_cast<AnmRawInstr*>(reinterpret_cast<u8*>(first)+12);
        const bool delayed=following->time>0;
        if(delayed&&(!(executor.timing.rate>.99f)||executor.invalid)){
            failed|=!animations.start(6,script,vm,executor);return;
        }
        auto& base=static_cast<AnmVmBase&>(vm);
]=] s "${s}")
 string(REPLACE "        vm.beginningOfScript=first;vm.currentInstruction=nullptr;" "        vm.beginningOfScript=first;vm.currentInstruction=delayed?following:nullptr;if(delayed)++executor.executed;" s "${s}")
 set(k "    const bool eligible=next->opcode==2&&next->time==0&&!next->varMask&&next->instructionSize==8;")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Item grammar changed")
 endif()
 string(REPLACE "${k}" [=[
    const auto* following=reinterpret_cast<const AnmRawInstr*>(reinterpret_cast<const u8*>(first)+12);
    const bool delayed=next==following && next->time>0 && next->opcode>=0 &&
                       executor.timing.rate>.99f;
    const bool eligible=delayed||(next->opcode==2&&next->time==0&&!next->varMask&&next->instructionSize==8);
]=] s "${s}")
 string(REPLACE "eligible&&ok&&!executor.invalid&&executor.executed==executed&&" "eligible&&ok&&!executor.invalid&&executor.executed==executed+unsigned(delayed)&&" s "${s}")
 string(REPLACE "       !vm.currentInstruction&&vm.timeOfLastSpriteSet==0){" "       vm.currentInstruction==(delayed?following:nullptr)&&vm.timeOfLastSpriteSet==0&&\n       (!delayed||(vm.currentTimeInScript.previous==0&&vm.currentTimeInScript.current==1&&vm.currentTimeInScript.fraction==0.f))){" s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_delayed_item_cache()

function(th08_interpolation_weight_cache)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmExecutor.cpp")
 file(READ "${p}" s)
 set(k "        vm.interpCurrentTimers[i].tick(timing);float weight;")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "ANM weight start anchor missing")
 endif()
 string(REPLACE "${k}" [=[
        vm.interpCurrentTimers[i].tick(timing);float weight;
        // The weight depends only on the two elapsed/total integer clocks
        // and easing mode when both fractions are +0 and arithmetic is
        // single-nearest. Reuse that pure result, not any VM/timer state.
        struct WeightCacheEntry {u32 key=0;u8 mode=0;bool valid=false;float result=0;};
        static WeightCacheEntry weightCache[128];
        WeightCacheEntry* cache=nullptr;u32 key=0;bool hit=false;
]=] s "${s}")
 set(k "            if(single_precision_nearest() && elapsed.current>=0 && elapsed.current<=32768 &&")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "ANM native weight anchor missing")
 endif()
 string(REPLACE "${k}" [=[
            if(single_precision_nearest()&&elapsed.current>=0&&total.current>0&&total.current<=32768&&
               !std::bit_cast<u32>(elapsed.fraction)&&!std::bit_cast<u32>(total.fraction)){
                key=(u32(elapsed.current)<<16)|u32(total.current);
                const u8 mode=vm.interpModes[i];
                cache=&weightCache[(key^(key>>7)^(key>>16)^(u32(mode)*13u))&127u];
                hit=cache->valid&&cache->key==key&&cache->mode==mode;
            }
            if(hit)weight=cache->result;
            else if(single_precision_nearest() && elapsed.current>=0 && elapsed.current<=32768 &&
]=] s "${s}")
 set(k "        switch(vm.interpModes[i]){")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "ANM easing anchor missing")
 endif()
 string(REPLACE "${k}" "        if(!hit){switch(vm.interpModes[i]){" s "${s}")
 set(k "        switch(i){\n        case 0:")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "ANM weight result anchor missing")
 endif()
 string(REPLACE "${k}" "        if(cache)*cache={key,vm.interpModes[i],true,weight};}\n        switch(i){\n        case 0:" s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_interpolation_weight_cache()

function(item_homing_temporal)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/ItemUpdate.cpp")
 file(READ "${p}" s)
 set(k "void ItemUpdate::update(){")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "ItemUpdate entry not found")
 endif()
 string(REPLACE "${k}" [=[
void ItemUpdate::update(){
    // Each slot retains only the result of a pure calculation. Reuse is
    // independent of item lifetime and does not reuse position or movement.
    struct HomingDirection {u32 angle=0x7fc00000u,speed=0;float vx=0,vy=0;};
    static HomingDirection directions[ItemPoolState::capacity+1];
]=] s "${s}")
 set(k [=[                    p->velocity.x=single_product(std::cos(double(angle)),human.item_homing_speed);
                    p->velocity.y=single_product(std::sin(double(angle)),human.item_homing_speed);]=])
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Native homing trig anchor missing")
 endif()
 string(REPLACE "${k}" [=[
                    const auto angleBits=std::bit_cast<u32>(angle);
                    const auto speedBits=std::bit_cast<u32>(human.item_homing_speed);
                    const bool eligible=(angleBits&0x7fffffffu)<=std::bit_cast<u32>(4.f)&&
                        (speedBits&0x7fffffffu)<=std::bit_cast<u32>(1024.f);
                    HomingDirection* cached=nullptr;
                    if(eligible){
                        // Active nodes are allocated from this fixed pool.
                        const auto slot=static_cast<unsigned>(p-state.items);
                        if(slot<=ItemPoolState::capacity)cached=&directions[slot];
                    }
                    if(cached&&cached->angle==angleBits&&cached->speed==speedBits){
                        p->velocity.x=cached->vx;p->velocity.y=cached->vy;
                    }else{
                        p->velocity.x=single_product(std::cos(double(angle)),human.item_homing_speed);
                        p->velocity.y=single_product(std::sin(double(angle)),human.item_homing_speed);
                        if(cached)*cached={angleBits,speedBits,p->velocity.x,p->velocity.y};
                    }
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
item_homing_temporal()

# Specialize the regular item-aim branch only for the audited ARM libm.
# Every other SDK (and unusual input) retains the original portable atan2.
function(th08_item_aim_native)
 separate_arguments(arch_flags NATIVE_COMMAND "${CMAKE_CXX_FLAGS}")
 execute_process(COMMAND "${CMAKE_CXX_COMPILER}" ${arch_flags} "-print-file-name=libm.a"
    RESULT_VARIABLE libm_result OUTPUT_VARIABLE libm_path OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
 if(NOT libm_result EQUAL 0 OR NOT EXISTS "${libm_path}")
  return()
 endif()
 set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${libm_path}")
 file(SHA256 "${libm_path}" libm_sha)
 if(NOT libm_sha STREQUAL "4acb6c48c3c5036a9d87b507d7b1dbd0b073f53eef03841824e55541997e8189")
  return()
 endif()
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/ItemUpdate.cpp")
 file(READ "${p}" s)
 set(k [=[    return x==0&&y==0?1.5707963705062866f:float(std::atan2(double(y),double(x)));]=])
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Item aim source anchor changed")
 endif()
 string(REPLACE "${k}" [=[    // The audited ARM libm's regular atan2 branch is atan(abs(y/x))
    // followed by the original quadrant correction. Keep special cases
    // and all other builds on their library atan2 path.
#if defined(__3DS__)
    if(native&&x!=0.f&&y!=0.f&&x!=1.f&&touhou::numeric::sprite_range({x,y})){
        const double ratio=double(y)/double(x);
        const double z=std::atan(ratio<0?-ratio:ratio);
        if(x>0.f)return float(y>0.f?z:-z);
        constexpr double pi=0x1.921fb54442d18p+1;
        constexpr double piLo=0x1.1a62633145c07p-53;
        const double corrected=z-piLo;
        return float(y>0.f?pi-corrected:corrected-pi);
    }
#endif
    return x==0&&y==0?1.5707963705062866f:float(std::atan2(double(y),double(x)));]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_item_aim_native()
