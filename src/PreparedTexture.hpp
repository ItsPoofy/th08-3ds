#pragma once

#include <citro3d.h>
#include <string_view>
#include <TexturePixels.hpp>

namespace Th08Ctr
{
bool ReadPreparedTexture(const char *name, th08::TexturePixels &image);
bool IsSupplementalReadAhead(std::string_view prepared);
bool IsSpellReadAhead(std::string_view prepared);
bool IsTransientStageReadAhead(std::string_view prepared);
bool IsLateDialogueReadAhead(std::string_view prepared);
bool IsMeasuredStageReadAhead(std::string_view prepared,unsigned stage);
void ClearLateDialogueReadAhead();
void CachePreparedTexture(const th08::TexturePixels &image);
bool UploadPreparedTexture(C3D_Tex &texture, const th08::TexturePixels &image);
bool UploadGeneratedTexture(C3D_Tex &texture, const th08::TexturePixels &image);
}
