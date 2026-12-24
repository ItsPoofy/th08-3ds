enum class RecordView { Board, History, Statistics };
RecordView recordView = RecordView::Board;
int filterRow, filters[4]{1, 0, 0, 0}, card, playerFilter = 12, statsColumn;
constexpr int filterX[4][5]{
    {40, 100, 160, 220, 280}, {52, 124, 196, 268}, {68, 160, 252}, {86, 234}};
constexpr int filterY[]{48, 107, 166, 216};

bool UpdateRecords() {
  const unsigned keys =
      pressed | (repeat >= 20 && repeat % 4 == 0
                     ? held & (KEY_UP | KEY_DOWN | KEY_LEFT | KEY_RIGHT)
                     : 0);
  if (pressed & (KEY_B | KEY_START)) {
    if (recordView == RecordView::Board)
      return true;
    mixer->Sound(11, 0, 0, false);
    recordView = RecordView::Board;
    return false;
  }
  int dx = !!(keys & KEY_RIGHT) - !!(keys & KEY_LEFT);
  int dy = !!(keys & KEY_DOWN) - !!(keys & KEY_UP);
  int shoulder = !!(keys & KEY_R) - !!(keys & KEY_L);
  bool accept = pressed & KEY_A;
  if (pressed & KEY_TOUCH) {
    touchPosition point{};
    hidTouchRead(&point);
    const int side = point.px < 160 ? -1 : 1;
    if (recordView == RecordView::Board) {
      filterRow = (point.py >= 65) + (point.py >= 125) + (point.py >= 192);
      const auto &xs = filterX[filterRow];
      int i = 0;
      while (i < 4 - filterRow && point.px * 2 >= xs[i] + xs[i + 1])
        ++i;
      filters[filterRow] = i;
      accept = filterRow == 3;
    } else if (recordView == RecordView::History) {
      if (point.py < 62)
        shoulder = side;
      else if (point.py < 194)
        dy = side;
      else
        dx = side;
    } else if (point.py >= 60 && point.py < 100)
      dx = side;
  }
  if (accept || dx || dy || shoulder || (pressed & KEY_TOUCH))
    mixer->Sound(accept ? 10 : 12, 0, 0, false);
  if (recordView == RecordView::History) {
    card = Wrap(card + dy, 222);
    if (dx)
      card = std::min(221, Wrap(card / 10 + dx, 23) * 10 + card % 10);
    playerFilter = Wrap(playerFilter + shoulder, 13);
  } else if (recordView == RecordView::Statistics) {
    statsColumn = Wrap(statsColumn + dx + shoulder, 6);
  } else {
    filterRow = Wrap(filterRow + dy, 4);
    filters[filterRow] = Wrap(filters[filterRow] + dx, 5 - filterRow);
    if (accept) {
      if (filterRow == 3)
        recordView = filters[3] ? RecordView::Statistics : RecordView::History;
      else
        ++filterRow;
    }
  }
  return false;
}

void DrawFilters() {
  constexpr const char *headings[]{"Difficulty", "Player", "Shot Type"};
  constexpr const char *teams[]{"Border", "Magic", "Scarlet", "Ghost"};
  constexpr const char *actions[]{"Spellcard", "Statistics"};
  constexpr int limits[]{52, 62, 80, 128};
  for (int row = 0; row < 4; ++row) {
    if (row < 3) {
      Label(68, 22 + 59 * row, headings[row], captionSize, gold, 94);
      Rule(118, 22 + 59 * row, 294);
    }
    for (int i = 0; i < 5 - row; ++i) {
      const char *value = row == 0 ? difficulties[i]
                          : row == 1 ? teams[i]
                          : row == 2 ? (i ? shots[PlayerId(filters[1], i)] : "Team")
                                     : actions[i];
      const int x = filterX[row][i], y = filterY[row];
      const bool on = filters[row] == i;
      const auto color = on || row == 3 ? white : Rgba(255, 255, 255, 179);
      const float width = Label(x, y, value, captionSize, color, limits[row]);
      if (on && row == filterRow)
        Arrow(x - width / 2 - 8, y);
    }
  }
  Rule(26, 192, 294);
}

constexpr const char *recordNames[]{
    "Border Team", "Magic Team", "Scarlet Team", "Ghost Team", "Reimu",
    "Yukari",      "Marisa",     "Alice",        "Sakuya",     "Remilia",
    "Youmu",       "Yuyuko",     "All"};

void DrawBoard(int level, int player) {
  const int centers[]{302, 308, 305, 304};
  if (player < 4)
    TeamArt(player, centers[player], 128, 1, 128);
  else
    Tile(Art::portraitList[player - 4], 222, 27, 1.23f, 128);
  const auto logo = options.japanese ? Art::resultJa : Art::resultLogo;
  Tile(logo, 12, 2, 171.f / logo.w);
  Label(61, 46, difficulties[level], 13, white, 94);
  Label(198, 46, recordNames[player], 13, white, 169);
  const int xs[]{19, 57, 121, 170, 196, 237, 270},
      widths[]{18, 49, 72, 19, 33, 37, 12};
  const char *headers[]{"No.", "Name", "Score", "St.", "Date", "Slow", "Cnt"};
  for (int i = 0; i < 7; ++i)
    Label(xs[i], 65, headers[i], captionSize, white, i == 6 ? 21 : widths[i]);
  Rule(6, 73, 283);
  const auto &list = app->results.scores.list(level, player);
  for (int i = 0; i < 10 && i < int(list.size()); ++i) {
    const auto &entry = list[i];
    char cells[7][24]{};
    std::snprintf(cells[0], 24, "%02d", i + 1);
    std::snprintf(cells[1], 24, "%.8s", entry.name);
    std::snprintf(cells[2], 24, "%u",
                  entry.score * 10 + std::clamp(int(entry.retries), 0, 9));
    std::snprintf(cells[3], 24, "%s",
                  entry.stage >= 99  ? "C"
                  : entry.stage == 8 ? "EX"
                  : entry.stage < 8  ? stages[entry.stage]
                                     : "-");
    std::snprintf(cells[4], 24, "%.5s", entry.date);
    std::snprintf(cells[5], 24, "%.2f%%", double(entry.lag));
    std::snprintf(cells[6], 24, "%d", int(entry.retries));
    for (int j = 0; j < 7; ++j)
      Label(xs[j], 84 + i * 15, cells[j], captionSize, white, widths[j]);
  }
}

void DrawCards(bool top) {
  char value[48];
  const int f = playerFilter;
  if (top) {
    Text(16, 9, "Spellcard", buttonSize);
    Text(18, 38, "Spell Card", 13.f / 21);
    std::snprintf(value, sizeof value, "%02d / 23", card / 10 + 1);
    Text(237, 39, value, 11.f / 21, rose, 1);
    Rule(18, 55, 268);
    const int start = card / 10 * 10;
    for (int i = start; i < std::min(start + 10, 222); ++i) {
      const auto &record = app->session.records[i];
      const int y = 69 + (i - start) * 16;
      if (i == card)
        Arrow(8, y);
      std::snprintf(value, sizeof value, "%03d", i + 1);
      Text(29, y - 5, value, 10.f / 21, i == card ? gold : white, 1);
      if (KnownSpell(i)) {
        const auto title = SpellTitle(i, true);
        Tile(title, 46, y - title.h * .5f);
      } else {
        Label(128, y, "?????", captionSize, dim);
      }
      std::snprintf(value, sizeof value, "%u/%u",
                    record.game.captures[f] + record.practice.captures[f],
                    record.game.attempts[f] + record.practice.attempts[f]);
      Text(243, y - 5, value, 10.f / 21, dim, 1, 55);
      const int level = Art::spellLevel[i];
      Text(281, y - 5, level >= 5 ? "Last Word" : difficulties[level],
           10.f / 21, dim);
    }
    return;
  }
  int captured = 0;
  for (int i = 0; i < 222; ++i) {
    const auto &r = app->session.records[i];
    captured += r.game.captures[f] || r.practice.captures[f];
  }
  Text(22, 13, "Player", 13.f / 21, gold);
  std::snprintf(value, sizeof value, "%d / 222", captured);
  Text(298, 13, value, 13.f / 21, gold, 2);
  Arrow(18, 44, -1);
  Arrow(302, 44);
  Label(160, 44, recordNames[f], 16, white, 248);
  Rule(22, 61, 298);
  std::snprintf(value, sizeof value, "SPELL CARD No. %03d", card + 1);
  Label(160, 77, value, captionSize, rose);
  if (KnownSpell(card)) {
    const auto title = SpellTitle(card);
    Tile(title, 160, 99 - title.h * .5f, 1, 255, true);
  } else {
    Label(160, 99, "?????", captionSize, dim);
  }
  Label(60, 147, "Captures / tries", captionSize, gold, 96);
  Label(60, 170, "Max bonus", captionSize, gold, 96);
  const auto &spell = app->session.records[card];
  for (int i = 0; i < 2; ++i) {
    const auto &data = i ? spell.practice : spell.game;
    const int x = 160 + 100 * i;
    Label(x, 124, i ? "Practice" : "Game", captionSize, rose, 96);
    std::snprintf(value, sizeof value, "%u / %u", data.captures[f],
                  data.attempts[f]);
    Label(x, 147, !i && card >= 205 ? "-" : value, captionSize, white, 96);
    std::snprintf(value, sizeof value, "%d", data.max_bonus[f]);
    Label(x, 170, !i && card >= 205 ? "-" : value, captionSize, white, 96);
  }
  Rule(22, 194, 298);
  Arrow(22, 214, -1);
  Arrow(298, 214);
  Text(80, 207, "Previous", 14.f / 21, white, 1);
  Text(240, 207, "Next", 14.f / 21, white, 1);
}

void DrawStatistics(bool top) {
  const auto &data = app->session.statistics;
  char value[48];
  const auto title = [](int col) {
    return col == 5 ? "All" : difficulties[col];
  };
  if (top) {
    Text(16, 13, "Statistics", buttonSize);
    Rule(16, 39, 289);
    for (int j = 0; j < 13; ++j)
      Text(16, 76 + j * 12, recordNames[j], 10.f / 21, rose, 0, 76);
    for (int i = 0; i < 6; ++i) {
      const int x = 106 + 49 * i;
      const auto &counts = data.counts[i == 5 ? 6 : i];
      Text(x, 61, title(i), 11.f / 21, i == statsColumn ? gold : rose, 1, 46);
      for (int j = 0; j < 13; ++j) {
        std::snprintf(value, sizeof value, "%u",
                      j == 12 ? counts.total : counts.characters[j]);
        Text(x, 76 + j * 12, value, 10.f / 21,
             i == statsColumn || j == 12 ? gold : white, 1, 44);
      }
    }
    Rule(16, 73, 382);
    Rule(16, 219, 382);
    return;
  }
  for (int i = 0; i < 2; ++i) {
    const auto *time = i ? data.game_time : data.total_time;
    std::snprintf(value, sizeof value, "%02u:%02u:%02u", time[0], time[1],
                  time[2]);
    Text(87 + 146 * i, 14, i ? "Game Time" : "Total Time", 13.f / 21, rose, 1);
    Text(87 + 146 * i, 35, value, 15.f / 21, white, 1);
  }
  Rule(24, 60, 296);
  Arrow(18, 81, -1);
  Arrow(302, 81);
  Text(160, 73, title(statsColumn), 17.f / 21, gold, 1);
  const auto &counts = data.counts[statsColumn == 5 ? 6 : statsColumn];
  const unsigned values[]{counts.total, counts.clears, counts.continues,
                          counts.practices, counts.restarts};
  const char *names[]{"Play Count", "Clears", "Continues", "Practice",
                      "Retries"};
  for (int i = 0; i < 5; ++i) {
    Text(57, 106 + i * 25, names[i], 13.f / 21);
    std::snprintf(value, sizeof value, "%u", values[i]);
    Text(236, 106 + i * 25, value, 13.f / 21, rose, 1);
  }
}

bool DrawRecords(bool top) {
  if (!app || !app->results.active() ||
      app->results.controls.state.currentState !=
          th08::RESULT_SCREEN_STATE_CHOOSING_CATEGORY)
    return false;
  if (top)
    Tile(Art::records, 0, 0);
  else
    Background(2);
  Screen::Solid(0, 0, 0, top ? 400 : 320, 240,
                top ? Rgba(8, 5, 22, 153) : Rgba(12, 3, 27, 153));
  if (recordView == RecordView::History)
    DrawCards(top);
  else if (recordView == RecordView::Statistics)
    DrawStatistics(top);
  else if (top)
    DrawBoard(filters[0], PlayerId(filters[1], filters[2]));
  else
    DrawFilters();
  return true;
}
