#pragma once

#include "Assets.hpp"
#include <3ds.h>
#include <array>
#include <atomic>
#include <memory>
#include <SoundEffects.hpp>
#include <UiMenus.hpp>
#include <WaveAudio.hpp>

namespace Th08Ctr
{
class Audio final : private th08::AudioSink
{
public:
    Audio() = default;
    ~Audio();
    Audio(const Audio &) = delete;
    Audio &operator=(const Audio &) = delete;
    bool Open(Assets &assets);
    bool Available() const { return ready; }
    bool MusicAvailable() const { return ready && formats.count() == 21; }
    void Apply(const th08::GameConfiguration &options);
    void SetTrack(int slot, const char *path);
    bool PlaySlot(int slot);
    bool PlayFile(const char *path);
    void StopMusic();
    enum class FadeKind : th08::i32 { Out=1, In=2, PartialIn=3, PartialOut=4 };
    void Fade(float seconds, FadeKind kind);
    void Pause(bool pause);
    struct Playback { float seconds, duration; bool paused; };
    Playback Position();
    void Seek(float fraction);
    void Sound(int index, int pan, float x, bool positioned);
    void Process();
    void UpdateFade();

private:
    static constexpr unsigned BlockFrames = 14336, MusicBytes = 8192, MixFrames = 512, EffectChannel = 2;
    static constexpr float Headroom = .5f;
    struct MusicHeader { u32 magic, version, rate, channels, blockCount, loopBlock, loopEnd; };
    struct Block { u32 frames, bytes, offset; ndspAdpcmData context[2]; };
    struct PcmHeader { u32 magic, rate, channels, frames; };
    static_assert(sizeof(MusicHeader) == 28 && sizeof(Block) == 24 && sizeof(PcmHeader) == 16);
    struct Sample { std::vector<s16> pcm; unsigned channels = 0; };
    struct Voice { unsigned position = 0, tail = 0, ramp = 0; s32 left = 0, right = 0; bool active = false; };
    struct Buffer { unsigned firstFrame = 0; void *data = nullptr; ndspWaveBuf wave{}; ndspAdpcmData context{}; };

    th08::BgmFormats formats;
    struct Track
    {
        explicit Track(const th08::BgmFormat *source) : source(source) {}
        ~Track() { if (file) std::fclose(file); }
        const th08::BgmFormat *source;
        std::FILE *file = nullptr;
        MusicHeader header{};
        u16 coefficients[2][16]{};
        std::vector<Block> blocks;
        std::vector<unsigned> starts;
    };
    std::shared_ptr<Track> music;
    std::array<std::array<Buffer, 2>, 4> musicBuffers{};
    std::array<Buffer, 3> effectBuffers{};
    std::array<Sample, 36> samples{};
    std::array<Voice, 46> voices{};
    std::array<float, 46> loudness{};
    std::array<th08::i32, 46> pans{};
    std::array<const th08::BgmFormat *, 16> slots{};
    std::array<std::shared_ptr<Track>, 16> preparedTracks{};
    th08::SoundEffects effects{*this};
    LightLock lock{}, effectsLock{};
    LightEvent event{};
    Thread worker = nullptr;
    std::atomic_bool quitting{false}, streamFailed{false};
    unsigned nextBlock = 0, musicSlot = 0, effectSlot = 0;
    u32 clearedAt = 0;
    bool ready = false, enabledMusic = true, paused = false, waitForDsp = false, needsPrime = false;
    float musicVolume = 1, gain = 1;
    // Music and effects use independent sinks: the retail fade interpreter
    // emits attenuation and stop events, not EffectChannel voice commands.
    struct MusicFadeSink final : th08::AudioSink
    {
        explicit MusicFadeSink(Audio &owner) : owner(owner) {}
        Audio &owner;
        th08::i32 stop(th08::u32) override;
        th08::i32 position(th08::u32, th08::u32) override { return 0; }
        th08::i32 pan(th08::u32, th08::i32) override { return 0; }
        th08::i32 volume(th08::u32, th08::i32 attenuation) override;
        th08::i32 play(th08::u32, th08::u32, th08::u32) override { return 0; }
    } musicFadeSink{*this};
    th08::AudioFades musicFade{musicFadeSink};

    th08::i32 stop(th08::u32) override { return 0; }
    th08::i32 position(th08::u32, th08::u32) override { return 0; }
    th08::i32 pan(th08::u32 id, th08::i32 value) override;
    th08::i32 volume(th08::u32 id, th08::i32 attenuation) override;
    th08::i32 play(th08::u32 id, th08::u32, th08::u32) override;
    bool Play(const th08::BgmFormat *format);
    bool StartTrack(std::shared_ptr<Track> track);
    static std::shared_ptr<Track> PrepareTrack(const th08::BgmFormat *format);
    static bool ReadTrack(Track &track);
    void StopMusicLocked();
    void MusicMix();
    bool PumpMusic();
    void PumpEffects();
    void Mix(s16 *output);
    static void Worker(void *self);
};
}
