module tilemap;

import bindbc.sdl;
import betterc_array : BetterCArray;
import core.stdc.stdlib : strtol;

struct Tilemap {
    BetterCArray!int tiles;
    SDL_Texture* texture;
    int columns, rows, tileSize, atlasColumns;
    int spawnX, spawnY, coins;

    bool Load(const(char)* path, int atlasRows) {
        if (path is null) return false;
        auto buffer = SDL_LoadFile(path, null);
        if (buffer is null) return false;
        scope(exit) SDL_free(buffer);
        auto text = cast(char*) buffer;

        bool foundSpawn;
        foreach (y; 0 .. rows) {
            foreach (x; 0 .. columns) {
                while (*text == ' ' || *text == '\t') ++text;
                if ((*text < '0' || *text > '9') && *text != '-') return false;
                char* end;
                auto value = strtol(text, &end, 10);
                if (end == text || value < -1 || value > 7 || value >= atlasRows * atlasColumns)
                    return false;
                text = end;
                while (*text == ' ' || *text == '\t') ++text;
                if (x + 1 < columns) {
                    if (*text != ',') return false;
                    ++text;
                }
                if (value == -1) {
                    if (foundSpawn) return false;
                    spawnX = x * tileSize;
                    spawnY = y * tileSize;
                    foundSpawn = true;
                    value = 0;
                }
                if (value == 7) ++coins;
                if (!tiles.push(cast(int) value)) return false;
            }
            if (*text == '\r') ++text;
            if (*text == '\n') ++text;
            else if (y + 1 < rows) return false;
        }
        return foundSpawn && *text == '\0';
    }

    int At(int x, int y) {
        if (x < 0 || y < 0 || x >= columns || y >= rows) return 0;
        return tiles.get(cast(size_t) y * columns + x);
    }

    void RemoveCoin(int x, int y) {
        tiles[][cast(size_t) y * columns + x] = 0;
        --coins;
    }

    void Render(SDL_Renderer* renderer) {
        foreach (y; 0 .. rows) {
            foreach (x; 0 .. columns) {
                int tile = At(x, y);
                if (tile == 0) continue;
                // Map IDs 5 and 6 mean right and left. The atlas stores them left first.
                int atlasTile = tile == 5 ? 6 : tile == 6 ? 5 : tile;
                auto source = SDL_FRect(cast(float)(atlasTile % atlasColumns * tileSize),
                    cast(float)(atlasTile / atlasColumns * tileSize), tileSize, tileSize);
                auto destination = SDL_FRect(cast(float)(x * tileSize),
                    cast(float)(y * tileSize), tileSize, tileSize);
                SDL_RenderTexture(renderer, texture, &source, &destination);
            }
        }
    }

    void Clear() {
        tiles.freeMemory();
        texture = null;
        coins = 0;
    }
}
