# C++-Style Grammar (`tactician-cpp`)

`tactician-cpp` accepts the plain Tactician grammar in [grammar.md](grammar.md) unchanged, plus the C++-style layer below. Both forms build the same AST.

Sources: [src/lang/cpp/lexer.l](../src/lang/cpp/lexer.l) and [src/lang/cpp/parser.y](../src/lang/cpp/parser.y).

## 1. Added grammar

```text
program          -> preamble top_list

preamble         -> preamble INCLUDE
                  | preamble USING NAMESPACE STD ';'
                  | ε

top_list         -> top_list statement
                  | top_list main_function
                  | ε

main_function    -> type MAIN '(' ')' '{' statement_list main_return '}'

main_return      -> RETURN INT_LITERAL ';'
                  | ε

statement        -> ... (shared alternatives)
                  | cout_statement

cout_statement   -> COUT SHIFT_LEFT expression cout_end ';'

cout_end         -> SHIFT_LEFT ENDL
                  | SHIFT_LEFT STRING_LITERAL        (must be "\n")
                  | ε
```

`cout << x << endl;` builds the same `Print` AST node as `print x;`. One value is printed per statement, matching the manual's `print`. `<<` is its own token and is not part of the expression grammar, so `cout << a < b` prints the comparison `a < b`.

## 2. Added tokens

| Token | Pattern | Notes |
|---|---|---|
| `INCLUDE` | `#include <header>` | The whole line is one token. |
| `USING`, `NAMESPACE`, `STD` | `using`, `namespace`, `std` | Only in `using namespace std;`. |
| `MAIN`, `RETURN` | `main`, `return` | |
| `COUT` | `cout` or `std::cout` | |
| `ENDL` | `endl` or `std::endl` | |
| `SHIFT_LEFT` | `<<` | |
| `STRING_LITERAL` | `"..."` | Only `"\n"` after the value. |

## 3. Checks beyond the grammar

| Check | Message |
|---|---|
| `cout` without `#include <iostream>` | `cout requires #include <iostream>` |
| Unqualified `cout`/`endl` without `using namespace std;` | `'cout' needs 'using namespace std;' or the std:: prefix` |
| A string other than `"\n"` after the value | `only endl or "\n" may follow the printed value` |
| `main` returning a type other than `int`, two `main`s, or statements outside `main` | as for C |
| `--strict` and no `main` | `--strict: a C++ program must define int main()` |

## 4. Example

```cpp
#include <iostream>
using namespace std;

int main() {
    int total;
    total = 6 * 7;
    cout << total << endl;
    return 0;
}
```

This produces the same TAC as the C and Java versions.
