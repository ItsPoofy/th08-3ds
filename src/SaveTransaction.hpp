#pragma once
#include <cstdint>
#include <string>

namespace Th08Ctr::SaveTransaction
{
// libctru's rename replacement deletes the destination before retrying.
// Move only to an absent path and retain a recoverable previous copy until
// the complete, flushed temporary has been installed successfully.
enum class Kind { Missing, Regular, Other, Error };
struct Info
{
    Kind kind;
    std::uint64_t size = 0;
};
struct Paths
{
    explicit Paths(const std::string &path)
        : target(path), temp(path + ".th08-tmp"), old(path + ".th08-old"),
          marker(path + ".th08-txn") {}
    std::string target, temp, old, marker;
};
struct Marker
{
    std::uint32_t magic = 0x53384854u; // TH8S
    std::uint32_t length = 0;
    std::uint32_t ready = 0;
    std::uint32_t hadTarget = 0;
};
static_assert(sizeof(Marker) == 16);
inline constexpr unsigned MaxLength = 16 * 1024 * 1024;
inline bool FileOrMissing(Info info)
{
    return info.kind == Kind::Regular || info.kind == Kind::Missing;
}

template<class Ops>
bool MarkerFor(Ops &files, const Paths &paths, Marker &markerRecord)
{
    const auto info = files.Stat(paths.marker);
    return info.kind == Kind::Regular && info.size == sizeof(markerRecord) &&
           files.Read(paths.marker, &markerRecord, sizeof(markerRecord)) && markerRecord.magic == 0x53384854u &&
           markerRecord.length <= MaxLength && markerRecord.ready <= 1 && markerRecord.hadTarget <= 1;
}

// A valid transaction marker is required before touching our reserved
// names. Leave pre-existing unknown files alone rather than guessing.
template<class Ops>
bool Recover(Ops &files, const Paths &paths)
{
    const auto target = files.Stat(paths.target), temp = files.Stat(paths.temp), old = files.Stat(paths.old);
    const auto markerInfo = files.Stat(paths.marker);
    if (!FileOrMissing(target) || !FileOrMissing(temp) || !FileOrMissing(old))
        return false;
    if (markerInfo.kind == Kind::Missing)
        return temp.kind == Kind::Missing && old.kind == Kind::Missing;
    Marker markerRecord;
    if (!MarkerFor(files, paths, markerRecord))
        return false;
    const bool targetExists = target.kind == Kind::Regular;
    const bool tempExists = temp.kind == Kind::Regular;
    const bool oldExists = old.kind == Kind::Regular;
    const auto clearTemp = [&] { return files.Remove(paths.temp) && files.Remove(paths.marker); };
    if (!markerRecord.ready)
    {
        // No committed temporary: the target has not been moved.
        if (oldExists || targetExists != bool(markerRecord.hadTarget))
            return false;
        // With no previous file, keep a potentially complete temporary if
        // power failed before the readiness marker: it is the sole copy.
        if (!targetExists && tempExists && temp.size == markerRecord.length)
            return false;
        return clearTemp();
    }
    if (targetExists)
    {
        if (oldExists)
        {
            // Only a completed replacement may leave both new target and old.
            if (!markerRecord.hadTarget || tempExists || target.size != markerRecord.length)
                return false;
            return files.Remove(paths.old) && files.Remove(paths.marker);
        }
        if (!markerRecord.hadTarget && (tempExists || target.size != markerRecord.length))
            return false;
        return clearTemp(); // pre-move / restored target, or fresh committed file
    }
    if (markerRecord.hadTarget)
    {
        // A missing target and both transaction copies show an interrupted
        // replacement. Never resurrect an ordinary deleted save.
        if (!oldExists || !tempExists || !files.Move(paths.old, paths.target))
            return false;
        return clearTemp();
    }
    // Fresh file creation: install its complete temporary rather than
    // deleting the only recoverable copy.
    if (oldExists || !tempExists || temp.size != markerRecord.length ||
        !files.Move(paths.temp, paths.target))
        return false;
    return files.Remove(paths.marker);
}

template<class Ops>
std::string Readable(Ops &files, const Paths &paths)
{
    if (files.Stat(paths.target).kind != Kind::Missing)
        return paths.target;
    Marker markerRecord;
    if (!MarkerFor(files, paths, markerRecord) || !markerRecord.ready)
        return paths.target;
    const auto temp = files.Stat(paths.temp), old = files.Stat(paths.old);
    if (temp.kind != Kind::Regular)
        return paths.target;
    if (markerRecord.hadTarget && old.kind == Kind::Regular)
        return paths.old;
    if (!markerRecord.hadTarget && old.kind == Kind::Missing && temp.size == markerRecord.length)
        return paths.temp;
    return paths.target;
}

template<class Ops>
bool Write(Ops &files, const Paths &paths, const void *data, unsigned length)
{
    if (length > MaxLength || !Recover(files, paths))
        return false;
    const auto target = files.Stat(paths.target);
    if (!FileOrMissing(target))
        return false;
    Marker markerRecord;
    markerRecord.length = length;
    markerRecord.hadTarget = target.kind == Kind::Regular;
    // Reserved paths were absent after Recover. Only remove files this
    // invocation created, before any original target has been moved.
    if (!files.Write(paths.marker, &markerRecord, sizeof(markerRecord)))
    {
        files.Remove(paths.marker);
        return false;
    }
    if (!files.Write(paths.temp, data, length))
    {
        if (files.Remove(paths.temp))
            files.Remove(paths.marker);
        return false;
    }
    markerRecord.ready = 1;
    if (!files.Write(paths.marker, &markerRecord, sizeof(markerRecord)))
    {
        if (files.Remove(paths.temp))
            files.Remove(paths.marker);
        return false;
    }
    if (markerRecord.hadTarget && !files.Move(paths.target, paths.old))
    {
        Recover(files, paths);
        return false;
    }
    if (!files.Move(paths.temp, paths.target))
    {
        // Try to restore the original. If storage still refuses, leave both
        // recoverable copies and the marker for the next read/write.
        Recover(files, paths);
        return false;
    }
    // A cleanup failure does not invalidate an already committed target;
    // its marker permits safe cleanup on the next write.
    Recover(files, paths);
    return true;
}
}
