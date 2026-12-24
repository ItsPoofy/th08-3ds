#pragma once
#include <cstdint>

namespace th08
{
class GameApplication;
}
namespace Th08Ctr::Practice
{
enum class Target
{
    Start,
    Chapter,
    Midboss,
    Boss,
    Nonspell,
    Spell,
    Frame,
    LastWord
};
struct Setup
{
    Target target = Target::Start;
    int stage = 0, difficulty = 1, character = 0, section = 0, phase = 0, frame = 0;
    bool dialogue = false, lockRank = false, repeat = false, stop = true;
    int lives = 8, bombs = 3, power = 128, gauge = 0, rank = 10;
    int score = 0, graze = 0, points = 0, stagePoints = 0, time = 0, value = 100000, night = 0, familiar = 0;
};
inline Setup setup;
inline constexpr int LastWordStages[]{0,1,2,5,6,7,8,5,8,3,4,3,3,3,3,3,3};
inline int Stage() {
    return setup.target == Target::LastWord ? LastWordStages[setup.section] : setup.stage;
}
inline bool active = false;
inline bool bossStart = false, bossName = false;

inline int remaining = 0, choice = 1;
void Observe(th08::GameApplication &app);
int Count();
int SectionSpellIndex(int index);
int Phases();
const char *SectionName();
bool Apply(th08::GameApplication &app);
void Protect(th08::GameApplication &app);
void Restore(th08::GameApplication &app);
} // namespace Th08Ctr::Practice
