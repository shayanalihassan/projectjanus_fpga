// Interactive simulator: runs the real game_top under Verilator and shows its VGA
// outputs in a window. Arrow keys are the direction buttons, space is the centre
// button and Esc quits.
//
// Like a monitor, it only uses the top-level outputs: it finds its place in the
// frame from the hsync and vsync pulses, so broken sync gives a broken picture.

#include <SDL.h>

#include <cstdint>
#include <cstdio>
#include <cstring>
#include <memory>
#include <vector>

#include "Vgame_top.h"
#include "Vgame_top___024root.h"   // the design's internal signals (run_live.sh uses --public-flat-rw)
#include "verilated.h"

namespace {

constexpr int kWidth = 1280;
constexpr int kHeight = 800;

// Where the visible region sits relative to the start of each sync pulse
constexpr int kHVisibleStart = 336;
constexpr int kVVisibleStart = 27;

constexpr double kTargetFrameMs = 1000.0 * 1680 * 828 / 83.46e6;

class Simulator {
public:
    Simulator() : fb_(kWidth * kHeight, 0xFF000000u) {
        top_->clk = 0;
        top_->eval();
        prev_hsync_ = top_->hsync;
        prev_vsync_ = top_->vsync;
    }

    ~Simulator() { top_->final(); }

    Vgame_top& top() { return *top_; }
    const uint32_t* framebuffer() const { return fb_.data(); }

    // Runs until the start of the next frame
    void run_frame() {
        Vgame_top& top = *top_;
        for (;;) {
            top.clk = 1;
            top.eval();

            const bool hsync = top.hsync;
            const bool vsync = top.vsync;
            h_++;
            if (prev_hsync_ && !hsync) {
                h_ = 0;
                v_++;
            }
            const bool new_frame = !prev_vsync_ && vsync;
            if (new_frame) v_ = 0;
            prev_hsync_ = hsync;
            prev_vsync_ = vsync;

            const int x = h_ - kHVisibleStart;
            const int y = v_ - kVVisibleStart;
            if (x >= 0 && x < kWidth && y >= 0 && y < kHeight) {
                fb_[y * kWidth + x] = 0xFF000000u | (uint32_t{top.pix_r} * 17u) << 16 |
                                      (uint32_t{top.pix_g} * 17u) << 8 | (uint32_t{top.pix_b} * 17u);
            }

            top.clk = 0;
            top.eval();

            if (new_frame) return;
        }
    }

private:
    std::unique_ptr<VerilatedContext> context_ = std::make_unique<VerilatedContext>();
    std::unique_ptr<Vgame_top> top_ = std::make_unique<Vgame_top>(context_.get());
    std::vector<uint32_t> fb_;
    int h_ = 0;
    int v_ = 0;
    bool prev_hsync_ = false;
    bool prev_vsync_ = false;
};

// Returns false when the user asks to quit
bool handle_events(Vgame_top& top) {
    SDL_Event event;
    while (SDL_PollEvent(&event)) {
        if (event.type == SDL_QUIT) return false;
        if (event.type != SDL_KEYDOWN && event.type != SDL_KEYUP) continue;
        const bool pressed = event.type == SDL_KEYDOWN;
        switch (event.key.keysym.sym) {
            case SDLK_UP:     top.btn_u = pressed; break;
            case SDLK_DOWN:   top.btn_d = pressed; break;
            case SDLK_LEFT:   top.btn_l = pressed; break;
            case SDLK_RIGHT:  top.btn_r = pressed; break;
            case SDLK_SPACE:  top.btn_c = pressed; break;
            case SDLK_ESCAPE: return false;
            default: break;
        }
    }
    return true;
}

void push_key(SDL_Keycode key, bool pressed) {
    SDL_Event event;
    std::memset(&event, 0, sizeof(event));
    event.type = pressed ? SDL_KEYDOWN : SDL_KEYUP;
    event.key.keysym.sym = key;
    SDL_PushEvent(&event);
}

struct Rect {
    int x0 = kWidth, y0 = kHeight, x1 = -1, y1 = -1;
};

// Finds the bounding box of everything of one colour in one half of the
// picture, with y measured inside that half
Rect find_colour(const uint32_t* fb, uint32_t colour, bool bottom) {
    Rect r;
    const int first = bottom ? kHeight / 2 : 0;
    for (int y = 0; y < kHeight / 2; y++) {
        for (int x = 0; x < kWidth; x++) {
            if (fb[(first + y) * kWidth + x] == colour) {
                if (x < r.x0) r.x0 = x;
                if (y < r.y0) r.y0 = y;
                if (x > r.x1) r.x1 = x;
                if (y > r.y1) r.y1 = y;
            }
        }
    }
    return r;
}

// The twins are sprites now, not one colour, so the self-test reads where they
// are from the game state, and separately checks that a picture is drawn there.
// The rectangle is on the screen, with y measured inside the half.
Rect twin_rect(Vgame_top& top) {
    Rect r;
    r.x0 = int(top.rootp->game_top__DOT__blkpos_x) - int(top.rootp->game_top__DOT__cam_x);
    r.y0 = int(top.rootp->game_top__DOT__blkpos_y);
    r.x1 = r.x0 + 63;
    r.y1 = r.y0 + 63;
    return r;
}

bool is_background(uint32_t c) { return c == 0xFF112255u || c == 0xFF334488u; }

// Counts the pixels in a rectangle of one half that are not background
int drawn_pixels(const uint32_t* fb, int x0, int y0, int x1, int y1, bool bottom) {
    int count = 0;
    const int first = bottom ? kHeight / 2 : 0;
    for (int y = y0; y <= y1; y++)
        for (int x = x0; x <= x1; x++)
            if (x >= 0 && x < kWidth && y >= 0 && y < kHeight / 2 &&
                !is_background(fb[(first + y) * kWidth + x]))
                count++;
    return count;
}

// Sends real key events through the same path as playing, and checks the picture
int selftest(Simulator& sim, SDL_Renderer* renderer, SDL_Texture* texture) {
    int errors = 0;
    Uint64 start = 0;
    int frames = 0;

    auto advance = [&](int count) {
        for (int i = 0; i < count; i++) {
            handle_events(sim.top());
            sim.run_frame();
            SDL_UpdateTexture(texture, nullptr, sim.framebuffer(), kWidth * 4);
            SDL_RenderCopy(renderer, texture, nullptr, nullptr);
            SDL_RenderPresent(renderer);
            frames++;
        }
    };

    // Checks the twins' position, and that their sprite is drawn there in both halves
    auto expect = [&](const char* what, int x, int y) {
        const Rect r = twin_rect(sim.top());
        const int top_px = drawn_pixels(sim.framebuffer(), r.x0, r.y0, r.x1, r.y1, false);
        const int bottom_px = drawn_pixels(sim.framebuffer(), r.x0, r.y0, r.x1, r.y1, true);
        const bool pos_ok = r.x0 == x && r.y0 == y;
        const bool drawn_ok = top_px >= 150 && bottom_px >= 150;
        std::printf("%-12s twins at (%d,%d), expected (%d,%d); sprite pixels %d top, %d bottom %s\n", what,
                    r.x0, r.y0, x, y, top_px, bottom_px, pos_ok && drawn_ok ? "ok" : "FAIL");
        if (!pos_ok || !drawn_ok) errors++;
    };

    // Holds a key for a number of frames, then lets the picture catch up
    auto hold = [&](SDL_Keycode key, int held_frames) {
        push_key(key, true);
        advance(held_frames);
        push_key(key, false);
        advance(3);
    };

    advance(3);
    start = SDL_GetPerformanceCounter();
    frames = 0;
    advance(60);
    const double seconds = double(SDL_GetPerformanceCounter() - start) / SDL_GetPerformanceFrequency();
    std::printf("speed: %.1f fps (real hardware: 60.0)\n", frames / seconds);

    expect("start", 40, 326);
    const uint32_t corner = sim.framebuffer()[0];
    const uint32_t middle = sim.framebuffer()[100 * kWidth + 100];
    std::printf("border %08X, background %08X\n", corner, middle);
    if (corner != 0xFFFFFFFFu || middle != 0xFF112255u) errors++;

    // The health bar is full, in the top-left corner of the bottom half, and the
    // first enemy (x 600, y 326) is drawn in the bottom half only
    const uint32_t health = sim.framebuffer()[430 * kWidth + 30];
    const int enemy_px = drawn_pixels(sim.framebuffer(), 600, 326, 663, 389, true);
    const int no_enemy_px = drawn_pixels(sim.framebuffer(), 600, 326, 663, 389, false);
    const bool hud_ok = health == 0xFF22CC22u && enemy_px >= 150 && no_enemy_px == 0;
    std::printf("%-12s health bar %08X, enemy sprite pixels %d, above it %d %s\n", "start", health,
                enemy_px, no_enemy_px, hud_ok ? "ok" : "FAIL");
    if (!hud_ok) errors++;

    const auto moved = [&](SDL_Keycode key, const char* name, int dx, int dy) {
        const Rect before = twin_rect(sim.top());
        hold(key, 10);
        const Rect after = twin_rect(sim.top());
        const int got_x = after.x0 - before.x0;
        const int got_y = after.y0 - before.y0;
        // 10 frames is 10 game ticks, give or take one as the two drift slightly
        const bool ok = got_x * dx >= 36 * dx * dx && got_x * dx <= 44 * dx * dx &&
                        got_y * dy >= 36 * dy * dy && got_y * dy <= 44 * dy * dy &&
                        (dx != 0 || got_x == 0) && (dy != 0 || got_y == 0);
        std::printf("%-12s moved (%+d,%+d) %s\n", name, got_x, got_y, ok ? "ok" : "FAIL");
        if (!ok) errors++;
    };
    moved(SDLK_RIGHT, "right arrow", 1, 0);
    moved(SDLK_LEFT, "left arrow", -1, 0);

    // Turn right, then the spacebar fires: a fireball appears to the right of the
    // twins, in both halves, level with them
    hold(SDLK_RIGHT, 1);
    push_key(SDLK_SPACE, true);
    advance(3);
    push_key(SDLK_SPACE, false);
    const Rect twin = twin_rect(sim.top());
    const int top_shot = drawn_pixels(sim.framebuffer(), twin.x1 + 1, twin.y0, twin.x1 + 160, twin.y1, false);
    const int bottom_shot = drawn_pixels(sim.framebuffer(), twin.x1 + 1, twin.y0, twin.x1 + 160, twin.y1, true);
    const bool shot_ok = top_shot >= 20 && bottom_shot >= 20;
    std::printf("%-12s fireball pixels right of the twins: %d top, %d bottom %s\n", "spacebar", top_shot,
                bottom_shot, shot_ok ? "ok" : "FAIL");
    if (!shot_ok) errors++;
    advance(3);

    // Up jumps: a few frames later the twins are well above the floor...
    const Rect before_jump = twin_rect(sim.top());
    hold(SDLK_UP, 2);
    const Rect jumping = twin_rect(sim.top());
    const bool in_air = jumping.y0 < 308;
    std::printf("%-12s block at y=%d, floor is y=326 %s\n", "jump", jumping.y0, in_air ? "ok" : "FAIL");
    if (!in_air) errors++;

    // ...and gravity brings them back down onto the floor, where they started
    advance(60);
    expect("landed", before_jump.x0, 326);

    hold(SDLK_LEFT, 180);
    expect("left limit", 12, 326);

    std::printf(errors == 0 ? "selftest: PASS\n" : "selftest: FAIL\n");
    return errors == 0 ? 0 : 1;
}

}  // namespace

int main(int argc, char** argv) {
    const bool run_selftest = argc > 1 && std::strcmp(argv[1], "--selftest") == 0;

    if (SDL_Init(SDL_INIT_VIDEO) != 0) {
        std::fprintf(stderr, "SDL_Init failed: %s\n", SDL_GetError());
        return 1;
    }
    SDL_Window* window = SDL_CreateWindow("Project Janus A7", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
                                          kWidth, kHeight, SDL_WINDOW_RESIZABLE);
    SDL_Renderer* renderer = window ? SDL_CreateRenderer(window, -1, 0) : nullptr;
    if (!renderer) {
        std::fprintf(stderr, "Could not open a window: %s\n", SDL_GetError());
        return 1;
    }
    SDL_RenderSetLogicalSize(renderer, kWidth, kHeight);
    SDL_Texture* texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STREAMING,
                                             kWidth, kHeight);

    Simulator sim;
    int result = 0;

    if (run_selftest) {
        result = selftest(sim, renderer, texture);
    } else {
        const double ticks_per_ms = SDL_GetPerformanceFrequency() / 1000.0;
        Uint64 frame_start = SDL_GetPerformanceCounter();
        Uint64 title_start = frame_start;
        int title_frames = 0;

        while (handle_events(sim.top())) {
            sim.run_frame();
            SDL_UpdateTexture(texture, nullptr, sim.framebuffer(), kWidth * 4);
            SDL_RenderClear(renderer);
            SDL_RenderCopy(renderer, texture, nullptr, nullptr);
            SDL_RenderPresent(renderer);

            // Hold to real-hardware speed if the simulation runs faster than that
            const double elapsed = (SDL_GetPerformanceCounter() - frame_start) / ticks_per_ms;
            if (elapsed < kTargetFrameMs) SDL_Delay(Uint32(kTargetFrameMs - elapsed));
            frame_start = SDL_GetPerformanceCounter();

            title_frames++;
            const double since_title = (frame_start - title_start) / ticks_per_ms;
            if (since_title >= 1000.0) {
                char title[80];
                std::snprintf(title, sizeof(title), "Project Janus A7 - %.0f fps (hardware: 60)",
                              title_frames * 1000.0 / since_title);
                SDL_SetWindowTitle(window, title);
                title_start = frame_start;
                title_frames = 0;
            }
        }
    }

    SDL_DestroyTexture(texture);
    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(window);
    SDL_Quit();
    return result;
}
