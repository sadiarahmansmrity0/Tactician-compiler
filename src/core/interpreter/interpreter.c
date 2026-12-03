#include "interpreter.h"

#include <limits.h>
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>

/* ---- values and variables ------------------------------------------------ */

typedef struct Value {
    AstType type;
    long long integer;
    double floating;
    int boolean;
} Value;

typedef struct Variable {
    const char *name;           /* points into the AST */
    AstType type;
    int has_value;
    Value value;
    int depth;                  /* block nesting depth of the declaration */
    struct Variable *next;      /* innermost first */
} Variable;

typedef struct Interpreter {
    FILE *output;
    FILE *diagnostics;
    Variable *variables;
    int depth;
    long steps;
    long step_limit;
    InterpreterStatus status;
} Interpreter;

static void runtime_error(Interpreter *run, SourceLocation location, const char *format, ...)
{
    va_list arguments;
    if (run->status != INTERPRETER_OK) return;
    run->status = INTERPRETER_RUNTIME_ERROR;
    fprintf(run->diagnostics, "Runtime error at line %d: ", location.line);
    va_start(arguments, format);
    vfprintf(run->diagnostics, format, arguments);
    va_end(arguments);
    fputc('\n', run->diagnostics);
}

static int count_step(Interpreter *run, SourceLocation location)
{
    if (++run->steps > run->step_limit) {
        runtime_error(run, location,
                      "stopped after %ld steps; the program probably loops forever.",
                      run->step_limit);
        return 0;
    }
    return 1;
}

static Value make_int(long long value)
{
    Value v;
    v.type = AST_TYPE_INT; v.integer = value; v.floating = 0.0; v.boolean = 0;
    return v;
}

static Value make_float(double value)
{
    Value v;
    v.type = AST_TYPE_FLOAT; v.integer = 0; v.floating = value; v.boolean = 0;
    return v;
}

static Value make_bool(int value)
{
    Value v;
    v.type = AST_TYPE_BOOL; v.integer = 0; v.floating = 0.0; v.boolean = value != 0;
    return v;
}

static double as_float(Value value)
{
    return value.type == AST_TYPE_FLOAT ? value.floating : (double)value.integer;
}

static Variable *find_variable(const Interpreter *run, const char *name)
{
    Variable *variable;
    for (variable = run->variables; variable != NULL; variable = variable->next) {
        if (strcmp(variable->name, name) == 0) return variable;
    }
    return NULL;
}

static int declare(Interpreter *run, AstType type, const char *name)
{
    Variable *variable = (Variable *)calloc(1, sizeof(*variable));
    if (variable == NULL) {
        run->status = INTERPRETER_OUT_OF_MEMORY;
        return 0;
    }
    variable->name = name;
    variable->type = type;
    variable->depth = run->depth;
    variable->next = run->variables;
    run->variables = variable;
    return 1;
}

static void leave_block(Interpreter *run)
{
    while (run->variables != NULL && run->variables->depth == run->depth) {
        Variable *variable = run->variables;
        run->variables = variable->next;
        free(variable);
    }
    --run->depth;
}

/* ---- printing ------------------------------------------------------------ */

static void print_value(Interpreter *run, Value value)
{
    char buffer[64];
    switch (value.type) {
    case AST_TYPE_INT:
        /* %lld is unreliable on older MinGW runtimes, so format the digits here. */
        {
            char reversed[32];
            size_t count = 0, length = 0;
            unsigned long long magnitude = value.integer < 0
                ? (unsigned long long)(-(value.integer + 1)) + 1ULL
                : (unsigned long long)value.integer;
            do {
                reversed[count++] = (char)('0' + (magnitude % 10ULL));
                magnitude /= 10ULL;
            } while (magnitude != 0ULL);
            if (value.integer < 0) buffer[length++] = '-';
            while (count > 0) buffer[length++] = reversed[--count];
            buffer[length] = '\0';
        }
        break;
    case AST_TYPE_FLOAT:
        /* Same style as the TAC: whole numbers keep ".0". */
        snprintf(buffer, sizeof(buffer), "%.15g", value.floating);
        if (strpbrk(buffer, ".eEnN") == NULL) strcat(buffer, ".0");
        break;
    case AST_TYPE_BOOL:
        strcpy(buffer, value.boolean ? "true" : "false");
        break;
    }
    fprintf(run->output, "%s\n", buffer);
}

/* ---- expressions --------------------------------------------------------- */

static int evaluate(Interpreter *run, const AstExpr *expression, Value *result);

static int checked_integer(Interpreter *run, AstBinaryOp op, long long left,
                           long long right, SourceLocation location, long long *result)
{
    switch (op) {
    case AST_OP_ADD:
        if ((right > 0 && left > LLONG_MAX - right) || (right < 0 && left < LLONG_MIN - right)) break;
        *result = left + right;
        return 1;
    case AST_OP_SUBTRACT:
        if ((right < 0 && left > LLONG_MAX + right) || (right > 0 && left < LLONG_MIN + right)) break;
        *result = left - right;
        return 1;
    case AST_OP_MULTIPLY:
        if (left != 0 && right != 0) {
            if (left == -1 && right == LLONG_MIN) break;
            if (right == -1 && left == LLONG_MIN) break;
            if (left > 0 ? (right > 0 ? left > LLONG_MAX / right : right < LLONG_MIN / left)
                         : (right > 0 ? left < LLONG_MIN / right : left != 0 && right < LLONG_MAX / left)) break;
        }
        *result = left * right;
        return 1;
    case AST_OP_DIVIDE:
    case AST_OP_MODULO:
        if (right == 0) {
            runtime_error(run, location, op == AST_OP_DIVIDE ? "division by zero." : "modulo by zero.");
            return 0;
        }
        if (left == LLONG_MIN && right == -1) break;
        *result = op == AST_OP_DIVIDE ? left / right : left % right;
        return 1;
    default:
        break;
    }
    runtime_error(run, location, "integer overflow in '%s'.", ast_binary_op_name(op));
    return 0;
}

static int evaluate_binary(Interpreter *run, const AstExpr *expression, Value *result)
{
    AstBinaryOp op = expression->value.binary.op;
    Value left;
    Value right;

    if (!evaluate(run, expression->value.binary.left, &left)) return 0;

    /* && and || evaluate the right operand only when it decides the result. */
    if (op == AST_OP_AND || op == AST_OP_OR) {
        if (op == AST_OP_AND && !left.boolean) { *result = make_bool(0); return 1; }
        if (op == AST_OP_OR && left.boolean) { *result = make_bool(1); return 1; }
        if (!evaluate(run, expression->value.binary.right, &right)) return 0;
        *result = make_bool(right.boolean);
        return 1;
    }

    if (!evaluate(run, expression->value.binary.right, &right)) return 0;

    if (op == AST_OP_EQUAL || op == AST_OP_NOT_EQUAL) {
        int equal;
        if (left.type == AST_TYPE_BOOL) equal = left.boolean == right.boolean;
        else if (left.type == AST_TYPE_INT && right.type == AST_TYPE_INT) equal = left.integer == right.integer;
        else equal = as_float(left) == as_float(right);
        *result = make_bool(op == AST_OP_EQUAL ? equal : !equal);
        return 1;
    }

    if (op == AST_OP_LESS || op == AST_OP_GREATER ||
        op == AST_OP_LESS_EQUAL || op == AST_OP_GREATER_EQUAL) {
        int outcome;
        if (left.type == AST_TYPE_INT && right.type == AST_TYPE_INT) {
            long long a = left.integer, b = right.integer;
            outcome = op == AST_OP_LESS ? a < b : op == AST_OP_GREATER ? a > b
                    : op == AST_OP_LESS_EQUAL ? a <= b : a >= b;
        } else {
            double a = as_float(left), b = as_float(right);
            outcome = op == AST_OP_LESS ? a < b : op == AST_OP_GREATER ? a > b
                    : op == AST_OP_LESS_EQUAL ? a <= b : a >= b;
        }
        *result = make_bool(outcome);
        return 1;
    }

    /* Arithmetic: int op int stays int; anything with a float is float. */
    if (left.type == AST_TYPE_INT && right.type == AST_TYPE_INT) {
        long long value;
        if (!checked_integer(run, op, left.integer, right.integer, expression->location, &value))
            return 0;
        *result = make_int(value);
        return 1;
    } else {
        double a = as_float(left), b = as_float(right);
        switch (op) {
        case AST_OP_ADD: *result = make_float(a + b); return 1;
        case AST_OP_SUBTRACT: *result = make_float(a - b); return 1;
        case AST_OP_MULTIPLY: *result = make_float(a * b); return 1;
        case AST_OP_DIVIDE:
            if (b == 0.0) {
                runtime_error(run, expression->location, "division by zero.");
                return 0;
            }
            *result = make_float(a / b);
            return 1;
        default:
            break;
        }
    }
    runtime_error(run, expression->location, "unsupported operator '%s'.", ast_binary_op_name(op));
    return 0;
}

static int evaluate(Interpreter *run, const AstExpr *expression, Value *result)
{
    Variable *variable;
    if (run->status != INTERPRETER_OK) return 0;
    switch (expression->kind) {
    case AST_EXPR_INTEGER:
        *result = make_int(expression->value.integer);
        return 1;
    case AST_EXPR_FLOAT:
        *result = make_float(expression->value.floating);
        return 1;
    case AST_EXPR_BOOLEAN:
        *result = make_bool(expression->value.boolean);
        return 1;
    case AST_EXPR_IDENTIFIER:
        variable = find_variable(run, expression->value.identifier);
        if (variable == NULL) {
            runtime_error(run, expression->location, "undeclared variable '%s'.",
                          expression->value.identifier);
            return 0;
        }
        if (!variable->has_value) {
            runtime_error(run, expression->location,
                          "variable '%s' is used before it has been given a value.",
                          variable->name);
            return 0;
        }
        *result = variable->value;
        return 1;
    case AST_EXPR_UNARY:
        if (!evaluate(run, expression->value.unary.operand, result)) return 0;
        *result = make_bool(!result->boolean);
        return 1;
    case AST_EXPR_BINARY:
        return evaluate_binary(run, expression, result);
    }
    runtime_error(run, expression->location, "unsupported expression.");
    return 0;
}

/* ---- statements ---------------------------------------------------------- */

static int execute(Interpreter *run, const AstStmt *statement);

static int execute_list(Interpreter *run, const AstStmtList *list)
{
    for (; list != NULL; list = list->next) {
        if (!execute(run, list->statement)) return 0;
    }
    return 1;
}

static int execute(Interpreter *run, const AstStmt *statement)
{
    Value value;
    Variable *variable;
    int success;

    if (run->status != INTERPRETER_OK) return 0;
    if (!count_step(run, statement->location)) return 0;

    switch (statement->kind) {
    case AST_STMT_DECLARATION:
        return declare(run, statement->value.declaration.type, statement->value.declaration.name);

    case AST_STMT_ASSIGNMENT:
        if (!evaluate(run, statement->value.assignment.value, &value)) return 0;
        variable = find_variable(run, statement->value.assignment.name);
        if (variable == NULL) {
            runtime_error(run, statement->location, "undeclared variable '%s'.",
                          statement->value.assignment.name);
            return 0;
        }
        if (variable->type == AST_TYPE_FLOAT && value.type == AST_TYPE_INT) {
            value = make_float((double)value.integer);   /* int widens to float */
        }
        variable->value = value;
        variable->has_value = 1;
        return 1;

    case AST_STMT_BLOCK:
        ++run->depth;
        success = execute_list(run, statement->value.block.statements);
        leave_block(run);
        return success;

    case AST_STMT_IF:
    case AST_STMT_IF_ELSE:
        if (!evaluate(run, statement->value.conditional.condition, &value)) return 0;
        if (value.boolean) return execute(run, statement->value.conditional.then_branch);
        if (statement->kind == AST_STMT_IF_ELSE)
            return execute(run, statement->value.conditional.else_branch);
        return 1;

    case AST_STMT_WHILE:
        for (;;) {
            if (!count_step(run, statement->location)) return 0;
            if (!evaluate(run, statement->value.loop.condition, &value)) return 0;
            if (!value.boolean) return 1;
            if (!execute(run, statement->value.loop.body)) return 0;
        }

    case AST_STMT_PRINT:
        if (!evaluate(run, statement->value.print.value, &value)) return 0;
        print_value(run, value);
        return 1;
    }
    runtime_error(run, statement->location, "unsupported statement.");
    return 0;
}

InterpreterStatus interpreter_run(const AstProgram *program, FILE *output,
                                  FILE *diagnostics, long step_limit)
{
    Interpreter run;
    if (program == NULL || output == NULL) return INTERPRETER_INVALID_ARGUMENT;
    run.output = output;
    run.diagnostics = diagnostics != NULL ? diagnostics : stderr;
    run.variables = NULL;
    run.depth = 0;
    run.steps = 0;
    run.step_limit = step_limit > 0 ? step_limit : INTERPRETER_DEFAULT_STEP_LIMIT;
    run.status = INTERPRETER_OK;

    execute_list(&run, program->statements);

    while (run.variables != NULL) {
        Variable *variable = run.variables;
        run.variables = variable->next;
        free(variable);
    }
    fflush(output);
    return run.status;
}
