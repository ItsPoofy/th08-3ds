bool Paused() {
  return app && app->in_game() && !remaining &&
         (app->game.paused || app->game.retrying);
}

void PauseInput() {
  if (!Paused())
    return;
  const bool retry = app->game.retrying;
  auto &ascii = app->ascii.state;
  auto &state = retry ? ascii.retry.state : ascii.pause.state;
  const int frames = retry ? ascii.retry.frames : ascii.pause.frames;
  const bool confirm = !retry && state >= 5 && state <= 8;
  if (confirm && (pressed & (KEY_LEFT | KEY_RIGHT)))
    selectionInput = th08::Down;
  if (!(pressed & KEY_TOUCH) || frames < (retry ? 30 : 4))
    return;
  touchPosition point{};
  hidTouchRead(&point);
  if (confirm && point.py >= 117 && point.py < 149)
    state = (state < 7 ? 5 : 7) + (point.px >= 160);
  else if (retry && (state == 1 || state == 2) && point.py >= 99 &&
           point.py < 163)
    state = 1 + (point.py - 99) / 32;
  else if (!retry && state >= 1 && state <= 3 && point.py >= 75 &&
           point.py < (app->game.menus.context.replay() ? 139 : 171))
    state = 1 + (point.py - 75) / 32;
  else
    return;
  selectionInput = th08::Enter;
}

bool DrawPause(bool top) {
  static int openFrames = 0;
  if (!Paused()) {
    openFrames = 0;
    return false;
  }
  const bool retry = app->game.retrying;
  const auto &ascii = app->ascii.state;
  const int state = retry ? ascii.retry.state : ascii.pause.state;
  const int frames = retry ? ascii.retry.frames : ascii.pause.frames;
  const bool confirm = !retry && state >= 5 && state <= 8;
  const auto &sheet = options.japanese ? Art::pauseJaList : Art::pauseUsList;
  const bool closing = retry ? state >= 3 : state == 4 || state >= 9;
  // The gameplay snapshot can still say paused after the menu has closed.
  if (state == 0) {
    openFrames = 0;
    return false;
  }
  if (top && !closing)
    openFrames = std::min(openFrames + 1, 12);
  const int duration = retry && state == 3 ? 30 : 20;
  const float remainingFade = std::clamp(1.f - float(frames) / duration, 0.f, 1.f);
  const float t = openFrames / 12.f * (closing ? remainingFade : 1.f);
  const float fade=t*t*(3-2*t);
  const float shade = confirm ? 1.f : fade;
  if (top) {
    Tile(sheet[retry ? 5 : 0], 200, 108, .75f, int(255*shade), true);
    return true;
  }
  Screen::Solid(0, 0, 0, 320, 240, Rgba(0, 0, 0, int(217*shade)));
  const float shift = 30 * (1 - fade);
  auto item = [&](int index, int x, int y, bool selected) {
    Tile(sheet[index], x + shift - (selected ? 2 : 0), y - (selected ? 2 : 0),
         .75f, int(fade * (selected ? 255 : 138)), true);
  };
  if (retry || confirm) {
    if (!retry)
      Tile(sheet[4], 160 + shift, 76, .75f, int(fade * 255), true);
    else if (!app->game.menus.context.spell_practice() &&
             app->game.menus.context.difficulty < 4) {
      if (options.japanese)
        Tile(sheet[6], 160 + shift, 58, .75f, int(fade * 255), true);
      else
        Label(142 + shift, 70, "Continues left", 12, Rgba(255,250,255,int(255*fade)));
      char number[8];
      std::snprintf(number, sizeof number, "%d",
                    std::max(0, 11 - int(app->session.numbers.clock_time)));
      Label(options.japanese ? 164 : 223 + shift, 70, number, 12,Rgba(255,250,255,int(255*fade)));
    }
    item(7, confirm ? 100 : 160, confirm ? 122 : 104, state % 2 == 1);
    item(8, confirm ? 220 : 160, confirm ? 122 : 136, state % 2 == 0);
  } else if (state >= 1 && state <= 4) {
    item(1, 160, 80, state == 1 || state == 4);
    item(2, 160, 112, state == 2);
    if (!app->game.menus.context.replay())
      item(3, 160, 144, state == 3);
  }
  return true;
}
