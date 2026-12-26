# Apply after the collision and motion adapters. Keep the retail state layout.
file(READ "${game}/Chain.cpp" chain)
string(PREPEND chain "#include <touhou_ctr/Profiler.hpp>\n")
string(REPLACE "const JobResult result=current->callback(current->argument);" [=[
            using namespace TouhouCtr::Profiler;
            const JobResult result = [&] {
                CallbackScope timing(draw ? Phase::Draw : Phase::Update, current->priority);
                return current->callback(current->argument);
            }();
]=] chain "${chain}")
file(CONFIGURE OUTPUT "${game}/Chain.cpp" CONTENT "${chain}" @ONLY)

foreach(unit BulletState BulletCreation BulletUpdate BulletCancel BulletScoreCancel EclNativeProjectiles)
    file(READ "${game}/${unit}.cpp" source)
    string(PREPEND source "#include <ProjectileSlots.hpp>\n")
    if(unit STREQUAL "BulletState")
        string(REPLACE "next_slot=&bullets[0];" "projectiles.Reset();next_slot=&bullets[0];" source "${source}")
    elseif(unit STREQUAL "BulletCreation")
        string(PREPEND source "#include <touhou_ctr/BulletSpawn.hpp>\n")
        foreach(index 0 4 spawn)
            string(REPLACE "b.sprites.animation[${index}]=type.animation[${index}];"
                "TouhouCtr::CopySpriteAnimation<0, 0>(b.sprites.animation[${index}], type.animation[${index}]);"
                source "${source}")
        endforeach()
        string(FIND "${source}" "BulletState* slot=state.next_slot;" first)
        string(FIND "${source}" "const auto values=bullet_pattern" last)
        if(first LESS 0 OR last LESS first)
            message(FATAL_ERROR "Unexpected TH08 bullet allocation")
        endif()
        string(SUBSTRING "${source}" 0 ${first} prefix)
        string(SUBSTRING "${source}" ${last} -1 suffix)
        string(CONCAT source "${prefix}" [=[
    const unsigned indexFree = projectiles.live.NextFree(state.next_slot - state.bullets);
    if (indexFree == ProjectileSlots::Capacity)
        return 1;
    if (!e.type) {
        failure = Failure::InvalidTemplate;
        return 1;
    }
    projectiles.Include(indexFree);
    BulletState* slot = state.bullets + indexFree;
    ]=] "${suffix}")
    elseif(unit STREQUAL "BulletUpdate")
        string(REPLACE "for(u32 ordinal=0;ordinal<1536;++ordinal)"
            "for (unsigned ordinal = projectiles.order.Next(0); ordinal < ProjectileSlots::Capacity; ordinal = projectiles.order.Next(ordinal + 1))" source "${source}")
        string(REPLACE "if(animation.invalid)return false;if(!b.state)continue;" [=[
        if (animation.invalid) return false;
        if (!b.state) {
            projectiles.Release(ordinal);
            continue;
        }
]=] source "${source}")
    else()
        string(REPLACE "std::memset(&bullet,0,sizeof(bullet));"
            "projectiles.Release(ProjectileSlots::Reverse(i));std::memset(&bullet,0,sizeof(bullet));" source "${source}")
        string(REPLACE "for(u32 i=0;i<1536;++i)"
            "for (unsigned i = projectiles.live.Next(0); i < ProjectileSlots::Capacity; i = projectiles.live.Next(i + 1))" source "${source}")
    endif()
    if(unit STREQUAL "BulletCancel")
        if(EXISTS "${TH08_PRISMRIVER_SOURCE}/include/touhou_ctr/BulkMemory.hpp")
            # Keep the pinned older submodule buildable until its dependency is updated.
            string(PREPEND source "#include <touhou_ctr/BulkMemory.hpp>\n")
            set(start "bool cancel_projectiles(BulletManagerState& state,i32 mode,const i32& cancel_item,BulletCancelActions* actions){")
            string(FIND "${source}" "${start}" i)
            if(i LESS 0)
                message(FATAL_ERROR "Projectile full-cancel path moved")
            endif()
            string(SUBSTRING "${source}" 0 "${i}" before)
            string(SUBSTRING "${source}" "${i}" -1 body)
            string(REPLACE "std::memset(&bullet,0,sizeof(bullet));" "TouhouCtr::ClearObjectBytes(bullet);" body "${body}")
            string(CONCAT source "${before}" "${body}")
        else()
    set(start "bool cancel_projectiles(BulletManagerState& state,i32 mode,const i32& cancel_item,BulletCancelActions* actions){")
    string(FIND "${source}" "${start}" i)
    if(i LESS 0)
        message(FATAL_ERROR "Projectile full-cancel path moved")
    endif()
    string(SUBSTRING "${source}" 0 "${i}" before)
    string(SUBSTRING "${source}" "${i}" -1 body)
    set(k "std::memset(&bullet,0,sizeof(bullet));")
    string(FIND "${body}" "${k}" at)
    if(at LESS 0)
        message(FATAL_ERROR "Projectile slot zero point missing")
    endif()
    string(REPLACE "${k}" "clear_cancelled_slot(bullet);" body "${body}")
    set(helper [=[
namespace {
void clear_cancelled_slot(BulletState& bullet){
#if defined(__arm__) && !defined(__thumb__)
    auto* dst=reinterpret_cast<unsigned char*>(&bullet);
    constexpr std::size_t bytes=sizeof(BulletState);
    if constexpr(alignof(BulletState)>=4 && bytes>=128){
        unsigned count=unsigned(bytes/128);
        asm volatile(
            "mov r2, #0\n\t"
            "mov r3, #0\n\t"
            "mov r4, #0\n\t"
            "mov r5, #0\n\t"
            "mov r6, #0\n\t"
            "mov r7, #0\n\t"
            "mov r8, #0\n\t"
            "mov r9, #0\n\t"
            "1: stmia %[dst]!, {r2-r9}\n\t"
            "stmia %[dst]!, {r2-r9}\n\t"
            "stmia %[dst]!, {r2-r9}\n\t"
            "stmia %[dst]!, {r2-r9}\n\t"
            "subs %[count], %[count], #1\n\t"
            "bne 1b"
            : [dst] "+&r"(dst), [count] "+&r"(count)
            :
            : "r2","r3","r4","r5","r6","r7","r8","r9","cc","memory");
        if constexpr(bytes%128)std::memset(dst,0,bytes%128);
        return;
    }
#endif
    std::memset(&bullet,0,sizeof(bullet));
}
}
]=])
    string(CONCAT source "${before}" "${helper}" "${body}")
        endif()
    endif()
    file(CONFIGURE OUTPUT "${game}/${unit}.cpp" CONTENT "${source}" @ONLY)
endforeach()

# Stop and hide still advance interpolation, just like the full decoder.
file(READ "${game}/AnmExecutor.cpp" executor)
string(PREPEND executor "#include <touhou_ctr/Animation.hpp>\n")
string(REPLACE "    if(!vm.currentInstruction)return true;if(vm.flag19)return false;" [=[
    const auto* instruction = vm.currentInstruction;
    if (instruction && !vm.pendingInterrupt && !vm.flag19 &&
        instruction->time <= vm.currentTimeInScript.current && instruction->instructionSize < 8)
        return decode(vm);
    return TouhouCtr::TickAnimation<20, 23>(
        instruction, vm.currentTimeInScript.current, vm.pendingInterrupt, vm.flag19,
        [&] { return decode(vm); },
        [&](bool hide) {
            if (hide)
                vm.visible = false;
            vm.stopped = true;
            vm.currentTimeInScript.decrement(1, timing);
        },
        [&] { advance(vm); });
}

bool AnmExecutor::decode(AnmVm& vm) {
]=] executor "${executor}")
set(spawn_ease_anchor "        case 4:{const auto inverse=number(1)-number(weight);weight=(inverse*number(inverse.to_float())).to_float();weight=sub(1,weight);break;}")
string(FIND "${executor}" "${spawn_ease_anchor}" spawn_ease_at)
if(spawn_ease_at LESS 0)
    message(FATAL_ERROR "Missing original quadratic ease-out")
endif()
string(REPLACE "${spawn_ease_anchor}" [=[        case 4:{
            // Keep the same subtract, multiply, and subtract roundings.
            // For binary32 w in [0,1], 1-w and its square are either
            // zero or normal, so no extended-exponent intermediate is lost.
            if(single_precision_nearest() && weight>=0.f && weight<=1.f){
                const float inverse=1.f-weight;
                const float square=inverse*inverse;
                weight=1.f-square;
            }else{
                const auto inverse=number(1)-number(weight);
                weight=(inverse*number(inverse.to_float())).to_float();
                weight=sub(1,weight);
            }
            break;
        }]=] executor "${executor}")
file(CONFIGURE OUTPUT "${game}/AnmExecutor.cpp" CONTENT "${executor}" @ONLY)
file(READ "${game}/AnmExecutor.hpp" header)
string(REPLACE "    void advance(" "    bool decode(AnmVm& vm);\n    void advance(" header "${header}")
file(CONFIGURE OUTPUT "${game}/AnmExecutor.hpp" CONTENT "${header}" @ONLY)

file(READ "${game}/BulletDrawing.cpp" drawing)
string(PREPEND drawing "#include <touhou_ctr/LaserGeometry.hpp>\n")
string(REPLACE "    const float midpoint=" [=[
    if (single_precision_nearest()) {
        const TouhouCtr::LaserGeometry beam{l.position.x, l.position.y, cosine_value, sine_value,
                                             l.start_offset, l.end_offset};
        beam.Draw<TouhouCtr::FlareFallback::NonPositive>(
            l.width, l.speed, !l.unknown599 || l.state,
            [&](float x, float y, float) {
                auto& body = l.animation[0];
                body.pos = {origin.x + x, origin.y + y, .06f};
                l.color = -1;
                actions.draw(body);
            },
            [&](float x, float y, float scale) {
                auto& cap = l.animation[1];
                cap.pos = {origin.x + x, origin.y + y, .05f};
                cap.color1 = l.animation[0].color1;
                cap.flag6 = 1;
                cap.color1.a = 255;
                cap.scale.x = cap.scale.y = scale;
                actions.draw(cap);
            });
        return;
    }
    const float midpoint=]=] drawing "${drawing}")
file(CONFIGURE OUTPUT "${game}/BulletDrawing.cpp" CONTENT "${drawing}" @ONLY)

# TH08 draws layers 0 through 3 and tests distance along the camera axis.
# Keep the original rejection tests and stable order within each layer.
if(TH08_NATIVE_STAGE_DRAW)
    file(READ "${game}/BackgroundScript.cpp" script)
    string(PREPEND script "#include <StageIndex.hpp>\n")
    string(REPLACE "s.instances=program.instances();" "s.instances=program.instances();stageIndex.Prepare(program);" script "${script}")
    file(CONFIGURE OUTPUT "${game}/BackgroundScript.cpp" CONTENT "${script}" @ONLY)
    file(READ "${game}/NativeStageObjects.cpp" stage)
    string(PREPEND stage "#include <StageIndex.hpp>\n")
    string(REPLACE "for(auto* instance=state.instances;instance->object>=0;++instance){"
        "for (const auto* instance : stageIndex.Instances(layer)) {" stage "${stage}")
    string(REPLACE "if(i8(object.layer)!=layer)continue;" "" stage "${stage}")
    file(CONFIGURE OUTPUT "${game}/NativeStageObjects.cpp" CONTENT "${stage}" @ONLY)
endif()
