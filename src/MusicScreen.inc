int playingSong = -1;
unsigned musicAge;

bool MusicVisible() {
  return app && app->music.state.tracks && app->music.state.count > 0;
}

void UpdateMusicScreen() {
  if (!MusicVisible()) {
    playingSong = -1;
    musicAge = 0;
    return;
  }
  ++musicAge;
  auto &state = app->music.state;
  if (!state.input_state)
    return;
  if (pressed & KEY_A) {
    mixer->Sound(10, 0, 0, false);
    if (state.unlocked[state.cursor])
      playingSong = state.cursor;
  } else if (pressed & (KEY_B | KEY_START))
    mixer->Sound(11, 0, 0, false);
  else if (pressed & (KEY_UP | KEY_DOWN))
    mixer->Sound(12, 0, 0, false);
  if (!(pressed & KEY_TOUCH))
    return;
  touchPosition touch{};
  hidTouchRead(&touch);
  if (touch.py >= 160 && touch.py < 190 && touch.px >= 73 && touch.px <= 248 &&
      playingSong >= 0) {
    mixer->Seek((touch.px - 73.f) / 175);
    return;
  }
  if (touch.py < 195)
    return;
  mixer->Sound(10, 0, 0, false);
  const int delta = touch.px * 3 / 320 - 1;
  if (!delta && playingSong >= 0) {
    mixer->Pause(!mixer->Position().paused);
    return;
  }
  int next = state.selected;
  for (int i = 0; i < state.count; ++i) {
    next = Wrap(next + delta, state.count);
    if (state.unlocked[next])
      break;
  }
  if (!state.unlocked[next])
    return;
  if (mixer->PlayFile(state.tracks[next].path)) {
    playingSong = state.selected = state.cursor = next;
    state.listing_offset =
        std::clamp(int(state.listing_offset), std::max(0, next - 10), next);
  }
}

void MusicTop() {
  const auto &state = app->music.state;
  Tile(Art::music, 0, 0);
  const float offset = 1 - std::min(musicAge, 30u) / 30.f;
  Tile(Art::musicLogo, 12, 12 - 44 * offset * offset, .5f);
  if (state.listing_offset > 0)
    Cursor(386, 60, 1);
  if (state.listing_offset + 11 < state.count)
    Cursor(386, 218, 3);
  for (int i = 0; i < 11; ++i) {
    const int song = state.listing_offset + i;
    if (song >= state.count || song >= int(std::size(Art::songList)))
      break;
    const int y = 66 + 15 * i;
    const bool selected = song == state.cursor;
    char number[8];
    std::snprintf(number, sizeof number, "%02d.", song + 1);
    Label(30, y, number, captionSize, selected ? white : Rgba(192, 224, 255, 173));
    if (state.unlocked[song])
      Tile(options.japanese ? Art::songList[song] : Art::enSongList[song],
           48, y - 8, 1, selected ? 255 : 173);
    else
      AsciiText(48, y, "??????????", 13, selected ? white : dim, 0, 316);
  }
}

void MusicBottom() {
  Background(3);
  const auto &state = app->music.state;
  const int song = state.cursor;
  if (song >= 0 && song < int(std::size(Art::songList)) && state.unlocked[song])
    for (int i = 0; i < 10; ++i)
      Tile((options.japanese ? Art::songNoteList : Art::enSongNoteList)[song * 10 + i], 10, 7 + i * 16);
  const auto playback = mixer->Position();
  const bool started = playingSong >= 0 && playback.duration > 0;
  Screen::Solid(73, 175, 0, 175, 8, Rgba(103, 84, 100, 255));
  if (started)
    Screen::Solid(73, 175, 0, 175 * playback.seconds / playback.duration, 8,
                  Rgba(248, 197, 174, 255));
  for (int i = 0; i < 2; ++i) {
    char time[16] = "--:--";
    const int seconds = int(i ? playback.duration : playback.seconds);
    if (started)
      std::snprintf(time, sizeof time, "%02d:%02d", seconds / 60, seconds % 60);
    Label(i ? 278 : 42, 179, time, captionSize);
  }
  Label(60, 213, "<< PREV", captionSize, dim);
  Label(160, 213, started && !playback.paused ? "PAUSE" : "PLAY", captionSize);
  Label(260, 213, "NEXT >>", captionSize, dim);
}
