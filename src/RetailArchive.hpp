#pragma once

#include <Archive.hpp>
#include <cstdio>

namespace Th08Ctr
{
class RetailArchive final : private th08::ArchiveSource
{
public:
    RetailArchive() = default;
    ~RetailArchive();
    RetailArchive(const RetailArchive &) = delete;
    RetailArchive &operator=(const RetailArchive &) = delete;

    bool Open(const char *path);
    std::vector<th08::u8> Read(const char *name);

private:
    th08::u32 size() const override { return length; }
    bool read(th08::u32 offset, th08::u8 *output, th08::u32 count) override;

    std::FILE *file = nullptr;
    th08::u32 length = 0;
    th08::Archive archive;
};
}
