/*
 * Minimal GAYMBOIII native-arm64 SDL2 starter cartridge.
 *
 * Build for RG35XX Pro inside the Debian Bookworm linux/arm64 builder image:
 *   podman run --rm --platform linux/arm64 -v "$PWD":/src -w /src \
 *     rg35xx-pro-arm64-builder:local \
 *     sh -c 'mkdir -p bin && gcc -O2 main.c $(pkg-config --cflags --libs sdl2) -o bin/game'
 */

#include <SDL2/SDL.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    const char *cart_id = getenv("GAYMBOIII_CARTRIDGE_ID");
    const char *save_dir = getenv("GAYMBOIII_SAVE_DIR");
    const char *theme = getenv("GAYMBOIII_THEME");
    fprintf(stderr, "Launching native cartridge id=%s theme=%s save_dir=%s\n",
            cart_id ? cart_id : "unknown",
            theme ? theme : "purple",
            save_dir ? save_dir : "");

    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_GAMECONTROLLER) != 0) {
        fprintf(stderr, "SDL_Init failed: %s\n", SDL_GetError());
        return 1;
    }

    SDL_Window *win = SDL_CreateWindow("GAYMBOIII Native",
        SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, 640, 480, 0);
    SDL_Renderer *ren = SDL_CreateRenderer(win, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC);

    int running = 1;
    int x = 280, y = 200;
    while (running) {
        SDL_Event ev;
        while (SDL_PollEvent(&ev)) {
            if (ev.type == SDL_QUIT) {
                running = 0;
            } else if (ev.type == SDL_KEYDOWN) {
                if (ev.key.keysym.sym == SDLK_ESCAPE) running = 0;
            } else if (ev.type == SDL_CONTROLLERBUTTONDOWN) {
                if (ev.cbutton.button == SDL_CONTROLLER_BUTTON_BACK ||
                    ev.cbutton.button == SDL_CONTROLLER_BUTTON_START) {
                    running = 0;
                }
            }
        }

        SDL_SetRenderDrawColor(ren, 18, 9, 38, 255);
        SDL_RenderClear(ren);
        SDL_Rect box = {x, y, 80, 80};
        SDL_SetRenderDrawColor(ren, 179, 122, 255, 255);
        SDL_RenderFillRect(ren, &box);
        SDL_RenderPresent(ren);
    }

    SDL_DestroyRenderer(ren);
    SDL_DestroyWindow(win);
    SDL_Quit();
    return 0;
}
