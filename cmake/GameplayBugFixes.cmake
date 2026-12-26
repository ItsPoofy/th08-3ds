function(th08_gameplay_bug_fixes)
# Only the port's generated core is patched. A stock replay selects stock
# behavior regardless of the current Gameplay Bug Fixes preference.
th08_patch_generated(GameApplication.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "title.detach();show_loading(from_title?" [=[if(from_title)
        Th08Ctr::GameplayBugFixes::active = (g.game_flags&8)
            ? Th08Ctr::GameplayBugFixes::Recorded(game.playback.metadata())
            : Th08Ctr::Menu::options.gameplayBugFixes != 0;
    title.detach();show_loading(from_title?]=]
    "#include <Menu.hpp>" "#include <GameplayBugFixes.hpp>")

th08_patch_generated(ReplayRecording.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "metadata_.configuration=session.config;initialized=true;"
    "metadata_.configuration=session.config;Th08Ctr::GameplayBugFixes::Mark(metadata_);initialized=true;"
    [=[#include "ReplayRecording.hpp"]=] [=[#include <GameplayBugFixes.hpp>
#include "ReplayRecording.hpp"]=])

# The 2096-entry pool has an out-of-list overflow sentinel. When Tewi drops
# an extend into a completely occupied pool, reuse one ordinary cancel item.
th08_patch_generated(ItemPool.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "if(type!=7 && exhausted)return overflow;"
    "if(type!=7 && exhausted && !(Th08Ctr::GameplayBugFixes::active && type==5))return overflow;"
    "}exhausted=true;return overflow;" [=[}exhausted=true;
    if (Th08Ctr::GameplayBugFixes::active && type==5) {
        // Select a cancel star first, then a time orb. Never replace another
        // extend, a bomb, power or point item.
        ItemState *candidate=nullptr;
        for (auto *p=state.head.next; p; p=p->next) {
            if (p->type==6) { candidate=p; break; }
            if (p->type==7 && !candidate) candidate=p;
        }
        if (candidate) {
            remove(*candidate);
            state.next_index=i32(candidate-state.items);
            return spawn(position,type,mode,power,player_state);
        }
    }
    return overflow;]=]
    [=[#include "ItemPool.hpp"]=] [=[#include <GameplayBugFixes.hpp>
#include "ItemPool.hpp"]=])

# A mode-3 transition does not execute the normal item-drop path. The retail
# Stage 4 escape routines (4a Sub22 / 4b Sub25) spawn only the scripted 17,
# while the boss's pending 10 point + 5 power drops can still be outstanding.
th08_patch_generated(EnemyDeath.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "}else if(mode==3){" [=[}else if(mode==3){
        const bool stage4Escape = (globals.stage==3 && enemy.death_subroutine==22) ||
                                  (globals.stage==4 && enemy.death_subroutine==25);
        if (Th08Ctr::GameplayBugFixes::active && stage4Escape && (enemy.flags&2) &&
            (enemy.power_items || enemy.point_items)) {
            const auto itemReward=enemy.item_reward;
            enemy.item_reward=-2;
            drop_enemy_items(enemy,bomb_hit!=0,drops,random,visuals);
            enemy.item_reward=itemReward;
        }]=]
    [=[#include "EnemyDeath.hpp"]=] [=[#include <GameplayBugFixes.hpp>
#include "EnemyDeath.hpp"]=])

# Suppress contact with dialogue actors; keep script and shot collision order.
th08_patch_generated(EnemySimulation.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "if(!contact_enemy_and_trail(*enemy,input.familiar.character,actions))"
    "if(!(Th08Ctr::GameplayBugFixes::active && (enemy->flags&2) && dialogue_active()) && !contact_enemy_and_trail(*enemy,input.familiar.character,actions))"
    [=[#include "EnemySimulation.hpp"]=] [=[#include <GameplayBugFixes.hpp>
#include "EnemySimulation.hpp"]=])

# The persistent Alice laser keeps the spawn-time red tint after the dynamic
# update has reset it. Recompute that tint on every laser update.
th08_patch_generated(PlayerShotUpdate.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "color(shot,state.youkai_bonus);return false;" [=[color(shot,state.youkai_bonus);
        if ((state.character==1 || state.character==7) && shot.definition)
            shot.gauge_bonus=state.youkai_bonus && shot.definition->gauge>0;
        return false;]=]
    [=[#include "PlayerShots.hpp"]=] [=[#include <GameplayBugFixes.hpp>
#include "PlayerShots.hpp"]=])

# Prevent simultaneous ownership of the keypad by the pause and retry menus.
# Retry/statistics wins and resumes its own transition on the next frame.
th08_patch_generated(GameplayScene.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "ascii.tick_popups(ascii_context,player.timing);if(menus.context.pause_state)menus.update_pause();if(menus.context.show_retry)menus.update_retry();" [=[ascii.tick_popups(ascii_context,player.timing);
    if (menus.context.pause_state && menus.context.show_retry) {
        menus.context.pause_state=0;
        ascii.state.pause.state=0;
        ascii.state.pause.frames=0;
        for (auto& vm:ascii.state.pause.sprites) vm.visible=false;
    }
    if(menus.context.pause_state)menus.update_pause();
    if(menus.context.show_retry)menus.update_retry();]=])

# Display-only corrections. Reimu is the normal Stage 4A boss even in
# practice; the existing special Last Word name mapping stays unchanged.
th08_patch_generated(EnemyNameAtlas.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "if(!practice||spell==214)return 19;"
    "if(!practice||spell==214||(spell>=54&&spell<=76))return 19;")

# Critically, the HUD field is only the number of remaining bars, not the
# ECL's actual life/threshold state. Spell practice always has one life bar.
th08_patch_generated(GameplayScene.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "gui_context.practice_replay=" "if(globals.game_flags&0x4000)hud.ecl_lives=0;
    gui_context.practice_replay=")

# Imported PC settings can request rendering skip that the 3DS scheduler
# does not implement; do not multiply the measured presentation FPS by it.
th08_patch_generated(FrameStatistics.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "s.frames+=1+u32(c.frameskip);" "++s.frames;")

# Only an unlocked starting-life value is accepted for a fresh live run.
# Original replay snapshots restore their own lives independent of this.
th08_patch_generated(GameApplication.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "GameplayLoad prepared=request;" [=[if(from_title && !(g.game_flags&8) && !Th08Ctr::Practice::active) {
        const auto plays=title.context.play.counts[6].total;
        const unsigned maximum=4+(plays>=30)+(plays>=60);
        if(session.display_config.lives>maximum)session.display_config.lives=2;
    }
    GameplayLoad prepared=request;]=])

# The Last Spell ECL callbacks inherit the stock newly created boss's
# 24x24 hitbox. The separate practice wrappers explicitly set 48x32 before
# calling the same callbacks. Hourai Doll inherits Mokou's 48x80 hitbox in
# the full game, but the practice wrapper sets 48x32 on entry.
th08_patch_generated(SpellSystem.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    [=[#include "SpellSystem.hpp"]=] [=[#include <GameplayBugFixes.hpp>
#include "SpellProgress.hpp"
#include "SpellSystem.hpp"]=]
    "s.spell_number=number;" [=[if (Th08Ctr::GameplayBugFixes::active && (s.game_flags&0x4000)) {
        if (is_last_spell(i32(number))) enemy.hitbox.x=enemy.hitbox.y=24;
        else if (number==203) { enemy.hitbox.x=48; enemy.hitbox.y=80; }
    }
    s.spell_number=number;]=])

# Final B's stage-fairy (Sub7) can die after the timeline has spawned Eirin
# that frame. Its familiars are still stage-fairy familiars, so entering the
# boss phase must not suppress the ordinary small point item drops.
th08_patch_generated(EnemyFamiliars.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    [=[#include "EnemyFamiliars.hpp"]=] [=[#include <GameplayBugFixes.hpp>
#include "EnemyFamiliars.hpp"]=]
    "if(!input.boss_present||input.time_spell)" [=[if(!input.boss_present||input.time_spell||
                    (Th08Ctr::GameplayBugFixes::active && enemy.environment &&
                     enemy.environment->stage==7 && !(enemy.flags&2) &&
                     enemy.main_context.subroutine==7))]=])

# Eirin's regular background is the second effect-ANM pair in eff06.
# In Final B this pair belongs to Kaguya, so preload the separate Eirin
# effect file before gameplay and release it with the scene.
file(READ "${game}/SpellSystem.hpp" spell_header)
set(spell_anchor "    bool begin(EclVm&,const EclInstruction&)override;")
string(FIND "${spell_header}" "${spell_anchor}" spell_at)
if(spell_at LESS 0)
    message(FATAL_ERROR "Missing TH08 spell background owner")
endif()
string(REPLACE "${spell_anchor}" "    static constexpr i32 eirin_midboss_slot=23;\n    AnmLoaded* eirin_midboss_animation=nullptr;
${spell_anchor}" spell_header "${spell_header}")
file(CONFIGURE OUTPUT "${game}/SpellSystem.hpp" CONTENT "${spell_header}" @ONLY)
th08_patch_generated(GameplayScene.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "    // These three counters belong to GameManager across stages." [=[    if (wanted.stage==7 && (!(wanted.flags&0x4000) || (wanted.spell>=147 && wanted.spell<=150))) {
        const auto bytes=platform.read("eff06.anm");
        const auto slot=SpellSystem::eirin_midboss_slot;
        auto* eirin=library.load(slot,bytes.data(),bytes.size(),true);
        if (!eirin || eirin->totalEntries!=4 || eirin->scriptCount!=4) {
            release(slot);unload();return false;
        }
        // Entries 0 and 1 are the same Reisen graphics already loaded from
        // eff07. Only materialize the Eirin pair during the loading screen.
        eirin->numberEntriesToBeLoaded=3;
        while(eirin->numberEntriesToBeLoaded)
            if (!library.postload(slot)) {release(slot);unload();return false;}
        spells.eirin_midboss_animation=eirin;
        owned_resources|=1u<<slot;
    }
    // These three counters belong to GameManager across stages.]=]
    "spell_flow.detach();screen.clear();" [=[spell_flow.detach();screen.clear();
    if (spells.eirin_midboss_animation) {
        spells.eirin_midboss_animation=nullptr;
        release(SpellSystem::eirin_midboss_slot);
    }]=])
th08_patch_generated(SpellSystem.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "auto* file=effects.state.stage_animation;const i32 script=wrapping_add(background.dialogue_state,i);" [=[const bool eirinA=s.stage==6 && number>=119 && number<=122;
        const bool eirinB=s.stage==7 && number>=147 && number<=150;
        auto* file=eirinB ? eirin_midboss_animation : effects.state.stage_animation;
        const i32 script=wrapping_add((eirinA||eirinB)?2:background.dialogue_state,i);]=])

# Also select replay behavior in the direct stage-loading entry point, so
# replays started by practice/debug tools cannot inherit an earlier run.
th08_patch_generated(GameplayScene.cpp "#include <Menu.hpp>\n#include <Practice.hpp>\n"
    "playing_replay=initialize_values&&(wanted.flags&8);" [=[playing_replay=initialize_values&&(wanted.flags&8);
    if(playing_replay)Th08Ctr::GameplayBugFixes::active=Th08Ctr::GameplayBugFixes::Recorded(playback.metadata());]=]
    [=[#include "GameplayScene.hpp"]=] [=[#include <GameplayBugFixes.hpp>
#include "GameplayScene.hpp"]=])

endfunction()
cmake_language(DEFER CALL th08_gameplay_bug_fixes)
