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
