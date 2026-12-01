%{
/*
 * Tactician C-style parser.
 *
 * Accepts two program forms and builds the same AST for both:
 *   1. the manual's plain statement list (section 5), and
 *   2. a C-style wrapper:
 *        #include <stdio.h>
 *        int main() { ... return 0; }
 * printf("%d\n", x); builds the same Print node as `print x;`, so the
 * shared symbol table, semantic analyzer and TAC generator need no changes.
 */
#include "parser.h"
#include "lexer_adapter.h"

#include <stdarg.h>
#include <stdlib.h>
#include <string.h>

static AstProgram *parser_root = NULL;
static int syntax_errors = 0;
static FILE *parser_diagnostics = NULL;
static int strict_mode = 0;

/* Top-level bookkeeping for the wrapper checks. */
static AstStmtList *top_statements = NULL;   /* plain statements outside main */
static AstStmtList *main_body = NULL;        /* statements inside int main() */
static int main_count = 0;
static SourceLocation first_top_statement = {1, 1};
static SourceLocation second_main = {1, 1};
static int has_stdio = 0;
static int printf_used = 0;
static SourceLocation first_printf = {0, 0};

static void report_memory_error(void);
static void frontend_error(SourceLocation location, const char *format, ...);
static int count_format_conversions(const char *literal);
int yylex(void);
void yyerror(const char *message);
#define SOURCE_LOCATION(location) \
    ((SourceLocation){ (location).first_line, (location).first_column })
%}

%code requires {
#include "ast.h"
}

%locations
%error-verbose

%union {
    char *text;
    long long integer_value;
    double float_value;
    int boolean_value;
    AstType type;
    AstBinaryOp binary_op;
    AstUnaryOp unary_op;
    AstExpr *expression;
    AstStmt *statement;
    AstStmtList *statement_list;
}

%token T_INT "int"
%token T_FLOAT "float"
%token T_BOOL "bool"
%token T_IF "if"
%token T_ELSE "else"
%token T_WHILE "while"
%token T_PRINT "print"
%token T_TRUE "true"
%token T_FALSE "false"
%token <text> T_IDENTIFIER "identifier"
%token <integer_value> T_INT_LITERAL "integer literal"
%token <float_value> T_FLOAT_LITERAL "floating-point literal"
%token T_ASSIGN "="
%token T_PLUS "+"
%token T_MINUS "-"
%token T_STAR "*"
%token T_SLASH "/"
%token T_PERCENT "%"
%token T_LT "<"
%token T_GT ">"
%token T_LE "<="
%token T_GE ">="
%token T_EQ "=="
%token T_NE "!="
%token T_AND "&&"
%token T_OR "||"
%token T_NOT "!"
%token T_LBRACE "{"
%token T_RBRACE "}"
%token T_LPAREN "("
%token T_RPAREN ")"
%token T_SEMICOLON ";"
/* Naming token 0 makes Bison 2 and Bison 3 both report "end of file". */
%token T_END 0 "end of file"
%token T_RETURN "return"
%token T_MAIN "main"
%token T_VOID "void"
%token T_PRINTF "printf"
%token <text> T_INCLUDE "#include directive"
%token <text> T_STRING_LITERAL "string literal"
%token T_COMMA ","

%type <type> type
%type <statement_list> statement_list main_function
%type <statement> statement declaration assignment if_statement while_statement print_statement printf_statement block
%type <expression> expression logical_or logical_and equality relational additive multiplicative unary primary
%type <binary_op> binary_operator

%destructor { free($$); } <text>
%destructor { ast_expr_free($$); } <expression>
%destructor { ast_stmt_free($$); } <statement>
%destructor { ast_stmt_list_free($$); } <statement_list>

%%

program:
    preamble top_list
    {
        AstStmtList *statements = NULL;
        if (main_count > 1) {
            frontend_error(second_main, "a program may define only one main function");
        } else if (main_count == 1 && top_statements != NULL) {
            frontend_error(first_top_statement, "statements outside main() are not allowed once main() is defined");
        } else if (main_count == 0 && strict_mode && syntax_errors == 0) {
            frontend_error(first_top_statement, "--strict: a C program must define int main()");
        }
        if (printf_used && !has_stdio) {
            frontend_error(first_printf, "printf requires #include <stdio.h>");
        }
        if (main_count == 1) {
            statements = main_body;
            main_body = NULL;
        } else {
            statements = top_statements;
            top_statements = NULL;
        }
        parser_root = ast_program_new(statements, SOURCE_LOCATION(@$));
        if (parser_root == NULL) {
            ast_stmt_list_free(statements);
            report_memory_error();
            YYABORT;
        }
    }
;

preamble:
    /* No #include lines. */
  | preamble T_INCLUDE
    {
        if (strstr($2, "stdio.h") != NULL) has_stdio = 1;
        free($2);
    }
;

top_list:
    /* Empty programs are allowed. */
  | top_list statement
    {
        if ($2 != NULL) {
            AstStmtList *list;
            if (top_statements == NULL) first_top_statement = SOURCE_LOCATION(@2);
            list = ast_stmt_list_append(top_statements, $2);
            if (list == NULL) { ast_stmt_free($2); report_memory_error(); YYABORT; }
            top_statements = list;
        }
    }
  | top_list main_function
    {
        ++main_count;
        if (main_count == 2) second_main = SOURCE_LOCATION(@2);
        if (main_count == 1) {
            main_body = $2;
        } else {
            ast_stmt_list_free($2);
        }
    }
  | top_list error T_SEMICOLON
    {
        yyerrok;
    }
;

main_function:
    type T_MAIN T_LPAREN main_parameters T_RPAREN T_LBRACE statement_list main_return T_RBRACE
    {
        if ($1 != AST_TYPE_INT) {
            frontend_error(SOURCE_LOCATION(@1), "main must return int; found '%s main()'",
                           ast_type_name($1));
        }
        $$ = $7;
    }
;

main_parameters:
    /* int main() */
  | T_VOID
;

main_return:
    /* return is optional, as in C99 */
  | T_RETURN T_INT_LITERAL T_SEMICOLON
;

statement_list:
    /* Empty blocks are allowed. */
    {
        $$ = NULL;
    }
  | statement_list statement
    {
        if ($2 == NULL) {
            $$ = $1;
        } else {
            $$ = ast_stmt_list_append($1, $2);
            if ($$ == NULL) {
                ast_stmt_free($2);
                ast_stmt_list_free($1);
                report_memory_error();
                YYABORT;
            }
        }
    }
  | statement_list error T_SEMICOLON
    {
        $$ = $1;
        yyerrok;
    }
;

statement:
    declaration   { $$ = $1; }
  | assignment    { $$ = $1; }
  | if_statement  { $$ = $1; }
  | while_statement { $$ = $1; }
  | print_statement { $$ = $1; }
  | printf_statement { $$ = $1; }
  | block         { $$ = $1; }
;

declaration:
    type T_IDENTIFIER T_SEMICOLON
    {
        $$ = ast_stmt_declaration($1, $2, SOURCE_LOCATION(@$));
        if ($$ == NULL) { free($2); report_memory_error(); YYABORT; }
    }
;

type:
    T_INT   { $$ = AST_TYPE_INT; }
  | T_FLOAT { $$ = AST_TYPE_FLOAT; }
  | T_BOOL  { $$ = AST_TYPE_BOOL; }
;

assignment:
    T_IDENTIFIER T_ASSIGN expression T_SEMICOLON
    {
        $$ = ast_stmt_assignment($1, $3, SOURCE_LOCATION(@$));
        if ($$ == NULL) { free($1); ast_expr_free($3); report_memory_error(); YYABORT; }
    }
;

if_statement:
    T_IF T_LPAREN expression T_RPAREN block
    {
        $$ = ast_stmt_if($3, $5, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_expr_free($3); ast_stmt_free($5); report_memory_error(); YYABORT; }
    }
  | T_IF T_LPAREN expression T_RPAREN block T_ELSE block
    {
        $$ = ast_stmt_if_else($3, $5, $7, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_expr_free($3); ast_stmt_free($5); ast_stmt_free($7); report_memory_error(); YYABORT; }
    }
;

while_statement:
    T_WHILE T_LPAREN expression T_RPAREN block
    {
        $$ = ast_stmt_while($3, $5, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_expr_free($3); ast_stmt_free($5); report_memory_error(); YYABORT; }
    }
;

print_statement:
    T_PRINT expression T_SEMICOLON
    {
        $$ = ast_stmt_print($2, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_expr_free($2); report_memory_error(); YYABORT; }
    }
;

printf_statement:
    T_PRINTF T_LPAREN T_STRING_LITERAL T_COMMA expression T_RPAREN T_SEMICOLON
    {
        if (!printf_used) { printf_used = 1; first_printf = SOURCE_LOCATION(@1); }
        if (count_format_conversions($3) != 1) {
            frontend_error(SOURCE_LOCATION(@3),
                           "printf format %s must contain exactly one conversion such as %%d or %%f", $3);
        }
        free($3);
        $$ = ast_stmt_print($5, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_expr_free($5); report_memory_error(); YYABORT; }
    }
;

block:
    T_LBRACE statement_list T_RBRACE
    {
        $$ = ast_stmt_block($2, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_stmt_list_free($2); report_memory_error(); YYABORT; }
    }
  | T_LBRACE statement_list error T_RBRACE
    {
        $$ = ast_stmt_block($2, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_stmt_list_free($2); report_memory_error(); YYABORT; }
        yyerrok;
    }
;

expression:
    logical_or { $$ = $1; }
;

logical_or:
    logical_or T_OR logical_and
    {
        $$ = ast_expr_binary(AST_OP_OR, $1, $3, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_expr_free($1); ast_expr_free($3); report_memory_error(); YYABORT; }
    }
  | logical_and { $$ = $1; }
;

logical_and:
    logical_and T_AND equality
    {
        $$ = ast_expr_binary(AST_OP_AND, $1, $3, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_expr_free($1); ast_expr_free($3); report_memory_error(); YYABORT; }
    }
  | equality { $$ = $1; }
;

equality:
    relational { $$ = $1; }
  | relational T_EQ relational
    {
        $$ = ast_expr_binary(AST_OP_EQUAL, $1, $3, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_expr_free($1); ast_expr_free($3); report_memory_error(); YYABORT; }
    }
  | relational T_NE relational
    {
        $$ = ast_expr_binary(AST_OP_NOT_EQUAL, $1, $3, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_expr_free($1); ast_expr_free($3); report_memory_error(); YYABORT; }
    }
;

relational:
    additive { $$ = $1; }
  | additive T_LT additive
    { $$ = ast_expr_binary(AST_OP_LESS, $1, $3, SOURCE_LOCATION(@$)); if ($$ == NULL) { ast_expr_free($1); ast_expr_free($3); report_memory_error(); YYABORT; } }
  | additive T_GT additive
    { $$ = ast_expr_binary(AST_OP_GREATER, $1, $3, SOURCE_LOCATION(@$)); if ($$ == NULL) { ast_expr_free($1); ast_expr_free($3); report_memory_error(); YYABORT; } }
  | additive T_LE additive
    { $$ = ast_expr_binary(AST_OP_LESS_EQUAL, $1, $3, SOURCE_LOCATION(@$)); if ($$ == NULL) { ast_expr_free($1); ast_expr_free($3); report_memory_error(); YYABORT; } }
  | additive T_GE additive
    { $$ = ast_expr_binary(AST_OP_GREATER_EQUAL, $1, $3, SOURCE_LOCATION(@$)); if ($$ == NULL) { ast_expr_free($1); ast_expr_free($3); report_memory_error(); YYABORT; } }
;

additive:
    additive binary_operator multiplicative
    {
        $$ = ast_expr_binary($2, $1, $3, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_expr_free($1); ast_expr_free($3); report_memory_error(); YYABORT; }
    }
  | multiplicative { $$ = $1; }
;

binary_operator:
    T_PLUS    { $$ = AST_OP_ADD; }
  | T_MINUS   { $$ = AST_OP_SUBTRACT; }
;

multiplicative:
    multiplicative T_STAR unary
    { $$ = ast_expr_binary(AST_OP_MULTIPLY, $1, $3, SOURCE_LOCATION(@$)); if ($$ == NULL) { ast_expr_free($1); ast_expr_free($3); report_memory_error(); YYABORT; } }
  | multiplicative T_SLASH unary
    { $$ = ast_expr_binary(AST_OP_DIVIDE, $1, $3, SOURCE_LOCATION(@$)); if ($$ == NULL) { ast_expr_free($1); ast_expr_free($3); report_memory_error(); YYABORT; } }
  | multiplicative T_PERCENT unary
    { $$ = ast_expr_binary(AST_OP_MODULO, $1, $3, SOURCE_LOCATION(@$)); if ($$ == NULL) { ast_expr_free($1); ast_expr_free($3); report_memory_error(); YYABORT; } }
  | unary { $$ = $1; }
;

unary:
    T_NOT unary
    {
        $$ = ast_expr_unary(AST_OP_NOT, $2, SOURCE_LOCATION(@$));
        if ($$ == NULL) { ast_expr_free($2); report_memory_error(); YYABORT; }
    }
  | primary { $$ = $1; }
;

primary:
    T_IDENTIFIER
    {
        $$ = ast_expr_identifier($1, SOURCE_LOCATION(@$));
        if ($$ == NULL) { free($1); report_memory_error(); YYABORT; }
    }
  | T_INT_LITERAL
    {
        $$ = ast_expr_integer($1, SOURCE_LOCATION(@$));
        if ($$ == NULL) { report_memory_error(); YYABORT; }
    }
  | T_FLOAT_LITERAL
    {
        $$ = ast_expr_float($1, SOURCE_LOCATION(@$));
        if ($$ == NULL) { report_memory_error(); YYABORT; }
    }
  | T_TRUE
    {
        $$ = ast_expr_boolean(1, SOURCE_LOCATION(@$));
        if ($$ == NULL) { report_memory_error(); YYABORT; }
    }
  | T_FALSE
    {
        $$ = ast_expr_boolean(0, SOURCE_LOCATION(@$));
        if ($$ == NULL) { report_memory_error(); YYABORT; }
    }
  | T_LPAREN expression T_RPAREN { $$ = $2; }
;

%%

/* Counts printf conversions (%d, %i, %f, %lf, %g, %e); %% is a literal percent. */
static int count_format_conversions(const char *literal)
{
    int count = 0;
    const char *cursor = literal;
    while (*cursor != '\0') {
        if (cursor[0] == '%') {
            if (cursor[1] == '%') { cursor += 2; continue; }
            ++cursor;
            if (*cursor == 'l') ++cursor;
            if (*cursor == 'd' || *cursor == 'i' || *cursor == 'f' ||
                *cursor == 'g' || *cursor == 'e') {
                ++count;
            } else {
                return -1;
            }
        }
        if (*cursor != '\0') ++cursor;
    }
    return count;
}

static void report_memory_error(void)
{
    if (parser_diagnostics != NULL)
        fputs("out of memory while constructing the syntax tree\n", parser_diagnostics);
    ++syntax_errors;
}

static void frontend_error(SourceLocation location, const char *format, ...)
{
    va_list arguments;
    ++syntax_errors;
    if (parser_diagnostics == NULL) parser_diagnostics = stderr;
    fprintf(parser_diagnostics, "%d:%d: ", location.line, location.column);
    va_start(arguments, format);
    vfprintf(parser_diagnostics, format, arguments);
    va_end(arguments);
    fputc('\n', parser_diagnostics);
}

void yyerror(const char *message)
{
    const char *lexeme = parser_lexer_adapter_current_lexeme();
    ++syntax_errors;
    if (parser_diagnostics == NULL) parser_diagnostics = stderr;
    fprintf(parser_diagnostics, "%d:%d", yylloc.first_line,
            yylloc.first_column);
    if (lexeme != NULL && lexeme[0] != '\0')
        fprintf(parser_diagnostics, " near '%s'", lexeme);
    else
        fputs(" at end of file", parser_diagnostics);
    fprintf(parser_diagnostics, ": %s\n", message);
}

const char *parser_language_name(void)
{
    return "C";
}

void parser_set_strict(int enabled)
{
    strict_mode = enabled;
}

int parser_token_code(TokenKind kind)
{
    switch (kind) {
    case TOKEN_EOF: return 0;
    case TOKEN_INT: return T_INT;
    case TOKEN_FLOAT: return T_FLOAT;
    case TOKEN_BOOL: return T_BOOL;
    case TOKEN_IF: return T_IF;
    case TOKEN_ELSE: return T_ELSE;
    case TOKEN_WHILE: return T_WHILE;
    case TOKEN_PRINT: return T_PRINT;
    case TOKEN_TRUE: return T_TRUE;
    case TOKEN_FALSE: return T_FALSE;
    case TOKEN_IDENTIFIER: return T_IDENTIFIER;
    case TOKEN_INT_LITERAL: return T_INT_LITERAL;
    case TOKEN_FLOAT_LITERAL: return T_FLOAT_LITERAL;
    case TOKEN_ASSIGN: return T_ASSIGN;
    case TOKEN_PLUS: return T_PLUS;
    case TOKEN_MINUS: return T_MINUS;
    case TOKEN_STAR: return T_STAR;
    case TOKEN_SLASH: return T_SLASH;
    case TOKEN_PERCENT: return T_PERCENT;
    case TOKEN_LT: return T_LT;
    case TOKEN_GT: return T_GT;
    case TOKEN_LE: return T_LE;
    case TOKEN_GE: return T_GE;
    case TOKEN_EQ: return T_EQ;
    case TOKEN_NE: return T_NE;
    case TOKEN_AND: return T_AND;
    case TOKEN_OR: return T_OR;
    case TOKEN_NOT: return T_NOT;
    case TOKEN_LBRACE: return T_LBRACE;
    case TOKEN_RBRACE: return T_RBRACE;
    case TOKEN_LPAREN: return T_LPAREN;
    case TOKEN_RPAREN: return T_RPAREN;
    case TOKEN_SEMICOLON: return T_SEMICOLON;
    case TOKEN_RETURN: return T_RETURN;
    case TOKEN_MAIN: return T_MAIN;
    case TOKEN_VOID: return T_VOID;
    case TOKEN_PRINTF: return T_PRINTF;
    case TOKEN_INCLUDE: return T_INCLUDE;
    case TOKEN_STRING_LITERAL: return T_STRING_LITERAL;
    case TOKEN_COMMA: return T_COMMA;
    default: return PARSER_UNKNOWN_TOKEN;
    }
}

int parser_token_has_text(TokenKind kind)
{
    return kind == TOKEN_IDENTIFIER || kind == TOKEN_INCLUDE ||
           kind == TOKEN_STRING_LITERAL;
}

int parser_parse(FILE *input, AstProgram **result, FILE *diagnostics)
{
    int status;
    if (result == NULL || input == NULL) return 1;
    *result = NULL;
    parser_root = NULL;
    syntax_errors = 0;
    ast_stmt_list_free(top_statements);
    ast_stmt_list_free(main_body);
    top_statements = NULL;
    main_body = NULL;
    main_count = 0;
    first_top_statement.line = 1;
    first_top_statement.column = 1;
    has_stdio = 0;
    printf_used = 0;
    parser_diagnostics = diagnostics != NULL ? diagnostics : stderr;
    parser_lexer_adapter_reset(input, parser_diagnostics);

    status = yyparse();
    ast_stmt_list_free(top_statements);
    ast_stmt_list_free(main_body);
    top_statements = NULL;
    main_body = NULL;
    if (status != 0 || syntax_errors != 0 ||
        parser_lexer_adapter_error_count() != 0 || parser_root == NULL) {
        ast_program_free(parser_root);
        parser_root = NULL;
        return 1;
    }
    *result = parser_root;
    parser_root = NULL;
    return 0;
}
