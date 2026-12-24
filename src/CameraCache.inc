#include <array>
#include <bit>

namespace th08
{
namespace
{
template <std::size_t Size> struct CachedCamera
{
    std::array<u32, Size> key{};
    Matrix4 view{}, projection{};
    Vec3 right{};
};

std::array<u32, 4> ViewKey(const Viewport &viewport)
{
    return {viewport.width, viewport.height, u32(arithmetic_precision()), u32(arithmetic_rounding())};
}

u32 CameraBits(float value)
{
    return std::bit_cast<u32>(value);
}
}

void Camera::screen(Matrix4 &view, Matrix4 &projection, const Viewport &viewport)
{
    static CachedCamera<4> cache;
    const auto key = ViewKey(viewport);
    if (cache.key != key)
    {
        CalculateScreen(cache.view, cache.projection, viewport);
        cache.key = key;
    }
    view = cache.view;
    projection = cache.projection;
}

void Camera::scene(Matrix4 &view, Matrix4 &projection, const Viewport &viewport, SceneCamera &data)
{
    static CachedCamera<17> cache;
    const auto base = ViewKey(viewport);
    const std::array<u32, 17> key{
        base[0], base[1], base[2], base[3],
        CameraBits(data.position.x), CameraBits(data.position.y), CameraBits(data.position.z),
        CameraBits(data.target_offset.x), CameraBits(data.target_offset.y), CameraBits(data.target_offset.z),
        CameraBits(data.eye_offset.x), CameraBits(data.eye_offset.y), CameraBits(data.eye_offset.z),
        CameraBits(data.up.x), CameraBits(data.up.y), CameraBits(data.up.z), CameraBits(data.field_of_view)
    };
    if (cache.key != key)
    {
        CalculateScene(cache.view, cache.projection, viewport, data);
        cache.right = data.right;
        cache.key = key;
    }
    view = cache.view;
    projection = cache.projection;
    data.right = cache.right;
}
}
