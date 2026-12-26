#pragma once
#include <algorithm>
#include <cstdint>

namespace Th08Ctr::ScoreDisplay
{
// TH08 stores the score without its final decimal digit. Retail prints that
// digit separately; do not overflow a 32-bit integer when combining them.
constexpr unsigned long long Value(std::uint32_t score, int retries = 0) noexcept
{
    return static_cast<unsigned long long>(score) * 10 + std::clamp(retries, 0, 9);
}

constexpr float Completion(float ratio, bool cleared) noexcept
{
    return cleared ? 1.f : ratio >= 1.f ? .99f : ratio;
}
}
