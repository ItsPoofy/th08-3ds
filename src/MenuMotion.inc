namespace {
enum class View {
  None,
  Title,
  Practice,
  Difficulty,
  Team,
  Player,
  Stage,
  Setup,
  Replay,
  Music,
  Board,
  History,
  Statistics,
  Post
};
struct MenuView {
  View view;
  int state = 0;
  bool operator==(const MenuView &) const = default;
};
MenuView ActiveMenu() {
  if (!app)
    return {View::None};
  if (app->results.active()) {
    const int state = app->results.controls.state.currentState;
    if (state == th08::RESULT_SCREEN_STATE_CHOOSING_CATEGORY)
      return {recordView == RecordView::Board     ? View::Board
              : recordView == RecordView::History ? View::History
                                                  : View::Statistics};
    if (state >= th08::RESULT_SCREEN_STATE_WRITING_HIGHSCORE_NAME &&
        state <= th08::RESULT_SCREEN_STATE_STATS_TO_SAVE_TRANSITION)
      return {View::Post, state};
  }
  if (ReplayVisible())
    return {View::Replay};
  switch (CurrentPick()) {
  case Pick::Difficulty:
    return {View::Difficulty};
  case Pick::Team:
    return {choosingShot ? View::Player : View::Team};
  case Pick::Stage:
    return {View::Stage};
  default:
    break;
  }
  if (MusicVisible())
    return {View::Music};
  if (visible) {
    if (page == PracticeMode)
      return {View::Practice};
    if (page >= Custom && page <= PracticeList)
      return {View::Setup};
    return {View::Title};
  }
  return {View::None};
}
bool RecordsView(View v) { return v >= View::Board && v <= View::Statistics; }
bool PanelView(View v) {
  return RecordsView(v) || v == View::Music || v == View::Replay;
}
struct DisplayLayers {
  Layer last, old, scores;
  size_t lastScoreStart = 0, oldScoreStart = 0;
  MenuView current{View::None}, from{View::None};
  int frame = 0, player = 0, lastPlayer = 0, blockFrames = 0;
  void Paint(Render &renderer, bool top) {
    const auto next = ActiveMenu();
    if (next.view == View::None) {
      const bool legacySpellMenu = app && app->title.active() &&
          (app->title.menus.state.currentScreen == th08::TitleCurrentScreen_SpellStageSelect ||
           app->title.menus.state.currentScreen == th08::TitleCurrentScreen_SpellCardSelect ||
           app->title.menus.state.currentScreen == th08::TitleCurrentScreen_CharacterSelectSpell);
      // These live legacy title screens draw their own ANM presentation:
      // they are not a gap between native menu owners.
      if (legacySpellMenu) {
        current = from = {View::None};
        last.clear();
        old.clear();
        scores.clear();
        lastScoreStart = oldScoreStart = 0;
        frame = blockFrames = 0;
        if (top)
          PaintTop(renderer);
        else
          PaintBottom(renderer);
        return;
      }
      // The supervisor detaches the outgoing menu before the next one has
      // registered. Keep its last complete frame on both screens in that gap.
      if (app && !app->in_game() && !app->title.modal() &&
          current.view != View::None && current.view != View::Post && !last.empty()) {
        for (const auto &quad : last)
          quad.Draw(0, 0, 1);
        return;
      }
      if (app && app->in_game() && current.view != View::None) {
        current = from = {View::None};
        last.clear();
        old.clear();
        frame = blockFrames = 0;
      }
      if (top)
        PaintTop(renderer);
      else
        PaintBottom(renderer);
      return;
    }
    if (next != current) {
      lastPlayer = player;
      from = current;
      current = next;
      old.swap(last);
      oldScoreStart = lastScoreStart;
      frame = 0;
    }
    if (top && (next.view == View::Team || next.view == View::Player ||
                next.view == View::Stage))
      player =
          std::clamp(next.view == View::Stage ? app->title.context.character
                                              : app->title.menus.state.cursor,
                     0, 11);
    last.clear();
    Screen::layer = &last;
    if (top)
      PaintTop(renderer);
    else
      PaintBottom(renderer);
    Screen::layer = nullptr;
    lastScoreStart = scoreStart;
    const auto a = from.view, b = current.view;
    const bool returning = b == View::Title;
    const bool panel =
        (a == View::Title && PanelView(b)) || (returning && PanelView(a));
    const bool record = RecordsView(a) && RecordsView(b);
    const bool post = b == View::Post;
    const bool shot = (a == View::Team && b == View::Player) ||
                      (a == View::Player && b == View::Team);
    const int duration = returning ? 13 : panel || record || post ? 26 : 18;
    blockFrames = a==View::None || post || old.empty() ? 0 : record ? 11 : duration;
    const auto paint = [](const Layer &layer, size_t start, size_t end, float x,
                          float y, float alpha) {
      if (alpha <= 0)
        return;
      for (size_t i = start; i < std::min(end, layer.size()); ++i)
        layer[i].Draw(x, y, alpha);
    };
    const bool selecting = a >= View::Difficulty && a <= View::Setup &&
                           b >= View::Difficulty && b <= View::Setup;
    if (a == View::None || (!top && shot) || frame >= duration || old.empty()) {
      paint(last, 0, last.size(), 0, 0, 1);
      return;
    }
    const auto base = [top](View v) {
      if (v == View::Title)
        return top ? 2 : 1;
      if (v == View::Music || v == View::Post)
        return 1;
      return 2;
    };
    const int f = returning ? std::max(0, 26 - 2 * (frame + 1)) : frame;
    const float progress = SlideProgress(frame);
    const float blend = returning ? 1 - PanelBackdropOpacity(f)
                        : panel   ? PanelBackdropOpacity(f)
                                  : progress;
    paint(old, 0, base(a), 0, 0, 1);
    paint(last, 0, base(b), 0, 0, blend);
    const auto outgoing = [&](float x, float y, float alpha) {
      paint(old, base(a), old.size(), x, y, alpha);
    };
    const auto incoming = [&](float x, float y, float alpha) {
      paint(last, base(b), last.size(), x, y, alpha);
    };
    if (top && ((a == View::Stage && b == View::Player) ||
                (a == View::Player && b == View::Stage))) {
      // The title, portrait and profile stay put while the score lists trade places.
      const int direction = b == View::Stage ? 1 : -1;
      const auto start = lastScoreStart;
      paint(last, 2, start, 0, 0, 1);
      paint(old, oldScoreStart, old.size(), -direction * 270 * progress, 0, 1 - progress);
      paint(last, start, last.size(), direction * 270 * (1 - progress), 0, progress);
    } else if (top && selecting) {
      // TH07 Selection::Amount interpolates the shared elements independently.
      const auto amount = [&](View threshold) {
        return (a >= threshold ? 1 - progress : 0) +
               (b >= threshold ? progress : 0);
      };
      const float characters = amount(View::Team),
                  weapons = amount(View::Player);
      const float practice = amount(View::Setup);
      const bool stage =
          b == View::Stage || (a == View::Stage && progress < .5f);
      const int id = (a == View::Setup || b == View::Setup) ? setup.character
                     : b == View::Difficulty                ? lastPlayer
                                                            : player;
      const int team = TeamOf(id);
      const int index = (b == View::Setup ? setup.difficulty : PickLevel()) +
                        (options.japanese ? 5 : 0);
      const auto shadow = Rgba(11, 3, 27, int(172 * characters)),
                 clear = Rgba(11, 3, 27, 0);
      Batch::Rectangle(0, 0, 0, 310, 240, shadow, clear, shadow, clear);
      TeamArt(id, 302 - 214 * practice + 200 * (1 - characters), 119,
              1 - practice / 6, int(255 * characters));
      Tile(Art::pick_titleList[index],
           200 - 97 * characters + 3 * (weapons - practice) - 15 * practice, 5,
           1 - .36f * characters, 255, true);
      Tile(Art::pick_descList[index], 200, 107, 1, int(255 * (1 - characters)),
           true);
      Tile(options.japanese ? Art::jpTeamList[team] : Art::pick_teamList[team],
           12 + 320 * (1 - characters - weapons), 53, 1,
           int(255 * std::max(0.f, characters - weapons)));
      if (weapons > practice) {
        scores.clear();
        Screen::layer = &scores;
        DrawPickScores(id, stage);
        Screen::layer = nullptr;
        paint(scores, 0, scores.size(), -270 * (1 - weapons + practice), 0,
              weapons - practice);
      }
      if (practice > 0) {
        const auto &setupLayer = b == View::Setup ? last : old;
        const auto summaryStart = b == View::Setup ? lastScoreStart : oldScoreStart;
        // Keep the selected profile with the portrait. The summary itself
        // slides right into and out of the setup screen as in TH06.
        paint(setupLayer, 5, summaryStart, 0, 0, practice);
        paint(setupLayer, summaryStart, setupLayer.size(),
              400 * (1 - practice), 0, practice);
      }
    } else if (panel) {
      const bool music = a == View::Music || b == View::Music;
      const auto motion = PanelMotion(f, top ? 3 : 5);
      const float x = music || !top ? 0 : -54 * motion.remaining;
      const float y = music ? 0 : int((top ? 4 : 20) * motion.remaining);
      const float alpha = music ? std::min(1.f, f / 15.f) : motion.opacity;
      if (returning) {
        incoming(0, 0, blend);
        outgoing(x, y, alpha);
      } else {
        outgoing(0, 0, 1 - blend);
        incoming(x, y, alpha);
      }
    } else if (record) {
      const int direction = b == View::Board ? -1 : 1;
      const float exit = std::min(1.f, frame / 11.f);
      const auto motion = PanelMotion(frame, top ? 3 : 5);
      outgoing(-direction * 48 * exit * exit, 0, 1 - exit);
      incoming(top ? direction * 54 * motion.remaining : 0,
               (top ? 4 : 20) * motion.remaining, motion.opacity);
    } else if (post) {
      const auto motion = PanelMotion(frame, 0);
      const bool fixed =
          top ? (current.state == th08::RESULT_SCREEN_STATE_WRITING_REPLAY_NAME)
              : (current.state ==
                 th08::RESULT_SCREEN_STATE_WRITING_HIGHSCORE_NAME);
      incoming(fixed || !top ? 0 : -48 * motion.remaining,
               fixed ? 0 : (top ? -8 : 24) * motion.remaining,
               fixed ? 1 : motion.opacity);
    } else if (returning) {
      outgoing(0, 0, 1 - blend);
      incoming(0, 0, blend);
    } else {
      const int width = top ? 400 : 320;
      const int direction = b < a ? -1 : 1;
      const int offset = int(width * progress);
      outgoing(-direction * offset, 0, 1 - progress);
      incoming(direction * (width - offset), 0, progress);
    }
    ++frame;
  }
};
DisplayLayers upper, lower;
constexpr int openingFrames = 70;
int openingRemaining = 0;

void DrawOpeningFade(int width) {
  if (openingRemaining > 0)
    Screen::Solid(0, 0, 0, width, 240,
                  Rgba(255, 255, 255, 255 * openingRemaining / openingFrames));
}
} // namespace
static bool MotionBlocksInput() {
  return upper.current.view != View::None && upper.frame < upper.blockFrames && upper.current == ActiveMenu();
}
void Top(Render &renderer) {
  // The retail update can change screens between input and composition.
  SyncSelection(CurrentPick());
  // The PC fade starts when the title is ready, before the input callback.
  if (app && app->title.active() && !app->title.modal() && page == Prompt &&
      app->title.menus.state.state == th08::TitleScreenState_Ready &&
      app->title.menus.state.currentScreen == th08::TitleCurrentScreen_StartMenu)
    visible = true;
  if (visible) {
    if (!titleTicks && page == Prompt)
      openingRemaining = openingFrames;
    ++titleTicks;
  }
  upper.Paint(renderer, true);
  DrawOpeningFade(400);
}
void Draw(Render &renderer) {
  lower.Paint(renderer, false);
  Bunbunmaru::Draw();
  DrawOpeningFade(320);
  if (openingRemaining > 0)
    --openingRemaining;
}
