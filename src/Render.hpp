#pragma once

#include <AnmRenderer.hpp>
#include <TextureStore.hpp>
#include <map>
#include <touhou_ctr/FrameLifecycle.hpp>
#include <touhou_ctr/OffscreenSurface.hpp>
#include <touhou_ctr/ScreenBatch.hpp>

namespace Th08Ctr
{
class Render final : public th08::SpriteBackend
{
public:
    Render();
    ~Render();
    bool Initialize();
    bool Begin();
    void Present();
    void SetTextures(th08::TextureStore &store) { textures = &store; }
    void Overlay(const th08::Vec2 &origin, const th08::Vec2 &extent, u32 color);
    unsigned DrawCalls() const { return drawCalls; }
    unsigned TextureUploads() const { return uploads; }
    bool Failed() const { return failed; }

    th08::PipelineState &pipeline() override { return drawState; }
    void bind_texture(th08::u32 handle) override { boundTexture = handle; }
    void destination_blend(th08::BlendParameter blend) override { drawState.destinationBlend = blend; }
    void write_depth(bool enabled) override { drawState.depthWrite = enabled; }
    void triangles(const th08::SpriteVertex *vertices, th08::u32 count) override;
    void transform(th08::MatrixParameter kind, const th08::Matrix4 &matrix) override;
    void set_viewport(const th08::Viewport &next) override { viewport = next; }
    void texture_factor(th08::u32 color) override { drawState.textureFactor = color; }
    void vertex_format(th08::VertexFormat) override {}
    void draw(th08::Primitive primitive, th08::VertexFormat format, const void *vertices, th08::u32 count) override;
    void clear_target(th08::u32 flags, th08::u32 color, float depth, th08::u32 stencil) override;

private:
    using Vertex = TouhouCtr::BasicSpriteVertex<th08::Vec3, th08::Vec2>;
    using Screen = TouhouCtr::ScreenBatch<Vertex, false>;
    struct Texture
    {
        C3D_Tex gpu{};
        th08::u32 revision = 0;
        unsigned width = 0;
        unsigned height = 0;
    };

    Texture *GetTexture(th08::u32 handle);
    void ApplyState(Texture *texture, bool world);
    void Submit(GPU_Primitive_t type, const Vertex *vertices, unsigned count);

    TouhouCtr::SpritePipeline<Vertex> sprites;
    TouhouCtr::FrameLifecycle frames;
    TouhouCtr::OffscreenSurface scene;
    C3D_RenderTarget *screen = nullptr;
    th08::TextureStore *textures = nullptr;
    th08::PipelineState drawState;
    th08::Viewport viewport;
    std::array<th08::Matrix4, 4> matrices;
    std::map<th08::u32, Texture> uploaded;
    th08::u32 boundTexture = 0;
    unsigned drawCalls = 0, uploads = 0;
    bool failed = false;
};
}
