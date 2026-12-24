#!/bin/bash
# test-sl4dump-args.sh: sl4dump's argument rules, tested on a build that stops once the arguments are parsed
# (-DSL4DUMP_ARGS_ONLY), so no image is read and no device is looked for: safe with a box attached.
# - An unknown argument, and an option without its file: a usage error (exit 2) that gives the usage.
# - No arguments, and each option with its file: parsed as given (exit 0).
# - --help (-h) and --version: printed on stdout, exit 0, whatever else is given.
# Prints PASS or FAIL for each case, then the summary; exit status 0 = every case passed.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
clang -fobjc-arc -O0 -Wall -Wextra -Wno-unused-parameter -Werror -DSL4DUMP_ARGS_ONLY -DSL4_VERSION=\"args-test\" -I"$ROOT/tools" -I"$ROOT/plugin" \
    -framework Foundation -framework CoreAudio -framework IOKit -framework IOUSBHost \
    "$ROOT/tools/sl4dump.m" "$ROOT/tools/SL4Passthrough.m" -o "$T/sl4dump" || { echo "FAIL: build"; exit 1; }

fails=0
# <want exit> <text the output must hold> <args...>
case_() {
    local want=$1 text=$2; shift 2
    local out rc
    out=$("$T/sl4dump" "$@" 2>&1); rc=$?
    if [ "$rc" = "$want" ] && printf '%s' "$out" | grep -qF -- "$text"; then
        echo "PASS  sl4dump $*  -> exit $rc"
    else
        echo "FAIL  sl4dump $*  -> exit $rc (want $want, with \"$text\"): $(printf '%s' "$out" | head -1)"
        fails=$((fails + 1))
    fi
}

# Usage errors.
case_ 2 "unknown argument"                  a.bin
case_ 2 "unknown argument"                  --imgae a.bin
case_ 2 "no file given after the option"    --image
case_ 2 "no file given after the option"    --save-table
case_ 2 "sl4dump [--image FILE]"            --bogus      # the usage is given
# --help and --version: answered at once.
case_ 0 "It only"                           --help
case_ 0 "Exit status:"                      -h
case_ 0 "sl4dump args-test"                 --version
case_ 0 "sl4dump args-test"                 --version --bogus a.bin
# Valid: parsed as given.
case_ 0 "image -; save-table -"
case_ 0 "image a.bin; save-table -"         --image a.bin
case_ 0 "image a.bin; save-table t.bin"     --save-table t.bin --image a.bin

if [ $fails = 0 ]; then echo "test-sl4dump-args: PASS"; else echo "test-sl4dump-args: FAIL ($fails)"; exit 1; fi
