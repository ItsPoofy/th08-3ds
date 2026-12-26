# SetAndExecuteScriptIdx preserves the VM position and text dimensions.
# Only Sakuya's ExecuteAnmIdx calls clear those fields before script startup.


th08_patch_generated(PlayerBombPatterns.hpp ""
    "virtual void animation(AnmVm&,i32 script,bool effect_bank)=0;"
    "virtual void animation(AnmVm&,i32 script,bool effect_bank,bool reset_position=false)=0;")
th08_patch_generated(PlayerScene.hpp ""
    "void animation(AnmVm& vm,i32 script,bool effect)override{s.failed|=!s.library.start(effect?6:5,script,vm,s.animations);}"
    "void animation(AnmVm& vm,i32 script,bool effect,bool reset_position)override{s.failed|=!s.library.start(effect?6:5,script,vm,s.animations,reset_position);}")
th08_patch_generated(PlayerBombSakuya.cpp ""
    "actions.animation(o.animation[0],last?20:22,false);"
    "actions.animation(o.animation[0],last?20:22,false,true);"
    "actions.animation(o.animation[0],21,false);"
    "actions.animation(o.animation[0],21,false,true);"
    "actions.animation(o.animation[0],23,false);"
    "actions.animation(o.animation[0],23,false,true);")
