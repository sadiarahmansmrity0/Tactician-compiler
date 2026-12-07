%option noyywrap nounput noinput nodefault never-interactive prefix="raw_"

%{
/*
 * Tactician Java-style lexer.
 *
 * Accepts the manual's plain Tactician tokens plus the Java-style layer:
 * `class`, `public`, `static`, `void`, `String`, `[ ]`, `boolean`
 * (a BOOL token), `double` (a FLOAT token) and System.out.println /
 * System.out.print (one PRINTLN token). Position tracking and token building are shared with the
 * other front ends in src/frontend/lexer_support.c.
 */
#include "lexer.h"
#include "lexer_support.h"

#define YY_USER_ACTION lexsup_mark(yytext, yyleng);
%}

%x BLOCK_COMMENT

DIGIT       [0-9]
LETTER      [A-Za-z_]
IDENTIFIER  {LETTER}[A-Za-z0-9_]*
INTEGER     {DIGIT}+
FLOATING    {DIGIT}+\.{DIGIT}+
JAVA_WS     [ \t\f\v\r\n]*

%%

"int"                   { return lexsup_emit(TOKEN_INT, yytext, yyleng); }
"float"                 { return lexsup_emit(TOKEN_FLOAT, yytext, yyleng); }
"bool"                  { return lexsup_emit(TOKEN_BOOL, yytext, yyleng); }
"if"                    { return lexsup_emit(TOKEN_IF, yytext, yyleng); }
"else"                  { return lexsup_emit(TOKEN_ELSE, yytext, yyleng); }
"while"                 { return lexsup_emit(TOKEN_WHILE, yytext, yyleng); }
"print"                 { return lexsup_emit(TOKEN_PRINT, yytext, yyleng); }
"true"                  { return lexsup_emit(TOKEN_TRUE, yytext, yyleng); }
"false"                 { return lexsup_emit(TOKEN_FALSE, yytext, yyleng); }

    /* Java-style layer */
"boolean"               { return lexsup_emit(TOKEN_BOOL, yytext, yyleng); }
"double"                { return lexsup_emit(TOKEN_FLOAT, yytext, yyleng); }
"class"                 { return lexsup_emit(TOKEN_CLASS, yytext, yyleng); }
"public"                { return lexsup_emit(TOKEN_PUBLIC, yytext, yyleng); }
"static"                { return lexsup_emit(TOKEN_STATIC, yytext, yyleng); }
"void"                  { return lexsup_emit(TOKEN_VOID, yytext, yyleng); }
"String"                { return lexsup_emit(TOKEN_STRING_TYPE, yytext, yyleng); }
"System"{JAVA_WS}"."{JAVA_WS}"out"{JAVA_WS}"."{JAVA_WS}"println"  { return lexsup_emit(TOKEN_PRINTLN, yytext, yyleng); }
"System"{JAVA_WS}"."{JAVA_WS}"out"{JAVA_WS}"."{JAVA_WS}"print"    { return lexsup_emit(TOKEN_PRINTLN, yytext, yyleng); }
"["                     { return lexsup_emit(TOKEN_LBRACKET, yytext, yyleng); }
"]"                     { return lexsup_emit(TOKEN_RBRACKET, yytext, yyleng); }

{FLOATING}              { return lexsup_emit(TOKEN_FLOAT_LITERAL, yytext, yyleng); }
{INTEGER}               { return lexsup_emit(TOKEN_INT_LITERAL, yytext, yyleng); }
{IDENTIFIER}            { return lexsup_emit(TOKEN_IDENTIFIER, yytext, yyleng); }

"=="                    { return lexsup_emit(TOKEN_EQ, yytext, yyleng); }
"!="                    { return lexsup_emit(TOKEN_NE, yytext, yyleng); }
"<="                    { return lexsup_emit(TOKEN_LE, yytext, yyleng); }
">="                    { return lexsup_emit(TOKEN_GE, yytext, yyleng); }
"&&"                    { return lexsup_emit(TOKEN_AND, yytext, yyleng); }
"||"                    { return lexsup_emit(TOKEN_OR, yytext, yyleng); }

"="                     { return lexsup_emit(TOKEN_ASSIGN, yytext, yyleng); }
"+"                     { return lexsup_emit(TOKEN_PLUS, yytext, yyleng); }
"-"                     { return lexsup_emit(TOKEN_MINUS, yytext, yyleng); }
"*"                     { return lexsup_emit(TOKEN_STAR, yytext, yyleng); }
"/"                     { return lexsup_emit(TOKEN_SLASH, yytext, yyleng); }
"%"                     { return lexsup_emit(TOKEN_PERCENT, yytext, yyleng); }
"<"                     { return lexsup_emit(TOKEN_LT, yytext, yyleng); }
">"                     { return lexsup_emit(TOKEN_GT, yytext, yyleng); }
"!"                     { return lexsup_emit(TOKEN_NOT, yytext, yyleng); }

"{"                     { return lexsup_emit(TOKEN_LBRACE, yytext, yyleng); }
"}"                     { return lexsup_emit(TOKEN_RBRACE, yytext, yyleng); }
"("                     { return lexsup_emit(TOKEN_LPAREN, yytext, yyleng); }
")"                     { return lexsup_emit(TOKEN_RPAREN, yytext, yyleng); }
";"                     { return lexsup_emit(TOKEN_SEMICOLON, yytext, yyleng); }

"//"[^\r\n]*            { /* Discard the comment; YY_USER_ACTION tracks its position. */ }
"/*"                    { lexsup_begin_comment(); BEGIN(BLOCK_COMMENT); }
<BLOCK_COMMENT>"*/"     { BEGIN(INITIAL); }
<BLOCK_COMMENT>\r\n     { /* Count Windows CRLF as one newline. */ }
<BLOCK_COMMENT>(.|\n)   { /* Discard comment contents; YY_USER_ACTION tracks newlines. */ }
<BLOCK_COMMENT><<EOF>>  { BEGIN(INITIAL); return lexsup_unterminated_comment(); }

[ \t\f\v\r\n]+          { /* Discard whitespace; YY_USER_ACTION tracks its position. */ }

{DIGIT}+[eE][+-]?{DIGIT}+ { return lexsup_error("scientific notation is not supported", yytext, yyleng); }

.                       { return lexsup_invalid_character((unsigned char)yytext[0]); }

<<EOF>>                 { return lexsup_eof(); }

%%

void lexer_set_input(FILE *input)
{
    lexsup_reset();
    BEGIN(INITIAL);
    raw_restart(input);
}

TokenKind lexer_next(Token *token)
{
    if (token == NULL) {
        return TOKEN_ERROR;
    }
    (void)raw_lex();
    return lexsup_take(token);
}
