module resourcemanager;

import bindbc.sdl;
import betterc_array : BetterCArray;
import betterc_map : BetterCMap;
import cjson_api;
import assetjson : LoadJson, ReadInteger;
import core.stdc.stdlib : calloc, malloc, free;
import core.stdc.string : memcpy, strlen;
import core.stdc.stdio : printf;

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
            if (!ReadInteger(frame, 0, tileCount - 1, value)) return false;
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

struct Sound {
    SDL_AudioSpec spec;
    ubyte* bytes;
    uint length;
    SDL_AudioStream* stream;

    void Play() {
        if (stream is null) {
            stream = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec, null, null);
            if (stream is null) {
                printf("Audio unavailable: %s\n", SDL_GetError());
                return;
            }
            SDL_ResumeAudioStreamDevice(stream);
        }
        SDL_ClearAudioStream(stream);
        SDL_PutAudioStreamData(stream, bytes, cast(int) length);
    }
}

struct ResourceManager {
    @disable this(this);

    SDL_Renderer* renderer;

    SDL_Texture* LoadTexture(const(char)* path) {
        if (path is null) return null;
        auto key = cast(string) path[0 .. strlen(path)];
        SDL_Texture* texture;
        if (textures.get(key, texture)) return texture;

        auto surface = SDL_LoadPNG(path);
        if (surface is null) return null;
        scope(exit) SDL_DestroySurface(surface);
        texture = SDL_CreateTextureFromSurface(renderer, surface);
        if (texture is null) return null;
        if (textures.put(key, texture)) return texture;
        SDL_DestroyTexture(texture);
        return null;
    }

    Sound* LoadSound(const(char)* path) {
        if (path is null) return null;
        auto key = cast(string) path[0 .. strlen(path)];
        Sound* sound;
        if (sounds.get(key, sound)) return sound;

        sound = cast(Sound*) calloc(1, Sound.sizeof);
        if (sound is null) return null;
        if (SDL_LoadWAV(path, &sound.spec, &sound.bytes, &sound.length) &&
            sound.length <= int.max && sounds.put(key, sound)) return sound;
        SDL_free(sound.bytes);
        free(sound);
        return null;
    }

    // Returns cached metadata or null on read, parse, validation, or allocation failure.
    // The resource manager owns the result until Clear().
    AnimationData* LoadAnimationData(const(char)* path) {
        if (path is null) return null;
        auto filename = cast(string) path[0 .. strlen(path)];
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

        auto root = LoadJson(data.filename);
        if (root is null) return null;
        scope(exit) cJSON_Delete(root);

        auto format = cJSON_GetObjectItemCaseSensitive(root, "format");
        int width, height, tileWidth, tileHeight;
        if (!cJSON_IsObject(format) ||
            !ReadInteger(cJSON_GetObjectItemCaseSensitive(format, "width"), 1, int.max, width) ||
            !ReadInteger(cJSON_GetObjectItemCaseSensitive(format, "height"), 1, int.max, height) ||
            !ReadInteger(cJSON_GetObjectItemCaseSensitive(format, "tileWidth"), 1, width, tileWidth) ||
            !ReadInteger(cJSON_GetObjectItemCaseSensitive(format, "tileHeight"), 1, height, tileHeight))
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
                if (!data.mFrames.push(Frame(rect, 0.05f))) return null;
            }
        }

        auto key = cast(string) data.filename[0 .. filename.length];
        if (!mAnimationMap.put(key, data)) return null;
        data.next = mLoadedAnimations;
        mLoadedAnimations = data;
        loaded = true;
        return data;
    }

    void Clear() {
        foreach (path, texture; textures)
            SDL_DestroyTexture(texture);
        textures.freeMemory();

        foreach (path, sound; sounds) {
            if (sound.stream !is null) SDL_DestroyAudioStream(sound.stream);
            SDL_free(sound.bytes);
            free(sound);
        }
        sounds.freeMemory();

        mAnimationMap.freeMemory();
        while (mLoadedAnimations !is null) {
            auto data = mLoadedAnimations;
            mLoadedAnimations = data.next;
            freeAnimationData(data);
        }
    }

    // Texture and sound keys borrow paths from the live scene JSON or literals.
    private BetterCMap!(string, SDL_Texture*) textures;
    private BetterCMap!(string, Sound*) sounds;
    private BetterCMap!(string, AnimationData*) mAnimationMap;
    private AnimationData* mLoadedAnimations;
}
