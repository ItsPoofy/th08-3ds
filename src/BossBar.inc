// TH07 ctr/BossBar.cpp, projected through TH08's two screen layouts.
namespace BossBar {
using Float2 = th08::Vec2;
using Vertex = TouhouCtr::BasicSpriteVertex<th08::Vec3, th08::Vec2>;
C3D_Tex artwork{};
const th08::EclVm* actor = nullptr;
Float2 center{};
float scale, opacity, health, marker;
u32 tint;
// TH20 front.anm 374-377: 38 segments, radius 112, width 8, borders 108/116.
// Use the same half-size ring as TH06. Keep the 10-frame entrance and 20-frame
// exit.
constexpr int Segments = 38;
constexpr float Tau = 6.28318530718f;
Float2 unit[Segments + 1];
Float2 At(float fraction) {
  const float scaled = std::clamp(fraction, 0.f, 1.f) * Segments;
  const int index = std::min(Segments, int(scaled));
  if (index == Segments || scaled == index) return unit[index];
  const float angle = -Tau * fraction - Tau * .25f;
  return {std::cos(angle), std::sin(angle)};
}

void Quad(const Float2* points, float x0, float y0, float x1, float y1) {
  Vertex vertices[4];
  for (int i = 0; i < 4; ++i) {
    auto& v = vertices[i];
    v.position = {center.x + points[i].x * scale,
                  center.y + points[i].y * scale, 0};
    v.diffuse = tint;
    v.textureUV = {(i & 1 ? x1 : x0) / 32.f, 1 - (i >= 2 ? y1 : y0) / 32.f};
  }
  Batch::CachedQuads(artwork, vertices);
}
void Arc(float radius, float width, float fraction, float x0, float x1) {
  const float end = std::clamp(fraction, 0.f, 1.f) * Segments;
  for (int segment = 0; segment < int(std::ceil(end)); segment++) {
    const auto& a = unit[segment];
    const auto b = end >= segment + 1 ? unit[segment + 1] : At(fraction);
    const float inner = radius - width * .5f, outer = radius + width * .5f;
    Float2 points[] = {{a.x * inner, a.y * inner},
                       {a.x * outer, a.y * outer},
                       {b.x * inner, b.y * inner},
                       {b.x * outer, b.y * outer}};
    Quad(points, x0, .5f, x1, 31.5f);
  }
}
void PhaseMarker() {
  if (marker <= 0 || marker >= 1) return;
  const auto radial = At(marker);
  const Float2 tangent{-radial.y, radial.x};
  Float2 points[4];
  for (int i = 0; i < 4; i++) {
    const float r = i >= 2 ? 59.f : 53.f, t = i & 1 ? 1.5f : -1.5f;
    points[i] = {radial.x * r + tangent.x * t, radial.y * r + tangent.y * t};
  }
  Quad(points, 20.5f, .5f, 25.5f, 11.5f);
}
// TH07 GameplayHud::UpdateTimer and SpellHud::DrawInfo use 640x480 coordinates.
C3D_Tex spellHud{};
float timerY, timerTarget, timerFrom, timerFrame;
float TimerCenterY() {
  const auto& game = app->game;
  const float home = FieldLayout() ? 24.f : 39.f;
  const float target = (game.globals.spell_flags & 1) ? 67.f : home;
  if (!game.hud.boss_present || !timerY) {
    timerTarget = timerY = home;
    timerFrame = 60;
  }
  if (target != timerTarget) {
    timerFrom = timerY;
    timerTarget = target;
    timerFrame = 0;
  }
  if (!game.paused && !game.retrying && timerFrame < 60) {
    timerFrame = std::min(60.f, timerFrame + app->animations.timing.rate);
    const float t = timerFrame / 60;
    const float weight = t < .5f ? 2 * t * t : 1 - 2 * (1 - t) * (1 - t);
    timerY = timerFrom + (target - timerFrom) * weight;
  }
  return timerY;
}
constexpr float FieldRight = 416.f;
constexpr float BonusLeft = 206.f, BonusRight = 316.f, HistoryLeft = 322.f;

void Glyph(u32 color, int sx, int sy, int w, int h, float x, float y) {
  const Tex3DS_SubTexture part{u16(w),           u16(h),
                               sx / 512.f,       1 - sy / 64.f,
                               (sx + w) / 512.f, 1 - (sy + h) / 64.f};
  const bool field = FieldLayout();
  Batch::Image({&spellHud, &part}, (field ? 97 : 56) + (x - 32) * scale,
               (field ? 0 : 8) + (y - 16) * scale, color, scale, scale);
}
// TH06 BossSpellHud uses the ink bounds of the 12px glyphs and overlaps
// adjacent outlines by one pixel. The slash occupies the last cell.
struct Ink {
  int left, right;
};
constexpr Ink bounds[] = {{0, 10}, {3, 7}, {0, 10}, {1, 9},  {0, 10}, {1, 9},
                          {1, 10}, {1, 9}, {1, 9},  {1, 10}, {1, 4},  {0, 5}};

void Number(u32 face, const char* text, float right, float top,
            u8 outlineAlpha) {
  for (bool outline : {true, false}) {
    const u32 color = outline ? u32(outlineAlpha) << 24 : face;
    float x = right - 1;
    for (const char* p = text + std::strlen(text); p != text;) {
      const char c = *--p;
      const int index = c == '/' ? 11 : c - '0';
      const auto ink = bounds[index];
      x -= ink.right - ink.left - 1;
      if (outline)
        Glyph(color, index * 26, 40, 13, 19, x - ink.left - 1, top - 1);
      else
        Glyph(color, index * 22, 0, 11, 17, x - ink.left, top);
    }
  }
}
void DrawInfo() {
  const auto& state = app->game.globals;
  const auto& title = state.spell_vms[7];
  const auto& indicator = state.spell_vms[13];
  if (!title.visible || !title.loadedSprite || (state.spell_flags & 1024) ||
      state.spell_number >= 222 || unsigned(state.shot) >= 12)
    return;
  const float slide = title.pos.x - 256;
  float top =
      FieldLayout() ? 16 + title.loadedSprite->heightPx * 1.15f + 3 : 37.f;
  const float t =
      std::clamp((indicator.currentTimeInScript.current - 90) / 30.f, 0.f, 1.f);
  if (!indicator.visible || t <= 0) return;
  const float ease = t < .5f ? 2 * t * t : 1 - 2 * (1 - t) * (1 - t);
  top = std::round(top + 20 * (1 - ease));
  const u32 color = Rgba(255, 255, 255, u8(indicator.color1.a * t));
  const auto& record = app->session.records[state.spell_number];
  const auto& data =
      (state.game_flags & 0x4000) ? record.practice : record.game;
  char history[8], score[16];
  std::snprintf(history, sizeof history, "%02u/%02u",
                std::min(99u, unsigned(data.captures[state.shot])),
                std::min(99u, unsigned(data.attempts[state.shot])));
  std::snprintf(score, sizeof score, "%u", unsigned(state.spell_bonus));
  const bool capturing = state.spell_flags & 4;
  const float extra =
      capturing ? 9.f * std::max(0, int(std::strlen(score)) - 7) : 0.f;
  Glyph(color, 0, 24, 48, 16, BonusLeft + slide - extra, top);
  if (capturing)
    Number(color, score, BonusRight + slide, top, indicator.color1.a);
  else
    Glyph(color, 256, 24, 48, 16, BonusRight + slide - 48, top);
  Glyph(color, 112, 24, 64, 16, HistoryLeft + slide, top);
  Number(color, history, FieldRight + slide, top, indicator.color1.a);
}
void Draw(bool field) {
  auto& game = app->game;
  if (!game.hud.boss_present)
    timerY = 0;
  if (options.boss || game.display.dialogue.message >= 0 ||
      game.display.clear_frames) {
    actor = nullptr;
    opacity = 0;
    return;
  }
  if (game.paused || game.retrying) return;
  auto* next = game.hud.boss_present ? game.globals.boss_slots[0] : nullptr;
  if (next && next->initial_life <= 0) next = nullptr;
  scale = field ? 240.f / 448 : .5f;
  if (next) {
    if (actor != next) {
      health = 0;
      actor = next;
    }
    center = {(field ? 97 : 56) + next->resolved_position.x * scale,
              (field ? 0 : 8) + next->resolved_position.y * scale};
    const float target =
        std::clamp(float(next->life) / next->initial_life, 0.f, 1.f);
    health = std::clamp(target, health - .04f, health + .1f);
    marker = -1;
    for (const int threshold : next->life_thresholds)
      if (threshold > 0 && threshold < next->life)
        marker = std::max(marker, float(threshold) / next->initial_life);
  }
  opacity = std::clamp(opacity + (next ? .1f : -.05f), 0.f, 1.f);
  if (!opacity) {
    actor = nullptr;
    return;
  }
  Batch::Flush();
  if (field)
    C3D_SetScissor(GPU_SCISSOR_NORMAL, 0, 97, 240, 303);
  else
    C3D_SetScissor(GPU_SCISSOR_NORMAL, 8, 152, 232, 344);
  tint = u32(opacity * 255) << 24;
  Arc(56, 4, health, 3.5f, 6.5f);
  tint |= 0xffffff;
  Arc(54, 1, 1, 12.5f, 15.5f);
  Arc(58, 1, 1, 12.5f, 15.5f);
  Arc(56, 4, health, .5f, 7.5f);
  PhaseMarker();
  DrawInfo();

  Batch::Flush();
  C3D_SetScissor(GPU_SCISSOR_DISABLE, 0, 0, 0, 0);
}
void Init() {
  for (int i = 0; i <= Segments; ++i) {
    const float angle = -Tau * i / Segments - Tau * .25f;
    unit[i] = {std::cos(angle), std::sin(angle)};
  }
  std::memcpy(spellHud.data, UiArt::spellHud, sizeof UiArt::spellHud);
  C3D_TexFlush(&spellHud);
  C3D_TexSetFilter(&spellHud, GPU_LINEAR, GPU_LINEAR);
  std::memcpy(artwork.data, UiArt::bossRing, sizeof UiArt::bossRing);
  C3D_TexFlush(&artwork);
  C3D_TexSetFilter(&artwork, GPU_LINEAR, GPU_LINEAR);
}
}  // namespace BossBar
