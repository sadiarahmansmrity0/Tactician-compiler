#ifndef TACTICIAN_PARSER_H
#define TACTICIAN_PARSER_H

#include <stdio.h>
#include "../core/ast/ast.h"

/*
 * Every front end (src/lang/<language>/parser.y) implements this interface,
 * so the shared driver (src/main.c) and the unit tests work with any of them.
 */

/* Returns zero only when parsing succeeds without lexical or syntax errors. */
int parser_parse(FILE *input, AstProgram **result, FILE *diagnostics);

/* When enabled, the language's wrapper (main function or class) is required
   and the manual's plain statement-list form is rejected. */
void parser_set_strict(int enabled);

/* "C", "C++" or "Java". */
const char *parser_language_name(void);

#endif
