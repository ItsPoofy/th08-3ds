#pragma once
#include <cstdint>

namespace th08
{
class GameApplication;
struct SpellRecord;
struct AnmVm;
} // namespace th08
namespace Th08Ctr
{
class Assets;
class Audio;
class Render;
} // namespace Th08Ctr
namespace Th08Ctr::Menu
{
struct Settings
{
    int version = 2, japanese = 0, newSprites = 0;
    int reservedCollection = 0, catchUp = 0, fire = 0, focus = 0;
    int keys[5]{0, 1, 4, 6, 2};
    int layout = 0, reservedHitbox = 0, info = 0, boss = 0, fps = 0, rank = 0;
    int music = 100, effects = 100, boost = 0, performance = 0, categories = 0;
};
inline Settings options;
inline int enemyName = -1;
inline float dialoguePanel = 0;
inline float lineWidths[4]{};
inline int speaker[2]{0, 2};
inline int portraitAlpha[4]{};
inline void PortraitInterrupt(int index, int interrupt) {
    portraitAlpha[index] = interrupt == 4 ? 128 : 255;
}
inline unsigned replayScores[60][9]{};
inline bool historyVisible = false;
void Init(th08::GameApplication &, Assets &, Audio &);
void Scan(Render &renderer);
bool RecordsBack();
unsigned short Input(unsigned keys, bool live);
int StartMenu(bool extra, bool spells);
void Record(int row, int spell, int shot, const th08::SpellRecord &);
float TimerCenterY();
void DrawModernTitle();
bool DrawSpellName(th08::AnmVm &vm, unsigned number, float &width);
bool FieldLayout();

void Top(Render &renderer);
void Draw(Render &renderer);
void Return();
bool InitializeUpdater(const char *launchPath);
bool InitFont();
bool TrimIdleArtPages();
bool ArtAllocationFailed();
void FreeFont();
} // namespace Th08Ctr::Menu
