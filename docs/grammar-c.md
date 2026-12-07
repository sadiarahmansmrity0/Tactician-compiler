# C-Style Grammar (`tactician-c`)

`tactician-c` accepts the plain Tactician grammar in [grammar.md](grammar.md) unchanged, plus the C-style layer below. Both forms build the same AST, so the symbol table, semantic analyzer and TAC generator treat them identically.

Sources: [src/lang/c/lexer.l](../src/lang/c/lexer.l) and [src/lang/c/parser.y](../src/lang/c/parser.y).

## 1. Added grammar

Productions marked *(shared)* are the ones in [grammar.md](grammar.md); only the changed or new rules are shown.

```text
program          -> preamble top_list

preamble         -> preamble INCLUDE
                  | ε

top_list         -> top_list statement
                  | top_list main_function
                  | ε

main_function    -> type MAIN '(' main_parameters ')' '{' statement_list main_return '}'

main_parameters  -> VOID
                  | ε

main_return      -> RETURN INT_LITERAL ';'
                  | ε

statement        -> ... (shared alternatives)
                  | printf_statement

printf_statement -> PRINTF '(' STRING_LITERAL ',' expression ')' ';'
```

`printf("%d\n", x);` builds the same `Print` AST node as `print x;`. The statements inside `main` become the program's statement list. `main` does not add a block or scope, so the wrapped and plain forms produce identical symbol tables and TAC.

## 2. Added tokens

| Token | Pattern | Notes |
|---|---|---|
| `INCLUDE` | `#include <header>` or `#include "header"` | The whole line is one token. |
| `MAIN` | `main` | Reserved, as in C. |
| `RETURN` | `return` | Only `return <integer>;` at the end of `main`. |
| `VOID` | `void` | Only in `int main(void)`. |
| `PRINTF` | `printf` | |
| `STRING_LITERAL` | `"..."` with `\` escapes | Only as the `printf` format. |
| `COMMA` | `,` | |

## 3. Checks beyond the grammar

These are reported as syntax-phase errors with a line and column:

| Check | Message |
|---|---|
| `printf` used without `#include <stdio.h>` | `printf requires #include <stdio.h>` |
| The format string has no conversion, or more than one (`%d %i %f %lf %g %e`; `%%` is a literal percent) | `printf format ... must contain exactly one conversion` |
| `main` returns something other than `int` | `main must return int` |
| Statements both outside and inside `main` | `statements outside main() are not allowed once main() is defined` |
| Two `main` functions | `a program may define only one main function` |
| `--strict` and no `main` | `--strict: a C program must define int main()` |

Lexical errors added for this style: an unterminated string literal, a malformed `#include`, and any other preprocessor directive such as `#define`.

## 4. Example

```c
#include <stdio.h>

int main() {
    int total;
    total = 6 * 7;
    printf("%d\n", total);
    return 0;
}
```

TAC (identical to the plain `int total; total = 6 * 7; print total;`):

```text
t1 = 6 * 7
total = t1
print total
```
