function(th08_item_pool_exhausted)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/ItemPool.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "b10a02e96dbabe725f81722676675345685548c0e5438cc0037b3f915c3a7d45")
  message(FATAL_ERROR "TH08 item pool exhausted preimage changed: ItemPool.cpp")
 endif()
 string(REPLACE [==[    for(u32 i=0;i<ItemPoolState::capacity;++i){
]==] [==[    // A full non-time scan visits every slot and wraps next_index back
    // to its original value. Until a removal/reset, repeating it is inert.
    // Time orbs still use their original single-slot probe and cursor advance.
    if(type!=7 && exhausted)return overflow;
    for(u32 i=0;i<ItemPoolState::capacity;++i){
]==] s "${s}")
 string(REPLACE [==[    }return overflow;
]==] [==[    }exhausted=true;return overflow;
]==] s "${s}")
 string(REPLACE [==[void ItemPool::remove(ItemState& item){if(item.type==7)--timeOrbs;item.active=0;item.previous->next=item.next;if(item.next)item.next->previous=item.previous;if(state.tail==&item)state.tail=item.previous;}
]==] [==[void ItemPool::remove(ItemState& item){exhausted=false;if(item.type==7)--timeOrbs;item.active=0;item.previous->next=item.next;if(item.next)item.next->previous=item.previous;if(state.tail==&item)state.tail=item.previous;}
]==] s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "f149302041967b27d8b9eee15c73b2f1aaa552925be007a282db3771957e25d8")
  message(FATAL_ERROR "TH08 item pool exhausted postimage changed: ItemPool.cpp")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/ItemPool.hpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "5f0ab3c05643041ce46f60552efe0ea93fdcb8037e24228bf6f2c318045fd296")
  message(FATAL_ERROR "TH08 item pool exhausted preimage changed: ItemPool.hpp")
 endif()
 string(REPLACE [==[    ItemPoolState& state;Rng& rng;ItemPoolActions& actions; i32 timeOrbs=0;
]==] [==[    ItemPoolState& state;Rng& rng;ItemPoolActions& actions; i32 timeOrbs=0; bool exhausted=false;
]==] s "${s}")
 string(REPLACE [==[    void reset(){state.reset();timeOrbs=0;}
]==] [==[    void reset(){state.reset();timeOrbs=0;exhausted=false;}
]==] s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "9cff7fc56e15fedc02667391682a8ad4894118955518ac22ee7ecdea17db2fd3")
  message(FATAL_ERROR "TH08 item pool exhausted postimage changed: ItemPool.hpp")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
cmake_language(DEFER CALL th08_item_pool_exhausted)

# Read measured additional stage textures only during the current loading gate.
function(th08_measured_stage_cache)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/GameApplication.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "02a95bf3fd393650397b22842a6d3a2e0a62168c84a31347b2c8b73cd463bb94")
  message(FATAL_ERROR "TH08 measured stage cache preimage changed")
 endif()
 string(REPLACE "PrepareStageTextureGate(th08::AnmLibrary&,th08::TextureStore&);" "PrepareStageTextureGate(th08::AnmLibrary&,th08::TextureStore&,unsigned);" s "${s}")
 string(REPLACE "PrepareStageTextureGate(library,textures);" "PrepareStageTextureGate(library,textures,game.globals.stage);" s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "b6df8075cf40b7783c8226285daf134aadbb39d183dc330d01dcd63d614dcb41")
  message(FATAL_ERROR "TH08 measured stage cache postimage changed")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
cmake_language(DEFER CALL th08_measured_stage_cache)

# Time-orb future-instruction short path, only on exact inactive VM state.
function(th08_dense_orb_idle)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/ItemSystem.hpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "dcd8aa8d87f429fad51133ba88927b31aa7bba5d37309aa3da8fd8856077d0f5")
  message(FATAL_ERROR "TH08 dense orb idle header preimage differs")
 endif()
 string(REPLACE "#include <memory>" "#include <memory>\n#include <bit>" s "${s}")
 string(REPLACE [==[    void animation_step(AnmVm& vm)override{executor.execute(vm);failed|=executor.invalid;}]==] [==[    void animation_step(AnmVm& vm)override{
        // Script 68 is the time-orb animation. On a future instruction with
        // no live interpolation, velocity or scrolling, advance() only
        // ticks its original clock and increments the executor counter.
        // Unusual VMs and due commands preserve the original interpreter.
        const auto* instruction=vm.currentInstruction;
        if(vm.scriptIndex==68&&instruction&&!vm.pendingInterrupt&&!vm.flag19&&
           instruction->time>vm.currentTimeInScript.current&&
           !(u32(vm.interpEndTimers[0].current)|u32(vm.interpEndTimers[1].current)|
             u32(vm.interpEndTimers[2].current)|u32(vm.interpEndTimers[3].current)|
             u32(vm.interpEndTimers[4].current)|u32(vm.interpEndTimers[5].current)|u32(vm.interpEndTimers[6].current))&&
           !(std::bit_cast<u32>(vm.angleVel.x)|std::bit_cast<u32>(vm.angleVel.y)|std::bit_cast<u32>(vm.angleVel.z)|
             std::bit_cast<u32>(vm.scaleGrowth.x)|std::bit_cast<u32>(vm.scaleGrowth.y)|
             std::bit_cast<u32>(vm.uvScrollPos.x)|std::bit_cast<u32>(vm.uvScrollPos.y)|
             std::bit_cast<u32>(vm.uvScrollVel.x)|std::bit_cast<u32>(vm.uvScrollVel.y))){
            vm.currentTimeInScript.tick(executor.timing);++executor.executed;
        }else executor.execute(vm);
        failed|=executor.invalid;
    }]==] s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "188bfe058b7bf87c68f08e81f0d39ad79eefd3713e6a8d2efd1ea89d93f56a64")
  message(FATAL_ERROR "TH08 dense orb idle header postimage differs")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
cmake_language(DEFER CALL th08_dense_orb_idle)

# Use shared argument reduction only with the exact audited ARM libm.
# Other SDK versions retain the original standard library calls.
function(th08_orb_shared_trig)
 execute_process(COMMAND "${CMAKE_CXX_COMPILER}" "-march=armv6k" "-mtune=mpcore" "-mfloat-abi=hard" "-mfpu=vfp" "-print-file-name=libm.a" RESULT_VARIABLE rc OUTPUT_VARIABLE libm OUTPUT_STRIP_TRAILING_WHITESPACE)
 if(NOT rc EQUAL 0 OR NOT EXISTS "${libm}")
  message(STATUS "TH08 shared orb trig disabled: libm unavailable")
  return()
 endif()
 file(SHA256 "${libm}" hash)
 if(NOT hash STREQUAL "4acb6c48c3c5036a9d87b507d7b1dbd0b073f53eef03841824e55541997e8189")
  message(STATUS "TH08 shared orb trig disabled: unaudited libm")
  return()
 endif()
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/ItemUpdate.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(before STREQUAL "5a10366edda9b05c93039971f0e4869d046ca9e7c6e102a5136d15b5b0a92201")
  set(expected_orb_hash "963f61871e86fd74af57eb7d98349342e6557adadfafcb735069792e6ba17225")
 elseif(before STREQUAL "760290920cfcb6f9d524c053e8df4d8b43c9d4454b64bea4bfa3d55d80876b33")
  set(expected_orb_hash "c302de54938f0d274cd38b1da0d54df1b8c6c58deca8b16b7f10ab211b2814a6")
 else()
  message(FATAL_ERROR "TH08 shared orb trig preimage differs")
 endif()
 string(REPLACE [==[#include "LegacySingleProduct.inc"
]==] [==[#include "LegacySingleProduct.inc"
#if defined(__3DS__)
extern "C" int __ieee754_rem_pio2(double,double*);
extern "C" double __kernel_sin(double,double,int);
extern "C" double __kernel_cos(double,double);
#endif
]==] s "${s}")
 string(REPLACE [==[namespace {
]==] [==[namespace {
// The audited ARM libm sin/cos wrappers both perform identical argument
// reduction before calling the same kernel functions. The SDK sincos
// wrapper calls sin and cos separately. Reuse that exact reduction.
// Other platforms, small angles, and out-of-range inputs keep libm.
bool orb_direction_pair(float angle,float speed,float& vx,float& vy){
#if defined(__3DS__)
    const double a=double(angle);
    const u32 hi=u32(std::bit_cast<u64>(a)>>32)&0x7fffffffu;
    if(hi>0x3fe921fbu&&hi<=0x40100000u){
        double y[2];
        const unsigned quadrant=unsigned(__ieee754_rem_pio2(a,y))&3u;
        double c,s;
        switch(quadrant){
        case 0:c=__kernel_cos(y[0],y[1]);s=__kernel_sin(y[0],y[1],1);break;
        case 1:c=-__kernel_sin(y[0],y[1],1);s=__kernel_cos(y[0],y[1]);break;
        case 2:c=-__kernel_cos(y[0],y[1]);s=-__kernel_sin(y[0],y[1],1);break;
        default:c=__kernel_sin(y[0],y[1],1);s=-__kernel_cos(y[0],y[1]);break;
        }
        vx=single_product(c,speed);vy=single_product(s,speed);
        return true;
    }
#endif
    return false;
}
]==] s "${s}")
 string(REPLACE [==[                        p->velocity.x=single_product(std::cos(double(angle)),human.item_homing_speed);
                        p->velocity.y=single_product(std::sin(double(angle)),human.item_homing_speed);
]==] [==[                        if(p->animation.scriptIndex!=68 || !eligible ||
                           !orb_direction_pair(angle,human.item_homing_speed,p->velocity.x,p->velocity.y)){
                            p->velocity.x=single_product(std::cos(double(angle)),human.item_homing_speed);
                            p->velocity.y=single_product(std::sin(double(angle)),human.item_homing_speed);
                        }
]==] s "${s}")

 string(SHA256 after "${s}")
 if(NOT after STREQUAL expected_orb_hash)
  message(FATAL_ERROR "TH08 shared orb trig postimage differs")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
cmake_language(DEFER CALL th08_orb_shared_trig)

# Reuse invariant item draw setup across the synchronous pool draw pass.
