#define SDL_MAIN_USE_CALLBACKS 1
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>

static SDL_Window *window;
static SDL_Renderer *renderer;

static SDL_AppResult fail(const char *operation)
{
    SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "%s: %s", operation, SDL_GetError());
    return SDL_APP_FAILURE;
}

SDL_AppResult SDL_AppInit(void **appstate, int argc, char **argv)
{
    (void)appstate;
    (void)argc;
    (void)argv;

    SDL_SetHint(SDL_HINT_MAIN_CALLBACK_RATE, "60");
    if (!SDL_Init(SDL_INIT_VIDEO)) {
        return fail("SDL_Init");
    }

    if (!SDL_CreateWindowAndRenderer("Galactic Attack — Orbital Defense",
                                     1280, 720, SDL_WINDOW_RESIZABLE,
                                     &window, &renderer)) {
        return fail("SDL_CreateWindowAndRenderer");
    }
    return SDL_APP_CONTINUE;
}

SDL_AppResult SDL_AppEvent(void *appstate, SDL_Event *event)
{
    (void)appstate;
    if (event->type == SDL_EVENT_QUIT ||
        event->type == SDL_EVENT_WINDOW_CLOSE_REQUESTED) {
        return SDL_APP_SUCCESS;
    }
    return SDL_APP_CONTINUE;
}

SDL_AppResult SDL_AppIterate(void *appstate)
{
    (void)appstate;
    if (!SDL_SetRenderDrawColor(renderer, 0x08, 0x0D, 0x14, 0xFF)) {
        return fail("SDL_SetRenderDrawColor");
    }
    if (!SDL_RenderClear(renderer)) {
        return fail("SDL_RenderClear");
    }
    if (!SDL_RenderPresent(renderer)) {
        return fail("SDL_RenderPresent");
    }
    return SDL_APP_CONTINUE;
}

void SDL_AppQuit(void *appstate, SDL_AppResult result)
{
    (void)appstate;
    (void)result;
    if (renderer) {
        SDL_DestroyRenderer(renderer);
    }
    if (window) {
        SDL_DestroyWindow(window);
    }
}
