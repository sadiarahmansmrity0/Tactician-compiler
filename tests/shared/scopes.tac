// plain Tactician (manual section 5)
int depth;
depth = 1;
{
    float inner;
    inner = depth * 2.5;
    print inner;
    {
        bool deepest;
        deepest = inner != 0.0 || false;
        print deepest;
    }
}
print depth % 2;
