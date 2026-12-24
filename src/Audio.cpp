#include "Menu.hpp"
#include "Audio.hpp"

#include <algorithm>
#include <cmath>

namespace Th08Ctr
{
namespace
{
class Lock
{
public:
    explicit Lock(LightLock &value) : mutex(value) { LightLock_Lock(&mutex); }
    ~Lock() { LightLock_Unlock(&mutex); }
private:
    LightLock &mutex;
};

bool Queued(const ndspWaveBuf &wave)
{
    return wave.status == NDSP_WBUF_QUEUED || wave.status == NDSP_WBUF_PLAYING;
}

std::string Stem(const char *path)
{
    std::string name(path);
    const auto slash = name.find_last_of("/\\");
    if (slash != std::string::npos)
        name.erase(0, slash+1);
    const auto dot = name.rfind('.');
    if (dot != std::string::npos)
        name.resize(dot);
    return name;
}

// Keep quieter voices linear. Round off peaks before the mix reaches NDSP.
s16 Limit(s32 sample)
{
    constexpr int Knee = 24576, Range = 32768-Knee;
    const int magnitude = std::abs(sample);
    if (magnitude <= Knee)
        return sample;
    const int limited = std::min(32767, 32768-Range*Range/(Range+magnitude-Knee));
    return sample < 0 ? -limited : limited;
}
}

Audio::~Audio()
{
    if (worker)
    {
        quitting.store(true, std::memory_order_release);
        LightEvent_Signal(&event);
        threadJoin(worker, U64_MAX);
        threadFree(worker);
    }
    if (ready)
    {
        StopMusicLocked();
        ndspChnReset(EffectChannel);
        ndspExit();
    }
    for (auto &slot : musicBuffers)
        for (auto &buffer : slot)
            if (buffer.data)
                linearFree(buffer.data);
    for (auto &buffer : effectBuffers)
        if (buffer.data)
            linearFree(buffer.data);
}

bool Audio::Open(Assets &assets)
{
    if (R_FAILED(ndspInit()))
        return false;
    ready = true;
    ndspSetOutputMode(NDSP_OUTPUT_STEREO);
    ndspSetClippingMode(NDSP_CLIP_NORMAL);
    LightLock_Init(&lock);
    LightLock_Init(&effectsLock);
    LightEvent_Init(&event, RESET_ONESHOT);

    const auto format = assets.Read("thbgm.fmt");
    if (!formats.load(format.data(), format.size()))
        return false;
    for (auto &slot : musicBuffers)
        for (auto &buffer : slot)
        {
            buffer.data = linearAlloc(MusicBytes);
            if (!buffer.data)
                return false;
        }
    for (auto &buffer : effectBuffers)
    {
        buffer.data = linearAlloc(MixFrames*2*sizeof(s16));
        if (!buffer.data)
            return false;
    }

    for (unsigned i = 0; i < samples.size(); i++)
    {
        const auto data = assets.Read((Stem(th08::sound_samples[i])+".pcm").c_str());
        PcmHeader pcm{};
        if (data.size() < sizeof(pcm))
            return false;
        std::memcpy(&pcm, data.data(), sizeof(pcm));
        if (pcm.magic != 0x334d4350 || pcm.rate != 44100 || pcm.channels < 1 || pcm.channels > 2 ||
            !pcm.frames || pcm.frames > pcm.rate*30 || data.size() != sizeof(pcm)+pcm.frames*pcm.channels*2)
            return false;
        auto &sample = samples[i];
        sample.channels = pcm.channels;
        sample.pcm.resize(pcm.frames*pcm.channels);
        std::memcpy(sample.pcm.data(), data.data()+sizeof(pcm), sample.pcm.size()*2);
    }
    for (unsigned i = 0; i < loudness.size(); i++)
    {
        effects.buffers[i] = i+1;
        loudness[i] = 1;
    }

    ndspChnSetRate(EffectChannel, 44100);
    ndspChnSetInterp(EffectChannel, NDSP_INTERP_POLYPHASE);
    ndspChnSetFormat(EffectChannel, NDSP_FORMAT_STEREO_PCM16);
    float mix[12]{Headroom, Headroom};
    ndspChnSetMix(EffectChannel, mix);
    worker = threadCreate(Worker, this, 32*1024, 0x28, -1, false);
    return worker != nullptr;
}

void Audio::Apply(const th08::GameConfiguration &options)
{
    enabledMusic = options.music != 0;
    effects.enabled = worker && options.sounds == 1;
    effects.master_volume = options.sound_volume;
    musicVolume = std::clamp(options.music_volume*.01f, 0.f, 1.f) * std::max(1.f, Menu::options.music*.01f);
    if (!enabledMusic)
        StopMusic();
    else if (worker)
    {
        Lock guard(lock);
        if (music) MusicMix();
    }
}

void Audio::SetTrack(int slot, const char *path)
{
    if (unsigned(slot) >= slots.size())
        return;
    const auto *format = formats.get(formats.find((Stem(path)+".wav").c_str()));
    if (format == slots[slot] && preparedTracks[slot])
        return;
    slots[slot] = format;
    // Gameplay calls SetTrack while loading the stage. Validate and open here,
    // so starting stage/boss music needn't perform SD I/O on the frame thread.
    preparedTracks[slot] = worker && enabledMusic ? PrepareTrack(format) : nullptr;
}

bool Audio::PlaySlot(int slot)
{
    if (unsigned(slot) >= slots.size())
        return false;
    if (!enabledMusic || !worker)
        return true;
    if (!preparedTracks[slot])
        preparedTracks[slot] = PrepareTrack(slots[slot]);
    return StartTrack(preparedTracks[slot]);
}

bool Audio::PlayFile(const char *path)
{
    return Play(formats.get(formats.find((Stem(path)+".wav").c_str())));
}

bool Audio::ReadTrack(Track &track)
{
    const auto &format = *track.source;
    const auto file = track.file;
    auto &header = track.header;
    auto &blocks = track.blocks;
    auto &coefficients = track.coefficients;
    if (std::fread(&header, sizeof(header), 1, file) != 1 || header.magic != 0x5053444e ||
        header.version != 1 || header.channels != 2 || header.rate != format.format.rate ||
        header.loopEnd != unsigned(format.total)/4 || !header.blockCount ||
        header.blockCount > 10000 || header.loopBlock >= header.blockCount ||
        std::fread(coefficients, sizeof(coefficients), 1, file) != 1)
        return false;

    blocks.resize(header.blockCount);
    if (std::fread(blocks.data(), sizeof(Block), blocks.size(), file) != blocks.size())
        return false;
    unsigned offset = sizeof(header)+sizeof(coefficients)+header.blockCount*sizeof(Block);
    unsigned frame = 0;
    for (unsigned i = 0; i < blocks.size(); i++)
    {
        track.starts.push_back(frame);
        const auto &block = blocks[i];
        if (!block.frames || block.frames > BlockFrames || block.bytes != (block.frames+13)/14*8 ||
            block.offset != offset || (i == header.loopBlock && frame != unsigned(format.intro)/4))
            return false;
        offset += block.bytes*2;
        frame += block.frames;
    }
    return frame == header.loopEnd && std::fseek(file, 0, SEEK_END) == 0 && std::ftell(file) == long(offset);
}

std::shared_ptr<Audio::Track> Audio::PrepareTrack(const th08::BgmFormat *format)
{
    if (!format)
        return {};
    auto track = std::make_shared<Track>(format);
    const auto path = std::string(AssetFolder)+"/music/"+Stem(format->name)+".ndsp";
    track->file = std::fopen(path.c_str(), "rb");
    if (!track->file || !ReadTrack(*track))
        return {};
    return track;
}

bool Audio::Play(const th08::BgmFormat *format)
{
    if (!enabledMusic || !worker)
        return true;
    return StartTrack(PrepareTrack(format));
}

bool Audio::StartTrack(std::shared_ptr<Track> track)
{
    if (!track)
        return false;
    Lock guard(lock);
    StopMusicLocked();
    music = std::move(track);
    paused = false;
    needsPrime = true;
    gain = 1;
    fadeFrames = 0;
    nextBlock = musicSlot = 0;
    LightEvent_Signal(&event);
    return true;
}

void Audio::StopMusicLocked()
{
    if (!music)
        return;
    for (unsigned channel = 0; channel < 2; channel++)
    {
        ndspChnSetPaused(channel, true);
        ndspChnWaveBufClear(channel);
    }
    clearedAt = ndspGetFrameCount();
    waitForDsp = true;
    music.reset();
}

void Audio::StopMusic()
{
    if (!worker)
        return;
    Lock guard(lock);
    StopMusicLocked();
}

void Audio::MusicMix()
{
    const float level = gain * musicVolume * Headroom;
    float left[12]{level, 0}, right[12]{0, level};
    ndspChnSetMix(0, left);
    ndspChnSetMix(1, right);
}

void Audio::Fade(float seconds, float target)
{
    if (!worker)
        return;
    Lock guard(lock);
    from = gain;
    to = target;
    fadeFrames = unsigned(std::clamp(seconds, 0.f, 30.f)*60.f)+1;
    fadeStep = 0;
}

void Audio::UpdateFade()
{
    // Fade counters are owned by the game thread. Avoid waiting on a refill
    // just to check an inactive fade.
    if (!worker || !fadeFrames)
        return;
    Lock guard(lock);
    if (!music || !fadeFrames)
        return;
    gain = std::lerp(from, to, float(++fadeStep)/fadeFrames);
    MusicMix();
    if (fadeStep == fadeFrames)
    {
        fadeFrames = 0;
        if (!gain)
            StopMusicLocked();
    }
}

Audio::Playback Audio::Position()
{
    if (!worker)
        return {};
    Lock guard(lock);
    if (!music)
        return {};
    const float rate = music->header.rate;
    unsigned frame = music->starts[nextBlock];
    for (const auto &slot : musicBuffers)
        if (!needsPrime && slot[0].wave.status == NDSP_WBUF_PLAYING)
            frame = slot[0].firstFrame + ndspChnGetSamplePos(0);
    return {frame / rate, music->header.loopEnd / rate, paused};
}

void Audio::Seek(float fraction)
{
    if (!worker)
        return;
    Lock guard(lock);
    if (!music)
        return;
    auto track = music;
    StopMusicLocked();
    music = std::move(track);
    const auto &starts = music->starts;
    const unsigned frame = std::clamp(fraction, 0.f, 1.f) * music->header.loopEnd;
    nextBlock = std::upper_bound(starts.begin(), starts.end(), frame) - starts.begin() - 1;
    musicSlot = 0;
    needsPrime = true;
    LightEvent_Signal(&event);
}

void Audio::Pause(bool pause)
{
    if (!worker)
        return;
    Lock guard(lock);
    paused = pause;
    if (!waitForDsp && music)
        for (unsigned channel = 0; channel < 2; channel++)
            ndspChnSetPaused(channel, pause);
}

void Audio::Sound(int index, int value, float x, bool positioned)
{
    if (index < 0 || index >= 46 || !worker)
        return;
    if (positioned)
        effects.positioned(index, x);
    else
        effects.enqueue(index, value);
}

void Audio::Process()
{
    if (!worker)
        return;
    effects.process();
    if (streamFailed.exchange(false))
        StopMusic();
}

th08::i32 Audio::pan(th08::u32 id, th08::i32 amount)
{
    if (id && id <= pans.size())
        pans[id-1] = std::clamp(amount/4000.f, -1.f, 1.f);
    return 0;
}

th08::i32 Audio::volume(th08::u32 id, th08::i32 attenuation)
{
    if (id && id <= loudness.size())
        loudness[id-1] = attenuation <= -10000 ? 0.f : std::min(1.f, std::pow(10.f, attenuation/2000.f));
    return 0;
}

th08::i32 Audio::play(th08::u32 id, th08::u32, th08::u32)
{
    if (!id || id > voices.size())
        return -1;
    Lock guard(effectsLock);
    auto &voice = voices[id-1];
    const auto p = pans[id-1], g = loudness[id-1] * std::max(1.f, Menu::options.effects*.01f);
    voice = {0, voice.position, voice.active ? 32u : 0u, int(32768*g*(1-std::max(p, 0.f))),
             int(32768*g*(1+std::min(p, 0.f))), true};
    LightEvent_Signal(&event);
    return 0;
}

bool Audio::PumpMusic()
{
    if (!music)
        return true;
    if (waitForDsp && u32(ndspGetFrameCount()-clearedAt) < 2)
        return true;
    if (needsPrime)
    {
        for (unsigned c = 0; c < 2; c++)
        {
            ndspChnReset(c);
            ndspChnSetFormat(c, NDSP_FORMAT_MONO_ADPCM);
            ndspChnSetRate(c, music->header.rate);
            ndspChnSetInterp(c, NDSP_INTERP_POLYPHASE);
            ndspChnSetAdpcmCoefs(c, music->coefficients[c]);
            ndspChnSetPaused(c, paused);
        }
        for (auto &slot : musicBuffers)
            for (auto &buffer : slot)
                buffer.wave = {};
        waitForDsp = needsPrime = false;
        MusicMix();
    }
    for (unsigned i = 0; i < musicBuffers.size(); i++)
    {
        auto &slot = musicBuffers[musicSlot];
        if (Queued(slot[0].wave) || Queued(slot[1].wave))
            break;
        auto &block = music->blocks[nextBlock];
        if (std::fseek(music->file, block.offset, SEEK_SET))
            return false;
        for (unsigned c = 0; c < 2; c++)
        {
            auto &buffer = slot[c];
            if (std::fread(buffer.data, 1, block.bytes, music->file) != block.bytes)
                return false;
            DSP_FlushDataCache(buffer.data, block.bytes);
            buffer.wave = {};
            buffer.firstFrame = music->starts[nextBlock];
            buffer.wave.data_adpcm = static_cast<u8 *>(buffer.data);
            buffer.wave.nsamples = block.frames;
            buffer.context = block.context[c];
            buffer.wave.adpcm_data = &buffer.context;
            ndspChnWaveBufAdd(c, &buffer.wave);
        }
        musicSlot = (musicSlot+1) % musicBuffers.size();
        if (++nextBlock == music->blocks.size())
            nextBlock = music->header.loopBlock;
    }
    return true;
}

void Audio::Mix(s16 *output)
{
    s32 mixed[2*MixFrames]{};
    for (unsigned i = 0; i < voices.size(); i++)
    {
        auto &voice = voices[i];
        if (!voice.active)
            continue;
        const auto &sample = samples[th08::sound_definitions[i].sample];
        const auto frames = sample.pcm.size()/sample.channels;
        const auto at = [&](unsigned frame, unsigned channel) -> int {
            return frame < frames ? sample.pcm[frame*sample.channels+(sample.channels == 2 ? channel : 0)] : 0;
        };
        const auto count = std::min<unsigned>(MixFrames, frames-voice.position);
        for (unsigned frame = 0; frame < count; frame++)
        {
            int l = at(voice.position, 0), r = at(voice.position, 1);
            if (voice.ramp)
            {
                l = (l*int(32-voice.ramp) + at(voice.tail, 0)*int(voice.ramp))/32;
                r = (r*int(32-voice.ramp) + at(voice.tail, 1)*int(voice.ramp))/32;
                voice.ramp--;
                voice.tail++;
            }
            ++voice.position;
            mixed[frame*2] += (l*voice.left)>>15;
            mixed[frame*2+1] += (r*voice.right)>>15;
        }
        voice.active = voice.position < frames;
    }
    std::transform(std::begin(mixed), std::end(mixed), output, Limit);
}

void Audio::PumpEffects()
{
    for (unsigned i = 0; i < effectBuffers.size(); i++)
    {
        auto &buffer = effectBuffers[effectSlot];
        if (Queued(buffer.wave))
            break;
        Mix(static_cast<s16 *>(buffer.data));
        DSP_FlushDataCache(buffer.data, MixFrames*2*sizeof(s16));
        buffer.wave = {};
        buffer.wave.data_pcm16 = static_cast<s16 *>(buffer.data);
        buffer.wave.nsamples = MixFrames;
        ndspChnWaveBufAdd(EffectChannel, &buffer.wave);
        effectSlot = (effectSlot+1) % effectBuffers.size();
    }
}

void Audio::Worker(void *self)
{
    auto &audio = *static_cast<Audio *>(self);
    while (!audio.quitting.load(std::memory_order_acquire))
    {
        LightEvent_WaitTimeout(&audio.event, 8'000'000);
        if (audio.quitting.load(std::memory_order_acquire))
            break;
        {
            Lock guard(audio.lock);
            if (!audio.PumpMusic())
            {
                audio.StopMusicLocked();
                audio.streamFailed.store(true, std::memory_order_release);
            }
        }
        {
            // SD reads must not block gameplay from queuing sound effects.
            Lock guard(audio.effectsLock);
            audio.PumpEffects();
        }
    }
}
}
