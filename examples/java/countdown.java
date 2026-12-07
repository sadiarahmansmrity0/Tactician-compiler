public class Main {
    public static void main(String[] args) {
        int n;
        int total;
        n = 5;
        total = 0;
        while (n > 0) {
            total = total + n;
            n = n - 1;
        }
        System.out.println(total);
    }
}
