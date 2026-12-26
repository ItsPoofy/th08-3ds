enum class Pick { None, Difficulty, Team, Stage };
int shotFrames, member;
bool choosingShot;
int oldTeam, turnDirection, turnFrame = 8, previousLevel, levelFrame = 18;
Pick lastPick = Pick::None;

Pick CurrentPick() {
  using namespace th08;
  if (!app || !app->title.active() || app->title.modal())
    return Pick::None;
  switch (app->title.menus.state.currentScreen) {
  case TitleCurrentScreen_DifficultySelect:
  case TitleCurrentScreen_DifficultySelectPractice:
  case TitleCurrentScreen_DifficultySelectExtra:
    return Pick::Difficulty;
  case TitleCurrentScreen_CharacterSelect:
  case TitleCurrentScreen_CharacterSelectPractice:
  case TitleCurrentScreen_CharacterSelectExtra:
    return Pick::Team;
  case TitleCurrentScreen_PracticeStageSelect:
    return Pick::Stage;
  default:
    return Pick::None;
  }
}

int PickLevel() {
  if (customSelection && customExtra)
    return 4;
  const auto &state = app->title.menus.state;
  if (state.currentScreen == th08::TitleCurrentScreen_DifficultySelectExtra ||
      state.currentScreen == th08::TitleCurrentScreen_CharacterSelectExtra)
    return 4;
  return std::clamp(CurrentPick() == Pick::Difficulty
                        ? state.cursor
                        : int(app->session.display_config.difficulty),
                    0, 3);
}

unsigned PracticeStages() {
  return PracticeMask(app->title.context.character, PickLevel());
}

void SyncSelection(Pick pick) {
  if (pick != lastPick) {
    choosingShot = pick == Pick::Team && lastPick == Pick::Stage;
    shotFrames = choosingShot ? MenuFrames : 0;
    askFrames = 0;
    const int previousPlayer = app ? app->title.context.character : 0;
    member =
        choosingShot && previousPlayer >= 4 ? 1 + (previousPlayer - 4) % 2 : 0;
    turnFrame = 8;
    levelFrame = MenuFrames;
    lastPick = pick;
  }
}

void ReturnToPracticeShot() {
  returnToPracticeShot = false;
  if (!app || !app->title.active())
    return;
  auto &menus = app->title.menus;
  auto &context = app->title.context;
  context.character = setup.character;
  context.flags.isPracticeMode = true;
  context.flags.isSpellPractice = false;
  customSelection = true;
  customExtra = setup.difficulty == 4;
  menus.state.practiceState = 0;
  menus.ChangeCurrentScreen(th08::TitleCurrentScreen_CharacterSelectPractice);
  menus.state.cursor = setup.character;
  page = PracticeMode;
  cursor = 1;
  visible = transitioning = armed = false;
  SyncSelection(Pick::Team);
  choosingShot = true;
  shotFrames = MenuFrames;
  member = setup.character >= 4 ? 1 + (setup.character - 4) % 2 : 0;
}

void UpdateSelection() {
  turnFrame = std::min(turnFrame + 1, 8);
  levelFrame = std::min(levelFrame + 1, MenuFrames);
  const Pick pick = CurrentPick();
  SyncSelection(pick);
  if (pick == Pick::None)
    return;
  auto &state = app->title.menus.state;
  if (state.currentScreenState != th08::TitleCurrentScreenState_Ready)
    return;
  auto &ctx = app->title.context;
  const bool touch = pressed & KEY_TOUCH;
  touchPosition point{};
  if (touch)
    hidTouchRead(&point);
  bool accept = pressed & KEY_A;
  const bool cancel = pressed & (KEY_B | KEY_START);
  const int move =
      !!(pressed & (KEY_DOWN | KEY_RIGHT)) - !!(pressed & (KEY_UP | KEY_LEFT));
  if (pick == Pick::Difficulty) {
    if (customSelection && ctx.IsExtraUnlocked() && ((pressed & (KEY_LEFT | KEY_RIGHT)) ||
                            (touch && (point.px < 38 || point.px >= 282)))) {
      previousLevel = PickLevel();
      levelFrame = 0;
      mixer->Sound(12, 0, 0, false);
      customExtra = !customExtra;
      state.cursor = customExtra ? 0 : 1;
      selectionInput = 0;
      return;
    }
    if (customSelection && customExtra && !accept && !cancel)
      selectionInput = 0;
    if (touch) {
      const bool extra = PickLevel() == 4;
      const int y = point.py - (extra ? 110 : 38);
      if (y >= 0 && y < (extra ? 49 : 196)) {
        state.cursor = y / 49;
        selectionInput = th08::Enter;
      }
    }
    return;
  }
  if (askFrames) {
    selectionInput = 0;
    if (++askFrames < 9)
      return;
    if (move) {
      mixer->Sound(12, 0, 0, false);
      yes = !yes;
    }
    if (touch && point.py >= 114 && point.py < 160) {
      yes = point.px < 160;
      accept = true;
    }
    if (accept || cancel) {
      askFrames = 0;
      if (accept && yes &&
          (pick != Pick::Stage || (PracticeStages() & (1u << state.cursor))))
        selectionInput = th08::Enter;
      else
        mixer->Sound(11, 0, 0, false);
    }
    return;
  }
  if (pick == Pick::Team) {
    selectionInput = 0;
    const bool extra =
        state.currentScreen == th08::TitleCurrentScreen_CharacterSelectExtra;
    const auto available = [&](int t) {
      return !(extra || (customSelection && customExtra)) || ctx.IsExtraUnlockedForCharacter(t);
    };
    int team = TeamOf(std::clamp(state.cursor, 0, 11));
    shotFrames =
        std::clamp(shotFrames + (choosingShot ? 1 : -1), 0, MenuFrames);
    if (!choosingShot) {
      if (cancel) {
        selectionInput = th08::Bomb;
        return;
      }
      if (move || !available(team))
        for (int i = 0; i < 4; ++i) {
          team = Wrap(team + (move ? move : 1), 4);
          if (available(team))
            break;
        }
      if (touch && available(point.px / 80)) {
        team = point.px / 80;
        accept = true;
      }
      const int previous = TeamOf(std::clamp(state.cursor, 0, 11));
      if (previous != team) {
        oldTeam = previous;
        turnFrame = 0;
        turnDirection = move ? move : (team > previous ? 1 : -1);
        mixer->Sound(12, 0, 0, false);
      }
      state.cursor = team;
      if (accept && available(team)) {
        mixer->Sound(10, 0, 0, false);
        choosingShot = true;
        member = 0;
      }
      return;
    }
    if (cancel) {
      mixer->Sound(11, 0, 0, false);
      choosingShot = false;
      state.cursor = team;
      return;
    }
    const int choices = ctx.IsExtraUnlockedWithAllTeams() ? 3 : 1;
    if (move && choices > 1)
      mixer->Sound(12, 0, 0, false);
    member = Wrap(member + move, choices);
    if (touch && point.px >= 88 && point.px < 312 && point.py >= 36 &&
        point.py < 36 + choices * 54) {
      member = (point.py - 36) / 54;
      accept = true;
    }
    state.cursor = PlayerId(team, member);
    if (!available(state.cursor))
      return;
    if (state.currentScreen ==
        th08::TitleCurrentScreen_CharacterSelectPractice) {
      if (accept && customSelection) {
        mixer->Sound(10, 0, 0, false);
        const int difficulty = PickLevel();
        const bool sameSelection = resumePracticeSetup &&
            setup.character == state.cursor && setup.difficulty == difficulty;
        setup.character = state.cursor;
        setup.difficulty = difficulty;
        const unsigned mask = PracticeMask(setup.character, setup.difficulty);
        if (!mask)
          return;
        if (!sameSelection || !(mask & (1u << setup.stage))) {
          setup.stage = customExtra ? 8 : 0;
          while (!(mask & (1u << setup.stage)))
            ++setup.stage;
          setup.target = Target::Start;
          setup.section = setup.phase = 0;
        }
        ctx.character = state.cursor;
        app->title.menus.ChangeCurrentScreen(
            th08::TitleCurrentScreen_StartMenu);
        state.cursor = 3;
        Open(Custom, sameSelection ? customRow : 0);
        resumePracticeSetup = false;
      } else if (accept)
        selectionInput = th08::Enter;
      return;
    }
  } else {
    if (touch && point.py >= 40 && point.py < 232) {
      const int stage = (point.py - 40) / 24;
      if (PracticeStages() & (1u << stage)) {
        state.cursor = stage;
        accept = true;
      }
    }
    if (held & KEY_A)
      selectionInput = 0;
  }
  if (accept && (pick != Pick::Stage || (PracticeStages() & (1u << state.cursor)))) {
    selectionInput = 0;
    yes = false;
    mixer->Sound(10, 0, 0, false);
    askFrames = 1;
  }
}

size_t scoreStart;
void DrawPickScores(int id, bool stage) {
  Profile(id, 106, 76, .75f);
  if (Screen::layer)
    scoreStart = Screen::layer->size();
  AsciiText(106, 117, stage ? "BEST STAGE" : "BEST TOTAL", 11, gold, 1, 310);
  char value[48];
  if (stage) {
    const auto &scores = app->title.context.practice_scores[id];
    for (int i = 0; i < 8; ++i) {
      std::snprintf(value, sizeof value, "Stage %s   %09llu", stages[i],
                    ScoreDisplay::Value(scores.high_scores[i][PickLevel()]));
      AsciiText(106, 141 + 12 * i, value, 10,
                i == app->title.menus.state.cursor ? gold : white, 1, 310);
    }
    return;
  }
  const auto &list = app->results.scores.list(PickLevel(), id);
  for (int i = 0; i < 5 && i < int(list.size()); ++i) {
    const auto &entry = list[i];
    const int y = 141 + 17 * i;
    std::snprintf(value, sizeof value, "%d", i + 1);
    Label(17, y, value, 12);
    std::snprintf(value, sizeof value, "%.8s", entry.name);
    Label(63, y, value, 12, white, 72);
    std::snprintf(value, sizeof value, "%09llu",
                  ScoreDisplay::Value(entry.score, entry.retries));
    Label(151, y, value, 12, white, 92);
  }
}

void DrawConfirmation(float fade, bool selectedYes) {
  const bool jp = options.japanese;
  const auto &sheet = jp ? Art::pauseJaList : Art::pauseUsList;
  Screen::Solid(0, 0, 0, 320, 240, Rgba(0, 0, 0, int(217 * fade)));
  Tile(sheet[4], 160, 76, .86f, int(255 * fade), true);
  for (int i = 0; i < 2; ++i) {
    const bool selected = selectedYes == (i == 0);
    Tile(sheet[7 + i], 100 + 120 * i, selected ? 126 : 128,
         selected ? .9f : .83f, int(fade * (selected ? 255 : 179)), true);
  }
}

void DrawConfirmation() {
  DrawConfirmation(PanelBackdropOpacity(std::min(9, askFrames) * 15 / 9), yes);
}

bool DrawSelection(bool top) {
  const Pick pick = CurrentPick();
  if (pick == Pick::None)
    return false;
  const auto &state = app->title.menus.state;
  const bool jp = options.japanese;
  const int index = PickLevel() + (jp ? 5 : 0);
  const bool difficulty = pick == Pick::Difficulty;
  const bool stage = pick == Pick::Stage;
  const int id =
      std::clamp(stage ? app->title.context.character : state.cursor, 0, 11);
  const int team = TeamOf(id);
  const float progress = stage ? 1 : SlideProgress(shotFrames);
  const float turn = turnFrame / 8.f;
  const float weight = turn * turn * (3 - 2 * turn);
  const float levelProgress = SlideProgress(levelFrame);
  if (top)
    Tile(Art::selection, 0, 0);
  else
    Background(1);
  Screen::Solid(0, 0, 0, top ? 400 : 320, 240, Rgba(9, 4, 28, top ? 89 : 140));
  if (top) {
    if (difficulty) {
      if (levelProgress < 1) {
        const int old = previousLevel + (jp ? 5 : 0);
        Tile(Art::pick_titleList[old], 200, 5, 1,
             int(255 * (1 - levelProgress)), true);
        Tile(Art::pick_descList[old], 200, 107, 1,
             int(255 * (1 - levelProgress)), true);
      }
      Tile(Art::pick_titleList[index], 200, 5, 1, int(255 * levelProgress),
           true);
      Tile(Art::pick_descList[index], 200, 107, 1, int(255 * levelProgress),
           true);
    } else {
      const auto shadow = Rgba(11, 3, 27, 172);
      const auto clear = Rgba(11, 3, 27, 0);
      Screen::Rectangle(0, 0, 0, 310, 240, shadow, clear, shadow, clear);
      if (weight < 1)
        TeamArt(oldTeam, 302 - turnDirection * 74 * weight, 119, 1,
                int(255 * (1 - weight)));
      TeamArt(id, 302 + turnDirection * 74 * (1 - weight), 119, 1,
              int(255 * weight));
      Tile(Art::pick_titleList[index], 103 + 3 * progress, 5, .64f, 255, true);
      if (progress < 1)
        Tile(jp ? Art::jpTeamList[team] : Art::pick_teamList[team],
             12 - 320 * progress, 53, 1, int(255 * (1 - progress)));
      if (progress == 1)
        DrawPickScores(id, stage);
    }
    return true;
  }
  if (difficulty) {
    const auto cards = [&](int level, float x, float opacity) {
      const bool extra = level == 4;
      for (int i = extra ? 4 : 0; i < (extra ? 5 : 4); ++i)
        Tile(Art::pick_cardList[i + (jp ? 5 : 0)], x,
             extra ? 106.5f : 38 + 49 * i, 1,
             int((i == level ? 255 : 195) * opacity), true);
    };
    const int distance = PickLevel() == 4 ? 320 : -320;
    if (levelProgress < 1)
      cards(previousLevel, 160 - distance * levelProgress, 1 - levelProgress);
    cards(PickLevel(), 160 + distance * (1 - levelProgress), levelProgress);
    if (customSelection && app->title.context.IsExtraUnlocked()) {
      Arrow(22, 130, -1);
      Arrow(298, 130);
    }
  } else if (stage) {
    for (int i = 0; i < 8; ++i) {
      char name[24];
      std::snprintf(name, sizeof name, "Stage %s", stages[i]);
      AsciiText(
          160, 51 + i * 24, name, 14,
          i == state.cursor
              ? gold
              : Rgba(255, 250, 255, (PracticeStages() & (1u << i)) ? 140 : 71),
          1, 155);
    }
  } else {
    for (int i = 0; i < 4; ++i) {
      const float slot = i == team ? i * (1 - progress)
                         : i == 0  ? team * progress
                                   : i;
      const int x = std::lround(slot * 80);
      const float blend = i == team ? weight : i == oldTeam ? 1 - weight : 0;
      if (blend < 1)
        Tile(Art::columnList[i], x, 0);
      if (blend > 0)
        Tile(Art::columnList[i + 4], x, 0, 1, int(255 * blend));
      Tile(jp ? Art::pick_jpTeamNameList[i] : Art::pick_teamNameList[i], x + 40,
           208, .94f, int(128 + 127 * blend), true);
    }
    if (progress > 0) {
      const int x = 200 + int(320 * (1 - progress));
      const auto clear = Rgba(16, 9, 29, 0);
      const auto shade = Rgba(16, 9, 29, int(144 * progress));
      Screen::Rectangle(x - 124, 0, 0, 72, 240, clear, shade, clear, shade);
      Screen::Solid(x - 52, 0, 0, 172, 240, shade);
      const int choices =
          app->title.context.IsExtraUnlockedWithAllTeams() ? 3 : 1;
      for (int i = 0; i < choices; ++i) {
        const int y = 36 + 54 * i + (i ? 12 : 22);
        Profile(PlayerId(team, i), x, y, .75f,
                int(progress * (member == i ? 255 : 166)));
        if (i)
          Tile(Art::sideList[(jp ? 8 : 0) + team * 2 + i - 1], x, y + 12.5f, 1,
               int(progress * (member == i ? 255 : 166)), true);
        if (member == i)
          Arrow(x - 102, y);
      }
    }
  }
  const int prompt =
      difficulty ? 0
      : stage    ? 3
      : choosingShot && state.currentScreen ==
                            th08::TitleCurrentScreen_CharacterSelectPractice
          ? 2
          : 1;
  Tile(jp ? Art::promptJaList[prompt] : Art::pick_promptList[prompt], 160, 1,
       .75f, 255, true);
  if (askFrames)
    DrawConfirmation();
  return true;
}
