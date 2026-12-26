include("${CMAKE_CURRENT_LIST_DIR}/GeneratedSourcePatch.cmake")

th08_patch_generated(EclEmitter.cpp ""
[=[
    }else if(op==107)vm.flags|=0x20000;
    else if(op==108)vm.flags&=~0x20000u;
    else if(op==109){vm.emitter.position={Scalar::add(vm.resolved_position.x,vm.emission_offset.x),Scalar::add(vm.resolved_position.y,vm.emission_offset.y),Scalar::add(vm.resolved_position.z,vm.emission_offset.z)};if(globals.bullet_actions)globals.bullet_actions->emit(vm.emitter);}
    else if(op==110){vm.emission_offset.x=f(0);vm.emission_offset.y=f(1);vm.emission_offset.z=0;}
    else if(op==111){const i32 slot=n(0);if(slot<0||slot>=18){vm.invalid=true;return false;}auto& ex=vm.emitter.extras[slot];ex.flags=u32(n(1));ex.mode=n(2);ex.integer_a=n(3);ex.integer_b=n(4);ex.float_a=f(5);ex.float_b=f(6);}
]=]
[=[
    }else if(op==107)vm.flags|=0x20000;
    else if(op==108)vm.flags&=~0x20000u;
    // Original SHOOT_NOW (0x41b8a0) uses the enemy-local position,
    // unlike regular pattern instructions which use world position.
    else if(op==109){vm.emitter.position={Scalar::add(vm.position.x,vm.emission_offset.x),Scalar::add(vm.position.y,vm.emission_offset.y),Scalar::add(vm.position.z,vm.emission_offset.z)};if(globals.bullet_actions)globals.bullet_actions->emit(vm.emitter);}
    else if(op==110){vm.emission_offset.x=f(0);vm.emission_offset.y=f(1);vm.emission_offset.z=0;}
    else if(op==111){const i32 slot=n(0);if(slot<0||slot>=18){vm.invalid=true;return false;}auto& ex=vm.emitter.extras[slot];ex.flags=u32(n(1));ex.mode=n(2);ex.integer_a=n(3);ex.integer_b=n(4);ex.float_a=f(5);ex.float_b=f(6);}
]=])

th08_patch_generated(EclVm.cpp ""
[=[
    u32 args[6]{};const u32 count=instruction.size<12?0:(instruction.size-12)/4;
    for(u32 i=0;i<count&&i<6;++i)args[i]=raw_arg(instruction,i);
    switch(instruction.opcode){
    case 95:for(auto& enemy:globals.enemies)enemy.active=0;break;
    case 162:globals.clear_bullets();break;
    case 128:globals.spell_flags|=1u;break;
    case 148:globals.boss_lives=vm.operand_int(instruction,0);break;
    case 147:globals.stage_interrupt=vm.operand_int(instruction,0);break;
    case 152:globals.bullet_rank=u32(vm.operand_int(instruction,0));break;
    case 176:globals.player_nullified=1;break;
    default:break;
    }
    if(globals.combat){
        switch(instruction.opcode){
        case 95:globals.combat->clear_enemies();break;
        case 162:globals.combat->cancel_bullets();break;
        case 141:case 142:case 143:case 144:globals.combat->spawn_item(CombatItem::Point,vm.position);break;
        default:break;
        }
    }
]=]
[=[
    u32 args[6]{};const u32 count=instruction.size<12?0:(instruction.size-12)/4;
    for(u32 i=0;i<count&&i<6;++i)args[i]=raw_arg(instruction,i);
    // Full gameplay's dispatch has already applied the instruction. The
    // old lightweight runtime mirrors these actions only when no scene owns
    // them. Re-resolving a live operand here can advance RNG a second time.
    if(!globals.scene_actions){
        switch(instruction.opcode){
        case 95:for(auto& enemy:globals.enemies)enemy.active=0;break;
        case 162:globals.clear_bullets();break;
        case 128:globals.spell_flags|=1u;break;
        case 148:globals.boss_lives=vm.operand_int(instruction,0);break;
        case 147:globals.stage_interrupt=vm.operand_int(instruction,0);break;
        case 152:globals.bullet_rank=u32(vm.operand_int(instruction,0));break;
        case 176:globals.player_nullified=1;break;
        default:break;
        }
        if(globals.combat){
            switch(instruction.opcode){
            case 95:globals.combat->clear_enemies();break;
            case 162:globals.combat->cancel_bullets();break;
            case 141:case 142:case 143:case 144:globals.combat->spawn_item(CombatItem::Point,vm.position);break;
            default:break;
            }
        }
    }
]=])

th08_patch_generated(EclVm.cpp ""
[=[

bool EclExecutor::call(EclVm& vm,const EclInstruction& instruction,i32 subroutine){
    auto& context=vm.context();const i32 sub=i16(subroutine);auto* entry=vm.program?vm.program->sub(sub):nullptr;
    if(!entry){vm.invalid=true;return false;}
    if(!(vm.flags&0x4000000)){
]=]
[=[

bool EclExecutor::call(EclVm& vm,const EclInstruction& instruction,i32 subroutine){
    auto& context=vm.context();const i32 sub=i16(subroutine);
    auto* next=reinterpret_cast<EclInstruction*>(const_cast<u8*>(reinterpret_cast<const u8*>(&instruction))+instruction.size);
    // Original CallEclSub(negative) leaves the context's subroutine and
    // clocks unchanged; CallSubOnEnemy has already advanced currentInstr.
    auto* entry=sub<0?next:(vm.program?vm.program->sub(sub):nullptr);
    if(!entry){vm.invalid=true;return false;}
    if(!(vm.flags&0x4000000)){
]=])

th08_patch_generated(EclVm.cpp ""
[=[
        std::memcpy(saved.interpolations,context.interpolations,sizeof(context.interpolations));
        saved.native_callback=context.native_callback;saved.native_instruction=context.native_instruction;
        context.call_stack[vm.scratch_depth]=reinterpret_cast<EclInstruction*>(const_cast<u8*>(reinterpret_cast<const u8*>(&instruction))+instruction.size);
        if(vm.scratch_depth<15)++vm.scratch_depth;
    }
    context.instruction=entry;context.branch_instruction=entry;context.branched=true;context.subroutine=sub;context.timer.set(0);context.wait_timer.set(0);
    for(u32 n=0;n<4;++n){context.locals.integer_arguments[n]=globals.integer_arguments[n];context.locals.float_arguments[n]=globals.float_arguments[n];}
    return true;
]=]
[=[
        std::memcpy(saved.interpolations,context.interpolations,sizeof(context.interpolations));
        saved.native_callback=context.native_callback;saved.native_instruction=context.native_instruction;
        context.call_stack[vm.scratch_depth]=next;
        if(vm.scratch_depth<15)++vm.scratch_depth;
    }
    context.instruction=entry;context.branch_instruction=entry;context.branched=true;
    if(sub>=0){context.subroutine=sub;context.timer.set(0);context.wait_timer.set(0);}
    for(u32 n=0;n<4;++n){context.locals.integer_arguments[n]=globals.integer_arguments[n];context.locals.float_arguments[n]=globals.float_arguments[n];}
    return true;
]=])
