# Program Runner Design

## Purpose

The compilers stop at three-address code. To show what a program actually does, `--run` (and the **Output** tab of the web UI) executes it and prints what its `print` / `printf` / `cout` / `System.out.println` statements produce. The runner is in the shared core ([src/core/interpreter/](../src/core/interpreter/)), so all three compilers run programs identically.

## Why it runs the AST, not the TAC text

TAC has no types: `y = 1` followed by `t1 = y / 2` reads the same whether `y` is an `int` or a `float` that was given an integer value. The answer differs (`0` or `0.5`). The runner therefore walks the checked AST, where every variable keeps its declared type. It only runs programs that have passed semantic analysis, the same gate as TAC generation.

## Semantics

| Rule | Behaviour |
|---|---|
| Integer `/` and `%` | Truncate toward zero, as in C and Java: `-7 / 2` is `-3`, `-7 % 2` is `-1` |
| Mixed `int`/`float` | The `int` is widened; the result is `float` |
| Assignment to a `float` variable | An `int` value is widened (`float f; f = 7;` stores `7.0`) |
| `&&`, `||` | Short-circuit: the right side is evaluated only when needed |
| Scopes | Inner declarations shadow outer ones and disappear when their block ends |

Printed values use the same spelling as the TAC: integers as digits, floats with a decimal point (`36.0`, `2.5`), and booleans as `true` / `false`.

## Runtime errors

These stop the program. Everything printed before the error is kept. The message names the source line, and the exit status is `3`:

| Error | Message |
|---|---|
| Division or modulo by zero (int or float) | `division by zero.` / `modulo by zero.` |
| Reading a variable that was declared but never assigned | `variable 'x' is used before it has been given a value.` |
| Integer result outside the 64-bit range | `integer overflow in '+'.` |
| More than 1,000,000 statements and loop tests | `stopped after 1000000 steps; the program probably loops forever.` |

The step limit keeps an endless `while` loop from hanging the command line or the web server.

## Interface

```c
InterpreterStatus interpreter_run(const AstProgram *program, FILE *output,
                                  FILE *diagnostics, long step_limit);
```

The driver calls it for `--run` and as the last section (`=== Output ===`) of `--all`.

## Tests

- `tests/run/` contains programs for integer/float arithmetic, short-circuiting, loops and every runtime error. Each runs through all three compilers.
- `tests/shared/<name>.output` is the expected output of each shared program. The C, C++ and Java versions must all print it.
