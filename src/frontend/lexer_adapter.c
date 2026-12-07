/*
 * Connects the shared Token stream (lexer_next) to a Bison parser.
 * This file is compiled once per language, against that language's
 * generated parser.tab.h, so yylval/yylloc refer to the right parser.
 */
#include "lexer_adapter.h"

#include "parser.tab.h"
#include "lexer.h"

#include <stdlib.h>
#include <string.h>

static Token adapter_token;
static int adapter_initialized = 0;
static int lexical_errors = 0;
static FILE *diagnostic_stream = NULL;
static char *current_lexeme = NULL;

static void remember_lexeme(const char *text)
{
    size_t length = text != NULL ? strlen(text) : 0;
    char *copy = token_copy_text(text != NULL ? text : "", length);
    free(current_lexeme);
    current_lexeme = copy;
}

void parser_lexer_adapter_reset(FILE *input, FILE *diagnostics)
{
    if (!adapter_initialized) {
        token_init(&adapter_token);
        adapter_initialized = 1;
    }
    token_clear(&adapter_token);
    free(current_lexeme);
    current_lexeme = NULL;
    lexical_errors = 0;
    diagnostic_stream = diagnostics != NULL ? diagnostics : stderr;
    lexer_set_input(input);
}

int parser_lexer_adapter_error_count(void)
{
    return lexical_errors;
}

const char *parser_lexer_adapter_current_lexeme(void)
{
    return current_lexeme;
}

int yylex(void)
{
    TokenKind kind;

    do {
        kind = lexer_next(&adapter_token);
        if (kind == TOKEN_ERROR) {
            ++lexical_errors;
            fprintf(diagnostic_stream, "%d:%d: lexical error: %s",
                    adapter_token.location.line, adapter_token.location.column,
                    adapter_token.message != NULL ? adapter_token.message : "invalid token");
            if (adapter_token.lexeme != NULL && adapter_token.lexeme[0] != '\0') {
                fprintf(diagnostic_stream, " near '%s'", adapter_token.lexeme);
            }
            fputc('\n', diagnostic_stream);
        }
    } while (kind == TOKEN_ERROR);

    remember_lexeme(adapter_token.lexeme);
    yylloc.first_line = adapter_token.location.line;
    yylloc.first_column = adapter_token.location.column;
    yylloc.last_line = adapter_token.location.line;
    yylloc.last_column = adapter_token.location.column;

    if (parser_token_has_text(kind)) {
        yylval.text = adapter_token.lexeme;
        adapter_token.lexeme = NULL;
    }
    switch (kind) {
    case TOKEN_INT_LITERAL:
        yylval.integer_value = adapter_token.integer_value;
        break;
    case TOKEN_FLOAT_LITERAL:
        yylval.float_value = adapter_token.float_value;
        break;
    default:
        break;
    }

    token_clear(&adapter_token);
    return parser_token_code(kind);
}
