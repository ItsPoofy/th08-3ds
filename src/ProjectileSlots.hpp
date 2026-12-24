#pragma once
#include <touhou_ctr/ActiveSlots.hpp>

namespace th08
{
// The 3DS application runs one bullet manager. Its packed state cannot grow.
struct ProjectileSlots
{
    static constexpr unsigned Capacity = 1536;
    TouhouCtr::SlotMask<Capacity> live, order;

    // The update visits slot zero first, then walks backwards from 1535.
    static unsigned Reverse(unsigned index) { return index ? Capacity - index : 0; }

    void Reset() { *this = {}; }

    void Include(unsigned index)
    {
        live.Include(index);
        order.Include(Reverse(index));
    }

    void Release(unsigned ordinal)
    {
        live.Exclude(Reverse(ordinal));
        order.Exclude(ordinal);
    }
};

inline ProjectileSlots projectiles;
}
