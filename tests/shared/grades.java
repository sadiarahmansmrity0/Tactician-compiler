public class Main {
    public static void main(String[] args) {
        int score;
        double average;
        boolean passed;
        score = 72;
        average = score / 2.0;
        passed = score >= 50 && !(score > 100);
        if (passed) {
            System.out.println(average);
        } else {
            System.out.println(score);
        }
    }
}
