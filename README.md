# Tactician Compiler 🚀

A custom mini-programming language compiler front-end with Three Address Code
(TAC) generation and a shared program interpreter, built using Flex, Bison, and C.
Three front ends · one core · same TAC.

- **Course:** Compiler Construction Lab (CSE)
- **Institution:** Metropolitan University, Bangladesh
- **Team Members:** Sadia Rahman - (232-115-092)
                    Tabassum zaman - (232-115-098)

## Overview

Tactician compiles one small language written in three surface styles — the
manual's **plain/TAC form**, **C style**, **C++ style**, and **Java style** —
down to a common Three-Address Code, and can then **run** the program. Each
style has its own Flex lexer and Bison parser, but all four share one AST,
symbol table, semantic analyzer, TAC generator, and interpreter, so the same
program written in any style produces **identical TAC** and, when run,
**identical output**.

```text
  plain / TAC source ─┐
  C source           ─┼─► (shared) AST ─► symbol table ─► semantic ─► TAC ─► run (output)
  C++ source         ─┤
  Java source        ─┘
```

## Supported input

- **Plain / TAC form** (no options): `int x; x = 5; print x;` — see
  [docs/grammar.md](docs/grammar.md).
- **C style** (`tactician-c`): `#include <stdio.h>` + `int main() { … return 0; }`,
  printing with `printf("%d\n", x);` — see [docs/grammar-c.md](docs/grammar-c.md).
- **C++ style** (`tactician-cpp`): `#include <iostream>` + `using namespace std;` +
  `int main() { … }`, printing with `cout << x << endl;` — see
  [docs/grammar-cpp.md](docs/grammar-cpp.md).
- **Java style** (`tactician-java`): `class Main { public static void main(String[] args) { … } }`,
  printing with `System.out.println(x);` — see
  [docs/grammar-java.md](docs/grammar-java.md).

Types are `int`, `float`, and `bool`; Java also accepts `boolean` and `double`.

## Architecture and shared phases

The driver runs the phases in order and stops at the first failure:

1. **Lexer** — tokens with `line:column`.
2. **Parser** — builds the shared AST.
3. **Symbol table** — scoped declarations.
4. **Semantic analysis** — type and scope checks.
5. **TAC generator** — three-address code (only if the stages above succeed).
6. **Interpreter** — executes the checked AST and prints program output.

The interpreter and all shared phases live under `src/core/`; the per-language
lexers and parsers live under `src/lang/c/`, `src/lang/cpp/`, and `src/lang/java/`;
the single driver is `src/main.c`.

## Build

You need GCC, Flex, Bison, and Make (MinGW/MSYS on Windows).

```sh
make                # build build/tactician-tac.exe (TAC driver, default target)
make driver         # build build/tactician.exe      (shared driver, plain form)
make c              # build build/tactician-c.exe    (C frontend)
make cpp            # build build/tactician-cpp.exe  (C++ frontend)
make java           # build build/tactician-java.exe (Java frontend)
make test           # build and run the module/end-to-end test suites
make interp-test    # build the compilers and run the interpreter suite
make clean          # remove build/
```

The standalone phase drivers (`lexer`, `parser`, `symbol-table`, `semantic`,
`tac`) can each be built with `make <phase>`.

## Web interface

Build all three language frontends, then start the local web app:

```sh
make c cpp java
python server/server.py
```

Open <http://localhost:8000>. The editor can compile C, C++, and Java source,
load bundled examples, and show tokens, the AST, symbol table, semantic
diagnostics, TAC, and program output. The HTTP API is documented at the top of
`server/server.py`; it uses only Python's standard library.

The server accepts `HOST`, `PORT`, and `TACTICIAN_BUILD` environment variables.

## Usage

```text
tactician [phase option] source-file
```

| Option | Output |
|---|---|
| `--tokens` | token stream, with line:column |
| `--ast` | abstract syntax tree |
| `--symtab` | scoped symbol table |
| `--semantic` | semantic analysis result |
| `--tac` | three-address code (the default) |
| `--run` | run the program and print its output |
| `--all` | every phase above, one section each |
| `--strict` | require the language's `main` wrapper (C/C++/Java frontends) |
| `--help`, `--version` | usage / version |

Exit status: `0` success, `1` lexical/syntax/semantic errors (no TAC is
produced), `2` usage or file errors, `3` the program compiled but failed while
running (for example, division by zero). Diagnostics go to stderr.

```sh
build/tactician.exe   --tac tests/tac/valid/expressions.tac
build/tactician-c.exe --tac examples/c/countdown.c
build/tactician-cpp.exe --run examples/cpp/countdown.cpp
build/tactician-java.exe --run examples/java/countdown.java
```

## Shared interpreter and `--run`

`--run` (and the **Output** section of `--all`) executes a program that has
passed semantic analysis and prints what its `print` / `printf` / `cout` /
`System.out.println` statements produce. The same interpreter is linked into the
plain, C, C++, and Java compilers, so all four run programs identically. Runtime
errors (division or modulo by zero, use of an unassigned variable, integer
overflow, or exceeding the step limit) stop the program and exit with status `3`.
See [docs/interpreter-design.md](docs/interpreter-design.md).

## Examples

Sample programs for the command-line compilers live in:

- `examples/c/` — C-style programs (valid and `error_*` demonstrations).
- `examples/cpp/` — C++-style programs (valid and `error_*` demonstrations).
- `examples/java/` — Java-style programs (valid and `error_*` demonstrations).

## Tests

`make test` runs the lexer, parser, symbol-table, semantic, and TAC suites plus
the TAC unit test. `make interp-test` runs the interpreter suite: the programs in
`tests/run/` (arithmetic, booleans, loops, and every runtime error) and the
shared programs in `tests/shared/` (whose plain, C, C++, and Java versions must
produce the same output), each executed through all four compilers. The C, C++,
and Java frontend suites run with `sh tests/run_c_tests.sh`,
`sh tests/run_cpp_tests.sh`, and `sh tests/run_java_tests.sh`.

API integration checks:

```sh
python -m unittest discover -s tests -p 'test_*.py'
```

## Documentation

- [docs/grammar.md](docs/grammar.md): the plain grammar, precedence, and typing rules
- [docs/grammar-c.md](docs/grammar-c.md), [docs/grammar-cpp.md](docs/grammar-cpp.md), [docs/grammar-java.md](docs/grammar-java.md): the C, C++, and Java style layers
- [docs/interpreter-design.md](docs/interpreter-design.md): the program runner
- Design notes: [lexer](docs/lexer-design.md), [parser](docs/parser-design.md),
  [symbol table](docs/symbol-table-design.md), [semantic](docs/semantic-design.md),
  [TAC](docs/tac-design.md)
- [docs/decisions.md](docs/decisions.md): project decisions
- [docs/report.md](docs/report.md): project report