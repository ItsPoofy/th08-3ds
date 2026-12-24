#include "Assets.hpp"

#include <3ds.h>
#include <array>
#include <cp932_map.hpp>
#include <touhou_ctr/TiledTexture.hpp>

namespace Th08Ctr
{
bool InitializeFonts(th08::JapaneseFonts &fonts)
{
    std::vector<th08::u8> blend(16 * 32 * 256);
    for (unsigned coverage = 0; coverage < 16; coverage++)
        for (unsigned previous = 0; previous < 32; previous++)
            for (unsigned next = 0; next < 256; next++)
                blend[(coverage * 32 + previous) * 256 + next] =
                    (previous * 255 * (15-coverage) + next * 31 * coverage + 1912) / 3825;
    return fonts.encoding.load(th08Cp932, sizeof(th08Cp932)) && fonts.load_blend(blend.data(), blend.size());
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
