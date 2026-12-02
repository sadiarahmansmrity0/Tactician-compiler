/*
 * Tactician shared compiler driver.
 *
 *   tactician [phase option] source-file
 *
 * Phase options (choose one; --tac is the default):
 *   --tokens     print the token stream
 *   --ast        print the abstract syntax tree
 *   --symtab     print the scoped symbol table
 *   --semantic   run semantic analysis and print the verdict
 *   --tac        print three-address code (default)
 *   --run        run the program and print what it prints
 *   --all        run every phase above, one section each
 *
 * Diagnostics go to stderr; phase output goes to stdout. Exit status is 0 on
 * success, 1 when the program has lexical, syntax or semantic errors, 2 for
 * usage, unsupported options, or I/O problems, and 3 when a program that
 * compiled fails while running (--run, --all).
 */
#include "lexer.h"
#include "parser.h"
#include "symbol_table.h"
#include "semantic.h"
#include "tac.h"
#include "interpreter.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define NULL_DEVICE "NUL"
#else
#define NULL_DEVICE "/dev/null"
#endif

#define TACTICIAN_VERSION "1.0"

typedef enum Mode {
    MODE_TOKENS,
    MODE_AST,
    MODE_SYMTAB,
    MODE_SEMANTIC,
    MODE_TAC,
    MODE_RUN,
    MODE_ALL
} Mode;

static void print_usage(FILE *output, const char *program)
{
#ifdef TACTICIAN_LANG_FRONTEND
    fprintf(output,
            "Tactician %s compiler %s\n"
            "usage: %s [--tokens | --ast | --symtab | --semantic | --tac | --all] [--strict] source-file\n"
            "\n"
            "  --tokens    print the token stream\n"
            "  --ast       print the abstract syntax tree\n"
            "  --symtab    print the scoped symbol table\n"
            "  --semantic  run semantic analysis and print the verdict\n"
            "  --tac       print three-address code (default)\n"
            "  --run       run the program and print its output\n"
            "  --all       run every phase and print each one\n"
            "  --strict    require the language's program wrapper\n"
            "  --help      show this message\n"
            "  --version   show compiler version\n",
            parser_language_name(), TACTICIAN_VERSION, program);
#else
    fprintf(output,
            "Tactician compiler %s\n"
            "usage: %s [--tokens | --ast | --symtab | --semantic | --tac | --all] source-file\n"
            "\n"
            "  --tokens    print the token stream\n"
            "  --ast       print the abstract syntax tree\n"
            "  --symtab    print the scoped symbol table\n"
            "  --semantic  run semantic analysis and print the verdict\n"
            "  --tac       print three-address code (default)\n"
            "  --run       run the program and print its output\n"
            "  --all       run every phase and print each one\n"
            "  --help      show this message\n"
            "  --version   show compiler version\n",
            TACTICIAN_VERSION, program);
#endif
}

static void print_quoted(const char *text)
{
    const unsigned char *cursor = (const unsigned char *)text;
    putchar('"');
    while (*cursor != '\0') {
        if (*cursor == '\\' || *cursor == '"') {
            putchar('\\');
            putchar(*cursor);
        } else if (*cursor == '\n') {
            fputs("\\n", stdout);
        } else if (*cursor == '\r') {
            fputs("\\r", stdout);
        } else if (*cursor == '\t') {
            fputs("\\t", stdout);
        } else if (*cursor < 32 || *cursor > 126) {
            printf("\\x%02X", *cursor);
        } else {
            putchar(*cursor);
        }
        ++cursor;
    }
    putchar('"');
}

/* Prints every token, including lexical errors, as one line each.
   Returns 1 if any lexical error was found. */
static int run_tokens(FILE *input)
{
    Token token;
    int had_error = 0;
    TokenKind kind;

    token_init(&token);
    lexer_set_input(input);
    do {
        kind = lexer_next(&token);
        if (kind == TOKEN_ERROR) {
            had_error = 1;
            printf("error %d:%d: %s", token.location.line, token.location.column,
                   token.message != NULL ? token.message : "lexical error");
            if (token.lexeme != NULL && token.lexeme[0] != '\0') {
                fputs(" near ", stdout);
                print_quoted(token.lexeme);
            }
            putchar('\n');
        } else {
            printf("%d:%d %-14s", token.location.line, token.location.column,
                   token_kind_name(kind));
            if (token.lexeme != NULL && token.lexeme[0] != '\0') {
                putchar(' ');
                print_quoted(token.lexeme);
            }
            if (kind == TOKEN_INT_LITERAL) {
                printf(" value=%lld", token.integer_value);
            } else if (kind == TOKEN_FLOAT_LITERAL) {
                printf(" value=%.15g", token.float_value);
            }
            putchar('\n');
        }
    } while (kind != TOKEN_EOF);
    token_clear(&token);
    return had_error;
}

/* Builds and prints the symbol table. Returns the number of duplicate
   declarations, or -1 when the table could not be built. */
static int run_symbol_table(const AstProgram *program, FILE *diagnostics)
{
    SymbolTable *table = symbol_table_create();
    int duplicates;
    if (table == NULL) {
        fputs("could not create symbol table\n", stderr);
        return -1;
    }
    duplicates = symbol_table_build_from_ast(table, program, diagnostics);
    if (duplicates < 0) {
        fputs("could not build symbol table\n", stderr);
        symbol_table_destroy(table);
        return -1;
    }
    symbol_table_print(table, stdout);
    symbol_table_destroy(table);
    return duplicates;
}

static int run_semantic(const AstProgram *program, int print_verdict)
{
    SemanticResult result = semantic_analyze(program, stderr);
    if (print_verdict) {
        if (result.success) {
            puts("Semantic analysis passed: no errors.");
        } else {
            printf("Semantic analysis failed: %d error(s).\n", result.error_count);
        }
    }
    return result.success ? 0 : 1;
}

static int run_tac(const AstProgram *program)
{
    TacStatus status = tac_generate(program, stdout);
    if (status != TAC_STATUS_OK) {
        fprintf(stderr, "TAC error: %s.\n", tac_status_message(status));
        return 1;
    }
    return 0;
}

/* Returns 0 when the program ran to the end, 3 on a runtime error. */
static int run_program(const AstProgram *program)
{
    InterpreterStatus status = interpreter_run(program, stdout, stderr,
                                               INTERPRETER_DEFAULT_STEP_LIMIT);
    if (status == INTERPRETER_OK) return 0;
    if (status == INTERPRETER_OUT_OF_MEMORY) fputs("out of memory while running the program\n", stderr);
    return status == INTERPRETER_RUNTIME_ERROR ? 3 : 2;
}

static void section(const char *title)
{
    printf("=== %s ===\n", title);
}

static int run_all(FILE *input)
{
    AstProgram *program = NULL;
    FILE *quiet;
    int status = 0;

    section("Tokens");
    run_tokens(input);
    rewind(input);

    section("AST");
    if (parser_parse(input, &program, stderr) != 0) {
        puts("(stopped: the program has lexical or syntax errors)");
        return 1;
    }
    ast_print(program, stdout);

    /* Duplicate declarations are reported once, by semantic analysis. */
    section("Symbol Table");
    quiet = fopen(NULL_DEVICE, "w");
    if (run_symbol_table(program, quiet != NULL ? quiet : stderr) < 0) {
        status = 2;
    }
    if (quiet != NULL) {
        fclose(quiet);
    }

    section("Semantic Analysis");
    if (status == 0 && run_semantic(program, 1) != 0) {
        status = 1;
    }

    section("TAC");
    if (status == 0) {
        status = run_tac(program);
    } else if (status == 1) {
        puts("(not generated: the program has semantic errors)");
    } else {
        puts("(not generated: symbol table could not be built)");
    }

    section("Output");
    if (status == 0) {
        status = run_program(program);
    } else {
        puts("(not run: the program did not compile)");
    }

    ast_program_free(program);
    return status;
}

static int run_mode(Mode mode, FILE *input)
{
    AstProgram *program = NULL;
    int status = 0;

    if (mode == MODE_TOKENS) return run_tokens(input);
    if (mode == MODE_ALL) return run_all(input);

    if (parser_parse(input, &program, stderr) != 0) return 1;

    switch (mode) {
    case MODE_AST:
        ast_print(program, stdout);
        break;
    case MODE_SYMTAB: {
        int duplicates = run_symbol_table(program, stderr);
        status = duplicates < 0 ? 2 : (duplicates > 0 ? 1 : 0);
        break;
    }
    case MODE_SEMANTIC:
        status = run_semantic(program, 1);
        break;
    case MODE_TAC:
        status = run_semantic(program, 0);
        if (status == 0) status = run_tac(program);
        break;
    case MODE_RUN:
        status = run_semantic(program, 0);
        if (status == 0) status = run_program(program);
        break;
    default:
        break;
    }
    ast_program_free(program);
    return status;
}

int main(int argc, char **argv)
{
    Mode mode = MODE_TAC;
    int mode_given = 0;
    const char *path = NULL;
    FILE *input;
    int status;
    int i;

    /* Unbuffered stdout/stderr keeps phase output and diagnostics in order
       when both are captured together. */
    setvbuf(stdout, NULL, _IONBF, 0);
    setvbuf(stderr, NULL, _IONBF, 0);

    for (i = 1; i < argc; ++i) {
        const char *arg = argv[i];
        Mode chosen;
        if (strcmp(arg, "--help") == 0 || strcmp(arg, "-h") == 0) {
            print_usage(stdout, argv[0]);
            return 0;
        } else if (strcmp(arg, "--version") == 0) {
#ifdef TACTICIAN_LANG_FRONTEND
            printf("Tactician %s compiler %s\n", parser_language_name(), TACTICIAN_VERSION);
#else
            printf("Tactician compiler %s\n", TACTICIAN_VERSION);
#endif
            return 0;
        } else if (strcmp(arg, "--run") == 0) {
            chosen = MODE_RUN;
        } else if (strcmp(arg, "--strict") == 0) {
#ifdef TACTICIAN_LANG_FRONTEND
            parser_set_strict(1);
            continue;
#else
            fputs("--strict is not supported yet by this frontend\n", stderr);
            return 2;
#endif
        } else if (strcmp(arg, "--tokens") == 0) {
            chosen = MODE_TOKENS;
        } else if (strcmp(arg, "--ast") == 0) {
            chosen = MODE_AST;
        } else if (strcmp(arg, "--symtab") == 0) {
            chosen = MODE_SYMTAB;
        } else if (strcmp(arg, "--semantic") == 0) {
            chosen = MODE_SEMANTIC;
        } else if (strcmp(arg, "--tac") == 0) {
            chosen = MODE_TAC;
        } else if (strcmp(arg, "--all") == 0) {
            chosen = MODE_ALL;
        } else if (arg[0] == '-' && arg[1] != '\0') {
            fprintf(stderr, "unknown option '%s'\n", arg);
            print_usage(stderr, argv[0]);
            return 2;
        } else {
            if (path != NULL) {
                fputs("only one source file may be given\n", stderr);
                return 2;
            }
            path = arg;
            continue;
        }
        if (mode_given && chosen != mode) {
            fputs("choose only one phase option\n", stderr);
            return 2;
        }
        mode = chosen;
        mode_given = 1;
    }

    if (path == NULL) {
        print_usage(stderr, argv[0]);
        return 2;
    }
    input = fopen(path, "rb");
    if (input == NULL) {
        perror(path);
        return 2;
    }
    status = run_mode(mode, input);
    fclose(input);
    return status;
}
