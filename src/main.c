#include <limits.h>
#include <stdio.h>

int main(void)
{
    puts("Galactic Attack - Orbital Defense");
    printf("C standard: %ld\n", (long)__STDC_VERSION__);
    printf("Pointer size: %zu bits\n", sizeof(void *) * CHAR_BIT);
    return 0;
}
