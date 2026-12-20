// Независимый тест расчёта фиксированного шага симуляции.
#include "timestep.h"
#include <stdio.h>

int main(void)
{
    // Имитируем разные частоты отрисовки в течение одной секунды.
    const unsigned rates[] = {30, 60, 144};
    for (unsigned i = 0; i < sizeof rates / sizeof rates[0]; ++i) {
        uint64_t fraction = 0, previous = 0;
        unsigned total = 0;
        for (unsigned frame = 1; frame <= rates[i]; ++frame) {
            uint64_t now = frame * 1000000000ULL / rates[i];
            total += count_steps(&fraction, now - previous);
            previous = now;
        }
        // При любой частоте ожидаем ровно 60 обновлений и нулевой остаток.
        if (total != 60 || fraction != 0) {
            fprintf(stderr, "%u FPS: expected 60 steps, got %u\n", rates[i], total);
            return 1;
        }
    }

    uint64_t fraction = 0;
    if (count_steps(&fraction, 16666666) != 0 ||
        count_steps(&fraction, 1) != 1 ||
        count_steps(&fraction, 3000000000ULL) != 5 ||
        count_steps(&fraction, 0) != 0) {
        fprintf(stderr, "Fractional step or stall recovery failed\n");
        return 1;
    }
    return 0;
}
