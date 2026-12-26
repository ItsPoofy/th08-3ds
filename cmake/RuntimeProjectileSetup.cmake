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
