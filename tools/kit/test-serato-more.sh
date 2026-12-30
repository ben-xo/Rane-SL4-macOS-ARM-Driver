#!/bin/bash
# test-serato-more.sh: the SL 4 kit's SAMPLE RATE question in its Serato step (serato_more, in its device block), on its own code
# with typed answers: no answer, or one the kit can't read, is recorded as "no answer", and only a "no" as no track playing.
# With no answer to any question, the Serato step is a SKIP. No box, no Serato. Run by make kittest. Exit: 0 PASS, 1 not.
# `[ ... ]; ok $?` passes a test's status to ok() on purpose (SC2319).
# shellcheck disable=SC2319
set -u
HERE=$(cd "$(dirname "$0")" && pwd); KIT=$HERE/sl4kit.sh
fails=0
ok() { if [ "$1" = 0 ]; then echo "PASS  $2"; else echo "FAIL  $2"; fails=$((fails + 1)); fi; }
fn() { sed -n "/^$1() {/,/^}/p" "$KIT"; }
# more <the loopback cable is in: yes or no> <what is typed>: what the step adds to the Serato record. The switch never moves.
more() {
    ( eval "$(fn ask)"; eval "$(fn serato_more)"
      # shellcheck disable=SC2329  # stand-ins for the kit's own, called by the functions evaluated above
      { act() { :; }; responded() { :; }; left_out() { [ "$LOOP" = yes ]; }; now() { echo 0; }; box_rate() { echo 48000; }; wait_until() { return 1; }; }
      # shellcheck disable=SC2034   # read by the kit's functions evaluated above
      LOOP=$1 WAIT_S=5 MORE=''
      serato_more < <(printf '%b' "$2")
      echo "$MORE" )
}
# step <what is typed>: the whole Serato step's record, its own questions (serato_check, in the body) first.
step() {
    ( eval "$(fn ask)"; eval "$(fn serato_check)"; eval "$(fn serato_more)"
      # shellcheck disable=SC2329  # stand-ins for the kit's own, called by the functions evaluated above
      { act() { :; }; responded() { :; }; left_out() { return 1; }; now() { echo 0; }; sleep() { :; }; log_since() { :; }; streaming() { :; }; record() { echo "RECORD $1 $2 $3 | $4"; }; }
      # shellcheck disable=SC2034   # read by the kit's functions evaluated above
      WAIT_S=5 DEV="SL 4" SERATO_DECKS_EN='' SERATO_DECKS_ES=''
      serato_check 0 < <(printf '%b' "$1") )
}
decks="Decks 3 and 4 at launch: int thru; SAMPLE RATE:"
for loop in no yes; do
    w="on a mixer"; [ $loop = yes ] && w="with the loopback cable in"
    [ "$(more $loop 'int thru\n\n')" = "$decks no answer" ]; ok $? "$w, only Return pressed: no answer"
    [ "$(more $loop 'int thru\nmaybe\n')" = "$decks no answer" ]; ok $? "$w, an answer the kit can't read: no answer"
    [ "$(more $loop 'int thru\n')" = "$decks no answer" ]; ok $? "$w, nothing typed: no answer"
    [ "$(more $loop 'int thru\nn\n')" = "$decks no track playing" ]; ok $? "$w, no: no track playing"
    [ "$(more $loop 'int thru\ny\n')" = "$decks the switch didn't move within 5 s" ]; ok $? "$w, yes: on to the switch"
done
step '\n\n\n\n' | grep -q '^RECORD SKIP guided.serato SERATO-01 | no answer'; ok $? "no answer to any question: the step is a SKIP"
step 'rel thru\ny\n\n\n' | grep -q '^RECORD DONE guided.serato .*clean: yes; .*; SAMPLE RATE: no answer$'; ok $? "the others answered, the track not: DONE, with no answer for it"
[ $fails = 0 ] && echo "test-serato-more: PASS" || echo "test-serato-more: FAIL ($fails)"
[ $fails = 0 ]
