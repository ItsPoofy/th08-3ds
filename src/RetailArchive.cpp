#include "RetailArchive.hpp"
#include <limits>

namespace Th08Ctr
{
RetailArchive::~RetailArchive()
{
    if (file)
        std::fclose(file);
}

bool RetailArchive::Open(const char *path)
{
    if (file)
        return false;
    file = std::fopen(path, "rb");
    if (!file)
        return false;

    if (std::fseek(file, 0, SEEK_END) == 0)
    {
        const long bytes = std::ftell(file);
        if (bytes > 0 && static_cast<unsigned long>(bytes) <= std::numeric_limits<th08::u32>::max())
        {
            length = static_cast<th08::u32>(bytes);
            if (archive.open(*this))
                return true;
        }
    }
    std::fclose(file);
    file = nullptr;
    length = 0;
    return false;
}

bool RetailArchive::read(th08::u32 offset, th08::u8 *output, th08::u32 count)
{
    return std::fseek(file, static_cast<long>(offset), SEEK_SET) == 0 &&
           std::fread(output, 1, count, file) == count;
}

std::vector<th08::u8> RetailArchive::Read(const char *name)
{
    std::vector<th08::u8> bytes;
    if (!archive.read(name, bytes))
        bytes.clear();
    return bytes;
}
}
