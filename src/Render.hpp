#pragma once

#include <AnmRenderer.hpp>
#include <TextureStore.hpp>
#include <cstdio>
#include <map>
#include <touhou_ctr/FrameLifecycle.hpp>
#include <touhou_ctr/LinearEyeFog.hpp>
#include <touhou_ctr/SurfaceBlit.hpp>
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
    bool ReleaseIdleTexture();
    bool Begin();
    void Clear();
    void Present();
    bool FadeToTitle();
    int titleFade = 0;
    void Reset();
    void KickPass()
    {
        if (frames.IsOpen() && frames.HasUnstartedDraws() && frames.Queued() < 14)
            frames.StartRecorded(sprites);
    }
    bool PrepareForApplet() { return frames.PrepareForApplet(); }
    bool IsOpen() const { return frames.IsOpen(); }
    bool DrawImage(th08::u32 handle, int x, int y, unsigned logicalWidth, unsigned logicalHeight);
    bool Capture(th08::u32 handle, TouhouCtr::SurfaceRect source, TouhouCtr::SurfaceRect destination);
    C3D_Tex *MenuTexture(th08::u32 handle);
    void SetTextures(th08::TextureStore &store);
    void Overlay(const th08::Vec2 &origin, const th08::Vec2 &extent, u32 color);
    unsigned DrawCalls() const { return drawCalls; }
    unsigned VerticesUsed() const { return sprites.Used(); }
    unsigned TextureUploads() const { return uploads; }
    bool Failed() const { return failed; }
    void LogFailure(std::FILE *output) const;
#ifdef TH08_PERF_TEST
    u32 PerfPlayfieldHash();
    bool PerfDumpScene();
#endif

    th08::PipelineState &pipeline() override { return drawState; }
    void bind_texture(th08::u32 handle) override { boundTexture = handle; }
    void destination_blend(th08::BlendParameter blend) override { drawState.destinationBlend = blend; }
    void write_depth(bool enabled) override { drawState.depthWrite = enabled; }
    void triangles(const th08::SpriteVertex *vertices, th08::u32 count) override;
    void transform(th08::MatrixParameter kind, const th08::Matrix4 &matrix) override;
    void set_viewport(const th08::Viewport &next) override;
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
        bool prepared = false;
        unsigned uses = 0;
        unsigned idleFrames = 0;
    };

    Texture *GetTexture(th08::u32 handle, bool optional = false);
    void WarmTexture(th08::u32 handle);
    bool FlushBeforeSplit();
    void ApplyState(Texture *texture, bool world);
    void Submit(GPU_Primitive_t type, const Vertex *vertices, unsigned count, bool stage = false);

    TouhouCtr::SpritePipeline<Vertex> sprites;
    TouhouCtr::FrameLifecycle frames;
    TouhouCtr::OffscreenSurface scene;
    C3D_RenderTarget *screen = nullptr, *bottom = nullptr;
    th08::TextureStore *textures = nullptr;
    th08::PipelineState drawState;
    th08::Viewport viewport;
    std::array<th08::Matrix4, 4> matrices;
    C3D_Mtx screenClip{}, worldClip{};
    bool worldClipDirty = true;
#ifdef TH08_PERF_TEST
    bool oldScissor = false;
#endif
    std::map<th08::u32, Texture> uploaded;
    std::map<th08::u32, std::unique_ptr<TouhouCtr::OffscreenSurface>> captures;
    TouhouCtr::LinearEyeFog eyeFog;
    C3D_FVec eyeZ{};
    th08::u32 boundTexture = 0;
    bool textureBound = false;
    unsigned drawCalls = 0, uploads = 0, residentBytes = 0;
    void Fail(const char *reason, unsigned first = 0, unsigned second = 0);
    bool failed = false;
    const char *failure = nullptr;
    unsigned failureFirst = 0, failureSecond = 0;
};
}
