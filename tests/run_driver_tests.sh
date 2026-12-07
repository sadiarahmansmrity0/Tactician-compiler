#!/bin/sh
set -u

program=build/tactician.exe
out=build/driver-test-output
mkdir -p "$out"

passed=0
failed=0

pass() {
    echo "PASS $1"
    passed=$((passed + 1))
}

fail() {
    echo "FAIL $1: $2"
    failed=$((failed + 1))
}

check_diff() {
    label=$1 expected=$2 actual=$3
    tr -d '\r' < "$actual" > "$actual.n"
    tr -d '\r' < "$expected" > "$actual.e"
    if diff -u "$actual.e" "$actual.n"; then
        pass "$label"
    else
        fail "$label" "output differs from $expected"
    fi
}

check_status() {
    label=$1 want=$2 got=$3
    if [ "$got" -eq "$want" ]; then
        pass "$label"
    else
        fail "$label" "expected exit $want, got $got"
    fi
}

# 1. --help, -h, --version
"$program" --help > "$out/help.out" 2> "$out/help.err"
status=$?
check_status "--help exit 0" 0 "$status"
if [ ! -s "$out/help.err" ] && grep -q "Tactician compiler 1.0" "$out/help.out"; then
    pass "--help stdout/stderr"
else
    fail "--help stdout/stderr" "unexpected output or non-empty stderr"
fi

"$program" -h > "$out/h.out" 2> "$out/h.err"
status=$?
check_status "-h exit 0" 0 "$status"

"$program" --version > "$out/version.out" 2> "$out/version.err"
status=$?
check_status "--version exit 0" 0 "$status"
if [ ! -s "$out/version.err" ] && grep -q "^Tactician compiler 1.0$" "$out/version.out"; then
    pass "--version output"
else
    fail "--version output" "unexpected version string"
fi

# 2. Usage / CLI error cases (exit 2, diagnostics on stderr, empty stdout)
run_usage_error() {
    label=$1
    pattern=$2
    shift 2
    "$program" "$@" > "$out/err.out" 2> "$out/err.err"
    status=$?
    check_status "$label exit 2" 2 "$status"
    if [ ! -s "$out/err.out" ] && grep -Fq -- "$pattern" "$out/err.err"; then
        pass "$label stderr diagnostic"
    else
        fail "$label stderr diagnostic" "missing '$pattern' on stderr or non-empty stdout"
    fi
}

run_usage_error "missing file" "usage:"
run_usage_error "nonexistent file" "tests/does_not_exist.tac" "tests/does_not_exist.tac"
run_usage_error "multiple files" "only one source file" tests/tac/valid/expressions.tac tests/tac/valid/nested.tac
run_usage_error "unknown option" "unknown option '--bogus'" --bogus tests/tac/valid/expressions.tac
run_usage_error "conflicting phases" "choose only one phase option" --tokens --tac tests/tac/valid/expressions.tac
run_usage_error "--strict rejected" "--strict is not supported" --strict tests/tac/valid/expressions.tac

# 3. Supported single phases + diagnostic stream separation
# --tokens (valid & lexical error)
"$program" --tokens tests/cases/all_tokens.tac > "$out/tokens_valid.out" 2> "$out/tokens_valid.err"
status=$?
check_status "--tokens valid exit 0" 0 "$status"
check_diff "--tokens valid output" tests/expected/all_tokens.expected "$out/tokens_valid.out"

"$program" --tokens tests/cases/invalid_characters.tac > "$out/tokens_err.out" 2> "$out/tokens_err.err"
status=$?
check_status "--tokens invalid exit 1" 1 "$status"
check_diff "--tokens invalid output" tests/expected/invalid_characters.expected "$out/tokens_err.out"

# --ast (valid & invalid -> diagnostics on stderr, stdout empty on error)
"$program" --ast tests/parser/valid/simple.tac > "$out/ast_valid.out" 2> "$out/ast_valid.err"
status=$?
check_status "--ast valid exit 0" 0 "$status"
check_diff "--ast valid output" tests/parser/expected/simple.expected "$out/ast_valid.out"

"$program" --ast tests/parser/invalid/missing_brace.tac > "$out/ast_err.out" 2> "$out/ast_err.err"
status=$?
check_status "--ast invalid exit 1" 1 "$status"
if [ ! -s "$out/ast_err.out" ] && [ -s "$out/ast_err.err" ]; then
    pass "--ast invalid writes diagnostics to stderr"
else
    fail "--ast invalid writes diagnostics to stderr" "expected empty stdout and non-empty stderr"
fi
check_diff "--ast invalid diagnostic" tests/parser/expected/missing_brace.expected "$out/ast_err.err"

# --symtab (valid & duplicate)
"$program" --symtab tests/symbol_table/nested_scopes.tac > "$out/symtab_valid.out" 2> "$out/symtab_valid.err"
status=$?
check_status "--symtab valid exit 0" 0 "$status"
check_diff "--symtab valid output" tests/symbol_table/expected/nested_scopes.expected "$out/symtab_valid.out"

"$program" --symtab tests/symbol_table/duplicates.tac > "$out/symtab_dup.out" 2> "$out/symtab_dup.err"
status=$?
check_status "--symtab duplicate exit 1" 1 "$status"
if grep -q "duplicate declaration" "$out/symtab_dup.err" && grep -q "Scope 0 (root)" "$out/symtab_dup.out"; then
    pass "--symtab duplicate streams"
else
    fail "--symtab duplicate streams" "expected duplicate diagnostics on stderr and table on stdout"
fi

# --semantic (valid & invalid)
"$program" --semantic tests/semantic/valid/basic.tac > "$out/sem_valid.out" 2> "$out/sem_valid.err"
status=$?
check_status "--semantic valid exit 0" 0 "$status"
check_diff "--semantic valid output" tests/semantic/expected/basic.expected "$out/sem_valid.out"

"$program" --semantic tests/semantic/invalid/boolean_arithmetic.tac > "$out/sem_err.out" 2> "$out/sem_err.err"
status=$?
check_status "--semantic invalid exit 1" 1 "$status"
if grep -q "Semantic error at line" "$out/sem_err.err" && grep -q "Semantic analysis failed:" "$out/sem_err.out"; then
    pass "--semantic invalid streams"
else
    fail "--semantic invalid streams" "expected error on stderr and verdict on stdout"
fi

# --tac and default mode
"$program" --tac tests/tac/valid/expressions.tac > "$out/tac_flag.out" 2> "$out/tac_flag.err"
status=$?
check_status "--tac valid exit 0" 0 "$status"
check_diff "--tac valid output" tests/tac/expected/expressions.expected "$out/tac_flag.out"

"$program" tests/tac/valid/expressions.tac > "$out/tac_default.out" 2> "$out/tac_default.err"
status=$?
check_status "default TAC valid exit 0" 0 "$status"
check_diff "default TAC valid output" tests/tac/expected/expressions.expected "$out/tac_default.out"

# Semantic error prevents TAC generation
"$program" tests/tac/invalid/assignment_type.tac > "$out/tac_sem_err.out" 2> "$out/tac_sem_err.err"
status=$?
check_status "semantic error prevents TAC exit 1" 1 "$status"
if [ ! -s "$out/tac_sem_err.out" ] && grep -q "Semantic error at line" "$out/tac_sem_err.err"; then
    pass "semantic error suppresses TAC stdout and reports on stderr"
else
    fail "semantic error suppresses TAC stdout and reports on stderr" "unexpected stdout or missing stderr error"
fi

# 4. --run executes the program; invalid programs are rejected before running
"$program" --run tests/run/arithmetic.tac > "$out/run_valid.out" 2> "$out/run_valid.err"
status=$?
check_status "--run valid exit 0" 0 "$status"
check_diff "--run valid output" tests/run/arithmetic.expected "$out/run_valid.out"

"$program" --run tests/run/error_division_by_zero.tac > "$out/run_err.out" 2>&1
status=$?
check_status "--run runtime error exit 3" 3 "$status"
check_diff "--run runtime error output" tests/run/error_division_by_zero.expected "$out/run_err.out"

"$program" --run tests/semantic/invalid/undeclared_identifier.tac > "$out/run_sem_err.out" 2> "$out/run_sem_err.err"
status=$?
check_status "--run semantic-invalid exit 1" 1 "$status"
if [ ! -s "$out/run_sem_err.out" ] && grep -q "Semantic error at line" "$out/run_sem_err.err"; then
    pass "--run semantic-invalid rejected before execution"
else
    fail "--run semantic-invalid rejected before execution" "program ran or missing semantic diagnostic"
fi

# 5. --all on valid, syntax-invalid, and semantic-invalid inputs
"$program" --all tests/tac/valid/comprehensive.tac > "$out/all_valid.out" 2> "$out/all_valid.err"
status=$?
check_status "--all valid exit 0" 0 "$status"
if [ ! -s "$out/all_valid.err" ] &&
   grep -q "^=== Tokens ===$" "$out/all_valid.out" &&
   grep -q "^=== AST ===$" "$out/all_valid.out" &&
   grep -q "^=== Symbol Table ===$" "$out/all_valid.out" &&
   grep -q "^=== Semantic Analysis ===$" "$out/all_valid.out" &&
   grep -q "^=== TAC ===$" "$out/all_valid.out" &&
   grep -q "^=== Output ===$" "$out/all_valid.out"; then
    pass "--all valid sections (includes Output)"
else
    fail "--all valid sections (includes Output)" "missing section or non-empty stderr"
fi

"$program" --all tests/parser/invalid/missing_brace.tac > "$out/all_syntax_err.out" 2> "$out/all_syntax_err.err"
status=$?
check_status "--all syntax-invalid exit 1" 1 "$status"
if grep -q "stopped: the program has lexical or syntax errors" "$out/all_syntax_err.out" &&
   ! grep -q "^=== TAC ===$" "$out/all_syntax_err.out"; then
    pass "--all syntax-invalid stops at AST"
else
    fail "--all syntax-invalid stops at AST" "did not stop after AST"
fi

"$program" --all tests/symbol_table/duplicates.tac > "$out/all_dup.out" 2> "$out/all_dup.err"
status=$?
check_status "--all duplicate-invalid exit 1" 1 "$status"
dup_count=$(grep -c "Duplicate declaration" "$out/all_dup.err" || true)
sym_dup_count=$(grep -c "duplicate declaration" "$out/all_dup.err" || true)
if [ "$dup_count" -ge 1 ] && [ "$sym_dup_count" -eq 0 ] &&
   grep -q "(not generated: the program has semantic errors)" "$out/all_dup.out"; then
    pass "--all suppresses duplicate symtab error and skips TAC"
else
    fail "--all suppresses duplicate symtab error and skips TAC" "dup_count=$dup_count sym_dup_count=$sym_dup_count"
fi

echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
