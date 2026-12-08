#include <SDL3/SDL_stdinc.h>
#include <emscripten/heap.h>
#include <stdbool.h>
#include <stddef.h>
#include <string.h>

enum { max_tracked_blocks = 4096 };

struct Block {
    void *pointer;
    size_t size;
    bool sdl;
};

struct Snapshot {
    size_t c_blocks, c_bytes;
    size_t sdl_blocks, sdl_bytes;
    size_t wasm_bytes;
};

static struct Block blocks[max_tracked_blocks];
static bool tracking;
static bool overflowed;
static int level;

void *__real_malloc(size_t size);
void *__real_calloc(size_t count, size_t size);
void *__real_realloc(void *pointer, size_t size);
void __real_free(void *pointer);
void *__real_SDL_LoadFile(const char *path, size_t *size);

static struct Block *find_block(void *pointer) {
    if (!tracking || !pointer) return NULL;
    for (size_t i = 0; i < max_tracked_blocks; ++i)
        if (blocks[i].pointer == pointer) return &blocks[i];
    return NULL;
}

static void *record(void *pointer, size_t size, bool sdl) {
    if (!tracking || !pointer) return pointer;
    for (size_t i = 0; i < max_tracked_blocks; ++i) {
        if (!blocks[i].pointer) {
            blocks[i] = (struct Block){pointer, size, sdl};
            return pointer;
        }
    }
    overflowed = true;
    return pointer;
}

static void *resize(void *pointer, size_t size, bool sdl) {
    if (!pointer) return record(__real_realloc(NULL, size), size, sdl);

    struct Block *block = find_block(pointer);
    void *replacement = __real_realloc(pointer, size);
    if (block && (replacement || size == 0))
        *block = (struct Block){replacement, size, sdl};
    return replacement;
}

static void release(void *pointer) {
    struct Block *block = find_block(pointer);
    if (block) block->pointer = NULL;
    __real_free(pointer);
}

void *__wrap_malloc(size_t size) { return record(__real_malloc(size), size, false); }
void *__wrap_calloc(size_t count, size_t size) {
    return record(__real_calloc(count, size), count * size, false);
}
void *__wrap_realloc(void *pointer, size_t size) { return resize(pointer, size, false); }
void __wrap_free(void *pointer) { release(pointer); }

static void *sdl_malloc(size_t size) { return record(__real_malloc(size), size, true); }
static void *sdl_calloc(size_t count, size_t size) {
    return record(__real_calloc(count, size), count * size, true);
}
static void *sdl_realloc(void *pointer, size_t size) { return resize(pointer, size, true); }

bool install_sdl_tracking(void) {
    return SDL_SetMemoryFunctions(sdl_malloc, sdl_calloc, sdl_realloc, release);
}

void *__wrap_SDL_LoadFile(const char *path, size_t *size) {
    void *data = __real_SDL_LoadFile(path, size);
    if (data && strcmp(path, "./assets/maps/testmap.map") == 0) level = 1;
    if (data && strcmp(path, "./assets/maps/testmap2.map") == 0) level = 2;
    return data;
}

int loaded_level(void) { return level; }
void begin_tracking(void) { tracking = true; }
void end_tracking(void) { tracking = false; }

bool get_snapshot(struct Snapshot *snapshot) {
    *snapshot = (struct Snapshot){.wasm_bytes = emscripten_get_heap_size()};
    for (size_t i = 0; i < max_tracked_blocks; ++i) {
        struct Block block = blocks[i];
        if (!block.pointer) continue;
        if (block.sdl) {
            ++snapshot->sdl_blocks;
            snapshot->sdl_bytes += block.size;
        } else {
            ++snapshot->c_blocks;
            snapshot->c_bytes += block.size;
        }
    }
    return !overflowed;
}
