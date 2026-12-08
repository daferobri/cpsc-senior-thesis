module lifecycle_test;

import bindbc.sdl;
import core.stdc.stdio : printf;
import resourcemanager : ResourceManager;
import scene : Scene, SceneId;

struct Snapshot {
    size_t cBlocks, cBytes;
    size_t sdlBlocks, sdlBytes;
    size_t wasmBytes;
}

extern(C) {
    bool install_sdl_tracking();
    int loaded_level();
    void begin_tracking();
    void end_tracking();
    bool get_snapshot(Snapshot* snapshot);
}

private void printSnapshot(const(char)* label, Snapshot value) {
    printf("%s,%zu,%zu,%zu,%zu,%zu\n", label, value.cBlocks, value.cBytes,
        value.sdlBlocks, value.sdlBytes, value.wasmBytes);
}

private bool stable(Snapshot baseline, Snapshot current) {
    return baseline.cBlocks == current.cBlocks && baseline.cBytes == current.cBytes &&
        baseline.sdlBlocks == current.sdlBlocks && baseline.sdlBytes == current.sdlBytes;
}

private bool restartRepeatedly(ref Scene scene, ref ResourceManager assets,
                               int level, out Snapshot baseline, out Snapshot after) {
    // Warm the level load and renderer before measuring restarts.
    if (!scene.Restart(assets) || loaded_level() != level) return false;
    scene.Render(assets.renderer);
    SDL_RenderPresent(assets.renderer);
    if (!get_snapshot(&baseline)) return false;

    foreach (i; 0 .. 100) {
        if (!scene.Restart(assets) || loaded_level() != level ||
            !get_snapshot(&after) || !stable(baseline, after)) {
            end_tracking();
            printf("Level %d failed at restart %d\n", level, i + 1);
            printSnapshot("expected", baseline);
            printSnapshot("observed", after);
            return false;
        }
    }
    return true;
}

private bool advanceToLevelTwo(ref Scene scene, ref ResourceManager assets) {
    enum seconds = 1.0f / 120;
    foreach (i; 0 .. 144)
        if (!scene.Update(seconds, 0, false, assets)) return false;
    foreach (i; 0 .. 18)
        if (!scene.Update(seconds, 1, false, assets)) return false;
    foreach (i; 0 .. 750) {
        if (!scene.Update(seconds, 1, i == 0, assets)) return false;
        if (loaded_level() == 2) return true;
    }
    return false;
}

private int run() {
    if (!install_sdl_tracking()) return 1;
    SDL_SetHint("SDL_VIDEO_DRIVER", "dummy");
    SDL_SetHint("SDL_AUDIO_DRIVER", "dummy");
    if (!SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO)) return 2;
    bool sdlOpen = true;
    scope(exit) if (sdlOpen) SDL_Quit();

    auto window = SDL_CreateWindow("Lifecycle test", 1024, 768, 0);
    if (window is null) return 3;
    scope(exit) if (window !is null) SDL_DestroyWindow(window);
    ResourceManager assets;
    assets.renderer = SDL_CreateRenderer(window, "software");
    if (assets.renderer is null) return 4;
    scope(exit) if (assets.renderer !is null) SDL_DestroyRenderer(assets.renderer);

    Scene scene;
    begin_tracking();
    scope(exit) end_tracking();
    scope(exit) scene.Close(assets);

    if (!scene.Initialize(assets) || !scene.Restart(assets)) return 5;
    auto jump = assets.LoadSound("./assets/sound/jump.wav");
    auto coin = assets.LoadSound("./assets/sound/pickupCoin.wav");
    if (jump is null || coin is null) return 6;
    jump.Play();
    coin.Play();
    if (jump.stream is null || coin.stream is null) return 7;

    Snapshot before1, after1, before2, after2, closed, afterQuit;
    if (!restartRepeatedly(scene, assets, 1, before1, after1)) return 8;
    if (!advanceToLevelTwo(scene, assets) || scene.id != SceneId.level) return 9;
    if (!restartRepeatedly(scene, assets, 2, before2, after2)) return 10;

    scene.Close(assets);
    if (!get_snapshot(&closed)) return 11;
    SDL_DestroyRenderer(assets.renderer);
    assets.renderer = null;
    SDL_DestroyWindow(window);
    window = null;
    SDL_Quit();
    sdlOpen = false;
    if (!get_snapshot(&afterQuit)) return 11;
    end_tracking();

    printf("checkpoint,c_blocks,c_bytes,sdl_blocks,sdl_bytes,wasm_bytes\n");
    printSnapshot("level_1_warm", before1);
    printSnapshot("level_1_after_100", after1);
    printSnapshot("level_2_warm", before2);
    printSnapshot("level_2_after_100", after2);
    printSnapshot("scene_closed", closed);
    printSnapshot("sdl_quit", afterQuit);

    if (before1.cBlocks == 0 || before1.sdlBlocks == 0) return 12;
    if (closed.cBlocks != 0 || afterQuit.cBlocks != 0 || afterQuit.sdlBlocks != 0) return 13;
    return 0;
}

pragma(mangle, "main")
extern(C) int main() {
    int status = run();
    if (status != 0) printf("FAIL: lifecycle check %d\n", status);
    else printf("PASS: 100 restarts per level and scene/resource shutdown\n");
    return status;
}
