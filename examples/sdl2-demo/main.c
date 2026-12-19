/*
 * Unmodified standalone C SDL2 demo app.
 *
 * Notice this file has ZERO knowledge of rgsim, Go, or simproto — it only uses
 * standard SDL2 APIs (SDL_Renderer + callback audio + SDL_GameController).
 * Running it via `just sim-sdl2-demo` proves any unmodified Linux ARM64 SDL2
 * binary runs smoothly at 60fps inside the RG35XX Pro Simulator.
 */

#include <SDL.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>

#define WIN_W 320
#define WIN_H 240

typedef struct {
    double phase;
    double freq;
    int env_samples;
    int sample_rate;
} synth_t;

static void audio_callback(void *userdata, Uint8 *stream, int len) {
    synth_t *s = (synth_t *)userdata;
    int16_t *out = (int16_t *)stream;
    int count = len / (int)sizeof(int16_t);
    for (int i = 0; i < count; i++) {
        if (s->env_samples > 0 && s->freq > 0.0) {
            s->phase += s->freq / (double)s->sample_rate;
            if (s->phase >= 1.0) s->phase -= 1.0;
            double amp = 5200.0 * (s->env_samples < 800 ? (double)s->env_samples / 800.0 : 1.0);
            out[i] = (int16_t)(s->phase < 0.25 ? amp : -amp);
            s->env_samples--;
        } else {
            out[i] = 0;
        }
    }
}

static void trigger_note(synth_t *s, SDL_AudioDeviceID dev, double freq) {
    SDL_LockAudioDevice(dev);
    s->freq = freq;
    s->env_samples = s->sample_rate / 7;
    SDL_UnlockAudioDevice(dev);
}

int main(void) {
    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO | SDL_INIT_GAMECONTROLLER) != 0) {
        fprintf(stderr, "SDL_Init failed: %s\n", SDL_GetError());
        return 1;
    }

    SDL_Window *win = SDL_CreateWindow(
        "Unmodified C SDL2 Demo",
        SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
        WIN_W, WIN_H, SDL_WINDOW_SHOWN
    );
    if (!win) {
        fprintf(stderr, "SDL_CreateWindow failed: %s\n", SDL_GetError());
        SDL_Quit();
        return 1;
    }

    SDL_Renderer *ren = SDL_CreateRenderer(win, -1, SDL_RENDERER_SOFTWARE);
    if (!ren) {
        fprintf(stderr, "SDL_CreateRenderer failed: %s\n", SDL_GetError());
        SDL_DestroyWindow(win);
        SDL_Quit();
        return 1;
    }

    synth_t synth = { .phase = 0.0, .freq = 523.25, .env_samples = 6000, .sample_rate = 44100 };
    SDL_AudioSpec want, have;
    SDL_zero(want);
    want.freq = 44100;
    want.format = AUDIO_S16LSB;
    want.channels = 1;
    want.samples = 512;
    want.callback = audio_callback;
    want.userdata = &synth;
    SDL_AudioDeviceID adev = SDL_OpenAudioDevice(NULL, 0, &want, &have, 0);
    if (adev != 0) {
        synth.sample_rate = have.freq > 0 ? have.freq : 44100;
        SDL_PauseAudioDevice(adev, 0);
    }

    SDL_GameController *ctrl = NULL;
    if (SDL_NumJoysticks() > 0 && SDL_IsGameController(0)) {
        ctrl = SDL_GameControllerOpen(0);
        printf("[sdl2-demo] opened controller: %s\n", ctrl ? SDL_GameControllerName(ctrl) : "(none)");
        fflush(stdout);
    }

    float px = WIN_W / 2.0f;
    float py = WIN_H / 2.0f;
    int running = 1;
    uint32_t frame = 0;

    while (running) {
        uint32_t t0 = SDL_GetTicks();
        SDL_Event ev;
        while (SDL_PollEvent(&ev)) {
            if (ev.type == SDL_QUIT) {
                running = 0;
            } else if (ev.type == SDL_CONTROLLERBUTTONDOWN && adev != 0) {
                switch (ev.cbutton.button) {
                    case SDL_CONTROLLER_BUTTON_A: trigger_note(&synth, adev, 523.25); break;
                    case SDL_CONTROLLER_BUTTON_B: trigger_note(&synth, adev, 587.33); break;
                    case SDL_CONTROLLER_BUTTON_X: trigger_note(&synth, adev, 659.25); break;
                    case SDL_CONTROLLER_BUTTON_Y: trigger_note(&synth, adev, 783.99); break;
                    case SDL_CONTROLLER_BUTTON_START: trigger_note(&synth, adev, 1046.50); break;
                    default: break;
                }
            }
        }

        if (ctrl) {
            float speed = 2.6f;
            if (SDL_GameControllerGetButton(ctrl, SDL_CONTROLLER_BUTTON_DPAD_LEFT)) px -= speed;
            if (SDL_GameControllerGetButton(ctrl, SDL_CONTROLLER_BUTTON_DPAD_RIGHT)) px += speed;
            if (SDL_GameControllerGetButton(ctrl, SDL_CONTROLLER_BUTTON_DPAD_UP)) py -= speed;
            if (SDL_GameControllerGetButton(ctrl, SDL_CONTROLLER_BUTTON_DPAD_DOWN)) py += speed;

            float lx = (float)SDL_GameControllerGetAxis(ctrl, SDL_CONTROLLER_AXIS_LEFTX) / 32767.0f;
            float ly = (float)SDL_GameControllerGetAxis(ctrl, SDL_CONTROLLER_AXIS_LEFTY) / 32767.0f;
            if (fabsf(lx) > 0.15f) px += lx * speed * 1.4f;
            if (fabsf(ly) > 0.15f) py += ly * speed * 1.4f;

            if (SDL_GameControllerGetButton(ctrl, SDL_CONTROLLER_BUTTON_BACK) &&
                SDL_GameControllerGetButton(ctrl, SDL_CONTROLLER_BUTTON_START)) {
                running = 0;
            }
        }

        if (px < 16) px = 16;
        if (px > WIN_W - 16) px = WIN_W - 16;
        if (py < 16) py = 16;
        if (py > WIN_H - 16) py = WIN_H - 16;

        /* Animated retro starfield + interactive player square */
        SDL_SetRenderDrawColor(ren, 12, 16, 28, 255);
        SDL_RenderClear(ren);

        /* Subtle scrolling grid */
        SDL_SetRenderDrawColor(ren, 24, 34, 54, 255);
        int off = (int)(frame % 16);
        for (int x = off; x < WIN_W; x += 16) SDL_RenderDrawLine(ren, x, 0, x, WIN_H);
        for (int y = off; y < WIN_H; y += 16) SDL_RenderDrawLine(ren, 0, y, WIN_W, y);

        /* Orbiting accent squares */
        for (int i = 0; i < 6; i++) {
            double ang = (double)frame * 0.04 + (double)i * 1.0472;
            int ox = (int)(px + cos(ang) * 34.0) - 4;
            int oy = (int)(py + sin(ang) * 34.0) - 4;
            SDL_Rect orb = { ox, oy, 8, 8 };
            SDL_SetRenderDrawColor(ren, 56, 228, 160, 255);
            SDL_RenderFillRect(ren, &orb);
        }

        /* Player ship */
        SDL_Rect box = { (int)px - 10, (int)py - 10, 20, 20 };
        SDL_SetRenderDrawColor(ren, 255, 196, 46, 255);
        SDL_RenderFillRect(ren, &box);
        SDL_SetRenderDrawColor(ren, 255, 255, 255, 255);
        SDL_RenderDrawRect(ren, &box);

        /* Outer pixel border */
        SDL_Rect border = { 2, 2, WIN_W - 4, WIN_H - 4 };
        SDL_SetRenderDrawColor(ren, 56, 228, 160, 255);
        SDL_RenderDrawRect(ren, &border);

        SDL_RenderPresent(ren);
        frame++;

        uint32_t dt = SDL_GetTicks() - t0;
        if (dt < 16) SDL_Delay(16 - dt);
    }

    if (ctrl) SDL_GameControllerClose(ctrl);
    if (adev != 0) SDL_CloseAudioDevice(adev);
    SDL_DestroyRenderer(ren);
    SDL_DestroyWindow(win);
    SDL_Quit();
    return 0;
}
