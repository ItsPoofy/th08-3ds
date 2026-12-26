#pragma once

#include <ReplayFile.hpp>

namespace Th08Ctr::GameplayBugFixes
{
inline bool active = false;
inline constexpr th08::u8 replayMarker[] = {'P', 'R', 'I', 'S', 'M', 'G', 'F', 1};

inline bool Recorded(const th08::ReplayMetadata &metadata)
{
    return std::memcmp(metadata.reservedf0, replayMarker, sizeof(replayMarker)) == 0;
}

inline void Mark(th08::ReplayMetadata &metadata)
{
    if (active)
        std::memcpy(metadata.reservedf0, replayMarker, sizeof(replayMarker));
    else
        std::memset(metadata.reservedf0, 0, sizeof(replayMarker));
}
}
