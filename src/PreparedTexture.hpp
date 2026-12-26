#pragma once

#include <citro3d.h>
#include <string_view>
#include <TexturePixels.hpp>

namespace Th08Ctr
{
// Converter textures have either the normal or reduced-color suffix.
constexpr bool MatchesPreparedTexture(std::string_view name, std::string_view token)
{
    if (!name.starts_with(token))
        return false;
    const auto suffix = name.substr(token.size());
    return suffix == ".p8t" || suffix == "s.p8t";
}

bool ReadPreparedTexture(const char *name, th08::TexturePixels &image);
bool IsSupplementalReadAhead(std::string_view prepared);
bool IsSpellReadAhead(std::string_view prepared);
bool IsTransientStageReadAhead(std::string_view prepared);
bool IsLateDialogueReadAhead(std::string_view prepared);
bool IsMeasuredStageReadAhead(std::string_view prepared,unsigned stage);
void ClearLateDialogueReadAhead();
void CachePreparedTexture(const th08::TexturePixels &image);
bool UploadPreparedTexture(C3D_Tex &texture, const th08::TexturePixels &image, bool reclaim);
bool UploadGeneratedTexture(C3D_Tex &texture, const th08::TexturePixels &image, bool reclaim);
}
