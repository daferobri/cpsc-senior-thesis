module scene;

import bindbc.sdl;
import betterc_array : BetterCArray;
import cjson_api;
import assetjson : Field, LoadJson, PathField, ReadInteger;
import gameobject : GameObject;
import resourcemanager : ResourceManager, Sound;
import script : PlayerResult, PlayerScript;
import tilemap : Tilemap;
import core.stdc.stdio : printf;

enum SceneId { start, level, victory }

struct Scene {
    SceneId id;
    private cJSON* config;
    private BetterCArray!GameObject objects;
    private Tilemap map;
    private PlayerScript playerScript;
    private size_t playerIndex;
    private Sound* coinSound;
    private float screenTime;
    private int levelIndex;
    private bool hasNextLevel;

    bool Initialize(ref ResourceManager resources) {
        config = LoadJson("/game/game.json");
        if (config is null) {
            printf("Could not parse /game/game.json\n");
            return false;
        }
        return Load(SceneId.start, resources);
    }

    bool Restart(ref ResourceManager resources) {
        if (id != SceneId.level) levelIndex = 0;
        return Load(SceneId.level, resources);
    }

    private bool Load(SceneId target, ref ResourceManager resources) {
        Reset();
        bool loaded;
        scope(exit) {
            if (!loaded) Reset();
        }

        static immutable const(char)*[3] names = ["StartScreen", "Level", "Victory"];
        auto definitions = Field(Field(config, names[target]), "GameObjects");
        if (!cJSON_IsArray(definitions) || definitions.child is null) return false;

        for (auto def = definitions.child; def !is null; def = def.next) {
            GameObject object;
            object.texture = resources.LoadTexture(PathField(Field(def, "TextureComponent"), "filename"));
            if (object.texture is null) return false;

            auto tileConfig = Field(def, "TilemapComponent");
            if (tileConfig !is null && (map.texture !is null || !LoadMap(tileConfig, resources)))
                return false;

            auto animated = Field(def, "AnimatedTextureComponent");
            if (animated !is null) {
                if (playerIndex != size_t.max) return false;
                object.isPlayer = true;
                playerIndex = objects.length();

                auto transform = Field(def, "TransformComponent");
                int width, height;
                if (!ReadInteger(Field(transform, "w"), 1, 32, width) ||
                    !ReadInteger(Field(transform, "h"), 1, 32, height) ||
                    !object.animation.Initialize(resources.LoadAnimationData(PathField(animated, "filename"))))
                    return false;
                object.bounds = SDL_FRect(0, 0, width, height);

                object.flipSound = resources.LoadSound(PathField(Field(def, "AudioComponent"), "filename"));
                if (object.flipSound is null) return false;
            }

            if (!objects.push(object)) return false;
        }

        if (target == SceneId.level) {
            if (playerIndex == size_t.max || map.texture is null || map.coins == 0) return false;
            auto player = &objects[][playerIndex];
            if (player.bounds.w > map.tileSize || player.bounds.h > map.tileSize) return false;
            player.bounds.x = map.spawnX;
            player.bounds.y = map.spawnY;
            coinSound = resources.LoadSound("./assets/sound/pickupCoin.wav");
            if (coinSound is null) return false;
        } else if (playerIndex != size_t.max || map.texture !is null) {
            return false;
        }

        id = target;
        screenTime = 2.0f;
        loaded = true;
        return true;
    }

    private bool LoadMap(cJSON* fields, ref ResourceManager resources) {
        int atlasRows;
        if (!ReadInteger(Field(fields, "mapWidth"), 1, 128, map.columns) ||
            !ReadInteger(Field(fields, "mapHeight"), 1, 128, map.rows) ||
            !ReadInteger(Field(fields, "oneTileSize"), 1, 128, map.tileSize) ||
            !ReadInteger(Field(fields, "xTiles"), 1, 128, map.atlasColumns) ||
            !ReadInteger(Field(fields, "yTiles"), 1, 128, atlasRows))
            return false;

        auto maps = Field(fields, "maps");
        if (!cJSON_IsArray(maps)) return false;
        auto path = cJSON_GetStringValue(cJSON_GetArrayItem(maps, levelIndex));
        hasNextLevel = levelIndex < cJSON_GetArraySize(maps) - 1;
        map.texture = resources.LoadTexture(PathField(fields, "tileset"));
        return map.texture !is null && map.Load(path, atlasRows);
    }

    bool Update(float seconds, int horizontal, bool flip, ref ResourceManager resources) {
        final switch (id) {
            case SceneId.start: return true;
            case SceneId.level:
                auto result = playerScript.Update(objects[][playerIndex], map, coinSound,
                    seconds, horizontal, flip);
                if (result == PlayerResult.dead) return Restart(resources);
                if (result == PlayerResult.won) {
                    if (!hasNextLevel) return Load(SceneId.victory, resources);
                    ++levelIndex;
                    return Load(SceneId.level, resources);
                }
                return true;
            case SceneId.victory:
                screenTime -= seconds;
                return screenTime > 0 || Load(SceneId.start, resources);
        }
    }

    void Render(SDL_Renderer* renderer) {
        foreach (ref object; objects[]) {
            if (!object.isPlayer) object.Render(renderer, false);
        }
        if (id == SceneId.level) {
            map.Render(renderer);
            objects[][playerIndex].Render(renderer, playerScript.inverted);
        }
    }

    void Reset() {
        objects.freeMemory();
        map.Clear();
        playerScript = PlayerScript.init;
        playerIndex = size_t.max;
        coinSound = null;
    }

    // Cached texture and audio keys borrow strings from this document.
    void Close(ref ResourceManager resources) {
        Reset();
        resources.Clear();
        cJSON_Delete(config);
        config = null;
    }
}
