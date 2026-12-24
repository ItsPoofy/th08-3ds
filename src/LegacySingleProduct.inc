// Represent the SOFTFLOAT single-precision product of two widened operands.
// A normal f64 product can disagree with exact-to-f32 only at an f32 midpoint.
// Keep the reference path at those ties and for unusual exponents.
namespace
{
float single_product(double wide,float narrow)
{
    const double product=wide*double(narrow);
    const auto bits=std::bit_cast<std::uint64_t>(product);
    const auto exponent=(bits>>52)&0x7ff;
    constexpr std::uint64_t Discarded=(std::uint64_t(1)<<29)-1;
    constexpr std::uint64_t Half=std::uint64_t(1)<<28;
    if(exponent>=897 && exponent<=1149 && (bits&Discarded)!=Half)
        return static_cast<float>(product);
    return (Extended::from_double(wide)*number(narrow)).to_float();
}
}
