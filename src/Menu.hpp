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
    // Persisted directly in menu.cfg; preserve field order and reserved slots.
    int version = 2;
    int japanese = 0;
    int newSprites = 0;
    int reservedCollection = 0;
    int catchUp = 0;
    int fire = 0;
    int focus = 0;
    int keys[5]{0, 1, 4, 6, 2};
    int layout = 0;
    int reservedHitbox = 0;
    int info = 0;
    int boss = 0;
    int fps = 0;
    int rank = 0;
    int music = 100;
    int effects = 100;
    int boost = 0;
    int performance = 0;
    int categories = 0;
    int gameplayBugFixes = 1;
};
inline Settings options;
inline int enemyName = -1;
inline int encounterSlot = 0;
inline int lastBossSpell = -1;
inline float dialoguePanel = 0;
inline int lineRows[4]{};
char *DialogueLineEnd(char *text, const th08::AnmVm &vm);
inline int dialogueSprite(int row) {
    // text.anm sprites 7 through 19 are 320x17 strips with 18-pixel spacing.
    return 7 + row;
}
inline int speaker[2]{0, 2};
inline int portraitAlpha[4]{};
inline void PortraitInterrupt(int index, int interrupt) {
    portraitAlpha[index] = interrupt == 4 ? 128 : 255;
}
// Store the raw scores from the replay; append the final zero only on display.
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
bool GameplayVisible();
bool SelectionVisible();
bool FieldLayout();

void Top(Render &renderer);
void Draw(Render &renderer);
void Return();
bool InitializeUpdater(const char *launchPath);
bool InitFont();
bool TrimIdleArtPages(Render &renderer);
bool ReleaseIdleArtPage();
bool ArtAllocationFailed();
void FreeFont();
} // namespace Th08Ctr::Menu
