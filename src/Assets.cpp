#include "Menu.hpp"
#include "Assets.hpp"
#include "SaveTransaction.hpp"
#include "PreparedTexture.hpp"

#include <algorithm>
#include <array>
#include <cstring>
#include <cerrno>
#include <unistd.h>
#include <dirent.h>
#include <sys/stat.h>

namespace Th08Ctr
{
namespace
{
struct Replacement
{
    const char *file;
    unsigned size, start, end, length;
    const char *bytes;
};
#include <dialogue_en.hpp>

void Translate(const std::string &file, std::vector<th08::u8> &data)
{
    if (data.size() < 8)
        return;
    unsigned count;
    std::memcpy(&count, data.data(), 4);
    if (count > (data.size() - 4) / 4)
        return;
    std::vector<unsigned> original(count);
    std::memcpy(original.data(), data.data() + 4, 4 * count);
    auto offsets = original;
    std::vector<th08::u8> result;
    unsigned position = 0;
    for (const auto &box : translations)
    {
        if (file != box.file || data.size() != box.size)
            continue;
        result.insert(result.end(), data.begin() + position, data.begin() + box.start);
        result.insert(result.end(), box.bytes, box.bytes + box.length);
        position = box.end;
        for (unsigned i = 0; i < count; ++i)
            if (original[i] >= position)
                offsets[i] += box.length - (box.end - box.start);
    }
    if (!position)
        return;
    result.insert(result.end(), data.begin() + position, data.end());
    std::memcpy(result.data() + 4, offsets.data(), 4 * count);
    data.swap(result);
}

constexpr unsigned DataLimit = 16 * 1024 * 1024;
std::string Path(const char *name)
{
    std::string path(name);
    for (auto &c : path)
    {
        if (c == '\\')
            c = '/';
        else if (c >= 'A' && c <= 'Z')
            c += 'a' - 'A';
    }
    while (path.starts_with("./"))
        path.erase(0, 2);
    return path;
}

bool ReplayName(const std::string &name)
{
    return name.starts_with("th8_") && name.ends_with(".rpy") &&
           name.size() <= 64 && name.find_first_not_of("abcdefghijklmnopqrstuvwxyz0123456789._-") == std::string::npos;
}

bool UserFile(const std::string &path)
{
    return path == "menu.cfg" || path == "catchup.cfg" || path == "th08.cfg" || path == "score.dat" || path == "score.txt" ||
           (path.starts_with("replay/") && ReplayName(path.substr(7)));
}

std::string LocalPath(const std::string &path)
{
    return std::string(DataFolder) + "/" + path;
}

std::vector<th08::u8> ReadDisk(const std::string &relative, unsigned limit, bool prefix)
{
    std::vector<th08::u8> data;
    auto *file = std::fopen(relative.c_str(), "rb");
    if (!file)
        return data;
    if (std::fseek(file, 0, SEEK_END) == 0)
    {
        const long size = std::ftell(file);
        if (size > 0 && (prefix || static_cast<unsigned long>(size) <= limit) &&
            std::fseek(file, 0, SEEK_SET) == 0)
        {
            data.resize(std::min(static_cast<unsigned long>(limit), static_cast<unsigned long>(size)));
            if (std::fread(data.data(), 1, data.size(), file) != data.size())
                data.clear();
        }
    }
    std::fclose(file);
    return data;
}

struct SaveFiles
{
    SaveTransaction::Info Stat(const std::string &path)
    {
        struct stat st{};
        if (stat(path.c_str(), &st) != 0)
            return {errno == ENOENT ? SaveTransaction::Kind::Missing : SaveTransaction::Kind::Error};
        if (!S_ISREG(st.st_mode) || st.st_size < 0)
            return {SaveTransaction::Kind::Other};
        return {SaveTransaction::Kind::Regular, static_cast<std::uint64_t>(st.st_size)};
    }
    bool Read(const std::string &path, void *output, unsigned length)
    {
        const auto data = ReadDisk(path, length, false);
        if (data.size() != length)
            return false;
        std::memcpy(output, data.data(), length);
        return true;
    }
    bool Write(const std::string &path, const void *data, unsigned length)
    {
        auto *file = std::fopen(path.c_str(), "wb");
        if (!file)
            return false;
        const bool written = std::fwrite(data, 1, length, file) == length;
        const bool flushed = std::fflush(file) == 0;
        const bool synced = flushed && fsync(fileno(file)) == 0;
        const bool closed = std::fclose(file) == 0;
        return written && flushed && synced && closed;
    }
    bool Move(const std::string &from, const std::string &to)
    {
        // libctru may delete an existing destination inside rename.
        return Stat(from).kind == SaveTransaction::Kind::Regular &&
               Stat(to).kind == SaveTransaction::Kind::Missing &&
               std::rename(from.c_str(), to.c_str()) == 0;
    }
    bool Remove(const std::string &path)
    {
        const auto info = Stat(path);
        return info.kind == SaveTransaction::Kind::Missing ||
               (info.kind == SaveTransaction::Kind::Regular && std::remove(path.c_str()) == 0);
    }
};

}

bool Assets::Open()
{
    const auto marker = ReadDisk(std::string(AssetFolder) + "/asset-version.txt", 64, false);
    const std::string version(marker.begin(), marker.end());
    if (version != "th08-assets-1\n" && version != "th08-assets-1\r\n")
        return false;
    mkdir(LocalPath("replay").c_str(), 0777);
    return true;
}

std::vector<th08::u8> Assets::Read(const char *name)
{
    auto path = Path(name);
    if (UserFile(path))
    {
        SaveFiles files;
        return ReadDisk(SaveTransaction::Readable(files, SaveTransaction::Paths(LocalPath(path))), DataLimit, false);
    }
    const auto slash = path.rfind('/');
    const auto filename = path.substr(slash == std::string::npos ? 0 : slash+1);
    if (filename.find_first_not_of("abcdefghijklmnopqrstuvwxyz0123456789._-") != std::string::npos)
        return {};
    if (Menu::options.newSprites && filename.starts_with("player") && filename.ends_with(".anm"))
    {
        auto data = ReadDisk(std::string(AssetFolder) + "/new/" + filename, DataLimit, false);
        if (!data.empty())
            return data;
    }
    auto data = ReadDisk(std::string(AssetFolder) + "/" + filename, DataLimit, false);
    if (!Menu::options.japanese && filename.starts_with("msg") && filename.ends_with(".dat"))
        Translate(filename, data);
    return data;
}

std::vector<th08::u8> Assets::ReadPrefix(const char *name, unsigned limit)
{
    auto bytes = Read(name);
    if (bytes.size() > limit)
        bytes.resize(limit);
    return bytes;
}

bool Assets::Write(const char *name, const th08::u8 *data, unsigned length)
{
#ifdef TH08_MENU_AUDIT
    return true;
#endif
    const auto path = Path(name);
    if (!UserFile(path) || length > DataLimit)
        return false;
    SaveFiles files;
    return SaveTransaction::Write(files, SaveTransaction::Paths(LocalPath(path)), data, length);
}

std::vector<std::string> Assets::UserReplays() const
{
    std::vector<std::string> names;
    auto *folder = opendir(LocalPath("replay").c_str());
    if (!folder)
        return names;
    while (const auto *entry = readdir(folder))
    {
        const std::string name(entry->d_name);
        if (name.starts_with("th8_ud") && ReplayName(name))
            names.push_back(name);
    }
    closedir(folder);
    std::sort(names.begin(), names.end());
    return names;
}

bool LoadBackground(const char *input, th08::TexturePixels &image)
{
    auto path = Path(input);
    if (const auto slash = path.rfind('/'); slash != std::string::npos)
        path.erase(0, slash+1);
    if (path.find_first_not_of("abcdefghijklmnopqrstuvwxyz0123456789._-") != std::string::npos)
        return false;
    return ReadPreparedTexture((path+".p8t").c_str(), image);
}
}
