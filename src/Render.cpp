#include <string_view>
#include "Menu.hpp"
#include "Render.hpp"
#include "AnmLibrary.hpp"
#include <touhou_ctr/Log.hpp>
#include "PreparedTexture.hpp"

#include <array>
#include <algorithm>
#include <bit>
#include <cstdio>
#include <cstring>
#include <touhou_ctr/ScreenTarget.hpp>
#include <touhou_ctr/VramTexture.hpp>
#include <touhou_ctr/SurfaceBlit.hpp>
#include <touhou_ctr/TiledTexture.hpp>
#include <touhou_ctr/sprite_shader.hpp>

namespace Th08Ctr
{
namespace
{
constexpr unsigned SceneWidth = 320, SceneHeight = 240;
constexpr float Scale = 0.5f;
// Stable converter tokens for large textures that otherwise stall gameplay when
// linear VRAM prewarming declines them. Match either prepared variant.
bool StageTextureNeedsReadAhead(std::string_view prepared) {
    static constexpr std::string_view candidates[]={
        "textures/0b6b3030dc7da5c6", // eff07.anm, texture 0
        "textures/390bdb84fcd1a9be", // etama.anm, texture 2
        "textures/68cb01690c69fe80", // face_st06.anm, texture 2
        "textures/81abc1a03d8d75b8", // face_st06.anm, texture 0
        "textures/99094bddf3db7382", // stg7enm.anm, texture 0
        "textures/c263a02376138dda", // eff07.anm, texture 1
        "textures/d784028498f39fb2", // times.anm, texture 0
        "textures/fcf2ea2d814d3106", // face_rm00.anm, texture 3
        "textures/832088d0456de929", // stg5enm.anm, texture 0
        "textures/7430537e817a105c", // face_st05.anm, texture 2
    };
    for(const auto token:candidates)
        if(prepared.starts_with(token)){
            const auto suffix=prepared.substr(token.size());
            return suffix==".p8t" || suffix=="s.p8t";
        }
    return IsSupplementalReadAhead(prepared)||IsSpellReadAhead(prepared)||IsTransientStageReadAhead(prepared);
}

// A transition can retain a 512x512 RGBA8 capture while recording the
// next one. Optional texture promotion must not use those two MiB.
constexpr u32 CaptureVramReserve = 2 * 512 * 512 * sizeof(u32);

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
    Menu::FreeFont();
    if (bottom) C3D_RenderTargetDelete(bottom);
    if (screen)
        C3D_RenderTargetDelete(screen);
}

void Render::Fail(const char *reason, unsigned first, unsigned second)
{
    if (failed)
        return;
    failure = reason;
    failureFirst = first;
    failureSecond = second;
    failed = true;
}

void Render::LogFailure(std::FILE *output) const
{
    if (output && failure)
        std::fprintf(output, "renderer failure=%s first=%u second=%u draw=%u vertices=%u/%u resident=%u linear=%u vram=%u\n",
            failure, failureFirst, failureSecond, drawCalls, sprites.Used(), sprites.Capacity(),
            residentBytes, unsigned(linearSpaceFree()), unsigned(vramSpaceFree()));
}

bool Render::Initialize()
{
    // Keep the full gameplay allocation available during dense cancellations.
    // Both screens share a separate composition budget.
    constexpr unsigned FrameVertices = 48000;
    constexpr unsigned CompositionVertices = 4096;
    screen = TouhouCtr::CreateScreenTarget(GFX_TOP);
    bottom = TouhouCtr::CreateScreenTarget(GFX_BOTTOM);
    if (!screen || !bottom || !Menu::InitFont() || !scene.Initialize(SceneWidth, SceneHeight, GPU_RB_DEPTH16) ||
        !sprites.Initialize(touhou_ctr_sprite_shader, sizeof(touhou_ctr_sprite_shader), FrameVertices - 16, CompositionVertices))
        return false;
    Mtx_Ortho(&screenClip, 0, scene.Texture().width, scene.Texture().height, 0, 0, 1, true);
#ifdef TH08_PERF_TEST
    if (auto *flag=std::fopen("sdmc:/3ds/th08/perf-old-clip.flag","r"))
    {
        oldScissor=true;
        std::fclose(flag);
    }
#endif
    frames.Attach(sprites.state);
    return true;
}

bool Render::Begin()
{
    if (!frames.Begin())
        return false;
    if (Menu::TrimIdleArtPages()) sprites.state.InvalidateTexture();
    sprites.ResetArena();
    Texture *hot = nullptr;
    unsigned highestUses = 1;
    for (auto it = uploaded.begin(); it != uploaded.end();)
    {
        if (textures && textures->get(it->first))
        {
            auto &item = it->second;
            if (item.prepared && item.uses > highestUses && !TouhouCtr::InVram(item.gpu.data))
            {
                hot = &item;
                highestUses = item.uses;
            }
            item.uses = 0;
            ++it;
        }
        else
        {
            residentBytes -= it->second.gpu.size;
            C3D_TexDelete(&it->second.gpu);
            it = uploaded.erase(it);
        }
    }
    // Promote at most one frequently sampled, immutable sheet per frame.
    // The transfer must precede all draws, including offscreen captures.
    if (hot)
    {
        if (TouhouCtr::MoveTextureToVram(frames, hot->gpu, CaptureVramReserve))
            sprites.state.InvalidateTexture();
        else
            hot->prepared = false;
    }
    drawCalls = 0;
    sprites.Bind();
    return C3D_FrameDrawOn(scene.Target());
}

void Render::Clear()
{
    if (frames.IsOpen())
        TouhouCtr::ClearTarget(scene.Target(), 0xff000000);
}

void Render::Reset()
{
    configure_game(4);
    set_viewport({});
    boundTexture = 0;
    sprites.state.Invalidate();
}

// TH07 darkens the retained pair of screens before replacing the scene.
static constexpr int FadeFrames = 9;

bool Render::FadeToTitle()
{
    for (int remaining = FadeFrames; remaining > 0; --remaining)
    {
        if (!frames.Begin())
            return false;
        sprites.ResetArena();
        sprites.Bind();
        Screen composition(sprites);
        const u32 shade = u32(255 / remaining) << 24;
        Screen::Begin(screen);
        C3D_AlphaBlend(GPU_BLEND_ADD, GPU_BLEND_ADD, GPU_SRC_ALPHA, GPU_ONE_MINUS_SRC_ALPHA,
                       GPU_ONE, GPU_ONE_MINUS_SRC_ALPHA);
        Screen::Solid(0, 0, 0, 400, 240, shade);
        Screen::Flush();
        if (!sprites.FlushArena())
            return false;
        Screen::Begin(bottom);
        Screen::Solid(0, 0, 0, 320, 240, shade);
        Screen::Flush();
        frames.NoteDraw();
        if (!frames.SubmitDisplay(sprites))
            return false;
        frames.Pace();
    }
    titleFade = FadeFrames;
    return true;
}

void Render::Present()
{
    if (!frames.IsOpen())
        return;
    TouhouCtr::Profiler::Scope compose(TouhouCtr::Profiler::Metric::Compose);
    if (frames.ShouldKickBeforeComposition())
        frames.StartRecorded(sprites);
    C3D_FrameSplit(0);
    sprites.state.SetFog(false);
    C3D_RenderTargetClear(screen, C3D_CLEAR_COLOR, 0x000000ff, 0);
    const auto &tex = scene.Texture();
    const Tex3DS_SubTexture sub{SceneWidth, SceneHeight, 0, 1,
                                float(SceneWidth) / tex.width, 1.f - float(SceneHeight) / tex.height};
    {
        Screen composition(sprites);
        Screen::Begin(screen);
        if (Menu::FieldLayout())
        {
            // TH08's arcade area is (32,16) .. (416,464) in 640x480 coordinates.
            const Tex3DS_SubTexture field{192,224,16.f/tex.width,1-8.f/tex.height,
                                         208.f/tex.width,1-232.f/tex.height};
            if (!Screen::Blit({&scene.Texture(), &field},97,0,{},240.f/224,240.f/224))
                Fail("playfield composition");
        }
        else if (!Screen::Blit({&scene.Texture(), &sub}, 40, 0))
            Fail("composition vertices");
        Screen::Flush();
        C3D_AlphaBlend(GPU_BLEND_ADD, GPU_BLEND_ADD, GPU_SRC_ALPHA, GPU_ONE_MINUS_SRC_ALPHA,
                       GPU_ONE, GPU_ONE_MINUS_SRC_ALPHA);
        Menu::Top(*this);
        if (titleFade)
            Screen::Solid(0, 0, 0, 400, 240, u32(255 * titleFade / FadeFrames) << 24);
        // Switching targets can submit the top list while the GX queue runs.
        // Publish its vertices before recording the bottom display.
        Screen::Flush();
        if (!sprites.FlushArena())
        {
            Fail("top composition cache flush");
            return;
        }
        Screen::Begin(bottom);
        Menu::Draw(*this);
        if (titleFade)
        {
            Screen::Solid(0, 0, 0, 320, 240, u32(255 * titleFade / FadeFrames) << 24);
            --titleFade;
        }
        if (Menu::ArtAllocationFailed()) Fail("menu art residency");
    }
    frames.NoteDraw();
    TouhouCtr::Profiler::CountDraw(4, true);
    if (!frames.SubmitDisplay(sprites))
        return;
    frames.Pace();
    for (auto it = captures.begin(); it != captures.end();)
    {
        if (textures->get(it->first))
            ++it;
        else
            it = captures.erase(it);
    }
}

#ifdef TH08_PERF_TEST
u32 Render::PerfPlayfieldHash()
{
    C3D_FrameSync();
    const auto &texture = scene.Texture();
    const auto *pixels = static_cast<const volatile u32 *>(texture.data);
    u32 hash = 2166136261u;
    for (unsigned y=8; y<232; ++y)
        for (unsigned x=16; x<208; ++x)
            hash = (hash ^ pixels[TouhouCtr::TexelOffset(x,y,texture.width)]) * 16777619u;
    return hash;
}
bool Render::PerfDumpScene()
{
    auto *output=std::fopen("sdmc:/3ds/th08/perf-scene.ppm","wb");
    if(!output)return false;
    C3D_FrameSync();
    const auto &texture=scene.Texture();
    const auto *pixels=static_cast<const volatile u32 *>(texture.data);
    std::fprintf(output,"P6\n%u %u\n255\n",SceneWidth,SceneHeight);
    for(unsigned y=0;y<SceneHeight;++y)
    {
        u8 row[SceneWidth*3];
        for(unsigned x=0;x<SceneWidth;++x)
        {
            const u32 v=pixels[TouhouCtr::TexelOffset(x,y,texture.width)];
            row[x*3]=v>>24; row[x*3+1]=v>>16; row[x*3+2]=v>>8;
        }
        std::fwrite(row,1,sizeof(row),output);
    }
    return std::fclose(output)==0;
}
#endif

C3D_Tex *Render::MenuTexture(th08::u32 handle)
{
    auto *texture = GetTexture(handle);
    return texture ? &texture->gpu : nullptr;
}

void Render::SetTextures(th08::TextureStore &store)
{
    textures = &store;
    store.prepare_context = this;
    store.prepare_callback = [](void *self, th08::u32 handle) {
        static_cast<Render *>(self)->WarmTexture(handle);
    };
}

namespace {
bool gateScan=false;
unsigned gateUploaded=0;
constexpr unsigned GateUploadBudget=3*1024*1024;
constexpr unsigned GateLinearReserve=7*1024*1024;
bool IsOpeningGateAsset(std::string_view name){
    static constexpr std::string_view candidates[]={
        "textures/7cc960100598492b", // stg1bg.anm
        "textures/dda84b0dd8c2d510", // stg2bg.anm
        "textures/44500f8d2bc6c45f", // stg3bg.anm
        "textures/42451702bade2b7b", // stg3bg.anm
        "textures/70c7a62dc6e2f4f7", // stg4abg.anm
        "textures/6244ef0fd678008c", // stg5bg.anm
        "textures/8b1e8205bff2d91a", // stg7bg.anm
        "textures/20697ff8ba0f1086", // stg7bg.anm
        "textures/cad772152cb4b6ac", // stg7bg.anm
        "textures/6b439eda312a28af", // player00.anm
        "textures/392a32bbae473e8d", // etama.anm
        "textures/9ef142e8d4971655", // face_rm00.anm
        "textures/5a83c6c8e43c8ed5", // ascii.anm
        "textures/69363accef42f87b", // stg1txt.anm
        "textures/9736244b74a44fd0", // stg2txt.anm
        "textures/7ecf39ffc0c5a321", // stg3txt.anm
        "textures/ef70cedd3189ddc7", // stg4btxt.anm
        "textures/0e6b893e2e51acaa", // stg5txt.anm
        "textures/20ac026438fd2c71", // stg7txt.anm
    };
    for(const auto token:candidates)if(name.starts_with(token)){const auto suffix=name.substr(token.size());return suffix==".p8t"||suffix=="s.p8t";}
    return false;
}
 }
void PrepareStageTextureGate(th08::AnmLibrary& library,th08::TextureStore& store,unsigned stage){
    ClearLateDialogueReadAhead();
    gateScan=true;gateUploaded=0;
    TouhouCtr::Log::Texture("STAGE GATE begin free=%u vram=%u",unsigned(linearSpaceFree()),unsigned(vramSpaceFree()));
    struct Candidate{th08::u32 handle;unsigned order;};
    std::array<Candidate,32> candidates{};unsigned count=0;
    const auto order=[](std::string_view name){
        if(name.starts_with("textures/8b1e8205bff2d91a"))return 0u;
        if(name.starts_with("textures/20697ff8ba0f1086"))return 1u;
        if(name.starts_with("textures/cad772152cb4b6ac"))return 2u;
        if(name.starts_with("textures/42451702bade2b7b"))return 1u;
        if(name.starts_with("textures/6b439eda312a28af"))return 3u;
        if(name.starts_with("textures/392a32bbae473e8d"))return 4u;
        if(name.starts_with("textures/9ef142e8d4971655"))return 5u;
        if(name.starts_with("textures/5a83c6c8e43c8ed5"))return 6u;
        if(name.starts_with("textures/69363accef42f87b")||name.starts_with("textures/9736244b74a44fd0")||name.starts_with("textures/7ecf39ffc0c5a321")||name.starts_with("textures/ef70cedd3189ddc7")||name.starts_with("textures/0e6b893e2e51acaa")||name.starts_with("textures/20ac026438fd2c71"))return 7u;
        return 0u;
    };
    for(int slot=0;slot<25;++slot){auto* a=library.get(slot);const auto* res=library.resource(slot);if(!a||!res||!a->textures)continue;
        const auto* slots=static_cast<const th08::AnmTextureEntry*>(a->textures);
        for(unsigned i=0;i<res->textures().size();++i){const auto handle=slots[i].texture;auto* rec=store.get(handle);
            if(!rec||rec->render_target||rec->revision!=1)continue;
            // Read only measured mid-stage assets of the current loaded ANM library.
            // This cache never allocates GPU/linear memory before its first draw.
            if(IsLateDialogueReadAhead(rec->image.prepared))CachePreparedTexture(rec->image);
            if(!IsOpeningGateAsset(rec->image.prepared)||count>=candidates.size())continue;
            bool seen=false;for(unsigned j=0;j<count;++j)if(candidates[j].handle==handle){seen=true;break;}
            if(!seen)candidates[count++]={handle,order(rec->image.prepared)};
        }
    }
    std::sort(candidates.begin(),candidates.begin()+count,[](const Candidate& a,const Candidate& b){return a.order==b.order?a.handle<b.handle:a.order<b.order;});
    for(unsigned i=0;i<count;++i)store.prepare(candidates[i].handle);
    // The established 2 MiB dialogue cache and opening uploads get priority.
    // Additional measured stage assets have a separate 1.5 MiB heap allowance.
    for(int slot=0;slot<25;++slot){auto* a=library.get(slot);const auto* res=library.resource(slot);if(!a||!res||!a->textures)continue;
        const auto* slots=static_cast<const th08::AnmTextureEntry*>(a->textures);
        for(unsigned i=0;i<res->textures().size();++i){
            const auto* rec=store.get(slots[i].texture);
            if(rec&&!rec->render_target&&rec->revision==1&&IsMeasuredStageReadAhead(rec->image.prepared,stage))CachePreparedTexture(rec->image);
        }
    }
    TouhouCtr::Log::Texture("STAGE GATE end free=%u vram=%u",unsigned(linearSpaceFree()),unsigned(vramSpaceFree()));
    gateScan=false;
}
void Render::WarmTexture(th08::u32 handle)
{
    const auto *entry = textures->get(handle);
    if (!entry || entry->image.prepared.empty())
        return;
    if(gateScan){
        if(entry->render_target||entry->revision!=1||!IsOpeningGateAsset(entry->image.prepared))return;
        const auto found=uploaded.find(handle);if(found!=uploaded.end()&&found->second.gpu.data&&found->second.revision==entry->revision)return;
        const auto& image=entry->image;
        if(!image.width||!image.height||image.width>1024||image.height>1024)return;
        const unsigned bytes=std::bit_ceil(std::max(image.width,8u))*std::bit_ceil(std::max(image.height,8u))*th08::TexturePixels::describe(image.format).bytes;
        const unsigned free=linearSpaceFree();
        if(!bytes||bytes>GateUploadBudget-gateUploaded||free<bytes+GateLinearReserve){
            TouhouCtr::Log::Texture("STAGE GATE skip name=%s bytes=%u free=%u",image.prepared.c_str(),bytes,free);return;
        }
        if(GetTexture(handle,true)){
            gateUploaded+=bytes;
            TouhouCtr::Log::Texture("STAGE GATE uploaded name=%s bytes=%u total=%u free=%u",image.prepared.c_str(),bytes,gateUploaded,unsigned(linearSpaceFree()));
        }else TouhouCtr::Log::Texture("STAGE GATE optional failed name=%s",image.prepared.c_str());
        return;
    }
    // Avoid exhausting linear memory with never-used textures. Dynamic atlas
    // uploads, audio buffers and the sprite arena still need usable space.
    constexpr unsigned WarmBudget = 16 * 1024 * 1024;
    // Keep room for the two 1024-square RGBA8 sheets used during menu
    // changes as well as the dynamic text and transfer buffers.
    constexpr unsigned Reserve = 12 * 1024 * 1024;
    const auto &image = entry->image;
    const unsigned bytes = std::bit_ceil(std::max(image.width, 8u)) *
                           std::bit_ceil(std::max(image.height, 8u)) *
                           th08::TexturePixels::describe(image.format).bytes;
    if (residentBytes + bytes <= WarmBudget && linearSpaceFree() >= bytes + Reserve)
        (void)GetTexture(handle, true);
    else if (StageTextureNeedsReadAhead(image.prepared))
        CachePreparedTexture(image);
}

Render::Texture *Render::GetTexture(th08::u32 handle, bool optional)
{
    const auto *entry = textures ? textures->get(handle) : nullptr;
    if (auto copy = captures.find(handle); copy != captures.end() && entry)
    {
        auto &item = uploaded[handle];
        item.width = entry->image.width;
        item.height = entry->image.height;
        return &item;
    }
    if (!entry)
        return nullptr;
    auto &item = uploaded[handle];
    if (item.gpu.data && item.revision == entry->revision)
        return &item;
    const unsigned width = entry->image.width, height = entry->image.height;
    if (!width || !height || width > 1024 || height > 1024)
        return nullptr;
    C3D_Tex next{};
    const bool prepared = !entry->image.prepared.empty() && entry->revision == 1;
    if (!(prepared ? UploadPreparedTexture(next, entry->image) : UploadGeneratedTexture(next, entry->image)))
    {
        if (!optional)
            Fail(prepared ? "prepared texture" : "generated texture", handle, entry->revision);
        return nullptr;
    }
    residentBytes -= item.gpu.size;
    residentBytes += next.size;
    frames.Retire(item.gpu);
    sprites.state.InvalidateTexture();
    item = {next, entry->revision, width, height, prepared};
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
    const bool fog = world && drawState.fog && drawState.fogFar > drawState.fogNear;
    state.SetFog(fog);
    if (fog)
    {
        const auto &projection = matrices[unsigned(th08::MatrixKind::Projection)].m;
        C3D_FogLutBind(&fogTables.For({projection[2][2], projection[2][3], projection[3][2],
            projection[3][3], 1.f, 0.f, drawState.fogNear, drawState.fogFar}));
        state.SetFogColor(TouhouCtr::SwapRedBlue(drawState.fogColor));
    }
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
        const auto found = captures.find(boundTexture);
        auto &gpu = found != captures.end() ? found->second->Texture() : texture->gpu;
        const auto sampler = gpu.param;
        C3D_TexSetFilter(&gpu, drawState.magFilter == th08::Filter::Linear ? GPU_LINEAR : GPU_NEAREST,
                        drawState.minFilter == th08::Filter::Linear ? GPU_LINEAR : GPU_NEAREST);
        C3D_TexSetWrap(&gpu, Address(drawState.addressU), Address(drawState.addressV));
        if (gpu.param != sampler)
            state.InvalidateTexture();
        uScale = float(texture->width) / gpu.width;
        vScale = float(texture->height) / gpu.height;
    }
    const auto capture = captures.find(boundTexture);
    if (texture)
        ++texture->uses;
    textureBound = state.SetTexture(texture ? (capture != captures.end() ? &capture->second->Texture() : &texture->gpu) : nullptr);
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
    // PICA scissors start at the bottom of the padded framebuffer, not
    // the top of the 240-pixel logical viewport. Match the orthographic map.
    const unsigned backingHeight = scene.Texture().height;
#ifdef TH08_PERF_TEST
    if (oldScissor)
        state.SetScissor(left, top, right, bottom);
    else
#endif
        state.SetScissor(left, backingHeight-bottom, right, backingHeight-top);
    if (world && worldClipDirty)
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
        C3D_Mtx mapped;
        Mtx_Multiply(&mapped, &pixels, &projection);
        Mtx_Multiply(&worldClip, &screenClip, &mapped);
        worldClipDirty = false;
    }
    const auto &clip = world ? worldClip : screenClip;
    for (unsigned row = 0; row < 4; row++)
        state.SetClipRow(sprites.ClipLocation(), row, clip.r[row]);
}

void Render::Submit(GPU_Primitive_t mode, const Vertex *vertices, unsigned count)
{
    sprites.quads.DrawArrays(mode, unsigned(vertices - sprites.Arena()), count);
    frames.NoteDraw();
    TouhouCtr::Profiler::CountDraw(count, textureBound);
    if (frames.ShouldKick())
        frames.StartRecorded(sprites);
    ++drawCalls;
}

void Render::transform(th08::MatrixParameter kind, const th08::Matrix4 &matrix)
{
    auto &current = matrices[unsigned(kind)];
    if (kind != th08::MatrixKind::Texture && std::memcmp(current.m, matrix.m, sizeof(matrix.m)) != 0)
        worldClipDirty = true;
    current = matrix;
}

void Render::set_viewport(const th08::Viewport &next)
{
    if (viewport.x != next.x || viewport.y != next.y || viewport.width != next.width ||
        viewport.height != next.height)
        worldClipDirty = true;
    viewport = next;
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
    default: Fail("primitive", unsigned(primitive)); return;
    }
    const bool indexedQuad=format==th08::VertexFormat::ScreenQuad;
    if(indexedQuad&&count>0xffffffffu/6){Fail("screen quad count",count);return;}
    const auto gpuCount=indexedQuad?count*4:count;
    auto *out = sprites.Reserve(gpuCount);
    if (!out)
    {
        Fail("draw vertices", gpuCount, unsigned(primitive));
        return;
    }
    if (format == th08::VertexFormat::ScreenQuad)
    {
        const auto* input=static_cast<const th08::NativeScreenQuad*>(source);
        for(unsigned base=0,dst=0;base<count;++base,dst+=4)
        {
            const auto& packet=input[base];
            if(packet.axis_aligned){
                const auto& a=packet.corners[0];const auto& b=packet.corners[3];
                TouhouCtr::WriteRectangle(out+dst,(a.pos.x+.5f)*Scale,(b.pos.x+.5f)*Scale,
                    (a.pos.y+.5f)*Scale,(b.pos.y+.5f)*Scale,a.pos.z,a.uv.x,a.uv.y,b.uv.x,b.uv.y,
                    TouhouCtr::SwapRedBlue(a.color));
            }else{
                const auto convert=[&](unsigned i,unsigned o){
                    const auto& v=packet.corners[i];
                    auto& w=out[dst+o];
                    w.position={(v.pos.x+.5f)*Scale,(v.pos.y+.5f)*Scale,v.pos.z};
                    w.diffuse=TouhouCtr::SwapRedBlue(v.color);
                    w.textureUV=v.uv;
                };
                convert(0,0);convert(1,1);convert(2,2);convert(3,3);
            }
        }
    }
    else
    for (unsigned index = 0; index < count; index++)
    {
        const auto write = [&](const th08::Vec3 &position, th08::u32 color, const th08::Vec2 &uv, bool screenSpace) {
            out[index].position = screenSpace ? th08::Vec3{(position.x+.5f)*Scale, (position.y+.5f)*Scale, position.z} : position;
            out[index].diffuse = TouhouCtr::SwapRedBlue(color);
            out[index].textureUV = uv;
        };
        switch (format)
        {
        case th08::VertexFormat::ScreenQuad:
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
    if(indexedQuad){
        sprites.quads.Draw(unsigned(out-sprites.Arena()),count);
        frames.NoteDraw();
        TouhouCtr::Profiler::CountDraw(gpuCount,textureBound);
        if(frames.ShouldKick())frames.StartRecorded(sprites);
        ++drawCalls;
    }else Submit(mode,out,gpuCount);
}

void Render::clear_target(th08::u32 flags, th08::u32 color, float depth, th08::u32)
{
    if (!(flags & 3))
        return;
    if (!frames.IsOpen() && !Begin())
        return;
    const TouhouCtr::SurfaceRect region{viewport.x/2, viewport.y/2,
        std::min((viewport.x+viewport.width)/2, SceneWidth),
        std::min((viewport.y+viewport.height)/2, SceneHeight)};
    if (region.left >= region.right || region.top >= region.bottom)
        return;
    if (flags & 1)
        if (!TouhouCtr::ClearSurfaceRect(frames, sprites, *scene.Target(), region, TouhouCtr::SwapRedBlue(color)))
            Fail("clear surface", flags);
    if (!(flags & 2))
        return;
    auto *vertices = sprites.Reserve(4);
    if (!vertices)
    {
        Fail("clear depth vertices", flags);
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

bool Render::Capture(th08::u32 handle, TouhouCtr::SurfaceRect source, TouhouCtr::SurfaceRect destination)
{
    if (!frames.IsOpen())
    {
        Fail("capture frame closed", handle);
        return false;
    }
    const auto *entry = textures->get(handle);
    if (!entry)
    {
        Fail("capture texture missing", handle);
        return false;
    }
    auto it = captures.find(handle);
    if (it == captures.end())
    {
        auto buffer = std::make_unique<TouhouCtr::OffscreenSurface>();
        if (!buffer->Initialize(entry->image.width, entry->image.height))
        {
            Fail("capture surface allocation", entry->image.width, entry->image.height);
            return false;
        }
        it = captures.emplace(handle, std::move(buffer)).first;
        TouhouCtr::ClearTarget(it->second->Target(), 0);
    }
    C3D_FrameSplit(0);
    auto *target = it->second->Target();
    auto &tex = scene.Texture();
    if (!source.Fits(scene.Width(), scene.Height()) || !destination.Fits(it->second->Width(), it->second->Height()))
    {
        Fail("capture bounds", handle);
        return false;
    }

    const auto sampler = tex.param;
    C3D_TexSetFilter(&tex, GPU_LINEAR, GPU_LINEAR);
    sprites.state.InvalidateTexture();
    const float u = 1.f / tex.width, v = 1.f / tex.height;
    const auto d = destination;
    const Vertex vertices[4]{
        {{float(d.left), float(d.top), 0}, {source.left*u, 1.f-source.top*v}, 0xffffffff},
        {{float(d.right), float(d.top), 0}, {source.right*u, 1.f-source.top*v}, 0xffffffff},
        {{float(d.left), float(d.bottom), 0}, {source.left*u, 1.f-source.bottom*v}, 0xffffffff},
        {{float(d.right), float(d.bottom), 0}, {source.right*u, 1.f-source.bottom*v}, 0xffffffff}
    };
    const bool copied = TouhouCtr::DrawSurfaceMesh(frames, sprites, *target, &tex, GPU_TRIANGLE_STRIP,
                                                   std::span<const Vertex>(vertices), TouhouCtr::SurfaceBlend::Replace);
    tex.param = sampler;
    C3D_FrameDrawOn(scene.Target());
    sprites.state.Invalidate();
    if (!copied)
        Fail("capture mesh", handle);
    return copied;
}

bool Render::DrawImage(th08::u32 handle, int x, int y, unsigned logicalWidth, unsigned logicalHeight)
{
    if (!frames.IsOpen())
        return false;
    x = std::max(x, 0);
    y = std::max(y, 0);
    if (unsigned(x) >= logicalWidth || unsigned(y) >= logicalHeight)
        return true;
    const auto *item = GetTexture(handle);
    if (!item)
        return false;
    const float right = logicalWidth-x, bottom = logicalHeight-y;
    const float u = float(x) / logicalWidth, v = float(y) / logicalHeight;
    const th08::SpriteVertex vertices[4]{
        {{0, 0, 0}, 1, 0xffffffff, {u, v}},
        {{right, 0, 0}, 1, 0xffffffff, {1, v}},
        {{0, bottom, 0}, 1, 0xffffffff, {u, 1}},
        {{right, bottom, 0}, 1, 0xffffffff, {1, 1}}
    };
    const auto state = drawState;
    const auto oldView = viewport;
    const auto texture = boundTexture;
    set_viewport({});
    boundTexture = handle;
    drawState.depthTest = drawState.depthWrite = drawState.alphaTest = drawState.blend = false;
    drawState.color = drawState.alpha = {th08::ColorOperation::First, {th08::ArgumentSource::Texture}};
    draw(th08::Primitive::Strip, th08::VertexFormat::Screen, vertices, 4);
    drawState = state;
    set_viewport(oldView);
    boundTexture = texture;
    return !failed;
}
}
