void Background(int index);
bool drawingPanel;

// Retain only menu geometry. All referenced textures belong to the persistent
// UI atlases.
struct MenuQuad {
  C3D_Tex *texture;
  Tex3DS_SubTexture region;
  float x, y, w, h;
  u32 colors[4];
  bool triangle = false;
  float tipX = 0, tipY = 0;

  void Draw(float dx, float dy, float opacity) const {
    const auto tint = [&](u32 c) {
      return (c & 0xffffffu) | (u32((c >> 24) * opacity) << 24);
    };
    if (texture) {
      auto *resident = texture;
      // Retained menu geometry can outlive an art page's VRAM/FCRAM storage.
      for(unsigned i=0;i<std::size(artPages);++i)
          if(resident==&artPages[i]) { resident=ArtPage(i); break; }
      for (unsigned i = 0; i < std::size(backgrounds); ++i)
        if (resident == &backgrounds[i]) {
          resident = BackgroundSheet(i);
          break;
        }
      for (unsigned i = 0; i < std::size(buttonSheets); ++i)
        if (resident == &buttonSheets[i]) {
          resident = ButtonSheet(i);
          break;
        }
      if(resident && resident->data)
        Batch::Image({resident, &region}, x + dx, y + dy, tint(colors[0]), w, h);
    }

    else if (triangle)
      Batch::Triangle(x + dx, y + dy, w + dx, h + dy, tipX + dx, tipY + dy,
                      tint(colors[0]));
    else
      Batch::Rectangle(x + dx, y + dy, 0, w, h, tint(colors[0]),
                       tint(colors[1]), tint(colors[2]), tint(colors[3]));
  }
};
using Layer = std::vector<MenuQuad>;
struct Screen {
  inline static Layer *layer = nullptr;
  static void Image(TouhouCtr::ScreenImage image, float x, float y, u32 color,
                    float sx, float sy) {
    if (!layer)
      Batch::Image(image, x, y, color, sx, sy);
    else
      layer->push_back({image.tex, *image.subtex, x, y, sx, sy, {color}});
  }
  static void Rectangle(float x, float y, float z, float w, float h, u32 a,
                        u32 b, u32 c, u32 d) {
    if (!layer)
      Batch::Rectangle(x, y, z, w, h, a, b, c, d);
    else
      layer->push_back({nullptr, {}, x, y, w, h, {a, b, c, d}});
  }
  static void Solid(float x, float y, float z, float w, float h, u32 color) {
    Rectangle(x, y, z, w, h, color, color, color, color);
  }
  static void Triangle(float x, float y, float x1, float y1, float x2, float y2,
                       u32 color) {
    if (!layer)
      Batch::Triangle(x, y, x1, y1, x2, y2, color);
    else
      layer->push_back({nullptr, {}, x, y, x1, y1, {color}, true, x2, y2});
  }
};
