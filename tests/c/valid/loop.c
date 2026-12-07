#include <stdio.h>

int main() {
    int count;
    bool done;
    count = 3;
    done = false;
    while (!done) {
        printf("%d\n", count);
        count = count - 1;
        if (count == 0) {
            done = true;
        }
    }
    printf("%%d is printed with %d\n", count);
    return 0;
}
