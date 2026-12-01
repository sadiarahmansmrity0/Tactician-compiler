%option noyywrap nounput noinput nodefault never-interactive prefix="raw_"

%{
/*
 * Tactician C++-style lexer.
 *
 * Accepts the manual's plain Tactician tokens plus the C++-style layer:
 * #include <header> lines, `using namespace std;`, `return`, `cout`,
 * `endl` (also written std::cout / std::endl), the `<<` operator and
 * string literals. Position tracking and token building are shared with the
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
HSPACE      [ 	]*
HEADER      [A-Za-z0-9_./]+
STRING      \"([^"\\\r\n]|\\.)*\"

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

    /* C++-style layer */
"main"                  { return lexsup_emit(TOKEN_MAIN, yytext, yyleng); }
"return"                { return lexsup_emit(TOKEN_RETURN, yytext, yyleng); }
"using"                 { return lexsup_emit(TOKEN_USING, yytext, yyleng); }
"namespace"             { return lexsup_emit(TOKEN_NAMESPACE, yytext, yyleng); }
"std"                   { return lexsup_emit(TOKEN_STD, yytext, yyleng); }
"cout"                  { return lexsup_emit(TOKEN_COUT, yytext, yyleng); }
"endl"                  { return lexsup_emit(TOKEN_ENDL, yytext, yyleng); }
"std"{HSPACE}"::"{HSPACE}"cout"  { return lexsup_emit(TOKEN_COUT, yytext, yyleng); }
"std"{HSPACE}"::"{HSPACE}"endl"  { return lexsup_emit(TOKEN_ENDL, yytext, yyleng); }
"<<"                    { return lexsup_emit(TOKEN_SHIFT_LEFT, yytext, yyleng); }
"#"[ \t]*"include"[ \t]*"<"{HEADER}">"   { return lexsup_emit(TOKEN_INCLUDE, yytext, yyleng); }
"#"[ \t]*"include"[ \t]*\"{HEADER}\"     { return lexsup_emit(TOKEN_INCLUDE, yytext, yyleng); }
"#"[ \t]*"include"      { return lexsup_error("malformed #include directive; expected #include <header>", yytext, yyleng); }
"#"[A-Za-z]+[^\r\n]*   { return lexsup_error("unsupported preprocessor directive", yytext, yyleng); }
{STRING}                { return lexsup_emit(TOKEN_STRING_LITERAL, yytext, yyleng); }
\"([^"\\\r\n]|\\.)*     { return lexsup_error("unterminated string literal", yytext, yyleng); }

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
