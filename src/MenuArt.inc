namespace Art = UiArt;
constexpr float buttonSize = 22.f / 21, compactButtonSize = 19.f / 21,
                setupButtonSize = 15.f / 21;
constexpr float captionSize = 13, actionSize = 14, headingSize = 18;
constexpr u32 gold = Rgba(255, 235, 151, 255), rose = Rgba(255, 180, 215, 255),
              dim = Rgba(177, 161, 183, 255);
Art::Tile SpellTitle(int id, bool row = false) {
  if (options.japanese)
    return row ? Art::spellRowList[id] : Art::spellList[id];
  return row ? Art::enSpellRowList[id] : Art::enSpellList[id];
}

void Tile(Art::Tile t, float x, float y, float scale = 1, int alpha = 255,
          bool center = false) {
  const Tex3DS_SubTexture part{u16(t.w),
                               u16(t.h),
                               t.x / float(Art::pageSize),
                               1 - t.y / float(Art::pageSize),
                               (t.x + t.w) / float(Art::pageSize),
                               1 - (t.y + t.h) / float(Art::pageSize)};
  if(auto *resident=ArtPage(t.page)) Screen::Image({resident, &part}, x - (center ? t.w * scale / 2 : 0),
                y, Rgba(255, 255, 255, alpha), scale, scale);
}
Art::Tile Crop(Art::Tile t, int x, int y, int width, int height) {
  return {t.page, t.x + x, t.y + y, width, height};
}
float GlyphAdvance(unsigned code) {
  if (code < 33 || code > 126)
    return 7;
  const int width = Art::glyphList[code - 33].w;
  return code >= '0' && code <= '9' ? 13 : std::max(4, width - 2);
}

float AsciiText(float x, float y, const char *text, float height, u32 color,
                int align, float limit) {
  height = std::max(captionSize, height);
  float units = 0;
  for (auto *p = text; *p; ++p)
    units += GlyphAdvance(static_cast<unsigned char>(*p));
  if (!units)
    return 0;
  const float sx = std::min(height / 16, limit / units);
  x -= align * .5f * units * sx;
  for (; *text; ++text) {
    const unsigned code = static_cast<unsigned char>(*text);
    const float step = GlyphAdvance(code) * sx;
    if (code >= 33 && code <= 126) {
      const auto t = Art::glyphList[code - 33];
      const Tex3DS_SubTexture part{u16(t.w), 16, t.x / float(Art::pageSize), 1 - t.y / float(Art::pageSize),
                                   (t.x + t.w) / float(Art::pageSize), 1 - (t.y + 16) / float(Art::pageSize)};
      if(auto *resident=ArtPage(t.page)) Screen::Image({resident, &part}, x + (step - t.w * sx) / 2,
                    std::round(y - height / 2), color, sx, height / 16);
    }
    x += step;
  }
  return units * sx;
}

float Label(float x, float y, const char *str, float size = captionSize,
            u32 color = white, float limit = 320) {
  return AsciiText(x, y, str, size, color, 1, limit);
}

void Cursor(float x, float y, int rotation, int alpha = 255) {
  Tile(Art::arrowList[rotation], x, y - 6, .75f, alpha, true);
}

void Arrow(float x, float y, int direction = 1) {
  Cursor(x, y, direction == 1 ? 0 : 2);
}
void Rule(int x, int y, int end) {
  Screen::Solid(x, y, 0, end - x, 1, Rgba(226, 152, 175, 140));
}
void Divider(int x, int y, int alpha, int width = 97) {
  const auto clear = Rgba(226, 152, 175, 0),
             center = Rgba(226, 152, 175, alpha * 140 / 255);
  const int half = width / 2;
  Screen::Rectangle(x, y, 0, half, 1, clear, center, clear, center);
  Screen::Rectangle(x + half, y, 0, width - half, 1, center, clear, center,
                    clear);
}
int TeamOf(int shot) { return shot < 4 ? shot : (shot - 4) / 2; }
int PlayerId(int team, int type) { return type ? 3 + team * 2 + type : team; }
void TeamArt(int player, float x, float y, float scale, int opacity = 255) {
  const int team = TeamOf(player);
  for (int i = 0; i < 2; ++i) {
    const int member = 2 * team + i;
    Tile(Art::personList[member], x, y - 101 * scale, scale,
         player < 4 || member == player - 4 ? opacity : opacity / 2, true);
  }
}
void Profile(int id, float x, float y, float scale, int alpha = 255) {
  const auto t = id < 4 ? Crop(options.japanese ? Art::jpTeamList[id]
                                                : Art::pick_teamList[id],
                               0, 0, 182, 19)
                 : options.japanese ? Art::jpSoloList[id - 4]
                                    : Art::pick_soloList[id - 4];
  const float s = id < 4 ? scale / .71f : scale;
  Tile(t, x, y - t.h * s / 2, s, alpha, true);
}
// Continue GuiController::draw_hud at half resolution on either side of the scene.
void OriginalMargins(Render &renderer) {
  const auto &front = app->game.display.front;
  auto strip = [&](int index, int width, int height, int firstY, int step) {
    const auto &vm = front[index];
    if (!vm.visible || !vm.loadedSprite)
      return;
    const auto &sprite = *vm.loadedSprite;
    auto *texture = renderer.MenuTexture(sprite.texture);
    if (!texture)
      return;
    const auto &uv = sprite.startPixelInclusive;
    const auto &color = vm.color1;
    for (int offset = 0; offset < 40; offset += width) {
      const int span = std::min(width, 40 - offset);
      for (bool left : {true, false}) {
        const float u = uv.x + (left ? width - span : 0) * 2;
        const Tex3DS_SubTexture part{
            u16(span * 2), u16(height * 2), u / texture->width,
            1 - uv.y / texture->height, (u + span * 2) / texture->width,
            1 - (uv.y + height * 2) / texture->height};
        const int x = left ? 40 - offset - span : 360 + offset;
        for (int y = left ? 0 : firstY; y < 240; y += step)
          Screen::Image({texture, &part}, x, y,
                        Rgba(color.r, color.g, color.b, color.a), .5f, .5f);
      }
    }
  };
  strip(13, 16, 16, 8, 16);
  strip(14, 64, 8, 0, 232);
}

// Both screens sample the same 400x480 backdrop. The bottom starts halfway
// through a mirrored pair, centered under the wider top screen.
C3D_Tex hudMaterial{};
void DrawHudMaterial(int sourceX, int sourceY, int x, int width) {
  for (int y = 0; y < 240;) {
    const int row = (sourceY + y) % hudMaterial.height;
    const int height = std::min(int(hudMaterial.height) - row, 240 - y);
    const Tex3DS_SubTexture part{
        u16(width), u16(height), float(sourceX) / hudMaterial.width,
        1 - float(row) / hudMaterial.height, float(sourceX + width) / hudMaterial.width,
        1 - float(row + height) / hudMaterial.height};
    Screen::Image({&hudMaterial, &part}, x, y, white, 1, 1);
    y += height;
  }
}

void Pattern(Render &renderer, int x, int width) {
  // Use the same front.anm material and half-resolution tiling as OriginalMargins.
  const auto &vm = app->game.display.front[13];
  if (!vm.loadedSprite)
    return;
  const auto &sprite = *vm.loadedSprite;
  auto *texture = renderer.MenuTexture(sprite.texture);
  if (!texture)
    return;
  const auto &uv = sprite.startPixelInclusive;
  const auto &color = vm.color1;
  for (int dx = 0; dx < width; dx += 16) {
    const int span = std::min(16, width - dx);
    const Tex3DS_SubTexture part{
        u16(span * 2), 32, uv.x / texture->width, 1 - uv.y / texture->height,
        (uv.x + span * 2) / texture->width, 1 - (uv.y + 32) / texture->height};
    for (int y = 0; y < 240; y += 16)
      Screen::Image({texture, &part}, x + dx, y,
                    Rgba(color.r, color.g, color.b, color.a), .5f, .5f);
  }
}
const th08::AnmLoadedSprite *RestingFace(th08::AnmLoaded *file) {
  if (!file || !file->sprites || !file->spriteCount)
    return nullptr;
  return &file->sprites[file->spriteCount > 2 ? 2 : 0];
}

int DialogueFace(int side) {
  const auto &dialogue = app->game.display.dialogue;
  if (dialogue.message < 0 || app->game.display.clear_frames)
    return -1;
  const int preferred = speaker[side];
  for (int index : {preferred, preferred ^ 1}) {
    const auto &vm = dialogue.portraits[index];
    if (vm.visible && vm.loadedSprite && vm.color1.a)
      return index;
  }
  return -1;
}

// Origin of the central 126-pixel expression strip in each full ANM portrait.
struct PortraitCrop {
  int left, row;
  int trim; // Upper rows to skip so the chin clears the name panel.
};
constexpr PortraitCrop playerCrops[]{
    {50, 6, 2}, {5, 12, 24}, {26, 31, 10}, {30, 11, 0},
    {58, 5, 0}, {56, 28, 34}, {69, 39, 0}, {60, 28, 4}};
constexpr PortraitCrop enemyCrops[]{
    {68, 17, 14}, {83, 4, 10}, {74, 14, 30}, {80, 6, 2}, {104, 31, 10},
    {65, -22, 62}, {122, 6, 0}, {192, 0, 0}, {72, 1, 18}};

void Face(Render &renderer, const th08::AnmLoadedSprite &sprite,
          const th08::AnmLoaded &file, PortraitCrop crop, int x,
          int alpha) {
  if (sprite.widthPx <= 0 || sprite.heightPx <= 0)
    return;
  auto *tex = renderer.MenuTexture(sprite.texture);
  if (!tex)
    return;
  constexpr int top = 30;
  constexpr float scale = 97.f / 126;
  const int width = std::min(126, int(sprite.widthPx));
  const int u =
      int(sprite.startPixelInclusive.x) + (int(sprite.widthPx) - width) / 2;
  const int v = int(sprite.startPixelInclusive.y) + crop.trim;
  const int rows = int((240 - top) / scale + .5f);
  const int height = std::min(int(sprite.heightPx) - crop.trim, rows);
  if (height <= 0)
    return;
  const auto draw = [&](C3D_Tex *sheet, int left, int row, int count, float y) {
    const Tex3DS_SubTexture part{u16(width), u16(count),
                                 float(left) / sheet->width, 1 - float(row) / sheet->height,
                                 float(left + width) / sheet->width,
                                 1 - float(row + count) / sheet->height};
    Screen::Image({sheet, &part}, x + (97 - width * scale) / 2, y,
                  Rgba(255, 255, 255, alpha), scale, scale);
  };
  draw(tex, u, v, height, top);
  // Expressions end at the torso. Continue from the corresponding row of
  // sprite zero, without moving the face or stretching the expression.
  if (height == rows || !file.spriteCount || !file.sprites)
    return;
  const auto &body = file.sprites[0];
  const int start = crop.row + v + height;
  if (body.heightPx < 500 || start < 0 || start + rows - height > body.endPixelInclusive.y)
    return;
  auto *sheet = renderer.MenuTexture(body.texture);
  if (sheet && crop.left + width <= sheet->width && start + rows - height <= sheet->height)
    draw(sheet, crop.left, start, rows - height, top + height * scale);
}
bool SidebarInfo() {
  return options.info == 0 || options.info == 2;
}

void CardLine(int index, bool name, float center, int alpha) {
  constexpr int count = std::size(Buttons::cards) / 4;
  if (index < 16 || index >= 16 + count)
    return;
  const auto &tile = Buttons::cards[2 * (index - 16 + (name ? count : 0)) +
                                    options.japanese];
  const Tex3DS_SubTexture part{u16(tile.w), u16(tile.h), tile.x / 1024.f,
                              1 - tile.y / 256.f, (tile.x + tile.w) / 1024.f,
                              1 - (tile.y + tile.h) / 256.f};
  const float scale = name ? .9f : 1.f;
  const float y = (SidebarInfo() ? 0 : 54) + (name ? 156.f : 143.f - tile.h * .5f);
  auto *sheet = ButtonSheet(std::size(buttonSheets) - 1);
  if (!sheet)
    return;
  Screen::Image({sheet, &part}, center - tile.w * scale * .5f, y,
                Rgba(255, 255, 255, alpha), scale, scale);
}

TouhouCtr::PortraitBlend<2> playerBlend;
int blendShot = -1;
constexpr int playerCards[]{19, 31, 20, 28, 26, 29, 27, 30};

void HudColumn(Render &renderer, int side, th08::AnmLoaded *file, int live,
               int card, int firstValue, int secondValue, int alpha) {
  const int x = side ? 303 : 0;
  const float center = x + 48.5f;
  auto drawFace = [&](th08::AnmLoaded *source, int slot, int opacity, int cacheIndex) {
    if (!opacity)
      return;
    const auto *sprite = slot >= 0
        ? app->game.display.dialogue.portraits[slot].loadedSprite
        : RestingFace(source);
    if (!sprite)
      return;
    if (slot >= 0)
      source = app->game.dialogue_context.faces[slot];
    if (!source)
      return;
    const int stage = std::clamp(int(app->game.globals.stage), 0, 8);
    auto crop = side ? enemyCrops[stage] : playerCrops[TeamOf(blendShot) * 2 + cacheIndex];
    if (side && stage == 7 && card == 23)
      crop = enemyCrops[6];
    if (side && stage == 8 && card == 32)
      crop = {70, 30, 14};
    Face(renderer, *sprite, *source, crop, x,
           opacity * (slot >= 0 ? portraitAlpha[slot] : 199) / 255);
  };
  if (side) {
    drawFace(file, live, alpha, 2);
  } else {
    const auto &g = app->game.globals;
    for (int i = 0; i < 2; ++i)
      drawFace(i ? g.spell_youkai_face : g.spell_human_face,
               live == i ? live : -1, int(alpha * playerBlend.weights[i]), i);
  }
  {
    const auto shade = Rgba(21, 12, 32, alpha * 2 / 3),
               base = Rgba(16, 9, 27, alpha * 4 / 5);
    const int top = SidebarInfo() ? 127 : 181;
    Screen::Rectangle(x, top, 0, 97, 240 - top, shade, shade, base, base);
    Divider(x, top, alpha);
  }
  for (int i = 0; i < (side ? 1 : 2); ++i) {
    const int opacity = side ? alpha : int(alpha * playerBlend.weights[i]);
    if (!opacity)
      continue;
    const int index = side ? card : playerCards[TeamOf(blendShot) * 2 + i];
    CardLine(index, false, center, opacity);
    CardLine(index, true, center, opacity);
  }
  if (!SidebarInfo() || (side && !app->game.hud.boss_opacity))
    return;
  Divider(x, 186, alpha);
  const int y = 191;
  for (int i = 0; i < 2; ++i) {
    const int left = x + 10 + 43 * i;
    const int count = std::clamp(i ? secondValue : firstValue, 0, 99);
    char value[4];
    std::snprintf(value, sizeof value, "%d", count);
    Tile(Crop(Art::h0, 64 + 16 * i, 80, 16, 16), left, y, 1, alpha);
    Label(left + 25, y + 8, value, count > 9 ? 13 : 16,
          Rgba(255, 255, 255, alpha));
  }
}
enum class GaugePlacement { Sidebar, Bottom };

void Gauge(Render &renderer, float x, float y, float width, int value,
           GaugePlacement placement) {
  const bool sidebar = placement == GaugePlacement::Sidebar;
  const auto &state = app->ascii.state;
  if (!state.gauge.visible)
    return;
  const float scale = width / 128.f;
  auto draw = [&](const th08::AnmVm &vm, float offset, float size = 1.f) {
    if (!vm.visible || !vm.loadedSprite)
      return;
    const auto &sprite = *vm.loadedSprite;
    auto *texture = renderer.MenuTexture(sprite.texture);
    if (!texture)
      return;
    const auto &uv = sprite.startPixelInclusive;
    const Tex3DS_SubTexture part{
        u16(sprite.widthPx), u16(sprite.heightPx),
        uv.x / texture->width, 1 - uv.y / texture->height,
        (uv.x + sprite.widthPx) / texture->width,
        1 - (uv.y + sprite.heightPx) / texture->height};
    const auto &color = vm.color1;
    // Enlarge anchored kanji around their original centers and bottom edges.
    const float left = offset + ((vm.anchor & 1) ? 1.f - size : -size) * sprite.widthPx / 2;
    const float top = vm.pos.y - 449 +
                      ((vm.anchor & 2) ? 1.f - size : -size / 2) * sprite.heightPx;
    Screen::Image({texture, &part}, x + left * scale, y + top * scale,
                  Rgba(color.r, color.g, color.b, 255), scale * size, scale * size);
  };
  // ascii.anm scripts 5-8 use a 128px strip with 8px end margins.
  const float markerSize = sidebar ? 1.f / scale : 1.f;
  draw(state.cursor, 64 + 56.f * value / 10000, markerSize);
  draw(state.gauge, 0);
  draw(state.human_icon, state.human_icon.pos.x - state.gauge.pos.x, markerSize);
  draw(state.youkai_icon, state.youkai_icon.pos.x - state.gauge.pos.x, markerSize);

  // Match AsciiManager::draw_percentage without changing the playfield VM.
  if (!state.ascii || !state.ascii->sprites || state.ascii->spriteCount <= 148)
    return;
  auto digit = state.percentage;
  digit.visible = true;
  digit.color1 = state.gauge.color1;
  // Size the sidebar digits independently of the narrow gauge strip.
  const float digitScale = sidebar ? 1.125f / scale : 1.f;
  digit.pos.y = sidebar ? 449 + (220.f - y) / scale : state.cursor.pos.y - 7;
  const int magnitude = std::abs(value);
  const int count = 4 + (value < 0) + (magnitude >= 10000 ? 3 : magnitude >= 1000 ? 2 : 1);
  float position = 64 + 40.f * value / 10000 - (count * 3.5f - 7.5f);
  if (sidebar) {
    // Center the visible ink. In ascii.anm the percent ends three pixels
    // right of center, while the leading 1 and 4 have different bearings.
    const int first = magnitude >= 10000 ? 1 : magnitude >= 1000 ? magnitude / 1000
                                                                : magnitude / 100;
    const int left = value < 0 ? -3 : first == 1 ? -2 : first == 4 ? -4 : -3;
    const int right = (count - 1) * 7 - 4 + 3;
    position = 64 - (left + right) * .5f * digitScale;
  }
  auto glyph = [&](int index, int advance, float size = 1.f) {
    digit.loadedSprite = &state.ascii->sprites[index];
    draw(digit, position, size * digitScale);
    position += advance * digitScale;
  };
  if (value < 0)
    glyph(148, 7);
  if (magnitude >= 10000)
    glyph(137, 7);
  if (magnitude >= 1000)
    glyph(136 + magnitude / 1000 % 10, 7);
  glyph(136 + magnitude / 100 % 10, 7);
  glyph(147, 5);
  digit.pos.y += 2 * digitScale;
  glyph(136 + magnitude / 10 % 10, 5, .8f);
  glyph(136 + magnitude % 10, 7, .8f);
  digit.pos.y -= 2 * digitScale;
  glyph(146, 0);
}
int RemainingBossSpells(const th08::EclGlobals &g) {
  if ((g.game_flags & 0x4000) || g.stage >= 9 || g.difficulty >= 5)
    return 0;
  if (g.spell_flags & 1)
    lastBossSpell = int(g.spell_number);

  // The practice catalog assigns each card to stage, boss or Last Spell music.
  const int first = th08::spells_by_stage[g.stage][0];
  const int end = first + th08::spell_stage_counts[g.stage];
  int remaining = 0;
  for (int i = 0; i < th08::spell_difficulty_counts[g.difficulty]; ++i) {
    const int id = th08::spells_by_difficulty[g.difficulty][i];
    if (id < first || id >= end || id <= lastBossSpell)
      continue;
    if (th08::spell_music(id).name_sprite != encounterSlot)
      continue;
    if (std::binary_search(std::begin(th08::last_spell_numbers),
                           std::end(th08::last_spell_numbers), id) &&
        encounterSlot != 2)
      continue;
    ++remaining;
  }
  return remaining;
}

void DrawSides(Render &renderer) {
  auto &game = app->game;
  const auto &g = game.globals;
  const auto &n = app->session.numbers;
  const int stage = std::clamp(int(g.stage), 0, 8);
  const int shot = std::clamp(int(g.shot), 0, 11);
  const int player = DialogueFace(0), enemy = DialogueFace(1);
  const bool youkai = player >= 0 ? player == 1
                      : shot < 4 ? game.player_state.motion.form.focused
                                 : bool(shot % 2);
  if (blendShot != shot) {
    playerBlend.Reset(youkai);
    blendShot = shot;
  }
  playerBlend.Select(youkai);
  playerBlend.Tick();
  for (int x : {0, 303}) {
    DrawHudMaterial(x, 0, x, 97);
    Divider(x, 25, 255);
  }
  char value[32];
  Label(49, 13, difficulties[std::clamp(int(g.difficulty), 0, 4)], 14, white,
        95);
  std::snprintf(value, sizeof value, "Stage %s", stages[stage]);
  Label(352, 13, value, 14, white, 95);
  HudColumn(renderer, 0, nullptr, player, 0, int(n.lives), int(n.bombs), 255);
  if (game.hud.boss_opacity || enemy >= 0) {
    int card = enemyName;
    if (enemy == 3) {
      // The second opponent slot holds the other participant after a swap.
      if (stage == 7)
        card = enemyName == 24 ? 23 : 24;
      else if (stage == 8)
        card = enemyName == 25 ? 32 : 25;
    }
    const int lives = game.hud.boss_present ? std::max(0, game.hud.ecl_lives) + 1 : 0;
    const int spells = game.hud.boss_present ? RemainingBossSpells(g) : 0;
    HudColumn(renderer, 1, game.dialogue_context.faces[2], enemy, card, lives, spells,
              enemy >= 0 ? 255 : game.hud.boss_opacity);
  }
  const auto &gauge = app->ascii.state.gauge;
  if ((options.info == 1 || options.info == 2) && gauge.visible &&
      game.display.dialogue.message < 0 && dialoguePanel <= 0) {
    const float scale = 240.f / 448;
    const float x = 97 + (gauge.pos.x - 32) * scale;
    const float y = (gauge.pos.y - 16) * scale;
    for (int row = 0; row < 2; ++row) {
      const int count = std::clamp(int(row ? n.bombs : n.lives), 0, 9);
      for (int i = 0; i < count; ++i)
        Tile(Crop(Art::h0, 64 + row * 16, 80, 16, 16),
             x + i * 14 * scale, y - (50 - row * 16) * scale,
             scale, gauge.color1.a);
    }
  }
  if (!SidebarInfo())
    return;
  Divider(0, 212, 255);
  Divider(303, 212, 255);
  Tile(Crop(Art::h0, 0, 192, 40, 16), 307, 218);
  std::snprintf(value, sizeof value, "%d", n.time_orbs);
  AsciiText(395, 226, value, 12, white, 2, 46);
  Gauge(renderer, 4, 228, 89, n.gauge, GaugePlacement::Sidebar);
}
