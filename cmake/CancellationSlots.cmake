
if(NOT TH08_NATIVE_COLLISION)
    return()
endif()
file(READ "${portable}/th08_web/cpp/game/PlayerCollision.hpp" cancel_header)
string(REPLACE "#include \"DamageRegions.hpp\"" "#include \"DamageRegions.hpp\"\n#include <touhou_ctr/ActiveSlots.hpp>\n#if __has_include(<touhou_ctr/OrderedRegionGrid.hpp>)\n#include <touhou_ctr/OrderedRegionGrid.hpp>\n#define TH08_ORDERED_REGION_GRID 1\n#endif" cancel_header "${cancel_header}")
string(REPLACE "    i32 barrier(const Vec2& position);" [=[
    // The player, effects and enemy jobs publish regions before the bullet
    // pass. Within the scan the collision callbacks may change region state.
    class ScanScope
    {
        PlayerCollision &owner;
        bool nested;
    public:
        explicit ScanScope(PlayerCollision &owner);
        ~ScanScope();
        ScanScope(const ScanScope&)=delete;
        ScanScope& operator=(const ScanScope&)=delete;
    };
    i32 barrier(const Vec2& position);
private:
    struct ScanRegion
    {
        Vec2 center, extent, lower, upper;
        float sine=0, cosine=1, radiusSquared=0;
        float broadExtent=0;
        unsigned shape=0;
        bool native=false;
    };
    ScanRegion prepared[192]{};
    using RegionMask= TouhouCtr::SlotMask<192>;
    RegionMask liveRegions;
#ifdef TH08_ORDERED_REGION_GRID
    TouhouCtr::OrderedRegionGrid<192,8,64> regionGrid;
#endif
    bool hasRegions=false;
    void index_region(unsigned id, const ScanRegion& shape);
    bool scanning=false;
    void refresh_regions();
public:
]=] cancel_header "${cancel_header}")
file(CONFIGURE OUTPUT "${game}/PlayerCollision.hpp" CONTENT "${cancel_header}" @ONLY)

# The bounded native box helpers are emitted by CollisionMath.cmake first.
file(READ "${game}/PlayerCollision.cpp" cancel_source)
string(REPLACE "i32 PlayerCollision::barrier(const Vec2& p){\n    for(auto& r:regions.cancelling){if(!r.active)continue;bool hit=false;" [=[
PlayerCollision::ScanScope::ScanScope(PlayerCollision &owner):owner(owner),nested(owner.scanning)
{
    owner.scanning=true;
    owner.refresh_regions();
}
PlayerCollision::ScanScope::~ScanScope()
{
    owner.scanning=nested;
    if(nested)owner.refresh_regions();
}
void PlayerCollision::index_region(unsigned id, const ScanRegion& shape)
{
#ifdef TH08_ORDERED_REGION_GRID
    Vec2 lower=shape.lower, upper=shape.upper;
    if(shape.shape!=0){
        // Use broad bounds only. The padded box covers float rounding in the
        // exact narrow test, and the outside bands also include offscreen points.
        const float extent=shape.broadExtent + 4.f;
        lower={shape.center.x-extent,shape.center.y-extent};
        upper={shape.center.x+extent,shape.center.y+extent};
    }
    regionGrid.Include(id,lower.x,lower.y,upper.x,upper.y);
#else
    (void)id;
    (void)shape;
#endif
}
void PlayerCollision::refresh_regions()
{
    if(!scanning)return;
    liveRegions={};
#ifdef TH08_ORDERED_REGION_GRID
    regionGrid.Clear();
#endif
    hasRegions=false;
    const bool native=single_precision_nearest();
    for(unsigned i=0;i<192;++i){
        const auto &r=regions.cancelling[i];
        if(!r.active)continue;
        hasRegions=true;
        liveRegions.Include(i);
        auto &shape=prepared[i];
        shape.native=native && touhou::numeric::sprite_range(
            {r.position.x,r.position.y,r.dimensions.x,r.dimensions.y,r.radius,r.angle});
        if(!shape.native){
#ifdef TH08_ORDERED_REGION_GRID
            regionGrid.IncludeUnbounded(i);
#endif
            continue;
        }
        shape.center=r.position;
        if(r.radius!=0){
            shape.shape=1;
            shape.radiusSquared=r.radius*r.radius;
            shape.broadExtent=std::fabs(r.radius);
        }else if(r.angle!=0){
            shape.shape=2;
            shape.sine=sine(-r.angle).to_float();
            shape.cosine=cosine(-r.angle).to_float();
            shape.extent={r.dimensions.x*.5f,r.dimensions.y*.5f};
            shape.broadExtent=std::fabs(shape.extent.x)+std::fabs(shape.extent.y);
        }else{
            shape.shape=0;
            const auto a=box(r.position,r.dimensions);
            shape.lower=a.lower;shape.upper=a.upper;
        }
        index_region(i,shape);
    }
}
i32 PlayerCollision::barrier(const Vec2& p){
    if(scanning && !hasRegions)return 0;
    const bool native_point=scanning && single_precision_nearest() && touhou::numeric::sprite_range({p.x,p.y});
#ifdef TH08_ORDERED_REGION_GRID
    const auto candidates=native_point?regionGrid.At(p.x,p.y):RegionMask{};
    auto cursor=RegionMask::Cursor(native_point?candidates:liveRegions);
#else
    auto cursor=RegionMask::Cursor(liveRegions);
#endif
    unsigned sequential=0;
    const auto next=[&](){return scanning?cursor.Next():sequential++;};
    for(unsigned i=next();i<192;i=next()){
        auto& r=regions.cancelling[i];if(!r.active)continue;bool hit=false;
        if(native_point && prepared[i].native){
            const auto &shape=prepared[i];
            if(shape.shape==0)
                hit=overlap(p,p,{shape.lower,shape.upper});
            else{
                const float x=p.x-shape.center.x,y=p.y-shape.center.y;
                if(shape.shape==1)
                    hit=x*x+y*y<shape.radiusSquared;
                else{
                    const float pX=shape.cosine*x-shape.sine*y;
                    const float pY=shape.cosine*y+shape.sine*x;
                    const auto half=shape.extent;
                    hit=-half.x<=pX&&pX<=half.x&&-half.y<=pY&&pY<=half.y;
                }
            }
            if(hit){cancel_item=r.cancel_item;r.damage_dealt=wrapping_add(r.damage_dealt,1);return 2;}
            continue;
        }
]=] cancel_source "${cancel_source}")
string(REPLACE "actions.randomize_integrity();actions.die();" "actions.randomize_integrity();actions.die();refresh_regions();" cancel_source "${cancel_source}")
string(REPLACE "actions.graze(p,false);return 1;" "actions.graze(p,false);refresh_regions();return 1;" cancel_source "${cancel_source}")
string(REPLACE "actions.graze(movement.position,true);return 2;" "actions.graze(movement.position,true);refresh_regions();return 2;" cancel_source "${cancel_source}")
file(CONFIGURE OUTPUT "${game}/PlayerCollision.cpp" CONTENT "${cancel_source}" @ONLY)

file(READ "${portable}/th08_web/cpp/game/BulletSystem.cpp" cancel_bullet_source)
string(REPLACE "void BulletSystem::clear(i32 mode){failed|=" "void BulletSystem::clear(i32 mode){PlayerCollision::ScanScope scan(player.collision());failed|=" cancel_bullet_source "${cancel_bullet_source}")
string(REPLACE "if(!updater.update_bullets()||!lasers.update())return false;" "{PlayerCollision::ScanScope scan(player.collision());if(!updater.update_bullets()||!lasers.update())return false;}" cancel_bullet_source "${cancel_bullet_source}")
file(CONFIGURE OUTPUT "${game}/BulletSystem.cpp" CONTENT "${cancel_bullet_source}" @ONLY)

file(READ "${portable}/th08_web/cpp/game/EnemySystem.cpp" cancel_enemy_source)
string(REPLACE "bool EnemySystem::clear_projectiles(i32 mode){publish_player();" "bool EnemySystem::clear_projectiles(i32 mode){publish_player();PlayerCollision::ScanScope scan(player.collision());" cancel_enemy_source "${cancel_enemy_source}")
string(REPLACE "bool EnemySystem::cancel_projectiles(i32 maximum,bool reward,i32& score){publish_player();" "bool EnemySystem::cancel_projectiles(i32 maximum,bool reward,i32& score){publish_player();PlayerCollision::ScanScope scan(player.collision());" cancel_enemy_source "${cancel_enemy_source}")
file(CONFIGURE OUTPUT "${game}/EnemySystem.cpp" CONTENT "${cancel_enemy_source}" @ONLY)
