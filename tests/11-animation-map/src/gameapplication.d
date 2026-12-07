module gameapplication;

import bindbc.sdl;
import resourcemanager : ResourceManager;
import sprite : GameObject, Transform, roomSize;
import betterc_array : BetterCArray;
import betterc_debug : debugPrint;
import core.stdc.stdio : printf;

extern(C) alias MainLoopCallback = void function();
extern(C) void emscripten_cancel_main_loop();
extern(C) void emscripten_set_main_loop(MainLoopCallback callback, int fps, int simulateInfiniteLoop);

struct GameApplication {
    private enum SCREEN_FPS = 60;
    private enum spriteSize = 100;
    private enum TICKS_PER_FRAME = 1000.0 / SCREEN_FPS;
    private double nextFrameStart;
    private ulong fpsTimer;
    private uint frames;
    private ulong lastFrameTime;
    private BetterCArray!GameObject objects;

    private struct Spawn {
        float x, y;
        string animation;
        bool playerControlled;
    }

    private static immutable Spawn[2] spawns = [
        Spawn(176, 422, "walkDown", true),
        Spawn(430, 545, "walkRight", false),
    ];

    SDL_Window* mWindow;
    SDL_Renderer* mRenderer;
    private SDL_Texture* roomTexture;
    private SDL_Texture* playerTexture;
    private SDL_Texture* walkerTexture;
    bool mGameIsRunning = true;

    bool initialize(const(char)* windowName) {
        mWindow = SDL_CreateWindow(windowName, roomSize, roomSize, 0);
        if (mWindow is null) return false;
        mRenderer = SDL_CreateRenderer(mWindow, null);
        if (mRenderer is null) {
            SDL_DestroyWindow(mWindow);
            mWindow = null;
            return false;
        }
        if (!SDL_SetRenderLogicalPresentation(mRenderer, roomSize, roomSize,
                                              SDL_LOGICAL_PRESENTATION_LETTERBOX)) {
            printf("Could not set logical room size: %s\n", SDL_GetError());
            shutdown();
            return false;
        }
        ResourceManager.GetInstance().SetRenderer(mRenderer);
        roomTexture = loadTexture("/assets/room.png");
        playerTexture = loadTexture("/assets/walk.png");
        walkerTexture = loadTexture("/assets/walk_blue.png");
        if (roomTexture is null || playerTexture is null || walkerTexture is null ||
            !loadRoom()) {
            shutdown();
            return false;
        }
        mGameIsRunning = true;
        return true;
    }

    private SDL_Texture* loadTexture(const(char)* path) {
        auto surface = SDL_LoadPNG(path);
        if (surface is null) {
            printf("Could not load %s: %s\n", path, SDL_GetError());
            return null;
        }
        scope(exit) SDL_DestroySurface(surface);

        auto texture = SDL_CreateTextureFromSurface(mRenderer, surface);
        if (texture is null)
            printf("Could not create texture for %s: %s\n", path, SDL_GetError());
        return texture;
    }

    private bool loadRoom() {
        auto data = ResourceManager.LoadAnimationData("/assets/test.json");
        foreach (spawn; spawns) {
            GameObject object;
            object.transform = Transform(spawn.x, spawn.y, spriteSize, spriteSize);
            object.playerControlled = spawn.playerControlled;
            if (!object.animation.initialize(data, spawn.animation) || !objects.push(object)) {
                printf("Could not create room sprites from /assets/test.json\n");
                return false;
            }
        }
        printf("Animation data from /assets/test.json\n");
        printf("Frames (x, y, width, height, seconds)\n");
        foreach (index, frame; data.mFrames[]) {
            auto rect = frame.mFRect;
            printf("  %zu: (%g, %g, %g, %g, %g)\n", index,
                   cast(double) rect.x, cast(double) rect.y,
                   cast(double) rect.w, cast(double) rect.h, cast(double) frame.mElapsedTime);
        }
        printf("Sequences: ");
        debugPrint(data.mFrameNumbers);
        return true;
    }

    void Input() {
        SDL_Event event;
        while (SDL_PollEvent(&event)) {
            if (event.type == SDL_EVENT_QUIT) mGameIsRunning = false;
        }
    }

    void Update(double seconds) {
        auto keys = SDL_GetKeyboardState(null);
        foreach (ref object; objects[]) {
            object.update(seconds, keys[SDL_SCANCODE_W], keys[SDL_SCANCODE_S],
                          keys[SDL_SCANCODE_A], keys[SDL_SCANCODE_D]);
        }
    }

    void Render() {
        SDL_RenderClear(mRenderer);
        SDL_RenderTexture(mRenderer, roomTexture, null, null);
        foreach (ref object; objects[]) {
            auto source = object.animation.frame().mFRect;
            auto transform = object.transform;
            auto destination = SDL_FRect(transform.x, transform.y,
                                         transform.width, transform.height);
            auto texture = object.playerControlled ? playerTexture : walkerTexture;
            SDL_RenderTexture(mRenderer, texture, &source, &destination);
        }
        SDL_RenderPresent(mRenderer);
    }

    void AdvanceFrame() {
        Input();
        if (!mGameIsRunning) {
            emscripten_cancel_main_loop();
            shutdown();
            SDL_Quit();
            return;
        }
        ulong frameStart = SDL_GetTicks();
        // Locked at 60 fps - instead of using SDLDelay, the function is simply returned and
        // Emscripten schedules the callback
        if (frameStart < nextFrameStart) return;

        // Preserve the fractional frame interval and skip missed deadlines.
        auto intervals = cast(ulong)((frameStart - nextFrameStart) / TICKS_PER_FRAME) + 1;
        nextFrameStart += intervals * TICKS_PER_FRAME;

        double seconds = (frameStart - lastFrameTime) / 1000.0;
        lastFrameTime = frameStart;
        if (seconds > 0.25) seconds = 0.25;
        Update(seconds);
        Render();

        ++frames;
        ulong now = SDL_GetTicks();
        ulong elapsedMs = now - fpsTimer;
        
        if (elapsedMs >= 1000) {
            double fps = frames * 1000.0 / elapsedMs;
            // printf("FPS: %.1f\n", fps);
            frames = 0;
            fpsTimer = now;
        }
    }

    void RunLoop() {
        frames = 0;
        fpsTimer = SDL_GetTicks();
        lastFrameTime = fpsTimer;
        nextFrameStart = cast(double) lastFrameTime;
        emscripten_set_main_loop(&frameCallback, 0, 0);
    }

    void shutdown() {
        objects.freeMemory();
        ResourceManager.ClearAnimationData();
        if (roomTexture !is null) SDL_DestroyTexture(roomTexture);
        if (playerTexture !is null) SDL_DestroyTexture(playerTexture);
        if (walkerTexture !is null) SDL_DestroyTexture(walkerTexture);
        roomTexture = playerTexture = walkerTexture = null;
        if (mRenderer !is null) SDL_DestroyRenderer(mRenderer);
        if (mWindow !is null) SDL_DestroyWindow(mWindow);
        mRenderer = null;
        mWindow = null;
    }
}

__gshared GameApplication app;
extern(C) void frameCallback() { app.AdvanceFrame(); }
