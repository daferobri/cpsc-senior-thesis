module gameobject;

import bindbc.sdl;
import resourcemanager : AnimationData, Sound;

struct GameObject {
    SDL_Texture* texture;
    SDL_FRect bounds;
    PlayerAnimation animation;
    Sound* flipSound;
    bool isPlayer;

    void Render(SDL_Renderer* renderer, bool inverted) {
        if (!isPlayer) {
            SDL_RenderTexture(renderer, texture, null, null);
            return;
        }
        auto source = animation.data.mFrames.get(cast(size_t) animation.sequence[animation.position]).mFRect;
        SDL_RenderTextureRotated(renderer, texture, &source, &bounds,
            inverted ? 180.0 : 0.0, null, SDL_FLIP_NONE);
    }
}

struct PlayerAnimation {
    AnimationData* data;
    long[] spawn, idle, sequence;
    size_t position;
    float elapsed = 0;

    bool Initialize(AnimationData* metadata) {
        if (metadata is null || !metadata.mFrameNumbers.get("spawn", spawn) ||
            !metadata.mFrameNumbers.get("idle", idle)) return false;
        data = metadata;
        sequence = spawn;
        return true;
    }

    bool Spawning() const {
        return sequence.ptr is spawn.ptr;
    }

    void Update(float seconds) {
        elapsed += seconds;
        while (true) {
            float duration = data.mFrames.get(cast(size_t) sequence[position]).mElapsedTime;
            if (Spawning()) duration *= 0.5f;
            if (elapsed < duration) return;

            elapsed -= duration;
            ++position;
            if (position == sequence.length) {
                if (Spawning()) sequence = idle;
                position = 0;
            }
        }
    }
}
