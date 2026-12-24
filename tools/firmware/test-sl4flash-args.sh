#!/bin/bash
# test-sl4flash-args.sh: sl4flash's argument rules, tested on a build that stops once the arguments are
# parsed (-DARMFLASH_ARGS_ONLY), so no image is read and no device is looked for: safe with a box attached.
# - No action, two actions, --force with anything but --update, --yes with --check or --backup-only, an
#   unknown model, an IMAGE argument (--check IMAGE isn't offered for the SL 4), and unknown arguments: a
#   usage error (exit 2) that names the actions, before anything else.
# - Each valid action, with its options: parsed as given (exit 0).
# - --help (-h) and --version: printed on stdout, exit 0, whatever else is given.
# Prints PASS or FAIL for each case, then the summary; exit status 0 = every case passed.
set -u
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
clang -fobjc-arc -O0 -Wall -Wextra -Wno-unused-parameter -Werror -DARMFLASH_ARGS_ONLY -DSL4_VERSION=\"args-test\" -I"$ROOT/tools" -I"$ROOT/plugin" \
    -framework Foundation -framework CoreAudio -framework IOKit -framework IOUSBHost \
    "$ROOT/tools/firmware/sl4flash.m" "$ROOT/tools/SL4Passthrough.m" -o "$T/sl4flash" || { echo "FAIL: build"; exit 1; }

fails=0
# <want exit> <text the output must hold> <args...>
case_() {
    local want=$1 text=$2; shift 2
    local out rc
    out=$("$T/sl4flash" "$@" 2>&1); rc=$?
    if [ "$rc" = "$want" ] && printf '%s' "$out" | grep -qF -- "$text"; then
        echo "PASS  sl4flash $*  -> exit $rc"
    else
        echo "FAIL  sl4flash $*  -> exit $rc (want $want, with \"$text\"): $(printf '%s' "$out" | head -1)"
        fails=$((fails + 1))
    fi
}

# Usage errors: each names the actions and exits 2.
case_ 2 "no action given"                 # no arguments at all
case_ 2 "no action given"        --force
case_ 2 "no action given"        --yes
case_ 2 "no action given"        --firmware /nonexistent --wait 5
case_ 2 "more than one action"   --check --update
case_ 2 "more than one action"   --update --leave-updater
case_ 2 "more than one action"   --leave-updater --check
case_ 2 "more than one action"   --dry-run --check
case_ 2 "more than one action"   --backup-only --update
case_ 2 "--force goes with --update only"                 --check --force
case_ 2 "--force goes with --update only"                 --backup-only --force
case_ 2 "--force goes with --update only"                 --leave-updater --force
case_ 2 "--yes goes with --update or --leave-updater"     --dry-run --yes
case_ 2 "--yes goes with --update or --leave-updater"     --backup-only --yes
case_ 2 "unknown model"          --update --model sixty-two
case_ 2 "unknown argument"       --check some.bin
case_ 2 "unknown argument"       --upgrade
case_ 2 "--update | --check | --backup-only | --leave-updater"   # the usage names the four actions
# --help and --version: answered at once, before the other arguments are judged.
case_ 0 "write the Rane SL 4's firmware"         --help
case_ 0 "Exit status:"                           -h
case_ 0 "--update | --check | --backup-only | --leave-updater"   --help --update --check
case_ 0 "sl4flash args-test"                     --version
case_ 0 "sl4flash args-test"                     --version --upgrade
# Valid: parsed as given.
case_ 0 "action update; force 0; yes 0"          --update
case_ 0 "action update; force 1; yes 1"          --update --force --yes
case_ 0 "action check; force 0; yes 0"           --check
case_ 0 "action check"                           --dry-run
case_ 0 "action backup-only; force 0; yes 0"     --backup-only
case_ 0 "action leave-updater; force 0; yes 1"   --leave-updater --yes
case_ 0 "model -; firmware /x; wait 5"           --update --firmware /x --wait 5
case_ 0 "model sl4; firmware -; wait 0"          --check --model sl4

if [ $fails = 0 ]; then echo "test-sl4flash-args: PASS"; else echo "test-sl4flash-args: FAIL ($fails)"; exit 1; fi
