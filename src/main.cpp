#include "Render.hpp"
#include "RetailArchive.hpp"

#include <GameplayScene.hpp>
#include <InputController.hpp>
#include <3ds.h>
#include <cstdio>
#include <memory>

extern "C" { unsigned int __stacksize__ = 256 * 1024; }

namespace
{
constexpr const char *ArchivePath = "sdmc:/3ds/th08/th08.dat";
constexpr const char *LogPath = "sdmc:/3ds/th08/startup.log";

class StageHost final : public th08::GameplayPlatform
{
public:
    StageHost(Th08Ctr::Render &renderer, Th08Ctr::RetailArchive &archive) : renderer(renderer), archive(archive) {}

    std::vector<th08::u8> read(const char *path) override { return archive.Read(path); }
    void begin(bool disableFog) override
    {
        if (disableFog)
            renderer.set_fog(false);
    }
    void rectangle(const th08::OverlayRect &rect, th08::u32 color) override
    {
        renderer.Overlay({rect.left, rect.top}, {rect.right-rect.left, rect.bottom-rect.top}, color);
    }
    th08::u32 milliseconds() override { return osGetTime() - start; }
    bool draw(th08::AnmVm &, th08::TextAlignment, th08::u32, th08::u32, const char *) override { return true; }
    void sound(th08::i32, th08::i32, float, bool) override {}
    bool play_music(th08::i32, th08::i32) override { return true; }
    void play_audio(const char *, th08::i32) override {}
    void stop_audio() override {}
    void fade_music(float) override {}
    bool capture_arcade(const th08::AnmLoadedSprite &) override { return false; }
    bool capture_texture(const th08::TextureCaptureRequest &) override { return false; }
    void menu_music(th08::MenuMusic, float) override {}
    void release_loading_surface() override {}
    void save_score() override {}
    std::vector<th08::u8> read_score() override { return {}; }
    void preload_music(th08::i32, const char *) override {}

private:
    Th08Ctr::Render &renderer;
    Th08Ctr::RetailArchive &archive;
    const u64 start = osGetTime();
};

th08::u16 Buttons(u32 keys)
{
    th08::u16 result = 0;
    if (keys & KEY_A) result |= th08::Shoot;
    if (keys & KEY_B) result |= th08::Bomb;
    if (keys & (KEY_L | KEY_R)) result |= th08::Focus;
    if (keys & KEY_UP) result |= th08::Up;
    if (keys & KEY_DOWN) result |= th08::Down;
    if (keys & KEY_LEFT) result |= th08::Left;
    if (keys & KEY_RIGHT) result |= th08::Right;
    return result;
}

void Status(const char *message, std::FILE *log)
{
    std::puts(message);
    if (log)
    {
        std::fprintf(log, "%s\n", message);
        std::fflush(log);
    }
}

void Idle()
{
    while (aptMainLoop())
    {
        hidScanInput();
        if (hidKeysDown() & KEY_START)
            break;
        gspWaitForVBlank();
    }
}

void Run(std::FILE *log)
{
    auto archive = std::make_unique<Th08Ctr::RetailArchive>();
    if (!archive->Open(ArchivePath))
    {
        Status("Put TH08 1.00d th08.dat in /3ds/th08.", log);
        Idle();
        return;
    }
    Th08Ctr::Render output;
    if (!output.Initialize())
    {
        Status("Prismriver initialization failed.", log);
        Idle();
        return;
    }
    StageHost host(output, *archive);
    auto session = std::make_unique<th08::GameplaySession>();
    th08::TextureStore textures;
    output.SetTextures(textures);
    th08::AnmLibrary animations(textures);
    th08::AnmRenderer renderer(output);
    auto game = std::make_unique<th08::GameplayScene>(*session, textures, animations, renderer, host);
    for (const auto &[slot, name] : std::array<std::pair<int, const char *>, 3>{
             {{0, "text.anm"}, {1, "ascii.anm"}, {3, "capture.anm"}}})
    {
        const auto bytes = host.read(name);
        if (!animations.load(slot, bytes.data(), bytes.size()))
        {
            Status(name, log);
            Status("Could not load common Stage 1 assets.", log);
            Idle();
            return;
        }
    }

    th08::GameplayLoad stage;
    stage.difficulty = 1;
    session->random.seed = static_cast<th08::u16>(osGetTime());
    if (!game->start(stage))
    {
        Status("Stage 1 initialization failed.", log);
        Idle();
        return;
    }
    Status("Stage 1 / Normal / Border Team", log);
    Status("D-pad: Move   A: Shoot   B: Bomb", log);
    Status("L/R: Focus   Start: Exit", log);

    unsigned frame = 0;
    while (aptMainLoop())
    {
        hidScanInput();
        if (hidKeysDown() & KEY_START)
            return;
        if (!output.Begin())
            continue;
        const bool running = game->update(Buttons(hidKeysHeld()), 1.f, true) && game->draw();
        output.Present();
        if (!running || output.Failed())
        {
            if (log)
                std::fprintf(log, "stopped frame=%u fault=%u renderer=%d\n", frame, game->faults(), output.Failed());
            Status("Stage stopped. See startup.log.", log);
            Idle();
            return;
        }
        if (++frame == 1 || frame == 120 || frame == 600)
        {
            if (log)
            {
                std::fprintf(log, "frame=%u draws=%u uploads=%u\n", frame, output.DrawCalls(), output.TextureUploads());
                std::fflush(log);
            }
        }
    }
}
}

int main()
{
    gfxInitDefault();
    consoleInit(GFX_BOTTOM, nullptr);
    auto *log = std::fopen(LogPath, "w");
    if (C3D_Init(C3D_DEFAULT_CMDBUF_SIZE))
    {
        Run(log);
        C3D_Fini();
    }
    else
    {
        Status("Could not initialize citro3d.", log);
        Idle();
    }
    if (log)
        std::fclose(log);
    gfxExit();
    return 0;
}
