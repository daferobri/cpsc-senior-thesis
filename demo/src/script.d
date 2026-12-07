module script;

import bindbc.sdl : SDL_FRect;
import core.stdc.math : floorf;
import gameobject : GameObject;
import resourcemanager : Sound;
import tilemap : Tilemap;

enum PlayerResult { playing, dead, won }

struct PlayerScript {
    private enum walkSpeed = 200.0f;
    private enum gravity = 1000.0f;
    private enum flipBufferSeconds = 0.12f;
    private enum inset = 0.01f;
    private float verticalSpeed = 0;
    private float flipBuffer = 0;

    bool inverted;

    PlayerResult Update(ref GameObject player, ref Tilemap map, Sound* coinSound,
                        float seconds, int horizontal, bool flip) {
        if (player.animation.Spawning()) {
            horizontal = 0;
            flipBuffer = 0;
        } else if (flip) {
            flipBuffer = flipBufferSeconds;
        }
        if (flipBuffer > 0 && OnSurface(player.bounds, map)) {
            flipBuffer = 0;
            inverted = !inverted;
            if (player.flipSound !is null) player.flipSound.Play();
        } else if (flipBuffer > 0) {
            flipBuffer -= seconds;
        }

        verticalSpeed += (inverted ? -gravity : gravity) * seconds;
        float dx = horizontal * walkSpeed * seconds;
        float dy = verticalSpeed * seconds;
        auto bounds = &player.bounds;
        bounds.x += dx;
        if (dx != 0) {
            int column = tile(dx > 0 ? bounds.x + bounds.w - inset : bounds.x, map.tileSize);
            int top = tile(bounds.y + inset, map.tileSize);
            int bottom = tile(bounds.y + bounds.h - inset, map.tileSize);
            foreach (row; top .. bottom + 1) {
                if (!solid(map.At(column, row))) continue;
                bounds.x = dx > 0 ? column * map.tileSize - bounds.w : (column + 1) * map.tileSize;
                break;
            }
        }

        bounds.y += dy;
        if (dy != 0) {
            int row = tile(dy > 0 ? bounds.y + bounds.h - inset : bounds.y, map.tileSize);
            int left = tile(bounds.x + inset, map.tileSize);
            int right = tile(bounds.x + bounds.w - inset, map.tileSize);
            foreach (column; left .. right + 1) {
                if (!solid(map.At(column, row))) continue;
                bounds.y = dy > 0 ? row * map.tileSize - bounds.h : (row + 1) * map.tileSize;
                verticalSpeed = 0;
                break;
            }
        }

        if (bounds.x + bounds.w < 0 || bounds.y + bounds.h < 0 ||
            bounds.x > map.columns * map.tileSize || bounds.y > map.rows * map.tileSize)
            return PlayerResult.dead;

        int left = tile(bounds.x + inset, map.tileSize);
        int right = tile(bounds.x + bounds.w - inset, map.tileSize);
        int top = tile(bounds.y + inset, map.tileSize);
        int bottom = tile(bounds.y + bounds.h - inset, map.tileSize);
        foreach (row; top .. bottom + 1) {
            foreach (column; left .. right + 1) {
                int value = map.At(column, row);
                if (value >= 3 && value <= 6) return PlayerResult.dead;
                if (value == 7) {
                    map.RemoveCoin(column, row);
                    if (coinSound !is null) coinSound.Play();
                }
            }
        }

        player.animation.Update(seconds);
        return map.coins == 0 ? PlayerResult.won : PlayerResult.playing;
    }

    private bool OnSurface(ref const SDL_FRect bounds, ref Tilemap map) {
        float supportY = inverted ? bounds.y - inset : bounds.y + bounds.h + inset;
        int row = tile(supportY, map.tileSize);
        int left = tile(bounds.x + inset, map.tileSize);
        int right = tile(bounds.x + bounds.w - inset, map.tileSize);
        foreach (column; left .. right + 1)
            if (solid(map.At(column, row))) return true;
        return false;
    }

    private static int tile(float coordinate, int tileSize) {
        return cast(int) floorf(coordinate / tileSize);
    }

    private static bool solid(int value) {
        return value == 1 || value == 2;
    }
}
