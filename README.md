# Tactician Compiler 🚀
A custom mini-programming language compiler front-end with Three Address Code (TAC) generation, built using Flex, Bison, and C.

- **Course:** Compiler Construction Lab (CSE)
- **Institution:** Metropolitan University, Bangladesh
- **Team Members:** Sadia Rahman - (232-115-092)
                    Tabassum zaman - (232-115-098)

## Build and run

The integrated command-line compiler builds with the project toolchain (GCC,
Flex, Bison, and Make):

```sh
make
```

To compile a Tactician source file and print its Three-Address Code:

```sh
build/tactician-tac.exe path/to/program.tac
```

## Web interface

Build the three language frontends, then start the local web app:

```sh
make c cpp java
python server/server.py
```

Open <http://localhost:8000>. The editor can compile C, C++, and Java source,
load bundled examples, and show tokens, the AST, symbol table, semantic
diagnostics, TAC, and program output. The HTTP API is documented at the top of
`server/server.py`; it uses only Python's standard library.

Run the API integration checks with:

```sh
python -m unittest discover -s tests -p 'test_*.py'
```

The server accepts `HOST`, `PORT`, and `TACTICIAN_BUILD` environment variables.

The driver performs lexical and syntax analysis, builds the AST, runs semantic
analysis, and emits TAC only when the preceding stages succeed. Pass `--run` to
execute a program that compiles and print its output (runtime errors exit with
status 3), or `--all` to print every phase plus the program's output. The same
interpreter runs programs from the plain, C, and C++ frontends. Run all module
and end-to-end tests with `make test` (and `make interp-test` for the
interpreter suite); remove generated build files with `make clean`.
