#ifndef TACTICIAN_INTERPRETER_H
#define TACTICIAN_INTERPRETER_H

#include <stdio.h>
#include "../ast/ast.h"

/*
 * Runs a program and writes what its print statements print.
 *
 * The caller must pass a program that has passed semantic analysis. The
 * interpreter follows the same typing rules: integer division and modulo
 * truncate toward zero, int is widened to float when the other operand or the
 * assigned variable is float, and && / || short-circuit.
 *
 * Runtime errors (division by zero, reading a variable before it has a value,
 * integer overflow, exceeding the step limit) stop the program; the message
 * goes to diagnostics as "Runtime error at line N: ...".
 */

typedef enum InterpreterStatus {
    INTERPRETER_OK,
    INTERPRETER_RUNTIME_ERROR,
    INTERPRETER_OUT_OF_MEMORY,
    INTERPRETER_INVALID_ARGUMENT
} InterpreterStatus;

/* Statements and loop tests the interpreter executes before it stops a
   program as a probable infinite loop. */
#define INTERPRETER_DEFAULT_STEP_LIMIT 1000000L

InterpreterStatus interpreter_run(const AstProgram *program, FILE *output,
                                  FILE *diagnostics, long step_limit);

#endif
