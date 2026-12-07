# Java-Style Grammar (`tactician-java`)

`tactician-java` accepts the plain Tactician grammar in [grammar.md](grammar.md) unchanged, plus the Java-style layer below. Both forms build the same AST.

Sources: [src/lang/java/lexer.l](../src/lang/java/lexer.l) and [src/lang/java/parser.y](../src/lang/java/parser.y).

## 1. Added grammar

```text
program          -> top_list

top_list         -> top_list statement
                  | top_list class_declaration
                  | ε

class_declaration -> class_modifiers CLASS IDENTIFIER '{' main_method '}'

class_modifiers  -> PUBLIC
                  | ε

main_method      -> PUBLIC STATIC VOID IDENTIFIER '(' main_parameter ')' '{' statement_list '}'
                                                       (IDENTIFIER must be main)

main_parameter   -> STRING '[' ']' IDENTIFIER
                  | STRING IDENTIFIER '[' ']'

statement        -> ... (shared alternatives)
                  | println_statement

println_statement -> PRINTLN '(' expression ')' ';'
```

`System.out.println(x);` builds the same `Print` AST node as `print x;`. The class can have any name. Its single method must be `public static void main(String[] args)`.

## 2. Added tokens

| Token | Pattern | Notes |
|---|---|---|
| `CLASS`, `PUBLIC`, `STATIC`, `VOID` | keywords | |
| `STRING` | `String` | Only in the `main` parameter. |
| `LBRACKET`, `RBRACKET` | `[`, `]` | |
| `PRINTLN` | `System.out.println` or `System.out.print` | One token. Spaces around the dots are allowed. |
| `BOOL` | `boolean` (and `bool`) | Java's name for the boolean type. |
| `FLOAT` | `double` (and `float`) | Java's usual floating-point type. |

## 3. Checks beyond the grammar

| Check | Message |
|---|---|
| The method is not named `main` | `the class must contain 'public static void main(String[] args)'` |
| Statements both outside and inside the class | `statements outside the class are not allowed once a class is defined` |
| Two classes | `a program may define only one class with a main method` |
| `--strict` and no class | `--strict: a Java program must be wrapped in a class ...` |

## 4. Example

```java
public class Main {
    public static void main(String[] args) {
        int total;
        total = 6 * 7;
        System.out.println(total);
    }
}
```

This produces the same TAC as the C and C++ versions.
