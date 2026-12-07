module assetjson;

import bindbc.sdl;
import cjson_api;

cJSON* LoadJson(const(char)* path) {
    size_t length;
    auto bytes = cast(const(char)*) SDL_LoadFile(path, &length);
    if (bytes is null) return null;
    scope(exit) SDL_free(cast(void*) bytes);

    const(char)* end;
    auto root = cJSON_ParseWithLengthOpts(bytes, length + 1, &end, 1);
    if (root !is null && end == bytes + length && cJSON_IsObject(root)) return root;
    cJSON_Delete(root);
    return null;
}

cJSON* Field(cJSON* object, const(char)* name) {
    return cJSON_GetObjectItemCaseSensitive(object, name);
}

const(char)* PathField(cJSON* object, const(char)* name) {
    return cJSON_GetStringValue(Field(object, name));
}

bool ReadInteger(cJSON* node, int minimum, int maximum, out int result) {
    if (!cJSON_IsNumber(node)) return false;
    double value = cJSON_GetNumberValue(node);
    if (!(value >= minimum && value <= maximum)) return false;
    result = cast(int) value;
    return value == result;
}
