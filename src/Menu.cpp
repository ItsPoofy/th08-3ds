#include <touhou_ctr/PortraitBlend.hpp>
#include <touhou_ctr/Log.hpp>
#include "Menu.hpp"
#include "ScoreDisplay.hpp"
#include <bunbunmaru.hpp>
#include "Assets.hpp"
#include "Audio.hpp"
#include "Practice.hpp"
#include "Render.hpp"
#include "menu_backgrounds.hpp"
#include "menu_buttons.hpp"
#include "menu_font.hpp"
#include "ui_atlas.hpp"
#include <3ds.h>
#include <GameApplication.hpp>
#include <SpellCatalogData.hpp>
#include <algorithm>
#include <climits>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <touhou_ctr/ScreenBatch.hpp>
#include <touhou_ctr/TiledTexture.hpp>
#include <type_traits>
#include <vector>
#include <zlib.h>

namespace Th08Ctr::Menu {
namespace {
using Batch =
    TouhouCtr::ScreenBatch<TouhouCtr::BasicSpriteVertex<th08::Vec3, th08::Vec2>,
                           false>;
using TouhouCtr::Rgba;
using namespace Practice;
enum Page {
  Prompt,
  Main,
  PracticeMode,
  Custom,
  Resources,
  PracticeList,
  Options,
  Gameplay,
  Controls,
  Keys,
  Display,
  Sound,
  Content,
  Diagnostics,
};
Page page = Prompt;
bool customSelection, customExtra;
bool returnToPracticeShot, resumePracticeSetup;
int askFrames, selectionInput = -1;
bool yes;
enum class ListKind { Stages, Targets, Sections, Phases };
ListKind listKind;
char listLabels[64][52];
th08::GameApplication *app;
Assets *files;
Audio *mixer;
C3D_Tex buttonSheets[std::size(Buttons::pages)]{}, atlas{}, backgrounds[2]{},
    artPages[std::size(UiArt::pixels)]{};
bool replacement, ready, visible, extraUnlocked, spellsUnlocked, armed, fire,
    focus, dirty;
unsigned pressed, held, repeat, age, delay;
int cursor, first, touchDelay, mainRow, customRow;
int fps, frames;
u64 lastTime;
constexpr unsigned buttons[]{KEY_A, KEY_B, KEY_X,    KEY_Y,
                             KEY_L, KEY_R, KEY_START};
constexpr const char *keyNames[]{"A", "B", "X", "Y", "L", "R", "Start"};
constexpr const char *shots[]{"Border", "Magic",   "Scarlet", "Netherworld",
                              "Reimu",  "Yukari",  "Marisa",  "Alice",
                              "Sakuya", "Remilia", "Youmu",   "Yuyuko"};
constexpr const char *stages[]{"1", "2",  "3",  "4A",   "4B",
                               "5", "6A", "6B", "Extra"};
constexpr const char *difficulties[]{"Easy", "Normal", "Hard", "Lunatic",
                                     "Extra"};
constexpr const char *targets[]{"Stage start", "Chapter",  "Midboss",
                                "Boss",        "Nonspell", "Spell Card",
                                "Frame",       "Last Word"};
constexpr const char *titles[]{"",
                               "Imperishable Night",
                               "Practice Start",
                               "Custom Practice",
                               "Starting values",
                               "List",
                               "Option",
                               "Gameplay",
                               "Controls",
                               "Key Config",
                               "Display",
                               "Audio",
                               "Content",
                               "Diagnostics"};
constexpr const char *toggle[]{"Off", "On"};
constexpr const char *layouts[]{"Top", "Original"};
constexpr const char *quickInfo[]{"Sidebar", "Playfield", "Both", "None"};
constexpr const char *bars[]{"Modern", "OG"};
constexpr const char *keyLabels[]{"Shot", "Bomb", "Slow", "Pause", "Skip"};
struct Row {
  const char *label;
  char value[52];
  bool enabled;
};
Row rows[64];
int count;
struct Panel {
  Page page;
  int cursor, first, count;
  Row rows[64];
};
Panel previous{}, current{};
bool transitioning, remap;
unsigned titleTicks;
inline constexpr int MenuFrames = 18;
inline constexpr int PanelEntranceFrames = 26;
inline constexpr int PanelBackdropFrames = 15;
inline constexpr int PanelReturnStep = 2;

// Custom practice has a deferred confirmation; other title prompts continue
// to use their existing askFrames/yes path.
struct PracticeConfirmation {
  enum class Phase { Idle, Opening, ClosingCancel, ClosingAccept };
  enum class Completion { None, Cancelled, Accepted };
  Phase phase = Phase::Idle;
  int frame = 0;
  bool yes = false;
  float closingOpacity = 0;

  bool Active() const { return phase != Phase::Idle; }
  bool Closing() const {
    return phase == Phase::ClosingCancel || phase == Phase::ClosingAccept;
  }
  bool Ready() const { return phase == Phase::Opening && frame >= 4; }
  static float Progress(int frame) {
    const float t = std::clamp(float(frame) / MenuFrames, 0.f, 1.f);
    return t * t * (3 - 2 * t);
  }
  float Opacity() const {
    if (!Active())
      return 0;
    return Closing() ? closingOpacity * (1 - Progress(frame)) : Progress(frame);
  }
  void Open() {
    *this = {};
    phase = Phase::Opening;
  }
  void Close(bool accept) {
    if (!Ready())
      return;
    closingOpacity = Opacity();
    phase = accept ? Phase::ClosingAccept : Phase::ClosingCancel;
    frame = 0;
  }
  Completion Advance() {
    if (!Active())
      return Completion::None;
    frame = std::min(frame + 1, MenuFrames);
    if (!Closing() || frame < MenuFrames)
      return Completion::None;
    const auto completion = phase == Phase::ClosingAccept ?
        Completion::Accepted : Completion::Cancelled;
    *this = {};
    return completion;
  }
};
PracticeConfirmation practiceConfirmation;

inline float PanelBackdropOpacity(int frame) {
  const float t = std::clamp(float(frame) / PanelBackdropFrames, 0.f, 1.f);
  return t * t * (3 - 2 * t);
}
struct PanelEntrance {
  float remaining;
  float opacity;
};
inline PanelEntrance PanelMotion(int frame, int delay) {
  const float t = std::clamp(
      float(frame - delay) / (PanelEntranceFrames - delay), 0.f, 1.f);
  const float fade = std::max(0.f, 1 - 1.45f * t);
  return {(1 - t) * (1 - t) * (1 - t), 1 - fade * fade};
}
inline float SlideProgress(int frame) {
  const float t = std::clamp(float(frame) / MenuFrames, 0.f, 1.f);
  return 1 - (1 - t) * (1 - t);
}
static float TitleRowProgress(int frame, int index, int count) {
  constexpr int stagger = 6;
  const float delay = float(stagger * index) / std::max(1, count - 1);
  const float t =
      std::clamp((frame - delay) / (MenuFrames - stagger), 0.f, 1.f);
  return 1 - (1 - t) * (1 - t) * (1 - t);
}

struct History {
  int number;
  th08::u32 game, tries, captures, attempts;
  int best, practiceBest;
};
History records[10];
int recordCount, shotIndex;
int Wrap(int value, int length) { return (value % length + length) % length; }
void Save() {
  if (!dirty)
    return;
  auto &config = app->session.display_config;
  dirty = !files->Write("menu.cfg", reinterpret_cast<const u8 *>(&options),
                        sizeof options) ||
          !files->Write("th08.cfg", reinterpret_cast<const u8 *>(&config),
                        sizeof config);
}
void Open(Page next, int row = 0) {
  if (next != Custom)
    practiceConfirmation = {};
  if (page == Main)
    mainRow = cursor;
  if (page == Custom)
    customRow = cursor;
  transitioning = page != Prompt && next != Prompt && page != next && visible;
  if (next == PracticeMode || page == PracticeMode)
    transitioning = false;
  if (transitioning && current.page == page) {
    previous = current;
    previous.cursor = cursor;
  } else
    transitioning = false;
  delay = next == Prompt ? 0
          : next == Main && transitioning
              ? PanelEntranceFrames / PanelReturnStep
          : page == Main ? PanelEntranceFrames
                         : MenuFrames;
  remap = false;
  page = next;
  first = age = touchDelay = 0;
  cursor = row;
  armed = false;
  Save();
}
void Back() {
  switch (page) {
  case Main:
  case Prompt:
    break;
  case Options:
  case PracticeMode:
    Open(Main, mainRow);
    break;
  case Custom:
    // Leave the title callback before switching its underlying screen.
    customRow = cursor;
    returnToPracticeShot = resumePracticeSetup = true;
    break;
  case PracticeList:
  case Resources:
    Open(Custom, customRow);
    break;
  case Keys:
    Open(Controls, 2);
    break;
  default:
    Open(Options, page - Gameplay - (page > Keys));
    break;
  }
}
void ApplyAudio() {
  auto &c = app->session.display_config;
  c.music_volume = std::min(100, options.music);
  c.sound_volume = std::min(100, options.effects);
  mixer->Apply(c);
}
int PracticeSpell(int index) {
  if (setup.target == Target::LastWord)
    return 205 + index;
  constexpr int end[]{0, 13, 32, 54, 77, 100, 119, 147, 191, 205};
  for (int id = end[setup.stage]; id < end[setup.stage + 1]; ++id)
    if (UiArt::spellLevel[id] == setup.difficulty && !index--)
      return id;
  return -1;
}

unsigned PracticeMask(int character, int difficulty) {
  const auto &ctx = app->title.context;
  if (difficulty == 4)
    return ctx.IsExtraUnlockedForCharacter(character) ? 1u << 8 : 0;
  unsigned mask = ctx.clears[character].with_retries[difficulty];
  if (mask & 128)
    mask |= 24;
  return (mask & 255) ? mask & 255 : 1;
}

bool KnownSpell(int id) {
  if (id < 0 || id >= 222)
    return false;
  const auto &record = app->session.records[id];
  return record.game.attempts[12] || record.practice.attempts[12] ||
         (id >= 205 && app->title.context.IsLastWordSpellCardAttempted(id));
}

bool SpellTarget(Target target) {
  return target == Target::Spell || target == Target::LastWord;
}

bool SpellPracticeAvailable() {
  return spellsUnlocked &&
         app->title.context.IsSpellPracticeUnlockedForCharacter(setup.character);
}

bool SectionAvailable(int index) {
  if (SpellTarget(setup.target))
    return KnownSpell(PracticeSpell(index));
  if (setup.target != Target::Midboss && setup.target != Target::Boss)
    return true;
  const int spell = SectionSpellIndex(index);
  return spell < 0 || KnownSpell(PracticeSpell(spell));
}

bool PracticeAllowed() {
  if (!(PracticeMask(setup.character, setup.difficulty) & (1u << setup.stage)))
    return false;
  if (!SpellTarget(setup.target))
    return setup.target == Target::Start || setup.target == Target::Frame ||
           (Count() > 0 && SectionAvailable(setup.section));
  return SpellPracticeAvailable() && KnownSpell(PracticeSpell(setup.section));
}

// Numeric values are the original title controller's action protocol.
enum class TitleAction : int {
  None = -1, Start = 0, Extra = 1, SpellPractice = 2, Practice = 3,
  Replay = 4, Records = 5, Music = 6
};

TitleAction Build(int direction = 0, bool accept = false) {
  count = 0;
  TitleAction action = TitleAction::None;
  auto &configuration = app->session.display_config;
  auto &settings = options;
  auto &practice = setup;
  auto row = [&](const char *name, bool enabled = true) {
    rows[count] = {name, {}, enabled};
    return count++ == cursor && enabled;
  };
  auto option = [&](const char *label, auto &value, int maximum,
                    const char *const *names = nullptr, int minimum = 0,
                    int step = 1) {
    const bool topOnly = page == Display && (names == quickInfo || names == bars);
    const bool enabled = !topOnly || options.layout == 0;
    bool changed = row(label, enabled) && (direction || accept);
    if (changed) {
      int speed = 1;
      if (maximum > 100) {
        if (held & KEY_L)
          speed = 100;
        else if ((held & KEY_X) && page == Resources)
          speed = 1000;
        else if (held & KEY_R)
          speed = 10;
      }
      long long next =
          int(value) + (direction ? direction : 1) * step * 1LL * speed;
      if (next < minimum)
        next = maximum;
      else if (next > maximum)
        next = minimum;
      value = static_cast<std::decay_t<decltype(value)>>(next);
      if (page >= Gameplay)
        dirty = true;
    }
    auto &text = rows[count - 1].value;
    if (names)
      std::snprintf(text, sizeof text, "%s",
                    names[std::clamp(int(value), minimum, maximum)]);
    else
      std::snprintf(text, sizeof text, "%d", int(value));
    return changed;
  };
  const Page original = page;
  switch (page) {
  case Prompt:
    return TitleAction::None;
  case Main:
    if (row("Start") && accept)
      action = TitleAction::Start;
    if (row("Extra Start", extraUnlocked) && accept)
      action = TitleAction::Extra;
    if (row("Practice Start") && accept)
      Open(PracticeMode);
    if (row("Replay") && accept)
      action = TitleAction::Replay;
    if (row("Score") && accept)
      action = TitleAction::Records;
    if (row("Music Room") && accept)
      action = TitleAction::Music;
    if (row("Option") && accept)
      Open(Options);
    if (action != TitleAction::None)
      customSelection = false;
    return action;
  case PracticeMode:
    if (row("Regular Practice") && accept) {
      customSelection = false;
      customExtra = false;
      action = TitleAction::Practice;
    }
    if (row("Custom Practice") && accept) {
      customSelection = true;
      customExtra = false;
      resumePracticeSetup = false;
      customRow = 0;
      action = TitleAction::Practice;
    }
    // The original spell-practice route records attempts and captures.
    // Custom practice is deliberately non-persistent and is not a substitute.
    if (row("Spell Practice / Last Word", spellsUnlocked) && accept) {
      customSelection = false;
      customExtra = false;
      action = TitleAction::SpellPractice;
    }
    return action;
  case Custom:
    if (accept && (cursor < 2 || (cursor == 2 && practice.target != Target::Start &&
                                  practice.target != Target::Frame && Count()) ||
                   (cursor == 3 && practice.target != Target::Start &&
                    practice.target != Target::Frame && Count() && Phases() > 1))) {
      listKind = cursor == 0 ? ListKind::Stages :
                 cursor == 1 ? ListKind::Targets :
                 cursor == 2 ? ListKind::Sections : ListKind::Phases;
      const int selected = cursor == 0 ? (customExtra ? 0 : practice.stage) :
                           cursor == 1 ? int(practice.target) :
                           cursor == 2 ? practice.section : practice.phase;
      Open(PracticeList, selected);
      return TitleAction::None;
    }
    if (row("Stage") && direction) {
      const unsigned mask = PracticeMask(practice.character, practice.difficulty);
      for (int i = 0; i < 9; ++i) {
        practice.stage = Wrap(practice.stage + direction, 9);
        if (mask & (1u << practice.stage))
          break;
      }
      practice.section = practice.phase = 0;
    }
    std::snprintf(rows[count - 1].value, 52, "%s", stages[practice.stage]);
    if (row("Start at") && direction) {
      do {
        practice.target = Target(Wrap(int(practice.target) + direction, int(Target::LastWord) + 1));
      } while (SpellTarget(practice.target) &&
               !SpellPracticeAvailable());
      practice.section = practice.phase = 0;
    }
    std::snprintf(rows[count - 1].value, 52, "%s", targets[int(practice.target)]);
    if (practice.target == Target::Frame)
      option("Frame", practice.frame, 65535);
    else if (practice.target != Target::Start) {
      const int available = Count();
      if (available && option("Section", practice.section, available - 1)) {
        practice.phase = 0;
        for (int i = 0; i < available && !SectionAvailable(practice.section); ++i)
          practice.section = Wrap(practice.section + direction, available);
      }
      if (!available)
        row("Section", false);
      auto &label = rows[count - 1].value;
      if (practice.target == Target::Chapter)
        std::snprintf(label, sizeof label, "%d", practice.section + 1);
      else if (practice.target == Target::LastWord || practice.target == Target::Spell)
        std::snprintf(label, sizeof label, "No. %03d",
                      PracticeSpell(practice.section) + 1);
      else
        std::snprintf(label, sizeof label, "%s", SectionName());
      if (available && Phases() > 1) {
        option("Phase", practice.phase, Phases() - 1);
        std::snprintf(rows[count - 1].value, 52, "%d", practice.phase + 1);
      }
    }
    option("Dialogue", practice.dialogue, 1, toggle);
    if (row("Starting values") && accept)
      Open(Resources);
    if (row("Start custom run", PracticeAllowed()) && accept)
      practiceConfirmation.Open();
    return TitleAction::None;
  case PracticeList: {
    const int length = listKind == ListKind::Stages ? (customExtra ? 1 : 8) :
                       listKind == ListKind::Targets ? 8 :
                       listKind == ListKind::Phases ? Phases() : Count();
    for (int i = 0; i < std::min(64, length); ++i) {
      if (listKind == ListKind::Stages)
        std::snprintf(listLabels[i], 52, "Stage %s",
                      stages[customExtra ? 8 : i]);
      else if (listKind == ListKind::Targets)
        std::snprintf(listLabels[i], 52, "%s", targets[i]);
      else if (listKind == ListKind::Phases)
        std::snprintf(listLabels[i], 52, "Phase %d", i + 1);
      else if (practice.target == Target::Chapter)
        std::snprintf(listLabels[i], 52, "Chapter %d", i + 1);
      else if (practice.target == Target::Spell || practice.target == Target::LastWord)
        std::snprintf(listLabels[i], 52, "%03d", PracticeSpell(i) + 1);
      else {
        const int saved = practice.section;
        practice.section = i;
        std::snprintf(listLabels[i], 52, "%s", SectionName());
        practice.section = saved;
      }
      bool enabled = true;
      if (listKind == ListKind::Stages)
        enabled = PracticeMask(practice.character, practice.difficulty) & (1u << (customExtra ? 8 : i));
      else if (listKind == ListKind::Targets && SpellTarget(Target(i)))
        enabled = SpellPracticeAvailable();
      else if (listKind == ListKind::Sections)
        enabled = SectionAvailable(i);
      row(listLabels[i], enabled);
    }
    if (accept && cursor < count && rows[cursor].enabled) {
      if (listKind == ListKind::Stages)
        practice.stage = customExtra ? 8 : cursor;
      if (listKind == ListKind::Targets)
        practice.target = Target(cursor);
      if (listKind == ListKind::Phases) {
        practice.phase = cursor;
      } else {
        practice.section = listKind == ListKind::Sections ? cursor : 0;
        practice.phase = 0;
      }
      Back();
    }
    return TitleAction::None;
  }
  case Resources:
    option("Repeat", practice.repeat, 1, toggle);
    option("Stop after section", practice.stop, 1, toggle);
    option("Lives", practice.lives, 8);
    option("Bombs", practice.bombs, 8);
    option("Power", practice.power, 128);
    option("Gauge", practice.gauge, 10000, nullptr, -10000);
    option("Rank", practice.rank, 16, nullptr, 8);
    option("Lock rank", practice.lockRank, 1, toggle);
    option("Score x10", practice.score, 999999999);
    option("Graze", practice.graze, INT_MAX);
    option("Point items", practice.points, 9999);
    option("Stage points", practice.stagePoints, 9999);
    option("Time orbs", practice.time, INT_MAX);
    option("Point value", practice.value, 9999990, nullptr, 0, 10);
    option("Familiars", practice.familiar, 2000);
    option("Night", practice.night, 11);
    std::snprintf(rows[count - 1].value, 52, "%02d:%02d",
                  (11 + practice.night / 2) % 12, (practice.night % 2) * 30);
    if (row("Reset values") && accept) {
      Setup defaults;
      defaults.stage = practice.stage;
      defaults.character = practice.character;
      defaults.difficulty = practice.difficulty;
      defaults.target = practice.target;
      defaults.section = practice.section;
      defaults.phase = practice.phase;
      defaults.frame = practice.frame;
      defaults.dialogue = practice.dialogue;
      setup = defaults;
    }
    break;
  case Options:
    for (Page next : {Gameplay, Controls, Display, Sound, Content, Diagnostics})
      if (row(titles[next]) && accept)
        Open(next);
    if (row("Check for Updates") && accept)
      Bunbunmaru::Check();
    break;
  case Content: {
    const char *languages[]{"English", "Japanese"};
    const char *sprites[]{"OG", "New"};
    option("Language", settings.japanese, 1, languages);
    if (replacement)
      option("Player Sprites", settings.newSprites, 1, sprites);
    else {
      row("Player Sprites", false);
      std::strcpy(rows[count - 1].value, "OG");
    }
    if (row("Reset Defaults") && accept) {
      options = Settings{};
      options.categories = TouhouCtr::Log::DefaultCategories;
      configuration.lives = 2;
      configuration.slow_mode = 0;
      configuration.sounds = 1;
      ApplyAudio();
      TouhouCtr::Log::SetCategories(options.categories);
      TouhouCtr::Profiler::SetEnabled(TouhouCtr::Log::ProfilerRequested());
      dirty = true;
    }
    break;
  }
  case Gameplay:
    // TH08 opens the last two life counts at 30 and 60 plays.
    option("Player", configuration.lives,
           4 + (app->title.context.play.counts[6].total >= 30) +
               (app->title.context.play.counts[6].total >= 60));
    std::snprintf(rows[0].value, 52, "%d", configuration.lives + 1);
    option("SlowMode", configuration.slow_mode, 1, toggle);
    option("Catch Up", settings.catchUp, 1, toggle);
    option("Gameplay Bug Fixes", settings.gameplayBugFixes, 1, toggle);
    break;
  case Controls:
    option("Toggle Fire", settings.fire, 1, toggle);
    option("Toggle Focus", settings.focus, 1, toggle);
    if (row("Key Config") && accept)
      Open(Keys);
    break;
  case Keys:
    for (int i = 0; i < 5; ++i) {
      if (row(keyLabels[i]) && accept)
        remap = true;
      std::snprintf(rows[i].value, sizeof rows[i].value, "%s",
                    remap && cursor == i ? "Press Key" : keyNames[settings.keys[i]]);
    }
    break;
  case Display:
    option("Screen Mode", settings.layout, 1, layouts);
    option("Quick Info", settings.info, 3, quickInfo);
    option("Boss Bar", settings.boss, 1, bars);
    option("FPS Counter", settings.fps, 1, toggle);
    option("Rank Display", settings.rank, 1, toggle);
    break;
  case Sound:
    option("BGM", settings.music, settings.boost ? 200 : 100, nullptr, 0, 10);
    option("SFX", settings.effects, settings.boost ? 200 : 100, nullptr, 0, 10);
    std::snprintf(rows[0].value, sizeof rows[0].value, "%d%%", settings.music);
    std::snprintf(rows[1].value, sizeof rows[1].value, "%d%%", settings.effects);
    option("Sound Effect", configuration.sounds, 1, toggle);
    if (option("Allow 200%", settings.boost, 1, toggle) && !settings.boost) {
      settings.music = std::min(settings.music, 100);
      settings.effects = std::min(settings.effects, 100);
    }
    if (direction || accept)
      ApplyAudio();
    break;
  case Diagnostics:
    if (option("Performance", settings.performance, 1, toggle))
      TouhouCtr::Profiler::SetEnabled(settings.performance ||
                                      TouhouCtr::Log::ProfilerRequested());
    for (int i = 0; i < 12; ++i) {
      int value = (settings.categories >> i) & 1;
      if (option(TouhouCtr::Log::CategoryNames[i], value, 1, toggle)) {
        settings.categories ^= 1 << i;
        TouhouCtr::Log::SetCategories(settings.categories);
      }
    }
    break;
  }
  if (original == page && page < Options && row("Back") && accept)
    Back();
  return action;
}

constexpr int PracticeRows = 8;
constexpr int PracticeCardTop = 46;
constexpr int PracticeCardSpacing = 49;

bool PracticePanel(Page view) {
  return view >= Custom && view <= PracticeList;
}

int RowY(Page page) {
  if (page == PracticeMode)
    return PracticeCardTop;
  if (page >= Custom && page <= PracticeList)
    return 38;
  return page == Main ? 14 : page == Options ? 40 : page == Keys ? 36 : 40;
}
int Spacing(Page page) {
  if (page == PracticeMode)
    return PracticeCardSpacing;
  if (page >= Custom && page <= PracticeList)
    return 23;
  return page == Main ? 26
         : page == Options ? 24
         : page == Keys || page == Diagnostics || page == Resources ||
                 page == PracticeList || page == Custom
             ? 24
             : 27;
}
int Capacity(Page) {
  return PracticeRows;
}

int PracticeFirst(int selected, int rowCount) {
  return std::clamp(selected - PracticeRows / 2, 0,
                    std::max(0, rowCount - PracticeRows));
}

int PracticeRowTop(Page view, int index, int start, int rowCount,
                   const Row &row) {
  const bool final = view == Custom &&
                     std::strcmp(row.label, "Start custom run") == 0;
  return RowY(view) + (final ? std::min(rowCount - 1, PracticeRows) :
                                index - start) * Spacing(view) +
         (final ? 6 : 0);
}

void FocusPracticeRow() {
  if (!PracticePanel(page) || !count)
    return;
  cursor = std::clamp(cursor, 0, count - 1);
  for (int index = 0; index < count && !rows[cursor].enabled; ++index)
    cursor = Wrap(cursor + 1, count);
  first = PracticeFirst(cursor, count);
}

constexpr u32 white = 0xffffffff, lavender = Rgba(189, 190, 255, 255),
              green = Rgba(153, 255, 192, 255);
C3D_Tex *ArtPage(unsigned);
C3D_Tex *BackgroundSheet(unsigned index);
C3D_Tex *ButtonSheet(unsigned index);
#include "MenuLayers.inc"

unsigned artIdleFrames[std::size(artPages)]{};
bool artAllocationFailed = false;

bool titleArtPrepared = false;

unsigned buttonAge[std::size(buttonSheets)]{};

C3D_Tex *ButtonSheet(unsigned index) {
  auto &sheet = buttonSheets[index];
  buttonAge[index] = 0;
  if (sheet.data)
    return &sheet;
  while (!C3D_TexInit(&sheet, 1024, 256, GPU_RGBA8)) {
    if (!ReleaseIdleArtPage()) {
      artAllocationFailed = true;
      return nullptr;
    }
  }
  const auto &page = Buttons::pages[index];
  uLongf bytes = sheet.size;
  if (uncompress(static_cast<Bytef *>(sheet.data), &bytes, page.data, page.size) != Z_OK ||
      bytes != sheet.size) {
    C3D_TexDelete(&sheet);
    sheet = {};
    artAllocationFailed = true;
    return nullptr;
  }
  C3D_TexFlush(&sheet);
  C3D_TexSetFilter(&sheet, GPU_LINEAR, GPU_LINEAR);
  return &sheet;
}

bool LoadArtPage(unsigned i, bool required) {
  auto &tex=artPages[i];
  if(tex.data) return true;
  const auto &pageData=UiArt::pixels[i];
  uLongf bytes=UiArt::pageSize * UiArt::pageSize * sizeof(u16);
  while (!C3D_TexInit(&tex, UiArt::pageSize, UiArt::pageSize, GPU_RGBA4)) {
    if (!required)
      return false;
    if (ReleaseIdleArtPage())
      continue;
    TouhouCtr::Log::Error("UI page %u allocation failed, linear free %lu KiB", i,
                          static_cast<unsigned long>(linearSpaceFree() / 1024));
    return false;
  }
  if(uncompress(static_cast<Bytef *>(tex.data), &bytes, pageData.data, pageData.size)!=Z_OK ||
     bytes!=UiArt::pageSize * UiArt::pageSize * sizeof(u16)) {
    C3D_TexDelete(&tex);tex={};return false;
  }
  C3D_TexFlush(&tex);
  C3D_TexSetFilter(&tex,GPU_LINEAR,GPU_LINEAR);
  return true;
}

void PreloadSelectionArt() {
  // A cache miss can be serviced on demand. Never evict visible art for a preload.
  for (unsigned page : UiArt::selectionPages) {
    if (artPages[page].data)
      continue;
    if (!LoadArtPage(page, false))
      break;
    artIdleFrames[page] = 1;
  }
  titleArtPrepared = true;
}

C3D_Tex *ArtPage(unsigned i) {
  if(i>=std::size(artPages) || !LoadArtPage(i, true)) {
    artAllocationFailed=true;
    return nullptr;
  }
  artIdleFrames[i]=0;
  return &artPages[i];
}
#include "BossBar.inc"
#include "MenuArt.inc"

#include "MusicScreen.inc"
void Text(float x, float y, const char *value, float scale, u32 color = white,
          int align = 0, float limit = 310) {
  char16_t buffer[96];
  std::fill_n(buffer, 96, 65535);
  const char16_t *glyphs = nullptr;
  if (options.japanese && page < Options) {
    auto it = std::lower_bound(std::begin(labels), std::end(labels), value,
                               [](const auto &a, const char *b) {
                                 return std::strcmp(a.text, b) < 0;
                               });
    if (it != std::end(labels) && std::strcmp(it->text, value) == 0)
      glyphs = it->glyphs;
  }
  if (!glyphs && (!drawingPanel || (page >= Custom && page <= PracticeList))) {
    const float size = std::round(scale * 21);
    AsciiText(x, y + std::round(scale * 10.5f), value, size, color, align,
              limit);
    return;
  }
  if (!glyphs) {
    for (int i = 0; value[i] && i < 95; ++i)
      buffer[i] = std::clamp(int(value[i]) - 32, 0, 94);
    glyphs = buffer;
  }
  float width = 0;
  for (auto *g = glyphs; *g != 65535; ++g)
    width += widths[*g] * scale;
  const float horizontal = width > limit ? scale * limit / width : scale;
  x -= align * .5f * std::min(width, limit);
  for (; *glyphs != 65535; ++glyphs) {
    int index = *glyphs;
    float u = (index % 32) / 32.f, v = 1 - (index / 32) / 16.f;
    const Tex3DS_SubTexture sub{32, 32, u, v, u + 1 / 32.f, v - 1 / 16.f};
    if (index)
      Screen::Image({&atlas, &sub}, x, y - 5 * scale, color, horizontal, scale);
    x += widths[index] * horizontal;
  }
}
// Match the active practice typeface's natural width, including localized text.
float PracticeValueWidth(const char *value) {
  if (options.japanese) {
    const auto it = std::lower_bound(std::begin(labels), std::end(labels), value,
        [](const auto &label, const char *key) { return std::strcmp(label.text, key) < 0; });
    if (it != std::end(labels) && !std::strcmp(it->text, value)) {
      float width = 0;
      for (const auto *glyph = it->glyphs; *glyph != 65535; ++glyph)
        width += widths[*glyph] * setupButtonSize;
      return width;
    }
  }
  float units = 0;
  for (const auto *character = value; *character; ++character)
    units += GlyphAdvance(static_cast<unsigned char>(*character));
  return units * std::max(captionSize, std::round(setupButtonSize * 21)) / 16;
}

#include "PauseScreen.inc"
#include "Records.inc"
#include "ReplayScreen.inc"
#include "Results.inc"
#include "Selection.inc"
bool DrawButton(const char *name, float x, float y, float heightScale,
                int alpha, int align, float limit, int shade = 255,
                int inset = 8, int top = 6) {
  const auto end = std::end(Buttons::labels);
  const auto *label = std::lower_bound(std::begin(Buttons::labels), end, name,
                                       [](const auto &item, const char *key) {
                                         return std::strcmp(item.text, key) < 0;
                                       });
  if (label == end || std::strcmp(label->text, name))
    return false;
  constexpr int pad = 12;
  const int width = label->w - 2 * pad;
  const float sx =
      std::min(heightScale, limit / std::max(1, width - 2 * inset));
  const float origin = align == 1   ? width * .5f
                       : align == 2 ? width - inset
                                    : inset;
  const Tex3DS_SubTexture sub{u16(label->w),
                              56,
                              label->x / 1024.f,
                              1 - label->y / 256.f,
                              (label->x + label->w) / 1024.f,
                              1 - (label->y + 56) / 256.f};
  auto *sheet = ButtonSheet(label->page);
  if (!sheet)
    return false;
  Screen::Image({sheet, &sub}, x - (origin + pad) * sx,
                y - (top + pad) * heightScale, Rgba(shade, shade, shade, alpha),
                sx, heightScale);
  return true;
}

void DrawTitleButtons(const Panel &panel, int slide, unsigned opacity,
                      int elapsed) {
  constexpr int left[]{9, 11, 10, 9, 10, 9, 14};
  const int count = std::min(panel.count, int(std::size(left)));
  for (int i = 0; i < count; ++i) {
    const auto &row = panel.rows[i];
    const float progress = TitleRowProgress(elapsed, i, count);
    const int x = 24 + slide - int(225 * (1 - progress));
    const int y = RowY(Main) + i * Spacing(Main);
    const bool selected = row.enabled && panel.cursor == i;
    DrawButton(i == 4 ? "Result" : row.label, x, y, 1,
               int(opacity * progress * (selected ? 1.f : 8.f / 15)), 0, 320,
               row.enabled ? 255 : 64, left[i], i == 6 ? 7 : 6);
  }
}

static void PanelLabel(Page view, int x, int y, const char *value, float scale,
                       unsigned alpha, int align, int limit) {
  if (view >= Options &&
      DrawButton(std::strcmp(value, "Option") == 0 ? "SettingsOption" :
                 std::strcmp(value, "Start") == 0 ? "SettingsStart" : value,
                 x, y, scale / buttonSize, alpha, align, limit))
    return;
  Text(x, y, value, scale, Rgba(255, 255, 255, alpha), align, limit);
}

static void DrawPanel(Render &renderer, const Panel &panel, int slide,
                      unsigned opacity, int elapsed, int panelY = 0) {
  if (!opacity)
    return;
  if (panel.page == Main) {
    DrawTitleButtons(panel, slide, opacity, elapsed);
    Bunbunmaru::DrawVersion(slide, opacity);
    return;
  }
  if (panel.page == PracticeMode) {
    const int variant = options.japanese ? 2 : 0;
    Tile(options.japanese ? Art::pick_jpPracticePrompt
                          : Art::pick_practicePrompt,
         160 + slide, 1 + panelY, .75f, opacity, true);
    for (int i = 0; i < 2; ++i)
      Tile(Art::pick_modeCardList[variant + i], 160 + slide,
           RowY(PracticeMode) + Spacing(PracticeMode) * i + panelY, 1,
           panel.cursor == i ? opacity : opacity * 63 / 100, true);
    const int y = RowY(PracticeMode) + 2 * Spacing(PracticeMode) + panelY;
    const auto &spell = panel.rows[2];
    const bool selected = panel.cursor == 2 && spell.enabled;
    const auto alpha = spell.enabled ? (selected ? opacity : opacity * 63 / 100)
                                    : opacity / 3;
    // Use the existing menu font and colors rather than adding another atlas.
    Screen::Solid(20 + slide, y, 0, 280, 44, Rgba(21, 10, 37, alpha * 3 / 4));
    Screen::Solid(20 + slide, y, 0, 280, 1, Rgba(226, 152, 175, alpha));
    Screen::Solid(20 + slide, y + 43, 0, 280, 1, Rgba(226, 152, 175, alpha));
    Text(160 + slide, y + 10, spell.label, compactButtonSize,
         selected ? Rgba(255, 235, 151, alpha) : Rgba(255, 250, 255, alpha), 1, 260);
    return;
  }
  const auto view = panel.page;
  const int cursor = panel.cursor, first = panel.first;
  // Same padded label coordinates as TH06's CtrPresentation.
  const int count = std::min<int>(panel.count, first + Capacity(view));
  const int start = RowY(view), spacing = Spacing(view);
  const bool practicePanel = view >= Custom && view <= PracticeList;
  if (practicePanel) {
    const char *heading =
        view != PracticeList                         ? titles[view]
        : listKind == ListKind::Stages               ? "Stage"
        : listKind == ListKind::Targets              ? "Start at"
        : listKind == ListKind::Phases               ? "Phase"
        : Practice::setup.target == Target::LastWord ? "Last Word"
        : Practice::setup.target == Target::Spell    ? "Spell Card"
                                                     : "Section";
    Text(160 + slide, 6 + panelY, heading, 20.f / 21,
         Rgba(255, 255, 255, opacity), 1, 294);
    Screen::Solid(28 + slide, 31 + panelY, 0, 264, 1,
                  Rgba(226, 152, 175, opacity * 140 / 255));
  } else if (view != Main) {
    PanelLabel(view, 160 + slide, 6 + panelY, titles[view], buttonSize, opacity,
               1, 300);
  }
  for (int i = first; i < count; ++i) {
    const bool disabled = !panel.rows[i].enabled;
    const bool selected = cursor == i && !disabled;
    if (practicePanel) {
      const auto &item = panel.rows[i];
      const bool final = std::strcmp(item.label, "Start custom run") == 0;
      const int y = PracticeRowTop(view, i, first, panel.count, item) -
                    int(selected) + panelY;
      const auto color = disabled ? Rgba(255, 250, 255, opacity / 3)
                                  : selected ? Rgba(255, 235, 151, opacity)
                                  : Rgba(255, 250, 255, opacity * 3 / 4);
      if (final)
        Screen::Solid(28 + slide, y - 4, 0, 264, 1,
                      Rgba(226, 152, 175, opacity * 140 / 255));
      const float valueWidth = item.value[0] ?
          std::min(PracticeValueWidth(item.value),
                   std::strlen(item.value) > 12 ? 196.f : 150.f) : 0;
      Text((final ? 160 : 26) + slide, y + 1, item.label, setupButtonSize,
           color, final ? 1 : 0, valueWidth ? 300 - 26 - valueWidth - 12 : 280);
      if (item.value[0])
        Text(300 + slide, y + 1, item.value, setupButtonSize, color, 2, valueWidth);
      if (view == PracticeList && listKind == ListKind::Sections &&
          (Practice::setup.target == Target::Spell ||
           Practice::setup.target == Target::LastWord)) {
        const int spell = PracticeSpell(i);
        if (KnownSpell(spell))
          Tile(SpellTitle(spell), 177 + slide, y, .77f,
               selected ? opacity : opacity * 3 / 4, true);
      }
      continue;
    }
    const unsigned alpha = disabled ? opacity / 4 : selected ? opacity : opacity * 8 / 15;
    const int offset = selected ? -2 : 0;
    const int y = start + (i - first) * spacing + offset + panelY;
    const int rowX = slide;
    const int x = 22;
    // TH06 draws at 315 - tile width - 5, including both 5px gutters.
    const int right = 305 + rowX + offset;
    const auto &row = panel.rows[i];
    const float scale = spacing == 24 ? compactButtonSize : buttonSize;
    if (view == Options && !std::strcmp(row.label, "Check for Updates"))
      Bunbunmaru::DrawLabel(x + rowX + offset, y, selected, alpha);
    else
      PanelLabel(view, x + rowX + offset, y, row.label, scale, alpha, 0,
                 row.value[0] ? 165 : 280);
    if (row.value[0])
      PanelLabel(view, view == Keys ? 196 + rowX + offset : right, y, row.value,
                 scale, alpha, view == Keys ? 0 : 2,
                 130);
  }
  if (first > 0 || count < int(panel.count)) {
    const u32 color = TouhouCtr::Rgba(255, 255, 255, opacity);
    const int last = start + (count - 1 - first) * spacing + panelY;
    if (first > 0)
      Cursor(304 + slide, start - 7 + panelY, 1, color >> 24);
    if (count < int(panel.count))
      Cursor(304 + slide, last + 25, 3, color >> 24);
  }
}

void PresentMenu(Render &renderer) {
  if (page == Prompt) {
    const int pulse = 189 + int(65 * std::sin(titleTicks * .055f));
    DrawButton(options.japanese ? "promptJa" : "promptEn", 160, 113, 1, pulse,
               1, 302);
    return;
  }
  current = {page, cursor, first, count, {}};
  std::copy_n(rows, count, current.rows);
  if (transitioning && (page == Main || previous.page == Main)) {
    const bool returning = page == Main;
    const int settingsFrame =
        returning
            ? std::max(0, PanelEntranceFrames - PanelReturnStep * int(age + 1))
            : int(age);
    const float titleAlpha = 1 - PanelBackdropOpacity(settingsFrame);
    const auto motion = PanelMotion(settingsFrame, 5);
    DrawPanel(renderer, returning ? current : previous, 0,
              unsigned(255 * titleAlpha), MenuFrames);
    DrawPanel(renderer, returning ? previous : current, 0,
              unsigned(255 * motion.opacity), MenuFrames,
              int(20 * motion.remaining));
    return;
  }
  if (transitioning) {
    const float t = float(age) / MenuFrames;
    const float progress = PracticePanel(page) && PracticePanel(previous.page)
                               ? SlideProgress(age) : t * t * (3 - 2 * t);
    const int distance = current.page < previous.page ? 320 : -320;
    const int slide = int(distance * progress);
    DrawPanel(renderer, previous, slide, unsigned(255 * (1 - progress)),
              MenuFrames);
    DrawPanel(renderer, current, slide - distance, unsigned(255 * progress),
              MenuFrames);
    return;
  }
  const int entrance = page == Main && delay == MenuFrames
                           ? std::min(int(age + 1), MenuFrames)
                           : MenuFrames;
  DrawPanel(renderer, current, 0, 255, entrance);
}

unsigned backgroundAge[2]{};

C3D_Tex *BackgroundSheet(unsigned index) {
  auto &sheet = backgrounds[index];
  backgroundAge[index] = 0;
  if (sheet.data)
    return &sheet;
  while (!C3D_TexInit(&sheet, 1024, 256, GPU_RGBA8)) {
    if (!ReleaseIdleArtPage()) {
      artAllocationFailed = true;
      return nullptr;
    }
  }
  // Each pair occupies 240 rows aligned to 8-row PICA tiles.
  const auto *source = backgroundPixels + index * 240 * 1024;
  std::memcpy(sheet.data, source, sheet.size);
  C3D_TexFlush(&sheet);
  C3D_TexSetFilter(&sheet, GPU_NEAREST, GPU_NEAREST);
  return &sheet;
}

void Background(int index) {
  if (!app)
    return;
  const bool selection = visible && (page == PracticeMode || page == Custom ||
                                     page == Resources || page == PracticeList);
  if (index < 0)
    index = selection ? 1 : 0;
  const int x = index % 2 * 320;
  const Tex3DS_SubTexture sub{320, 240, x / 1024.f, 1.f,
                              (x + 320) / 1024.f, 1.f - 240.f / 256};
  if (auto *sheet = BackgroundSheet(index / 2))
    Screen::Image({sheet, &sub}, 0, 0, white, 1, 1);
}
} // namespace
float TimerCenterY() {
  return BossBar::TimerCenterY();
}

void DrawModernTitle() {
  auto &state = app->game.globals;
  auto &title = state.spell_vms[7];
  if (!title.loadedSprite || app->game.display.clear_frames)
    return;
  const float zoom = title.scale.y;
  const float base = FieldLayout() ? 1.15f : 1.f;
  const float height = title.loadedSprite->heightPx * base;
  const float right = 416 + title.pos.x - 256;
  const float center = 344 + (title.pos.y - 312) * (344 - (16 + height * .5f)) / (312 - 40);
  const float top = center - height * zoom * .5f;
  auto &renderer = app->renderer;
  auto band = state.spell_vms[11];
  if (band.loadedSprite) {
    band.anchor = 3;
    band.pos = {right - band.loadedSprite->widthPx * zoom,
                top + (height + 1 - 25) * zoom, title.pos.z};
    band.scale = {zoom, zoom};
    band.color1 = title.color1;
    renderer.draw_no_rotation(band);
  }
  auto sprite = *title.loadedSprite;
  const float width = std::clamp(state.spell_enemy_name_width - 16, 1.f, sprite.widthPx);
  sprite.widthPx = width;
  sprite.uvStart.x = sprite.uvEnd.x - width * sprite.scaleFactor.x / sprite.width;
  const float sx = std::min(base * zoom, 384.f / width);
  auto label = title;
  label.loadedSprite = &sprite;
  label.spriteSize.x = width;
  label.anchor = 3;
  label.pos = {right - width * sx, top, title.pos.z};
  label.scale = {sx, base * zoom};
  renderer.draw_no_rotation(label);
}

// text.anm scripts 5-8 all reference sprite 5. Keep the animation and
// panel positioning in SpellPresentation, replacing only its text strip.
bool DrawSpellName(th08::AnmVm &vm, unsigned number, float &width) {
  if (!vm.loadedSprite || number >= std::size(UiArt::spellList))
    return false;
  const auto &sprite = *vm.loadedSprite;
  auto *record = app->textures.get(sprite.texture);
  const auto title = SpellTitle(number);
  auto *page = ArtPage(title.page);
  if (!record || !page)
    return false;
  auto &image = record->image;
  const int x = int(sprite.startPixelInclusive.x);
  const int y = int(sprite.startPixelInclusive.y);
  const int w = int(sprite.endPixelInclusive.x) - x;
  const int h = int(sprite.endPixelInclusive.y) - y;
  const unsigned bytes = th08::TexturePixels::describe(image.format).bytes;
  if (!bytes || x < 0 || y < 0 || w <= 0 || h <= 0 ||
      unsigned(x + w) > image.width || unsigned(y + h) > image.height)
    return false;
  const auto *pixels = static_cast<const u16 *>(page->data);
  const int length = std::min(w, int(title.w * sprite.scaleFactor.x));
  std::vector<u16> line(w);
  for (int row = 0; row < h; ++row) {
    const int v = title.y + row * title.h / h;
    for (int col = 0; col < length; ++col) {
      const int u = title.x + col * title.w / length;
      const u16 rgba = pixels[TouhouCtr::TexelOffset(u, v, page->width)];
      line[w - length + col] = (rgba >> 4) | (rgba << 12);
    }
    auto *out = image.pixels.data() + ((y + row) * image.width + x) * bytes;
    if (!th08::TexturePixels::convert(out, image.format,
                                     reinterpret_cast<const u8 *>(line.data()), 26, w))
      return false;
  }
  width = title.w + 16;
  vm.visible = true;
  app->textures.changed(sprite.texture);
  return true;
}

static void ReleaseArtPage(unsigned i) {
  C3D_TexDelete(&artPages[i]);
  artPages[i] = {};
  artIdleFrames[i] = 0;
}

static Render *activeRenderer = nullptr;

bool ReleaseIdleArtPage() {
  // ArtPage resets the age before handing a sheet to any draw, including
  // retained menu quads. Zero-age pages may still be referenced by the GPU.
  unsigned oldest = std::size(artPages);
  for (unsigned i = 0; i < std::size(artPages); ++i) {
    if (!artPages[i].data || !artIdleFrames[i])
      continue;
    if (oldest == std::size(artPages) || artIdleFrames[i] > artIdleFrames[oldest])
      oldest = i;
  }
  if (oldest == std::size(artPages))
    return activeRenderer && activeRenderer->ReleaseIdleTexture();
  ReleaseArtPage(oldest);
  return true;
}

bool TrimIdleArtPages(Render &renderer) {
  activeRenderer = &renderer;
  if (!app)
    return false;
  // FrameBegin has finished the preceding GPU reads.
  const bool title = app->supervisor.state.active == int(th08::Scene::Title);
  bool changed = false;
  for (unsigned i = 0; i < std::size(buttonSheets); ++i) {
    if (title && i == 0)
      continue;
    if (buttonSheets[i].data && ++buttonAge[i] >= 2) {
      C3D_TexDelete(&buttonSheets[i]);
      buttonSheets[i] = {};
      changed = true;
    }
  }
  for (unsigned i = 0; i < std::size(backgrounds); ++i) {
    if (title && i == 0)
      continue;
    if (backgrounds[i].data && ++backgroundAge[i] >= 2) {
      C3D_TexDelete(&backgrounds[i]);
      backgrounds[i] = {};
      changed = true;
    }
  }
  for (unsigned i = 0; i < std::size(artPages); ++i) {
    if (!artPages[i].data)
      continue;
    const bool selection = std::find(std::begin(UiArt::selectionPages),
                                     std::end(UiArt::selectionPages), i)
                           != std::end(UiArt::selectionPages);
    if (artIdleFrames[i] < 120)
      ++artIdleFrames[i];
    if (title && selection)
      continue;
    if (artIdleFrames[i] < (app->in_game() && !selection ? 120u : 2u))
      continue;
    ReleaseArtPage(i);
    changed = true;
  }
  if (!title)
    titleArtPrepared = false;
  else if (!titleArtPrepared)
    PreloadSelectionArt();
  return changed;
}
bool ArtAllocationFailed() { return artAllocationFailed; }
bool InitializeUpdater(const char *launchPath) {
  auto menu = Bunbunmaru::MenuRenderer::ForScreen<Batch>();
  menu.updateLabel = [](float x, float y, bool, unsigned opacity) {
    PanelLabel(Options, x, y, "Check for Updates", compactButtonSize, opacity, 0, 280);
  };
  menu.version = [](const char *, float slide, unsigned opacity) {
    DrawButton("version", int(310 + slide), 217, 1.f, opacity, 2, 320, 255, 10, 8);
  };
  return Bunbunmaru::Initialize(launchPath, menu);
}

bool InitFont() {

  if (!C3D_TexInit(&atlas, 1024, 512, GPU_A4))
    return false;
  std::memcpy(atlas.data, pixels, sizeof pixels);
  C3D_TexFlush(&atlas);
  C3D_TexSetFilter(&atlas, GPU_LINEAR, GPU_LINEAR);
  if (!C3D_TexInit(&BossBar::artwork, 32, 32, GPU_RGBA8)) {
    C3D_TexDelete(&atlas);
    return false;
  }
  if (!C3D_TexInit(&BossBar::spellHud, 512, 64, GPU_RGBA8)) {
    C3D_TexDelete(&BossBar::artwork);
    C3D_TexDelete(&atlas);
    return false;
  }
  if (!C3D_TexInit(&hudMaterial, 512, 32, GPU_RGBA8)) {
    C3D_TexDelete(&BossBar::spellHud);
    C3D_TexDelete(&BossBar::artwork);
    C3D_TexDelete(&atlas);
    return false;
  }
  std::memcpy(hudMaterial.data, UiArt::hudMaterial, sizeof UiArt::hudMaterial);
  C3D_TexFlush(&hudMaterial);
  C3D_TexSetFilter(&hudMaterial, GPU_NEAREST, GPU_NEAREST);
  BossBar::Init();
  ready = true;
  if (!ButtonSheet(0) || !BackgroundSheet(0)) {
    FreeFont();
    return false;
  }
  // Keep the evictable sheets together after all fixed renderer allocations.
  PreloadSelectionArt();
  return true;
}
void FreeFont() {
  activeRenderer = nullptr;
  if (ready) {
    C3D_TexDelete(&hudMaterial);
    C3D_TexDelete(&BossBar::artwork);
    C3D_TexDelete(&BossBar::spellHud);
    for (auto &sheet : buttonSheets) {
      if (sheet.data)
        C3D_TexDelete(&sheet);
      sheet = {};
    }
    for (auto &sheet : backgrounds) {
      if (sheet.data)
        C3D_TexDelete(&sheet);
      sheet = {};
    }
    for (auto &tex : artPages)
      if(tex.data){ C3D_TexDelete(&tex);tex={}; }
    C3D_TexDelete(&atlas);
  }
  ready = false;
}
void Init(th08::GameApplication &game, Assets &assets, Audio &audio) {
  app = &game;
  files = &assets;
  mixer = &audio;
  const auto bytes = assets.Read("menu.cfg");
  Settings saved{};
  const bool settingsSize = bytes.size() == sizeof saved ||
                            bytes.size() == offsetof(Settings, gameplayBugFixes);
  if (settingsSize)
    std::memcpy(&saved, bytes.data(), bytes.size());
  if (settingsSize && (saved.version == 1 || saved.version == 2) &&
      unsigned(saved.layout) < 3 && unsigned(saved.music) <= 200 &&
      unsigned(saved.effects) <= 200 &&
      std::all_of(saved.keys, saved.keys + 5,
                  [](int k) { return unsigned(k) < 7; })) {
    options = saved;
    if (bytes.size() != sizeof saved)
      dirty = true;
    if (saved.version == 1) {
      options.version = 2;
      options.info = saved.info ? 0 : 3;
      dirty = true;
    }
    options.info = std::clamp(options.info, 0, 3);
    if (saved.layout == 2) {
      options.layout = 0;
      dirty = true;
    }
    for (int *flag :
         {&options.catchUp, &options.fire, &options.focus,
          &options.boss, &options.fps,
          &options.rank, &options.boost, &options.performance, &options.gameplayBugFixes})
      *flag = !!*flag;
  } else {
    const auto old = assets.Read("catchup.cfg");
    options.catchUp = old.size() == 1 && old.front() == '1';
    options.music =
        std::clamp<int>(game.session.display_config.music_volume, 0, 100);
    options.effects =
        std::clamp<int>(game.session.display_config.sound_volume, 0, 100);
    options.categories = TouhouCtr::Log::DefaultCategories;
  }
  const auto plays = game.title.context.play.counts[6].total;
  const unsigned maximum = 4 + (plays >= 30) + (plays >= 60);
  if (game.session.display_config.lives > maximum) {
    game.session.display_config.lives = 2;
    dirty = true;
  }
  options.japanese = !!options.japanese;
  replacement = true;
  for (int i = 0; i < 4; ++i) {
    char path[96];
    std::snprintf(path, sizeof path, "%s/new/player%02d.anm", AssetFolder, i);
    auto *file = std::fopen(path, "rb");
    if (!file) {
      replacement = false;
      break;
    }
    std::fclose(file);
  }
  options.newSprites = options.newSprites && replacement;
  ApplyAudio();
  TouhouCtr::Log::SetCategories(options.categories);
}
static bool MotionBlocksInput();
bool RecordsBack() { return UpdateRecords(); }

#ifdef TH08_MENU_AUDIT
unsigned auditKey;
#endif
void Scan(Render &renderer) {
#ifdef TH08_MENU_AUDIT
  pressed = held = auditKey;
#else
  pressed = hidKeysDown();
  held = hidKeysHeld();
#endif
  const bool blocked = Bunbunmaru::Active() || MotionBlocksInput();
  if (blocked) pressed = held = 0;
  selectionInput = blocked ? 0 : -1;
  if (returnToPracticeShot) {
    ReturnToPracticeShot();
    pressed = held = 0;
    selectionInput = 0;
  }
  UpdateMusicScreen();
  UpdateSelection();
  ReplayInput();
  PauseInput();
  ResultInput(renderer);
  if (remaining) {
    choice = Wrap(choice + !!(pressed & KEY_DOWN) - !!(pressed & KEY_UP), 3);
    bool confirm = pressed & KEY_A;
    if (pressed & KEY_TOUCH) {
      touchPosition touch{};
      hidTouchRead(&touch);
      if (touch.py >= 64 && touch.py < 184 && touch.px >= 14 &&
          touch.px < 306) {
        int selected = (touch.py - 64) / 40;
        confirm = selected == choice;
        choice = selected;
      }
    }
    if (pressed & (KEY_UP | KEY_DOWN)) mixer->Sound(12,0,0,false);
    if (confirm || (pressed & KEY_B)) mixer->Sound(confirm ? 10 : 11,0,0,false);
    if (!--remaining || (pressed & KEY_B)) {
      choice = 1;
      confirm = true;
    }
    if (confirm) {
      remaining = 0;
      app->game.menus.context.supervisor_state =
          int(choice == 0 ? th08::Scene::Restart : th08::Scene::Title);
    }
  }
  if (pressed || !held)
    repeat = 0;
  else
    ++repeat;
  visible = historyVisible = false;
  recordCount = 0;
  const auto now = osGetTime();
  ++frames;
  if (now - lastTime >= 1000) {
    fps = frames * 1000 / (now - lastTime);
    frames = 0;
    lastTime = now;
  }
}
unsigned short Input(unsigned keys, bool live) {
  unsigned short result = 0;
  if (keys & KEY_UP)
    result |= th08::Up;
  if (keys & KEY_DOWN)
    result |= th08::Down;
  if (keys & KEY_LEFT)
    result |= th08::Left;
  if (keys & KEY_RIGHT)
    result |= th08::Right;
  if (!live) {
    if (selectionInput >= 0)
      return selectionInput;
    fire = focus = false;
    if (keys & KEY_A)
      result |= th08::Shoot | th08::Enter;
    if (keys & KEY_B)
      result |= th08::Bomb;
    if (keys & (KEY_L | KEY_R))
      result |= th08::Focus;
    if (keys & KEY_START)
      result |= th08::Menu;
    if (keys & (KEY_X | KEY_Y))
      result |= th08::Skip;
    return result;
  }
  auto key = [](int i) { return buttons[options.keys[i]]; };
  if (pressed & key(0))
    fire = !fire;
  if (pressed & key(2))
    focus = !focus;
  const bool touchPause = pressed & KEY_TOUCH;
  pressed = 0;
  if (options.fire ? fire : bool(keys & key(0)))
    result |= th08::Shoot;
  if (keys & key(1))
    result |= th08::Bomb;
  if (options.focus ? focus : bool(keys & key(2)))
    result |= th08::Focus;
  if (touchPause || (keys & key(3)))
    result |= th08::Menu;
  if (keys & key(4))
    result |= th08::Skip;
  return result;
}
void Return() {
  if (!remaining && choice == 2)
    Open(Main, 2);
  else
    Open(Custom, customRow);
  choice = 1;
}
int StartMenu(bool extra, bool spells) {
  if (!app)
    return -1;
  visible = true;
  extraUnlocked = extra;
  spellsUnlocked = spells;
  ++age;
  if (Bunbunmaru::Active()) {
    Bunbunmaru::Input();
    armed = false;
    return -2;
  }
  if (age >= delay)
    transitioning = false;
#ifdef TH08_PERF_TEST
  if (page == Prompt)
    page = Main;
#endif
  if (!held)
    armed = true;
  if (page == Prompt) {
    if (armed && pressed) {
      Open(Main);
      Build();
      mixer->Sound(10, 0, 0, false);
    }
    return -1;
  }
  Build();
  FocusPracticeRow();
  if (age < delay || !armed)
    return page == Main ? -1 : -2;
  if (page == Custom && practiceConfirmation.Active()) {
    // Touch is accepted only after the opening lock has already elapsed.
    const bool touchReady = practiceConfirmation.Ready();
    const auto completion = practiceConfirmation.Advance();
    if (completion == PracticeConfirmation::Completion::Accepted &&
        PracticeAllowed()) {
      visible = transitioning = armed = false;
      customRow = cursor;
      return 9;
    }
    if (!practiceConfirmation.Ready())
      return -2;

    const bool back = pressed & (KEY_START | KEY_B);
    bool accept = pressed & KEY_A;
    if (!back && (pressed & (KEY_UP | KEY_DOWN | KEY_LEFT | KEY_RIGHT))) {
      practiceConfirmation.yes = !practiceConfirmation.yes;
      mixer->Sound(12, 0, 0, false);
    }
    if (!back && touchReady && (pressed & KEY_TOUCH)) {
      touchPosition point{};
      hidTouchRead(&point);
      if (point.py >= 112 && point.py <= 158 &&
          point.px >= 40 && point.px <= 280) {
        practiceConfirmation.yes = point.px < 160;
        accept = true;
      }
    }
    if (back || accept) {
      const bool confirmed = !back && practiceConfirmation.yes && PracticeAllowed();
      practiceConfirmation.Close(confirmed);
      mixer->Sound(confirmed ? 10 : 11, 0, 0, false);
    }
    return -2;
  }
  if (remap) {
    for (unsigned i = 0; i < std::size(buttons); ++i) {
      if (!(pressed & buttons[i]))
        continue;
      auto &target = options.keys[cursor];
      for (auto &key : options.keys)
        if (key == int(i))
          key = target;
      target = i;
      mixer->Sound(10, 0, 0, false);
      remap = false;
      dirty = true;
      Save();
      Build();
      break;
    }
    return -2;
  }
  const unsigned move = pressed | (repeat >= 20 && repeat % 4 == 0 ? held : 0);
  if (pressed & (KEY_B | KEY_START)) {
    if (page == Main)
      Open(Prompt);
    else
      Back();
    Build();
    mixer->Sound(11, 0, 0, false);
    return -2;
  }
  int delta = !!(move & KEY_DOWN) - !!(move & KEY_UP);
  if (delta) {
    for (int i = 0; i < count; ++i) {
      cursor = Wrap(cursor + delta, count);
      if (rows[cursor].enabled)
        break;
    }
    mixer->Sound(12, 0, 0, false);
    touchDelay = 0;
  }
  int direction = !!(move & KEY_RIGHT) - !!(move & KEY_LEFT);
  bool accept = pressed & KEY_A;
  if (pressed & KEY_TOUCH) {
    touchPosition touch{};
    hidTouchRead(&touch);
    const int arrowX = PracticePanel(page) ? 300 : 288;
    if (touch.px >= arrowX && touch.py < 32 && first > 0) {
      if (PracticePanel(page)) {
        for (int index = first - 1; index >= 0; --index)
          if (rows[index].enabled) {
            cursor = index;
            FocusPracticeRow();
            mixer->Sound(12, 0, 0, false);
            break;
          }
      } else {
        cursor = first - 1;
        --first;
      }
      return -2;
    }
    if (touch.px >= arrowX && touch.py >= 212 && first + Capacity(page) < count) {
      if (PracticePanel(page)) {
        for (int index = first + Capacity(page); index < count; ++index)
          if (rows[index].enabled) {
            cursor = index;
            FocusPracticeRow();
            mixer->Sound(12, 0, 0, false);
            break;
          }
      } else {
        cursor = first + Capacity(page);
        ++first;
      }
      return -2;
    }
    if (page == PracticeMode || PracticePanel(page)) {
      if (touch.px < 20 || touch.px >= 300)
        return -2;
      for (int index = first; index < std::min(count, first + Capacity(page)); ++index) {
        const int top = page == PracticeMode ? RowY(page) + Spacing(page) * index :
            PracticeRowTop(page, index, first, count, rows[index]) - 4;
        if (touch.py < top || touch.py >= top + Spacing(page))
          continue;
        if (!rows[index].enabled)
          return -2;
        if (cursor != index) {
          cursor = index;
          accept = false;
          direction = 0;
          mixer->Sound(12, 0, 0, false);
        } else if (page != PracticeMode && page != PracticeList &&
                   rows[index].value[0] && touch.px >= 160) {
          direction = 1;
        } else {
          accept = true;
        }
        break;
      }
    } else {
      int y = int(touch.py) - RowY(page) + 4;
      int index = first + y / Spacing(page);
      if (y >= 0 && index < count && index < first + Capacity(page) &&
          rows[index].enabled) {
        cursor = index;
        if (page == Main)
          touchDelay = 4;
        else if (rows[index].value[0] && page != Keys)
          direction = touch.px < 160 ? -1 : 1;
        else
          accept = true;
      }
    }
  }
  if (touchDelay && !--touchDelay)
    accept = true;
  const TitleAction action = Build(direction, accept);
  if (action != TitleAction::None) {
    visible = transitioning = false;
    armed = false;
    age = 0;
    delay = 13;
    return static_cast<int>(action);
  }
  if (accept || direction)
    mixer->Sound(accept ? 10 : 12, 0, 0, false);
  if (!age)
    Build();
  if (PracticePanel(page))
    FocusPracticeRow();
  else
    first = count <= Capacity(page)
                ? 0
                : std::clamp(first, std::max(0, cursor - Capacity(page) + 1),
                             std::min(cursor, count - Capacity(page)));
  return page == Main ? -1 : -2;
}
void Record(int row, int spell, int shot, const th08::SpellRecord &r) {
  if (unsigned(row) >= 10 || unsigned(shot) >= 13)
    return;
  historyVisible = true;
  shotIndex = shot;
  recordCount = row + 1;
  records[row] = {spell + 1,
                  r.game.captures[shot],
                  r.game.attempts[shot],
                  r.practice.captures[shot],
                  r.practice.attempts[shot],
                  r.game.max_bonus[shot],
                  r.practice.max_bonus[shot]};
}

bool SelectionVisible() {
  return CurrentPick() != Pick::None;
}

bool GameplayVisible() {
  return app && app->in_game() && !app->loading_game();
}
bool FieldLayout() {
  return GameplayVisible() && options.layout == 0;
}
static void PaintTop(Render &renderer) {
  if (DrawResults(true) || DrawRecords(true) || DrawReplay(true) ||
      DrawSelection(true))
    return;
  if (MusicVisible()) {
    MusicTop();
    return;
  }
  if (visible &&
      (page == Custom || page == Resources || page == PracticeList)) {
    Tile(Art::selection, 0, 0);
    Screen::Solid(0, 0, 0, 400, 240, Rgba(9, 4, 28, 89));
    TeamArt(setup.character, 88, 119, .35f / .42f);
    Tile(Art::pick_titleList[setup.difficulty + (options.japanese ? 5 : 0)], 88,
         5, .64f, 255, true);
    Profile(setup.character, 88, 210, .65f);
    if (Screen::layer)
      scoreStart = Screen::layer->size();
    char value[64];
    std::snprintf(value, sizeof value, "Stage %s", stages[setup.stage]);
    Text(272, 55, value, compactButtonSize, white, 1, 213);
    Text(282, 92, targets[int(setup.target)], 16.f / 21, white, 1, 220);
    if (setup.target == Target::Frame)
      std::snprintf(value, sizeof value, "Frame %d", setup.frame);
    else if (setup.target == Target::Chapter)
      std::snprintf(value, sizeof value, "Chapter %d",
                    (page == PracticeList && listKind == ListKind::Sections ?
                         cursor : setup.section) + 1);
    else if (setup.target == Target::LastWord ||
             setup.target == Target::Spell) {
      const int id =
          PracticeSpell(page == PracticeList && listKind == ListKind::Sections
                            ? cursor
                            : setup.section);
      if (KnownSpell(id))
        Tile(SpellTitle(id), 282, 119, .72f, 255, true);
      value[0] = 0;
    } else if (setup.target != Target::Start)
      std::snprintf(value, sizeof value, "%s",
                    page == PracticeList && listKind == ListKind::Sections &&
                    cursor >= 0 && cursor < count ? rows[cursor].label : SectionName());
    else
      value[0] = 0;
    Text(282, 120, value, 13.f / 21, gold, 1, 220);
    return;
  }
  if (visible && page == PracticeMode) {
    const int index = (options.japanese ? 2 : 0) + std::clamp(cursor, 0, 1);
    Tile(Art::selection, 0, 0);
    Screen::Solid(0, 0, 0, 400, 240, Rgba(9, 4, 28, 89));
    if (cursor == 2) {
      Text(200, 28, "Spell Practice / Last Word", 24.f / 21, gold, 1, 372);
      Text(200, 107, "Recorded attempts", 18.f / 21, white, 1, 340);
      return;
    }
    Tile(Art::pick_modeTitleList[index], 200, 5, 1, 255, true);
    Tile(Art::pick_modeDescList[index], 200, 107, 1, 255, true);
    Tile(Art::pick_noteList[index], 200, 143, .8f, 255, true);
    return;
  }
  if (visible) {
    Tile(Art::title, 0, 0);
    const float t = std::min(titleTicks / 56.f, 1.f);
    const float settled = t * t * t * (10 + t * (6 * t - 15));
    Tile(Art::titleLogo, 257, -224 * (1 - settled));
    return;
  }
  if (!app || !app->in_game() || app->loading_game())
    return;
  const bool field = FieldLayout();
  BossBar::Draw(field);
  if (field) {
    DrawSides(renderer);
  } else if (options.layout == 1) {
    OriginalMargins(renderer);
  }
  if (DrawPause(true))
    return;

}
static void PaintBottom(Render &renderer) {
  if (DrawResults(false) || DrawRecords(false) || DrawReplay(false) ||
      DrawSelection(false))
    return;
  if (MusicVisible()) {
    MusicBottom();
    return;
  }
  Background(-1);
  if (visible && page >= PracticeMode && page <= PracticeList)
    Screen::Solid(0, 0, 0, 320, 240, Rgba(9, 4, 28, 140));
  if (!app)
    return;
  char text[96];
  if (remaining) {
    const char *items[]{"Retry", "Custom Practice", "Title"};
    for (int i = 0; i < 3; ++i)
      Text(160, 72 + i * 40, items[i], .9f, choice == i ? green : lavender, 1);
    std::snprintf(text, sizeof text, "%d", (remaining + 59) / 60);
    Text(160, 202, text, .68f, white, 1);
    return;
  }
  if (historyVisible) {
    Text(10, 6, shotIndex == 12 ? "All" : shots[shotIndex], .66f);
    Text(150, 6, "Game", .66f, lavender, 2);
    Text(307, 6, "Practice", .66f, green, 2);
    for (int i = 0; i < recordCount; ++i) {
      const auto &r = records[i];
      int y = 30 + i * 18;
      std::snprintf(text, sizeof text, "%03d", r.number);
      Text(10, y, text, .65f);
      std::snprintf(text, sizeof text, "%u / %u", r.game, r.tries);
      if (held & KEY_X)
        std::snprintf(text, sizeof text, "%d", r.best);
      Text(150, y, r.number > 205 ? "-" : text, .65f, lavender, 2, 100);
      std::snprintf(text, sizeof text, "%u / %u", r.captures, r.attempts);
      if (held & KEY_X)
        std::snprintf(text, sizeof text, "%d", r.practiceBest);
      Text(307, y, text, .65f, green, 2, 132);
    }
    Text(160, 217,
         held & KEY_X ? "Max bonus"
                      : "Captures / attempts     Hold X for bonus",
         .57f, white, 1);
    return;
  }
  if (visible) {
    drawingPanel = true;
    PresentMenu(renderer);
    drawingPanel = false;
    if (page == Custom && practiceConfirmation.Active())
      DrawConfirmation(practiceConfirmation.Opacity(), practiceConfirmation.yes);
    return;
  }
  if (app->in_game()) {
    auto &n = app->session.numbers;
    DrawHudMaterial(40, 240, 0, 320);
    if (options.layout != 0)
      Screen::Solid(0, 0, 0, 320, 240, Rgba(17, 9, 27, 173));
    if (options.layout == 0) {
      Tile(Crop(Art::h0, 128, 0, 128, 256), 211, (240 - 256 * .8f) / 2, .8f, 140);
      Divider(4, 71, 255, 219);
      Divider(4, 148, 255, 219);
      for (int i = 0; i < 2; ++i) {
        const int x = 13, y = 18 + 27 * i;
        auto row = [&](int id, int top) {
          Tile(Crop(Art::h0, 0, 80 + 16 * (id - 2), 64, 16), x, top);
        };
        row(3 - i, y);
        const auto score = ScoreDisplay::Value(n.score, n.retries);
        const auto best = std::max(score, ScoreDisplay::Value(n.high_score, n.high_score_retries));
        std::snprintf(text, sizeof text, "%09llu", i ? best : score);
        AsciiText(210, y + 8, text, 15, white, 2, 129);
        const int resources = 80 + i * 22;
        row(4 + i, resources);
        const int count = std::clamp(int(i ? n.bombs : n.lives), 0, 9);
        for (int k = 0; k < count; ++k)
          Tile(Crop(Art::h0, 64 + 16 * i, 80, 16, 16), 81 + k * 16,
               resources);
        const int stat = i ? 155 : 125;
        row(6 + i, stat);
        if (!i && n.power > 0)
          Screen::Solid(81, 125, 0,
                        std::min(128.f, n.power), 16, Rgba(237, 146, 190, 160));
        auto number = [&](int value, int top, bool power) {
          if (power && value == 128)
            std::strcpy(text, "MAX");
          else
            std::snprintf(text, sizeof text, "%d", value);
          const float half = std::strlen(text) * 13 * 14 / 32.f;
          Label(power ? 81 + half : 210 - half, top, text, 14);
        };
        number(i ? n.graze : int(n.power), stat + 8, !i);
        const int statY = options.info == 3 ? 172 + i * 17 : 175 + i * 22;
        row(8 + i, statY);
        number(i ? n.time_orbs : n.points, statY + 8, false);
      }
      if (options.info == 3)
        Gauge(renderer, options.rank ? 64 : 30, 220, options.rank ? 144 : 164, n.gauge,
              GaugePlacement::Bottom);
    }
    if (DrawPause(false))
      return;
    if (options.rank) {
      std::snprintf(text, sizeof text, "Rank %d", int(app->session.rank.value));
      Label(36, 232, text, 10);
    }
    if (options.fps) {
      std::snprintf(text, sizeof text, "%d FPS", fps);
      Label(284, 232, text, 11);
    }
    return;
  }
}
#include "MenuMotion.inc"
} // namespace Th08Ctr::Menu
