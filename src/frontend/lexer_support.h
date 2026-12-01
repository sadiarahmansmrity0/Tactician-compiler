#ifndef TACTICIAN_LEXER_SUPPORT_H
#define TACTICIAN_LEXER_SUPPORT_H

#include "token.h"

/*
 * Shared helpers for the three Flex lexers (src/lang/<language>/lexer.l).
 * Each lexer only lists its own patterns; position tracking and token
 * construction live here so every language reports locations identically.
 */

/* Resets the line/column counters and the pending token. */
void lexsup_reset(void);

/* Called from YY_USER_ACTION for every match: records where it starts and
   advances the line/column counters past it. */
void lexsup_mark(const char *text, int length);

/* Builds the pending token. Returns the final kind, which is TOKEN_ERROR
   when a numeric literal is out of range. */
int lexsup_emit(TokenKind kind, const char *text, int length);

/* Builds an error token carrying message. Returns TOKEN_ERROR. */
int lexsup_error(const char *message, const char *text, int length);

/* Builds an "invalid character" error token. Returns TOKEN_ERROR. */
int lexsup_invalid_character(unsigned char character);

/* Remembers where a block comment starts, for the unterminated message. */
void lexsup_begin_comment(void);

/* Builds the "unterminated block comment" error. Returns TOKEN_ERROR. */
int lexsup_unterminated_comment(void);

/* Builds the end-of-file token. Returns TOKEN_EOF. */
int lexsup_eof(void);

/* Moves the pending token into token (which is cleared first). */
TokenKind lexsup_take(Token *token);

#endif
