#include <iostream>
using namespace std;

int main() {
    int n;
    int total;
    n = 5;
    total = 0;
    while (n > 0) {
        total = total + n;
        n = n - 1;
    }
    cout << total << endl;
    return 0;
}
