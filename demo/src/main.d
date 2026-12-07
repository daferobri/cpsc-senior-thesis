module main;

import bindbc.sdl;
import gameapplication : app;
import core.stdc.stdio : printf;

pragma(mangle, "main")
extern(C) int main() {
    if (!SDL_Init(SDL_INIT_VIDEO | SDL_INIT_EVENTS)) {
        printf("SDL startup failed: %s\n", SDL_GetError());
        return 1;
    }
    if (!SDL_InitSubSystem(SDL_INIT_AUDIO))
        printf("SDL audio startup failed: %s\n", SDL_GetError());
    if (!app.Initialize()) {
        printf("Gravity Jump startup failed: %s\n", SDL_GetError());
        app.Shutdown();
        return 1;
    }
    app.RunLoop();
    return 0;
}
