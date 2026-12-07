#!/bin/sh
# Interpreter tests: --run and the shared execution programs.
#
#   1. tests/run/     programs run with --run: printed output, or a runtime
#                     error (files named error_*, exit status 3). Each program
#                     runs through the plain, C, C++ and Java frontends.
#   2. tests/shared/  the same program in plain, C, C++ and Java style; all of them
#                     must produce the one expected program output (name.output).
#
# Set UPDATE=1 to (re)write missing expected files instead of failing.
set -u

if [ "${OS:-}" = "Windows_NT" ]; then EXE=.exe; else EXE=; fi
BUILD=build
OUT=$BUILD/interp-test-output
mkdir -p "$OUT"

passed=0
failed=0

compiler() { echo "$BUILD/tactician$1$EXE"; }

# check NAME EXPECTED_FILE EXPECTED_STATUS ACTUAL_STATUS ACTUAL_FILE
check() {
    c_label=$1 expected=$2 want=$3 got=$4 actual=$5
    tr -d '\r' < "$actual" > "$actual.n"
    if [ ! -f "$expected" ] && [ "${UPDATE:-0}" = 1 ]; then
        cp "$actual.n" "$expected"
        echo "NEW  $c_label (wrote $expected)"
    fi
    if [ ! -f "$expected" ]; then
        echo "FAIL $c_label: missing $expected"
        failed=$((failed + 1))
        return
    fi
    tr -d '\r' < "$expected" > "$actual.e"
    if [ "$got" -ne "$want" ]; then
        echo "FAIL $c_label: expected exit $want, got $got"
        diff -u "$actual.e" "$actual.n" | head -20
        failed=$((failed + 1))
    elif diff -u "$actual.e" "$actual.n" > "$actual.diff"; then
        echo "PASS $c_label"
        passed=$((passed + 1))
    else
        echo "FAIL $c_label: output differs"
        head -30 "$actual.diff"
        failed=$((failed + 1))
    fi
}

# run LANG_SUFFIX OPTIONS INPUT ACTUAL; sets $status
run() {
    r_suffix=$1 r_options=$2 r_input=$3 r_actual=$4
    # shellcheck disable=SC2086
    "$(compiler "$r_suffix")" $r_options "$r_input" > "$r_actual" 2>&1
    status=$?
}

# ---- 1. running programs (--run) -------------------------------------------

echo "== running programs (--run)"
for input in tests/run/*.tac; do
    [ -f "$input" ] || continue
    name=$(basename "$input" .tac)
    want=0
    case "$name" in error_*) want=3 ;; esac
    for suffix in "" -c -cpp -java; do
        run "$suffix" --run "$input" "$OUT/run-$name-$suffix"
        check "[run] $name via tactician$suffix" "tests/run/$name.expected" "$want" "$status" "$OUT/run-$name-$suffix"
    done
done

# ---- 2. shared programs: identical output when run -------------------------

echo "== shared programs (identical output when run)"
for expected in tests/shared/*.output; do
    [ -f "$expected" ] || continue
    name=$(basename "$expected" .output)
    for suffix in "" -c -cpp -java; do
        case "$suffix" in
            "")   style=tac ;;
            -c)   style=c ;;
            -cpp) style=cpp ;;
            -java) style=java ;;
        esac
        run "$suffix" --run "tests/shared/$name.$style" "$OUT/shared-run-$name-$suffix"
        check "[shared] $name: $style style runs" "$expected" 0 "$status" "$OUT/shared-run-$name-$suffix"
    done
done

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
