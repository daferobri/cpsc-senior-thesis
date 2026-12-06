module test;

import cjson_api;
import core.stdc.string : strcmp;

// Compile with -J=fixtures to embed the JSON test inputs.

private int testAnimationMetadata() {
    // Pass a bounded slice with no terminator in the supplied byte range.
    const(char)[] json = import("animation.json");
    auto root = cJSON_ParseWithLength(json.ptr, json.length);
    if (root is null) return __LINE__;
    scope(exit) cJSON_Delete(root);

    if (!cJSON_IsObject(root)) return __LINE__;
    auto sheet = cJSON_GetStringValue(cJSON_GetObjectItemCaseSensitive(root, "sheet"));
    if (sheet is null || strcmp(sheet, "walk.bmp") != 0) return __LINE__;

    auto frames = cJSON_GetObjectItemCaseSensitive(root, "frames");
    if (!cJSON_IsObject(frames)) return __LINE__;
    auto walk = cJSON_GetObjectItemCaseSensitive(frames, "walk.left");
    if (!cJSON_IsArray(walk) || cJSON_GetArraySize(walk) != 4) return __LINE__;
    foreach (int index; 0 .. 4) {
        auto frame = cJSON_GetArrayItem(walk, index);
        if (!cJSON_IsNumber(frame) || cJSON_GetNumberValue(frame) != index + 4)
            return __LINE__;
    }

    auto idle = cJSON_GetObjectItemCaseSensitive(frames, "idle.down");
    if (!cJSON_IsArray(idle) || cJSON_GetArraySize(idle) != 1) return __LINE__;
    auto first = cJSON_GetArrayItem(idle, 0);
    if (!cJSON_IsNumber(first) || cJSON_GetNumberValue(first) != 0) return __LINE__;
    return 0;
}

private int testMissingAndWrongTypes() {
    const(char)[] json = import("wrong-types.json");
    auto root = cJSON_ParseWithLength(json.ptr, json.length);
    if (root is null) return __LINE__;
    scope(exit) cJSON_Delete(root);

    auto frames = cJSON_GetObjectItemCaseSensitive(root, "frames");
    if (!cJSON_IsObject(frames)) return __LINE__;
    if (cJSON_GetObjectItemCaseSensitive(frames, "walk.right") !is null)
        return __LINE__;
    auto walk = cJSON_GetObjectItemCaseSensitive(frames, "walk.left");
    if (!cJSON_IsString(walk) || cJSON_IsArray(walk)) return __LINE__;

    auto idle = cJSON_GetObjectItemCaseSensitive(frames, "idle.down");
    if (!cJSON_IsArray(idle)) return __LINE__;
    auto first = cJSON_GetArrayItem(idle, 0);
    if (!cJSON_IsNull(first) || cJSON_IsNumber(first)) return __LINE__;
    return 0;
}

private int testMalformedJson() {
    foreach (json; [import("truncated-object.json"),
                     import("trailing-comma.json"),
                     import("unterminated-string.json")]) {
        auto root = cJSON_ParseWithLength(json.ptr, json.length);
        if (root !is null) {
            cJSON_Delete(root);
            return __LINE__;
        }
    }
    return 0;
}

// Return zero on success, a source line on failure, or -1 for an unknown ID.
extern(C) int runTests(int testId) {
    switch (testId) {
        case 0: return testAnimationMetadata();
        case 1: return testMissingAndWrongTypes();
        case 2: return testMalformedJson();
        default: return -1;
    }
}
