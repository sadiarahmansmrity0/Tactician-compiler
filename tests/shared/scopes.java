public class Main {
    public static void main(String[] args) {
        int depth;
        depth = 1;
        {
            double inner;
            inner = depth * 2.5;
            System.out.println(inner);
            {
                boolean deepest;
                deepest = inner != 0.0 || false;
                System.out.println(deepest);
            }
        }
        System.out.println(depth % 2);
    }
}
