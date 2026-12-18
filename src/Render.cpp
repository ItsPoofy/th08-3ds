#include "Render.hpp"

#include <array>
#include <bit>
#include <touhou_ctr/ScreenTarget.hpp>
#include <touhou_ctr/SurfaceBlit.hpp>
#include <touhou_ctr/TiledTexture.hpp>
#include <touhou_ctr/sprite_shader.hpp>

namespace Th08Ctr
{
namespace
{
constexpr unsigned SceneWidth = 320, SceneHeight = 240;
constexpr float Scale = 0.5f;

GPU_TESTFUNC Compare(th08::Compare value)
{
    constexpr std::array<GPU_TESTFUNC, 8> values{
        GPU_NEVER, GPU_LESS, GPU_EQUAL, GPU_LEQUAL, GPU_GREATER, GPU_NOTEQUAL, GPU_GEQUAL, GPU_ALWAYS
    };
    return values[unsigned(value)];
}

GPU_TESTFUNC DepthCompare(th08::Compare value)
{
    // D3D uses zero for the near plane. PICA's depth buffer uses one.
    switch (value)
    {
    case th08::Compare::Less: return GPU_GREATER;
    case th08::Compare::LessEqual: return GPU_GEQUAL;
    case th08::Compare::Greater: return GPU_LESS;
    case th08::Compare::GreaterEqual: return GPU_LEQUAL;
    default: return Compare(value);
    }
}

GPU_BLENDFACTOR Blend(th08::BlendFactor value)
{
    constexpr std::array<GPU_BLENDFACTOR, 11> values{
        GPU_ZERO, GPU_ONE, GPU_SRC_COLOR, GPU_ONE_MINUS_SRC_COLOR, GPU_SRC_ALPHA,
        GPU_ONE_MINUS_SRC_ALPHA, GPU_DST_ALPHA, GPU_ONE_MINUS_DST_ALPHA, GPU_DST_COLOR,
        GPU_ONE_MINUS_DST_COLOR, GPU_SRC_ALPHA_SATURATE
    };
    return values[unsigned(value)];
}

GPU_TEVSRC Source(th08::ArgumentSource source)
{
    switch (source)
    {
    case th08::ArgumentSource::Texture: return GPU_TEXTURE0;
    case th08::ArgumentSource::Factor: return GPU_CONSTANT;
    default: return GPU_PRIMARY_COLOR;
    }
}

C3D_Mtx Matrix(const th08::Matrix4 &matrix)
{
    C3D_Mtx out{};
    for (unsigned row = 0; row < 4; row++)
        out.r[row] = FVec4_New(matrix.m[0][row], matrix.m[1][row], matrix.m[2][row], matrix.m[3][row]);
    return out;
}

GPU_TEXTURE_WRAP_PARAM Address(th08::Address mode)
{
    switch (mode)
    {
    case th08::Address::Repeat: return GPU_REPEAT;
    case th08::Address::Mirror: return GPU_MIRRORED_REPEAT;
    case th08::Address::Clamp: return GPU_CLAMP_TO_EDGE;
    }
    return GPU_CLAMP_TO_EDGE;
}
}

Render::Render()
{
    for (auto &matrix : matrices)
        matrix.identity();
    configure_game(4);
}

Render::~Render()
{
    frames.PrepareForExit();
    C3D_FrameSync();
    for (auto &[handle, item] : uploaded)
        if (item.gpu.data)
            C3D_TexDelete(&item.gpu);
    if (screen)
        C3D_RenderTargetDelete(screen);
}

bool Render::Initialize()
{
    screen = TouhouCtr::CreateScreenTarget(GFX_TOP);
    if (!screen || !scene.Initialize(SceneWidth, SceneHeight, GPU_RB_DEPTH16) ||
        !sprites.Initialize(touhou_ctr_sprite_shader, sizeof(touhou_ctr_sprite_shader), 24000, 24000))
        return false;
    frames.Attach(sprites.state);
    return true;
}

bool Render::Begin()
{
    if (!frames.Begin())
        return false;
    sprites.ResetArena();
    for (auto it = uploaded.begin(); it != uploaded.end();)
    {
        if (textures && textures->get(it->first))
            ++it;
        else
        {
            C3D_TexDelete(&it->second.gpu);
            it = uploaded.erase(it);
        }
    }
    drawCalls = 0;
    sprites.Bind();
    TouhouCtr::ClearTarget(scene.Target(), 0xff000000);
    return C3D_FrameDrawOn(scene.Target());
}

void Render::Present()
{
    if (!frames.IsOpen())
        return;
    C3D_FrameSplit(0);
    C3D_RenderTargetClear(screen, C3D_CLEAR_COLOR, 0x000000ff, 0);
    const auto &tex = scene.Texture();
    const Tex3DS_SubTexture sub{SceneWidth, SceneHeight, 0, 1,
                                float(SceneWidth) / tex.width, 1.f - float(SceneHeight) / tex.height};
    {
        Screen composition(sprites);
        Screen::Begin(screen);
        failed |= !Screen::Blit({&scene.Texture(), &sub}, 40, 0);
    }
    frames.NoteDraw();
    frames.Submit();
}

Render::Texture *Render::GetTexture(th08::u32 handle)
{
    const auto *entry = textures ? textures->get(handle) : nullptr;
    if (!entry)
        return nullptr;
    auto &item = uploaded[handle];
    if (item.gpu.data && item.revision == entry->revision)
        return &item;
    const unsigned width = entry->image.width, height = entry->image.height;
    if (!width || !height || width > 1024 || height > 1024)
        return nullptr;
    const auto rgba = entry->image.rgba();
    if (rgba.size() != width * height * 4)
        return nullptr;

    // An older draw in this frame can still reference the previous revision.
    C3D_Tex next{};
    if (!C3D_TexInit(&next, std::bit_ceil(std::max(8u, width)), std::bit_ceil(std::max(8u, height)), GPU_RGBA8))
        return nullptr;
    std::memset(next.data, 0, next.size);
    TouhouCtr::WriteRgba8Rect(next, 0, 0, width, height, rgba.data());
    C3D_TexFlush(&next);
    frames.Retire(item.gpu);
    sprites.state.InvalidateTexture();
    item = {next, entry->revision, width, height};
    ++uploads;
    return &item;
}

void Render::ApplyState(Texture *texture, bool world)
{
    auto &state = sprites.state;
    const auto source = drawState.blend ? Blend(drawState.sourceBlend) : GPU_ONE;
    const auto dest = drawState.blend ? Blend(drawState.destinationBlend) : GPU_ZERO;
    state.SetBlend(source, dest, source, dest);
    state.SetDepthTest(drawState.depthTest, DepthCompare(drawState.depthCompare),
                       GPU_WRITEMASK(GPU_WRITE_COLOR | (drawState.depthWrite ? GPU_WRITE_DEPTH : 0)));
    state.SetAlphaTest(drawState.alphaTest, Compare(drawState.alphaCompare), drawState.alphaReference);
    state.SetDepthMap(-1, 0);
    state.SetFog(false);
    const auto arg = [&](th08::Argument input) { return texture ? Source(input.source) : GPU_PRIMARY_COLOR; };
    const auto first = [&](const th08::Combiner &combiner) {
        return arg(combiner.operation == th08::ColorOperation::Second ? combiner.second : combiner.first);
    };
    const auto combine = [&](const th08::Combiner &combiner) {
        return texture && combiner.operation == th08::ColorOperation::Multiply ? GPU_MODULATE : GPU_REPLACE;
    };
    state.SetCombiner({first(drawState.color), arg(drawState.color.second),
                       first(drawState.alpha), arg(drawState.alpha.second),
                       combine(drawState.color), combine(drawState.alpha),
                       TouhouCtr::SwapRedBlue(drawState.textureFactor)});
    float uScale = 1, vScale = 1;
    if (texture)
    {
        const auto sampler = texture->gpu.param;
        C3D_TexSetFilter(&texture->gpu, drawState.magFilter == th08::Filter::Linear ? GPU_LINEAR : GPU_NEAREST,
                        drawState.minFilter == th08::Filter::Linear ? GPU_LINEAR : GPU_NEAREST);
        C3D_TexSetWrap(&texture->gpu, Address(drawState.addressU), Address(drawState.addressV));
        if (texture->gpu.param != sampler)
            state.InvalidateTexture();
        uScale = float(texture->width) / texture->gpu.width;
        vScale = float(texture->height) / texture->gpu.height;
    }
    state.SetTexture(texture ? &texture->gpu : nullptr);
    const auto &uv = matrices[unsigned(th08::MatrixKind::Texture)];
    if (world && drawState.textureTransform)
        state.SetTextureRows(sprites.TextureLocation(), FVec4_New(uv.m[0][0]*uScale, uv.m[1][0]*uScale, 0, uv.m[2][0]*uScale),
                             FVec4_New(-uv.m[0][1]*vScale, -uv.m[1][1]*vScale, 0, 1.f-uv.m[2][1]*vScale));
    else
        state.SetTextureRows(sprites.TextureLocation(), FVec4_New(uScale, 0, 0, 0), FVec4_New(0, -vScale, 0, 1));

    const unsigned left = std::min(viewport.x / 2, SceneWidth);
    const unsigned top = std::min(viewport.y / 2, SceneHeight);
    const unsigned right = std::min((viewport.x + viewport.width) / 2, SceneWidth);
    const unsigned bottom = std::min((viewport.y + viewport.height) / 2, SceneHeight);
    state.SetScissor(left, top, right, bottom);
    C3D_Mtx clip;
    Mtx_Ortho(&clip, 0, scene.Texture().width, scene.Texture().height, 0, 0, 1, true);
    if (world)
    {
        C3D_Mtx viewWorld, projection, pixels{};
        const auto model = Matrix(matrices[unsigned(th08::MatrixKind::World)]);
        const auto view = Matrix(matrices[unsigned(th08::MatrixKind::View)]);
        const auto perspective = Matrix(matrices[unsigned(th08::MatrixKind::Projection)]);
        Mtx_Multiply(&viewWorld, &view, &model);
        Mtx_Multiply(&projection, &perspective, &viewWorld);
        const float halfWidth = viewport.width * Scale * .5f, halfHeight = viewport.height * Scale * .5f;
        pixels.r[0] = FVec4_New(halfWidth, 0, 0, left + halfWidth + .25f);
        pixels.r[1] = FVec4_New(0, -halfHeight, 0, top + halfHeight + .25f);
        pixels.r[2] = FVec4_New(0, 0, 1, 0);
        pixels.r[3] = FVec4_New(0, 0, 0, 1);
        C3D_Mtx mapped, ortho = clip;
        Mtx_Multiply(&mapped, &pixels, &projection);
        Mtx_Multiply(&clip, &ortho, &mapped);
    }
    for (unsigned row = 0; row < 4; row++)
        state.SetClipRow(sprites.ClipLocation(), row, clip.r[row]);
}

void Render::Submit(GPU_Primitive_t mode, const Vertex *vertices, unsigned count)
{
    sprites.quads.DrawArrays(mode, unsigned(vertices - sprites.Arena()), count);
    frames.NoteDraw();
    ++drawCalls;
}

void Render::transform(th08::MatrixParameter kind, const th08::Matrix4 &matrix)
{
    matrices[unsigned(kind)] = matrix;
}

void Render::triangles(const th08::SpriteVertex *vertices, th08::u32 count)
{
    draw(th08::Primitive::Triangles, th08::VertexFormat::Screen, vertices, count);
}

void Render::draw(th08::Primitive primitive, th08::VertexFormat format, const void *source, th08::u32 count)
{
    if (!frames.IsOpen() || !count || !viewport.width || !viewport.height)
        return;
    GPU_Primitive_t mode;
    switch (primitive)
    {
    case th08::Primitive::Triangles: mode = GPU_TRIANGLES; break;
    case th08::Primitive::Strip: mode = GPU_TRIANGLE_STRIP; break;
    case th08::Primitive::Fan: mode = GPU_TRIANGLE_FAN; break;
    default: failed = true; return;
    }
    auto *out = sprites.Reserve(count);
    if (!out)
    {
        failed = true;
        return;
    }
    for (unsigned index = 0; index < count; index++)
    {
        const auto write = [&](const th08::Vec3 &position, th08::u32 color, const th08::Vec2 &uv, bool screenSpace) {
            out[index].position = screenSpace ? th08::Vec3{(position.x+.5f)*Scale, (position.y+.5f)*Scale, position.z} : position;
            out[index].diffuse = TouhouCtr::SwapRedBlue(color);
            out[index].textureUV = uv;
        };
        switch (format)
        {
        case th08::VertexFormat::Screen:
        {
            const auto &vertex = static_cast<const th08::SpriteVertex *>(source)[index];
            write(vertex.pos, vertex.color, vertex.uv, true);
            break;
        }
        case th08::VertexFormat::Untextured:
        {
            const auto &vertex = static_cast<const th08::UntexturedVertex *>(source)[index];
            write(vertex.pos, vertex.color, {}, true);
            break;
        }
        case th08::VertexFormat::World:
        {
            const auto &vertex = static_cast<const th08::WorldVertex *>(source)[index];
            write(vertex.pos, 0xffffffff, vertex.uv, false);
            break;
        }
        case th08::VertexFormat::ColoredWorld:
        {
            const auto &vertex = static_cast<const th08::ColoredWorldVertex *>(source)[index];
            write(vertex.pos, vertex.color, vertex.uv, false);
            break;
        }
        }
    }
    auto *texture = format != th08::VertexFormat::Untextured ? GetTexture(boundTexture) : nullptr;
    const bool world = format == th08::VertexFormat::World || format == th08::VertexFormat::ColoredWorld;
    ApplyState(texture, world);
    Submit(mode, out, count);
}

void Render::clear_target(th08::u32 flags, th08::u32 color, float depth, th08::u32)
{
    if (!frames.IsOpen() || !(flags & 3))
        return;
    const TouhouCtr::SurfaceRect region{viewport.x/2, viewport.y/2,
        std::min((viewport.x+viewport.width)/2, SceneWidth),
        std::min((viewport.y+viewport.height)/2, SceneHeight)};
    if (region.left >= region.right || region.top >= region.bottom)
        return;
    if (flags & 1)
        failed |= !TouhouCtr::ClearSurfaceRect(frames, sprites, *scene.Target(), region, TouhouCtr::SwapRedBlue(color));
    if (!(flags & 2))
        return;
    auto *vertices = sprites.Reserve(4);
    if (!vertices)
    {
        failed = true;
        return;
    }
    ApplyState(nullptr, false);
    sprites.state.SetAlphaTest(false, GPU_ALWAYS, 0);
    sprites.state.SetDepthTest(true, GPU_ALWAYS, GPU_WRITE_DEPTH);
    TouhouCtr::WriteRectangle(vertices, region.left, region.right, region.top, region.bottom,
                              depth, 0, 0, 0, 0, 0xffffffff);
    Submit(GPU_TRIANGLE_STRIP, vertices, 4);
}
void Render::Overlay(const th08::Vec2 &origin, const th08::Vec2 &extent, u32 color)
{
    const th08::UntexturedVertex vertices[4]{
        {{origin.x, origin.y, 0}, 1, color},
        {{origin.x, origin.y+extent.y, 0}, 1, color},
        {{origin.x+extent.x, origin.y, 0}, 1, color},
        {{origin.x+extent.x, origin.y+extent.y, 0}, 1, color}
    };
    draw(th08::Primitive::Strip, th08::VertexFormat::Untextured, vertices, 4);
}

}
