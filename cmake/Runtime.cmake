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

# Reuse byte-exact prepared projectile sprites within each template generation.
function(th08_prepare_volley_sprites)
 set(g "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game")
 set(p "${g}/BulletCreation.hpp")
 file(READ "${p}" h)
 set(k "    BulletManagerState& state;Rng& random;")
 string(FIND "${h}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Invalid BulletCreation ownership anchor")
 endif()
 string(REPLACE "${k}" [=[
    struct PreparedVolley {
        const BulletTemplate* type=nullptr;
        AnmLoaded* file=nullptr;
        i32 color=0;u32 spawn=0;
        alignas(AnmVm) unsigned char bytes[3][sizeof(AnmVm)];
        bool valid=false;
    };
    PreparedVolley prepared_slots[8];
public:
    void invalidate_spawn_cache() noexcept {for(auto& entry:prepared_slots)entry.valid=false;}
private:
    i32 create_impl(const BulletEmission&,i32 index,i32 layer,float aim,PreparedVolley*);
    BulletManagerState& state;Rng& random;
]=] h "${h}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${h}" @ONLY)
 set(p "${g}/BulletCreation.cpp")
 file(READ "${p}" s)
 set(k "i32 BulletCreation::create(const BulletEmission& e,i32 index,i32 layer,float aim){")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Missing create anchor")
 endif()
 string(REPLACE "${k}" [=[
i32 BulletCreation::create(const BulletEmission& e,i32 index,i32 layer,float aim){
    return create_impl(e,index,layer,aim,nullptr);
}
i32 BulletCreation::create_impl(const BulletEmission& e,i32 index,i32 layer,float aim,PreparedVolley* prepared){
]=] s "${s}")
 set(begin "    TouhouCtr::CopySpriteAnimation<0, 0>(b.sprites.animation[0], type.animation[0]);")
 set(end "        b.state=u16(spawn+1);")
 string(FIND "${s}" "${begin}" start)
 string(FIND "${s}" "${end}" finish)
 if(start LESS 0 OR finish LESS start)
  message(FATAL_ERROR "Spawn animation preparation anchors moved")
 endif()
 string(SUBSTRING "${s}" 0 "${start}" head)
 string(SUBSTRING "${s}" "${finish}" -1 tail)
 set(body [=[
    b.sprites.hitbox=type.hitbox;b.sprites.reserved_d40=type.reserved_d40;b.sprites.height=type.height;b.sprites.layer=type.layer;
    b.transform_sound=e.transform_sound;b.despawn_protection=0;
    const u32 spawn=(e.flags&2)?1:(e.flags&4)?2:(e.flags&8)?3:0;
    auto& main=b.sprites.animation[0];
    // Immutable template data and deterministic sprite palette selection are
    // reused only within this template generation. Every bullet still initializes its
    // complete VM bytes, RNG, extras, and callbacks in the original order.
    const bool compatible=prepared && single_precision_nearest();
    const bool hit=compatible && prepared->valid && prepared->type==&type &&
        prepared->file==state.animation && prepared->color==e.color && prepared->spawn==spawn;
    const auto copy_from=[&](AnmVm& vm,unsigned slot){
        TouhouCtr::CopyAnimationWords<sizeof(AnmVm)>(reinterpret_cast<unsigned char*>(&vm),prepared->bytes[slot]);
    };
    const auto copy_to=[&](const AnmVm& vm,unsigned slot){
        TouhouCtr::CopyAnimationWords<sizeof(AnmVm)>(prepared->bytes[slot],reinterpret_cast<const unsigned char*>(&vm));
    };
    if(hit){
        copy_from(main,0);copy_from(b.sprites.animation[4],1);
        if(spawn)copy_from(b.sprites.animation[spawn],2);
    }else{
        TouhouCtr::CopySpriteAnimation<0, 0>(main,type.animation[0]);
        TouhouCtr::CopySpriteAnimation<0, 0>(b.sprites.animation[4],type.animation[4]);
        const i32 sprite=wrapping_add(type.animation[0].activeSpriteIndex,e.color);
        if(main.activeSpriteIndex!=sprite&&!set_sprite(main,sprite))return 1;
        if(!set_palette(b.sprites.animation[4],type.animation[4],b,e.color))return 1;
        if(spawn){
            TouhouCtr::CopySpriteAnimation<0, 0>(b.sprites.animation[spawn],type.animation[spawn]);
            if(!set_palette(b.sprites.animation[spawn],type.animation[spawn],b,e.color))return 1;
        }
        if(compatible){
            copy_to(main,0);copy_to(b.sprites.animation[4],1);
            if(spawn)copy_to(b.sprites.animation[spawn],2);
            prepared->type=&type;prepared->file=state.animation;prepared->color=e.color;prepared->spawn=spawn;prepared->valid=true;
        }else if(prepared)prepared->valid=false;
    }
    if(spawn){
]=])
 set(s "${head}${body}${tail}")
 set(k "    bool full=false;for(i32 layer=0;layer<e.layers&&!full;++layer)for(i32 index=0;index<e.count;++index)if(create(e,index,layer,aim)){full=true;break;}")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Emit loop moved")
 endif()
 string(REPLACE "${k}" [=[
    // Prepared sprite snapshots are tied to the manager template generation.
    const u32 spawn=(e.flags&2)?1:(e.flags&4)?2:(e.flags&8)?3:0;
    auto& entry=prepared_slots[(u32(e.sprite)*17u+u32(e.color)*3u+spawn)&7u];
    const bool matching=entry.valid&&entry.type==e.type&&entry.file==state.animation&&entry.color==e.color&&entry.spawn==spawn;
    // A one-column, many-layer volley also repeats the exact sprite template.
    auto* cache=matching||e.count>=8||(e.count>=2&&e.layers>=4)||(e.count==1&&e.layers>=8)?&entry:nullptr;
    bool full=false;for(i32 layer=0;layer<e.layers&&!full;++layer)for(i32 index=0;index<e.count;++index)if(create_impl(e,index,layer,aim,cache)){full=true;break;}
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${g}/BulletSystem.cpp")
 file(READ "${p}" s)
 set(k "bool BulletSystem::initialize(AnmLoaded& file,Rng& rng){state.animation=")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Bullet System init cache generation missing")
 endif()
 string(REPLACE "${k}" "bool BulletSystem::initialize(AnmLoaded& file,Rng& rng){creation.invalidate_spawn_cache();state.animation=" s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${g}/GameRuntime.cpp")
 file(READ "${p}" s)
 set(k "void GameRuntime::reset() noexcept {")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "GameRuntime reset cache generation missing")
 endif()
 string(REPLACE "${k}" "${k}\n    bullet_creation.invalidate_spawn_cache();" s "${s}")
 set(k "    projectiles->animation=file;projectiles_loaded=")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "GameRuntime projectile load cache generation missing")
 endif()
 string(REPLACE "${k}" "    bullet_creation.invalidate_spawn_cache();\n${k}" s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_prepare_volley_sprites()

# Cache exact static item animations for a loaded resource generation.
function(th08_prepare_static_item_sprites)
 set(g "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game")
 set(p "${g}/ItemSystem.hpp")
 file(READ "${p}" s)
 set(k "    void animation(AnmVm& vm,i32 script)override{failed|=!animations.start(6,script,vm,executor);}")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Item animation hook moved")
 endif()
 string(REPLACE "${k}" [=[
    struct StaticItemAnimation {
        AnmLoaded* file=nullptr;
        AnmRawInstr* script=nullptr;
        AnmLoadedSprite* sprite=nullptr;
        i16 index=0;
        bool valid=false;
        alignas(AnmVmBase) unsigned char base[sizeof(AnmVmBase)];
    };
    StaticItemAnimation item_cache[10];
    void animation(AnmVm& vm,i32 script)override;
]=] s "${s}")
 set(k "void reset(){pool.reset();failed=false;rewards.failed=false;}")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Item pool reset hook moved")
 endif()
 string(REPLACE "${k}" "void reset(){pool.reset();failed=false;rewards.failed=false;for(auto& entry:item_cache)entry.valid=false;}" s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${g}/ItemSystem.cpp")
 file(READ "${p}" s)
 string(PREPEND s "#include <touhou_ctr/BulletSpawn.hpp>\n")
 set(k "void ItemSystem::synchronize(){")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Item sync hook moved")
 endif()
 string(REPLACE "${k}" [=[
void ItemSystem::animation(AnmVm& vm,i32 script){
    // Eligible literal sprite, optional literal color/alpha, immediately
    // static. These instructions only change the base VM and the
    // explicitly assigned derived fields; no timer advance or RNG call.
    if(script<61||script>70||!single_precision_nearest()){
        failed|=!animations.start(6,script,vm,executor);return;
    }
    auto& entry=item_cache[unsigned(script-61)];
    auto* file=animations.get(6);
    if(!file||file->numberEntriesToBeLoaded||unsigned(script)>=file->scriptCount||!file->scripts[script]){
        failed|=!animations.start(6,script,vm,executor);return;
    }
    auto* first=file->scripts[script];
    if(entry.valid&&entry.file==file&&entry.script==first&&
       entry.index>=0&&unsigned(entry.index)<file->spriteCount&&entry.sprite==&file->sprites[entry.index]){
        auto& base=static_cast<AnmVmBase&>(vm);
        TouhouCtr::CopyAnimationWords<sizeof(AnmVmBase)>(reinterpret_cast<unsigned char*>(&base),entry.base);
        vm.pos={};vm.pos2={};vm.fontWidth=vm.fontHeight=15;
        vm.scriptIndex=i16(script);vm.anmFileIndex=i16(file->anmIdx);
        vm.beginningOfScript=first;vm.currentInstruction=nullptr;
        vm.activeSpriteIndex=entry.index;vm.loadedSprite=entry.sprite;vm.timeOfLastSpriteSet=0;
        return;
    }
    entry.valid=false;
    // The resource loader validates instruction bounds and termination.
    // Fall back for every byte sequence outside the exact literal grammar.
    if(first->opcode!=3||first->time!=0||first->varMask||first->instructionSize!=12){
        failed|=!animations.start(6,script,vm,executor);return;
    }
    i32 index;std::memcpy(&index,first+1,4);
    if(index<0||unsigned(index)>=file->spriteCount||index>32767){
        failed|=!animations.start(6,script,vm,executor);return;
    }
    auto* next=reinterpret_cast<const AnmRawInstr*>(reinterpret_cast<const u8*>(first)+12);
    for(unsigned n=0;n<2 && next->time==0 && !next->varMask &&
        ((next->opcode==8 && next->instructionSize==12)||(next->opcode==9 && next->instructionSize==20));++n)
        next=reinterpret_cast<const AnmRawInstr*>(reinterpret_cast<const u8*>(next)+next->instructionSize);
    const bool eligible=next->opcode==2&&next->time==0&&!next->varMask&&next->instructionSize==8;
    const unsigned executed=executor.executed;
    const bool ok=animations.start(6,script,vm,executor);failed|=!ok;
    if(eligible&&ok&&!executor.invalid&&executor.executed==executed&&
       vm.loadedSprite==&file->sprites[index]&&vm.activeSpriteIndex==index&&vm.beginningOfScript==first&&
       !vm.currentInstruction&&vm.timeOfLastSpriteSet==0){
        const auto& base=static_cast<const AnmVmBase&>(vm);
        TouhouCtr::CopyAnimationWords<sizeof(AnmVmBase)>(entry.base,reinterpret_cast<const unsigned char*>(&base));
        entry.file=file;entry.script=first;entry.index=i16(index);entry.sprite=vm.loadedSprite;entry.valid=true;
    }
}
void ItemSystem::synchronize(){
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_prepare_static_item_sprites()

# Copy aligned deterministic projectile extra instructions without altering their bytes.
function(th08_copy_bullet_extras)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/BulletCreation.cpp")
 file(READ "${p}" s)
 set(k "    std::memcpy(b.extras,e.extras,sizeof(b.extras));")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Bullet extra copy anchor changed")
 endif()
 string(REPLACE "${k}" [=[
    // Exact aligned copy of all 18 extra instructions, even unused slots.
    static_assert(sizeof(b.extras)==sizeof(e.extras) && alignof(BulletExtra)>=4);
    static_assert(offsetof(BulletState,extras)%4==0 && offsetof(BulletEmission,extras)%4==0);
    TouhouCtr::CopyAnimationWords<sizeof(b.extras)>(reinterpret_cast<unsigned char*>(b.extras),reinterpret_cast<const unsigned char*>(e.extras));
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_copy_bullet_extras()

# Preserve both collision calls and item drops while avoiding redundant player synchronization.
function(th08_scope_cancel_bridge)
 set(g "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game")
 set(p "${g}/EnemySystem.cpp")
 file(READ "${p}" s)
 set(k "bool EnemySystem::clear_projectiles(i32 mode){publish_player();PlayerCollision::ScanScope scan(player.collision());failed|=!th08::cancel_projectiles(projectiles,mode,player.status().cancel_item,this);return !failed;}")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Enemy clear anchor changed")
 endif()
 string(REPLACE "${k}" [=[
bool EnemySystem::clear_projectiles(i32 mode){
    publish_player();
    PlayerCollision::ScanScope scan(player.collision());
    if(mode==1){
        // Every original geometry test still runs, including both repeated
        // region mutations. Only the bridge synchronization is scoped to
        // this mode-1 mass-cancel; drops retain their original publication.
        struct ScopedCancelBridge final:BulletCancelActions{
            EnemySystem& owner;
            bool seeded=false;
            explicit ScopedCancelBridge(EnemySystem& e):owner(e){}
            i32 barrier(BulletState& bullet)override{
                if(!seeded){seeded=true;return owner.barrier(bullet);}
                return owner.player.collision().barrier({bullet.position.x,bullet.position.y});
            }
            void drop(const Vec3& p,i32 kind,i32 m)override{owner.drop(p,kind,m);}
        } fast(*this);
        failed|=!th08::cancel_projectiles(projectiles,mode,player.status().cancel_item,&fast);
    }else{
        failed|=!th08::cancel_projectiles(projectiles,mode,player.status().cancel_item,this);
    }
    return !failed;
}
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_scope_cancel_bridge()

# Reuse deterministic relative fan offsets without changing absolute angles.
function(th08_cache_fan_relative_offsets)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/BulletPattern.cpp")
 file(READ "${p}" s)
 string(PREPEND s [=[#include <bit>
#include "../../../portable/numeric/SpriteNumber.hpp"
]=])
 set(k [=[        out.angle=(e.count&1)?(Extended::from_int(wrapping_add(index,1)/2)*number(e.spread)).to_float():(number(e.spread)*number(.5f)+Extended::from_int(index/2)*number(e.spread)).to_float();
        out.angle=Scalar::add(out.angle,0);if(index&1)out.angle=Scalar::mul(out.angle,-1);]=])
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Fan offset source anchor moved")
 endif()
 string(REPLACE "${k}" [=[
        {
        // The relative fan offset has no RNG or absolute-angle dependency.
        // Reuse only bit-identical finite spread/parity in the original
        // single-precision nearest context; compute all other cases normally.
        const auto relative=[&](){
            float offset=(e.count&1)?(Extended::from_int(wrapping_add(index,1)/2)*number(e.spread)).to_float():(number(e.spread)*number(.5f)+Extended::from_int(index/2)*number(e.spread)).to_float();
            offset=Scalar::add(offset,0);if(index&1)offset=Scalar::mul(offset,-1);
            return offset;
        };
        const u32 spreadBits=std::bit_cast<u32>(e.spread);
        if(e.pattern==1&&e.count>=2&&u32(index)<32u&&
           (spreadBits&0x7f800000u)!=0x7f800000u&&single_precision_nearest()){
            struct Entry{u32 spread=0,valid=0;float offsets[32];};
            static Entry cache[2]{};
            auto& entry=cache[unsigned(e.count)&1u];
            if(entry.spread!=spreadBits){entry.spread=spreadBits;entry.valid=0;}
            const u32 mask=1u<<u32(index);
            if(!(entry.valid&mask)){
                entry.offsets[index]=relative();entry.valid|=mask;
            }
            out.angle=entry.offsets[index];
        }else out.angle=relative();
        }
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_cache_fan_relative_offsets()

# Copy the original complete sprite template on projectile transformation.
function(th08_copy_transformed_template)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/BulletCreation.cpp")
 file(READ "${p}" s)
 set(k "            b.sprites=state.templates.types[e.integer_a];")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
 message(FATAL_ERROR "Full transform template copy anchor changed")
 endif()
 string(REPLACE "${k}" [=[
            // The transform assigns all five ANM VMs, hitbox and layer bytes.
            static_assert(std::is_trivially_copyable_v<BulletTemplate> && alignof(BulletTemplate)>=4);
            static_assert(sizeof(BulletTemplate)==0xd44 && offsetof(BulletState,sprites)%4==0);
            TouhouCtr::CopyAnimationWords<sizeof(BulletTemplate)>(reinterpret_cast<unsigned char*>(&b.sprites),reinterpret_cast<const unsigned char*>(&state.templates.types[e.integer_a]));
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_copy_transformed_template()

# Reuse identical ring trig values and preserve native single rounding.
function(th08_ring_paired_ellipse)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/EffectGeometry.cpp")
 file(READ "${p}" s)
 set(k "Vec2 ellipse(float angle,float x,float y){return {(cosine(angle)*number(x)).to_float(),(sine(angle)*number(y)).to_float()};}")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
 message(FATAL_ERROR "Effect ring ellipse anchor changed")
 endif()
 string(REPLACE "${k}" [=[
Vec2 ellipse(float angle,float x,float y){return {(cosine(angle)*number(x)).to_float(),(sine(angle)*number(y)).to_float()};}
struct EllipsePair {Vec2 outer,inner;};
EllipsePair ellipse_pair(float angle,float ax,float ay,float bx,float by){
    // Reuse only identical trigonometric values, not the rounded products.
    // Each vertex retains its original Extended multiply and float store.
    if(!std::isfinite(angle))return {ellipse(angle,ax,ay),ellipse(angle,bx,by)};
    const auto c=cosine(angle),s=sine(angle);
    return {{(c*number(ax)).to_float(),(s*number(ay)).to_float()},
            {(c*number(bx)).to_float(),(s*number(by)).to_float()}};
}
]=] s "${s}")
 string(PREPEND s "#include <cmath>\n")
 set(k "place(e.vertices[i],ellipse(angle,outer,outer),true);place(e.vertices[i+1],ellipse(angle,inner,inner),true);")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
 message(FATAL_ERROR "Flat ring anchor changed")
 endif()
 string(REPLACE "${k}" "const auto pair=ellipse_pair(angle,outer,outer,inner,inner);place(e.vertices[i],pair.outer,true);place(e.vertices[i+1],pair.inner,true);" s "${s}")
 string(REPLACE "place(e.vertices[i],rotate(ellipse(angle,outer,high),e.angle_y),false);place(e.vertices[i+1],rotate(ellipse(angle,inner,low),e.angle_y),false);" "const auto pair=ellipse_pair(angle,outer,high,inner,low);place(e.vertices[i],rotate(pair.outer,e.angle_y),false);place(e.vertices[i+1],rotate(pair.inner,e.angle_y),false);" s "${s}")
 string(REPLACE "place(e.vertices[i],ellipse(angle,a,a),false);place(e.vertices[i+1],ellipse(angle,b,b),false);" "const auto pair=ellipse_pair(angle,a,a,b,b);place(e.vertices[i],pair.outer,false);place(e.vertices[i+1],pair.inner,false);" s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_ring_paired_ellipse()

function(th08_ring_native_product)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/EffectGeometry.cpp")
 file(READ "${p}" s)
 string(PREPEND s "#include <bit>\n")
 string(REPLACE "namespace th08 {\nnamespace {" "namespace th08 {\n#include \"LegacySingleProduct.inc\"\nnamespace {" s "${s}")
 set(k "    const auto c=cosine(angle),s=sine(angle);")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
 message(FATAL_ERROR "Paired ellipse precision anchor changed")
 endif()
 string(REPLACE "${k}" [=[
    if(single_precision_nearest()){
        const double c=std::cos(double(angle)),s=std::sin(double(angle));
        return {{single_product(c,ax),single_product(s,ay)},
                {single_product(c,bx),single_product(s,by)}};
    }
    const auto c=cosine(angle),s=sine(angle);
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_ring_native_product()

function(th08_reset_ecl_in_place)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/EclVm.cpp")
 file(READ "${p}" s)
 string(PREPEND s "#include <memory>\n#include <type_traits>\n")
 set(k "    vm=EclVm{};vm.random=&rng;")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "ECL reset anchor changed")
 endif()
 string(REPLACE "${k}" [=[    // Start resets the entire VM. Construct the same default value in
    // its existing storage instead of moving a 21KiB temporary. Destroy
    // the old VM first so all owned asynchronous contexts are released;
    // transparent replacement preserves the EclVm object's address.
    static_assert(std::is_nothrow_destructible_v<EclVm>);
    std::destroy_at(&vm);
    std::construct_at(&vm);
    vm.random=&rng;]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_reset_ecl_in_place()

# Exact signed-zero spawn depth keeps the original position.
function(th08_spawn_zero_z)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/BulletCreation.cpp")
 file(READ "${p}" s)
 set(k "        b.position.z=(number(b.position.z)-number(Scalar::mul(b.velocity.z,4))).to_float();")
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Spawn z anchor changed")
 endif()
 string(REPLACE "${k}" [=[        // The original initializer sets z=.1f immediately before this.
        // Subtracting either IEEE signed zero is exact in every precision
        // mode; nonzero bits (including subnormals) retain the old path.
        if((std::bit_cast<u32>(b.velocity.z)&0x7fffffffu)!=0)
            b.position.z=(number(b.position.z)-number(Scalar::mul(b.velocity.z,4))).to_float();]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_spawn_zero_z()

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

# Preserve the original render-angle operations for the common bounded native path.
function(th08_bullet_draw_angle_inline)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/BulletDrawing.cpp")
 file(READ "${p}" s)
 set(k [=[    if(vm.type){vm.rotation.z=add_angle(Scalar::add(1.5707964f,b.angle),0);vm.updateRotation=true;}]=])
 string(FIND "${s}" "${k}" at)
 if(at LESS 0)
  message(FATAL_ERROR "Bullet rotation source anchor changed")
 endif()
 string(REPLACE "${k}" [=[    if(vm.type){
        constexpr float pi=3.1415927410125732f,tau=6.283185482025147f;
        const float angle=b.angle;
        if(single_precision_nearest()&&angle>=-pi&&angle<=pi){
            float r=(1.5707964f+angle)+0.f;
            if(r>pi)r-=tau;
            vm.rotation.z=r;
        }else vm.rotation.z=add_angle(Scalar::add(1.5707964f,angle),0);
        vm.updateRotation=true;
    }]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_bullet_draw_angle_inline()

# Reuse the sized pending sprite buffer instead of growing six times per quad.
function(th08_quad_preallocated_cursor)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "ae764656d860716ff51cd81ef0ce7b6574bd1fb9f3d33bb62d5fc01fc254be8f")
  message(FATAL_ERROR "Quad cursor AnmRenderer.cpp preimage changed")
 endif()
 set(k [=[    pending.reserve(6 * 4096);]=])
 string(REPLACE "${k}" [=[    pending.resize(6 * 4096);]=] s "${s}")
 set(k [=[    for (const u32 index : {0u, 1u, 2u, 1u, 2u, 3u}) pending.push_back(vertices[index]);]=])
 string(REPLACE "${k}" [=[    if(pending.size()-pending_count<6)pending.resize(std::max(pending.size()*2,pending_count+6));
    auto* dst=pending.data()+pending_count;
    dst[0]=vertices[0];dst[1]=vertices[1];dst[2]=vertices[2];
    dst[3]=vertices[1];dst[4]=vertices[2];dst[5]=vertices[3];
    pending_count+=6;]=] s "${s}")
 set(k [=[    if (pending.empty()) return;]=])
 string(REPLACE "${k}" [=[    if (!pending_count) return;]=] s "${s}")
 set(k [=[    backend.triangles(pending.data(), pending.size());
    pending.clear();]=])
 string(REPLACE "${k}" [=[    backend.triangles(pending.data(), pending_count);
    pending_count=0;]=] s "${s}")
 set(k [=[void AnmRenderer::clear() { pending.clear(); }]=])
 string(REPLACE "${k}" [=[void AnmRenderer::clear() { pending_count=0; }]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.hpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "90206416f7bc8463d799630fb77f67f326ee362c44ad86d1317178e980814392")
  message(FATAL_ERROR "Quad cursor AnmRenderer.hpp preimage changed")
 endif()
 set(k [=[#include <vector>]=])
 string(REPLACE "${k}" [=[#include <vector>
#include <span>]=] s "${s}")
 set(k [=[    u32 pending_sprites() const noexcept { return pending.size() / 6; }
    const std::vector<SpriteVertex>& pending_vertices() const noexcept { return pending; }]=])
 string(REPLACE "${k}" [=[    u32 pending_sprites() const noexcept { return pending_count / 6; }
    std::span<const SpriteVertex> pending_vertices() const noexcept { return {pending.data(),pending_count}; }]=] s "${s}")
 set(k [=[    std::vector<SpriteVertex> pending;]=])
 string(REPLACE "${k}" [=[    std::vector<SpriteVertex> pending;
    std::size_t pending_count=0;]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_quad_preallocated_cursor()

# Reuse the two repeated vertices when converting explicit screen quad packets.
function(th08_screen_quad_reuse)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "ace07cc4f9bdbd5805275a0e35e44c1bdfb0b26af0b496125371a6d82519996e")
  message(FATAL_ERROR "Quad cursor AnmRenderer.cpp preimage changed")
 endif()
 set(k [=[    backend.triangles(pending.data(), pending_count);]=])
 string(REPLACE "${k}" [=[    backend.quad_triangles(pending.data(), pending_count);]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.hpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "daf70134af9524077067b348791e377a237796ed46bbc831e1a517230ac118db")
  message(FATAL_ERROR "Quad cursor AnmRenderer.hpp preimage changed")
 endif()
 set(k [=[enum class VertexFormat : u32 { World, ColoredWorld, Screen, Untextured };]=])
 string(REPLACE "${k}" [=[enum class VertexFormat : u32 { World, ColoredWorld, Screen, Untextured
#ifdef __3DS__
    , ScreenQuad
#endif
};]=] s "${s}")
 set(k [=[    virtual void triangles(const SpriteVertex* vertices, u32 count) = 0;]=])
 string(REPLACE "${k}" [=[    virtual void triangles(const SpriteVertex* vertices, u32 count) = 0;
    // Explicit six-vertex packets in 0,1,2,1,2,3 order.
    void quad_triangles(const SpriteVertex* vertices,u32 count) {
#ifdef __3DS__
        draw(Primitive::Triangles,VertexFormat::ScreenQuad,vertices,count);
#else
        triangles(vertices,count);
#endif
    }]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_screen_quad_reuse()

# Store diagonal native rectangle packets; use the shared rectangle writer.
function(th08_tagged_axis_packet)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "eba1135f6ebd63394ee5737f4d9face7827722a6586ef291b7eecb5da848ab99")
  message(FATAL_ERROR "Tagged axis AnmRenderer.cpp preimage changed")
 endif()
 set(k [=[
AnmRenderer::AnmRenderer(SpriteBackend& output) : backend(output) {
    pending.resize(6 * 4096);
    view_matrix.identity(); projection_matrix.identity(); last_world_matrix.identity();
    for (u32 i=0;i<4;++i) {
]=])
 string(REPLACE "${k}" [=[
AnmRenderer::AnmRenderer(SpriteBackend& output) : backend(output) {
#if defined(__3DS__)
    pending.resize(4096);
#else
    pending.resize(6 * 4096);
#endif
    view_matrix.identity(); projection_matrix.identity(); last_world_matrix.identity();
    for (u32 i=0;i<4;++i) {
]=] s "${s}")
 set(k [=[    }
    set_state(vm);
    add_quad(spriteQuad);
    return 0;
}
]=])
 string(REPLACE "${k}" [=[    }
    set_state(vm);
    add_quad(spriteQuad, (flags & AxisAlignedQuad) && !(flags & 2));
    return 0;
}
]=] s "${s}")
 set(k [=[}

void AnmRenderer::add_quad(const SpriteVertex* vertices) {
    if(pending.size()-pending_count<6)pending.resize(std::max(pending.size()*2,pending_count+6));
    auto* dst=pending.data()+pending_count;
]=])
 string(REPLACE "${k}" [=[}

void AnmRenderer::add_quad(const SpriteVertex* vertices,bool axis_aligned) {
#if defined(__3DS__)
    if(pending_count==pending.size())pending.resize(std::max(pending.size()*2,pending_count+1));
    auto& packet=pending[pending_count++];
    packet.axis_aligned=axis_aligned;
    packet.corners[0]=vertices[0];packet.corners[3]=vertices[3];
    if(!axis_aligned){packet.corners[1]=vertices[1];packet.corners[2]=vertices[2];}
#else
    if(pending.size()-pending_count<6)pending.resize(std::max(pending.size()*2,pending_count+6));
    auto* dst=pending.data()+pending_count;
]=] s "${s}")
 set(k [=[    dst[3]=vertices[1];dst[4]=vertices[2];dst[5]=vertices[3];
    pending_count+=6;
}

]=])
 string(REPLACE "${k}" [=[    dst[3]=vertices[1];dst[4]=vertices[2];dst[5]=vertices[3];
    pending_count+=6;
#endif
}

]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.hpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "6cd930df566f5d36d971151a6395967dfbd506cd623f850037a6a1403203bd8e")
  message(FATAL_ERROR "Tagged axis AnmRenderer.hpp preimage changed")
 endif()
 set(k [=[};
static_assert(sizeof(SpriteVertex) == 28);
struct UntexturedVertex { Vec3 pos; float reciprocal_w=1; u32 color=0xffffffff; };
struct WorldVertex { Vec3 pos; Vec2 uv; };
]=])
 string(REPLACE "${k}" [=[};
static_assert(sizeof(SpriteVertex) == 28);
#if defined(__3DS__)
// Explicit native packet: two diagonal corners suffice for an axis-aligned
// quad with equal color/depth; other quads carry all four corners.
struct NativeScreenQuad { SpriteVertex corners[4]; bool axis_aligned; };
#endif
struct UntexturedVertex { Vec3 pos; float reciprocal_w=1; u32 color=0xffffffff; };
struct WorldVertex { Vec3 pos; Vec2 uv; };
]=] s "${s}")
 set(k [=[    virtual void write_depth(bool enabled) = 0;
    virtual void triangles(const SpriteVertex* vertices, u32 count) = 0;
    // Explicit six-vertex packets in 0,1,2,1,2,3 order.
    void quad_triangles(const SpriteVertex* vertices,u32 count) {
#ifdef __3DS__
        draw(Primitive::Triangles,VertexFormat::ScreenQuad,vertices,count);
#else
        triangles(vertices,count);
#endif
    }
    virtual void transform(MatrixParameter kind,const Matrix4& matrix) = 0;
    virtual void set_viewport(const Viewport& viewport) = 0;
]=])
 string(REPLACE "${k}" [=[    virtual void write_depth(bool enabled) = 0;
    virtual void triangles(const SpriteVertex* vertices, u32 count) = 0;
#ifdef __3DS__
    void quad_triangles(const NativeScreenQuad* packets,u32 count) {
        draw(Primitive::Triangles,VertexFormat::ScreenQuad,packets,count);
    }
#else
    void quad_triangles(const SpriteVertex* vertices,u32 count) {
        triangles(vertices,count);
    }
#endif
    virtual void transform(MatrixParameter kind,const Matrix4& matrix) = 0;
    virtual void set_viewport(const Viewport& viewport) = 0;
]=] s "${s}")
 set(k [=[    i32 draw_inner(AnmVm& vm, u32 flags);
    void set_state(AnmVm& vm);
    void add_quad(const SpriteVertex* vertices);
    void flush();
    void set_viewport(const Viewport& value) { flush(); viewport=value; backend.set_viewport(viewport); }
]=])
 string(REPLACE "${k}" [=[    i32 draw_inner(AnmVm& vm, u32 flags);
    void set_state(AnmVm& vm);
    void add_quad(const SpriteVertex* vertices,bool axis_aligned=false);
    void flush();
    void set_viewport(const Viewport& value) { flush(); viewport=value; backend.set_viewport(viewport); }
]=] s "${s}")
 set(k [=[    void draw_depth_mask(const UntexturedVertex* vertices,u32 count);
    void clear();
    u32 pending_sprites() const noexcept { return pending_count / 6; }
    std::span<const SpriteVertex> pending_vertices() const noexcept { return {pending.data(),pending_count}; }

    static void translate_rotation(SpriteVertex& vertex, float x, float y,
]=])
 string(REPLACE "${k}" [=[    void draw_depth_mask(const UntexturedVertex* vertices,u32 count);
    void clear();
    u32 pending_sprites() const noexcept {
#if defined(__3DS__)
        return pending_count;
#else
        return pending_count / 6;
#endif
    }
#if defined(__3DS__)
    std::span<const NativeScreenQuad> pending_packets() const noexcept { return {pending.data(),pending_count}; }
#else
    std::span<const SpriteVertex> pending_vertices() const noexcept { return {pending.data(),pending_count}; }
#endif

    static void translate_rotation(SpriteVertex& vertex, float x, float y,
]=] s "${s}")
 set(k [=[private:
    SpriteBackend& backend;
    std::vector<SpriteVertex> pending;
    std::size_t pending_count=0;
    bool drawable(const AnmVm& vm) const noexcept;
]=])
 string(REPLACE "${k}" [=[private:
    SpriteBackend& backend;
#if defined(__3DS__)
    std::vector<NativeScreenQuad> pending;
#else
    std::vector<SpriteVertex> pending;
#endif
    std::size_t pending_count=0;
    bool drawable(const AnmVm& vm) const noexcept;
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_tagged_axis_packet()

# Native score glyph runs: retain original centered geometry and fallback.
function(th08_center_glyph_run)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "7a717a05a10eec7f3b84fb26bb65c405d06147925446065d095dea62113445ff")
  message(FATAL_ERROR "Center glyph run preimage changed: AnmRenderer.cpp")
 endif()
 set(k [=[// the MIT reference credited in cpp/licenses/th08-reference-MIT.txt.
#include "AnmRenderer.hpp"
#include "GameMath.hpp"
#include "GraphicsMath.hpp"
]=])
 string(REPLACE "${k}" [=[// the MIT reference credited in cpp/licenses/th08-reference-MIT.txt.
#include "AnmRenderer.hpp"
#include "AnmExecutor.hpp"
#include "GameMath.hpp"
#include "GraphicsMath.hpp"
]=] s "${s}")
 set(k [=[    return draw_inner(vm, (round ? 1 : 0) | AxisAlignedQuad);
}

void AnmRenderer::translate_rotation(SpriteVertex& vertex, float x, float y,
]=])
 string(REPLACE "${k}" [=[    return draw_inner(vm, (round ? 1 : 0) | AxisAlignedQuad);
}

#if defined(__3DS__)
namespace {
bool glyph_positive_bound(float v,float high){
    constexpr auto minimum=std::bit_cast<u32>(0x1p-20f);
    return std::bit_cast<u32>(v)-minimum<=std::bit_cast<u32>(high)-minimum;
}
bool glyph_coord_bound(float value){
    constexpr auto lo=std::bit_cast<u32>(0x1p-20f),hi=std::bit_cast<u32>(1024.f);
    const auto mag=std::bit_cast<u32>(value)&0x7fffffffu;
    return mag==0||mag-lo<=hi-lo;
}
float glyph_snap(float value){return TouhouCtr::RoundPixel(value)-.5f;}
float glyph_uv(float value){return (std::bit_cast<u32>(value)<<1)==0?0.f:value;}
}
void AnmRenderer::prepare_anchored_glyphs(const AnmVm& vm,AnmLoaded* file,float sx,float sy,AnchoredGlyphTable& table){
    table.valid=false;
    if(!file||!vm.visible||!vm.flag1||vm.anchor!=0||shake.x!=0||shake.y!=0||
       std::bit_cast<u32>(vm.uvScrollPos.x)!=0||std::bit_cast<u32>(vm.uvScrollPos.y)!=0||
       !single_precision_nearest()||!glyph_positive_bound(sx,16.f)||!glyph_positive_bound(sy,16.f)||
       !glyph_positive_bound(vm.spriteSize.y,512.f))return;
    table.halfHeight=(vm.spriteSize.y*sy)*.5f;
    bool first=true;
    for(unsigned i=0;i<32&&i<file->spriteCount;++i){
        auto& g=table.glyphs[i];auto& sprite=file->sprites[i];
        if(!glyph_positive_bound(sprite.widthPx,512.f))continue;
        if(first){table.texture=sprite.texture;first=false;}
        if(sprite.texture!=table.texture)continue;
        g.sprite=&sprite;g.halfWidth=(sprite.widthPx*sx)*.5f;
        g.u0=glyph_uv(sprite.uvStart.x);g.u1=glyph_uv(sprite.uvEnd.x);
        g.v0=glyph_uv(sprite.uvStart.y);g.v1=glyph_uv(sprite.uvEnd.y);
    }
    table.valid=!first;
}
bool AnmRenderer::draw_anchored_glyph_run(AnmVm& vm,const AnchoredGlyphTable& table,const u8* text,u32 count,u32 base,u8 alpha){
    if(!table.valid||!alpha||count==0||count>12||!glyph_coord_bound(vm.pos.x)||!glyph_coord_bound(vm.pos.y))return false;
    const auto rightLimit=viewport.x+viewport.width,bottomLimit=viewport.y+viewport.height;
    if(viewport.x>0x1000000||viewport.y>0x1000000||rightLimit>0x1000000||bottomLimit>0x1000000)return false;
    const AnchoredGlyph* glyphs[12];
    for(unsigned n=0;n<count;++n){
        const unsigned i=base+text[count-1-n];
        if(i>=32||!table.glyphs[i].sprite)return false;
        glyphs[n]=&table.glyphs[i];
    }
    vm.color1.a=alpha;
    const u32 color=vm_color(vm);
    const float top=glyph_snap(vm.pos.y-table.halfHeight),bottom=glyph_snap(table.halfHeight+vm.pos.y);
    const bool yVisible=!(bottom<float(viewport.y)||float(bottomLimit)<top);
    bool submitted=false;
    float x=vm.pos.x,left=0,right=0;
    for(unsigned n=0;n<count;++n){
        const auto& g=*glyphs[n];
        left=glyph_snap(x-g.halfWidth);right=glyph_snap(g.halfWidth+x);
        if(yVisible&&!(right<float(viewport.x)||float(rightLimit)<left)){
            if(!submitted){
                if(current_texture!=table.texture){current_texture=table.texture;flush();backend.bind_texture(current_texture);}
                if(current_shader!=1){flush();current_shader=1;}
                set_state(vm);submitted=true;
            }else ++state_changes;
            // NativeRect packet reads exactly diagonal corners 0 and 3.
            // Complete the remaining public quad fields after the run.
            spriteQuad[0].pos={left,top,vm.pos.z};spriteQuad[3].pos={right,bottom,vm.pos.z};
            spriteQuad[0].uv={g.u0,g.v0};spriteQuad[3].uv={g.u1,g.v1};
            spriteQuad[0].color=spriteQuad[3].color=color;
            add_quad(spriteQuad,true);
        }
        x+=8.f;
    }
    const auto& last=*glyphs[count-1];
    vm.loadedSprite=last.sprite;vm.spriteSize.x=last.sprite->widthPx;vm.pos.x=x;
    spriteQuad[0].pos={left,top,vm.pos.z};spriteQuad[1].pos={right,top,vm.pos.z};
    spriteQuad[2].pos={left,bottom,vm.pos.z};spriteQuad[3].pos={right,bottom,vm.pos.z};
    spriteQuad[0].uv={last.u0,last.v0};spriteQuad[1].uv={last.u1,last.v0};
    spriteQuad[2].uv={last.u0,last.v1};spriteQuad[3].uv={last.u1,last.v1};
    if(submitted)for(auto& vertex:spriteQuad)vertex.color=color;
    return true;
}
#endif

void AnmRenderer::translate_rotation(SpriteVertex& vertex, float x, float y,
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.hpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "b7b483d0f26a71bbb2d3f441f47910b014e5748f9c6fa2005b58da4643452690")
  message(FATAL_ERROR "Center glyph run preimage changed: AnmRenderer.hpp")
 endif()
 set(k [=[
    i32 draw_no_rotation(AnmVm& vm, bool round = true);
    i32 draw_2d(AnmVm& vm, bool no_round = false);
    Matrix4 world_matrix(AnmVm& vm);
]=])
 string(REPLACE "${k}" [=[
    i32 draw_no_rotation(AnmVm& vm, bool round = true);
#if defined(__3DS__)
    struct AnchoredGlyph {
        AnmLoadedSprite* sprite=nullptr;
        float halfWidth=0,u0=0,u1=0,v0=0,v1=0;
    };
    struct AnchoredGlyphTable {
        AnchoredGlyph glyphs[32];
        float halfHeight=0;
        u32 texture=0;
        bool valid=false;
    };
    void prepare_anchored_glyphs(const AnmVm& vm,AnmLoaded* file,float sx,float sy,AnchoredGlyphTable& table);
    bool draw_anchored_glyph_run(AnmVm& vm,const AnchoredGlyphTable& table,const u8* text,u32 count,u32 base,u8 alpha);
#endif
    i32 draw_2d(AnmVm& vm, bool no_round = false);
    Matrix4 world_matrix(AnmVm& vm);
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AsciiManager.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "2b024e2f716597756bb442137f63e76f3eefc8148994c9fcb2ee4834a8c92c37")
  message(FATAL_ERROR "Center glyph run preimage changed: AsciiManager.cpp")
 endif()
 set(k [=[    auto& s=state;overlay.begin(!c.fog_disabled);
    auto& small=s.small_score_text;
    for(const auto& p:s.score_popups)if(p.in_use){
        // Each digit advances by 8; the bounded start and at most 255
]=])
 string(REPLACE "${k}" [=[    auto& s=state;overlay.begin(!c.fog_disabled);
    auto& small=s.small_score_text;
#if defined(__3DS__)
    AnmRenderer::AnchoredGlyphTable glyphTable{};
    renderer.prepare_anchored_glyphs(small,s.ascii,s.scale_x,s.scale_y,glyphTable);
#endif
    for(const auto& p:s.score_popups)if(p.in_use){
        // Each digit advances by 8; the bounded start and at most 255
]=] s "${s}")
 set(k [=[        small.pos.x=nativePosition?p.position.x-float(p.characters*4):(number(p.position.x)-integer(p.characters*4)).to_float();
small.pos.y=p.position.y;small.color1.d3dColor=p.color;small.scale={s.scale_x,s.scale_y};
        const i32 alpha=popup_alpha(c.player,p.position);for(i32 i=p.characters-1;i>=0;--i){direct_sprite(small,p.text[i]+(p.timer.current<52?0:p.timer.current<56?11:21));small.color1.a=u8(alpha);
            if(small.loadedSprite)small.spriteSize.x=small.loadedSprite->widthPx;renderer.draw_no_rotation(small);small.pos.x=nativePosition?small.pos.x+8.f:add(small.pos.x,8);}}
    if(s.blindness_color){
]=])
 string(REPLACE "${k}" [=[        small.pos.x=nativePosition?p.position.x-float(p.characters*4):(number(p.position.x)-integer(p.characters*4)).to_float();
small.pos.y=p.position.y;small.color1.d3dColor=p.color;small.scale={s.scale_x,s.scale_y};
        const i32 alpha=popup_alpha(c.player,p.position);
        const i32 digitBase=p.timer.current<52?0:p.timer.current<56?11:21;
#if defined(__3DS__)
        if(nativePosition&&renderer.draw_anchored_glyph_run(small,glyphTable,p.text,p.characters,u32(digitBase),u8(alpha)))continue;
#endif
        for(i32 i=p.characters-1;i>=0;--i){direct_sprite(small,p.text[i]+digitBase);small.color1.a=u8(alpha);
            if(small.loadedSprite)small.spriteSize.x=small.loadedSprite->widthPx;renderer.draw_no_rotation(small);small.pos.x=nativePosition?small.pos.x+8.f:add(small.pos.x,8);}}
    if(s.blindness_color){
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_center_glyph_run()

# Bounded native item sprite rectangles, retaining fallback and ordered render state.
function(th08_item_rect)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "bccdf3acf3a7a828babfbd94688608f1aa94cf4e261129b62134b9359eefca42")
  message(FATAL_ERROR "Item rectangle preimage changed: AnmRenderer.cpp")
 endif()
 string(REPLACE [=[i32 AnmRenderer::draw_2d(AnmVm& vm, bool no_round) {
]=] [=[i32 AnmRenderer::draw_item(AnmVm& vm){
#if defined(__3DS__)
    // Fast exact rectangular path for bounded, unrotated item sprites.
    // Nonstandard animation, arithmetic and scroll states use draw_2d.
    if(!drawable(vm))return -1;
    if(vm.rotation.z!=0||!vm.loadedSprite||shake.x!=0||shake.y!=0||
       std::bit_cast<u32>(vm.uvScrollPos.x)!=0||std::bit_cast<u32>(vm.uvScrollPos.y)!=0||
       !single_precision_nearest()||
       !glyph_positive_bound(vm.spriteSize.x,512.f)||!glyph_positive_bound(vm.spriteSize.y,512.f)||
       !glyph_positive_bound(vm.scale.x,16.f)||!glyph_positive_bound(vm.scale.y,16.f)||
       !glyph_coord_bound(vm.pos.x)||!glyph_coord_bound(vm.pos.y))
        return draw_2d(vm);
    const auto rightLimit=viewport.x+viewport.width,bottomLimit=viewport.y+viewport.height;
    if(viewport.x>0x1000000||viewport.y>0x1000000||rightLimit>0x1000000||bottomLimit>0x1000000)
        return draw_2d(vm);
    const float w=(vm.spriteSize.x*vm.scale.x)*.5f,h=(vm.spriteSize.y*vm.scale.y)*.5f;
    const float left=glyph_snap((vm.anchor&1)?vm.pos.x:vm.pos.x-w);
    const float right=glyph_snap((vm.anchor&1)?(w+vm.pos.x)+w:w+vm.pos.x);
    const float top=glyph_snap((vm.anchor&2)?vm.pos.y:vm.pos.y-h);
    const float bottom=glyph_snap((vm.anchor&2)?(h+vm.pos.y)+h:h+vm.pos.y);
    const auto& sprite=*vm.loadedSprite;
    const float u0=glyph_uv(sprite.uvStart.x),u1=glyph_uv(sprite.uvEnd.x);
    const float v0=glyph_uv(sprite.uvStart.y),v1=glyph_uv(sprite.uvEnd.y);
    spriteQuad[0].pos={left,top,vm.pos.z};spriteQuad[1].pos={right,top,vm.pos.z};
    spriteQuad[2].pos={left,bottom,vm.pos.z};spriteQuad[3].pos={right,bottom,vm.pos.z};
    spriteQuad[0].uv={u0,v0};spriteQuad[1].uv={u1,v0};
    spriteQuad[2].uv={u0,v1};spriteQuad[3].uv={u1,v1};
    if(right<float(viewport.x)||bottom<float(viewport.y)||float(rightLimit)<left||float(bottomLimit)<top)
        return 0;
    if(current_texture!=sprite.texture){current_texture=sprite.texture;flush();backend.bind_texture(current_texture);}
    if(current_shader!=1){flush();current_shader=1;}
    const u32 color=vm_color(vm);
    for(auto& vertex:spriteQuad)vertex.color=color;
    set_state(vm);
    add_quad(spriteQuad,true);
    return 0;
#else
    return draw_2d(vm);
#endif
}

i32 AnmRenderer::draw_2d(AnmVm& vm, bool no_round) {
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.hpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "a5ec7b3d8a6962e3cd80f87b2f6aa876eb9ef7077924e2aabba645be4d7416ac")
  message(FATAL_ERROR "Item rectangle preimage changed: AnmRenderer.hpp")
 endif()
 string(REPLACE [=[    i32 draw_2d(AnmVm& vm, bool no_round = false);
]=] [=[    i32 draw_item(AnmVm& vm);
    i32 draw_2d(AnmVm& vm, bool no_round = false);
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/ItemSystem.hpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "b2d66e217a078a7eb5f5e5ee5562d77e6e389ce60c5e4e84330a9acab4d1cdaf")
  message(FATAL_ERROR "Item rectangle preimage changed: ItemSystem.hpp")
 endif()
 string(REPLACE [=[    void draw(AnmVm& vm)override{renderer.draw_2d(vm);}
]=] [=[    void draw(AnmVm& vm)override{renderer.draw_item(vm);}
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_item_rect()

# Native bounded regular-glow arithmetic; ambient and tall remain unchanged.
function(th08_glow_advance)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/EffectSpace.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "313950fc788dd6b85f1b4ef892bca94d319377849a3ee2f82841d15d22ee30b3")
  message(FATAL_ERROR "Regular glow preimage changed")
 endif()
 string(REPLACE [=[#include "GraphicsMath.hpp"
]=] [=[#include "GraphicsMath.hpp"
#include "../../../portable/numeric/SpriteNumber.hpp"
]=] s "${s}")
 string(REPLACE [=[i32 EffectSpace::glow_step(EffectState& e,bool tall){
    if(!advance(e))return 0;
]=] [=[i32 EffectSpace::glow_step(EffectState& e,bool tall){
#if defined(__3DS__)
    // Regular glow particles are the measured dense path. Tall glows and
    // ambient particles keep advance() unchanged, as do non-native modes.
    if(!tall&&single_precision_nearest()&&touhou::numeric::sprite_range({
       e.velocity.x,e.velocity.y,e.velocity.z,e.acceleration.x,e.acceleration.y,e.acceleration.z,
       e.world_position.x,e.world_position.y,e.world_position.z,
       environment.camera.position.x,environment.camera.position.y,environment.camera.position.z})){
        e.velocity={e.velocity.x+e.acceleration.x,e.velocity.y+e.acceleration.y,e.velocity.z+e.acceleration.z};
        e.world_position={e.world_position.x+e.velocity.x,e.world_position.y+e.velocity.y,e.world_position.z+e.velocity.z};
        e.position=e.world_position;
        Vec3 v{e.position.x-environment.camera.position.x,e.position.y-environment.camera.position.y,e.position.z-environment.camera.position.z};
        GraphicsMath::normalize(v,v);
        const auto& direction=environment.camera.unused24;
        const float alignment=touhou::numeric::sprite_range({v.x,v.y,v.z,direction.x,direction.y,direction.z})?
            ((direction.x*v.x+direction.y*v.y)+direction.z*v.z):dot(direction,v).to_float();
        if(!(alignment>=.94f))return 0;
    }else
#endif
    if(!advance(e))return 0;
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_glow_advance()

# Exact nearest-even pixel snap for bounded item rendering, game specific.
function(th08_item_draw_bounded_snap)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "b5e6a801ec52c73ebadf5aa1d36bea18272c8763ddeb72c84cdbb5f85efc4187")
  message(FATAL_ERROR "Item bounded snap preimage changed")
 endif()
 string(REPLACE [=[i32 AnmRenderer::draw_item(AnmVm& vm){
#if defined(__3DS__)
    // Fast exact rectangular path for bounded, unrotated item sprites.
    // Nonstandard animation, arithmetic and scroll states use draw_2d.
    if(!drawable(vm))return -1;
    if(vm.rotation.z!=0||!vm.loadedSprite||shake.x!=0||shake.y!=0||
       std::bit_cast<u32>(vm.uvScrollPos.x)!=0||std::bit_cast<u32>(vm.uvScrollPos.y)!=0||
       !single_precision_nearest()||
       !glyph_positive_bound(vm.spriteSize.x,512.f)||!glyph_positive_bound(vm.spriteSize.y,512.f)||
       !glyph_positive_bound(vm.scale.x,16.f)||!glyph_positive_bound(vm.scale.y,16.f)||
       !glyph_coord_bound(vm.pos.x)||!glyph_coord_bound(vm.pos.y))
        return draw_2d(vm);
    const auto rightLimit=viewport.x+viewport.width,bottomLimit=viewport.y+viewport.height;
    if(viewport.x>0x1000000||viewport.y>0x1000000||rightLimit>0x1000000||bottomLimit>0x1000000)
        return draw_2d(vm);
    const float w=(vm.spriteSize.x*vm.scale.x)*.5f,h=(vm.spriteSize.y*vm.scale.y)*.5f;
    const float left=glyph_snap((vm.anchor&1)?vm.pos.x:vm.pos.x-w);
    const float right=glyph_snap((vm.anchor&1)?(w+vm.pos.x)+w:w+vm.pos.x);
    const float top=glyph_snap((vm.anchor&2)?vm.pos.y:vm.pos.y-h);
    const float bottom=glyph_snap((vm.anchor&2)?(h+vm.pos.y)+h:h+vm.pos.y);
    const auto& sprite=*vm.loadedSprite;
    const float u0=glyph_uv(sprite.uvStart.x),u1=glyph_uv(sprite.uvEnd.x);
    const float v0=glyph_uv(sprite.uvStart.y),v1=glyph_uv(sprite.uvEnd.y);
    spriteQuad[0].pos={left,top,vm.pos.z};spriteQuad[1].pos={right,top,vm.pos.z};
    spriteQuad[2].pos={left,bottom,vm.pos.z};spriteQuad[3].pos={right,bottom,vm.pos.z};
    spriteQuad[0].uv={u0,v0};spriteQuad[1].uv={u1,v0};
    spriteQuad[2].uv={u0,v1};spriteQuad[3].uv={u1,v1};
    if(right<float(viewport.x)||bottom<float(viewport.y)||float(rightLimit)<left||float(bottomLimit)<top)
        return 0;
    if(current_texture!=sprite.texture){current_texture=sprite.texture;flush();backend.bind_texture(current_texture);}
    if(current_shader!=1){flush();current_shader=1;}
    const u32 color=vm_color(vm);
    for(auto& vertex:spriteQuad)vertex.color=color;
    set_state(vm);
    add_quad(spriteQuad,true);
    return 0;
#else
    return draw_2d(vm);
#endif
}

]=] [=[i32 AnmRenderer::draw_item(AnmVm& vm){
#if defined(__3DS__)
    // Fast exact rectangular path for bounded, unrotated item sprites.
    // Nonstandard animation, arithmetic and scroll states use draw_2d.
    if(!drawable(vm))return -1;
    if(vm.rotation.z!=0||!vm.loadedSprite||shake.x!=0||shake.y!=0||
       std::bit_cast<u32>(vm.uvScrollPos.x)!=0||std::bit_cast<u32>(vm.uvScrollPos.y)!=0||
       !single_precision_nearest()||
       !glyph_positive_bound(vm.spriteSize.x,512.f)||!glyph_positive_bound(vm.spriteSize.y,512.f)||
       !glyph_positive_bound(vm.scale.x,16.f)||!glyph_positive_bound(vm.scale.y,16.f)||
       !glyph_coord_bound(vm.pos.x)||!glyph_coord_bound(vm.pos.y))
        return draw_2d(vm);
    const auto rightLimit=viewport.x+viewport.width,bottomLimit=viewport.y+viewport.height;
    if(viewport.x>0x1000000||viewport.y>0x1000000||rightLimit>0x1000000||bottomLimit>0x1000000)
        return draw_2d(vm);
    // After the coordinate/size bounds above, every edge is in
    // [-9216,9216]. An even bias in the middle of the unit-ULP interval
    // rounds both positive and negative edges to nearest-even directly.
    // Signed zero is irrelevant after the exact -0.5 pixel offset.
    const auto item_snap=[](float edge){
        constexpr float bias=0x1.8p23f;
        return ((edge+bias)-bias)-.5f;
    };
    const float w=(vm.spriteSize.x*vm.scale.x)*.5f,h=(vm.spriteSize.y*vm.scale.y)*.5f;
    const float left=item_snap((vm.anchor&1)?vm.pos.x:vm.pos.x-w);
    const float right=item_snap((vm.anchor&1)?(w+vm.pos.x)+w:w+vm.pos.x);
    const float top=item_snap((vm.anchor&2)?vm.pos.y:vm.pos.y-h);
    const float bottom=item_snap((vm.anchor&2)?(h+vm.pos.y)+h:h+vm.pos.y);
    const auto& sprite=*vm.loadedSprite;
    const float u0=glyph_uv(sprite.uvStart.x),u1=glyph_uv(sprite.uvEnd.x);
    const float v0=glyph_uv(sprite.uvStart.y),v1=glyph_uv(sprite.uvEnd.y);
    spriteQuad[0].pos={left,top,vm.pos.z};spriteQuad[1].pos={right,top,vm.pos.z};
    spriteQuad[2].pos={left,bottom,vm.pos.z};spriteQuad[3].pos={right,bottom,vm.pos.z};
    spriteQuad[0].uv={u0,v0};spriteQuad[1].uv={u1,v0};
    spriteQuad[2].uv={u0,v1};spriteQuad[3].uv={u1,v1};
    if(right<float(viewport.x)||bottom<float(viewport.y)||float(rightLimit)<left||float(bottomLimit)<top)
        return 0;
    if(current_texture!=sprite.texture){current_texture=sprite.texture;flush();backend.bind_texture(current_texture);}
    if(current_shader!=1){flush();current_shader=1;}
    const u32 color=vm_color(vm);
    for(auto& vertex:spriteQuad)vertex.color=color;
    set_state(vm);
    add_quad(spriteQuad,true);
    return 0;
#else
    return draw_2d(vm);
#endif
}

]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
th08_item_draw_bounded_snap()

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

# Upload measured opening sheets before the stage loading gate releases.
function(th08_stage_loading_textures)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/GameApplication.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 actual "${s}")
 if(NOT actual STREQUAL "cd9834d226709252a1fc31c7d207acd9934297c73abea1e2a3c6810e57dfe623")
  message(FATAL_ERROR "Stage loading texture preimage changed")
 endif()
 string(REPLACE [=[#include <Menu.hpp>
#include <Practice.hpp>
#include "GameApplication.hpp"
#include <algorithm>
#include <cstdio>
namespace th08 {
namespace {
u32 flag_bits(const TitleGameFlags& flags){u32 value;std::memcpy(&value,&flags,4);return value;}
void set_flags(TitleGameFlags& flags,u32 value){std::memcpy(&flags,&value,4);}
std::string replay_path(i32 slot){char path[64];std::snprintf(path,sizeof(path),"replay/th8_%02d.rpy",slot);return path;}
}
GameApplication::GameApplication(ApplicationPlatform& p,SpriteBackend& backend)
 :platform(p),library(textures),renderer(backend),animations(session.random),ascii(animations,renderer,p),screen(chain,renderer,session.random),loading(library,animations,renderer,ascii,loading_io),statistics(ascii,p),supervisor(renderer,supervisor_io),
 title(session,library,renderer,ascii,ascii_context,p,screen,title_io),game(session,textures,library,renderer,game_io,&chain,&ascii),results(session,library,renderer,ascii,p,result_io),music(animations,renderer,ascii,p,music_io),ending(library,animations,renderer,p,ending_io){}
AnmLoaded* GameApplication::load_animation(i32 slot,const char* path){const auto bytes=platform.read(path);return library.load(slot,bytes.data(),bytes.size());}
bool GameApplication::initialize(u32 frequency){
    if(initialized)return false;failed=stopping=false;animations.invalid=false;
    const auto config=platform.read("th08.cfg"),wave=platform.read_prefix("soundtrack-header.bin",16);
    if(!load_configuration(session.display_config,config.data(),config.size(),wave.empty()?nullptr:wave.data(),wave.size()))return false;
    if(!platform.write("th08.cfg",reinterpret_cast<const u8*>(&session.display_config),sizeof(session.display_config)))return false;
    const auto& options=session.display_config.options;library.force_16bit=options&4;renderer.vertex_buffer_disabled=options&2;renderer.depth_test_disabled=options&64;renderer.color_compositing_disabled=options&256;renderer.fog_disabled=options&1024;ascii_context.fog_disabled=renderer.fog_disabled;
    session.statistics={};session.statistics.header={fourcc('P','L','S','T'),sizeof(PlayRecord),sizeof(PlayRecord),2,0,0};
    const auto bytes=platform.read("score.dat");ScoreFile score;score.decode(bytes.data(),bytes.size());results.scores.load(bytes.data(),bytes.size(),false);
    score.copy_chapter(fourcc('P','L','S','T'),2,&session.statistics,sizeof(session.statistics),false);score.clears(session.clears);score.practice(session.practices);score.spells(session.records);score.copy_chapter(fourcc('F','L','S','P'),1,&session.last_words,sizeof(session.last_words),true);
    std::memcpy(title.context.clears,session.clears,sizeof(session.clears));title.context.flags.isExtraUnlocked=title.context.IsExtraUnlocked();title.context.flags.isSpellPracticeUnlocked=title.context.IsSpellPracticeUnlocked();title.context.flags.isExtraUnlockedWithAllTeams=title.context.IsExtraUnlockedWithAllTeams();
    version=platform.read("th08_0100d.ver");if(version.empty())return false;
    if(!platform.load_surface(8,"title/th08logo.jpg"))return false;
    if(!load_animation(2,"nowloading.anm"))return false;
    show_loading({500,440,0},false);session.total_clock=platform.milliseconds();session.random.seed=u16(session.total_clock);
    if(!load_animation(0,"text.anm")||!load_animation(1,"ascii.anm")||!load_animation(3,"capture.anm"))return false;
    ascii.state.ascii=library.get(1);ascii.state.capture=library.get(3);ascii.initialize_vms(ascii_context);
    platform.apply_volume(session.display_config);if(!(options&8192))platform.start_bgm();
    statistics.context.frequency=frequency;supervisor.state.active=0;supervisor.state.target=1;bind_jobs();initialized=running=true;return !invalid();
}
void GameApplication::bind_jobs(){
    const auto bind=[&](ChainElement& job,i32 priority,bool draw,JobCallback call){job.set_callback(call);job.argument=this;chain.add(&job,priority,draw);};
    bind(supervisor_job,0,false,[](void* p){return static_cast<GameApplication*>(p)->update_supervisor();});
    bind(ascii_calc,1,false,[](void* p){auto& a=*static_cast<GameApplication*>(p);if(!a.game_attached){a.ascii.tick_popups(a.ascii_context,a.timing);a.ascii.tick_vms(false);}return JobResult::Continue;});
    bind(background_draw,0,true,[](void* p){auto& a=*static_cast<GameApplication*>(p);a.loading.background();return JobResult::Continue;});
    bind(loading_draw,2,true,[](void* p){static_cast<GameApplication*>(p)->loading.draw();return JobResult::Continue;});
    bind(fps_draw,16,true,[](void* p){auto& a=*static_cast<GameApplication*>(p);a.statistics.calculate(true);return JobResult::Continue;});
    bind(ascii_draw,20,true,[](void* p){auto& a=*static_cast<GameApplication*>(p);if(!a.game_attached){a.ascii.draw_strings(a.ascii_context);a.ascii.state.string_count=0;}return JobResult::Continue;});
}
void GameApplication::start_effect(){if(!transition_effect)transition_effect=screen.create(ScreenEffectType::MenuFullFade,60,0,0,0,1);}
void GameApplication::finish_effect(){if(transition_effect){transition_effect->phase=1;transition_effect->timer.set(0);transition_effect=nullptr;}}
void GameApplication::show_loading(const Vec3& p,bool capture){failed|=!loading.show(p,capture);}
void GameApplication::fade_loading(){loading.fade();finish_effect();}
bool GameApplication::enter_title(bool replay_finished){
    if(Th08Ctr::Practice::active){
        Th08Ctr::Practice::Restore(*this);
        title.context.flags.isPracticeMode=false;
        title.context.flags.isSpellPractice=false;
        Th08Ctr::Menu::Return();
    }
    music.detach();results.detach();title.detach();
    title.context.supervisor_state=1;title.context.supervisor_previous=supervisor.state.previous;
    if(replay_finished)title.context.flags.isReplay=true;
    ascii_context=AsciiContext{};ascii_context.fog_disabled=renderer.fog_disabled;timing={1,false};
    return title.attach(chain);
}
bool GameApplication::enter_game(){
    const auto target=Scene(supervisor.state.target);const bool from_title=supervisor.state.previous==i32(Scene::Title);
    const bool initial=target!=Scene::Reinitialize&&target!=Scene::SpellRestart&&target!=Scene::NextStage;
    auto& g=game.globals;
    if(from_title){const auto& c=title.context;g.stage=c.currentStage;g.difficulty=c.difficulty;g.shot=c.character;g.current_spell=c.currentSpellCardNumber;g.game_flags=flag_bits(c.flags);supervisor.state.stage=g.stage;supervisor.state.difficulty=g.difficulty;supervisor.state.practice=g.game_flags&1;}
    else if(target==Scene::Restart)g.stage=supervisor.state.stage;
    const auto request=GameplayLoad{i32(g.stage),i32(g.difficulty),g.shot,g.current_spell,g.game_flags,initial,supervisor.state.keep_resources,initial,i32(target)};
    if((g.game_flags&8)&&from_title){const auto bytes=platform.read(title.context.replayFilename);if(!game.load_replay(bytes.data(),bytes.size())){platform.replay_error();return false;}}
    title.detach();show_loading(from_title?Vec3{500,440,0}:Vec3{280,430,0},true);if(from_title)start_effect();
    GameplayLoad prepared=request;if((prepared.flags&0x60)>=0x40)prepared.flags=(prepared.flags&~0x60u)|0x20;
    if(Th08Ctr::Practice::active)Th08Ctr::Practice::Protect(*this);
    if(!game.load(prepared,true))return false;
    if(Th08Ctr::Practice::active&&!Th08Ctr::Practice::Apply(*this))return false;
    game_attached=true;game.menus.context.supervisor_state=2;game.control.state.load_state=1;game.control.state.replay_mode=title.context.replayMode;game.control.state.demo_index=title.context.currentDemoReplay;
    // The platform implements the original capture request. Enable the ANM
    // pause/retry background after load() resets the menu context each stage.
    game.menus.context.lockable_backbuffer=true;
    if(target!=Scene::Reinitialize)statistics.state.rendered=statistics.state.total=0;
    synchronize();statistics.calculate(false);loading_gate=true;loading_hidden=false;return true;
}
ResultContext GameApplication::result_context()const{
    const auto& g=game.globals;ResultContext c;c.character=g.shot;c.difficulty=g.difficulty;c.stage=g.stage;c.flags=g.game_flags;c.slow_mode=session.config.slow_mode;c.play_frames=game.control.state.frames;c.human_frames=game.enemies.state.unfocused_frames;c.active_frames=game.enemies.state.active_frames;c.rendered_frames=statistics.state.rendered;c.total_frames=statistics.state.total;c.total_game_frames=game.enemies.state.frames;c.software_texturing=ascii_context.software_texturing;c.supervisor_state=supervisor.state.target;return c;
}
void GameApplication::leave_game(){
    if(!game_attached)return;last_game=result_context();const auto target=Scene(supervisor.state.target);const bool release=target!=Scene::Reinitialize&&target!=Scene::SpellRestart&&target!=Scene::NextStage;
    game.screen_counter=1;ascii.state.blindness_color=0;
    if(!(game.globals.game_flags&0x4000)||release){platform.stop_audio();if(session.display_config.music==2)platform.midi_reset();}platform.process_sounds();
    game.unload(supervisor.state.keep_resources,release);game_attached=false;loading_gate=false;
    if(!(game.globals.game_flags&8))accumulate_play_time(session.statistics.game_time,game.menus.context.system_time,platform.milliseconds());game.menus.context.system_time=0;results.scores.update_time(platform.milliseconds());
    game.globals.game_flags&=~4u;ascii.reset();game.control.state.sticky_input=false;
    session.numbers.score=std::min(session.numbers.score,999999999u);session.numbers.display_score=session.numbers.score;timing={1,false};
}
bool GameApplication::enter_results(bool from_game){title.detach();music.detach();auto context=from_game?last_game:result_context();context.supervisor_state=from_game?6:5;return results.attach(chain,from_game?RESULT_SCREEN_ACTION_GAME_RESULTS:RESULT_SCREEN_ACTION_TITLESCREEN,context);}
bool GameApplication::enter_music(){title.detach();music.context={};music.context.text=library.get(0);music.context.preload=session.display_config.options&8192;music.context.software_texturing=ascii_context.software_texturing;music.context.supervisor_state=8;return music.attach(chain);}
bool GameApplication::enter_ending(){title.detach();if(!load_animation(24,"staff01.anm"))return false;return ending.attach(chain,session,game.globals.shot,game.globals.difficulty,game.globals.stage,game.globals.game_flags);}
void GameApplication::publish_scene(){
    auto& s=supervisor.state;
    switch(Scene(s.active)){
    case Scene::Title:s.target=title.context.supervisor_state;break;
    case Scene::Game:
        s.target=game.menus.context.supervisor_state;
        if(Th08Ctr::Practice::active && (s.target==6 || s.target==9 || s.target==12))s.target=1;
        s.stage=game.globals.stage;s.difficulty=game.globals.difficulty;s.practice=game.globals.game_flags&1;s.sticky_input=game.control.state.sticky_input;
        set_flags(title.context.flags,game.globals.game_flags);title.context.character=game.globals.shot;title.context.difficulty=game.globals.difficulty;title.context.currentStage=game.globals.stage;break;
    case Scene::Results:case Scene::GameResults:s.target=results.controls.context.supervisor_state;break;
    case Scene::Music:s.target=music.context.supervisor_state;break;
    default:break;
    }
}
void GameApplication::synchronize(){
    if(game_attached)timing=game.player.timing;
    animations.timing=timing;const auto& input=supervisor.input;title.input(input,timing);results.input(input,timing);music.context.keys=input.current;music.context.previous=input.previous;music.context.scrolling=input.scrolling;ending.set_input(input.current,input.previous);
    screen.context.timing=timing;screen.context.paused=game_attached&&game.paused;screen.context.retry=game_attached&&game.retrying;screen.context.terminating=!running;screen.context.transition_state=supervisor.state.target;
    auto& f=statistics.context;f.game_flags=game_attached?game.globals.game_flags:flag_bits(title.context.flags);f.paused=game_attached&&game.paused;f.frameskip=session.display_config.frameskip;f.software_texturing=ascii_context.software_texturing;
    if(game_attached){statistics.state.replay_fps=game.globals.game_flags&8?game.playback.input.timing_level:statistics.state.replay_fps;game.menus.context.timing_level=statistics.state.replay_fps;}
}
void GameApplication::finish_loading(){
    if(!loading_gate)return;
    if(!loading_hidden){const i32 minimum=game.globals.game_flags&8?80:30;if(game.control.state.load_frames<minimum)return;loading.hide();finish_effect();loading_hidden=true;}
    if(game.globals.game_flags&0x60)return;
    game.control.state.load_state=0;game.globals.game_flags&=~512u;supervisor.state.keep_resources=false;game.screen_counter=2;loading_gate=false;
}
JobResult GameApplication::update_supervisor(){
    publish_scene();const auto result=supervisor.update();if(result!=JobResult::Continue)return result;
    synchronize();if(title.modal())return JobResult::Break;
    if(game_attached){finish_loading();if(!game.prepare_frame(supervisor.input.current,timing.rate,timing.force_step))return JobResult::Error;}
    return invalid()?JobResult::Error:JobResult::Continue;
}
bool GameApplication::update(){
    if(!running||invalid())return false;
    // ECL callbacks 18/28/29 write the game's persistent global time scale.
    // The browser's next presentation does not reset it to a unit timestep.
    if(game_attached)timing=game.player.timing;animations.timing=timing;
    if(title.modal()){title.modal_step();return !invalid();}
    platform.begin_frame();const i32 value=chain.run();publish_scene();synchronize();
    if(value<=0){failed|=value<0;running=false;}failed|=invalid();return running&&!failed;
}
bool GameApplication::draw(){
    if(!running||invalid())return false;if(title.modal())return true;
    const i32 value=chain.run(true);renderer.flush();if(value<=0){failed|=value<0;running=false;}
    if(game_attached&&!(game.globals.game_flags&8))game.recording.input.timing_level=statistics.state.replay_fps;
    platform.process_sounds();if(!platform.present())platform.reset_device();failed|=invalid();return running&&!failed;
}
bool GameApplication::save_score(){if(Th08Ctr::Practice::active)return true;auto context=game_attached?result_context():last_game;return results.attach(chain,RESULT_SCREEN_ACTION_SAVE_SCORE,context);}
// ResultScreen indexes rows 0..14; replay filenames and the public save API use 1..15.
std::vector<u8> GameApplication::ResultIo::read_replay(i32 slot){const auto path=replay_path(slot+1);return a.platform.read(path.c_str());}
void GameApplication::save_replay(i32 slot,const char* name){
    if(slot<1||slot>15||!name||!game.recording.ready())return;ReplayExportContext context;std::memcpy(context.player_name,name,std::min<std::size_t>(8,std::strlen(name)));platform.calendar(context.date,context.timestamp);
    context.rendered_frames=last_game.rendered_frames;context.total_frames=last_game.total_frames;context.human_frames=last_game.human_frames;context.active_frames=last_game.active_frames;
    const auto bytes=export_replay(game.recording,session,game.globals,context);const auto path=replay_path(slot);failed|=bytes.empty()||!platform.write(path.c_str(),bytes.data(),bytes.size());
}
void GameApplication::export_records(){char date[6]{},stamp[20]{};platform.calendar(date,stamp);const auto text=score_report(session,results.scores,stamp,platform.milliseconds());failed|=!platform.write("score.txt",reinterpret_cast<const u8*>(text.data()),text.size());}
bool GameApplication::MusicIo::load(MusicRoom& room){if(!a.platform.load_surface(0,"result/music.jpg"))return false;auto* animation=a.load_animation(23,"music00.anm");if(!animation)return false;const auto bytes=a.platform.read("sprt/musiccmt.txt");return room.initialize(*animation,bytes.data(),bytes.size(),a.session.statistics.music_unlocked);}
void GameApplication::MusicIo::release(){a.renderer.flush();a.library.release(23);a.platform.release_surface(0);}
void GameApplication::shutdown(){
    if(stopping)return;stopping=true;
    if(initialized){if(game_attached){supervisor.state.target=-1;leave_game();save_score();}title.detach();results.detach();music.detach();ending.detach();platform.write("th08.cfg",reinterpret_cast<const u8*>(&session.display_config),sizeof(session.display_config));}
    finish_effect();screen.clear();chain.release();renderer.flush();platform.discard_graphics();for(i32 i=0;i<256;i++)library.release(i);platform.release_surface(8);platform.stop_audio();if(session.display_config.music==2)platform.midi_reset();game.recording.reset();initialized=running=false;
}
}
]=] [=[#include <Menu.hpp>
#include <Practice.hpp>
#include "GameApplication.hpp"
namespace Th08Ctr{void PrepareStageTextureGate(th08::AnmLibrary&,th08::TextureStore&);}
#include <algorithm>
#include <cstdio>
namespace th08 {
namespace {
u32 flag_bits(const TitleGameFlags& flags){u32 value;std::memcpy(&value,&flags,4);return value;}
void set_flags(TitleGameFlags& flags,u32 value){std::memcpy(&flags,&value,4);}
std::string replay_path(i32 slot){char path[64];std::snprintf(path,sizeof(path),"replay/th8_%02d.rpy",slot);return path;}
}
GameApplication::GameApplication(ApplicationPlatform& p,SpriteBackend& backend)
 :platform(p),library(textures),renderer(backend),animations(session.random),ascii(animations,renderer,p),screen(chain,renderer,session.random),loading(library,animations,renderer,ascii,loading_io),statistics(ascii,p),supervisor(renderer,supervisor_io),
 title(session,library,renderer,ascii,ascii_context,p,screen,title_io),game(session,textures,library,renderer,game_io,&chain,&ascii),results(session,library,renderer,ascii,p,result_io),music(animations,renderer,ascii,p,music_io),ending(library,animations,renderer,p,ending_io){}
AnmLoaded* GameApplication::load_animation(i32 slot,const char* path){const auto bytes=platform.read(path);return library.load(slot,bytes.data(),bytes.size());}
bool GameApplication::initialize(u32 frequency){
    if(initialized)return false;failed=stopping=false;animations.invalid=false;
    const auto config=platform.read("th08.cfg"),wave=platform.read_prefix("soundtrack-header.bin",16);
    if(!load_configuration(session.display_config,config.data(),config.size(),wave.empty()?nullptr:wave.data(),wave.size()))return false;
    if(!platform.write("th08.cfg",reinterpret_cast<const u8*>(&session.display_config),sizeof(session.display_config)))return false;
    const auto& options=session.display_config.options;library.force_16bit=options&4;renderer.vertex_buffer_disabled=options&2;renderer.depth_test_disabled=options&64;renderer.color_compositing_disabled=options&256;renderer.fog_disabled=options&1024;ascii_context.fog_disabled=renderer.fog_disabled;
    session.statistics={};session.statistics.header={fourcc('P','L','S','T'),sizeof(PlayRecord),sizeof(PlayRecord),2,0,0};
    const auto bytes=platform.read("score.dat");ScoreFile score;score.decode(bytes.data(),bytes.size());results.scores.load(bytes.data(),bytes.size(),false);
    score.copy_chapter(fourcc('P','L','S','T'),2,&session.statistics,sizeof(session.statistics),false);score.clears(session.clears);score.practice(session.practices);score.spells(session.records);score.copy_chapter(fourcc('F','L','S','P'),1,&session.last_words,sizeof(session.last_words),true);
    std::memcpy(title.context.clears,session.clears,sizeof(session.clears));title.context.flags.isExtraUnlocked=title.context.IsExtraUnlocked();title.context.flags.isSpellPracticeUnlocked=title.context.IsSpellPracticeUnlocked();title.context.flags.isExtraUnlockedWithAllTeams=title.context.IsExtraUnlockedWithAllTeams();
    version=platform.read("th08_0100d.ver");if(version.empty())return false;
    if(!platform.load_surface(8,"title/th08logo.jpg"))return false;
    if(!load_animation(2,"nowloading.anm"))return false;
    show_loading({500,440,0},false);session.total_clock=platform.milliseconds();session.random.seed=u16(session.total_clock);
    if(!load_animation(0,"text.anm")||!load_animation(1,"ascii.anm")||!load_animation(3,"capture.anm"))return false;
    ascii.state.ascii=library.get(1);ascii.state.capture=library.get(3);ascii.initialize_vms(ascii_context);
    platform.apply_volume(session.display_config);if(!(options&8192))platform.start_bgm();
    statistics.context.frequency=frequency;supervisor.state.active=0;supervisor.state.target=1;bind_jobs();initialized=running=true;return !invalid();
}
void GameApplication::bind_jobs(){
    const auto bind=[&](ChainElement& job,i32 priority,bool draw,JobCallback call){job.set_callback(call);job.argument=this;chain.add(&job,priority,draw);};
    bind(supervisor_job,0,false,[](void* p){return static_cast<GameApplication*>(p)->update_supervisor();});
    bind(ascii_calc,1,false,[](void* p){auto& a=*static_cast<GameApplication*>(p);if(!a.game_attached){a.ascii.tick_popups(a.ascii_context,a.timing);a.ascii.tick_vms(false);}return JobResult::Continue;});
    bind(background_draw,0,true,[](void* p){auto& a=*static_cast<GameApplication*>(p);a.loading.background();return JobResult::Continue;});
    bind(loading_draw,2,true,[](void* p){static_cast<GameApplication*>(p)->loading.draw();return JobResult::Continue;});
    bind(fps_draw,16,true,[](void* p){auto& a=*static_cast<GameApplication*>(p);a.statistics.calculate(true);return JobResult::Continue;});
    bind(ascii_draw,20,true,[](void* p){auto& a=*static_cast<GameApplication*>(p);if(!a.game_attached){a.ascii.draw_strings(a.ascii_context);a.ascii.state.string_count=0;}return JobResult::Continue;});
}
void GameApplication::start_effect(){if(!transition_effect)transition_effect=screen.create(ScreenEffectType::MenuFullFade,60,0,0,0,1);}
void GameApplication::finish_effect(){if(transition_effect){transition_effect->phase=1;transition_effect->timer.set(0);transition_effect=nullptr;}}
void GameApplication::show_loading(const Vec3& p,bool capture){failed|=!loading.show(p,capture);}
void GameApplication::fade_loading(){loading.fade();finish_effect();}
bool GameApplication::enter_title(bool replay_finished){
    if(Th08Ctr::Practice::active){
        Th08Ctr::Practice::Restore(*this);
        title.context.flags.isPracticeMode=false;
        title.context.flags.isSpellPractice=false;
        Th08Ctr::Menu::Return();
    }
    music.detach();results.detach();title.detach();
    title.context.supervisor_state=1;title.context.supervisor_previous=supervisor.state.previous;
    if(replay_finished)title.context.flags.isReplay=true;
    ascii_context=AsciiContext{};ascii_context.fog_disabled=renderer.fog_disabled;timing={1,false};
    return title.attach(chain);
}
bool GameApplication::enter_game(){
    const auto target=Scene(supervisor.state.target);const bool from_title=supervisor.state.previous==i32(Scene::Title);
    const bool initial=target!=Scene::Reinitialize&&target!=Scene::SpellRestart&&target!=Scene::NextStage;
    auto& g=game.globals;
    if(from_title){const auto& c=title.context;g.stage=c.currentStage;g.difficulty=c.difficulty;g.shot=c.character;g.current_spell=c.currentSpellCardNumber;g.game_flags=flag_bits(c.flags);supervisor.state.stage=g.stage;supervisor.state.difficulty=g.difficulty;supervisor.state.practice=g.game_flags&1;}
    else if(target==Scene::Restart)g.stage=supervisor.state.stage;
    const auto request=GameplayLoad{i32(g.stage),i32(g.difficulty),g.shot,g.current_spell,g.game_flags,initial,supervisor.state.keep_resources,initial,i32(target)};
    if((g.game_flags&8)&&from_title){const auto bytes=platform.read(title.context.replayFilename);if(!game.load_replay(bytes.data(),bytes.size())){platform.replay_error();return false;}}
    title.detach();show_loading(from_title?Vec3{500,440,0}:Vec3{280,430,0},true);if(from_title)start_effect();
    GameplayLoad prepared=request;if((prepared.flags&0x60)>=0x40)prepared.flags=(prepared.flags&~0x60u)|0x20;
    if(Th08Ctr::Practice::active)Th08Ctr::Practice::Protect(*this);
    if(!game.load(prepared,true))return false;
    if(Th08Ctr::Practice::active&&!Th08Ctr::Practice::Apply(*this))return false;
    game_attached=true;game.menus.context.supervisor_state=2;game.control.state.load_state=1;game.control.state.replay_mode=title.context.replayMode;game.control.state.demo_index=title.context.currentDemoReplay;
    // The platform implements the original capture request. Enable the ANM
    // pause/retry background after load() resets the menu context each stage.
    game.menus.context.lockable_backbuffer=true;
    if(target!=Scene::Reinitialize)statistics.state.rendered=statistics.state.total=0;
    synchronize();statistics.calculate(false);loading_gate=true;loading_hidden=false;return true;
}
ResultContext GameApplication::result_context()const{
    const auto& g=game.globals;ResultContext c;c.character=g.shot;c.difficulty=g.difficulty;c.stage=g.stage;c.flags=g.game_flags;c.slow_mode=session.config.slow_mode;c.play_frames=game.control.state.frames;c.human_frames=game.enemies.state.unfocused_frames;c.active_frames=game.enemies.state.active_frames;c.rendered_frames=statistics.state.rendered;c.total_frames=statistics.state.total;c.total_game_frames=game.enemies.state.frames;c.software_texturing=ascii_context.software_texturing;c.supervisor_state=supervisor.state.target;return c;
}
void GameApplication::leave_game(){
    if(!game_attached)return;last_game=result_context();const auto target=Scene(supervisor.state.target);const bool release=target!=Scene::Reinitialize&&target!=Scene::SpellRestart&&target!=Scene::NextStage;
    game.screen_counter=1;ascii.state.blindness_color=0;
    if(!(game.globals.game_flags&0x4000)||release){platform.stop_audio();if(session.display_config.music==2)platform.midi_reset();}platform.process_sounds();
    game.unload(supervisor.state.keep_resources,release);game_attached=false;loading_gate=false;
    if(!(game.globals.game_flags&8))accumulate_play_time(session.statistics.game_time,game.menus.context.system_time,platform.milliseconds());game.menus.context.system_time=0;results.scores.update_time(platform.milliseconds());
    game.globals.game_flags&=~4u;ascii.reset();game.control.state.sticky_input=false;
    session.numbers.score=std::min(session.numbers.score,999999999u);session.numbers.display_score=session.numbers.score;timing={1,false};
}
bool GameApplication::enter_results(bool from_game){title.detach();music.detach();auto context=from_game?last_game:result_context();context.supervisor_state=from_game?6:5;return results.attach(chain,from_game?RESULT_SCREEN_ACTION_GAME_RESULTS:RESULT_SCREEN_ACTION_TITLESCREEN,context);}
bool GameApplication::enter_music(){title.detach();music.context={};music.context.text=library.get(0);music.context.preload=session.display_config.options&8192;music.context.software_texturing=ascii_context.software_texturing;music.context.supervisor_state=8;return music.attach(chain);}
bool GameApplication::enter_ending(){title.detach();if(!load_animation(24,"staff01.anm"))return false;return ending.attach(chain,session,game.globals.shot,game.globals.difficulty,game.globals.stage,game.globals.game_flags);}
void GameApplication::publish_scene(){
    auto& s=supervisor.state;
    switch(Scene(s.active)){
    case Scene::Title:s.target=title.context.supervisor_state;break;
    case Scene::Game:
        s.target=game.menus.context.supervisor_state;
        if(Th08Ctr::Practice::active && (s.target==6 || s.target==9 || s.target==12))s.target=1;
        s.stage=game.globals.stage;s.difficulty=game.globals.difficulty;s.practice=game.globals.game_flags&1;s.sticky_input=game.control.state.sticky_input;
        set_flags(title.context.flags,game.globals.game_flags);title.context.character=game.globals.shot;title.context.difficulty=game.globals.difficulty;title.context.currentStage=game.globals.stage;break;
    case Scene::Results:case Scene::GameResults:s.target=results.controls.context.supervisor_state;break;
    case Scene::Music:s.target=music.context.supervisor_state;break;
    default:break;
    }
}
void GameApplication::synchronize(){
    if(game_attached)timing=game.player.timing;
    animations.timing=timing;const auto& input=supervisor.input;title.input(input,timing);results.input(input,timing);music.context.keys=input.current;music.context.previous=input.previous;music.context.scrolling=input.scrolling;ending.set_input(input.current,input.previous);
    screen.context.timing=timing;screen.context.paused=game_attached&&game.paused;screen.context.retry=game_attached&&game.retrying;screen.context.terminating=!running;screen.context.transition_state=supervisor.state.target;
    auto& f=statistics.context;f.game_flags=game_attached?game.globals.game_flags:flag_bits(title.context.flags);f.paused=game_attached&&game.paused;f.frameskip=session.display_config.frameskip;f.software_texturing=ascii_context.software_texturing;
    if(game_attached){statistics.state.replay_fps=game.globals.game_flags&8?game.playback.input.timing_level:statistics.state.replay_fps;game.menus.context.timing_level=statistics.state.replay_fps;}
}
void GameApplication::finish_loading(){
    if(!loading_gate)return;
    if(!loading_hidden){const i32 minimum=game.globals.game_flags&8?80:30;if(game.control.state.load_frames<minimum)return;loading.hide();finish_effect();loading_hidden=true;}
    if(game.globals.game_flags&0x60)return;
    Th08Ctr::PrepareStageTextureGate(library,textures);
    game.control.state.load_state=0;game.globals.game_flags&=~512u;supervisor.state.keep_resources=false;game.screen_counter=2;loading_gate=false;
}
JobResult GameApplication::update_supervisor(){
    publish_scene();const auto result=supervisor.update();if(result!=JobResult::Continue)return result;
    synchronize();if(title.modal())return JobResult::Break;
    if(game_attached){finish_loading();if(!game.prepare_frame(supervisor.input.current,timing.rate,timing.force_step))return JobResult::Error;}
    return invalid()?JobResult::Error:JobResult::Continue;
}
bool GameApplication::update(){
    if(!running||invalid())return false;
    // ECL callbacks 18/28/29 write the game's persistent global time scale.
    // The browser's next presentation does not reset it to a unit timestep.
    if(game_attached)timing=game.player.timing;animations.timing=timing;
    if(title.modal()){title.modal_step();return !invalid();}
    platform.begin_frame();const i32 value=chain.run();publish_scene();synchronize();
    if(value<=0){failed|=value<0;running=false;}failed|=invalid();return running&&!failed;
}
bool GameApplication::draw(){
    if(!running||invalid())return false;if(title.modal())return true;
    const i32 value=chain.run(true);renderer.flush();if(value<=0){failed|=value<0;running=false;}
    if(game_attached&&!(game.globals.game_flags&8))game.recording.input.timing_level=statistics.state.replay_fps;
    platform.process_sounds();if(!platform.present())platform.reset_device();failed|=invalid();return running&&!failed;
}
bool GameApplication::save_score(){if(Th08Ctr::Practice::active)return true;auto context=game_attached?result_context():last_game;return results.attach(chain,RESULT_SCREEN_ACTION_SAVE_SCORE,context);}
// ResultScreen indexes rows 0..14; replay filenames and the public save API use 1..15.
std::vector<u8> GameApplication::ResultIo::read_replay(i32 slot){const auto path=replay_path(slot+1);return a.platform.read(path.c_str());}
void GameApplication::save_replay(i32 slot,const char* name){
    if(slot<1||slot>15||!name||!game.recording.ready())return;ReplayExportContext context;std::memcpy(context.player_name,name,std::min<std::size_t>(8,std::strlen(name)));platform.calendar(context.date,context.timestamp);
    context.rendered_frames=last_game.rendered_frames;context.total_frames=last_game.total_frames;context.human_frames=last_game.human_frames;context.active_frames=last_game.active_frames;
    const auto bytes=export_replay(game.recording,session,game.globals,context);const auto path=replay_path(slot);failed|=bytes.empty()||!platform.write(path.c_str(),bytes.data(),bytes.size());
}
void GameApplication::export_records(){char date[6]{},stamp[20]{};platform.calendar(date,stamp);const auto text=score_report(session,results.scores,stamp,platform.milliseconds());failed|=!platform.write("score.txt",reinterpret_cast<const u8*>(text.data()),text.size());}
bool GameApplication::MusicIo::load(MusicRoom& room){if(!a.platform.load_surface(0,"result/music.jpg"))return false;auto* animation=a.load_animation(23,"music00.anm");if(!animation)return false;const auto bytes=a.platform.read("sprt/musiccmt.txt");return room.initialize(*animation,bytes.data(),bytes.size(),a.session.statistics.music_unlocked);}
void GameApplication::MusicIo::release(){a.renderer.flush();a.library.release(23);a.platform.release_surface(0);}
void GameApplication::shutdown(){
    if(stopping)return;stopping=true;
    if(initialized){if(game_attached){supervisor.state.target=-1;leave_game();save_score();}title.detach();results.detach();music.detach();ending.detach();platform.write("th08.cfg",reinterpret_cast<const u8*>(&session.display_config),sizeof(session.display_config));}
    finish_effect();screen.clear();chain.release();renderer.flush();platform.discard_graphics();for(i32 i=0;i<256;i++)library.release(i);platform.release_surface(8);platform.stop_audio();if(session.display_config.music==2)platform.midi_reset();game.recording.reset();initialized=running=false;
}
}
]=] s "${s}")
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
cmake_language(DEFER CALL th08_stage_loading_textures)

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
function(th08_item_draw_pass_AnmRenderer_cpp)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "c048801b42832f0efcbb8d204110d1d8bc9afb8786893a04b2069525198daee7")
  message(FATAL_ERROR "Item draw pass preimage changed: AnmRenderer.cpp")
 endif()
 string(REPLACE [==[    if(arithmetic_precision()==Precision::Single&&arithmetic_rounding()==Rounding::NearestEven&&touhou::numeric::sprite_range({x,y,sin,cos,offset_x,offset_y}))
        return evaluate([](float v){return touhou::numeric::SpriteNumber(v);});
    return evaluate([](float v){return th08::number(v);});
}

i32 AnmRenderer::draw_item(AnmVm& vm){
#if defined(__3DS__)
    // Fast exact rectangular path for bounded, unrotated item sprites.
    // Nonstandard animation, arithmetic and scroll states use draw_2d.
    if(!drawable(vm))return -1;
    if(vm.rotation.z!=0||!vm.loadedSprite||shake.x!=0||shake.y!=0||
       std::bit_cast<u32>(vm.uvScrollPos.x)!=0||std::bit_cast<u32>(vm.uvScrollPos.y)!=0||
       !single_precision_nearest()||
       !glyph_positive_bound(vm.spriteSize.x,512.f)||!glyph_positive_bound(vm.spriteSize.y,512.f)||
       !glyph_positive_bound(vm.scale.x,16.f)||!glyph_positive_bound(vm.scale.y,16.f)||
       !glyph_coord_bound(vm.pos.x)||!glyph_coord_bound(vm.pos.y))
        return draw_2d(vm);
    const auto rightLimit=viewport.x+viewport.width,bottomLimit=viewport.y+viewport.height;
    if(viewport.x>0x1000000||viewport.y>0x1000000||rightLimit>0x1000000||bottomLimit>0x1000000)
        return draw_2d(vm);
    // After the coordinate/size bounds above, every edge is in
    // [-9216,9216]. An even bias in the middle of the unit-ULP interval
    // rounds both positive and negative edges to nearest-even directly.
    // Signed zero is irrelevant after the exact -0.5 pixel offset.
    const auto item_snap=[](float edge){
]==] [==[    if(arithmetic_precision()==Precision::Single&&arithmetic_rounding()==Rounding::NearestEven&&touhou::numeric::sprite_range({x,y,sin,cos,offset_x,offset_y}))
        return evaluate([](float v){return touhou::numeric::SpriteNumber(v);});
    return evaluate([](float v){return th08::number(v);});
}

#if defined(__3DS__)
void AnmRenderer::begin_item_pass() noexcept {
    const auto rightLimit=viewport.x+viewport.width,bottomLimit=viewport.y+viewport.height;
    item_pass_native=shake.x==0&&shake.y==0&&single_precision_nearest()&&
       viewport.x<=0x1000000&&viewport.y<=0x1000000&&rightLimit<=0x1000000&&bottomLimit<=0x1000000;
    item_pass_left=float(viewport.x);item_pass_top=float(viewport.y);
    item_pass_right=float(rightLimit);item_pass_bottom=float(bottomLimit);
    item_pass_active=true;
}
#endif
i32 AnmRenderer::draw_item(AnmVm& vm){
#if defined(__3DS__)
    // Fast exact rectangular path for bounded, unrotated item sprites.
    // Nonstandard animation, arithmetic and scroll states use draw_2d.
    if(!drawable(vm))return -1;
    if(vm.rotation.z!=0||!vm.loadedSprite||
       std::bit_cast<u32>(vm.uvScrollPos.x)!=0||std::bit_cast<u32>(vm.uvScrollPos.y)!=0||
       !(item_pass_active?item_pass_native:(shake.x==0&&shake.y==0&&single_precision_nearest()))||
       !glyph_positive_bound(vm.spriteSize.x,512.f)||!glyph_positive_bound(vm.spriteSize.y,512.f)||
       !glyph_positive_bound(vm.scale.x,16.f)||!glyph_positive_bound(vm.scale.y,16.f)||
       !glyph_coord_bound(vm.pos.x)||!glyph_coord_bound(vm.pos.y))
        return draw_2d(vm);
    float viewLeft=item_pass_left,viewTop=item_pass_top,viewRight=item_pass_right,viewBottom=item_pass_bottom;
    if(!item_pass_active){
        const auto rightLimit=viewport.x+viewport.width,bottomLimit=viewport.y+viewport.height;
        if(viewport.x>0x1000000||viewport.y>0x1000000||rightLimit>0x1000000||bottomLimit>0x1000000)
            return draw_2d(vm);
        viewLeft=float(viewport.x);viewTop=float(viewport.y);viewRight=float(rightLimit);viewBottom=float(bottomLimit);
    }
    // After the coordinate/size bounds above, every edge is in
    // [-9216,9216]. An even bias in the middle of the unit-ULP interval
    // rounds both positive and negative edges to nearest-even directly.
    // Signed zero is irrelevant after the exact -0.5 pixel offset.
    const auto item_snap=[](float edge){
]==] s "${s}")
 string(REPLACE [==[    const float v0=glyph_uv(sprite.uvStart.y),v1=glyph_uv(sprite.uvEnd.y);
    spriteQuad[0].pos={left,top,vm.pos.z};spriteQuad[1].pos={right,top,vm.pos.z};
    spriteQuad[2].pos={left,bottom,vm.pos.z};spriteQuad[3].pos={right,bottom,vm.pos.z};
    spriteQuad[0].uv={u0,v0};spriteQuad[1].uv={u1,v0};
    spriteQuad[2].uv={u0,v1};spriteQuad[3].uv={u1,v1};
    if(right<float(viewport.x)||bottom<float(viewport.y)||float(rightLimit)<left||float(bottomLimit)<top)
        return 0;
    if(current_texture!=sprite.texture){current_texture=sprite.texture;flush();backend.bind_texture(current_texture);}
    if(current_shader!=1){flush();current_shader=1;}
    const u32 color=vm_color(vm);
    for(auto& vertex:spriteQuad)vertex.color=color;
]==] [==[    const float v0=glyph_uv(sprite.uvStart.y),v1=glyph_uv(sprite.uvEnd.y);
    spriteQuad[0].pos={left,top,vm.pos.z};spriteQuad[1].pos={right,top,vm.pos.z};
    spriteQuad[2].pos={left,bottom,vm.pos.z};spriteQuad[3].pos={right,bottom,vm.pos.z};
    spriteQuad[0].uv={u0,v0};spriteQuad[1].uv={u1,v0};
    spriteQuad[2].uv={u0,v1};spriteQuad[3].uv={u1,v1};
    if(right<viewLeft||bottom<viewTop||viewRight<left||viewBottom<top)
        return 0;
    if(current_texture!=sprite.texture){current_texture=sprite.texture;flush();backend.bind_texture(current_texture);}
    if(current_shader!=1){flush();current_shader=1;}
    const u32 color=vm_color(vm);
    for(auto& vertex:spriteQuad)vertex.color=color;
]==] s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "30e926ff925cb76da414a4b94575436353780727d5230fd2a70a375bcac7afde")
  message(FATAL_ERROR "Item draw pass postimage changed: AnmRenderer.cpp")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
cmake_language(DEFER CALL th08_item_draw_pass_AnmRenderer_cpp)
function(th08_item_draw_pass_AnmRenderer_hpp)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/AnmRenderer.hpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "decd4f7e75bf114f82e11c91145a3a9aeb8a5f19e930428bb4a54cb6d4ae30b4")
  message(FATAL_ERROR "Item draw pass preimage changed: AnmRenderer.hpp")
 endif()
 string(REPLACE [==[        bool valid=false;
    };
    void prepare_anchored_glyphs(const AnmVm& vm,AnmLoaded* file,float sx,float sy,AnchoredGlyphTable& table);
    bool draw_anchored_glyph_run(AnmVm& vm,const AnchoredGlyphTable& table,const u8* text,u32 count,u32 base,u8 alpha);
#endif
    i32 draw_item(AnmVm& vm);
    i32 draw_2d(AnmVm& vm, bool no_round = false);
    Matrix4 world_matrix(AnmVm& vm);
    void transform_world(AnmVm& vm);
    i32 draw_world(AnmVm& vm);
]==] [==[        bool valid=false;
    };
    void prepare_anchored_glyphs(const AnmVm& vm,AnmLoaded* file,float sx,float sy,AnchoredGlyphTable& table);
    bool draw_anchored_glyph_run(AnmVm& vm,const AnchoredGlyphTable& table,const u8* text,u32 count,u32 base,u8 alpha);
#endif
#if defined(__3DS__)
    // The item pool is drawn in one synchronous pass. Viewport, shake,
    // and arithmetic precision are not changed by item sprite callbacks.
    void begin_item_pass() noexcept;
    void end_item_pass() noexcept { item_pass_active=false; }
#endif
    i32 draw_item(AnmVm& vm);
    i32 draw_2d(AnmVm& vm, bool no_round = false);
    Matrix4 world_matrix(AnmVm& vm);
    void transform_world(AnmVm& vm);
    i32 draw_world(AnmVm& vm);
]==] s "${s}")
 string(REPLACE [==[#endif

    static void translate_rotation(SpriteVertex& vertex, float x, float y,
                                   float sine, float cosine, float offset_x, float offset_y);
private:
    SpriteBackend& backend;
#if defined(__3DS__)
    std::vector<NativeScreenQuad> pending;
#else
    std::vector<SpriteVertex> pending;
]==] [==[#endif

    static void translate_rotation(SpriteVertex& vertex, float x, float y,
                                   float sine, float cosine, float offset_x, float offset_y);
private:
#if defined(__3DS__)
    bool item_pass_active=false,item_pass_native=false;
    float item_pass_left=0,item_pass_top=0,item_pass_right=0,item_pass_bottom=0;
#endif
    SpriteBackend& backend;
#if defined(__3DS__)
    std::vector<NativeScreenQuad> pending;
#else
    std::vector<SpriteVertex> pending;
]==] s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "9df39c93ae73ffd2d68bf21d9c40ceea5b2f640754ede7eb27030ad0092aebbe")
  message(FATAL_ERROR "Item draw pass postimage changed: AnmRenderer.hpp")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
cmake_language(DEFER CALL th08_item_draw_pass_AnmRenderer_hpp)
function(th08_item_draw_pass_ItemPool_cpp)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/ItemPool.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "f149302041967b27d8b9eee15c73b2f1aaa552925be007a282db3771957e25d8")
  message(FATAL_ERROR "Item draw pass preimage changed: ItemPool.cpp")
 endif()
 string(REPLACE [==[void point_item_extend_threshold(GameGlobals& values,i32 difficulty)noexcept{
    static constexpr i32 normal[]{100,250,500,800,1100,9999},extra[]{200,666,9999};const u32 n=values.point_extends;
    values.next_point_extend=difficulty<4?(n<6?normal[n]:signed_bits((n-5)*500u+9999u)):(n<3?extra[n]:99999);
}
void ItemPool::draw(const Vec2& offset){
    for(auto* p=state.head.next;p;p=p->next){auto& vm=p->animation;vm.pos={Scalar::add(offset.x,p->position.x),Scalar::add(offset.y,p->position.y),.15f};
        if(p->position.y<-8){
            vm.pos.y=Scalar::add(8,offset.y);if(p->onscreen){actions.sprite(vm,wrapping_add(p->type,182));p->onscreen=0;vm.zWriteDisabled=true;}
            i32 alpha=wrapping_sub(255,((number(8)-number(p->position.y))*number(255)/number(128)).truncate_int());if(alpha<64)alpha=64;vm.color1.d3dColor=signed_bits((u32(vm.color1.d3dColor)&0xffffffu)|(u32(alpha)<<24));
        }else if(!p->onscreen){actions.sprite(vm,wrapping_add(p->type,172));p->onscreen=1;vm.color1.d3dColor=-1;vm.zWriteDisabled=true;}
        actions.draw(vm);
]==] [==[void point_item_extend_threshold(GameGlobals& values,i32 difficulty)noexcept{
    static constexpr i32 normal[]{100,250,500,800,1100,9999},extra[]{200,666,9999};const u32 n=values.point_extends;
    values.next_point_extend=difficulty<4?(n<6?normal[n]:signed_bits((n-5)*500u+9999u)):(n<3?extra[n]:99999);
}
void ItemPool::draw(const Vec2& offset){
    // A draw pass has fixed offsets and its synchronous sprite callbacks do
    // not change the arithmetic mode. Unusual operands use Scalar as before.
    const bool nativeOffset=single_precision_nearest()&&touhou::numeric::sprite_range({offset.x,offset.y});
    for(auto* p=state.head.next;p;p=p->next){auto& vm=p->animation;
        if(nativeOffset&&touhou::numeric::sprite_range({p->position.x,p->position.y}))
            vm.pos={offset.x+p->position.x,offset.y+p->position.y,.15f};
        else vm.pos={Scalar::add(offset.x,p->position.x),Scalar::add(offset.y,p->position.y),.15f};
        if(p->position.y<-8){
            vm.pos.y=Scalar::add(8,offset.y);if(p->onscreen){actions.sprite(vm,wrapping_add(p->type,182));p->onscreen=0;vm.zWriteDisabled=true;}
            i32 alpha=wrapping_sub(255,((number(8)-number(p->position.y))*number(255)/number(128)).truncate_int());if(alpha<64)alpha=64;vm.color1.d3dColor=signed_bits((u32(vm.color1.d3dColor)&0xffffffu)|(u32(alpha)<<24));
        }else if(!p->onscreen){actions.sprite(vm,wrapping_add(p->type,172));p->onscreen=1;vm.color1.d3dColor=-1;vm.zWriteDisabled=true;}
        actions.draw(vm);
]==] s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "4b08b3ea7adafa0234c1bafa55380acce120dfffd5dec79c3fdd4b3f87a5ffed")
  message(FATAL_ERROR "Item draw pass postimage changed: ItemPool.cpp")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
cmake_language(DEFER CALL th08_item_draw_pass_ItemPool_cpp)
function(th08_item_draw_pass_ItemSystem_cpp)
 set(p "${CMAKE_BINARY_DIR}/core/th08_web/cpp/game/ItemSystem.cpp")
 file(READ "${p}" s)
 string(REPLACE "\r\n" "\n" s "${s}")
 string(SHA256 before "${s}")
 if(NOT before STREQUAL "599a5c7c860a669c2d0c9b66e009da3fe0440741b74b2b65fe1b5755eaef7b2a")
  message(FATAL_ERROR "Item draw pass preimage changed: ItemSystem.cpp")
 endif()
 string(REPLACE [==[    input.player=p.motion.movement.position;input.height=p.context.extent.y;input.focused=p.motion.form.focused;input.character=p.context.character;input.player_state=p.life.state;
    input.shooting=p.shots.shooting_timer;input.gauge_lock=p.item_gauge_lock;input.replay_flags=p.context.replay_flags;
    reward_input.collect_line=player.profile(false).item_collect_line;reward_input.difficulty=difficulty;reward_input.bomb_triggered=p.bomb.triggered;reward_input.bomb_active=p.bomb.active;reward_input.focused=p.motion.form.focused;reward_input.time_spell=p.context.time_spell;
    updater.update();p.item_gauge_lock=input.gauge_lock;p.context.replay_flags=input.replay_flags;synchronize();return !failed;
}
bool ItemSystem::draw(const Vec2& offset){if(failed)return false;pool.draw(offset);return !failed;}
void ItemSystem::time_orb(){
    read_hud();
    auto& p=player.status();reward_input.hud_flags=p.context.hud_flags;reward_input.bomb_triggered=p.bomb.triggered;reward_input.bomb_active=p.bomb.active;reward_input.focused=p.motion.form.focused;reward_input.gauge_lock=p.item_gauge_lock;
    rewards.time_orb(nullptr);failed|=rewards.failed;p.context.hud_flags=reward_input.hud_flags;write_hud();synchronize();
}
]==] [==[    input.player=p.motion.movement.position;input.height=p.context.extent.y;input.focused=p.motion.form.focused;input.character=p.context.character;input.player_state=p.life.state;
    input.shooting=p.shots.shooting_timer;input.gauge_lock=p.item_gauge_lock;input.replay_flags=p.context.replay_flags;
    reward_input.collect_line=player.profile(false).item_collect_line;reward_input.difficulty=difficulty;reward_input.bomb_triggered=p.bomb.triggered;reward_input.bomb_active=p.bomb.active;reward_input.focused=p.motion.form.focused;reward_input.time_spell=p.context.time_spell;
    updater.update();p.item_gauge_lock=input.gauge_lock;p.context.replay_flags=input.replay_flags;synchronize();return !failed;
}
bool ItemSystem::draw(const Vec2& offset){if(failed)return false;
#if defined(__3DS__)
    renderer.begin_item_pass();
#endif
    pool.draw(offset);
#if defined(__3DS__)
    renderer.end_item_pass();
#endif
    return !failed;
}
void ItemSystem::time_orb(){
    read_hud();
    auto& p=player.status();reward_input.hud_flags=p.context.hud_flags;reward_input.bomb_triggered=p.bomb.triggered;reward_input.bomb_active=p.bomb.active;reward_input.focused=p.motion.form.focused;reward_input.gauge_lock=p.item_gauge_lock;
    rewards.time_orb(nullptr);failed|=rewards.failed;p.context.hud_flags=reward_input.hud_flags;write_hud();synchronize();
}
]==] s "${s}")
 string(SHA256 after "${s}")
 if(NOT after STREQUAL "1057a7ad3fdbcb36685c1bef59f01bc42d971173e307c029bce251af4e11a62b")
  message(FATAL_ERROR "Item draw pass postimage changed: ItemSystem.cpp")
 endif()
 file(CONFIGURE OUTPUT "${p}" CONTENT "${s}" @ONLY)
endfunction()
cmake_language(DEFER CALL th08_item_draw_pass_ItemSystem_cpp)
