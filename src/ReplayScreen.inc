bool ReplayVisible() {
  return app && app->title.active() && !app->title.modal() &&
         app->title.menus.state.currentScreen ==
             th08::TitleCurrentScreen_Replay;
}

struct ReplayGrid {
  int stages[9]{}, count = 0, rows, divider, top, slowdown;
  explicit ReplayGrid(const th08::ReplayMetadata &metadata) {
    for (int i = 0; i < 9; ++i)
      if (metadata.header.stage_offsets[i])
        stages[count++] = i;
    rows = count > 3 ? (count + 1) / 2 : std::max(count, 1);
    const int height = (rows - 1) * 16 + 14;
    divider = std::max(172, (125 + height) / 4 * 4);
    const int gap = std::clamp(divider - 118 - height, 4, 16);
    top = 107 + (divider - 118 - height - gap) / 2;
    slowdown = top + height + gap;
  }
};

int touchedStage = -1;
void ReplayInput() {
  if (!ReplayVisible()) {
    touchedStage = -1;
    return;
  }
  auto &s = app->title.menus.state;
  if (!s.replayCount || s.selectedReplay < 0 ||
      s.selectedReplay >= s.replayCount)
    return;
  const auto &record = s.replays[s.selectedReplay];
  if (s.currentScreenState == 2 && touchedStage >= 0) {
    if (record.header.stage_offsets[touchedStage])
      s.cursor = touchedStage;
    touchedStage = -1;
  }
  if (s.currentScreenState == 2 && (pressed & (KEY_LEFT | KEY_RIGHT))) {
    const ReplayGrid grid(record);
    for (int i = 0; i < grid.count; ++i) {
      if (grid.stages[i] != s.cursor)
        continue;
      int next = Wrap(i + (pressed & KEY_LEFT ? -1 : 1), grid.count);
      if (grid.count > 3)
        next = i < grid.rows ? std::min(grid.count - 1, i + grid.rows)
                             : i - grid.rows;
      if (s.cursor != grid.stages[next]) mixer->Sound(12,0,0,false);
      s.cursor = grid.stages[next];
      selectionInput = 0;
      break;
    }
  }
  if (s.currentScreenState == 3 && (pressed & (KEY_LEFT | KEY_RIGHT)))
    selectionInput = pressed & KEY_LEFT ? th08::Up : th08::Down;
  if (!(pressed & KEY_TOUCH))
    return;
  touchPosition touch{};
  hidTouchRead(&touch);
  if (s.currentScreenState == 3) {
    if (touch.py >= 190) {
      s.cursor =
          std::min(record.spell_number < 0 ? 2 : 1, int(touch.px * 3 / 320));
      selectionInput = th08::Enter;
    }
    return;
  }
  if (s.currentScreenState == 1 && touch.py < 42) {
    selectionInput = touch.px < 160 ? th08::Up : th08::Down;
    return;
  }
  const ReplayGrid grid(record);
  if (touch.py >= grid.divider && touch.px >= 112 && touch.px < 208)
    selectionInput = th08::Enter;
  const int offset = touch.py - grid.top + 8;
  if (offset < 0 || offset >= grid.rows * 16)
    return;
  const int index =
      offset / 16 + (grid.count > 3 && touch.px >= 160 ? grid.rows : 0);
  if (index >= grid.count)
    return;
  if (s.currentScreenState == 1) {
    touchedStage = grid.stages[index];
    selectionInput = th08::Enter;
  } else if (s.currentScreenState == 2)
    s.cursor = grid.stages[index];
}

void ReplayTable(const th08::ReplayMetadata *entries, const char (*numbers)[8],
                 int count, int index) {
  char text[40];
  const bool jp = options.japanese;
  Tile(Crop(jp ? Art::t2 : Art::replayEn, 0, 0, 256, 32), 55, 3, .7f);
  Label(144, 30, "Replay", 11);
  const char *headers[]{"No.", "Name", "Date", "Player", "Rank / No."};
  const int centers[]{30, 73, 120, 170, 240};
  constexpr int widths[]{26, 49, 35, 54, 55};
  for (int i = 0; i < 5; ++i)
    Label(centers[i], 50, headers[i], captionSize, rose, widths[i]);
  Rule(18, 58, 272);
  const int firstRow = std::clamp(index - 5, 0, std::max(0, count - 11));
  const char *teams[]{"Rm & Yk", "Ms & Al", "Sk & Rr", "Ym & Yy"};
  for (int i = firstRow; i < std::min(count, firstRow + 11); ++i) {
    const auto &r = entries[i];
    const int y = 70 + (i - firstRow) * 15;
    const u32 color = i == index ? white : dim;
    if (i == index)
      Arrow(8, y);
    char slot[8];
    std::snprintf(slot, sizeof slot, "%02d", i + 1);
    const auto *number = numbers ? numbers[i] : slot;
    Label(30, y, number[0] == 'N' ? number + 3 : number, 9, color, 26);
    if (r.header.magic != th08::fourcc('T', '8', 'R', 'P') ||
        r.shot_type >= 12 || r.difficulty >= 5) {
      Label(73, y, "--------", 9.5f, color, 49);
      continue;
    }
    std::snprintf(text, sizeof text, "%.8s", r.player_name);
    Label(73, y, text, 9.5f, color, 49);
    std::snprintf(text, sizeof text, "%.5s", r.date);
    Label(120, y, text, 9.5f, color, 35);
    Label(170, y, r.shot_type < 4 ? teams[r.shot_type] : shots[r.shot_type],
          9.5f, color, 54);
    if (r.spell_number >= 0 && r.spell_number < 222) {
      std::snprintf(text, sizeof text, "No.%03d", int(r.spell_number) + 1);
      Label(240, y, text, 9.5f, color, 55);
    } else
      Label(240, y, difficulties[r.difficulty], 9.5f, color, 55);
  }
}

bool DrawReplay(bool top) {
  if (!ReplayVisible())
    return false;
  const auto &s = app->title.menus.state;
  const bool jp = options.japanese;
  const int count = std::clamp(s.replayCount, 0, 60);
  const int index = std::clamp(s.selectedReplay, 0, std::max(count - 1, 0));
  if (top)
    Tile(Art::selection, 0, 0);
  else
    Background(1);
  Screen::Solid(0, 0, 0, top ? 400 : 320, 240, Rgba(9, 4, 28, 140));
  char text[40];
  if (top) {
    ReplayTable(s.replays, s.replayNumbers, count, index);
    return true;
  }
  if (!count) {
    Label(160, 120, "No replays", 14);
    return true;
  }
  const auto &record = s.replays[index];
  const bool modes = s.currentScreenState == 3;
  const bool picking = s.currentScreenState == 2;
  if (!picking && !modes && count > 1) {
    Arrow(10, 23, -1);
    Arrow(304, 23);
  }
  const int player = record.shot_type;
  const char *number = s.replayNumbers[index];
  std::snprintf(text, sizeof text, "Replay No.%s",
                number[0] == 'N' ? number + 3 : number);
  Label(84, 23, text, 12, gold, 112);
  Rule(148, 23, 218);
  std::snprintf(text, sizeof text, "%.5s", record.date);
  Label(259, 23, text, 14, dim, 66);
  std::snprintf(text, sizeof text, "%.8s", record.player_name);
  Label(160, 43, text, 16);
  Label(77, 65, shots[TeamOf(player)], 13, rose, 76);
  Label(160, 65, player < 4 ? "Team" : shots[player], 13, rose, 76);
  Label(243, 65, difficulties[record.difficulty], 13, gold, 76);
  const ReplayGrid grid(record);
  const bool spell = record.spell_number >= 0 && record.spell_number < 222;
  if (spell) {
    // Retail replay details use spell number, score and card name for a
    // practice replay. Preserve the selectable stage grid beneath them.
    std::snprintf(text, sizeof text, "No.%03d", int(record.spell_number) + 1);
    Label(64, 85, text, 11, gold, 80);
    std::snprintf(text, sizeof text, "%llu", ScoreDisplay::Value(record.spell_score));
    Label(240, 85, text, 11, gold, 112);
    const auto title = SpellTitle(record.spell_number);
    const float available = float(grid.top - 7 - 92);
    const float scale = std::min({1.f, 276.f / title.w, available / title.h});
    Tile(title, 160, 92 + (available - title.h * scale) / 2, scale, 255, true);
  } else {
    Label(51, 85, "Stage", 11, picking ? gold : dim);
    Rule(76, 85, 292);
  }
  for (int j = 0; j < grid.count; ++j) {
    const int stage = grid.stages[j];
    const int y = grid.top + (j % grid.rows) * 16;
    const int center = grid.count <= 3 ? 160 : j >= grid.rows ? 226 : 94;
    const bool active = (picking || modes) &&
                        stage == (modes ? s.selectedReplayStage : s.cursor);
    const u32 color = (picking || modes) && !active ? dim : white;
    const int start = j / grid.rows * grid.rows;
    int width = 0;
    for (int k = start; k < std::min(grid.count, start + grid.rows); ++k) {
      const int digits = std::snprintf(text, sizeof text, "%llu",
                                       ScoreDisplay::Value(replayScores[index][grid.stages[k]]));
      width = std::max(width, std::min(90, digits * 12));
    }
    const int left = center - (width + 24) / 2;
    if (active)
      Arrow(left - 11, y);
    Label(left + 6, y, stage == 8 ? "EX" : stages[stage], 13, color, 22);
    std::snprintf(text, sizeof text, "%llu", ScoreDisplay::Value(replayScores[index][stage]));
    Label(center + 12, y, text, 13, color, width);
  }
  if (jp)
    Tile(Art::replayJaList[0], 112, grid.slowdown - 12, 1, 255, true);
  else
    Text(112, grid.slowdown - 7, "Slowdown", 14.f / 21, rose, 1, 86);
  std::snprintf(text, sizeof text, "%.3f%%", double(record.lag));
  Label(208, grid.slowdown, text, 14, white, 86);
  Rule(28, grid.divider, 292);
  const char *names[]{"Normal", "Slowdown", "Boss", "Play"};
  for (int i = modes ? 0 : 3; i < (modes ? record.spell_number < 0 ? 3 : 2 : 4);
       ++i) {
    const int x = modes ? (2 * i + 1) * 320 / 6 : 160;
    if (jp)
      Tile(Art::replayJaList[1 + i], x, 195, 1,
           !modes || s.cursor == i ? 255 : 155, true);
    else
      Text(x, 199, names[i], 17.f / 21,
           !modes          ? white
           : s.cursor == i ? gold
                           : dim,
           1, 94);
  }
  return true;
}
