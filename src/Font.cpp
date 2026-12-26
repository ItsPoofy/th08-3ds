#include "Assets.hpp"
#include "Menu.hpp"
#include <AnmLayout.hpp>

#include <3ds.h>
#include <array>
#include <algorithm>
#include <cstring>
#include <cp932_map.hpp>
#include <touhou_ctr/TiledTexture.hpp>

namespace Th08Ctr
{
namespace {
const th08::JapaneseFonts *dialogueFonts = nullptr;
}
bool InitializeFonts(th08::JapaneseFonts &fonts)
{
    std::vector<th08::u8> blend(16 * 32 * 256);
    for (unsigned coverage = 0; coverage < 16; coverage++)
        for (unsigned previous = 0; previous < 32; previous++)
            for (unsigned next = 0; next < 256; next++)
                blend[(coverage * 32 + previous) * 256 + next] =
                    (previous * 255 * (15-coverage) + next * 31 * coverage + 1912) / 3825;
    if (!fonts.encoding.load(th08Cp932, sizeof(th08Cp932)) || !fonts.load_blend(blend.data(), blend.size()))
        return false;
    dialogueFonts = &fonts;
    return true;
}

char *Menu::DialogueLineEnd(char *text, const th08::AnmVm &vm)
{
    // AnmText rasterizes glyphs at twice the sprite resolution, then draws
    // the strip at 1.6x. Use the same font and CP932 decoder for wrapping.
    const auto &sprite = *vm.loadedSprite;
    const int fontWidth = vm.fontWidth ? vm.fontWidth : 15;
    const bool bold = fontWidth > 8;
    const int rasterHeight = bold ? int(fontWidth * sprite.scaleFactor.x) : 8;
    const auto *font = dialogueFonts->find(rasterHeight * 2 - (bold ? 2 : 0), bold ? 600 : 400);
    const float stripWidth = std::min(220.f, sprite.widthPx);
    const int sourceWidth = std::min(int(sprite.width) * 2, 1024);
    const int inkLimit = int(stripWidth * sprite.scaleFactor.x * sourceWidth / sprite.width) - 4;
    const auto *first = reinterpret_cast<const th08::u8 *>(text);
    const auto *end = first + std::strlen(text);
    const auto *cursor = first;
    const auto *wordEnd = first;
    const auto *fit = first;
    int advance = 0;
    while (cursor < end) {
        const auto *start = cursor;
        const auto code = dialogueFonts->encoding.next(cursor, end);
        const auto *glyph = font ? font->find(code) : nullptr;
        if (!glyph && font) glyph = font->find(0x30fb);
        // The raster substitutes the middle dot for unsupported characters.
        // Reserve a complete cell if even that glyph is unavailable.
        const int glyphAdvance = glyph ? glyph->advance : rasterHeight * 2;
        const int glyphExtent = glyph ? std::max<int>(glyphAdvance, glyph->left + glyph->width) : glyphAdvance;
        if (advance + glyphExtent > inkLimit) {
            if (fit == first) fit = cursor;
            break;
        }
        if (code == ' ') wordEnd = start;
        advance += glyphAdvance;
        fit = cursor;
    }
    if (fit != end && *fit != ' ' && wordEnd != first) fit = wordEnd;
    return text + (fit - first);
}
}

namespace th08
{
bool sdl_glyph(i32 height, i32 weight, u16 code, JapaneseFont::Glyph &glyph, std::vector<u8> &pixels)
{
    if (height < 1 || height > 64 || R_FAILED(fontEnsureMapped()))
        return false;
    const auto *info = fontGetGlyphInfo(nullptr);
    if (info->sheetFmt != GPU_A4 && info->sheetFmt != GPU_A8)
        return false;
    const int index = fontGlyphIndexFromCodePoint(nullptr, code);
    if (index < 0)
        return false;
    fontGlyphPos_s position{};
    fontCalcGlyphPos(&position, nullptr, index, 0, 1, 1);
    if (position.sheetIndex < 0 || position.sheetIndex >= info->nSheets)
        return false;
    const auto *sheet = static_cast<const u8 *>(fontGetGlyphSheetTex(nullptr, position.sheetIndex));
    const auto width = unsigned(position.width);
    const unsigned left = unsigned(position.texcoord.left * info->sheetWidth + .5f);
    const unsigned top = unsigned((1.f-position.texcoord.top) * info->sheetHeight + .5f);
    if (left+width > info->sheetWidth || top+info->cellHeight > info->sheetHeight)
        return false;
    const unsigned rows = height, columns = (width*rows+info->cellHeight-1)/info->cellHeight;
    const bool bold = weight >= 700 && columns;
    glyph = {code, 0, i16(position.xAdvance*rows/info->cellHeight+.5f),
             i16(position.xOffset*rows/info->cellHeight), 0, u16(columns+bold), u16(rows)};
    pixels.assign(glyph.width*rows, 0);
    // Morton X and Y bits do not overlap and tile coordinates add.
    // Keep the original unsigned sampling coordinates and nibble selection.
    if(columns<=128){
        std::array<unsigned,128> xOffsets;
        for(unsigned x=0;x<columns;++x)
            xOffsets[x]=TouhouCtr::TexelOffset(left+x*width/columns,0,info->sheetWidth);
        for(unsigned y=0;y<rows;++y){
            const auto yOffset=TouhouCtr::TexelOffset(0,top+y*info->cellHeight/rows,info->sheetWidth);
            auto* dest=pixels.data()+y*glyph.width;
            for(unsigned x=0;x<columns;++x){
                const auto offset=yOffset+xOffsets[x];
                const u8 alpha=info->sheetFmt==GPU_A8?sheet[offset]>>4:
                    (sheet[offset/2]>>((offset&1)*4))&15;
                dest[x]=std::max(dest[x],alpha);
                if(bold)dest[x+1]=std::max(dest[x+1],alpha);
            }
        }
        return true;
    }
    for (unsigned y = 0; y < rows; y++)
    {
        for (unsigned x = 0; x < columns; x++)
        {
            const auto sx = left + x*width/columns, sy = top + y*info->cellHeight/rows;
            const auto offset = TouhouCtr::TexelOffset(sx, sy, info->sheetWidth);
            const u8 alpha = info->sheetFmt == GPU_A8 ? sheet[offset] >> 4 :
                (sheet[offset/2] >> ((offset&1)*4)) & 15;
            auto *pixel = pixels.data() + y*glyph.width + x;
            pixel[0] = std::max(pixel[0], alpha);
            if (bold)
                pixel[1] = std::max(pixel[1], alpha);
        }
    }
    return true;
}
}
