module resourcemanager;

import bindbc.sdl;
import betterc_array : BetterCArray;
import betterc_map : BetterCMap;
import cjson_api;
import core.stdc.stdlib : calloc, malloc, free;
import core.stdc.string : memcpy, strlen;

struct Frame {
    SDL_FRect mFRect;
    float mElapsedTime;
}

struct AnimationData {
    BetterCArray!Frame mFrames;
    BetterCMap!(string, long[]) mFrameNumbers;

    // The lookup map borrows keys and frame slices from these allocations.
    private BetterCArray!(const(void)*) sequences;
    private char* filename;
    private AnimationData* next;
}

private bool readInteger(cJSON* node, int minimum, int maximum, out int result) {
    if (!cJSON_IsNumber(node)) return false;
    double value = cJSON_GetNumberValue(node);
    if (!(value >= minimum && value <= maximum)) return false;
    result = cast(int) value;
    return value == result;
}

private bool loadSequences(AnimationData* data, cJSON* frames, int tileCount) {
    if (!cJSON_IsObject(frames) || frames.child is null) return false;
    for (auto item = frames.child; item !is null; item = item.next) {
        if (!cJSON_IsArray(item)) return false;
        size_t count = cJSON_GetArraySize(item);
        size_t nameLength = strlen(item.string);
        if (nameLength == 0 || count == 0 ||
            count > (size_t.max - nameLength - 1) / long.sizeof) return false;

        // Store the frame indices followed by the key in a single allocation.
        auto indices = cast(long*) malloc(count * long.sizeof + nameLength + 1);
        if (indices is null) return false;
        if (!data.sequences.push(indices)) {
            free(indices);
            return false;
        }
        auto name = cast(char*)(indices + count);
        memcpy(name, item.string, nameLength + 1);

        size_t index;
        for (auto frame = item.child; frame !is null; frame = frame.next) {
            int value;
            if (!readInteger(frame, 0, tileCount - 1, value)) return false;
            indices[index++] = value;
        }

        auto key = cast(string) name[0 .. nameLength];
        long[] existing;
        if (data.mFrameNumbers.get(key, existing) ||
            !data.mFrameNumbers.put(key, indices[0 .. count])) return false;
    }
    return true;
}

private void freeAnimationData(AnimationData* data) {
    data.mFrameNumbers.freeMemory();
    foreach (sequence; data.sequences[])
        free(cast(void*) sequence);
    data.sequences.freeMemory();
    data.mFrames.freeMemory();
    free(data.filename);
    free(data);
}

// Singleton for managing assets
struct ResourceManager {
    @disable this(this);
    @disable this(ref return scope ResourceManager);

    static void SetRenderer(SDL_Renderer* renderer) {
        mRenderer = renderer;
    }

    static ResourceManager* GetInstance() nothrow @nogc {
        __gshared ResourceManager instance;
        return &instance;
    }

    // Returns cached metadata or null on read, parse, validation, or allocation failure.
    // The resource manager owns the result until ClearAnimationData().
    static AnimationData* LoadAnimationData(string filename) {
        AnimationData* cached;
        if (mAnimationMap.get(filename, cached)) return cached;
        if (filename.length == 0 || filename.length == size_t.max) return null;

        // Both containers start with null buffers and zero lengths.
        auto data = cast(AnimationData*) calloc(1, AnimationData.sizeof);
        if (data is null) return null;
        bool loaded;
        scope(exit) {
            if (!loaded) freeAnimationData(data);
        }

        data.filename = cast(char*) malloc(filename.length + 1);
        if (data.filename is null) return null;
        memcpy(data.filename, filename.ptr, filename.length);
        data.filename[filename.length] = '\0';

        size_t byteCount;
        auto bytes = cast(const(char)*) SDL_LoadFile(data.filename, &byteCount);
        if (bytes is null) return null;
        scope(exit) SDL_free(cast(void*) bytes);

        // SDL_LoadFile provides a trailing NUL after byteCount bytes.
        const(char)* parseEnd;
        auto root = cJSON_ParseWithLengthOpts(bytes, byteCount + 1, &parseEnd, 1);
        if (root is null) return null;
        scope(exit) cJSON_Delete(root);
        if (parseEnd != bytes + byteCount || !cJSON_IsObject(root)) return null;

        auto format = cJSON_GetObjectItemCaseSensitive(root, "format");
        int width, height, tileWidth, tileHeight;
        if (!cJSON_IsObject(format) ||
            !readInteger(cJSON_GetObjectItemCaseSensitive(format, "width"), 1, int.max, width) ||
            !readInteger(cJSON_GetObjectItemCaseSensitive(format, "height"), 1, int.max, height) ||
            !readInteger(cJSON_GetObjectItemCaseSensitive(format, "tileWidth"), 1, width, tileWidth) ||
            !readInteger(cJSON_GetObjectItemCaseSensitive(format, "tileHeight"), 1, height, tileHeight))
            return null;

        int columns = width / tileWidth;
        int rows = height / tileHeight;
        if (columns > int.max / rows) return null;
        auto frames = cJSON_GetObjectItemCaseSensitive(root, "frames");
        if (!loadSequences(data, frames, columns * rows)) return null;

        foreach (y; 0 .. rows) {
            foreach (x; 0 .. columns) {
                auto rect = SDL_FRect(cast(float)(x * tileWidth), cast(float)(y * tileHeight),
                    cast(float) tileWidth, cast(float) tileHeight);
                if (!data.mFrames.push(Frame(rect, 0.10f))) return null;
            }
        }

        auto key = cast(string) data.filename[0 .. filename.length];
        if (!mAnimationMap.put(key, data)) return null;
        data.next = mLoadedAnimations;
        mLoadedAnimations = data;
        loaded = true;
        return data;
    }

    static void ClearAnimationData() {
        mAnimationMap.freeMemory();
        while (mLoadedAnimations !is null) {
            auto data = mLoadedAnimations;
            mLoadedAnimations = data.next;
            freeAnimationData(data);
        }
    }

    private:
        static BetterCMap!(string, SDL_Texture*) mTextureMap;
        static BetterCMap!(string, AnimationData*) mAnimationMap;
        static AnimationData* mLoadedAnimations;
        static SDL_Renderer* mRenderer;
}
