// plain Tactician (manual section 5)
int score;
float average;
bool passed;
score = 72;
average = score / 2.0;
passed = score >= 50 && !(score > 100);
if (passed) {
    print average;
} else {
    print score;
}
