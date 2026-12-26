# Latency and glitch test tools

<!-- per-device { -->
These tools measure what a DJ feels: the round trip from a deck input, through the computer, back out to
the deck output, and whether that audio ever breaks up. They come from the SL 2 driver, where they took
the estimated DVS round trip from ~105 ms to 12.2 ms measured at a 128-frame IO buffer and 9.3 ms at a
64-frame one, with no glitches under load. The SL 4 driver shares that engine; on an SL 4 it measures 8.9 ms
at a 64-frame buffer at 48 kHz and 7.2 ms at 96 kHz (see "Expected results"). See `docs/SL4-AUDIO-ENGINE.md`.
<!-- } -->

Most of them are the same in the four drivers (`tools/shared.txt`), and the measurement tools work with any
CoreAudio device. The scripts read the driver's log subsystem and its tag from `tools/device.sh`, and the device's name from `tools/facts.sh` (from `tools/device.sh` for a driver with several models).
`dptest.sh` and `restartcheck.sh` take the
loopback from `SL_LOOP_OUT` and `SL_LOOP_IN`, the output played into and the input it comes back on, which hwtest sets, or
`SL_LOOP_CH`, one channel for both. By themselves they use the loop in hwtest's device block, `LOOP_CH` and, where the loop comes back on another channel, `LOOP_IN_CH`: channel 1, Deck 1 L. <!-- per-device: the default channel -->

<!-- per-device { -->
## The SL 4's sample rate and channels

- **The rate is chosen on the box**, 48 or 96 kHz, with the SAMPLE RATE switch on its back; the driver publishes whatever
  rate the box is at and refuses any other. So the tools can't switch rates: `setrate` only shows the
  rate, and the tools run at the rate the box is at. `make hwtest` covers both rates in one run: its steps
  at the box start by setting the SAMPLE RATE switch to the other rate, and its rate-dependent tests then
  run again at it (`ratetest.sh <device> <seconds>` can also watch for the change while someone flips it).
- **The channels**: 1-2, 3-4, 5-6 and 7-8 are decks 1-4 (left, right) and 9-10 Aux, in and out
  (checked on a box with a loopback cable on each jack). The tests default to channel 1 (Deck 1 Out L →
  Deck 1 In L); for another, set `SL_LOOP_CH` for the scripts and `make hwtest`. Aux (`SL_LOOP_CH=9`)
  has no thru.
<!-- } -->
## Setup

1. Build the tools: `make latency` (into `tools/latency/bin/`).
2. Connect a **stereo loopback cable** (a red and white pair) from Deck 1's output to Deck 1's input, L to L and R to R. <!-- per-device: the loopback, switch and install script -->
   Use nothing else on that output: the tools send clicks and loud tones into it. One channel is enough for every tool <!-- per-device: the loopback, switch and install script -->
   but `chancheck`, which hwtest runs once to check both. <!-- per-device: the loopback, switch and install script -->
3. Set Deck 1's PHONO/CD switch, on the front of the SL 4, to **CD**. A line-level signal into the phono <!-- per-device: the loopback, switch and install script -->
   preamp clips, and the glitch test then reports a glitch at its first analysed sample. The SL 4 does <!-- per-device: the loopback, switch and install script -->
   not report its PHONO/CD switches, so no tool can check this: look at the switch. (Aux has no such <!-- per-device: the loopback, switch and install script -->
   switch: a loopback on Aux, `SL_LOOP_CH=9`, needs nothing set.) <!-- per-device: the loopback, switch and install script -->

   The cable can stay in after the tests. With nothing streaming the decks are on analogue thru, which <!-- per-device: the loopback, switch and install script -->
   makes a loop through a cable on a deck; that is harmless. <!-- per-device: the loopback, switch and install script -->
4. Install the driver build under test: `make install` (add `DEBUG=1` for the driver's counters and <!-- per-device: the loopback, switch and install script -->
   `sl4dbg`), which builds it and runs `sudo tools/install-sl4.sh`. The script replaces the binary inside <!-- per-device: the loopback, switch and install script -->
   the installed driver, so the release package (`Installer/RaneSL4-macOS-Universal.pkg`) must be <!-- per-device: the loopback, switch and install script -->
   installed first. Run the script directly for its other options: `--api` also installs a built SL4Api <!-- per-device: the loopback, switch and install script -->
   (`make api`), saving the previous one; `--restore-api` puts that back. <!-- per-device: the loopback, switch and install script -->

## Running everything

`make hwtest` runs the SL 4's hardware tests in one go (`tools/hwtest.sh`) and ends with a PASS / FAIL / <!-- per-device: the box -->
SKIP summary; the full output goes to a log file it names. It runs them in the order that needs the
fewest physical steps:

<!-- per-device { -->
1. with only the box attached: the driver's status (including the box's USB port and that it is not in
   its firmware updater), that the box runs the firmware `sl4flash` would write (its `--check`, which only
   reads the box, comparing versions), SL4Api as Serato DJ Pro 2.5.5 calls it (`sl4apitest`, both slices),
   the device's rate being the box's and a host rate change being refused, the channels CoreAudio publishes
   and a capture stream delivers (10 in, 10 out), switching decks 1-4 to USB audio and back to thru, the decks held on USB audio across
   a stream restart, the input safety offset setting, and the early capture read working;
2. with `ARGS="--loopback"`, which says the loopback cable is in (the tests play clicks and a loud tone
   into Deck 1's output): the loopback's gain (a tone through the cable, read on the driver's meters: no cable,
   or the deck's PHONO / CD switch on PHONO, fails it), its two channels (a different tone on each at the same time:
   each must come back on its own input and no other), `sl4panel stream` as the community test kit runs it
   (its quiet tone's peak on the looped-back input); then at the box's rate: `restartcheck.sh`, `startcheck`
   (no stale audio at stream start), a 30 s glitch test (with no 0x37 heartbeat sent), IO buffer sizes, and
   with a debug build `dptest.sh`, the capture packet sizes and pad bytes, the early capture read and the
   `sl4dbg` fault hooks (a USB stall, errored capture packets); then once the output volume and mute (it
   puts your volume and mute back afterwards) and the level meters. With a debug build, with or without the
   cable: `stopstress.sh` (streams stopped under stress);
3. steps for someone at the box: the SAMPLE RATE switch, on the back of the SL 4, set to the other rate
   (the device must follow it, and a stream held open across the change must keep the decks off thru until
   it ends), sleeping and waking the Mac, unplugging and replugging while idle and while a
   (silent) stream runs (while it's unplugged, `sl4flash --check` must find no SL 4, if no other Rane device
   is on USB), and Deck 2's PHONO / CD switch to PHONO and back (seen on Deck 2's input, while a
   silent stream keeps the deck off thru, or Return when done). They all come last, and the loopback cable can stay in. There is no separate
   gate: the first step, the SAMPLE RATE switch, waits up to `HWTEST_GATE_WAIT` (default 900 s) for
   someone to walk to the box, and if nobody flips it, every step at the box is skipped. Each later step
   waits up to `HWTEST_WAIT` (default 300 s) until it sees the change, so nothing needs typing. A step
   nobody does is reported as SKIP with the reason, not as a failure; the unplug and replug are seen in
   the USB registry, so only what the driver does with them can fail. With `--loopback`, the rate-dependent
   tests then run again at the rate set there, with nobody needed, and the run ends at that rate.
   `ARGS="--no-physical"` leaves out the steps at the box, and `--only-<section>` or `--no-<section>` any part of
   the run (`docs/TEST-DESIGN.md`, "Sections").
   Each instruction is two lines: the instruction first, `>>> <text>`, then
   `    (waits up to <n> s for the change; <id>)`. It's the format the SL and Sixty test scripts share, so a
   watcher can grep for `>>>`. Instructions name the box's switch and sockets by the text printed on it
   (SAMPLE RATE, AUX, USB B). The summary at the end gives the counts, each failure with its reason, what
   wasn't tested and why, and the test configuration (box, firmware, rate, link, hubs, build,
   macOS).
   Last, anything the box sent that the driver doesn't know, since the driver started, fails "no unknown reports
   from the box" (`docs/OPEN-QUESTIONS.md`, BOX-02): none has been seen, so one is something to look at.

`make validate` (`tools/validate.sh`) runs hwtest as part of a whole validation pass in one window: the
debug build and the release package installed in turn, the driver's log captured, and one summary.
<!-- } -->

Run it in a Terminal window, so the steps show as they come up. A release build skips the tests that
need the debug build's counters and hooks; run it again with a debug build to cover those.
<!-- per-device { -->
One run with the loopback and the steps at the box covers both rates.
<!-- } -->

## Tools

Each tool takes the device, its channels and its rate once, at the start. A channel is its number, from 1, or its name as the
device gives it (`run.h`'s `channel_arg`); a tool without the device's rate stops rather than assume one. `rtlat`, `sinetest`, `startcheck`,
`meters`, `chtone`, `chancheck` and `chrec` stop, saying so (exit status 3), if the device goes away (the box unplugged, the
driver reloaded) or its rate changes while they run, rather than report what they measured after it: run the
tool again. `chrec` with `-` for the WAV only holds a stream open, so it runs on through a rate change and
stops only if the device goes away. `run.h` has this, the same in all four drivers.
<!-- per-device { -->
`chrec -` has been seen to run on through a rate change [measured: `validate-20261215-153340`, "thru held across a
rate change"]. The stops are built but [inferred]: they haven't been seen on an SL 4.
<!-- } -->

They also report as they go: their output is line-buffered, so a pipe gets each line as it's printed;
`sinetest`, `rtlat`, `chrec` and `chtone` say how far they've got on stderr every 10 s in a terminal; and
Ctrl-C (or SIGTERM) ends a run early, with the results so far marked "cut short" rather than nothing. A
second Ctrl-C quits at once.
<!-- per-device { -->
`meters <device> <seconds> <every>` prints a line per interval, with its time.
<!-- } -->

| Tool | What it does | Pass |
|---|---|---|
| `bin/rtlat <device> <out-ch> <in-ch> [clicks] [buffer]` | Round-trip latency. Plays clicks, finds them in the input, and reports the latency the HAL's timestamps don't account for ("hidden") and the estimated DVS round trip | every click found; hidden latency close to the driver's reported total |
| `bin/sinetest <device> <out-ch> <in-ch> <seconds> [buffer] [samples-file]` | Glitch test. Plays a continuous 997 Hz sine and checks every captured sample against the sine recurrence: any dropout, repeat, skip or click breaks it. Analysis starts after the first second. Each glitch is given with the Mac's time, a "FOUND:" line sums them up, and `[samples-file]` gets the samples around each of the first 10 | "0 glitches, 0 level drops" |
| `bin/chancheck <device> <out-L> <out-R> <in-count>` | Which input each of two looped-back outputs comes back on: a different tone on each for 2 s, then each one's level in every input, in dB against what was played. The output volume has to be at 0 dB. hwtest judges it ("loopback channels"): a silent, swapped or misplaced channel | about 0 on its own input, -80 or lower elsewhere |
| `dptest.sh <seconds> [keep]` | `sinetest` idle, then under `memload`, plus the driver's counters from its log (debug build) and the load `memload` applied. Its last line says what each half found, and when; with `[keep]`, the samples around each glitch go to `<keep>-idle-samples.txt` and `<keep>-loaded-samples.txt` | prints PASS |
| `bin/memload [-t threads] [-m MB-per-thread] [-s seconds]` | A memory-bandwidth load: one thread per core, each copying over buffers far larger than the cache, so the memory system is loaded, not only the cores. At most a quarter of the Mac's memory, and 8 GB, so it never swaps. Runs until stopped (or for the seconds given) and prints the load it applied: "memload: N threads x M MB: X GB/s for S s" | — |
| `stopstress.sh [streams]` | Streams stopped while the early capture read runs: 50 (or the number given) 1 s capture streams, each with a 20 ms USB stall from the debug build's hook just before it ends. Every stream must record, and the driver's host process must survive them all. Debug build only; "not run" (exit 2) on a release build or with no device. hwtest runs it as "stops under stress" | prints PASS |
| (no `ratechange-thru.sh`) | The SL 4's rate is set on the box, so no tool changes it mid-stream: `ratetest.sh` waits for someone to flip it, and hwtest's steps at the box run the rate-dependent tests again at the other rate | — | <!-- per-device: a row the SL 2 and SL 3 have -->
| `restartcheck.sh` | Three streams in a row: each must start cleanly and find all its clicks, and the driver's host process must survive them (`SL_DRIVER_BUNDLE`, default `SL4Device.driver`). What each stop left behind must pass `tools/stoplog.sh`, the rule `make validate` uses. It reads the rate once, at the start. With no device or no driver host it says "not run" (exit 2) | prints PASS | <!-- per-device: the driver bundle -->
| `driver-host.sh <bundle>` | Prints the pid of the process CoreAudio runs a HAL driver in, "Core Audio Driver (<bundle>)", e.g. `driver-host.sh SL4Device.driver`. A crash in the driver restarts that process, not coreaudiod, so the survival checks (`hwtest.sh`, `restartcheck.sh`) watch it. On a macOS that runs no such processes at all, it prints coreaudiod's pid (the driver is hosted there) and says so on stderr. Exits 1 if the driver has no host (it isn't loaded) | a pid | <!-- per-device: the driver bundle -->
| `bin/startcheck <device> <out-ch> <in-ch> [runs]` | Stale audio at stream start: a stream that plays a tone on output <out-ch>, then a silent one recorded on input <in-ch> through the loopback; any signal in the silent one is the earlier stream's audio sent again when capture restarted. It fails, saying why, if a channel isn't one of the device's, IO doesn't start, the silent stream records too little, or the tone doesn't reach the input (no loopback between those channels) | "0 of N" |
| `bin/sl4dbg stall <ms> \| errpkts <n> \| lose <ms> \| capdepth <n> \| caplead <n> \| playdepth <n> \| noearly 1\|0 \| oldclock 1\|0 \| reserve <n> \| cfgsafety 1\|0 \| other 1\|0 \| packet <hex> ... \| fault \| relist` | Debug build only: test hooks (debug commands `0xF0`-`0xFD` through the driver's `sl4h` property, never sent to the box). `other 1` pretends a second computer is on the SL 4's other USB port, and `packet` hands apps a bridge packet from it, so Serato DJ Pro 2.5.5's changeover can be seen with one Mac. The others stall the driver's USB queue, error capture packets, switch the early capture read off, or take the USB clock from frame numbers, as on macOS 12 to 15 (`oldclock 1`, set with nothing streaming), or keep n samples more (or fewer) in the box's playback reserve, from the next stream (`reserve <n>`); `fault` closes the box as after an exception in a USB call, and the next use opens it again; `relist` sets the device up again, as a new safety offset does. (The input safety offset is a setting in every build: `sl4panel safety <ms>`.) | — | <!-- per-device: the debug hooks -->
| `bin/chtone <device> <seconds> <ch...>` | A 440 Hz tone on chosen output channels, the way Audio MIDI Setup's test tone plays it | heard on each channel |
| `bin/chrec <device> <seconds> <out.wav \| ->` | Starts IO from cold and records every input channel, reporting when signal first appears and any dropouts (32 or more silent frames in a row); with `-` for the WAV it only holds a stream open, counting the frames and keeping none | no dropouts |
| `envelope.py <wav>` | Peak level of channel 1 of a `chrec` recording in 100 ms windows | — |
| `bin/devlist [uid-prefix]` | Every CoreAudio device, or those whose UID starts with the prefix: "<UID>, tab, <name>", one a line. `tools/lifecycle.sh` counts a driver's devices with it | — |
| `bin/listencheck <device> <status-fourcc> <queue-fourcc> [seconds]` | A client that listens to the driver's status and report queue instead of polling them, and follows the device through changes of the device list: one line per notification, timed. `tools/lifecycle.sh`'s listen step runs it | — |
| `bin/devprobe <device>` | Dumps the HAL properties that output-device pickers check: each stream's channels, the stereo pair and the channel layout | — |
| `bin/setrate <device> [rate \| try <rate>]` | Prints a device's sample rate and the rates it lists. Given a rate it lists, asks for it; one it doesn't list, it refuses, as where the box chooses its rate; `try` asks anyway, and passes if the rate stays | — |
| `bin/volctl <device> [get \| <dB> [channel] \| main <0..1> \| mute \| unmute]` | Prints or sets a device's output volume and mute through the properties Audio MIDI Setup uses: `<dB>` sets the main volume, or with a channel number that channel's; `main` sets the virtual main volume the way the volume keys do. Note that `rtlat` reads quieter clicks one to three frames later (its fixed threshold catches the converters' pre-ringing sooner on a loud click), so compare latency at the same click level | — | <!-- per-device: a row the SL drivers have -->
| `bin/meters <device> [seconds] [every]` | Reads the SL 4 driver's level meters (`sl4m`, what the control panel shows: inputs 1-10, then outputs 1-10) for a while and prints each channel's highest peak in dB. They move only while an app is streaming | — | <!-- per-device: the meters property -->
| `ratetest.sh <device> [seconds]` | Speaks a sentence on the device at the box's rate and times it; with a time, then waits that long for someone to flip the box's 48/96 kHz control and speaks again at the new rate | speech at the right pitch both times; the device follows the box | <!-- per-device: the box's rates -->
| `logq.sh [minutes] [lines]` | The driver's log, with coreaudiod's and Audio MIDI Setup's relevant lines | — |

Also in `tools/`: `install-sl4.sh` installs a driver build and restarts coreaudiod and the processes that <!-- per-device: the install script -->
go stale when it restarts; `restart-audio.sh` does the restart alone.

## Expected results

<!-- per-device { -->
Measured on an SL 4 (firmware 1.02, connected directly to an Apple Silicon Mac, loopback on Deck 1 or
Aux), with the debug build:

- `restartcheck.sh`: three streams, each with "(4/4 clicks)", then PASS. `startcheck`: "0 of 10".
- `dptest.sh 30`: "0 glitches" idle and loaded, then PASS (measured under the earlier every-core load,
  and under `memload`, three times at 96 kHz on 2026-12-11: it applied about 253 GB/s, with 18 threads).
- `DBG capture packet sizes`: 6 frames per microframe at 48 kHz and 12 at 96 kHz, with about one packet
  in 1200 samples one frame either side (0.4–0.5% of packets at 48 kHz, 0.9–1.1% at 96 kHz), and
  `not live: 0`.
- `rtlat`: hidden latency 130 frames at 48 kHz, 225 at 96 kHz, at every IO buffer size. DVS round trip
  (ms) by IO buffer size:

  | Frames | 32 | 48 | 64 | 96 | 128 | 256 | 512 |
  |---|---|---|---|---|---|---|---|
  | 48 kHz | 7.5 | 8.2 | 8.9 | 10.2 | 11.5 | 16.9 | 27.5 |
  | 96 kHz | 6.5 | 6.8 | 7.2 | 7.8 | 8.5 | 11.2 | 16.5 |

- The `DBG dp` and `DBG early read` counters as for the SL 2 below, with sent − captured within 1–2 frames.
- The fault hooks (debug build). The sizes of the gaps are the SL 2's [measured on an SL 2]; on an SL 4, hwtest's
  "fault hook" tests check only that the stall's gap is logged, that playback stays matched to capture after the
  errored packets, and that the stream carries on.
  - `sl4dbg stall 300` during a `sinetest`: one gap, shorter than the stall (the one-millisecond capture transfers
    already queued keep receiving audio, so only the rest is lost: 256 of them, about 50 ms lost for a 300 ms stall),
    the driver logs "Capture: N ms not captured", and the stream carries on.
  - `sl4dbg stall 150`: no gap (on USB 2, with no early read, the input reaches the HAL late, as silence).
    `sl4dbg stall 20`: no gap (the early capture read covers it).
  - `sl4dbg errpkts 20`: a gap of about 3 ms, sent − captured within ±2 of the reserve.

The SL 2 driver (the same engine) at 44.1 kHz, for comparison:

- `restartcheck.sh`: three streams, each "DVS round trip est. 12.2 ms (4/4 clicks)" at a 128-frame
  buffer, then PASS.
- `rtlat "SL 2" 1 1 20 64` (a 64-frame buffer): "DVS round trip est. 9.3 ms".
- `dptest.sh 60` (debug build): "0 glitches" idle and loaded, `memload`'s GB/s for the loaded run, then PASS.
- The debug build's `DBG dp` counters (`logq.sh`): late 0, unscheduled flat after start-up, enqueue refused
  0, resyncs 0, sent − captured within ±2 of the reserve (2), rewritten samples 0. Its `DBG early read` lines: completion
  found 0 different, SILENCE (not captured yet) 0, least margin above 0.5 ms.
<!-- } -->
