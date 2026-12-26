// Test-only frame instrumentation. The release frame loop never compiles these paths.
#ifdef TH08_PERF_TEST
class PerformanceFrameAudit
{
public:
    PerformanceFrameAudit()
    {
        if (auto *flag = std::fopen("sdmc:/3ds/th08/perf-dump.flag", "r"))
        {
            std::fclose(flag);
            dumpImage = true;
        }
        if (auto *flag = std::fopen("sdmc:/3ds/th08/perf-checkpoints.flag", "r"))
        {
            std::fclose(flag);
            visualChecks = true;
        }
        auto *parity = std::fopen("sdmc:/3ds/th08/perf-parity.flag","r");
        if (parity)
        {
            std::fclose(parity);
            trace = std::fopen("sdmc:/3ds/th08/perf-trace.txt","w");
        }
        if (auto *selection = std::fopen("sdmc:/3ds/th08/perf-frames.txt","r"))
        {
            unsigned choice = 0;
            if (std::fscanf(selection, "%u", &choice) == 1 &&
                choice >= 120 && choice <= MaxSamples && choice % 120 == 0)
                samples = choice;
            std::fclose(selection);
        }
    }

    void Observe(th08::GameApplication *game, Th08Ctr::Render &renderer,
                 std::FILE *log, int stage)
    {
        if (stage >= 0 && ++frameCount > 31 && frameCount <= 31 + samples)
        {
            const unsigned sampleFrame = frameCount - 31;
            if (visualChecks && log &&
                (sampleFrame == 120 || sampleFrame == 360 || sampleFrame == 480 || sampleFrame == 541 ||
                 sampleFrame == 548 || sampleFrame == 600 || sampleFrame == 960 || sampleFrame == 1680 ||
                 sampleFrame == 1920 || sampleFrame == 2400 || sampleFrame % 1200 == 0))
                std::fprintf(log,"VISUAL n=%u hash=%08lx\n",sampleFrame,static_cast<unsigned long>(renderer.PerfPlayfieldHash()));
            if (trace)
            {
                const auto &gameplay = game->game;
                const auto &rng = game->session.random;
                const auto &playerPosition = gameplay.player_state.motion.movement.position;
                const auto floatBits = [](float value) { return static_cast<unsigned>(std::bit_cast<th08::u32>(value)); };
                unsigned long actorHash = 2166136261u;
                const auto actorWord = [&](unsigned word) { actorHash = (actorHash ^ word) * 16777619u; };
                for (unsigned slotIndex = 0; slotIndex < 1536; ++slotIndex)
                {
                    const auto &bullet = gameplay.projectile_pool.bullets[slotIndex];
                    if (!bullet.state) continue;
                    actorWord(slotIndex);
                    actorWord(bullet.state);
                    actorWord(bullet.flags);
                    actorWord(bullet.grazed);
                    actorWord(floatBits(bullet.position.x));
                    actorWord(floatBits(bullet.position.y));
                    actorWord(floatBits(bullet.velocity.x));
                    actorWord(floatBits(bullet.velocity.y));
                    actorWord(bullet.active_time.current);
                }
                for (unsigned slotIndex = 0; slotIndex < 256; ++slotIndex)
                {
                    const auto &laser = gameplay.projectile_pool.lasers[slotIndex];
                    if (!laser.in_use) continue;
                    actorWord(slotIndex);
                    actorWord(laser.state);
                    actorWord(floatBits(laser.position.x));
                    actorWord(floatBits(laser.position.y));
                    actorWord(floatBits(laser.angle));
                    actorWord(floatBits(laser.width));
                    actorWord(floatBits(laser.start_offset));
                    actorWord(floatBits(laser.end_offset));
                }
                unsigned long numbersHash = 2166136261u;
                const auto &sessionNumbers = game->session.numbers;
                const unsigned stableNumbers[]{sessionNumbers.score,unsigned(sessionNumbers.graze),unsigned(sessionNumbers.points),unsigned(sessionNumbers.gauge),
                    unsigned(sessionNumbers.clock_time),unsigned(sessionNumbers.time_orbs),floatBits(sessionNumbers.lives),floatBits(sessionNumbers.bombs),floatBits(sessionNumbers.power)};
                for (const auto word : stableNumbers)
                    numbersHash = (numbersHash ^ word) * 16777619u;
                std::uint32_t itemsHash = 2166136261u;
                const auto itemWord = [&](unsigned value) { itemsHash = (itemsHash ^ value) * 16777619u; };
                for (auto *item = gameplay.items.status().head.next; item; item = item->next)
                {
                    itemWord(unsigned(item->type));
                    itemWord(unsigned(item->state));
                    itemWord(floatBits(item->position.x));
                    itemWord(floatBits(item->position.y));
                    itemWord(floatBits(item->position.z));
                    itemWord(floatBits(item->velocity.x));
                    itemWord(floatBits(item->velocity.y));
                    itemWord(floatBits(item->velocity.z));
                    itemWord(unsigned(item->timer.current));
                    itemWord(floatBits(item->timer.fraction));
                }
                std::fprintf(trace,"%u %d %lu %u %u %u %08x %08x %u %08lx %08lx %08lx\n",
                    sampleFrame,stage,static_cast<unsigned long>(gameplay.playback.stream.frame),unsigned(gameplay.globals.game_flags),
                    unsigned(rng.seed),unsigned(rng.calls),floatBits(playerPosition.x),floatBits(playerPosition.y),unsigned(gameplay.player_state.life.state),numbersHash,actorHash,static_cast<unsigned long>(itemsHash));
            }
            if (sampleFrame == samples)
            {
                if (trace)
                {
                    std::fclose(trace);
                    trace = nullptr;
                }
                if (dumpImage)
                    renderer.PerfDumpScene();
            }
        }
    }

    void CloseTrace()
    {
        if (trace)
            std::fclose(trace);
        trace = nullptr;
    }

private:
    static constexpr unsigned MaxSamples = 5760;
    bool dumpImage = false;
    bool visualChecks = false;
    std::FILE *trace = nullptr;
    unsigned frameCount = 0;
    unsigned samples = 480;
};
#endif

#ifdef TH08_MENU_AUDIT
struct MenuFrameAudit
{
    static bool Step(th08::GameApplication *game, std::FILE *log)
    {
        static FILE *commands = std::fopen("sdmc:/3ds/th08/menu-audit.txt","r");
        static int framesRemaining = 0;
        Th08Ctr::Menu::auditKey = 0;
        if (framesRemaining == 0) {
            unsigned key;
            int captureId;
            if (!commands || std::fscanf(commands,"%u %d %d",&key,&framesRemaining,&captureId)!=3) {
                std::fprintf(log,"audit complete\n");
                std::fflush(log);
                return false;
            }
            if (captureId) {
                C3D_FrameSync();
                std::fprintf(log,"capture %d scene=%d title=%d step=%d cursor=%d music=%d result=%d\n",
                    captureId,game->supervisor.state.active,game->title.menus.state.currentScreen,
                    game->title.menus.state.currentScreenState,game->title.menus.state.cursor,
                    game->music.state.count,game->results.controls.state.currentState);
                std::fflush(log);
                char path[100];
                std::snprintf(path,sizeof path,"sdmc:/3ds/th08/menu-audit-%d.rgb",captureId);
                if (auto *file=std::fopen(path,"wb")) {
                    for(auto screen : {GFX_TOP,GFX_BOTTOM}) {
                        u16 w,h;
                        auto *data=gfxGetFramebuffer(screen,GFX_LEFT,&w,&h);
                        GSPGPU_InvalidateDataCache(data,w*h*3);
                        // Copy across the linear heap in page-sized reads before SD I/O.
                        std::vector<unsigned char> pixels(w*h*3);
                        std::memcpy(pixels.data(),data,pixels.size());
                        for (size_t offset=0;offset<pixels.size();offset+=4096)
                            std::fwrite(pixels.data()+offset,1,std::min<size_t>(4096,pixels.size()-offset),file);
                    }
                    std::fclose(file);
                }
            }
            Th08Ctr::Menu::auditKey = key;
        }
        --framesRemaining;
        return true;
    }
};
#endif
