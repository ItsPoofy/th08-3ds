# Adapt the portable copy only. Keep the title and supervisor state machines intact.
function(menu_hook unit)
    file(READ "${game}/${unit}.cpp" source)
    set(index 1)
    while(index LESS ARGC)
        set(match "${ARGV${index}}")
        math(EXPR index "${index}+1")
        string(FIND "${source}" "${match}" at)
        if(at LESS 0)
            message(FATAL_ERROR "TH08 menu hook missing in ${unit}: ${match}")
        endif()
        string(REPLACE "${match}" "${ARGV${index}}" source "${source}")
        math(EXPR index "${index}+1")
    endwhile()
    file(CONFIGURE OUTPUT "${game}/${unit}.cpp" CONTENT "#include <Menu.hpp>\n#include <Practice.hpp>\n${source}" @ONLY)
endfunction()

menu_hook(GameApplication
    "ScoreFile score;score.decode(bytes.data(),bytes.size());"
    "ScoreFile score;score.decode(bytes.data(),bytes.size());results.scores.load(bytes.data(),bytes.size(),false);"
    "bool GameApplication::enter_title(bool replay_finished){"
    [=[bool GameApplication::enter_title(bool replay_finished){
    if(Th08Ctr::Practice::active){
        Th08Ctr::Practice::Restore(*this);
        title.context.flags.isPracticeMode=false;
        title.context.flags.isSpellPractice=false;
        Th08Ctr::Menu::Return();
    }]=]
    "if(!game.load(prepared,true))return false;"
    [=[if(Th08Ctr::Practice::active)Th08Ctr::Practice::Protect(*this);
    if(!game.load(prepared,true))return false;
    if(Th08Ctr::Practice::active&&!Th08Ctr::Practice::Apply(*this))return false;
    ]=]
    "s.target=game.menus.context.supervisor_state;"
    [=[s.target=game.menus.context.supervisor_state;
        if(Th08Ctr::Practice::active && (s.target==6 || s.target==9 || s.target==12))s.target=1;
        ]=]
    "bool GameApplication::save_score(){" "bool GameApplication::save_score(){if(Th08Ctr::Practice::active)return true;")
menu_hook(GuiFlow
    "d.dialogue.message=-1;" "Th08Ctr::Menu::dialoguePanel=0;d.dialogue.message=-1;"
    "dialogue.update();" [=[dialogue.update();
    auto& panel = Th08Ctr::Menu::dialoguePanel;
    const auto& d = c.display;
    const bool open = d.dialogue.message >= 0 && d.dialogue.textbox_visible && !d.clear_frames;
    panel = std::clamp(panel + (open ? 1.f / 12 : -1.f / 18), 0.f, 1.f);
    ]=]
    [=[#include "GuiFlow.hpp"]=] [=[#include <algorithm>
#include "GuiFlow.hpp"]=])
menu_hook(Dialogue
    "state.message=index;" [=[for(auto& width : Th08Ctr::Menu::lineWidths) width = 0;
    for(auto& alpha : Th08Ctr::Menu::portraitAlpha) alpha = 255;
    Th08Ctr::Menu::speaker[0]=0;
    Th08Ctr::Menu::speaker[1]=2;
    state.message=index;]=]
    "state.portraits[portrait].pendingInterrupt=3;" [=[state.portraits[portrait].pendingInterrupt=3;
    Th08Ctr::Menu::speaker[portrait / 2] = portrait;
    for(int i=0;i<4;++i) Th08Ctr::Menu::PortraitInterrupt(i,state.portraits[i].pendingInterrupt);
    ]=]
    "state.portraits[index].pendingInterrupt=args[2];"
    "state.portraits[index].pendingInterrupt=args[2];Th08Ctr::Menu::PortraitInterrupt(index,args[2]);"
    "text_writer.draw(vm,TextAlignment::Left" [=[Th08Ctr::Menu::lineWidths[index] = std::strlen(text) * vm.fontWidth * .5f + 2;
    text_writer.draw(vm,TextAlignment::Left]=]
    "case MessageOpcode::Intro:" "case MessageOpcode::Intro:Th08Ctr::Menu::lineWidths[2]=0;"
    "i32 Dialogue::draw(){" [=[i32 Dialogue::draw(){
#include <FieldDialogue.inc>
]=]
    "for(i32 first:{0,2})" "if(Th08Ctr::Menu::options.layout==1) for(i32 first:{0,2})")
menu_hook(GameplayScene
    "void GameplayScene::copy_enemy_name(i32 index){"
    "void GameplayScene::copy_enemy_name(i32 index){Th08Ctr::Menu::enemyName=index;"
    "scene.copy_enemy_name(EnemyNameAtlas::select(g.stage,bool(g.game_flags&0x4000),g.current_spell));"
    [=[if(Th08Ctr::Practice::active && Th08Ctr::Practice::bossName){
        constexpr int names[]{16,17,18,19,20,22,23,24,25};
        scene.copy_enemy_name(names[g.stage]);
    }else scene.copy_enemy_name(EnemyNameAtlas::select(g.stage,bool(g.game_flags&0x4000),g.current_spell));]=]
    "recording_game=initialize_values&&!playing_replay;"
    "recording_game=initialize_values&&!playing_replay&&!Th08Ctr::Practice::active;")
menu_hook(ResultView "const auto& history=spell<205?"
    "Th08Ctr::Menu::Record(i,spell,shot,record);const auto& history=spell<205?")
menu_hook(ResultStatistics "record.game.attempts[12]?record.name"
    "(record.game.attempts[12]||record.practice.attempts[12])?record.name")
menu_hook(TitleView "auto& vm=state.vms[i];"
    "if(state.currentScreen==TitleCurrentScreen_StartMenu && i>=1 && i<=9)continue;auto& vm=state.vms[i];"
    "if(state.currentHelpTextVm)renderer" "if(state.currentScreen!=TitleCurrentScreen_StartMenu && state.currentHelpTextVm)renderer")

file(READ "${game}/TitleMenus.cpp" title)
string(FIND "${title}" "        i = this->MoveCursorVertical(9);" start)
string(FIND "${title}" "        state.startMenuIdleFrames=wrapping_add" finish)
string(FIND "${title}" "        if (state.cursor2 != state.cursor)" transition)
string(FIND "${title}" "            switch (state.cursor)" dispatch)
string(FIND "${title}" "        if (WAS_PRESSED(TH_BUTTON_BOMB | TH_BUTTON_MENU))" cancel)
string(FIND "${title}" "    case TitleCurrentScreenState_Exit:" exit)
if(start LESS 0 OR finish LESS start OR transition LESS finish OR dispatch LESS transition OR cancel LESS dispatch OR exit LESS cancel)
    message(FATAL_ERROR "Unexpected TH08 title menu state machine")
endif()
string(SUBSTRING "${title}" 0 ${start} prefix)
math(EXPR length "${transition}-${finish}")
string(SUBSTRING "${title}" ${finish} ${length} demo)
math(EXPR length "${cancel}-${dispatch}")
string(SUBSTRING "${title}" ${dispatch} ${length} actions)
string(SUBSTRING "${title}" ${exit} -1 suffix)
set(control [=[
        i=Th08Ctr::Menu::StartMenu(context.IsExtraUnlocked(),context.IsSpellPracticeUnlocked());
        if(i==-2){state.startMenuIdleFrames=0;break;}
        if(i==9){
            Th08Ctr::Practice::active=true;
            context.shotType=0;
            auto& setup=Th08Ctr::Practice::setup;
            context.flags.isPracticeMode=true;
            context.flags.isSpellPractice=setup.target==Th08Ctr::Practice::Target::LastWord;
            if(context.flags.isSpellPractice)context.currentSpellCardNumber=205+setup.section;
            context.flags.isReplay=false;
            context.flags.isDemoMode=false;
            context.currentStage=Th08Ctr::Practice::Stage();
            context.character=setup.character;
            context.difficulty=context.flags.isSpellPractice?1:setup.difficulty;
            context.supervisor_state=2;
            actions.stop_audio();
            return CHAIN_CALLBACK_RESULT_CONTINUE_AND_REMOVE_JOB;
        }
]=])
set(select [=[
        if(i>=0){
            state.cursor=state.cursor2=i;
            state.currentHelpTextVm=state.helpTextVms+i;
            actions.sound(SOUND_SELECT,0);
            actions.process_sounds();
]=])
file(CONFIGURE OUTPUT "${game}/TitleMenus.cpp" CONTENT "#include <Menu.hpp>\n#include <Practice.hpp>\n${prefix}${control}${demo}${select}${actions}        break;\n${suffix}" @ONLY)

# thprac replaces a few sequences with shorter instructions. Register just the
# new boundaries, retaining the VM's jump validation for all other addresses.
file(READ "${game}/EclProgram.hpp" ecl)
string(REPLACE "    bool has_instruction(" [=[
    void register_practice_instruction(u32 offset);
    bool has_instruction(]=] ecl "${ecl}")
file(CONFIGURE OUTPUT "${game}/EclProgram.hpp" CONTENT "${ecl}" @ONLY)
menu_hook(EclProgram "bool EclProgram::has_instruction(" [=[
void EclProgram::register_practice_instruction(u32 offset){
    if(offset>=storage.size() || storage.size()-offset<sizeof(EclInstruction))return;
    auto i=std::lower_bound(instruction_offsets.begin(),instruction_offsets.end(),offset);
    if(i==instruction_offsets.end() || *i!=offset)instruction_offsets.insert(i,offset);
}
bool EclProgram::has_instruction(]=])

menu_hook(SpellPresentation
    "for(i32 slot:{8,9})if(!text.draw(state.spell_vms[slot],TextAlignment::Right,0x00fff0f0,0,name))return false;"
    "for(i32 slot:{8,9})state.spell_vms[slot].visible=true;"
    "if(!text.draw(state.spell_vms[7],TextAlignment::Right,0x00fff0f0,0,name))return false;"
    "if(!Th08Ctr::Menu::DrawSpellName(state.spell_vms[7],state.spell_number,state.spell_enemy_name_width))return false;"
    "state.spell_enemy_name_width=name_width(name);" "")
menu_hook(SpellDrawing
    "if(!v[7].visible)return true;" [=[if(!v[7].visible)return true;
    if(!Th08Ctr::Menu::options.boss){
        Th08Ctr::Menu::DrawModernTitle();
        return true;
    }]=])
menu_hook(GuiView
    [=[ascii.add_format({384,16,0},software(),"%.2d",seconds);]=]
    [=[if(Th08Ctr::Menu::options.boss)
        ascii.add_format({384,16,0},software(),"%.2d",seconds);
    else {
        const float top=Th08Ctr::Menu::TimerCenterY()-8;
        if(Th08Ctr::Menu::FieldLayout())
            ascii.add_format({209,top,0},software(),"%.2d",seconds);
        else {
            ascii.add_format({208,top,0},software(),"%d",seconds/10);
            ascii.add_format({220,top,0},software(),"%d",seconds%10);
        }
    }]=]
    "rect(64,(number(gui.boss_life)" "if(Th08Ctr::Menu::options.boss){rect(64,(number(gui.boss_life)"
    "const u32 color=gui.spell_seconds>=" "}const u32 color=gui.spell_seconds>=")
menu_hook(MusicRoom
    "if(pressed(4097))" "if(pressed(4097)&&state.unlocked[state.cursor])"
    "if(pressed(16384))" "if(pressed(16384)&&state.unlocked[state.selected])"
    "state.count>10?state.count-10:0" "state.count>11?state.count-11:0"
    "state.listing_offset<=state.cursor-10)state.listing_offset=state.cursor-9"
    "state.listing_offset<=state.cursor-11)state.listing_offset=state.cursor-10")

menu_hook(TitleReplays
    "std::snprintf(state.replayFilePaths[count]" [=[
        if (metadata.shot_type >= 12 || metadata.difficulty >= 5 || metadata.spell_number >= 222)
            return;
        const auto& bytes = replay.decoded();
        bool playable = false;
        for (int stage = 0; stage < 9; ++stage) {
            const auto offset = metadata.header.stage_offsets[stage];
            if (!offset) continue;
            if (offset < sizeof(metadata) || offset > bytes.size() ||
                bytes.size() - offset < sizeof(ReplayStage)) return;
            ReplayStage summary;
            std::memcpy(&summary, bytes.data() + offset, sizeof(summary));
            Th08Ctr::Menu::replayScores[count][stage] = summary.end_score * 10u;
            playable = true;
        }
        if (!playable) return;
        std::snprintf(state.replayFilePaths[count]]=]
    "if(state.replayCount>15)" "if(state.replayCount>11)"
    "state.cursor-=15" "state.cursor-=11"
    "state.cursor+=15" "state.cursor+=11"
    "if(state.cursor<0)state.cursor=9;" "if(state.cursor<0)state.cursor=8;")

menu_hook(ResultSetup
    "case RESULT_SCREEN_STATE_CHOOSING_CATEGORY:HandleCategorySelectScreen();break;"
    "case RESULT_SCREEN_STATE_CHOOSING_CATEGORY:if(Th08Ctr::Menu::RecordsBack())set_state(RESULT_SCREEN_STATE_EXITING);break;")

menu_hook(UiMenus
    "for(auto& vm:s.sprites)if(vm.visible)renderer.draw_no_rotation(vm);" ""
    "for(i32 i=0;i<count;++i)if(s.sprites[i].visible)renderer.draw_no_rotation(s.sprites[i]);" "(void)count;")

menu_hook(ResultKeyboard
    "if(s.frameTimer==10){const i16 value=" [=[if(s.frameTimer==10){
        for(int i=0;i<15;++i){
            const auto data=actions.read_replay(i);
            ReplayFile file;
            if(file.decode(data.data(),data.size()))
                std::memcpy(&s.replays[i],file.decoded().data(),sizeof(ReplayMetadata));
        }
        const i16 value=]=])
