#include "Practice.hpp"
#include <GameApplication.hpp>
#include <algorithm>
#include <cstring>
#include <memory>
#include <utility>

namespace Th08Ctr::Practice
{
namespace
{
using namespace th08;
using std::pair;
struct Section
{
    int stage, encounter, difficulties;
    bool spell;
    const char *label;
};
#include "PracticeSections.inc"
constexpr int Chapters[] = {2, 4, 3, 6, 6, 5, 2, 2, 7};
constexpr unsigned ScriptSizes[] = {45844, 51244, 50240, 49852, 58688, 47224, 51504, 67324, 90468};

bool Matches(const Section &s)
{
    if (s.stage != setup.stage || !(s.difficulties & (1 << setup.difficulty)))
        return false;
    switch (setup.target)
    {
    case Target::Midboss:
        return s.encounter == 1;
    case Target::Boss:
        return s.encounter == 2;
    case Target::Nonspell:
        return !s.spell;
    case Target::Spell:
        return s.spell;
    default:
        return false;
    }
}

int Selected()
{
    int index = setup.section;
    for (unsigned i = 0; i < std::size(sections); ++i)
        if (Matches(sections[i]) && !index--)
            return i;
    return -1;
}

// The route offsets address TH08 1.00d stage scripts in the engine's private
// buffers.
struct Script
{
    unsigned char *data;
    unsigned size, cursor = 0;
    bool valid = true;
    void SetPos(unsigned offset)
    {
        cursor = offset;
    }

    template <class T> Script &operator<<(T value)
    {
        static_assert(std::is_integral_v<T> || std::is_floating_point_v<T>);
        if (cursor > size || size - cursor < sizeof(T))
            valid = false;
        else
        {
            std::memcpy(data + cursor, &value, sizeof(T));
            cursor += sizeof(T);
        }
        return *this;
    }
    template <class K, class T> Script &operator<<(std::pair<K, T> value)
    {
        SetPos(value.first);
        return *this << value.second;
    }
};
using ECLHelper = Script;
struct Route
{
    Script code, background;
    EclProgram &program;
    int times[4]{}, offsets[4]{}, interrupt = 0, requiredTime = 0;
    bool bossIntro = false;
    enum
    {
        ECL_INS_TIME = 0,
        ECL_INS_OPCODE = 4,
        ECL_INS_ARG1 = 12,
        ECL_INS_ARG2 = 16,
        ECL_TL_TIME = 0,
        ECL_TL_OPCODE = 4,
        ECL_TL_OFFNEXT = 6
    };

    void ECLWarp(int a, int b, int c = -1, int d = -1, int e = -1, int f = -1, int g = -1, int h = -1)
    {
        const int values[]{a, b, c, d, e, f, g, h};
        for (int i = 0; i < 4; ++i)
        {
            if (values[2 * i] >= 0)
                times[i] = values[2 * i];
            if (values[2 * i + 1] >= 0)
                offsets[i] = values[2 * i + 1];
        }
    }
    void ECLTimeFix(unsigned offset, int time, unsigned count)
    {
        while (count--)
        {
            if (offset > code.size || code.size - offset < sizeof(EclInstruction))
            {
                code.valid = false;
                return;
            }
            auto *instruction = reinterpret_cast<EclInstruction *>(code.data + offset);
            instruction->time = time;
            offset += instruction->size;
        }
    }
    void ECLCallSub(Script &s, int offset, int sub, int frame = -1, bool stall = false)
    {
        program.register_practice_instruction(offset);
        s.SetPos(offset);
        s << std::max(0, frame) << 0x00100034 << 0x0000ff00 << sub;
        program.register_practice_instruction(s.cursor);
        if (stall)
            s << 0xffffffffu << 0x000cffff << 0x00ffff00;
    }
    void ECLJump(Script &s, int offset, int dest, int time = 0, int frame = -1)
    {
        program.register_practice_instruction(offset);
        s.SetPos(offset);
        s << std::max(0, frame) << 0x00140004 << 0x0000ff00 << time << (dest - offset);
    }
    void ECLSetTime(Script &s, int offset, int time, int sub, int frame = -1, bool stall = true)
    {
        program.register_practice_instruction(offset);
        s.SetPos(offset);
        s << std::max(0, frame) << 0x00140086 << 0x0000ff00 << time << sub;
        program.register_practice_instruction(s.cursor);
        if (stall)
            s << 0x999999 << 0x000c0000 << 0x0000ff00;
    }
    void ECLSetHealth(Script &s, int offset, int health, int frame = -1, bool stall = true)
    {
        program.register_practice_instruction(offset);
        s.SetPos(offset);
        s << std::max(0, frame) << 0x00100083 << 0x0000ff00 << health;
        program.register_practice_instruction(s.cursor);
        if (stall)
            s << 0x999999 << 0x000c0000 << 0x0000ff00;
    }
    void ECLCheckTime(int minimum)
    {
        requiredTime = minimum;
    }
    void STDJump(int offset, int index, int time, int frame = 0)
    {
        background.SetPos(offset);
        background << frame << 0x000c0004 << index << time << 0;
    }
    void STDStage4Fix(bool last = false)
    {
        background << pair{0xed8, 1} << pair{0xf14, 1};
        if (last)
        {
            background.SetPos(0x1394);
            background << 6926 << 0x000c001f << 2 << 0 << 0;
            STDJump(0x13a8, 1, 0, 6926);
            STDJump(0xf48, 70, 6926);
        }
    }
#include "PracticeRoutes.inc"
};

struct Progress
{
    SpellRecord records[spell_count];
    ClearRecord clears[13];
    PracticeRecord practice[12];
    PlayRecord statistics;
    LastWords last;
    HighScore high;
};
std::unique_ptr<Progress> before;
bool seenBoss, seenSpell, initializedFamiliar;
int lastTimer, endFrame;
} // namespace

int Count()
{
    if (setup.target == Target::LastWord)
        return 17;
    if (setup.target == Target::Chapter)
        return Chapters[setup.stage];
    return std::count_if(std::begin(sections), std::end(sections), Matches);
}
int SectionSpellIndex(int index)
{
    int spell = 0;
    for (const auto &section : sections)
    {
        if (section.stage != setup.stage || !(section.difficulties & (1 << setup.difficulty)))
            continue;
        if (Matches(section) && index-- == 0)
            return section.spell ? spell : -1;
        if (section.spell)
            ++spell;
    }
    return -1;
}
int Phases()
{
    const int id = Selected();
    if (id == TH08_ST6A_LS)
        return 3;
    if (id == TH08_ST7_END_LS)
        return 7;
    return 1;
}
const char *SectionName()
{
    const int id = Selected();
    return id >= 0 ? sections[id].label : "Unavailable";
}

void Protect(GameApplication &app)
{
    if (before)
        return;
    before = std::make_unique<Progress>();
    auto &s = app.session;
    std::copy_n(s.records, spell_count, before->records);
    std::copy_n(s.clears, 13, before->clears);
    std::copy_n(s.practices, 12, before->practice);
    before->statistics = s.statistics;
    before->last = s.last_words;
    before->high = s.history;
}
void Restore(GameApplication &app)
{
    if (!before)
        return;
    auto &s = app.session;
    std::copy_n(before->records, spell_count, s.records);
    std::copy_n(before->records, spell_count, s.previous_records);
    std::copy_n(before->clears, 13, s.clears);
    std::copy_n(before->practice, 12, s.practices);
    s.statistics = before->statistics;
    s.last_words = before->last;
    s.history = before->high;
    before.reset();
    active = bossStart = bossName = false;
}
void Observe(GameApplication &app)
{
    auto &game = app.game;
    if (!active || remaining || !app.in_game() || app.loading_game() || game.paused || game.retrying ||
        game.menus.context.supervisor_state != 2)
        return;
    const int id = Selected();
    bool complete = endFrame && game.enemies.state.timelines[0].timer.current >= endFrame;
    if (id >= 0)
    {
        auto *boss = game.globals.boss_slots[0];
        if (boss && !initializedFamiliar)
        {
            if (setup.familiar)
                boss->summoned_familiars = setup.familiar;
            initializedFamiliar = true;
        }
        const bool spell = game.globals.spell_flags & 1;
        const int timer = boss && boss->timeout >= 0 ? boss->lifetime.current : -1;
        complete = seenBoss && !boss;
        if (sections[id].spell)
            complete |= seenSpell && !spell;
        else
            complete |= lastTimer > 0 && (spell || (timer >= 0 && timer < lastTimer));
        seenBoss |= boss != nullptr;
        seenSpell |= spell;
        if (timer >= 0)
            lastTimer = timer;
    }
    if (!complete || !setup.stop)
        return;
    if (setup.repeat)
        game.menus.context.supervisor_state = int(Scene::Restart);
    else
    {
        remaining = 600;
        choice = 1;
    }
}
bool Apply(GameApplication &app)
{
    auto &game = app.game;
    auto &s = app.session;
    auto &n = s.numbers;
    auto &program = game.program;
    auto &stage = game.background_script.program;
    if (game.globals.game_flags & 8)
        return false;
    initializedFamiliar = seenBoss = seenSpell = false;
    remaining = lastTimer = endFrame = 0;
    Route route{{const_cast<unsigned char *>(program.data()), program.size()},
                {reinterpret_cast<unsigned char *>(stage.header()), stage.bytes_size()},
                program};
    {
        if (program.size() != ScriptSizes[Stage()])
            return false;
        if (setup.target == Target::Chapter)
        {
            if (setup.section + 1 < Chapters[setup.stage])
            {
                Route next{{nullptr, 0}, {nullptr, 0}, program};
                next.THStageWarp(next.code, setup.stage + 1, setup.section + 2);
                endFrame = next.times[0];
            }
            route.THStageWarp(route.code, setup.stage + 1, setup.section + 1);
        }
        else if (Selected() >= 0)
            route.THPatch(route.code, Selected());
        bossStart = Selected() >= 0 && sections[Selected()].encounter == 2 && !setup.dialogue;
        bossName = route.bossIntro && bossStart;
        if (!route.code.valid || !route.background.valid)
            return false;
        if (route.interrupt)
            game.background.pending_interrupt = route.interrupt;
        for (unsigned i = 0; i < program.timeline_count(); ++i)
        {
            auto &vm = game.enemies.state.timelines[i];
            const int time = setup.target == Target::Frame ? setup.frame : (i < 4 ? route.times[i] : 0);
            vm.timer.set(time);
            if (i >= 4 || !route.offsets[i])
                continue;
            const unsigned offset = route.offsets[i];
            if (offset > program.size() - sizeof(EclTimelineInstruction))
                return false;
            vm.program = &program;
            vm.timeline = i;
            vm.difficulty = game.globals.difficulty;
            vm.instruction = reinterpret_cast<EclTimelineInstruction *>(route.code.data + offset);
        }
    }
    s.values.set_lives(setup.lives);
    s.values.set_bombs(setup.bombs);
    s.values.set_power(setup.power);
    n.score = n.display_score = setup.score;
    n.graze = setup.graze;
    n.points = setup.points;
    n.points_stage = setup.stagePoints;
    n.point_extends = 0;
    point_item_extend_threshold(n, setup.difficulty);
    while (n.points >= n.next_point_extend)
    {
        ++n.point_extends;
        point_item_extend_threshold(n, setup.difficulty);
    }
    n.gauge_copy = n.gauge = setup.gauge;
    n.point_value = setup.value;
    n.clock_time = setup.night;
    n.time_orbs = n.total_time_orbs = std::max(setup.time, route.requiredTime);
    s.rank.value = setup.rank;
    if (setup.lockRank)
        s.rank.minimum = s.rank.maximum = setup.rank;
    s.values.update_integrity();
    return true;
}
} // namespace Th08Ctr::Practice
