
option(TH08_NATIVE_COLLISION "Use bounded single-precision collision math" ON)
if(NOT TH08_NATIVE_COLLISION)
    return()
endif()
foreach(source PlayerCollision BulletMotion BulletUpdate AnmExecutor ItemUpdate EnemyFamiliars ItemPool GameMath Timer)
    set(input "${portable}/th08_web/cpp/game/${source}.cpp")
    file(READ "${input}" collision)
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${input}")
    string(REPLACE "#include \"GameMath.hpp\"" "#include \"GameMath.hpp\"\n#include \"../../../portable/numeric/SpriteNumber.hpp\"" collision "${collision}")
    if(source STREQUAL "PlayerCollision")
        string(REPLACE "Box box(const Vec2& p,const Vec2& size,float margin=0){" [=[
Box box(const Vec2& p,const Vec2& size,float margin=0){
    // Preserve the original subtract/add order and Single precision rounding.
    if(single_precision_nearest() && touhou::numeric::sprite_range({p.x,p.y,size.x,size.y,margin})){
        const float hx=size.x*.5f,hy=size.y*.5f;
        return {{(p.x-hx)-margin,(p.y-hy)-margin},{(hx+p.x)+margin,(hy+p.y)+margin}};
    }
]=] collision "${collision}")
        string(REPLACE "Box vector_box(const Vec2& p,const Vec2& size){" [=[
Box vector_box(const Vec2& p,const Vec2& size){
    if(single_precision_nearest() && touhou::numeric::sprite_range({p.x,p.y,size.x,size.y})){
        const float hx=size.x*.5f,hy=size.y*.5f;
        return {{p.x-hx,p.y-hy},{p.x+hx,p.y+hy}};
    }
]=] collision "${collision}")
    elseif(source STREQUAL "BulletMotion")
        string(REPLACE "bool bullet_in_view(const Vec3& p,float width,float height)noexcept{" [=[
bool bullet_in_view(const Vec3& p,float width,float height)noexcept{
    if(single_precision_nearest() && touhou::numeric::sprite_range({p.x,p.y,width,height})){
        const float hx=width*.5f,hy=height*.5f;
        return !(hx+p.x<0) && !(384.f<p.x-hx) && !(hy+p.y<0) && !(448.f<p.y-hy);
    }
]=] collision "${collision}")
        set(anchor [=[        }else speed=(number(b.speed)-s.timer.value()*number(b.speed)/Extended::from_int(s.integer_a)).to_float();
        direction(b.velocity,b.angle,(number(speed)*rate).to_float());s.timer.tick(timing);break;]=])
        string(FIND "${collision}" "${anchor}" where)
        if(where LESS 0)
            message(FATAL_ERROR "Bullet deceleration anchor changed")
        endif()
        string(REPLACE "${anchor}" [=[        }else{
            // Original TH08 uses separate single-precision clock, product,
            // division and subtraction. Restrict native evaluation to
            // bounded finite inputs; preserve the complete extended fallback.
            const bool native=single_precision_nearest()&&s.integer_a>0&&s.integer_a<=32768&&
                s.timer.current>=0&&s.timer.current<s.integer_a&&s.timer.fraction>=0.f&&s.timer.fraction<1.f&&
                touhou::numeric::sprite_range({s.timer.fraction,b.speed});
            if(native){const float elapsed=float(s.timer.current)+s.timer.fraction;
                speed=b.speed-(elapsed*b.speed)/float(s.integer_a);}
            else speed=(number(b.speed)-s.timer.value()*number(b.speed)/Extended::from_int(s.integer_a)).to_float();
        }
        direction(b.velocity,b.angle,(number(speed)*rate).to_float());s.timer.tick(timing);break;]=] collision "${collision}")
    elseif(source STREQUAL "BulletUpdate")
        string(REPLACE "void move(Vec3& position,const Vec3& velocity,float divisor=1){" [=[
[[gnu::noinline]] void move_fallback(Vec3& position,const Vec3& velocity,float divisor){
    if(single_precision_nearest() && touhou::numeric::sprite_range(
        {position.x,position.y,position.z,velocity.x,velocity.y,velocity.z,divisor})){
        if(divisor==1){position.x+=velocity.x;position.y+=velocity.y;position.z+=velocity.z;}
        else{const float inverse=1.f/divisor;
            position.x+=inverse*velocity.x;position.y+=inverse*velocity.y;position.z+=inverse*velocity.z;}
        return;
    }
]=] collision "${collision}")
        string(REPLACE "#include \"BulletUpdate.hpp\"" "#include \"BulletUpdate.hpp\"\n#include \"../../../portable/numeric/SpriteNumber.hpp\"" collision "${collision}")
        set(anchor [=[
}
}
void BulletUpdate::cancel_reward]=])
        string(FIND "${collision}" "${anchor}" where)
        if(where LESS 0)
            message(FATAL_ERROR "Bullet movement wrapper anchor changed")
        endif()
        string(REPLACE "${anchor}" [=[
}
// Fast common normal/cancellation movement. Avoid entering the large extended
// fallback stack frame for bounded binary32 operands. Keep every addition in
// its original order, including the signs of zero on the Z component.
[[gnu::always_inline]] inline void move(Vec3& position,const Vec3& velocity,float divisor=1){
    const auto bounded=[](float value){
        const auto magnitude=std::bit_cast<u32>(value)&0x7fffffffu;
        constexpr auto minimum=std::bit_cast<u32>(0x1p-20f),maximum=std::bit_cast<u32>(0x1p20f);
        return !magnitude||magnitude-minimum<=maximum-minimum;
    };
    if((divisor==1.f||divisor==2.f)&&single_precision_nearest()&&
       bounded(position.x)&&bounded(position.y)&&bounded(position.z)&&
       bounded(velocity.x)&&bounded(velocity.y)&&bounded(velocity.z)){
        if(divisor==1.f){position.x+=velocity.x;position.y+=velocity.y;position.z+=velocity.z;}
        else{position.x+=.5f*velocity.x;position.y+=.5f*velocity.y;position.z+=.5f*velocity.z;}
        return;
    }
    move_fallback(position,velocity,divisor);
}
}
void BulletUpdate::cancel_reward]=] collision "${collision}")
    elseif(source STREQUAL "AnmExecutor")
        string(REPLACE "    if(vm.scaleGrowth.y!=0){vm.scale.y=(number(vm.scale.y)+number(timing.rate)*number(vm.scaleGrowth.y)).to_float();vm.updateScale=true;}" [=[
    const auto grow=[&](float scale,float rate,float growth){
        if(rate==1.f && single_precision_nearest() &&
           touhou::numeric::sprite_range({scale,growth}))
            return scale+growth;
        return (number(scale)+number(rate)*number(growth)).to_float();
    };
    if(vm.scaleGrowth.y!=0){vm.scale.y=grow(vm.scale.y,timing.rate,vm.scaleGrowth.y);vm.updateScale=true;}
]=] collision "${collision}")
        string(REPLACE "vm.scale.x=(number(vm.scale.x)+number(timing.rate)*number(vm.scaleGrowth.x)).to_float();" "vm.scale.x=grow(vm.scale.x,timing.rate,vm.scaleGrowth.x);" collision "${collision}")
        # Positive zero plus positive zero is exact in every supported mode.
        string(REPLACE "    vm.uvScrollPos.x=add(vm.uvScrollPos.x,vm.uvScrollVel.x);wrap_uv(vm.uvScrollPos.x);" [=[
    const auto scroll=[](float& position,float velocity){
        u32 positionBits, velocityBits;
        std::memcpy(&positionBits,&position,sizeof(positionBits));
        std::memcpy(&velocityBits,&velocity,sizeof(velocityBits));
        if((positionBits|velocityBits)!=0){
            position=add(position,velocity);
            wrap_uv(position);
        }
    };
    scroll(vm.uvScrollPos.x,vm.uvScrollVel.x);
]=] collision "${collision}")
        string(REPLACE "    vm.uvScrollPos.y=add(vm.uvScrollPos.y,vm.uvScrollVel.y);wrap_uv(vm.uvScrollPos.y);" "    scroll(vm.uvScrollPos.y,vm.uvScrollVel.y);" collision "${collision}")
        string(REPLACE "    vm->matrix1.m[0][0]=Scalar::div(s.widthPx,256);" [=[
    if(single_precision_nearest() && s.width!=0 && s.height!=0 &&
       touhou::numeric::sprite_range({s.widthPx,s.heightPx,s.width,s.height,s.scaleFactor.x,s.scaleFactor.y})){
        vm->matrix1.m[0][0]=s.widthPx*(1.f/256.f);vm->matrix1.m[1][1]=s.heightPx*(1.f/256.f);
        vm->matrix3.m[0][0]=(s.widthPx/s.width)*s.scaleFactor.x;
        vm->matrix3.m[1][1]=(s.heightPx/s.height)*s.scaleFactor.y;
        vm->matrix2=vm->matrix1;return 0;
    }
    vm->matrix1.m[0][0]=Scalar::div(s.widthPx,256);
]=] collision "${collision}")
        string(REPLACE "float mix(float from,float to,float t){" [=[
float mix(float from,float to,float t){
    if(single_precision_nearest() && touhou::numeric::sprite_range({from,to,t}))
        return t*(to-from)+from;
]=] collision "${collision}")
        string(REPLACE "u8 mix_byte(u8 from,u8 to,float t){" [=[
u8 mix_byte(u8 from,u8 to,float t){
    if(single_precision_nearest() && t>=0 && t<=1)
        return static_cast<u8>(static_cast<i32>(t*float(i32(to)-from)+float(from)));
]=] collision "${collision}")
        string(REPLACE "else weight=(number(vm.interpCurrentTimers[i].value().to_float())/vm.interpEndTimers[i].value()).to_float();" [=[
        else {
            const auto &elapsed=vm.interpCurrentTimers[i];
            const auto &total=vm.interpEndTimers[i];
            if(single_precision_nearest() && elapsed.current>=0 && elapsed.current<=32768 &&
               total.current<=32768 && elapsed.fraction>=0 && elapsed.fraction<1 &&
               total.fraction>=0 && total.fraction<1)
                weight=(float(elapsed.current)+elapsed.fraction)/(float(total.current)+total.fraction);
            else weight=(number(elapsed.value().to_float())/total.value()).to_float();
        }
]=] collision "${collision}")
    elseif(source STREQUAL "ItemUpdate")
        set(legacy_product "${CMAKE_CURRENT_SOURCE_DIR}/src/LegacySingleProduct.inc")
        configure_file("${legacy_product}" "${game}/LegacySingleProduct.inc" COPYONLY)
        string(REPLACE "#include <cmath>" "#include <cmath>\n#include <bit>" collision "${collision}")
        string(REPLACE "namespace th08 {" "namespace th08 {\n#include \"LegacySingleProduct.inc\"" collision "${collision}")
        string(REPLACE [=[
                const float angle=aim(context.player,p->position);p->velocity.x=(cosine(angle)*number(human.item_homing_speed)).to_float();p->velocity.y=(sine(angle)*number(human.item_homing_speed)).to_float();
]=] [=[
                const float angle=aim(context.player,p->position);
                if(single_precision_nearest()){
                    p->velocity.x=single_product(std::cos(double(angle)),human.item_homing_speed);
                    p->velocity.y=single_product(std::sin(double(angle)),human.item_homing_speed);
                }else{
                    p->velocity.x=(cosine(angle)*number(human.item_homing_speed)).to_float();
                    p->velocity.y=(sine(angle)*number(human.item_homing_speed)).to_float();
                }
]=] collision "${collision}")
        string(REPLACE "p->velocity.y=(number(.05f)*number(timing.rate)+number(p->velocity.y)).to_float();" [=[
p->velocity.y=single_precision_nearest()&&touhou::numeric::sprite_range({timing.rate,p->velocity.y})?
            .05f*timing.rate+p->velocity.y:(number(.05f)*number(timing.rate)+number(p->velocity.y)).to_float();
]=] collision "${collision}")
        string(REPLACE "void move(ItemState& item,float rate){" [=[
void move(ItemState& item,float rate){
    if(single_precision_nearest() && touhou::numeric::sprite_range(
        {item.position.x,item.position.y,item.position.z,item.velocity.x,item.velocity.y,item.velocity.z,rate})){
        item.position.x+=item.velocity.x*rate;
        item.position.y+=item.velocity.y*rate;
        item.position.z+=item.velocity.z*rate;
        return;
    }
]=] collision "${collision}")
        string(REPLACE "const float f=(p->timer.value()/number(60)).to_float(),inverse=Scalar::sub(1,f);" [=[
                const bool native=single_precision_nearest() && p->timer.current>=0 &&
                    p->timer.fraction>=0 && p->timer.fraction<1;
                const float f=native?(float(p->timer.current)+p->timer.fraction)/60.f:(p->timer.value()/number(60)).to_float();
                const float inverse=native?1.f-f:Scalar::sub(1,f);
]=] collision "${collision}")
        string(REPLACE "const auto blend=[&](float target,float start){return (number(Scalar::mul(target,f))+number(Scalar::mul(start,inverse))).to_float();};" [=[
                const auto blend=[&](float target,float start){
                    if(native && touhou::numeric::sprite_range({target,start}))return target*f+start*inverse;
                    return (number(Scalar::mul(target,f))+number(Scalar::mul(start,inverse))).to_float();
                };
]=] collision "${collision}")
        string(REPLACE "const auto limit=number(context.height)+number(16);if(p->state==0&&(limit<number(p->position.y)||limit==number(p->position.y)))" [=[
            const bool native=single_precision_nearest() &&
                touhou::numeric::sprite_range({context.height,p->position.y,falling,p->velocity.y});
            const auto below=[&](){
                if(native)return context.height+16.f<=p->position.y;
                const auto limit=number(context.height)+number(16);
                return limit<number(p->position.y)||limit==number(p->position.y);
            };
            if(p->state==0&&below())
]=] collision "${collision}")
        string(REPLACE "else p->velocity.y=(number(.03f)*number(falling)+number(p->velocity.y)).to_float();" "else p->velocity.y=native?.03f*falling+p->velocity.y:(number(.03f)*number(falling)+number(p->velocity.y)).to_float();" collision "${collision}")
    elseif(source STREQUAL "EnemyFamiliars")
        string(REPLACE "void EnemyFamiliars::scatter(const Vec3& origin,float limit,i32 mode){" [=[
void EnemyFamiliars::scatter(const Vec3& origin,float limit,i32 mode){
    if(single_precision_nearest() && touhou::numeric::sprite_range({origin.x,origin.y,origin.z,limit})){
        // Scaling by the RNG's exact powers of two preserves rounding and
        // the two next32() calls. The multiplication with a trig result still
        // uses the original extended operand.
        const float radius=(float(random.next32())*0x1p-32f)*limit;
        const float angle=((float(random.next32())*0x1p-31f)-1.f)*3.1415927410125732f;
        const auto x=(cosine(angle)*number(radius)).to_float();
        const auto y=(sine(angle)*number(radius)).to_float();
        actions.item({x+origin.x,y+origin.y,0.f+origin.z},7,mode);
        return;
    }
]=] collision "${collision}")
    elseif(source STREQUAL "ItemPool")
        string(REPLACE "#include \"ItemPool.hpp\"" "#include \"ItemPool.hpp\"\n#include \"../../../portable/numeric/SpriteNumber.hpp\"" collision "${collision}")
        string(REPLACE "else if(mode==3||mode==5){item->velocity.y=(number(-2)-rng.range(.2f)).to_float();item->velocity.x=rng.signed_range(.6f).to_float();" [=[
        else if(mode==3||mode==5){
            if(single_precision_nearest()){
                item->velocity.y=-2.f-(float(rng.next32())*0x1p-32f)*.2f;
                item->velocity.x=((float(rng.next32())*0x1p-31f)-1.f)*.6f;
            }else{
                item->velocity.y=(number(-2)-rng.range(.2f)).to_float();
                item->velocity.x=rng.signed_range(.6f).to_float();
            }
]=] collision "${collision}")
    elseif(source STREQUAL "GameMath")
        string(REPLACE "float add_angle(float angle,float delta) noexcept {" [=[
float add_angle(float angle,float delta) noexcept {
    if(single_precision_nearest() && touhou::numeric::sprite_range({angle,delta})){
        float result=angle+delta;
        constexpr float Pi=3.1415927410125732f, Tau=6.283185482025147f;
        // One turn covers the normal sprite/bullet path. Keep the original
        // bounded loop for unusual values rather than changing wrap semantics.
        if(result>Pi){result-=Tau;if(result>=-Pi&&result<=Pi)return result;}
        else if(result<-Pi){result+=Tau;if(result>=-Pi&&result<=Pi)return result;}
        else return result;
    }
]=] collision "${collision}")
    elseif(source STREQUAL "Timer")
        string(REPLACE "fraction=Scalar::add(fraction,t.rate);" [=[
        fraction=single_precision_nearest() && fraction>=0.f && fraction<1.f && t.rate>=0.f && t.rate<=.99f
            ? fraction+t.rate:Scalar::add(fraction,t.rate);
]=] collision "${collision}")
    endif()
    file(CONFIGURE OUTPUT "${game}/${source}.cpp" CONTENT "${collision}" @ONLY)
endforeach()


# Player-shot hitboxes use ordered single-precision half-size/add/subtract.
# Keep the retail arithmetic for modes or coordinates outside that range.
set(shot_file "${game}/PlayerShotHit.cpp")
file(READ "${shot_file}" shot_bounds)
set(bounds_anchor "Bounds bounds(const Vec3& p,const Vec3& s){")
string(FIND "${shot_bounds}" "${bounds_anchor}" shot_bounds_at)
if(shot_bounds_at LESS 0)
    message(FATAL_ERROR "TH08 player-shot bounds did not match")
endif()
string(PREPEND shot_bounds "#include \"../../../portable/numeric/SpriteNumber.hpp\"\n")
string(REPLACE "${bounds_anchor}" [=[
Bounds bounds(const Vec3& p,const Vec3& s){
    if(single_precision_nearest()&&touhou::numeric::sprite_range({p.x,p.y,s.x,s.y})){
        const float hx=s.x*.5f,hy=s.y*.5f;
        return {{p.x-hx,p.y-hy},{hx+p.x,hy+p.y}};
    }
]=] shot_bounds "${shot_bounds}")
file(CONFIGURE OUTPUT "${shot_file}" CONTENT "${shot_bounds}" @ONLY)


# Classify bounded IEEE-754 operands by their magnitude bits on ARM11.
# Unsigned subtraction rejects values outside the range, including NaNs;
# both signed zero encodings still take the same fast path.
set(path "${core}/portable/numeric/SpriteNumber.hpp")
file(READ "${path}" s)
string(PREPEND s "#include <bit>\n#include <cstdint>\n")
set(anchor "    for(float v:values){const float a=std::fabs(v);if(a!=0&&!(a>=0x1p-20f&&a<=0x1p20f))return false;}")
string(FIND "${s}" "${anchor}" at)
if(at LESS 0)
    message(FATAL_ERROR "TH08 sprite range anchor missing")
endif()
string(REPLACE "${anchor}" [=[
constexpr auto minimum=std::bit_cast<std::uint32_t>(0x1p-20f);
constexpr auto maximum=std::bit_cast<std::uint32_t>(0x1p20f);
for(const float value:values){
    const auto magnitude=std::bit_cast<std::uint32_t>(value)&0x7fffffffu;
    if(magnitude!=0 && magnitude-minimum>maximum-minimum)
        return false;
}
]=] s "${s}")
file(CONFIGURE OUTPUT "${path}" CONTENT "${s}" @ONLY)
