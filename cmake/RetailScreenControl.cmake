# The original Supervisor, ECL callback 30, ScreenEffect and title/results
# transitions share g_ScreenEffectCounter. Callback 26's scripted freeze is
# also shared by GUI, player, bullets, enemies and shake. Use the native scene's
# existing fields, not a second unrelated counter or unused time-stopped flag.


# Runtime.cmake and GameplayBugFixes.cmake perform deferred edits of
# GameApplication.cpp; preserve their exact preimages before applying ours.
function(th08_retail_screen_control)
th08_patch_generated(SupervisorFrame.hpp ""
    "JobResult update();" "JobResult update(i32* shared_screen_counter=nullptr);")
th08_patch_generated(SupervisorFrame.cpp ""
    "JobResult SupervisorFrame::update(){" "JobResult SupervisorFrame::update(i32* shared_screen_counter){"
    "if(state.screen_effect_counter)state.screen_effect_counter=wrapping_sub(state.screen_effect_counter,1);"
    [=[auto& counter=shared_screen_counter?*shared_screen_counter:state.screen_effect_counter;
    if(counter)counter=wrapping_sub(counter,1);]=])

th08_patch_generated(GameApplication.cpp ""
    "bool GameApplication::enter_title(bool replay_finished){" [=[bool GameApplication::enter_title(bool replay_finished){
    game.screen_counter=0;]=]
    "bool GameApplication::enter_results(bool from_game){title.detach();" "bool GameApplication::enter_results(bool from_game){game.screen_counter=0;title.detach();"
    "screen.context.terminating=!running;" [=[screen.context.terminating=game.screen_counter!=0;
    screen.context.frozen=game_attached&&bool(game.globals.game_flags&1024);
    screen.context.shake_disabled=game_attached&&bool(game.globals.paused);]=]
    "const auto result=supervisor.update();" "const auto result=supervisor.update(&game.screen_counter);"
    "if(Th08Ctr::Practice::active)return true;auto context=game_attached?result_context():last_game;"
    "if(Th08Ctr::Practice::active)return true;game.screen_counter=0;auto context=game_attached?result_context():last_game;")

th08_patch_generated(GameplayScene.hpp ""
    "bool time_stopped=false,paused=false,retrying=false;" "bool paused=false,retrying=false;")
th08_patch_generated(GameplayScene.cpp ""
    "gui_context.time_stopped=time_stopped;" "gui_context.time_stopped=globals.paused!=0;"
    "screen.context.frozen=bool(globals.game_flags&1024);screen.context.paused=paused;"
    [=[screen.context.frozen=bool(globals.game_flags&1024);
    screen.context.shake_disabled=globals.paused!=0;screen.context.terminating=screen_counter!=0;screen.context.paused=paused;]=]
    "time_stopped=false;ascii.state.blindness_color=0;" "ascii.state.blindness_color=0;")
endfunction()
cmake_language(DEFER CALL th08_retail_screen_control)
