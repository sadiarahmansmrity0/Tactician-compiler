#!/bin/sh
set -u

program=build/tactician-cpp.exe
out=build/cpp-test-output
mkdir -p "$out"

passed=0
failed=0

for kind in valid lexical syntax semantic; do
    dir=tests/cpp/$kind
    want=0
    [ "$kind" = valid ] || want=1
    for input in "$dir"/*.cpp; do
        [ -f "$input" ] || continue
        name=$(basename "$input" .cpp)
        options=
        case "$name" in strict_*) options=--strict ;; esac
        "$program" $options "$input" > "$out/$kind-$name.actual" 2>&1
        status=$?
        tr -d '\r' < "$out/$kind-$name.actual" > "$out/$kind-$name.n"
        tr -d '\r' < "$dir/$name.expected" > "$out/$kind-$name.e"
        if [ "$status" -eq "$want" ] && diff -u "$out/$kind-$name.e" "$out/$kind-$name.n"; then
            echo "PASS [cpp] $kind: $name"
            passed=$((passed + 1))
        else
            echo "FAIL [cpp] $kind: $name (exit $status)"
            failed=$((failed + 1))
        fi
    done
done

echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
