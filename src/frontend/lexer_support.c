#include "lexer_support.h"

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static Token pending_token;
static int pending_initialized = 0;
static int current_line = 1;
static int current_column = 1;
static SourceLocation match_location = {1, 1};
static SourceLocation comment_location = {1, 1};

static void ensure_initialized(void)
{
    if (!pending_initialized) {
        token_init(&pending_token);
        pending_initialized = 1;
    }
}

static void set_message(const char *message)
{
    free(pending_token.message);
    pending_token.message = token_copy_text(message, strlen(message));
}

void lexsup_reset(void)
{
    ensure_initialized();
    token_clear(&pending_token);
    current_line = 1;
    current_column = 1;
    match_location.line = 1;
    match_location.column = 1;
    comment_location.line = 1;
    comment_location.column = 1;
}

void lexsup_mark(const char *text, int length)
{
    int i;
    match_location.line = current_line;
    match_location.column = current_column;

    for (i = 0; i < length; ++i) {
        if (text[i] == '\r') {
            if (i + 1 < length && text[i + 1] == '\n') {
                ++i;
            }
            ++current_line;
            current_column = 1;
        } else if (text[i] == '\n') {
            ++current_line;
            current_column = 1;
        } else {
            ++current_column;
        }
    }
}

int lexsup_emit(TokenKind kind, const char *text, int length)
{
    char *end;
    ensure_initialized();
    token_clear(&pending_token);
    pending_token.kind = kind;
    if (kind == TOKEN_EOF) {
        pending_token.location.line = current_line;
        pending_token.location.column = current_column;
    } else {
        pending_token.location = match_location;
    }
    pending_token.lexeme = token_copy_text(text, (size_t)length);
    if (pending_token.lexeme == NULL) {
        pending_token.kind = TOKEN_ERROR;
        set_message("out of memory while storing token");
        return TOKEN_ERROR;
    }

    if (kind == TOKEN_INT_LITERAL) {
        errno = 0;
        pending_token.integer_value = strtoll(pending_token.lexeme, &end, 10);
        if (errno == ERANGE || *end != '\0') {
            pending_token.kind = TOKEN_ERROR;
            set_message("integer literal is outside the supported range");
        }
    } else if (kind == TOKEN_FLOAT_LITERAL) {
        errno = 0;
        pending_token.float_value = strtod(pending_token.lexeme, &end);
        if (errno == ERANGE || *end != '\0') {
            pending_token.kind = TOKEN_ERROR;
            set_message("floating-point literal is outside the supported range");
        }
    }
    return pending_token.kind;
}

int lexsup_error(const char *message, const char *text, int length)
{
    lexsup_emit(TOKEN_ERROR, text, length);
    if (pending_token.kind == TOKEN_ERROR) {
        set_message(message);
    }
    return TOKEN_ERROR;
}

int lexsup_invalid_character(unsigned char character)
{
    char message[96];
    if (character >= 32 && character <= 126) {
        snprintf(message, sizeof(message), "invalid character '%c'", character);
    } else {
        snprintf(message, sizeof(message), "invalid character byte 0x%02X", character);
    }
    return lexsup_error(message, (const char *)&character, 1);
}

void lexsup_begin_comment(void)
{
    comment_location = match_location;
}

int lexsup_unterminated_comment(void)
{
    char message[128];
    snprintf(message, sizeof(message),
             "unterminated block comment starting at line %d, column %d",
             comment_location.line, comment_location.column);
    lexsup_error(message, "", 0);
    pending_token.location = comment_location;
    return TOKEN_ERROR;
}

int lexsup_eof(void)
{
    return lexsup_emit(TOKEN_EOF, "", 0);
}

TokenKind lexsup_take(Token *token)
{
    TokenKind kind;
    ensure_initialized();
    token_clear(token);
    kind = pending_token.kind;
    *token = pending_token;
    token_init(&pending_token);
    return kind;
}
