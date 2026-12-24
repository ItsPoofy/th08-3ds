// For stage geometry only. The call site selects single precision and
// nearest-even. The engine is built with FP contraction disabled.
namespace
{
struct StageDrawNumber
{
    float value;
    float to_float() const { return value; }
    static StageDrawNumber from_int(i32 input) { return {static_cast<float>(input)}; }

    static StageDrawNumber from_double(double input) { return {static_cast<float>(input)}; }
    i32 truncate_int() const { return Scalar::truncate(value); }
    StageDrawNumber square_root() const { return {std::sqrt(value)}; }
    friend StageDrawNumber operator+(StageDrawNumber a, StageDrawNumber b) { return {a.value + b.value}; }
    friend StageDrawNumber operator-(StageDrawNumber a, StageDrawNumber b) { return {a.value - b.value}; }
    friend StageDrawNumber operator*(StageDrawNumber a, StageDrawNumber b) { return {a.value * b.value}; }
    friend StageDrawNumber operator/(StageDrawNumber a, StageDrawNumber b) { return {a.value / b.value}; }
    friend bool operator<(StageDrawNumber a, StageDrawNumber b) { return a.value < b.value; }
};
StageDrawNumber draw_number(float value) { return {value}; }
}
