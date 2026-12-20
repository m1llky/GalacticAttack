#define SDL_MAIN_USE_CALLBACKS 1
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>
#include <lauxlib.h>
#include <lualib.h>

static SDL_Window *window;
static SDL_Renderer *renderer;
static lua_State *lua;
static Uint64 previous_tick;

static SDL_AppResult fail(const char *operation)
{
    SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "%s: %s", operation, SDL_GetError());
    return SDL_APP_FAILURE;
}

static SDL_AppResult lua_failure(const char *operation)
{
    const char *message = lua_tostring(lua, -1);
    SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "Lua %s: %s", operation,
                 message ? message : luaL_typename(lua, -1));
    lua_pop(lua, 1);
    return SDL_APP_FAILURE;
}

static SDL_AppResult load_game(void)
{
    const char *base = SDL_GetBasePath();
    if (!base) {
        return fail("SDL_GetBasePath");
    }
    char *path = NULL;
    if (SDL_asprintf(&path, "%sscripts/game.lua", base) < 0) {
        return fail("SDL_asprintf");
    }
    size_t size;
    char *source = SDL_LoadFile(path, &size);
    SDL_free(path);
    if (!source) {
        return fail("SDL_LoadFile scripts/game.lua");
    }

    int status = luaL_loadbufferx(lua, source, size, "@scripts/game.lua", "t");
    SDL_free(source);
    if (status != LUA_OK || lua_pcall(lua, 0, 0, 0) != LUA_OK) {
        return lua_failure("scripts/game.lua");
    }
    lua_getglobal(lua, "init");
    if (lua_pcall(lua, 0, 0, 0) != LUA_OK) {
        return lua_failure("init");
    }
    return SDL_APP_CONTINUE;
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

    lua = luaL_newstate();
    if (!lua) {
        SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "luaL_newstate failed");
        return SDL_APP_FAILURE;
    }
    luaL_openlibs(lua);
    if (load_game() != SDL_APP_CONTINUE) {
        return SDL_APP_FAILURE;
    }

    if (!SDL_CreateWindowAndRenderer("Galactic Attack — Orbital Defense",
                                     1280, 720, SDL_WINDOW_RESIZABLE,
                                     &window, &renderer)) {
        return fail("SDL_CreateWindowAndRenderer");
    }
    previous_tick = SDL_GetTicksNS();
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
    Uint64 now = SDL_GetTicksNS();
    lua_getglobal(lua, "update");
    lua_pushnumber(lua, (double)(now - previous_tick) / SDL_NS_PER_SECOND);
    previous_tick = now;
    if (lua_pcall(lua, 1, 0, 0) != LUA_OK) {
        return lua_failure("update");
    }

    if (!SDL_SetRenderDrawColor(renderer, 0x08, 0x0D, 0x14, 0xFF)) {
        return fail("SDL_SetRenderDrawColor");
    }
    if (!SDL_RenderClear(renderer)) {
        return fail("SDL_RenderClear");
    }
    lua_getglobal(lua, "draw");
    if (lua_pcall(lua, 0, 0, 0) != LUA_OK) {
        return lua_failure("draw");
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
    if (lua) {
        lua_close(lua);
    }
    if (renderer) {
        SDL_DestroyRenderer(renderer);
    }
    if (window) {
        SDL_DestroyWindow(window);
    }
}
