#include <stdio.h>

int main() {
    int n;
    int total;
    n = 5;
    total = 0;
    while (n > 0) {
        total = total + n;
        n = n - 1;
    }
    printf("%d\n", total);
    return 0;
}
