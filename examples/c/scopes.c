#include <stdio.h>

int main() {
    int depth;
    depth = 1;
    {
        float inner;
        inner = depth * 2.5;
        printf("%f\n", inner);
        {
            bool deepest;
            deepest = inner != 0.0 || false;
            printf("%d\n", deepest);
        }
    }
    printf("%d\n", depth % 2);
    return 0;
}
