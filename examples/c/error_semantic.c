#include <stdio.h>
int main() {
    int x;
    x = 1;
    printf("%d\n", x + true);
    if (x) {
        x = 2;
    }
    return 0;
}
