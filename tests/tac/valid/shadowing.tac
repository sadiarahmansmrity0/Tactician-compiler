// Inner declarations that shadow an outer variable get their own TAC name.
int x;
float y;
x = 1;
{
    x = x + 1;          // still the outer x: the inner one is declared below
    float x;
    x = 2.5;
    y = x;
    {
        bool x;
        x = true;
        print x;
    }
    print x;
}
{
    int x;              // a sibling block: a new, distinct name
    x = 7;
    print x;
}
print x;
