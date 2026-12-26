SwkbdCallbackResult ValidateName(void *, const char **message, const char *text,
                                 size_t length) {
  // Score and replay files store eight single-byte glyphs, not UTF-8 names.
  for (size_t i = 0; i < length && text[i]; i++)
    if (static_cast<unsigned char>(text[i]) < 32 ||
        static_cast<unsigned char>(text[i]) > 126) {
      *message = "Use letters, numbers or standard symbols.";
      return SWKBD_CALLBACK_CONTINUE;
    }
  return SWKBD_CALLBACK_OK;
}
static bool InputName(Render &renderer, char (&name)[9], const char *hint) {
  char text[9]{};
  std::memcpy(text, name, 8);
  for (int i = 7; i >= 0 && text[i] == ' '; --i)
    text[i] = 0;
  SwkbdState keyboard;
  swkbdInit(&keyboard, SWKBD_TYPE_WESTERN, 2, 8);
  swkbdSetFeatures(&keyboard, SWKBD_DARKEN_TOP_SCREEN | SWKBD_DEFAULT_QWERTY);
  swkbdSetHintText(&keyboard, hint);
  swkbdSetInitialText(&keyboard, text);
  swkbdSetButton(&keyboard, SWKBD_BUTTON_LEFT, "Cancel", false);
  swkbdSetButton(&keyboard, SWKBD_BUTTON_RIGHT, "OK", true);
  swkbdSetValidation(&keyboard, SWKBD_ANYTHING, SWKBD_FILTER_CALLBACK, 0);
  swkbdSetFilterCallback(&keyboard, ValidateName, nullptr);
  // Result input runs between the preceding swap and the next BeginFrame.
  if (!renderer.PrepareForApplet())
    return false;
  const auto button = swkbdInputText(&keyboard, text, sizeof(text));
  hidScanInput();
  pressed = held = repeat = 0;
  if (button != SWKBD_BUTTON_CONFIRM)
    return false;
  std::memset(name, ' ', 8);
  std::memcpy(name, text, std::strlen(text));
  name[8] = 0;
  return true;
}

void ResultInput(Render &renderer) {
  using namespace th08;
  if (!app || !app->results.active())
    return;
  auto &s = app->results.controls.state;
  const bool score =
      s.currentState == RESULT_SCREEN_STATE_WRITING_HIGHSCORE_NAME;
  if (score || s.currentState == RESULT_SCREEN_STATE_WRITING_REPLAY_NAME) {
    selectionInput = 0;
    if (s.frameTimer < (score ? 10 : 30))
      return;
    auto &name = score ? s.hscr.name : s.lastName;
    const bool accepted =
        InputName(renderer, name, score ? "Score name" : "Replay name");
    s.selectedCharacter = 95;
    selectionInput = accepted || score ? th08::Enter : th08::Menu;
    return;
  }
  if (!(pressed & KEY_TOUCH))
    return;
  touchPosition point{};
  hidTouchRead(&point);
  if ((s.currentState == RESULT_SCREEN_STATE_SAVE_REPLAY_QUESTION ||
       s.currentState == RESULT_SCREEN_STATE_OVERWRITE_REPLAY_FILE) &&
      s.frameTimer >= 20 && point.py >= 110 && point.py < 170 &&
      point.px >= 40 && point.px < 280) {
    s.cursor = point.px >= 160;
    selectionInput = th08::Enter;
  }
}

void FinalStats() {
  const auto &ctx = app->results.controls.context;
  const auto &n = app->session.numbers;
  Tile(Art::finalStats, 34, 42.5f, .75f);
  char values[8][32];
  std::snprintf(values[0], 32, "%llu",
                ScoreDisplay::Value(n.display_score, n.retries));
  std::snprintf(values[1], 32, "%s",
                difficulties[std::clamp(ctx.difficulty, 0, 4)]);
  const float total = ctx.difficulty < 4 ? 195559.f : 80000.f;
  const float ratio = (th08::Extended::from_int(ctx.total_game_frames) / th08::number(total)).to_float();
  const float completion = ScoreDisplay::Completion(ratio, bool(ctx.flags & 16));
  std::snprintf(values[2], 32, "%.2f%%", (th08::number(completion) * th08::number(100)).to_double());
  std::snprintf(values[3], 32, "%d", int(n.retries));
  std::snprintf(values[4], 32, "%d", int(n.deaths));
  std::snprintf(values[5], 32, "%d", int(n.bombs_used));
  std::snprintf(values[6], 32, "%d", int(n.captured_spells));
  const double rate =
      ctx.total_frames ? double(ctx.rendered_frames) / ctx.total_frames : 1;
  std::snprintf(values[7], 32, "%.2f%%",
                100 * std::clamp(2 - 2 * rate, 0., 1.));
  for (int i = 0; i < 8; ++i)
    Text(288, 66 + std::lround(16.5 * i), values[i], 14.f / 21, white, 2, 107);
}

void SaveSlots(bool naming, bool overview) {
  const auto &s = app->results.controls.state;
  const int slot = std::clamp(s.selectedReplay, 0, 14);
  const auto &ctx = app->results.controls.context;
  if (overview) {
    const int player = std::clamp(ctx.character, 0, 11);
    if (player < 4)
      TeamArt(player, 343, 128, .26f / .42f);
    else
      Tile(Art::portraitList[player - 4], 265, 47);
    ReplayTable(s.replays, nullptr, 15, 0);
    return;
  }
  Tile(Crop(options.japanese ? Art::t2 : Art::replayEn, 0, 0, 256, 32), 55, 3,
       .7f);
  Label(144, 30, "Replay", 11);
  const int xs[]{68, 120, 190, 282};
  const char *headers[]{"No.", "Name", "Player", "Score"};
  for (int i = 0; i < 4; ++i)
    Label(xs[i], 50, headers[i], 11, rose);
  Rule(58, 58, 330);
  const int firstSlot = std::clamp(slot - 5, 0, 4);
  for (int i = firstSlot; i < firstSlot + 11; ++i) {
    const int y = 70 + 15 * (i - firstSlot);
    const auto &record = s.replays[i];
    const bool editing = naming && i == slot;
    const bool valid =
        record.header.magic == th08::fourcc('T', '8', 'R', 'P') &&
        (record.header.version & 0xfff) == 6 && record.shot_type < 12;
    const u32 color = i == slot ? white : dim;
    if (i == slot)
      Arrow(49, y);
    char value[32];
    std::snprintf(value, sizeof value, "%02d", i + 1);
    Label(68, y, value, 10, color, 20);
    std::snprintf(value, sizeof value, "%.8s",
                  editing ? s.lastName
                  : valid ? record.player_name
                          : "--------");
    Label(120, y, value, 10, color, 64);
    if (!editing && !valid)
      continue;
    Label(190, y,
          recordNames[editing ? std::clamp(ctx.character, 0, 11)
                              : record.shot_type],
          10, color, 68);
    std::snprintf(
        value, sizeof value, "%llu",
        ScoreDisplay::Value(editing ? app->session.numbers.score : record.spell_score));
    Label(282, y, value, 10, color, 94);
  }
}

bool DrawResults(bool top) {
  using namespace th08;
  if (!app || !app->results.active())
    return false;
  const auto &s = app->results.controls.state;
  const auto state = s.currentState;
  if (state < RESULT_SCREEN_STATE_WRITING_HIGHSCORE_NAME ||
      state > RESULT_SCREEN_STATE_STATS_TO_SAVE_TRANSITION)
    return false;
  const bool score = state == RESULT_SCREEN_STATE_WRITING_HIGHSCORE_NAME;
  const bool stats = state == RESULT_SCREEN_STATE_STATS_SCREEN ||
                     state == RESULT_SCREEN_STATE_STATS_TO_SAVE_TRANSITION;
  const bool naming = state == RESULT_SCREEN_STATE_WRITING_REPLAY_NAME;
  const bool blocked = state == RESULT_SCREEN_STATE_CANT_SAVE_REPLAY;
  const bool overview =
      state == RESULT_SCREEN_STATE_SAVE_REPLAY_QUESTION || blocked;
  if (top)
    Tile(score || stats ? Art::records : Art::selection, 0, 0);
  else
    Background(score || stats ? 2 : 1);
  if (top) {
    if (score)
      DrawBoard(std::clamp(s.selectedDifficulty, 0, 4),
                std::clamp(s.selectedHighScoreCharacter, 0, 11));
    else if (stats)
      FinalStats();
    else
      SaveSlots(naming, overview);
    return true;
  }
  const auto &sheet = options.japanese ? Art::saveJaList : Art::saveUsList;
  if (score)
    Text(160, 111, "Score name", 18.f / 21, white, 1);
  else if (blocked) {
    const bool continued = app->session.numbers.retries;
    Tile(sheet[continued ? 3 : 6], 160, 76, 1, 255, true);
    Text(160, 131,
         continued ? "A continue was used" : "Slow mode or unstable frame rate",
         11.f / 21, rose, 1);
  } else if (overview || state == RESULT_SCREEN_STATE_OVERWRITE_REPLAY_FILE) {
    Tile(sheet[overview ? 0 : 5], 160, 76, 1, 255, true);
    for (int i = 0; i < 2; ++i) {
      const bool selected = s.cursor == i;
      Tile(sheet[1 + i], 100 + 120 * i, selected ? 126 : 128,
           selected ? 1.08f : 1, selected ? 255 : 179, true);
    }
  } else if (!stats) {
    const int slot = std::clamp(s.selectedReplay, 0, 14);
    Text(160, 69, naming ? "Replay name" : "Choose a slot", 15.f / 21, white,
         1);
    char value[24];
    const auto &record = s.replays[slot];
    std::snprintf(value, sizeof value, "%.8s",
                  naming                ? s.lastName
                  : record.header.magic ? record.player_name
                                        : "--------");
    Text(160, 116, value, 17.f / 21, white, 1);
    std::snprintf(value, sizeof value, "No.%02d", slot + 1);
    Text(160, 142, value, 12.f / 21, dim, 1);
  }
  return true;
}
