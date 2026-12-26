#include "Menu.hpp"
#include <cstdint>
#include <array>
#include <new>
#include <malloc.h>
#include <touhou_ctr/Log.hpp>
#include "PreparedTexture.hpp"

#include <algorithm>
#include <bit>
#include <cstdio>
#include <memory>
#include <utility>
#include <touhou_ctr/TiledTexture.hpp>

namespace Th08Ctr
{
namespace
{
constexpr char PreparedRoot[] = "sdmc:/3ds/th08/assets/";
struct CloseFile
{
    void operator()(std::FILE *file) const { std::fclose(file); }
};
using File = std::unique_ptr<std::FILE, CloseFile>;

// Prewarming usually follows the header read immediately. Reuse that one SD
// handle, and discard it as soon as a different prepared texture is read.
struct PreparedRead
{
    std::string name;
    File file;
};
PreparedRead recentRead;

struct Header
{
    u32 magic, width, height, format, paddedWidth, paddedHeight, cpuSize;
};
static_assert(sizeof(Header) == 28);

GPU_TEXCOLOR GpuFormat(unsigned format)
{
    switch (format)
    {
    case 21:
    case 22: return GPU_RGBA8;
    case 23: return GPU_RGB565;
    case 25: return GPU_RGBA5551;
    case 26: return GPU_RGBA4;
    default: return GPU_TEXCOLOR(0xff);
    }
}

bool ReadHeader(std::FILE *file, Header &h)
{
    if (std::fread(&h, sizeof(h), 1, file) != 1 || h.magic != 0x58543850 ||
        !h.width || !h.height || h.width > 1024 || h.height > 1024 ||
        h.paddedWidth != std::bit_ceil(std::max(8u, unsigned(h.width))) ||
        h.paddedHeight != std::bit_ceil(std::max(8u, unsigned(h.height))))
        return false;
    const auto format = th08::TexturePixels::describe(h.format);
    return (format.bytes == 2 || format.bytes == 4) && GpuFormat(h.format) != GPU_TEXCOLOR(0xff) &&
           (!h.cpuSize || h.cpuSize == h.width*h.height*format.bytes);
}

template<class Pixel, class Encode>
bool TileImage(C3D_Tex &texture, const th08::TexturePixels &image, Encode encode)
{
#ifdef TH08_SHARED_TEXTURE_WRITER
    return TouhouCtr::WriteTiledImage<Pixel>(texture,image.width,image.height,image.pixels,encode);
#else
    if(image.width!=texture.width || image.height!=texture.height)
        std::memset(texture.data,0,texture.size);
    const auto *source=image.pixels.data();
    auto *target=static_cast<Pixel *>(texture.data);
    for(unsigned y=0;y<image.height;++y)
        for(unsigned x=0;x<image.width;++x,source+=sizeof(Pixel)){
            Pixel pixel;
            std::memcpy(&pixel,source,sizeof(Pixel));
            target[TouhouCtr::TexelOffset(x,y,texture.width)]=encode(pixel);
        }
    return true;
#endif
}

}

bool ReadPreparedTexture(const char *name, th08::TexturePixels &image)
{
    recentRead.file.reset();
    File input(std::fopen((std::string(PreparedRoot) + name).c_str(), "rb"));
    if (!input)
        return false;
    Header h{};
    bool ok = ReadHeader(input.get(), h);
    if (ok)
    {
        image.width = h.width;
        image.height = h.height;
        image.format = h.format;
        image.prepared = name;
        image.pixels.resize(h.cpuSize);
        if (h.cpuSize)
        {
            const auto gpu = h.paddedWidth*h.paddedHeight*th08::TexturePixels::describe(h.format).bytes;
            ok = std::fseek(input.get(), gpu, SEEK_CUR) == 0 &&
                 std::fread(image.pixels.data(), 1, image.pixels.size(), input.get()) == image.pixels.size();
        }
    }
    if (ok)
    {
        recentRead.name = name;
        recentRead.file = std::move(input);
    }
    return ok;
}

bool IsSupplementalReadAhead(std::string_view name) {
    static constexpr std::string_view portraits[]={
        "textures/4ce3129db60cd74b", // face_st03.anm, texture 7
        "textures/78496ea30f5078d4", // face_yk00.anm, texture 4
        "textures/bd32ab2dc27e1c3c", // face_rm00.anm, texture 2
        "textures/6dc280a30c8461cb", // face_yk00.anm, texture 2
        "textures/05c15a8809ec1e48", // face_yk00.anm, texture 7
        "textures/a43c6702a12af0ab", // loading00.anm, texture 0
    };
    return std::any_of(std::begin(portraits), std::end(portraits),
                       [&](auto token) { return MatchesPreparedTexture(name, token); });
}
bool IsSpellReadAhead(std::string_view name){
    static constexpr std::string_view candidates[]={
        "textures/c08743fc6ec75a8b", // eff01.anm
        "textures/9cf818e5467f855a", // eff01.anm
        "textures/61168f454f967182", // eff02.anm
        "textures/284fdaf7b93b1724", // eff02.anm
        "textures/6f4bfce70a3c7256", // eff03.anm
        "textures/2c87788bc663fd94", // eff03.anm
        "textures/5cbc2b2fe3cdd027", // eff04a.anm
        "textures/a5844edfd53fba81", // eff04a.anm
        "textures/c4c321c8738a34e2", // eff04b.anm
        "textures/37fdd6001a9fc4c9", // eff04b.anm
        "textures/2fd3781fa3371460", // eff05.anm
        "textures/54f9ed4310cf49f0", // eff05.anm
        "textures/b360b91a66890e40", // eff06.anm
        "textures/1e19610f78ac4dd9", // eff06.anm
        "textures/6f18e966254c1737", // eff06.anm
        "textures/3b844129da3a1011", // eff06.anm
        "textures/46658b04f6ae042b", // eff07.anm
        "textures/5f388c51d236e2f7", // eff07.anm
        "textures/d8671f5a32a39eaf", // eff08.anm
        "textures/1b739e36624ee72b", // eff08.anm
        "textures/543bd82e86f87c50", // eff08.anm
        "textures/0aad8d7821d39bec", // eff08.anm
        "textures/f3a674e2cedc0572", // face_st01.anm
        "textures/f6a6d77a3857af86", // face_st02.anm
        "textures/8bf62951d9946539", // face_st03.anm
        "textures/3d67118959845bc6", // face_st04a.anm
        "textures/d9e14940c4493ff9", // face_st04b.anm
        "textures/abe35c94e05ed982", // face_st05.anm
        "textures/7e20891804436053", // face_st05b.anm
        "textures/07d4cf6d0f2d1e3b", // face_st07.anm
        "textures/047fa6e2575156c2", // face_st08.anm
    };
    return std::any_of(std::begin(candidates), std::end(candidates),
                       [&](auto token) { return MatchesPreparedTexture(name, token); });
}
bool IsTransientStageReadAhead(std::string_view name){
    static constexpr std::string_view candidates[]={
        "textures/8179c429fb8a6214", // enemy.anm texture 0
        "textures/4aa302d12c6e83a5", // face_yk00.anm texture 1
        "textures/660f914149534e02", // etama.anm texture 0
        "textures/8388d2530ba9d126", // stg1enm.anm texture 0
        "textures/cee14d9dfb2491dd", // face_st01.anm texture 2
        "textures/5c4a114c3e93ae0e", // face_rm00.anm texture 5
        "textures/69b03e44af06ec3a", // face_st01.anm texture 4
        "textures/2868f46cbf411929", // face_rm00.anm texture 6
        "textures/fc1444d4ba2454df", // face_st01.anm texture 3
        "textures/b4bed49528ed0bc5", // face_yk00.anm texture 8
        "textures/f71fe0957eb55925", // stg2enm.anm texture 0
        "textures/9dbaa6a14f5a4142", // face_st02.anm texture 2
        "textures/1d36f4e9eff60f6f", // face_st02.anm texture 5
        "textures/2c5a8124c5a628cd", // face_rm00.anm texture 7
        "textures/e29ddeaf72c7c23c", // face_st02.anm texture 3
        "textures/be4cf3bf17c4fd5d", // etama.anm texture 4
        "textures/0cd9666e7a5a2fff", // stg3enm.anm texture 0
        "textures/0fdcd4bdf7b47714", // face_st03.anm texture 2
        "textures/fa5e2c85981cfcfd", // face_st03.anm texture 4
        "textures/4b0702504dedd70d", // face_st03.anm texture 6
        "textures/ddf8bb1c821bf3ce", // face_st03.anm texture 5
        "textures/53307ea7d7a92916", // face_st03.anm texture 3
        "textures/bb9ce6f482399408", // stg4abg.anm texture 1
        "textures/8d09f0b7cee0479a", // stg4benm.anm texture 0
        "textures/b94dd411e0a87e65", // face_st04b.anm texture 2
        "textures/2cfb30c42795ebc5", // face_st04b.anm texture 3
        "textures/32fc907e88419216", // face_st04b.anm texture 7
        "textures/5cd0c9157c62f920", // face_st04b.anm texture 6
        "textures/e3cf8227f1482865", // face_st04b.anm texture 5
        "textures/f83209441f2f0074", // face_yk00.anm texture 5
        "textures/b14455e107c5b216", // etama.anm texture 5
        "textures/4a19b60f55e7741d", // stg4benm.anm texture 1
        "textures/4f1bacf0e93bf0be", // face_st04b.anm texture 8
        "textures/5796ef45eed27b26", // stg5enm.anm texture 1
        "textures/df1c5fa80f3e2e11", // face_st05.anm texture 3
        "textures/5ce0b6e41955892f", // face_st05.anm texture 6
        "textures/20ee7c88f70c826c", // face_st07.anm texture 4
        "textures/fdf39cdda4cbb6af", // face_st07.anm texture 2
        "textures/95c6f2e3fc2c372b", // face_yk00.anm texture 6
        "textures/4b9e2d1b10510bce", // face_st07.anm texture 3
        "textures/1d0b15a486e26d9f", // face_st07.anm texture 5
        "textures/291ebe1c0b0ab966", // stg7enm.anm texture 1
        "textures/d56dcb5f8584ac13", // stg7bg.anm texture 3
    };
    return std::any_of(std::begin(candidates), std::end(candidates),
                       [&](auto token) { return MatchesPreparedTexture(name, token); });
}
bool IsLateDialogueReadAhead(std::string_view name){
    // Measured first-use file reads in original Stage 1/2 dialogue sequences.
    static constexpr std::string_view candidates[]={
        "textures/e333b748fd550722",
        "textures/782b663951d32382",
        "textures/a991bd97a0862414",
        "textures/0a17edb6dd4079dd",
        "textures/8faf6087f253d968",
        "textures/3357602d5f915af5",
        "textures/aebc33e8c0e726eb",
        "textures/97e87f55f175b50e",
        "textures/54c78f7528e38da1",
        "textures/2a4ebd09ecfd3f5f",
        "textures/7761e99aab68de4e",
        "textures/f66e389c920f6673",
        "textures/1aa1c08c0c425713",
        "textures/f9c2739654dad9d6",
        "textures/991759362934b2eb",
    };
    return std::any_of(std::begin(candidates), std::end(candidates),
                       [&](auto token) { return MatchesPreparedTexture(name, token); });
}
bool IsMeasuredStageReadAhead(std::string_view name,unsigned stage){
    // Stage-specific measured first-use file reads. The wildcard is used only
    // to find and release bytes already held in the bounded dialogue cache.
    struct Asset { std::string_view token; unsigned stages; };
    static constexpr Asset candidates[]={
        {"textures/1f891188504fb99b", 10u}, // face_mr00.anm #3
        {"textures/576397d92f136870", 1u}, // face_mr00.anm #6
        {"textures/5e73b0a7f0b3301e", 36u}, // face_al00.anm #6
        {"textures/d5d8b3b508b69878", 8u}, // stg4atxt.anm #0
        {"textures/a441f5ceed70e7af", 8u}, // stg4aenm.anm #0
        {"textures/50f2211a0ce2a69d", 8u}, // face_st04a.anm #5
        {"textures/24351e2235e078c5", 8u}, // face_st04a.anm #2
        {"textures/c21f6ad2826bc503", 8u}, // face_st04a.anm #3
        {"textures/fb8d0b10fbccd6f5", 48u}, // face_yk00.anm #0
        {"textures/e6fc590ce2e0e18c", 32u}, // face_st05.anm #5
        {"textures/0331350d85ed80be", 32u}, // face_st05.anm #4
        {"textures/77be23f929fd4a09", 32u}, // face_mr00.anm #8
        {"textures/050b334b33f7376f", 8u}, // face_st04a.anm #7
    };
    return std::any_of(std::begin(candidates), std::end(candidates),
        [&](const auto &entry) {
            return MatchesPreparedTexture(name, entry.token) &&
                   (stage == ~0u || (stage < 32u && (entry.stages & (1u << stage))));
        });
}
namespace {
struct PreparedCacheItem {
    std::string name;
    Header header{};
    std::unique_ptr<u8[]> data;
    unsigned size=0;
    u64 stamp=0;
    bool supplemental=false;
};
using PreparedCache = std::array<PreparedCacheItem, 32>;
PreparedCache preparedCache{}, spellPreparedCache{}, transientPreparedCache{},
              dialoguePreparedCache{};
unsigned preparedBytes = 0, spellPreparedBytes = 0, transientPreparedBytes = 0;
unsigned dialoguePreparedBytes = 0, measuredStageBytes = 0;
constexpr unsigned DialoguePreparedBudget=2*1024*1024;
constexpr unsigned MeasuredStageBudget=1536*1024;
// Additional mid-stage assets have their own bounded, optional working set.
// Unlike ordinary prepared-cache entries, release these bytes after first use.
constexpr unsigned TransientPreparedBudget=3840*1024;

// Extra spell sheets must never displace the established 3 MiB working set.
// Maximum optional occupancy is 2.25 MiB, released after its first upload.
constexpr unsigned SpellPreparedBudget=2304*1024;
constexpr unsigned SpellHeapReserve=8*1024*1024;

u64 preparedStamp=0;
// Cache already-tiled bytes in the normal heap, not in scarce linear memory.
constexpr unsigned PreparedCacheBudget=3*1024*1024;
enum class CacheKind { Regular, Spell, Transient, Dialogue, MeasuredStage };

struct CachePolicy
{
    PreparedCache &entries;
    unsigned &usedBytes;
    unsigned budget;
    CacheKind kind;

    bool Dialogue() const
    {
        return kind == CacheKind::Dialogue || kind == CacheKind::MeasuredStage;
    }

    bool ConsumeAfterUpload() const { return kind != CacheKind::Regular; }
};

CachePolicy PreparedPolicy(std::string_view name)
{
    // Measured stage assets share dialogue slots, but not its byte budget.
    if (IsMeasuredStageReadAhead(name, ~0u))
        return {dialoguePreparedCache, measuredStageBytes, MeasuredStageBudget,
                CacheKind::MeasuredStage};
    if (IsLateDialogueReadAhead(name))
        return {dialoguePreparedCache, dialoguePreparedBytes, DialoguePreparedBudget,
                CacheKind::Dialogue};
    if (IsTransientStageReadAhead(name))
        return {transientPreparedCache, transientPreparedBytes, TransientPreparedBudget,
                CacheKind::Transient};
    if (IsSpellReadAhead(name))
        return {spellPreparedCache, spellPreparedBytes, SpellPreparedBudget, CacheKind::Spell};
    return {preparedCache, preparedBytes, PreparedCacheBudget, CacheKind::Regular};
}

PreparedCacheItem *FindPrepared(const th08::TexturePixels &image, PreparedCache &cache)
{
    for (auto &slot : cache)
        if (slot.data && slot.name == image.prepared && slot.header.width == image.width &&
            slot.header.height == image.height && slot.header.format == image.format)
            return &slot;
    return nullptr;
}

File OpenPrepared(const th08::TexturePixels &image)
{
    File input;
    if (recentRead.file && recentRead.name == image.prepared) {
        input = std::move(recentRead.file);
        if (std::fseek(input.get(), 0, SEEK_SET) != 0)
            input.reset();
    }
    if (!input)
        input.reset(std::fopen((std::string(PreparedRoot) + image.prepared).c_str(), "rb"));
    return input;
}
}

void ClearLateDialogueReadAhead()
{
    for (auto &entry : dialoguePreparedCache)
        entry = {};
    dialoguePreparedBytes = 0;
    measuredStageBytes = 0;
}

void CachePreparedTexture(const th08::TexturePixels &image)
{
    const auto policy = PreparedPolicy(image.prepared);
    if (auto *slot = FindPrepared(image, policy.entries)) {
        slot->stamp = ++preparedStamp;
        return;
    }
    File input = OpenPrepared(image);
    Header header{};
    if (!input || !ReadHeader(input.get(), header) || header.width != image.width ||
        header.height != image.height || header.format != image.format)
        return;
    const unsigned size = header.paddedWidth * header.paddedHeight *
                          th08::TexturePixels::describe(header.format).bytes;
    auto &cache = policy.entries;
    auto &usedBytes = policy.usedBytes;
    const unsigned budget = policy.budget;
    if (size > budget)
        return;
    const bool supplemental = policy.kind == CacheKind::Regular &&
                              IsSupplementalReadAhead(image.prepared);

    PreparedCacheItem *slot = nullptr;
    for (;;) {
        PreparedCacheItem *oldest = nullptr;
        for (auto &entry : cache) {
            if (!entry.data)
                slot = &entry;
            else if (!oldest || (entry.supplemental != oldest->supplemental ?
                                 entry.supplemental : entry.stamp < oldest->stamp))
                oldest = &entry;
        }
        if (slot && usedBytes + size <= budget)
            break;
        // Supplemental portraits must not evict the established stage working set.
        if (policy.Dialogue() || !oldest || (supplemental && !oldest->supplemental))
            return;
        usedBytes -= oldest->size;
        *oldest = {};
        slot = oldest;
    }
    if (policy.ConsumeAfterUpload()) {
        const auto heap=mallinfo();
        const unsigned total = envGetHeapSize();
        // Optional cache is disabled on memory-constrained environments;
        // never consume the original cache or a runtime heap reserve.
        if (heap.uordblks < 0 || unsigned(heap.uordblks) > total ||
            total - unsigned(heap.uordblks) < size + SpellHeapReserve)
            return;
    }
    std::unique_ptr<u8[]> data(new(std::nothrow) u8[size]);
    if (!data || std::fread(data.get(), 1, size, input.get()) != size)
        return;
    *slot = {image.prepared, header, std::move(data), size, ++preparedStamp, supplemental};
    usedBytes += size;
    if (policy.Dialogue())
        TouhouCtr::Log::Texture("DIALOGUE GATE cached name=%s bytes=%u total=%u",image.prepared.c_str(),size,usedBytes);
}
static void CopyPreparedBlocks(void* destination,const void* source,std::size_t size) noexcept
{
    auto* out=static_cast<u8*>(destination);
    auto* in=static_cast<const u8*>(source);
#if defined(__arm__) && !defined(__thumb__)
    // Textures already exist in tiled GPU order. Only replace the aligned,
    // non-overlapping heap-to-linear copy; retain the original cache flush.
    if(size>=32 && ((reinterpret_cast<std::uintptr_t>(out)|
                     reinterpret_cast<std::uintptr_t>(in))&3u)==0){
        unsigned blocks=unsigned(size/32);
        asm volatile(
            "1:\n\t"
            "ldmia %[src]!, {r3-r10}\n\t"
            "stmia %[dst]!, {r3-r10}\n\t"
            "subs %[n], %[n], #1\n\t"
            "bne 1b"
            : [src] "+&r"(in), [dst] "+&r"(out), [n] "+&r"(blocks)
            :
            : "r3","r4","r5","r6","r7","r8","r9","r10","cc","memory");
        size&=31u;
    }
#endif
    if(size)std::memcpy(out,in,size);
}
static bool AllocateTexture(bool reclaim, C3D_Tex *texture, unsigned width, unsigned height, GPU_TEXCOLOR format)
{
    while (!C3D_TexInit(texture, width, height, format))
    {
        if (!reclaim || !Menu::ReleaseIdleArtPage())
            return false;
    }
    return true;
}

// stg1bg.anm sprite 0 repeats rows 1..254. Row 1 contains a dark fringe.
// Blend the opposing edges on upload, leaving the source file and other sprites intact.
template <typename Pixel>
static void JoinStageOneGround(Pixel *pixels)
{
    constexpr unsigned bits = sizeof(Pixel) * 2;
    constexpr unsigned mask = (1u << bits) - 1;
    for (unsigned x = 0; x < 256; ++x) {
        auto row = [&](unsigned y) -> Pixel& {
            return pixels[TouhouCtr::TexelOffset(x, y, 512)];
        };
        row(1) = row(2);
        for (unsigned i = 0; i < 8; ++i) {
            Pixel &top = row(1 + i), &bottom = row(254 - i);
            auto blend = [i](unsigned a, unsigned b) {
                unsigned result = 0;
                for (unsigned shift = 0; shift < 4 * bits; shift += bits) {
                    const unsigned first = (a >> shift) & mask;
                    const unsigned second = (b >> shift) & mask;
                    result |= ((first * (8 + i) + second * (8 - i) + 8) / 16) << shift;
                }
                return Pixel(result);
            };
            const Pixel original = top;
            top = blend(original, bottom);
            bottom = blend(bottom, original);
        }
        row(0) = row(1);
        row(255) = row(254);
    }
}

static void FinishPreparedUpload(C3D_Tex &texture, std::string_view name)
{
    if (texture.width == 512 && texture.height == 512) {
        if (name == "textures/7cc960100598492b.p8t" && texture.fmt == GPU_RGBA8)
            JoinStageOneGround(static_cast<u32 *>(texture.data));
        else if (name == "textures/7cc960100598492bs.p8t" && texture.fmt == GPU_RGBA4)
            JoinStageOneGround(static_cast<u16 *>(texture.data));
    }
    C3D_TexFlush(&texture);
}

bool UploadPreparedTexture(C3D_Tex &texture, const th08::TexturePixels &image, bool reclaim)
{
    const auto policy = PreparedPolicy(image.prepared);
    if (auto *slot = FindPrepared(image, policy.entries)) {
        slot->stamp=++preparedStamp;
        if(!AllocateTexture(reclaim, &texture,slot->header.paddedWidth,slot->header.paddedHeight,GpuFormat(slot->header.format)))
            return false;
        if(texture.size!=slot->size){
            C3D_TexDelete(&texture);texture={};return false;
        }
        CopyPreparedBlocks(texture.data,slot->data.get(),slot->size);
        FinishPreparedUpload(texture, image.prepared);
        if (policy.ConsumeAfterUpload()) {
            if (policy.Dialogue())
                TouhouCtr::Log::Texture("DIALOGUE GATE consumed name=%s bytes=%u", image.prepared.c_str(), slot->size);
            policy.usedBytes -= slot->size;
            *slot = {};
        }
        return true;
    }
    File input = OpenPrepared(image);
    if (!input)
        return false;
    Header h{};
    bool ok = ReadHeader(input.get(), h) && h.width == image.width && h.height == image.height && h.format == image.format &&
        AllocateTexture(reclaim, &texture, h.paddedWidth, h.paddedHeight, GpuFormat(h.format));
    if (ok)
    {
        ok = std::fread(texture.data, 1, texture.size, input.get()) == texture.size;
        if (ok)
            FinishPreparedUpload(texture, image.prepared);
        else
        {
            C3D_TexDelete(&texture);
            texture = {};
        }
    }
    return ok;
}

// CPU-authored text and HUD edits write native-format pixels into the GPU sheet.
// Static textures are supplied in PICA order by the converter.

static bool TileArgb4444Pairs(C3D_Tex& texture, const th08::TexturePixels& image)
{
    // Each horizontal Morton pair is adjacent. Rotate the four nibbles
    // independently in both 16-bit words using two non-overlapping masks.
    const unsigned width=image.width, height=image.height;
    if (width!=texture.width || height!=texture.height || (width&7u) || (height&7u))
        return TileImage<u16>(texture,image,[](u16 v){return u16((v<<4)|(v>>12));});
    constexpr unsigned offset[4]{0,4,16,20};
    constexpr unsigned rows[8]{0,2,8,10,32,34,40,42};
    auto* out=static_cast<u8*>(texture.data);
    const auto* in=image.pixels.data();
    for (unsigned ty=0;ty<height;ty+=8)
        for (unsigned tx=0;tx<width;tx+=8)
            for (unsigned row=0;row<8;row++) {
                const auto* source=in+((ty+row)*width+tx)*2;
                auto* dest=out+(ty*width+tx*8+rows[row])*2;
                for (unsigned pair=0;pair<4;pair++) {
                    u32 v;
                    std::memcpy(&v,source+pair*4,4);
                    v=((v&0x0fff0fffu)<<4)|((v&0xf000f000u)>>12);
                    std::memcpy(dest+offset[pair]*2,&v,4);
                }
            }
    return true;
}

bool UploadGeneratedTexture(C3D_Tex &texture, const th08::TexturePixels &image, bool reclaim)
{
    const auto bytes = th08::TexturePixels::describe(image.format).bytes;
    const auto gpu = GpuFormat(image.format);
    if (!image.width || !image.height || image.width > 1024 || image.height > 1024 ||
        image.pixels.size() != image.width*image.height*bytes || gpu == GPU_TEXCOLOR(0xff) ||
        !AllocateTexture(reclaim, &texture, std::bit_ceil(std::max(8u, image.width)),
                     std::bit_ceil(std::max(8u, image.height)), gpu))
        return false;
    bool written=false;
    switch(image.format)
    {
    case 21: written=TileImage<u32>(texture,image,[](u32 v){return (v<<8)|(v>>24);}); break;
    case 22: written=TileImage<u32>(texture,image,[](u32 v){return (v<<8)|255;}); break;
    case 25: written=TileImage<u16>(texture,image,[](u16 v){return u16((v<<1)|(v>>15));}); break;
    case 26: written=TileArgb4444Pairs(texture,image); break;
    default: written=TileImage<u16>(texture,image,[](u16 v){return v;}); break;
    }
    if(!written){C3D_TexDelete(&texture);texture={};return false;}
    C3D_TexFlush(&texture);
    return true;
}
}

namespace th08
{
bool TexturePixels::from_anm(const u8 *bytes, u32 length, u32 requested_format, bool force_16bit)
{
    if (!bytes || length != 32 || std::memcmp(bytes, "THTXC8", 6) || bytes[12] != 16 ||
        bytes[13] || bytes[14] || bytes[15])
        return false;
    const std::string token(reinterpret_cast<const char *>(bytes+16), 16);
    if (token.find_first_not_of("0123456789abcdef") != std::string::npos)
        return false;
    const auto file = "textures/" + token + (force_16bit && requested_format == 1 ? "s.p8t" : ".p8t");
    return Th08Ctr::ReadPreparedTexture(file.c_str(), *this);
}
}
