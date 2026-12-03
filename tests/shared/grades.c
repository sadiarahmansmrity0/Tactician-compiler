#include <stdio.h>

int main() {
    int score;
    float average;
    bool passed;
    score = 72;
    average = score / 2.0;
    passed = score >= 50 && !(score > 100);
    if (passed) {
        printf("%f\n", average);
    } else {
        printf("%d\n", score);
    }
    return 0;
}
