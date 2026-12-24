#pragma once

#include <vector>
#include <JapaneseFonts.hpp>
#include <span>
#include <string>
#include <TexturePixels.hpp>

namespace Th08Ctr
{
inline constexpr char DataFolder[] = "sdmc:/3ds/th08";
inline constexpr char AssetFolder[] = "sdmc:/3ds/th08/assets";
class Assets
{
public:
    bool Open();
    std::vector<th08::u8> Read(const char *name);
    std::vector<th08::u8> ReadPrefix(const char *name, unsigned limit);
    bool Write(const char *name, const th08::u8 *data, unsigned length);
    std::vector<std::string> UserReplays() const;
};
bool LoadBackground(const char *path, th08::TexturePixels &image);
bool InitializeFonts(th08::JapaneseFonts &fonts);
}
