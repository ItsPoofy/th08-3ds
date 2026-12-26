# The retail background emits all twelve slots, including zeroed positions.
# Visually empty particles still reserve effect slots; later allocations consume
# the same RNG as gameplay, so omitting them breaks recorded inputs.
function(th08_restore_background_effect file before after)
    set(input "${portable}/th08_web/cpp/game/${file}")
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${input}")
    file(READ "${input}" source)
    string(FIND "${source}" "${before}" offset)
    if(offset LESS 0)
        message(FATAL_ERROR "The retail background effect patch no longer matches ${file}")
    endif()
    string(REPLACE "${before}" "${after}" source "${source}")
    file(CONFIGURE OUTPUT "${game}/${file}" CONTENT "${source}" @ONLY)
endfunction()

th08_restore_background_effect(BackgroundScript.cpp [=[    // Draw publishes the number of valid projected sparkle positions. Unused
    // entries are zeroed and must not emit effects at the playfield origin.
    if(s.frames%3==0&&(s.frames>699||context.practice)&&s.spell_state<2)for(i32 i=0;i<12&&i<s.effect_flags;++i)actions.sparkle(s.effect_positions[i]);]=] [=[    // Empty slots are intentional: the retail effect pool still allocates them.
    if(s.frames%3==0&&(s.frames>699||context.practice)&&s.spell_state<2)for(i32 i=0;i<12;++i)actions.sparkle(s.effect_positions[i]);]=])
th08_restore_background_effect(GameplayScene.hpp
    "effect_system.spawn(62,position,1,0x20ffffff);"
    "effect_system.spawn(62,position,1,0x20ffffff)->layer=4;")

# AdjustStageEffectDrawPosition (0x428310) freezes offsets during pause and
# retry. UpdateTintedBossTrackingCameraParticle uses Background::stageTextVm.
th08_restore_background_effect(EffectSpace.hpp
    "any_boss,dialogue,transition;"
    "any_boss,paused,retrying;")
th08_restore_background_effect(GameplayScene.cpp
    "environment.dialogue=dialogue.present();environment.transition=bool(globals.game_flags&0x60);environment.tint.d3dColor=i32(globals.spell_panel_color);"
    "environment.paused=paused;environment.retrying=retrying;environment.tint=background.tint_vm.color1;")
