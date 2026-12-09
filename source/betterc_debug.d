module betterc_debug;

import betterc_array : BetterCArray;
import betterc_map : BetterCMap;
import core.stdc.stdio : printf, putchar;
import std.traits : isUnsigned;

// Prints a debug representation followed by a newline.
void debugPrint(T)(auto ref T value) {
    writeValue(value);
    putchar('\n');
}

private void writeValue(T)(ref BetterCArray!T array) {
    writeValue(array[]);
}

private void writeValue(K, V, bool quadratic)(ref BetterCMap!(K, V, quadratic) map) {
    putchar('[');
    bool first = true;
    foreach (key, value; map) {
        if (!first) printf(", ");
        first = false;
        writeValue(key);
        printf(": ");
        writeValue(value);
    }
    putchar(']');
}

private void writeValue(T)(T value) {
    static if (is(T : const(char)[])) {
        putchar('"');
        foreach (ubyte byteValue; cast(const(ubyte)[]) value) {
            switch (byteValue) {
                case '"': printf("\\\""); break;
                case '\\': printf("\\\\"); break;
                case '\n': printf("\\n"); break;
                case '\r': printf("\\r"); break;
                case '\t': printf("\\t"); break;
                default:
                    if (byteValue < 32 || byteValue == 127)
                        printf("\\x%02X", cast(uint) byteValue);
                    else
                        putchar(byteValue);
                    break;
            }
        }
        putchar('"');
    } else static if (is(T : Element[], Element)) {
        putchar('[');
        foreach (i, element; value) {
            if (i != 0) printf(", ");
            writeValue(element);
        }
        putchar(']');
    } else static if (is(T == bool)) {
        printf("%s", (value ? "true" : "false").ptr);
    } else static if (__traits(isIntegral, T)) {
        static if (isUnsigned!T)
            printf("%llu", cast(ulong) value);
        else
            printf("%lld", cast(long) value);
    } else static if (is(T == Pointee*, Pointee)) {
        printf("%p", cast(const(void)*) value);
    } else {
        static assert(0, "debugPrint does not support " ~ T.stringof);
    }
}
