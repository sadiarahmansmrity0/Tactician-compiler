#ifndef TACTICIAN_LEXER_ADAPTER_H
#define TACTICIAN_LEXER_ADAPTER_H

#include <stdio.h>
#include "token.h"

/* Returned by parser_token_code for a token the language does not use;
   Bison reports it as an unexpected token. */
#define PARSER_UNKNOWN_TOKEN 99999

void parser_lexer_adapter_reset(FILE *input, FILE *diagnostics);
int parser_lexer_adapter_error_count(void);
const char *parser_lexer_adapter_current_lexeme(void);

/* Implemented by each language's parser.y: maps a shared token kind to that
   parser's Bison token code. */
int parser_token_code(TokenKind kind);

/* Implemented by each language's parser.y: nonzero when the parser expects
   the token's text in yylval.text (it then owns and frees the string). */
int parser_token_has_text(TokenKind kind);

#endif
