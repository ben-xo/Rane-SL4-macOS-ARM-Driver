#!/bin/bash
# test-changeover.sh: the SL 4 kit's optional DJ changeover (changeover_step, in its device block), on its own code with typed
# answers: the prompts in order, x skipping the rest, a "no" to the menu question, the records, and the log kept and stopped,
# also when the window is closed at a question.
# Then the unplugs that it and the move to USB A ask for, which the kit counts (UNPLUGS_ASKED, unplug_check).
# No box, no Serato, no log stream: a stand-in takes /usr/bin/log's place. Run by make kittest. Exit: 0 PASS, 1 not.
# `[ ... ]; ok $?` passes a test's status to ok() on purpose (SC2319).
# shellcheck disable=SC2319
set -u
HERE=$(cd "$(dirname "$0")" && pwd); KIT=$HERE/sl4kit.sh
fails=0
ok() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "FAIL  $2"; fails=$((fails + 1)); fi; }
T=$(mktemp -d "${TMPDIR:-/tmp}/sl4-changeover-test.XXXXXX") || exit 1
trap 'rm -rf "$T"' EXIT
# The stand-in stops on SIGTERM, as log stream does. It ignores a closed window (HUP), so that only the kit stops it.
# shellcheck disable=SC2016  # the stand-in's perl, written out as it is, not expanded here
printf '#!/bin/bash\nexec perl -e '"'"'$| = 1; $SIG{HUP} = "IGNORE"; print "stand-in log @ARGV\\npid $$\\n"; sleep 30'"'"' -- "$@"\n' > "$T/log"; chmod +x "$T/log"
fn() { sed -n "/^$1() {/,/^}/p" "$KIT"; }
# The kit wraps its prompts at 80 columns, which kittest.sh checks. Here each stays on one line, for the patterns below.
# shellcheck disable=SC2329  # called by the kit's functions, evaluated below
wrap80() { cat; }
# run <port> <answers, one a line>: the step's prompts and records, and whether the stand-in log was left running.
run() {
    ( eval "$(fn ask)"; eval "$(fn act)"; eval "$(fn co_ask)"; eval "$(fn co_said)"; eval "$(fn changeover_step)"; eval "$(fn stop_bg)"
      eval "$(fn wait_until)"
      # shellcheck disable=SC2329  # stand-ins for the kit's own, called by the functions evaluated above
      { responded() { :; }; left_out() { return 1; }; record() { echo "RECORD $1 $2 $3 | $4"; }; }
      # The kit sleeps before it stops the log: here, until the stand-in has started, as the answers take no time.
      # shellcheck disable=SC2329  # a stand-in for the kit's own, called by the functions evaluated above
      sleep() { for _ in $(seq 100); do [ ! -s "$T/changeover-log.txt" ] || break; command sleep 0.1; done; }
      # shellcheck disable=SC2329  # a stand-in for the kit's own, called by the functions evaluated above
      on_usb() { [ "${BACK:-y}" = y ]; }   # whether this Mac is back on the box
      # shellcheck disable=SC2034   # read by the kit's functions evaluated above
      UI_LANG=en WAIT_S=${WAIT:-5} PROMPTED=0 UNPLUGS_ASKED=0 BG='' OUT=$T CO_LOG=$T/log CFG_PORT=$1 DEV="SL 4"
      changeover_step < <(printf '%s\n' "${@:2}")
      [ -z "$BG" ] && echo "LOG STOPPED"; echo "UNPLUGS $UNPLUGS_ASKED" ) 2>&1
}
out=$(run B y y y y y y y "")
echo "$out" | grep -q '^>>> Connect the second Mac to USB A. ' && echo "$out" | grep -q 'plug this Mac back in, to USB B\.$'
ok $? "on USB B: the second Mac goes to USB A, and this one back to USB B"
[ "$(echo "$out" | grep -c '^RECORD DONE special.changeover\.')" = 6 ] && echo "$out" | grep -q '^RECORD DONE special.changeover PORT-04 | playing: yes; plugged: yes; opened: yes; menu: yes; both: yes; handover: yes; the driver'
ok $? "every answer is recorded, then the whole"
echo "$out" | grep -q '^LOG STOPPED' && grep -q 'stand-in log stream --level debug' "$T/changeover-log.txt"
ok $? "the log is kept while it runs, and stopped at its end"
echo "$out" | grep -q '(waits up to 5 s for the change; special.changeover.back)' && ! echo "$out" | grep -q "wasn't back"
ok $? "the last step waits for this Mac to be back on the box"
out=$(BACK=n WAIT=1 run B y y y y y y y)
echo "$out" | grep -q "^RECORD DONE special.changeover PORT-04 | .*; this Mac wasn't back on the SL 4 within 1 s; the driver's"
ok $? "  and says so if it isn't back in time"
echo "$out" | grep -q 'Choose "OFF (Changeover)" there.'
ok $? "the menu has it: choose it, then the second Mac"
out=$(run A y y y y n y y "")
echo "$out" | grep -q '^>>> On the second Mac, set Deck 2 to INT' && ! echo "$out" | grep -q 'Choose "OFF (Changeover)"'
ok $? "no OFF (Changeover) in the menu: straight to the second Mac"
out=$(run B y y x)
echo "$out" | grep -qx 'RECORD SKIP special.changeover PORT-04 | skipped at plugged: playing: yes' && echo "$out" | grep -q '^LOG STOPPED' && ! echo "$out" | grep -q 'Open Serato on the second Mac'
ok $? "x skips the rest, and the log stops"
out=$(run B y n)
echo "$out" | grep -qx "RECORD SKIP special.changeover PORT-04 | the first track didn't play: playing: no" && echo "$out" | grep -q '^LOG STOPPED'
ok $? "the first track not heard: said so, and the log stops"
out=$(run B y "")
echo "$out" | grep -qx 'RECORD SKIP special.changeover PORT-04 | no answer about the first track' && echo "$out" | grep -q '^LOG STOPPED'
ok $? "no answer about the first track: that, not that it didn't play"
rm -f "$T/changeover-log.txt"
out=$(run B n)
echo "$out" | grep -q '^RECORD SKIP special.changeover PORT-04 | not ready, or skipped' && [ ! -e "$T/changeover-log.txt" ] && ! echo "$out" | grep -q 'Open Serato on this Mac'
ok $? "not ready: nothing more is asked"
out=$(run "" y y y y y y y "")
echo "$out" | grep -q "Connect the second Mac to the SL 4's other USB socket." && echo "$out" | grep -q 'to the USB socket it was on\.$'
ok $? "the port not known: the sockets are named for what they are"
# The window closed while the step waits for an answer: the step in a terminal of its own (script), which is then killed, with
# the kit's own traps, stopped() and finish() as far as its stop_bg.
# shellcheck disable=SC2016  # the step's own lines, written out as they are, not expanded here
{
    echo 'responded() { :; }; left_out() { return 1; }; msg() { echo "$1"; }; record() { echo "$1 $2 | $4" >> "$OUT/closed.txt"; }; wrap80() { cat; }'
    for f in ask act co_ask co_said changeover_step stop_bg stopped; do fn $f; done
    sed -n '/^finish() {/,/^    stop_bg$/p' "$KIT"; echo '    echo finished >> "$OUT/closed.txt"; exit 0'; echo '}'
    grep -E "^trap '.*stopped " "$KIT"
    printf 'OUT=%q; CO_LOG=%q\n' "$T" "$T/log"
    echo "UI_LANG=en WAIT_S=60 PROMPTED=0 UNPLUGS_ASKED=0 BG='' CFG_PORT=B DEV='SL 4'; changeover_step"
} > "$T/step.sh"
rm -f "$T/changeover-log.txt"
# "y" for ready, and the first question then waits. Not a pipe: wait would wait for its sleep too.
script -q -F "$T/screen" /bin/bash "$T/step.sh" < <(sleep 1; echo y; exec sleep 25 2> /dev/null) > /dev/null 2>&1 &
term=$!
for _ in $(seq 40); do grep -q 'special\.changeover\.playing)' "$T/screen" 2>/dev/null && grep -q '^pid' "$T/changeover-log.txt" 2>/dev/null && break; sleep 0.5; done
logpid=$(sed -n 's/^pid //p' "$T/changeover-log.txt" 2>/dev/null)
[ -n "$logpid" ] && kill -0 "$logpid" 2>/dev/null; ok $? "the window closed: at the first question, the log was running"
kill -KILL "$term"; wait "$term" 2>/dev/null
for _ in $(seq 20); do grep -q '^finished' "$T/closed.txt" 2>/dev/null && break; sleep 0.5; done
grep -q "^SKIP kit.stopped | the window was closed before the run's end" "$T/closed.txt" 2>/dev/null && grep -q '^finished' "$T/closed.txt"
ok $? "the window closed: the kit ends as it does for Control-C"
[ -n "$logpid" ] && ! kill -0 "$logpid" 2>/dev/null; ok $? "  and the log is stopped"
unplugs() { sed -n 's/^UNPLUGS //p'; }
[ "$(run B y y y y y y y "" | unplugs)" = 1 ] && [ "$(run B y y y y y y "" "" | unplugs)" = 1 ]
ok $? "this Mac's cable unplugged for the handover: one unplug asked for, whatever the answer"
[ "$(run B n | unplugs)" = 0 ] && [ "$(run B y y y x | unplugs)" = 0 ] && [ "$(run B y y y y y x | unplugs)" = 0 ]
ok $? "  and none if the changeover is skipped before it"
# usb_a <port> <wait_until's status: 0 moved, 1 not in time, 2 skipped>: the special steps, with the changeover left out.
usb_a() {
    ( eval "$(fn device_special)"
      # shellcheck disable=SC2329  # stand-ins for the kit's own, called by the function evaluated above
      { left_out() { return 1; }; act() { :; }; wait_until() { return "$MOVED"; }; tone_step() { :; }; record() { :; }; changeover_step() { :; }; }
      # shellcheck disable=SC2034   # read by the kit's function evaluated above
      WAIT_S=5 NEW=1 NEEDS=1 UNPLUGS_ASKED=0 CFG_PORT=$1 MOVED=$2
      device_special; echo "UNPLUGS $UNPLUGS_ASKED" ) 2>&1
}
[ "$(usb_a B 0 | unplugs)" = 1 ] && [ "$(usb_a B 1 | unplugs)" = 1 ]
ok $? "the move to USB A: one unplug asked for"
[ "$(usb_a B 2 | unplugs)" = 0 ] && [ "$(usb_a A 0 | unplugs)" = 0 ]
ok $? "  and none if it is skipped, or the cable is there already"
[ $fails = 0 ] && echo "test-changeover: PASS" || echo "test-changeover: FAIL ($fails)"
[ $fails = 0 ]
