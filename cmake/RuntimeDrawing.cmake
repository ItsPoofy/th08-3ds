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
 string(REPLACE "!environment.dialogue&&!environment.transition"
    "!environment.paused&&!environment.retrying" s "${s}")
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
