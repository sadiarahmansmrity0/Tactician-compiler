#!/bin/sh
set -u

program=build/tactician-java.exe
out=build/java-test-output
mkdir -p "$out"

passed=0
failed=0

for kind in valid lexical syntax semantic; do
    dir=tests/java/$kind
    want=0
    [ "$kind" = valid ] || want=1
    for input in "$dir"/*.java; do
        [ -f "$input" ] || continue
        name=$(basename "$input" .java)
        options=
        case "$name" in strict_*) options=--strict ;; esac
        # shellcheck disable=SC2086
        "$program" $options "$input" > "$out/$kind-$name.actual" 2>&1
        status=$?
        tr -d '\r' < "$out/$kind-$name.actual" > "$out/$kind-$name.n"
        tr -d '\r' < "$dir/$name.expected" > "$out/$kind-$name.e"
        if [ "$status" -eq "$want" ] && diff -u "$out/$kind-$name.e" "$out/$kind-$name.n"; then
            echo "PASS [java] $kind: $name"
            passed=$((passed + 1))
        else
            echo "FAIL [java] $kind: $name (exit $status)"
            failed=$((failed + 1))
        fi
    done
done

echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
