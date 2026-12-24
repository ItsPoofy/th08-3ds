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
                               t.x / 1024.f,
                               1 - t.y / 1024.f,
                               (t.x + t.w) / 1024.f,
                               1 - (t.y + t.h) / 1024.f};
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
      const Tex3DS_SubTexture part{u16(t.w), 16, t.x / 1024.f, 1 - t.y / 1024.f,
                                   (t.x + t.w) / 1024.f, 1 - (t.y + 16) / 1024.f};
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

void Pattern(int x, int width) {
  for (int y = 0; y < 240; y += 32)
    for (int dx = 0; dx < width; dx += 32)
      Tile(Crop(Art::h0, 0, 224, std::min(32, width - dx),
                std::min(32, 240 - y)),
           x + dx, y);
}
// TH07 GameplayHud::PortraitInset, applied to the active TH08 ANM crop.
int PortraitInset(const C3D_Tex &texture, int x, int y, int width, int height) {
  if ((texture.fmt != GPU_RGBA8 && texture.fmt != GPU_RGBA4) || x < 0 ||
      y < 0 || x + width > texture.width || !texture.data)
    return 0;
  const int rows = std::min(height, texture.height - y);
  for (int row = 0; row < rows; ++row) {
    int opaque = 0;
    for (int col = 0; col < width; ++col) {
      const auto offset =
          TouhouCtr::TexelOffset(x + col, y + row, texture.width);
      const bool solid =
          texture.fmt == GPU_RGBA8
              ? (static_cast<const u32 *>(texture.data)[offset] & 255) >= 224
              : (static_cast<const u16 *>(texture.data)[offset] & 15) >= 14;
      if (solid && ++opaque == 8)
        return std::max(0, row - 12);
    }
  }
  return 0;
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

void Face(Render &renderer, const th08::AnmLoadedSprite &sprite, int x, int top,
          int alpha, int cacheIndex) {
  if (sprite.widthPx <= 0 || sprite.heightPx <= 0)
    return;
  auto *tex = renderer.MenuTexture(sprite.texture);
  if (!tex)
    return;
  const int width = std::min(126, int(sprite.widthPx));
  const float scale = 97.f / 126;
  const int u =
      int(sprite.startPixelInclusive.x) + (int(sprite.widthPx) - width) / 2;
  const int origin = int(sprite.startPixelInclusive.y);
  struct Inset {
    const void *data;
    unsigned handle;
    int u, v, rows;
  };
  static Inset cache[3]{};
  auto &inset = cache[cacheIndex];
  if (inset.data != tex->data || inset.handle != sprite.texture ||
      inset.u != u || inset.v != origin)
    inset = {tex->data, sprite.texture, u, origin,
             PortraitInset(*tex, u, origin, width, int(sprite.heightPx))};
  const float v = origin + inset.rows;
  const int height = std::min(int(sprite.heightPx) - inset.rows,
                              int((240 - top) / scale + .5f));
  if (height <= 0)
    return;
  const Tex3DS_SubTexture part{u16(width),
                               u16(height),
                               float(u) / tex->width,
                               1 - v / tex->height,
                               float(u + width) / tex->width,
                               1 - (v + height) / tex->height};
  Screen::Image({tex, &part}, x + (97 - width * scale) / 2, top,
                Rgba(255, 255, 255, alpha), scale, scale);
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
                              1 - tile.y / 1024.f, (tile.x + tile.w) / 1024.f,
                              1 - (tile.y + tile.h) / 1024.f};
  const float sx = name ? .9f : std::min(1.f, 97.f / tile.w);
  const float y = (SidebarInfo() ? 0 : 54) + (name ? 156.f : 147.5f - tile.h * .5f);
  Screen::Image({&buttonSheet, &part}, center - tile.w * sx * .5f, y,
                Rgba(255, 255, 255, alpha), sx, name ? .9f : 1.f);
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
    if (sprite)
      Face(renderer, *sprite, x, 36,
           opacity * (slot >= 0 ? portraitAlpha[slot] : 199) / 255, cacheIndex);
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
    const int top = SidebarInfo() ? 136 : 190;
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
  for (int i = 0; i < (side ? 1 : 2); ++i) {
    const int left = x + (side ? 31 : 10 + 43 * i);
    const int count = std::clamp(i ? secondValue : firstValue, 0, 99);
    char value[4];
    std::snprintf(value, sizeof value, "%d", count);
    Tile(Crop(Art::h0, 64 + 16 * i, 80, 16, 16), left, y, 1, alpha);
    Label(left + 25, y + 8, value, count > 9 ? 13 : 16,
          Rgba(255, 255, 255, alpha));
  }
}
void Gauge(Render &renderer, float x, float y, float width, int value) {
  const auto &state = app->ascii.state;
  if (!state.gauge.visible)
    return;
  const float scale = width / 128.f;
  auto draw = [&](const th08::AnmVm &vm, float offset) {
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
    const float left = offset - ((vm.anchor & 1) ? 0 : sprite.widthPx / 2);
    const float top = vm.pos.y - 449 - ((vm.anchor & 2) ? 0 : sprite.heightPx / 2);
    Screen::Image({texture, &part}, x + left * scale, y + top * scale,
                  Rgba(color.r, color.g, color.b, 255), scale, scale);
  };
  // ascii.anm scripts 5-8 use a 128px strip with 8px end margins.
  draw(state.cursor, 64 + 56.f * value / 10000);
  draw(state.gauge, 0);
  draw(state.human_icon, state.human_icon.pos.x - state.gauge.pos.x);
  draw(state.youkai_icon, state.youkai_icon.pos.x - state.gauge.pos.x);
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
    Pattern(x, 97);
    Screen::Solid(x, 0, 0, 97, 240, Rgba(17, 9, 27, 173));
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
    HudColumn(renderer, 1, game.dialogue_context.faces[2], enemy, card, game.hud.ecl_lives, 0,
              enemy >= 0 ? 255 : game.hud.boss_opacity);
  }
  const auto &gauge = app->ascii.state.gauge;
  if ((options.info == 1 || options.info == 2) && gauge.visible) {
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
  std::snprintf(value, sizeof value, "Time %d", n.time_orbs);
  Label(351.5f, 226, value, 11, white, 84);
  std::snprintf(value, sizeof value, "Gauge %+.2f%%", n.gauge / 100.0);
  Label(48.5f, 220, value, 11, white, 84);
  Gauge(renderer, 4, 228, 89, n.gauge);
}
