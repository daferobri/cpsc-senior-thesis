module gameapplication;

import bindbc.sdl;
import resourcemanager : ResourceManager;
import scene : Scene, SceneId;
import core.stdc.stdio : printf;

extern(C) void emscripten_set_main_loop(void function() callback, int fps, int simulateInfiniteLoop);
extern(C) void emscripten_cancel_main_loop();

struct GameApplication {
    private enum screenWidth = 1024;
    private enum screenHeight = 768;
    private enum physicsStep = 1.0 / 120;
    private SDL_Window* window;
    private SDL_Renderer* renderer;
    private ResourceManager resources;
    private Scene scene;
    private ulong lastTick;
    private double accumulator = 0;
    private bool flipPending;
    private bool touchLeft;
    private bool touchRight;
    private bool restartPending;

    void SetTouchInput(int control, bool pressed) {
        switch (control) {
            case 0: touchLeft = pressed; break;
            case 1: touchRight = pressed; break;
            case 2:
                if (pressed && scene.id == SceneId.level) flipPending = true;
                break;
            case 3:
                if (pressed) restartPending = true;
                break;
            default: break;
        }
    }

    bool Initialize() {
        window = SDL_CreateWindow("Gravity Jump", screenWidth, screenHeight,
                                  SDL_WINDOW_RESIZABLE | SDL_WINDOW_HIGH_PIXEL_DENSITY);
        if (window is null) return false;
        renderer = SDL_CreateRenderer(window, null);
        if (renderer is null ||
            !SDL_SetRenderLogicalPresentation(renderer, screenWidth, screenHeight,
                                               SDL_LOGICAL_PRESENTATION_LETTERBOX)) return false;
        resources.renderer = renderer;
        return scene.Initialize(resources);
    }

    void AdvanceFrame() {
        SDL_Event event;
        while (SDL_PollEvent(&event)) {
            if (event.type == SDL_EVENT_QUIT) {
                Stop();
                return;
            }
            if (event.type != SDL_EVENT_KEY_DOWN || event.key.repeat) continue;
            switch (event.key.scancode) {
                case SDL_SCANCODE_ESCAPE:
                    Stop();
                    return;
                case SDL_SCANCODE_RETURN:
                    if (scene.id == SceneId.level) break;
                    goto case SDL_SCANCODE_R;
                case SDL_SCANCODE_R:
                    restartPending = true;
                    break;
                case SDL_SCANCODE_SPACE:
                    if (scene.id == SceneId.level) flipPending = true;
                    break;
                default: break;
            }
        }

        if (restartPending) {
            restartPending = false;
            if (!scene.Restart(resources)) {
                printf("Could not load the level\n");
                Stop();
                return;
            }
            flipPending = false;
            accumulator = 0;
            lastTick = SDL_GetTicks();
        }

        auto now = SDL_GetTicks();
        double elapsed = (now - lastTick) / 1000.0;
        lastTick = now;
        accumulator += elapsed > 0.1 ? 0.1 : elapsed;
        auto keys = SDL_GetKeyboardState(null);
        int horizontal = (touchRight || keys[SDL_SCANCODE_D] || keys[SDL_SCANCODE_RIGHT]) -
                         (touchLeft || keys[SDL_SCANCODE_A] || keys[SDL_SCANCODE_LEFT]);
        while (accumulator >= physicsStep) {
            if (!scene.Update(physicsStep, horizontal, flipPending, resources)) {
                printf("Could not change scene\n");
                Stop();
                return;
            }
            flipPending = false;
            accumulator -= physicsStep;
        }

        SDL_SetRenderDrawColor(renderer, 0, 0, 0, 255);
        SDL_RenderClear(renderer);
        scene.Render(renderer);
        SDL_RenderPresent(renderer);
    }

    void ResizeCanvas(int width, int height) {
        if (window !is null && width > 0 && height > 0)
            SDL_SetWindowSize(window, width, height);
    }

    void RunLoop() {
        lastTick = SDL_GetTicks();
        emscripten_set_main_loop(&frameCallback, 0, 0);
    }

    void Shutdown() {
        scene.Close(resources);
        if (renderer !is null) SDL_DestroyRenderer(renderer);
        if (window !is null) SDL_DestroyWindow(window);
        renderer = null;
        window = null;
        SDL_Quit();
    }

    private void Stop() {
        emscripten_cancel_main_loop();
        Shutdown();
    }
}

__gshared GameApplication app;
extern(C) void frameCallback() { app.AdvanceFrame(); }

extern(C) void setTouchInput(int control, int pressed) {
    app.SetTouchInput(control, pressed != 0);
}

extern(C) void resizeGameCanvas(int width, int height) {
    app.ResizeCanvas(width, height);
}
