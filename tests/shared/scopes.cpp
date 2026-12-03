#include <iostream>
using namespace std;

int main() {
    int depth;
    depth = 1;
    {
        float inner;
        inner = depth * 2.5;
        cout << inner << endl;
        {
            bool deepest;
            deepest = inner != 0.0 || false;
            cout << deepest << endl;
        }
    }
    cout << depth % 2 << endl;
    return 0;
}
