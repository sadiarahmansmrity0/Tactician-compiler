#include <iostream>
using namespace std;

int main() {
    int score;
    float average;
    bool passed;
    score = 72;
    average = score / 2.0;
    passed = score >= 50 && !(score > 100);
    if (passed) {
        cout << average << endl;
    } else {
        cout << score << endl;
    }
    return 0;
}
