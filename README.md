# Galactic Attack — Orbital Defense

## Сборка и запуск

Выполняйте команды из корня проекта. При первом запуске установите зависимости и настройте CMake. В дальнейшем достаточно **последней команды** для своей платформы — она пересоберёт изменённые файлы и запустит приложение.

### Windows x64

Установите [MSYS2](https://www.msys2.org/) и откройте терминал **UCRT64**. Выполните `pacman -Syu`. Если терминал попросит перезапуск, откройте UCRT64 заново и повторите обновление.

```bash
pacman -S --needed mingw-w64-ucrt-x86_64-{gcc,cmake,ninja,sdl3,sdl3-ttf,lua54}
cmake --preset windows
cmake --build --preset windows --target run
```

### Linux x64

Проверено в Ubuntu 26.04 LTS под WSL2. Для отображения окна в WSL нужен WSLg.

```bash
sudo apt update
sudo apt install build-essential cmake ninja-build pkg-config libsdl3-dev libsdl3-ttf-dev lua5.4 liblua5.4-dev
cmake --preset linux
cmake --build --preset linux --target run
```

### Web WASM32 из Windows

Установите [Emscripten SDK](https://emscripten.org/docs/getting_started/downloads.html) в `%USERPROFILE%\emsdk` и активируйте версию `7.0.5`. В командной строке Windows (`cmd.exe`) из корня проекта подключите SDK и инструменты MSYS2. При первой сборке нужен интернет для загрузки Lua и портов SDL.

```bat
call "%USERPROFILE%\emsdk\emsdk_env.bat"
set "PATH=%PATH%;C:\msys64\ucrt64\bin"
cmake --preset web
cmake --build --preset web --target run
```

В новом терминале повторите первые две команды перед запуском. Сервер открывает [локальную страницу](http://127.0.0.1:8080/index.html) из `build/web/site`. Остановить сервер можно через Ctrl+C. Для сборки без запуска используйте `cmake --build --preset web`.

### Тесты

Тесты проверяют движение, стрельбу, шаг симуляции и взаимодействие C с Lua без открытия окна. Для отдельных проверок из корня проекта используйте `lua5.4 tests/player.lua` и `lua5.4 tests/enemies.lua`.

| Платформа | Сборка приложения и тестов | Запуск тестов |
| --- | --- | --- |
| Windows | `cmake --build --preset windows` | `ctest --preset windows` |
| Linux | `cmake --build --preset linux` | `ctest --preset linux` |

## Что уже работает

Galactic Attack — учебная 2D-аркада о защите орбиты. Корабль появляется внизу игрового поля. Справа отображаются прочность с десятисегментным индикатором, счёт, номер волны, число противников и пять последних событий боя.

Сверху вниз расположены три ряда противников — тяжёлые, базовые и быстрые. Они маневрируют и стреляют вниз с разными интервалами. Попадания уничтожают противников после исчерпания прочности. Игрок начинает со 100 HP и теряет 10 HP за попадание. Справа отображается текущая прочность. При нулевой прочности игра останавливается и показывает итоговый счёт.

Удерживайте **A** или **←** для движения влево, **D** или **→** для движения вправо. Нажмите **Space** для выстрела или удерживайте для непрерывного огня. Стрелять можно на ходу. **Esc** ставит игру на паузу и возобновляет её. После поражения нажмите **Enter** для новой игры.

За уничтожение быстрого, базового и тяжёлого противника начисляется 100, 150 и 300 очков соответственно. Через две секунды после уничтожения строя начинается следующая волна. Скорость движения и стрельбы растёт до двукратного значения, прочность игрока сохраняется между волнами.

## Устройство проекта

- **C17 и SDL3** управляют окном, клавиатурой и отрисовкой. Ядро вызывает `update(dt)` с шагом 1/60 секунды и `draw()` один раз за кадр.
- **Lua 5.4** задаёт движение и форму корабля в [scripts/game.lua](scripts/game.lua). Скрипт читает ввод через `key_down()` и рисует через `draw_line()`, `draw_triangle()` и `draw_text()`.
- **SDL3_ttf** использует [JetBrains Mono Regular](https://github.com/JetBrains/JetBrainsMono/tree/v2.304) из проекта. [Лицензия SIL OFL 1.1](assets/fonts/OFL.txt).
- **CMake 3.20+ и Ninja** собирают проект и копируют ресурсы. [Пресеты](CMakePresets.json) используют `build/windows-x64` и `~/build/GalacticAttack/linux-x64`. В WSL сборка в домашнем каталоге позволяет избежать ошибок прав доступа на `/mnt/c`.

Проверены Windows x64, Linux x64 и Web WASM32 в Chrome. Для Web используются порты SDL3 3.4.2 и SDL3_ttf 3.2.2 из Emscripten 7.0.5 и исходники [Lua 5.4.8](https://www.lua.org/ftp/).
