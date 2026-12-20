// Заголовок с переносимым расчётом фиксированных шагов и защитой от повторного включения.
#ifndef GALACTIC_TIMESTEP_H
#define GALACTIC_TIMESTEP_H

#include <stdint.h>

// 60 обновлений в секунду, не более пяти за кадр.
enum { STEPS_PER_SECOND = 60, MAX_STEPS_PER_FRAME = 5 };

// Keep fractional steps in billionths to avoid rounding 1/60 s to whole ns.
// fraction хранит остаток в миллиардных долях шага; elapsed_ns — прошедшие наносекунды.
static inline unsigned count_steps(uint64_t *fraction, uint64_t elapsed_ns)
{
    const uint64_t second = 1000000000;
    // Ограничиваем длительные задержки и предотвращаем рост произведения.
    if (elapsed_ns > second) {
        elapsed_ns = second;
    }
    // Умножение до деления сохраняет точность дробного шага 1/60.
    *fraction += elapsed_ns * STEPS_PER_SECOND;
    unsigned steps = (unsigned)(*fraction / second);
    // Сохраняем дробный остаток; лишние целые шаги при задержке отбрасываем.
    *fraction %= second;
    return steps > MAX_STEPS_PER_FRAME ? MAX_STEPS_PER_FRAME : steps;
}

#endif
