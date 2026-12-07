module sprite;

import resourcemanager : AnimationData, Frame;
import core.stdc.math : fminf, fmaxf;

enum roomSize = 640;
enum floorTop = 64;
enum Direction { down, left, right, up }

struct Transform {
    float x = 50;
    float y = 50;
    float width = 100;
    float height = 100;
}

struct Animation {
    private AnimationData* data;
    private const(long)[][4] sequences;
    Direction direction = Direction.down;
    size_t sequencePosition;
    double elapsed;

    // The resource manager owns the metadata and frame sequences.
    bool initialize(AnimationData* animationData, string startingSequence) {
        if (animationData is null) return false;
        enum names = ["walkDown", "walkLeft", "walkRight", "walkUp"];
        bool foundStart;
        foreach (i, name; names) {
            long[] sequence;
            if (!animationData.mFrameNumbers.get(name, sequence) || sequence.length == 0)
                return false;
            sequences[i] = sequence;
            if (name == startingSequence) {
                direction = cast(Direction) i;
                foundStart = true;
            }
        }
        if (!foundStart) return false;
        data = animationData;
        restart();
        return true;
    }

    void restart() {
        sequencePosition = 0;
        elapsed = 0;
    }

    void face(Direction next) {
        if (direction == next) return;
        direction = next;
        restart();
    }

    void update(double seconds) {
        auto sequence = sequences[cast(size_t) direction];
        elapsed += seconds;
        auto duration = frame().mElapsedTime;
        while (elapsed >= duration) {
            elapsed -= duration;
            sequencePosition = (sequencePosition + 1) % sequence.length;
            duration = frame().mElapsedTime;
        }
    }

    Frame frame() const {
        auto index = sequences[cast(size_t) direction][sequencePosition];
        return data.mFrames.get(cast(size_t) index);
    }
}

struct GameObject {
    Transform transform;
    Animation animation;
    bool playerControlled;
    int walkDirection = 1;
    enum speed = 80.0f;

    void update(double seconds, bool up, bool down, bool left, bool right) {
        float distance = speed * cast(float) seconds;
        float rightEdge = roomSize - transform.width;
        float bottomEdge = roomSize - transform.height;

        if (playerControlled) {
            if (up) {
                transform.y -= distance;
                animation.face(Direction.up);
            } else if (down) {
                transform.y += distance;
                animation.face(Direction.down);
            } else if (left) {
                transform.x -= distance;
                animation.face(Direction.left);
            } else if (right) {
                transform.x += distance;
                animation.face(Direction.right);
            } else {
                animation.restart();
                return;
            }
        } else {
            transform.x += walkDirection * distance;
            if (transform.x >= rightEdge) {
                walkDirection = -1;
                animation.face(Direction.left);
            } else if (transform.x <= 0) {
                walkDirection = 1;
                animation.face(Direction.right);
            }
        }

        transform.x = fminf(fmaxf(transform.x, 0), rightEdge);
        transform.y = fminf(fmaxf(transform.y, floorTop), bottomEdge);
        animation.update(seconds);
    }
}
