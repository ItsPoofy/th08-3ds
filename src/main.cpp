#include <touhou_ctr/AssetConversion.hpp>
#include "Menu.hpp"
#include <bunbunmaru.hpp>
#include <unistd.h>
#include <sys/stat.h>
#ifdef TH08_MENU_AUDIT
namespace Th08Ctr::Menu {extern unsigned auditKey;}
#endif
#include "Practice.hpp"
#include "Assets.hpp"
#include "Audio.hpp"
#include "Render.hpp"

#include <3ds.h>
#include <GameApplication.hpp>
#include <cstdio>
#include <bit>
#include <ctime>

extern "C" { unsigned int __stacksize__ = 384 * 1024; }

#include <touhou_ctr/FrameSteps.hpp>
#include <touhou_ctr/Log.hpp>
#include <touhou_ctr/Profiler.hpp>

namespace
{
using th08::i32;
using th08::u32;
using th08::u8;
using Th08Ctr::DataFolder;
constexpr char LogPath[] = "sdmc:/3ds/th08/startup.log";
using SurfaceRect = TouhouCtr::SurfaceRect;

class Platform final : public th08::ApplicationPlatform
{
public:
    explicit Platform(std::FILE *log) : log(log) {}
    bool Initialize();
    void Run();

private:
    struct Surface { u32 handle = 0; unsigned width = 0, height = 0; };
    struct Capture { u32 handle = 0; SurfaceRect from{}, to{}; };

    std::vector<u8> read(const char *path) override { return assets.Read(path); }
    std::vector<u8> read_prefix(const char *path, u32 count) override { return assets.ReadPrefix(path, count); }
    bool write(const char *path, const u8 *data, u32 count) override { return Th08Ctr::Practice::active || assets.Write(path, data, count); }
    std::vector<std::string> user_replays() override { return assets.UserReplays(); }
    void calendar(char date[6], char timestamp[20]) override;
    u32 milliseconds() override { return osGetTime()-start; }
    th08::u64 performance_counter() override { return svcGetSystemTick(); }
    th08::u16 poll_input() override;
    void begin_frame() override { if (!renderer.IsOpen()) renderer.Begin(); }
    bool present() override;
    void reset_device() override;
    void discard_graphics() override;
    bool load_surface(i32 slot, const char *path) override;
    void release_surface(i32 slot) override;
    bool has_surface(i32 slot) override { return GetSurface(slot) && GetSurface(slot)->handle; }
    void draw_surface(i32 slot, i32 x, i32 y) override;
    void capture_screen(i32 slot) override;
    bool capture_pending() override { return surfaceCaptureSlot >= 0; }
    bool capture_arcade(const th08::AnmLoadedSprite &sprite) override;
    bool capture_texture(const th08::TextureCaptureRequest &request) override;
    bool draw(th08::AnmVm &sprite, th08::TextAlignment align, u32 color, u32 outline, const char *value) override
    {
        return text->draw(sprite, align, color, outline, value);
    }
    void begin(bool disableFog) override
    {
        if (disableFog)
            game->renderer.set_fog(false);
    }
    void rectangle(const th08::OverlayRect &rect, u32 color) override
    {
        const u32 colors[4]{color, color, color, color};
        game->renderer.draw_rectangle(rect.left, rect.top, rect.right, rect.bottom, colors);
    }
    void sound(i32 index, i32 pan, float x, bool positioned) override { audio.Sound(index, pan, x, positioned); }
    bool play_music(i32 slot, i32 song) override;
    void load_music(i32 slot, const char *path) override { audio.SetTrack(slot, path); }
    void play_audio(const char *path, i32 song) override;
    void stop_audio() override { audio.StopMusic(); }
    void fade_music(float seconds) override;
    void menu_music(th08::MenuMusic action, float seconds) override;
    void midi_reset() override { audio.StopMusic(); }
    void start_bgm() override { audio.PlaySlot(0); }
    void process_sounds() override { audio.Process(); }
    void update_audio_fades() override { audio.UpdateFade(); }
    void apply_volume(const th08::GameConfiguration &options) override { audio.Apply(options); }
    void replay_error() override { Status("Could not read the replay."); }

    Surface *GetSurface(i32 index) { return unsigned(index) < surfaces.size() ? &surfaces[index] : nullptr; }
    void CaptureSurface(i32 slot);
    bool QueueCapture(u32 handle, SurfaceRect from, SurfaceRect to);
    void UnlockMusic(i32 song);
    void Status(const char *text);

    std::FILE *log;
    Th08Ctr::Assets assets;
    Th08Ctr::Render renderer;
    Th08Ctr::Audio audio;
    th08::JapaneseFonts fonts;
    std::unique_ptr<th08::AnmText> text;
    std::unique_ptr<th08::GameApplication> game;
    std::array<Surface, 9> surfaces{};
    Capture capture;
    u64 start = osGetTime();
    unsigned frames = 0;
    i32 scene = -1, stage = -1;
    bool catchUp = false;
    static inline Platform *active = nullptr;
    bool GameplayActive() const
    {
        return game->in_game() && !game->game.paused && !game->game.retrying &&
               game->supervisor.state.active == game->supervisor.state.target &&
               !capture.handle && surfaceCaptureSlot < 0;
    }
    i32 surfaceCaptureSlot = -1;
    bool graphicsError = false;
};

void Platform::Status(const char *value)
{
    if (log)
    {
        std::fprintf(log, "%s\n", value);
        std::fflush(log);
    }
}

bool Platform::Initialize()
{
    if (!assets.Open())
    {
        Status("Copy th08.dat and thbgm.dat into an empty /3ds/th08/assets/ folder and restart with Wi-Fi.");
        return false;
    }
    if (!renderer.Initialize() || !Th08Ctr::InitializeFonts(fonts))
    {
        Status("Could not initialize rendering.");
        return false;
    }
    th08::arithmetic_mode(th08::Precision::Single, th08::Rounding::NearestEven);
    game = std::make_unique<th08::GameApplication>(*this, renderer);
    text = std::make_unique<th08::AnmText>(game->textures, fonts);
    renderer.SetTextures(game->textures);
    if (!audio.Open(assets))
        Status("DSP audio is unavailable.");
    else if (!audio.MusicAvailable())
        Status("Soundtrack missing. Convert the original files again.");
    reset_device();
    if (!game->initialize())
    {
        Status("Could not initialize TH08.");
        return false;
    }
    reset_device();
    Th08Ctr::Menu::Init(*game, assets, audio);
    return true;
}

void Platform::calendar(char date[6], char timestamp[20])
{
    const auto now = std::time(nullptr);
    std::tm local{};
    localtime_r(&now, &local);
    std::strftime(date, 6, "%m/%d", &local);
    std::strftime(timestamp, 20, "%Y/%m/%d %H:%M:%S", &local);
}

th08::u16 Platform::poll_input()
{
#ifdef TH08_MENU_AUDIT
    const auto keys = Th08Ctr::Menu::auditKey;
#else
    const auto keys = hidKeysHeld();
#endif
    return Th08Ctr::Menu::Input(keys, GameplayActive() && !(game->game.globals.game_flags & 8));

}

bool Platform::present()
{
    TouhouCtr::Profiler::Scope timing(TouhouCtr::Profiler::Metric::Present);
    begin_frame();
    if (!renderer.IsOpen())
        return false;
    game->renderer.flush();
    if (capture.handle)
    {
        graphicsError |= !renderer.Capture(capture.handle, capture.from, capture.to);
        game->textures.release(capture.handle);
        capture = {};
    }
    // Retail RequestCapture records a slot during update; TakeScreencaptures
    // completes it only after the draw chain, with ANM texture captures first.
    if (surfaceCaptureSlot >= 0)
    {
        CaptureSurface(surfaceCaptureSlot);
        surfaceCaptureSlot = -1;
    }
    renderer.Present();
    const i32 currentScene = game->supervisor.state.active;
    const i32 currentStage = game->in_game() ? game->game.globals.stage : -1;
    if (++frames == 120 || scene != currentScene || currentStage != stage)
    {
        scene = currentScene;
        stage = currentStage;
        if (log)
        {
            std::fprintf(log, "frame=%u scene=%d stage=%d draws=%u\n", frames, scene, stage, renderer.DrawCalls());
            std::fflush(log);
        }
    }
    return !graphicsError && !renderer.Failed();
}

void Platform::reset_device()
{
    game->renderer.flush();
    renderer.Reset();
    th08::RenderCommands textureStages(renderer);
    textureStages.SetColorOp(game->renderer.color_compositing_disabled ? th08::ColorOp::SelectFirst : th08::ColorOp::Modulate);
    textureStages.SetDiffuseArg(game->renderer.vertex_buffer_disabled ? th08::TextureArg::Diffuse : th08::TextureArg::Factor);
    const auto options = game->session.display_config.options;
    renderer.set_depth_test(!(options&64));
    renderer.set_fog(!(options&1024));
    game->renderer.fog_enabled = !(options&1024);
    game->renderer.begin_background();
    game->renderer.screen_camera();
}

void Platform::discard_graphics()
{
    game->renderer.clear();
    if (capture.handle)
        game->textures.release(capture.handle);
    capture = {};
}

bool Platform::load_surface(i32 slot, const char *path)
{
    auto *surface = GetSurface(slot);
    if (!surface)
        return false;
    th08::TexturePixels image;
    if (!Th08Ctr::LoadBackground(path, image))
    {
        Status(path);
        return false;
    }
    const auto width = image.width, height = image.height;
    const auto handle = game->textures.insert(std::move(image));
    if (!handle)
        return false;
    release_surface(slot);
    *surface = {handle, width, height};
    return true;
}

void Platform::release_surface(i32 slot)
{
    auto *surface = GetSurface(slot);
    if (!surface || !surface->handle)
        return;
    game->renderer.flush();
    game->textures.release(surface->handle);
    *surface = {};
}

void Platform::draw_surface(i32 slot, i32 x, i32 y)
{
    auto *surface = GetSurface(slot);
    if (!surface || !surface->handle)
        return;
    game->renderer.flush();
    graphicsError |= !renderer.DrawImage(surface->handle, x, y, surface->width, surface->height);
}

void Platform::capture_screen(i32 slot)
{
    if (surfaceCaptureSlot < 0 && GetSurface(slot))
        surfaceCaptureSlot = slot;
}

void Platform::CaptureSurface(i32 slot)
{
    auto *surface = GetSurface(slot);
    if (!surface)
        return;
    release_surface(slot);
    th08::TexturePixels pixels;
    if (!pixels.create(320, 240, 21))
        return;
    const auto handle = game->textures.insert(std::move(pixels), 0, true);
    if (!handle)
        return;
    *surface = {handle, 640, 480};
    game->renderer.flush();
    graphicsError |= !renderer.Capture(handle, {0, 0, 320, 240}, {0, 0, 320, 240});
}

bool Platform::QueueCapture(u32 handle, SurfaceRect from, SurfaceRect to)
{
    if (capture.handle)
        return true;
    const auto *entry = game->textures.get(handle);
    if (!entry || !from.Fits(320, 240) || !to.Fits(entry->image.width, entry->image.height) ||
        !game->textures.retain(handle))
        return false;
    capture = {handle, from, to};
    return true;
}

bool Platform::capture_arcade(const th08::AnmLoadedSprite &sprite)
{
    const unsigned x = sprite.startPixelInclusive.x, y = sprite.startPixelInclusive.y;
    return QueueCapture(sprite.texture, {16, 8, 208, 232},
                        {x, y, x+unsigned(sprite.widthPx), y+unsigned(sprite.heightPx)});
}

bool Platform::capture_texture(const th08::TextureCaptureRequest &request)
{
    // Unlike the stage-transition/arcade callers, pause/retry observes
    // retail SetTextureCaptureParams' failure and retries its initialization.
    if (capture.handle)
        return false;
    const auto *animation = game->library.get(request.index);
    if (!animation || !animation->spriteCount || request.source_x < 0 || request.source_y < 0 ||
        request.dest_x < 0 || request.dest_y < 0 || request.source_width <= 0 || request.source_height <= 0 ||
        request.dest_width <= 0 || request.dest_height <= 0)
        return false;
    const auto &r = request;
    return QueueCapture(animation->sprites[0].texture,
        {unsigned(r.source_x)/2, unsigned(r.source_y)/2, unsigned(r.source_x+r.source_width+1)/2,
         unsigned(r.source_y+r.source_height+1)/2},
        {unsigned(r.dest_x), unsigned(r.dest_y), unsigned(r.dest_x+r.dest_width), unsigned(r.dest_y+r.dest_height)});
}

void Platform::UnlockMusic(i32 song)
{
    const auto mode = game->session.display_config.music;
    if ((mode == 1 || mode == 2) && unsigned(song) < 32 &&
        (!game->in_game() || !(game->game.globals.game_flags&10)))
        game->session.statistics.music_unlocked[song] = 1;
}

bool Platform::play_music(i32 slot, i32 song)
{
    Th08Ctr::Menu::encounterSlot = Th08Ctr::Practice::active && Th08Ctr::Practice::bossStart && slot == 0 ? 1 : slot;
    Th08Ctr::Menu::lastBossSpell = -1;
    if (Th08Ctr::Practice::active && Th08Ctr::Practice::bossStart && slot == 0)
        return !audio.PlaySlot(1);
    UnlockMusic(song);
    // Supervisor::PlayMusic returns false when the slot was handled.
    // Only a failed prepared slot needs the path-based fallback.
    return !audio.PlaySlot(slot);
}

void Platform::play_audio(const char *path, i32 song)
{
    UnlockMusic(song);
    audio.PlayFile(path);
}

void Platform::fade_music(float seconds)
{
    // The wave command stores integer seconds after compensating for
    // the persistent gameplay rate (MusicControl::fade, command 5).
    if (game->session.display_config.music == 1)
    {
        const float rate = game->animations.timing.rate;
        if (rate != 0 && !(rate > 1))
            seconds = th08::Scalar::div(seconds, rate);
        seconds = th08::Extended::from_int(th08::Scalar::truncate(seconds)).to_float();
    }
    audio.Fade(seconds, Th08Ctr::Audio::FadeKind::Out);
}

void Platform::menu_music(th08::MenuMusic action, float seconds)
{
    switch (action)
    {
    case th08::MenuMusic::Pause: audio.Pause(true); break;
    case th08::MenuMusic::Resume: audio.Pause(false); break;
    case th08::MenuMusic::Stop: audio.StopMusic(); break;
    case th08::MenuMusic::FadeIn: audio.Fade(seconds, Th08Ctr::Audio::FadeKind::In); break;
    case th08::MenuMusic::PartialFadeIn: audio.Fade(seconds, Th08Ctr::Audio::FadeKind::PartialIn); break;
    case th08::MenuMusic::PartialFadeOut: audio.Fade(seconds, Th08Ctr::Audio::FadeKind::PartialOut); break;
    }
}

#include "FrameAudit.inc"

void Platform::Run()
{
#ifdef TH08_PERF_TEST
    PerformanceFrameAudit performanceAudit;
#endif
    namespace Profile = TouhouCtr::Profiler;
    static constexpr const char *updates[] = {
        "supervisor", "ascii", "control", "update3", "title", "ending", "replay", "replay_bookkeeping",
        "background", "player", "update10", "enemies", "spell", "effects", "bullets", "gui", "result", "record", "replay_after"};
    static constexpr const char *draws[] = {
        "background", "draw1", "loading", "title", "ending", "control", "background_high", "background_low",
        "enemies_high", "player_high", "player_low", "enemies_low", "effects", "bullets", "ascii_high", "spell",
        "fps", "gui", "result", "draw19", "ascii"};
    active = this;
    Profile::Configure({"TH08", DataFolder, updates, std::size(updates), draws, std::size(draws),
        [](Profile::ReportText &text) {
            text.Append(" scene=%d stage=%d catch_up=%d", active->scene, active->stage, active->catchUp);
        },
        [] { active->renderer.KickPass(); }, nullptr, 0});
#ifdef TH08_PERF_TEST
    Profile::SetEnabled(true);
#else
    Profile::SetEnabled(Th08Ctr::Menu::options.performance || TouhouCtr::Log::ProfilerRequested());
#endif
    constexpr u64 period = SYSCLOCK_ARM11 / 60;
    u64 previous = svcGetSystemTick(), debt = 0;
    bool tracking = false;
    while (!Bunbunmaru::ExitRequested() && aptMainLoop())
    {
        Profile::Scope frameTiming(Profile::Metric::Frame);
        hidScanInput();
        if (!Bunbunmaru::Active() && (hidKeysDown() & KEY_SELECT))
            game->close();
#ifdef TH08_MENU_AUDIT
        if (!MenuFrameAudit::Step(game.get(), log))
            break;
#endif
        const auto &supervisor = game->supervisor.state;
        if (supervisor.active == int(th08::Scene::Game) &&
            supervisor.target == int(th08::Scene::Title) && !renderer.titleFade &&
            !renderer.FadeToTitle())
            break;
        Th08Ctr::Menu::Scan(renderer);
        catchUp = Th08Ctr::Menu::options.catchUp;
        const u64 now = svcGetSystemTick();
        const u64 elapsed = now - previous;
        previous = now;
        const bool enabled = catchUp && GameplayActive();
        if (!enabled || !tracking || elapsed > SYSCLOCK_ARM11 / 4)
            debt = period;
        else
            debt = std::min<u64>(debt + elapsed, 8 * period);
        tracking = enabled;
        TouhouCtr::FrameSteps steps;
        auto consume = [&](bool first) {
            if (!first && debt < period)
                return false;
            debt = debt >= period ? debt - period : 0;
            return true;
        };
        bool running = true;
        {
            Profile::Scope updateTiming(Profile::Metric::Update);
            while (steps.Next(enabled, 1, consume))
            {
                Profile::Count(Profile::Counter::UpdateSteps);
                if (Th08Ctr::Practice::remaining)
                {
                    begin_frame();
                    break;
                }
                running = game->update();
                if (running && Th08Ctr::Practice::active)
                    Th08Ctr::Practice::Observe(*game);
                if (!running || !GameplayActive())
                {
                    tracking = false;
                    break;
                }
            }
        }
        if (!running)
            break;
        {
            Profile::Scope drawTiming(Profile::Metric::Draw);
            begin_frame();
            renderer.Clear();
            if (!game->draw() || graphicsError || renderer.Failed())
                break;
            if (renderer.IsOpen())
                renderer.Present();
        }
        {
            Profile::Scope audioTiming(Profile::Metric::Audio);
            audio.Process();
        }
#ifdef TH08_PERF_TEST
        performanceAudit.Observe(game.get(), renderer, log, stage);
#endif
        if (!frames)
            gspWaitForVBlank();
    }
    if (renderer.IsOpen())
        renderer.Present();
    if (game->invalid() || graphicsError || renderer.Failed())
    {
        if (log)
            std::fprintf(log, "fault scene=%d stage=%d game=%u capture=%d render=%d\n",
                         scene, stage, game->game.faults(), graphicsError, renderer.Failed());
        if (log)
        {
            std::fprintf(log, "replay frame=%lu\n", static_cast<unsigned long>(game->game.playback.stream.frame));
            renderer.LogFailure(log);
            std::fflush(log);
        }
        Status("TH08 stopped. See startup.log.");
    }
#ifdef TH08_PERF_TEST
    performanceAudit.CloseTrace();
#endif
    Profile::Shutdown();
    active = nullptr;
    game->shutdown();
}
}

int main(int argc, char **argv)
{
    osSetSpeedupEnable(true);
    gfxInitDefault();

    mkdir("sdmc:/3ds", 0777);
    mkdir(DataFolder, 0777);
    if (!TouhouCtr::ConvertOriginalAssets(DataFolder))
    {
        gfxExit();
        return 0;
    }
    TouhouCtr::Log::Initialize(DataFolder);
    auto *log = std::fopen(LogPath, "w");
    if (C3D_Init(2 * 1024 * 1024))
    {
        {
            Platform platform(log);
            if (chdir(DataFolder) == 0 &&
                Th08Ctr::Menu::InitializeUpdater(argc ? argv[0] : nullptr) &&
                platform.Initialize())
                platform.Run();
            else
            {
                consoleInit(GFX_BOTTOM, nullptr);
                std::puts("TH08 startup failed. See /3ds/th08/startup.log");
                while (aptMainLoop())
                {
                    hidScanInput();
                    if (hidKeysDown() & (KEY_START | KEY_SELECT))
                        break;
                    gspWaitForVBlank();
                }
            }
        }
        Bunbunmaru::Shutdown();
        C3D_Fini();
    }
    if (log)
        std::fclose(log);
    TouhouCtr::Log::Shutdown();
    gfxExit();
}
