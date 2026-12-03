// Sum of 1..10 and a countdown.
int i;
int sum;
i = 1;
sum = 0;
while (i <= 10) {
    sum = sum + i;
    i = i + 1;
}
print sum;
while (i > 7) {
    i = i - 1;
    if (i % 2 == 0) {
        print i;
    } else {
        print false;
    }
}
