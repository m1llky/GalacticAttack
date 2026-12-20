// SDL предоставляет точку входа и вызывает четыре функции жизненного цикла.
#define SDL_MAIN_USE_CALLBACKS 1
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>
#include <SDL3_ttf/SDL_ttf.h>
#include <lauxlib.h>
#include <lualib.h>
#include "timestep.h"

// Ресурсы ядра существуют в течение одного запуска приложения.
static SDL_Window *window;
static SDL_Renderer *renderer;
enum { GAME_WIDTH = 1280, GAME_HEIGHT = 720 };
static const float base_font_size = 22.0f;
static TTF_Font *font;
static TTF_TextEngine *text_engine;
static lua_State *lua;
static Uint64 previous_tick;
static uint64_t step_fraction;
// held хранит удержание, pressed сохраняет короткое нажатие до ближайшего шага.
static bool held[SDL_SCANCODE_COUNT];
static bool pressed[SDL_SCANCODE_COUNT];

// API Lua: принимает имя физической клавиши и возвращает одно логическое значение.
static int key_down(lua_State *state)
{
    static const char *const names[] = {"A", "D", "Left", "Right", "Space", "Esc", "Enter", NULL};
    static const SDL_Scancode codes[] = {
        SDL_SCANCODE_A, SDL_SCANCODE_D, SDL_SCANCODE_LEFT,
        SDL_SCANCODE_RIGHT, SDL_SCANCODE_SPACE, SDL_SCANCODE_ESCAPE, SDL_SCANCODE_RETURN
    };
    SDL_Scancode code = codes[luaL_checkoption(state, 1, NULL, names)];
    lua_pushboolean(state, held[code] || pressed[code]);
    return 1;
}

// Ошибка SDL: журналируем операцию и просим SDL завершить приложение.
static SDL_AppResult fail(const char *operation)
{
    SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "%s: %s", operation, SDL_GetError());
    return SDL_APP_FAILURE;
}

// lua_pcall оставляет ошибку на вершине стека. Считываем её и удаляем.
static SDL_AppResult lua_failure(const char *operation)
{
    const char *message = lua_tostring(lua, -1);
    SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "Lua %s: %s", operation,
                 message ? message : luaL_typename(lua, -1));
    lua_pop(lua, 1);
    return SDL_APP_FAILURE;
}

// Из целого 0xRRGGBB выделяем три байта цвета с помощью битовых сдвигов.
static SDL_Color check_color(lua_State *state, int index)
{
    lua_Integer rgb = luaL_checkinteger(state, index);
    luaL_argcheck(state, rgb >= 0 && rgb <= 0xFFFFFF, index, "expected 0xRRGGBB");
    return (SDL_Color){(Uint8)(rgb >> 16), (Uint8)(rgb >> 8), (Uint8)rgb, 255};
}

// API Lua: координаты концов, RGB, необязательные толщина и прозрачность.
static int draw_line(lua_State *state)
{
    float x1 = (float)luaL_checknumber(state, 1);
    float y1 = (float)luaL_checknumber(state, 2);
    float x2 = (float)luaL_checknumber(state, 3);
    float y2 = (float)luaL_checknumber(state, 4);
    SDL_Color color = check_color(state, 5);
    lua_Integer alpha = luaL_optinteger(state, 7, 255);
    luaL_argcheck(state, alpha >= 0 && alpha <= 255, 7, "expected alpha 0..255");
    color.a = (Uint8)alpha;
    if (lua_isnoneornil(state, 6)) {
        if (!SDL_SetRenderDrawColor(renderer, color.r, color.g, color.b, color.a) ||
            !SDL_RenderLine(renderer, x1, y1, x2, y2)) {
            return luaL_error(state, "draw_line: %s", SDL_GetError());
        }
        return 0;
    }

    // Толстую линию строим из треугольников с плавным переходом альфа-канала.
    // Opaque stroke with a one-pixel alpha ramp on either side.
    float width = (float)luaL_checknumber(state, 6);
    luaL_argcheck(state, width >= 1.f && width <= GAME_WIDTH, 6, "invalid line width");
    float dx = x2 - x1, dy = y2 - y1;
    float length = SDL_sqrtf(dx * dx + dy * dy);
    if (length == 0) {
        return 0;
    }
    // Единичное направление линии позволяет получить перпендикуляр (-dy, dx).
    dx /= length;
    dy /= length;
    SDL_FRect area;
    if (!SDL_GetRenderLogicalPresentationRect(renderer, &area)) {
        return luaL_error(state, "line scale: %s", SDL_GetError());
    }
    // Переводим один физический пиксель в логические координаты.
    float pixel = area.w > 0 ? GAME_WIDTH / area.w : 1.f;
    float inner = SDL_max(0.01f, (width - pixel) / 2);
    float outer = inner + pixel;
    float offset[] = {-outer, -inner, inner, outer};
    SDL_Vertex strip[8] = {0};
    for (int i = 0; i < 4; ++i) {
        float u = -dy * offset[i], v = dx * offset[i];
        strip[2*i].position = (SDL_FPoint){x1 + u - dx*inner, y1 + v - dy*inner};
        strip[2*i+1].position = (SDL_FPoint){x2 + u + dx*inner, y2 + v + dy*inner};
        strip[2*i].color = strip[2*i+1].color = (SDL_FColor){
            color.r / 255.f, color.g / 255.f, color.b / 255.f,
            (i == 0 || i == 3) ? 0.f : color.a / 255.f};
    }
    // Индексы соединяют восемь вершин в шесть треугольников.
    static const int indices[] = {0,1,2, 2,1,3, 2,3,4, 4,3,5, 4,5,6, 6,5,7};
    if (!SDL_RenderGeometry(renderer, NULL, strip, 8, indices, SDL_arraysize(indices))) {
        return luaL_error(state, "draw_line: %s", SDL_GetError());
    }
    return 0;
}

// API Lua: три точки и цвет. SDL заполняет треугольник через буфер вершин.
static int draw_triangle(lua_State *state)
{
    SDL_Color color = check_color(state, 7);
    SDL_Vertex vertices[3] = {0};
    for (int i = 0; i < 3; ++i) {
        vertices[i].position.x = (float)luaL_checknumber(state, 2*i + 1);
        vertices[i].position.y = (float)luaL_checknumber(state, 2*i + 2);
        vertices[i].color = (SDL_FColor){color.r / 255.f, color.g / 255.f,
                                         color.b / 255.f, 1.f};
    }
    if (!SDL_RenderGeometry(renderer, NULL, vertices, 3, NULL, 0)) {
        return luaL_error(state, "draw_triangle: %s", SDL_GetError());
    }
    return 0;
}

// API Lua: строка, позиция, цвет и необязательное центрирование.
static int draw_text(lua_State *state)
{
    size_t length;
    const char *label = luaL_checklstring(state, 1, &length);
    float x = (float)luaL_checknumber(state, 2);
    float y = (float)luaL_checknumber(state, 3);
    SDL_Color color = check_color(state, 4);
    bool centered = lua_toboolean(state, 5);
    if (!length) {
        return 0;
    }

    // Растеризуем шрифт под физическое разрешение для чёткого текста.
    // Rasterize at the output resolution instead of enlarging logical pixels.
    SDL_FRect area;
    if (!SDL_GetRenderLogicalPresentationRect(renderer, &area)) {
        return luaL_error(state, "text area: %s", SDL_GetError());
    }
    if (area.w <= 0 || area.h <= 0) {
        return 0;
    }
    float sx = area.w / GAME_WIDTH;
    float sy = area.h / GAME_HEIGHT;
    float size = SDL_max(1.0f, SDL_roundf(base_font_size * sy));
    if (TTF_GetFontSize(font) != size && !TTF_SetFontSize(font, size)) {
        return luaL_error(state, "TTF_SetFontSize: %s", SDL_GetError());
    }
    TTF_Text *text = TTF_CreateText(text_engine, font, label, length);
    if (!text) {
        return luaL_error(state, "TTF_CreateText: %s", SDL_GetError());
    }
    // При центрировании измеряем ширину текста, затем временно компенсируем масштаб.
    int width = 0;
    bool ok = (!centered || TTF_GetTextSize(text, &width, NULL)) &&
              TTF_SetTextColor(text, color.r, color.g, color.b, color.a) &&
              SDL_SetRenderScale(renderer, 1.0f / sx, 1.0f / sy) &&
              TTF_DrawRendererText(text, SDL_roundf(x * sx - width / 2.f), SDL_roundf(y * sy));
    // Восстанавливаем масштаб для остальных объектов и освобождаем временный текст.
    bool restored = SDL_SetRenderScale(renderer, 1.0f, 1.0f);
    TTF_DestroyText(text);
    if (!ok || !restored) {
        return luaL_error(state, "draw_text: %s", SDL_GetError());
    }
    return 0;
}

// Путь относительно исполняемого файла (в Web — виртуальная файловая система).
static char *resource_path(const char *relative)
{
    const char *base = SDL_GetBasePath();
    char *path = NULL;
    if (!base || SDL_asprintf(&path, "%s%s", base, relative) < 0) {
        return NULL;
    }
    return path;
}

// Читаем исходник Lua, компилируем его в chunk, выполняем и вызываем init().
static SDL_AppResult load_game(void)
{
    char *path = resource_path("scripts/game.lua");
    if (!path) {
        return fail("scripts/game.lua");
    }
    size_t size;
    char *source = SDL_LoadFile(path, &size);
    SDL_free(path);
    if (!source) {
        return fail("SDL_LoadFile scripts/game.lua");
    }

    // Режим t принимает текстовый код; pcall перехватывает ошибку исполнения.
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

// Однократная инициализация SDL, Lua, окна, шрифта и API отрисовки.
SDL_AppResult SDL_AppInit(void **appstate, int argc, char **argv)
{
    (void)appstate;
    (void)argc;
    (void)argv;
    SDL_Log("C standard: %ld, pointer size: %u bytes", (long)__STDC_VERSION__, (unsigned)sizeof(void *));

#ifndef __EMSCRIPTEN__
    SDL_SetHint(SDL_HINT_MAIN_CALLBACK_RATE, "60");
#endif
    if (!SDL_Init(SDL_INIT_VIDEO)) {
        return fail("SDL_Init");
    }

    // Создаём независимое состояние Lua с собственным стеком и сборщиком мусора.
    lua = luaL_newstate();
    if (!lua) {
        SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "luaL_newstate failed");
        return SDL_APP_FAILURE;
    }
    luaL_openlibs(lua);
    // Регистрируем ввод до выполнения init(); графические функции нужны позже.
    lua_register(lua, "key_down", key_down);
    if (load_game() != SDL_APP_CONTINUE) {
        return SDL_APP_FAILURE;
    }

    if (!SDL_CreateWindowAndRenderer("Galactic Attack — Orbital Defense",
                                     GAME_WIDTH, GAME_HEIGHT, SDL_WINDOW_RESIZABLE,
                                     &window, &renderer)) {
        return fail("SDL_CreateWindowAndRenderer");
    }
#ifdef __EMSCRIPTEN__
    // Let the browser schedule presentation through requestAnimationFrame.
    if (!SDL_SetRenderVSync(renderer, 1)) {
        SDL_LogWarn(SDL_LOG_CATEGORY_RENDER, "SDL_SetRenderVSync: %s", SDL_GetError());
    }
#endif
    // Ограничиваем минимальный размер и сохраняем соотношение сторон 16:9.
    if (!SDL_SetWindowMinimumSize(window, 960, 540)) {
        return fail("SDL_SetWindowMinimumSize");
    }
    const float aspect = (float)GAME_WIDTH / GAME_HEIGHT;
    if (!SDL_SetWindowAspectRatio(window, aspect, aspect)) {
        return fail("SDL_SetWindowAspectRatio");
    }
    // Альфа-смешивание используется сглаженными линиями и свечением.
    if (!SDL_SetRenderDrawBlendMode(renderer, SDL_BLENDMODE_BLEND)) {
        return fail("SDL_SetRenderDrawBlendMode");
    }
    if (!SDL_SetRenderLogicalPresentation(renderer, GAME_WIDTH, GAME_HEIGHT,
                                           SDL_LOGICAL_PRESENTATION_LETTERBOX)) {
        return fail("SDL_SetRenderLogicalPresentation");
    }
    // Шрифт и текстовый движок создаются один раз и переиспользуются.
    if (!TTF_Init()) {
        return fail("TTF_Init");
    }
    char *path = resource_path("assets/fonts/JetBrainsMono-Regular.ttf");
    if (!path) {
        return fail("font path");
    }
    font = TTF_OpenFont(path, base_font_size);
    SDL_free(path);
    if (!font) {
        return fail("TTF_OpenFont");
    }
    text_engine = TTF_CreateRendererTextEngine(renderer);
    if (!text_engine) {
        return fail("TTF_CreateRendererTextEngine");
    }
    // Передаём Lua имена низкоуровневых функций, реализованных в C.
    lua_register(lua, "draw_text", draw_text);
    lua_register(lua, "draw_line", draw_line);
    lua_register(lua, "draw_triangle", draw_triangle);
    previous_tick = SDL_GetTicksNS();
    return SDL_APP_CONTINUE;
}

// SDL вызывает эту функцию для событий ОС: ввод, фокус, закрытие, F11.
SDL_AppResult SDL_AppEvent(void *appstate, SDL_Event *event)
{
    (void)appstate;
#ifndef __EMSCRIPTEN__
    if (event->type == SDL_EVENT_KEY_DOWN && !event->key.repeat &&
        event->key.scancode == SDL_SCANCODE_F11) {
        bool fullscreen = (SDL_GetWindowFlags(window) & SDL_WINDOW_FULLSCREEN) != 0;
        if (!SDL_SetWindowFullscreen(window, !fullscreen)) {
            SDL_LogWarn(SDL_LOG_CATEGORY_APPLICATION, "SDL_SetWindowFullscreen: %s", SDL_GetError());
        }
    }
#endif
    if (event->type == SDL_EVENT_QUIT ||
        event->type == SDL_EVENT_WINDOW_CLOSE_REQUESTED) {
        return SDL_APP_SUCCESS;
    }
    // Сброс при потере фокуса предотвращает залипание клавиш.
    if (event->type == SDL_EVENT_WINDOW_FOCUS_LOST) {
        SDL_zeroa(held);
        SDL_zeroa(pressed);
    } else if (event->type == SDL_EVENT_KEY_DOWN || event->type == SDL_EVENT_KEY_UP) {
        SDL_Scancode code = event->key.scancode;
        if ((unsigned)code < SDL_SCANCODE_COUNT && !event->key.repeat) {
            held[code] = event->type == SDL_EVENT_KEY_DOWN;
            // Preserve a quick tap until at least one simulation step sees it.
            if (held[code]) {
                pressed[code] = true;
            }
        }
    }
    return SDL_APP_CONTINUE;
}

// Один кадр: вычисляем число шагов, обновляем Lua, очищаем экран и рисуем.
SDL_AppResult SDL_AppIterate(void *appstate)
{
    (void)appstate;
    Uint64 now = SDL_GetTicksNS();
    // Реальное время преобразуется в фиксированные шаги по 1/60 секунды.
    unsigned steps = count_steps(&step_fraction, now - previous_tick);
    previous_tick = now;
    for (unsigned i = 0; i < steps; ++i) {
        lua_getglobal(lua, "update");
        lua_pushnumber(lua, 1.0 / STEPS_PER_SECOND);
        if (lua_pcall(lua, 1, 0, 0) != LUA_OK) {
            return lua_failure("update");
        }
        // Короткое нажатие должно использоваться только первым шагом.
        SDL_zeroa(pressed);
    }

    if (!SDL_SetRenderDrawColor(renderer, 0x08, 0x0D, 0x14, 0xFF)) {
        return fail("SDL_SetRenderDrawColor");
    }
    if (!SDL_RenderClear(renderer)) {
        return fail("SDL_RenderClear");
    }
    // Отрисовка вызывается один раз за кадр после всех обновлений.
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
    if (text_engine) {
        TTF_DestroyRendererTextEngine(text_engine);
    }
    if (font) {
        TTF_CloseFont(font);
    }
    if (TTF_WasInit()) {
        TTF_Quit();
    }
    if (renderer) {
        SDL_DestroyRenderer(renderer);
    }
    if (window) {
        SDL_DestroyWindow(window);
    }
}
