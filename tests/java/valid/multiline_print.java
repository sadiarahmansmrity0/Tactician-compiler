public class Output {
    public static void main(String[] args) {
        // The qualified print name may span physical lines.
        int total;
        total = 2 + 3 * (4 - 1); /* Nested arithmetic keeps precedence intact. */
        System
            . out
            . println(total);
    }
}
