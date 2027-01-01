# To test

What is still to be tested on a box, as a plain list. When a run tests an item, take it off here, and put what
it found where the item points. Questions a tester's run answers have their own IDs in `docs/OPEN-QUESTIONS.md`;
the items here name them. This is the only place for "still to test": the READMEs, the installer, the kit, the
panels, the tests' output and the source state what the driver does (`docs/PHRASES.md`, "What is still to be
tested").

## SL 4 <!-- per-device: the devices -->

<!-- per-device { -->
### Setups

- More Macs, macOS versions, USB ports and hubs (SYS-01).
- Thru on USB A, heard (USB-02).
- The box's full USB descriptors (`lsusb -v`, or `ioreg -l` of its device), against `docs/usb-descriptors.txt`.
- Two computers, one on each USB port: the decks left as the DJs set them, Serato DJ Pro 2.5.5's bridge packets
  between the two, and a changeover (`docs/SL4-AUDIO-ENGINE.md`, "Still open" item 2; bug catalogue entry 19).
- The power supply plugged in and unplugged while audio plays over USB: no break in the audio
  (`docs/SL4-COMMANDS.md`, "Note `0x60`, PHONO/CD, other notes").
- `make hwtest ARGS="--loopback"` with a PHONO / CD switch on PHONO at the start, which it can tell only from the levels:
  Deck 1's is asked for before the loopback tests, and Deck 2's step asks again (`tools/hwtest.sh`, `LOOP_GAIN_RANGE` and
  `dev_phys_tests()`).
- The SL 4 beside another Rane box on the same USB bus: no one-sample slip with the reserve packets (bug catalogue
  entry 17).

### The driver

- The input safety offset by a configuration change, the device staying listed (`sl4dbg cfgsafety 1`;
  `docs/SL4-AUDIO-ENGINE.md`, bug catalogue entry 29).
- An older Mac with a USB 2 controller: the 6 ms input safety offset at 48 and 96 kHz, the load run beside the SL 2's
  figures, and no late input counted as a stream starts (`docs/SL4-AUDIO-ENGINE.md`, "On a USB 2 (EHCI) controller"; bug
  catalogue entry 27).
- On the 2010 MacBook Air (USB 2 only), the short input gaps in a stream's first seconds that 1.5.0 had: around a start,
  a SAMPLE RATE change and a replug (one glitch 3.3 s into a 96 kHz stream), and 3 gaps of 34 to 66 ms at the start of a
  Serato DJ Pro 2.5.5 session (1.5.0's release pull request, "Known, and for 1.5.1"). Whether 1.5.1 still has them.
- The clock read from frame numbers on a box (`sl4dbg oldclock 1`; bug catalogue entry 20).
- On macOS 12, the rate correction reaching the HAL at each boundary with no IO cycle skipped (bug catalogue entry 23).
- Long USB stalls close together: playback comes back, sent and captured within 18 samples (bug catalogue entry 24).
- Serato DJ Pro 2.5.5 opening each deck as it was left (bug catalogue entry 25).
- A replug with coreaudiod's log open: no "the object is not valid" line (bug catalogue entry 41).
- An unplug while streaming and while idle: the log says "disconnected", and the box opens again when plugged back in
  (bug catalogue entry 42), with no "was refused" line at either opening or at a stream's start (entries 68 and 69).
- An unplug and replug within 2 s: the log shows one settle check, the second connection's (bug catalogue entry 44).
- A cold plug with Audio MIDI Setup open: the device appears once, and the driver's log has the open before the device is set up (bug catalogue entry 46).
- The SL 4 restarted while Serato DJ Pro 2.5.5 streams: Serato starts again on it, and its decks play (bug catalogue entry 47).
- Serato DJ Pro 2.5.5 with this SL4Api, and `tools/lifecycle.sh`'s listen step (bug catalogue entry 66).
- On a Mac with a USB 3 controller, `sl4dbg stall 100` and `150` during a stream: nothing "not captured", and no
  playback restart (bug catalogue entries 31 and 32).
- On a Mac with a USB 2 controller: hwtest's restarts with no "Capture enqueue refused" line; `sl4dbg stall 150` during a
  stream, no playback restart; and `sl4panel status` right after a connect, and after `sl4panel safety 1.5` (bug
  catalogue entries 33, 34, 36 and 39).
- On a Mac with a USB 2 controller, at 48 and 96 kHz: hwtest's "early capture read" with a debug build, and `sinetest` with
  the SL 4 Control Panel open (bug catalogue entry 72).
- Connecting with nothing streaming: the decks go on thru as before, now after the version read (bug catalogue entry 51).
- The SAMPLE RATE switch moved to the other rate and back within a second, with Serato DJ Pro 2.5.5 streaming: the device ends at the box's rate (bug catalogue entry 53).
- After an install, the driver's log has its "USB at start" line naming the SL 4 (1cc5:000f) and its bcdDevice.
- A double-click install (`Install.command`, and the package in Installer) ends with the SL 4 Control Panel open; `sudo installer -pkg ...` opens nothing.
- The Control Panel while a box is plugged in: "The SL 4 isn't ready" shows for no more than a moment while the
  driver lists it.
- The Control Panel's About box, on macOS 12 and on a newer one: the app's version, and its link opens the project's page.
- The Control Panel's button beside a warning, on macOS 12 and on a newer one: it opens the warning's explanation with the
  mouse, from the keyboard (with Keyboard navigation on) and with VoiceOver, and the explanation stays open as a count
  climbs.
- Input counted by its cause (bug catalogue entry 70), with the debug build: with a good cable, over the longest run, after
  a sleep, and after the SAMPLE RATE switch is moved in mid-stream, `sl4panel status` says "Input Damaged : none" and no
  stream's stop logs "packets that failed". With `sl4dbg errpkts 20` in a stream, damaged goes up by one, and the stop logs
  20 packets; with `sl4dbg lose 50`, missed goes up by one; neither adds to late. After an unplug in mid-stream, the stop's
  line, if there is one, counts none of the packets the unplug failed.

### The flasher

- A real update with `sl4flash --update`, the box left running the firmware (FW-02).
- `sl4flash --leave-updater` on a box left in its updater by `0x17` alone (FW-05).
- Power lost mid-update: the box stays in its updater and recovers with `sl4flash --update` (FW-06).
- `sl4flash --backup-only` on a box in its updater: its table page saved.

### The tests themselves

- macOS's question about the microphone, on a user account that hasn't been asked: `make hwtest` and the test kit announce
  it, wait, and carry on once it's allowed; whether it stays on screen after the first stream gives up (180 s on a
  tester's Mac); and its buttons' names, in English and Spanish.
- The same, refused: both say so, and how to allow it.
- `tools/mic.sh`'s `mic_status` on macOS 12: one of its four answers, not "not known".

### Timings

- The whole test kit, on an SL 4 (`docs/COMMUNITY-TESTING.md`; README.md gives none until then).
<!-- } -->
