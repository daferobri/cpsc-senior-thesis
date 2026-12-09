import betterc_array : BetterCArray;
import betterc_map : BetterCMap;
import betterc_debug : debugPrint;

pragma(mangle, "main")
extern(C) int main() {
    BetterCArray!int numbers;
    debugPrint(numbers);
    if (!numbers.push(-10) || !numbers.push(20)) return 1;
    debugPrint(numbers);

    BetterCMap!(string, immutable(uint)[]) frames;
    debugPrint(frames);
    static immutable uint[] left = [4, 5, 6, 7];
    if (!frames.put("walkLeft", left)) return 2;
    debugPrint(frames);

    BetterCArray!string names;
    if (!names.push("line\n\"quote\"\\\0")) return 3;
    debugPrint(names);
    debugPrint(ulong.max);
    debugPrint(true);
    BetterCMap!(string, int*, true) assets;
    int asset;
    if (!assets.put("asset", &asset)) return 4;
    debugPrint(assets);
    return 0;
}
