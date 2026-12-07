#include <iostream>
using namespace std;
int main() {
    {
        int inner;
        inner = 1;
    }
    cout << inner << endl;
    return 0;
}
