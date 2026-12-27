# Open questions: what an SL 4 still has to answer

This document lists every fact about the SL 4 that is still open, one row per question, with how a run
answers it; `docs/TO-TEST.md` is the list of what is still to be tested on a box. It is the specification of the community test kit (`docs/COMMUNITY-TESTING.md`): the kit is
built from this table.

- **IDs** are `AREA-NN`. An ID is stable: a new question takes the next free number in its area, and an
  answered question keeps its ID, moves to "Answered" below, and its answer goes where "Used in" says.
- **Current belief** keeps the docs' evidence tags: [read] (from Rane's binaries or the firmware),
  [inferred], [measured] (on a box), [reported] (by a user, with the issue or pull request), [unknown].
- **Used in** gives each place where the answer would change the code or a doc: the file, then a marker in it
  that a search finds (a heading, a bug catalogue entry, a function, a name or a quoted phrase), never a line
  number, which goes stale. Places are separated by semicolons.
- **Kit step** names the steps of the community test kit (`tools/kit/sl4kit.sh`) that answer it. Its
  results file has one line per step, with the step, the question IDs and what was seen, and its
  configuration line has the driver's version.
- **How a run answers it** starts with one of:
  - `auto:` the kit measures it with no help;
  - `guided:` the tester does one simple thing, or answers one question, and the kit records the evidence;
  - `special (…):` it needs a setup most testers don't have: USB A, two computers, an Intel Mac, a
    firmware update. The kit offers the move to USB A as an optional step, and asks its Intel question only
    on an Intel Mac. Two computers aren't in the kit. A firmware update is never in it, and is done only by
    the maintainers, as an approved step;
  - `unsafe:` it needs a firmware write or an interrupted update. It is never asked of a tester, and stays
    open;
  - `none:` no tester's run can answer it: static analysis, or a maintainer's own build or tools.

## USB: the sockets and the link

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| USB-02 | Does everything work on USB A as on USB B: audio, thru, the rate switch? | Streaming at 48 kHz, and thru put back when it stops [measured: USB A, no audio heard]. On a second box on USB A, two kit runs with driver 1.5.0 (issue #28, 2026-12-25): the tone heard in both; Serato DJ Pro 2.5.5 streaming for 6 minutes at 48 kHz, then the SAMPLE RATE switch moved to 96 kHz and back, the driver following and the stream restarted each time [measured: the kit's answers and the driver's log], with the track heard, and back after a brief interruption [reported: issue #28]. Open: thru heard on USB A (the log has it put back after a stream, but nobody was asked to listen); yes [inferred: one routing and one audio path for both ports] | `docs/SL4-AUDIO-ENGINE.md`, "Results", "on its USB port B"; `docs/SL4-AUDIO-ENGINE.md`, "Still open", "Port A, and two computers on ports A and B"; `docs/COMMUNITY-TESTING.md`, "1. What we want to find out, and why", "Does USB A work as USB B does?"; `AGENTS.md`, "on its USB port B only" | special (USB A): the kit's whole run with the cable in USB A | `guided.tone` (its port: `guided.socket`, `auto.status`), `special.usb_a`, `guided.tone.usb_a` |
| USB-03 | What does `0x0a` answer: 0 unconfigured, 1 full speed, 2 high speed? And at full speed (a USB 1.1 hub), does the box offer only its HID interface? | 2 at high speed [measured: two boxes, `kit-20261208-192330` and issue #28, as the Mac's USB registry gives it]; the other values [inferred, as the SL 2 and SL 3]; HID only at full speed [inferred] | `docs/SL4-COMMANDS.md`, "Commands", `0x0a`; `plugin/SL4Device.m`, `SL4_CMD_PORT_SPEED`; `plugin/engine/hw-status.inc.m`, `refresh_hw_status()`, "At full speed the box offers only its HID"; `plugin/RaneStatus.h`, `usb_link`; `tools/sl4panel.m`, `print_status()`, "USB Link" | auto: `sl4panel`'s "USB Link" against the speed the Mac's USB registry gives. special (USB 1.1 hub), optional: the same through such a hub | `auto.usb`; the USB 1.1 hub isn't asked |
| USB-04 | Is the box's USB identity the same on every SL 4: product `Rane SL 4`, vendor `1CC5`, product ID `000F`, bcdDevice `0x0100` when running, serial string `RH.01.00`? | Yes [read: the FX2 image's constants; measured: one box, all of them, `kit-20261208-192330`; a second, all but the serial, which its owner took out of the results, issue #28] | `docs/SL4-COMMANDS.md`, "Hardware, as seen from the firmware", "a constant, so the same on every box"; `AGENTS.md`, "Facts about the hardware", "The serial string"; `plugin/engine/hw-status.inc.m`, `refresh_hw_status()`, "iSerialNumber"; `docs/SL4-AUDIO-ENGINE.md`, entry 3 | auto: the USB registry. The serial is recorded only as "`RH.01.00`" or "other", never its value | `auto.usb` |
| USB-05 | Does the SL 4's USB connection hold for as long as it's in use, on testers' own cables, ports and hubs? | Yes, with a good cable and port [inferred]. One disconnect in two kit runs on a tester's setup, with nothing streaming; why isn't known [measured: issue #28] | `tools/kit/sl4diag.sh`, `probe_usb_ports`; `docs/PLATFORM.md`, "What a failed input packet's status means" | auto: macOS's counts for the USB ports to the SL 4 at the kit's start and end; guided: if the driver's log shows a disconnect no step asked for, whether the tester unplugged it | `auto.ports`; `guided.unplugged` |

## BOX: what the box reports

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| BOX-01 | What is the box's input P0.20 (note `0x60`)? Is it "external power present", and does the box start with every deck on thru when it is on, and off when it isn't? | **External power: yes.** Off on a box powered from USB alone, and on when a 7.5 V supply goes in [measured: one box, 2026-12-16]. At first it dropped out about every 6 s, then held; why isn't known. On a second box, on with its supply plugged in [measured: issue #28]. Open: thru at power-up follows it [read] | `docs/SL4-COMMANDS.md`, "Hidi messages (`0x41`) and the thru switches", "Power-up and automatic thru"; `docs/SL4-COMMANDS.md`, "Note `0x60`, PHONO/CD, other notes", "Note `0x60` = input P0.20"; `plugin/RaneStatus.h`, `ext_power`; `tools/sl4panel.m`, `print_status()`, "Ext. Power" | guided: "is the SL 4's power supply plugged in?"; `sl4panel`'s "Ext. Power" | `auto.status`, `guided.power`; the thru state at power-up isn't asked |
| BOX-02 | Does the box send anything the driver doesn't know: a report of another type, or a note other than `0x5C`–`0x60`? After a flip of a deck's PHONO / CD switch, for one? | Firmware 1.02 sends no other note [read]. No report of any type follows a flip [measured: one box, in `kit-20261208-192330` and four validation runs, the last `validate-20261215-153340`; and a second box, issue #28] | `docs/SL4-COMMANDS.md`, "Note `0x60`, PHONO/CD, other notes", "No PHONO/CD report."; `plugin/SL4Device.m`, `hid_read()`, `g_unknown_reports`, `g_unknown_notes`; `docs/SL4-AUDIO-ENGINE.md`, entry 18; `tools/hwtest.sh`, `SWITCHES_REPORTED`, "doesn't report them to the computer" | guided: "flip Deck 1's PHONO / CD switch and back", while the kit watches; the driver's log line for a report of an unknown type, or an unknown note. Only a driver of 1.4.2 or later logs the first, and only one after 1.4.2 the second (each once a connection): a tester on an earlier driver can't answer it, so the kit skips it and records the driver's version | `guided.phonocd`, with a driver of 1.4.2 or later; hwtest's "no unknown reports from the box" |

## HID: the command protocol

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| HID-01 | Does the box play USB audio if reports are never enabled (`0x36` never sent)? | Yes [inferred]; the driver always sends it | `docs/SL4-COMMANDS.md`, "Commands", `0x36`; `plugin/SL4Device.m`, `SL4_CMD_REPORTS` | none: a maintainer's test build that skips `0x36` | — |
| HID-02 | Is the `0x36` enable cleared when the box re-enumerates, so it must be sent after every connect? | Yes [read: FX2 bit `0x06`; the SL 3 does] | `docs/SL4-COMMANDS.md`, "Commands", "FX2 enables forwarding (bit `0x06`)"; `plugin/SL4Device.m`, `SL4_CMD_REPORTS`; `plugin/engine/hw-status.inc.m`, `reports_on()`, "enable at every connect" | none: a maintainer's test build. The driver sends it at every connect either way | — |
| HID-03 | How long does each command take, is the 150 ms wait enough, is there a 3–4 ms hold-off between commands for the box's main processor, and do rapid `0x41` bursts lose messages (its ring is 256 bytes)? | A few ms each [read: the FX2's hold-off]; the bursts [unknown] | `docs/SL4-COMMANDS.md`, "Details", "Holdoff."; `docs/SL4-COMMANDS.md`, "Hidi messages (`0x41`) and the thru switches", "256-byte ring"; `plugin/SL4Device.m`, `hid_cmd()`, "wait up to 150 ms for its reply"; `plugin/SL4Device.m`, `hid_cmd()`, "150 * NSEC_PER_MSEC" | none: a maintainer's timing run. Every kit run would show a timed-out command in the driver's log | — |

## FMT: the sample format

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| FMT-01 | Is capture 24 valid bits in bytes 1–3 of each 32-bit slot, with byte 0 always 0, on every box? | The layout [inferred: the descriptor and Rane's kext]; byte 0 is 0 [measured: one box, about 956 million samples, nearly all at 96 kHz; and a second, issue #28: none that wasn't 0 logged in its kit streams, nor in Serato DJ Pro 2.5.5's, 6 minutes at 48 kHz and 55 s at 96 kHz] | `docs/SL4-COMMANDS.md`, "Sample format", "Therefore the 24 valid bits sit in bytes 1–3"; `docs/SL4-AUDIO-ENGINE.md`, "Still open", "Whether the capture pad byte is 0." | auto: every build counts the capture samples whose byte 0 isn't 0 and logs one line at a stream's stop if any; the kit reads the driver's log over its run | `auto.stream`, `auto.padbyte` |
| FMT-02 | Does the FX2 only move the FPGA's bytes, never touching a sample, and is the odd first capture packet (472 bytes, or an overrun) the FPGA's backed-up data? | Yes to both [inferred, as on the SL 3]; the driver discards each stream's first millisecond either way | `docs/SL4-COMMANDS.md`, "Endpoint setup in the FX2 (SET_INTERFACE, FX2 0x1349)", "the 8051 never touches sample data"; `docs/SL4-COMMANDS.md`, "Endpoint setup in the FX2 (SET_INTERFACE, FX2 0x1349)", "presumably the FPGA's data backed up" | none: the FPGA's bitstream isn't decoded | — |

## PORT: two computers

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| PORT-01 | Does each computer see a thru change made by the other (`0x40` to both), and does the last one win? | Yes [read: the box sends it to every enabled port] | `docs/SL4-COMMANDS.md`, "Hidi messages (`0x41`) and the thru switches", "computers see a thru change made by either" | special (two computers): a thru change on one, `sl4panel` on the other | — (not in the kit) |
| PORT-02 | With a computer on each port, does one starting or stopping a stream switch the decks the other is playing through? | No, since entry 19: the driver asks the box who is there, and switches nothing with a computer on each port [read; on a pretend box]. Up to 1.4.2, yes [read] | `docs/SL4-AUDIO-ENGINE.md`, "Still open", "Port A, and two computers on ports A and B"; `docs/SL4-AUDIO-ENGINE.md`, entry 19 | special (two computers): play on one, start and stop on the other, watch the THRU lamps | — (not in the kit) |
| PORT-03 | Does the box report the other computer arriving (`0x49`) and leaving (`0x46`)? | Yes [read] | `docs/SL4-COMMANDS.md`, "Unsolicited reports (device → host)", `0x46`, `0x49`; `plugin/SL4Device.m`, `hid_read()`, `SL4_REPORT_OTHER_GONE`, `SL4_REPORT_OTHER_CAME`; `tools/sl4panel.m`, `print_status()`, "Other Port" | special (two computers): `sl4panel`'s "Other Port" as the other computer's cable goes in and out | — (not in the kit) |
| PORT-04 | What does Serato DJ Pro 2.5.5 send over the bridge (`0x42` → `0x43`), and does a two-computer setup work without both enabling reports? | Its changeover between two computers: a hello, the decks in use, and a goodbye, with each deck used on one computer at a time [read]. The driver and SL4Api pass the packets and the port status on, both ways [read]. Whether the box carries them, and whether it works without both enabling reports [unknown] | `docs/SL4-COMMANDS.md`, "USB ports A and B (`0x45`, `0x46`, `0x49`)", "presumably its two-computer logic"; `docs/SL4-COMMANDS.md`, "Bridge packets (`0x42` → `0x43`)" | special: the kit's optional DJ changeover, with a second Mac on the other USB port, both with Serato DJ Pro 2.5.5 | `special.changeover` (optional) |

## FW: firmware

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| FW-01 | Do boxes in the field run firmware other than 1.02? | 1.02 is the only firmware there is [read: Rane's last driver]; issue #28's box runs it [measured] | `docs/SL4-AUDIO-ENGINE.md`, "Still open", "A real firmware update"; `docs/SL4-COMMANDS.md`, "Commands", `0x01` | auto: `sl4panel`'s firmware version | `auto.status` |
| FW-02 | Does a real update with `sl4flash --update` work, and leave the box running? | Yes [inferred: the analysis of Rane's updater] | `docs/SL4-AUDIO-ENGINE.md`, "Still open", "A real firmware update"; `tools/firmware/README.md`, "Writing it over USB, with `sl4flash`" | special (firmware update): the maintainers only | — (never in the kit) |
| FW-03 | In its updater, does the box enumerate as bcdDevice `0x9900` with the same four interfaces, and does `0x13` answer non-zero? | Yes [inferred: the boot program's FX2 image] | `docs/SL4-COMMANDS.md`, "Commands", `0x13`; `docs/SL4-COMMANDS.md`, "Boot device (bcdDevice 0x9900)", "The 0x9900 device is the ARM bootloader's own FX2 image"; `docs/SL4-COMMANDS.md`, "Protocol: every opcode on the update path", `0x13` | special (firmware update): seen while `sl4flash --update` runs | — (never in the kit) |
| FW-04 | Does the box answer the seven posted `0x14` blocks of each page (it should answer only the last)? | No reply to them [read] | `docs/SL4-COMMANDS.md`, "Commands", `0x14`; `docs/SL4-COMMANDS.md`, "Protocol: every opcode on the update path", `0x14` | special (firmware update) | — (never in the kit) |
| FW-05 | Does `sl4flash --leave-updater` (rewrite the table, then `0x16`) bring a box out of its updater without a full update? | Yes [inferred] | `docs/SL4-COMMANDS.md`, "Safety classification", "If a tool enters boot mode only to inspect"; `AGENTS.md`, "Safety first", "the untested `--leave-updater`"; `tools/sl4dump.m`, `dump_updater()`, "`sl4flash --leave-updater` (untested)" | special (firmware update): only on a box already in its updater | — (never in the kit) |
| FW-06 | After power is lost mid-update, does the box stay in its updater at every power-up, and recover with `sl4flash --update`? Does a bad FPGA or FX2 section keep it there too? | Yes [inferred, high confidence: the per-section CRC check] | `docs/SL4-COMMANDS.md`, "0x17: enter boot mode (destructive) [read app L:0x9600–0x9724]", "on every power cycle"; `docs/SL4-COMMANDS.md`, "Interrupted update and recovery", "Every section is CRC-checked at every reset" | unsafe: it needs an interrupted update | — (never in the kit) |
| FW-07 | What is at flash `0x0000–0x0FFF`, does anything copy `0x5000` to `0x1000`, and is the chip an LPC2148? | A reset stub [inferred]; the copy [unknown]; the LPC2148 [inferred from its sector layout] | `docs/SL4-COMMANDS.md`, "CPU / flash map", "That is the 512 KiB **LPC2148** layout"; `docs/SL4-COMMANDS.md`, "CPU / flash map", "Reset stub that ends up at 0x1000"; `docs/SL4-COMMANDS.md`, "CPU / flash map", "Whether anything ever copies 0x5000 to 0x1000" | none: no command reads below `0x4000`; the chip's marking means opening the box, which isn't asked | — |
| FW-08 | Is the image header's version (offset `0x27`) unchecked, and is `0x15` unanswered by the running application? | Yes to both [inferred: Rane's updater and the application's dispatch] | `docs/SL4-COMMANDS.md`, "Image format", 0x27; `docs/SL4-COMMANDS.md`, "Safety classification", "Not implemented by the app, so useless here" | none: static analysis. The kit sends only the queries the driver itself sends | — |

## SERATO: Serato DJ Pro 2.5.5

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| SERATO-01 | Does Serato DJ Pro 2.5.5 reconnect at every SAMPLE RATE switch change, now the driver holds the restart 350 ms? | Yes, 4 of 4 [measured: one box]. On a second box, on USB A, its stream started again after both moves, 48 to 96 kHz and back [measured: the driver's log, issue #28], and the track was heard again after a brief interruption [reported: issue #28]; the kit's own question about it got no answer there. Why Serato needs it [inferred: a static reading of Serato, and its log] | `docs/SL4-AUDIO-ENGINE.md`, entry 14; `plugin/SL4Device.m`, `RATE_GAP_MS`, "dropout check sees IO stopped for over 200 ms" | guided: with Serato playing, "move the SAMPLE RATE switch, on the back of the SL 4, to the other side, and back"; "did Serato show its sample-rate message each time, and play on cleanly?"; the driver's "Stream start held" lines | `guided.serato` |

## SYS: the Mac

| ID | Question | Current belief | Used in | How a run answers it | Kit step |
|---|---|---|---|---|---|
| SYS-01 | Does the driver work on every Mac and macOS version (12 and later), USB port and hub? | Yes [inferred]. On an M5 Mac (Mac17,2), macOS 26.7.1, USB A through one hub, driver and kit 1.5.0, two kit runs, 2026-12-25: 11 done, 0 failed, 1 skipped, stopped early; then 13 done, 0 failed, 3 skipped [measured: issue #28]. The first logged four capture gaps of 1 ms, and 39 s after its last stream the SL 4 disconnected, why isn't known; the owner reseated the USB connector before the second, which logged neither | `AGENTS.md`, "on its USB port B only" | auto: every kit run records the Mac, macOS, the link and hub depth with its results | `auto.mac`, `guided.tone`; every record has the configuration |
| SYS-02 | Does the driver work on an Intel Mac? | Yes on one Intel Mac [measured: a 2010 MacBook Air, MacBookAir3,2, macOS 12.7.6, USB B, connected directly, driver and kit 1.5.0, 2026-12-17: the kit's steps 12 done, 0 failed, 4 skipped, Serato DJ Pro 2.5.5's among the done]. hwtest had FAILs there: 29 PASS, 3 FAIL, 10 SKIP for the whole run, and one FAIL at each rate in the final build's audio section (`docs/SL4-AUDIO-ENGINE.md`, "Still open", "An Intel Mac", has them). On others [inferred: every binary has an Intel slice, built for macOS 12, the control panel app included] | `docs/SL4-AUDIO-ENGINE.md`, "Still open", "An Intel Mac"; `README.md`, "Why does this exist?" | special (Intel Mac): the kit's whole run | the whole run; `auto.mac` records the processor |
| SYS-03 | Does Rane's own SL 4 control panel work with this driver on an Intel Mac? | Yes [inferred: SL4Api has its interface] | `docs/SL4-AUDIO-ENGINE.md`, "Still open", "An Intel Mac"; `AGENTS.md`, "Testing", "Rane's SL 4 control panel (Intel Macs only)" | special (Intel Mac): "open Rane's control panel: does it show the SL 4, and do its THRU switches work?" | `special.intel_panel` |
| SYS-04 | Does each macOS load the driver in a host process of its own ("Core Audio Driver (SL4Device.driver)")? | Yes on macOS 27 [measured] and macOS 26.7.1 [measured: issue #28]; older macOS [unknown] | `tools/latency/driver-host.sh`, its header comment, "a host process of its own" | auto: whether that process exists, with the macOS version | `auto.host` |
| SYS-06 | Do the latency tools stop, saying so, when the SL 4 goes away or its rate changes? | Yes [inferred: not seen on an SL 4] | `tools/latency/README.md`, "Tools", "stop, saying so (exit status 3)"; `tools/latency/run.h`, `stop_if_device_changes()` | none: those tools are in the source, not the package; a maintainer's run | — |
| SYS-07 | Is a playback transaction list fatal only when 192 bytes or more lie before a page boundary? | [inferred: every build checked]; moot, as no list crosses a page now | `docs/SL4-AUDIO-ENGINE.md`, entry 11, "a list is fatal when 192 bytes or more" | none | — |

## Answered

Kept for their IDs and where the answer is recorded:

- USB-01: the socket printed USB A is port index 0, and the one printed USB B index 1
  (`docs/SL4-COMMANDS.md`, "USB ports A and B (`0x45`, `0x46`, `0x49`)", "USB A is index 0 and the one printed USB B index 1").
- The SAMPLE RATE switch drives P0.29; `0x4A` answers it and `0x4B` reports a flip
  (`docs/SL4-COMMANDS.md`, "Sample rates and how they are set", "P0.29 is a hardware input").
- Thru polarity, the deck notes and the aux channel without a thru (`docs/SL4-COMMANDS.md`, "Hidi messages (`0x41`) and the thru switches", "On = analog thru.", "Four thru controls only.").
- The capture pad byte is 0 on two boxes (`docs/SL4-AUDIO-ENGINE.md`, "Still open", "Whether the capture pad byte is 0."); FMT-01 asks it of every box.
- The packet pattern, and a rate change mid-stream (`docs/SL4-COMMANDS.md`, "Packet geometry", "one in about 1200 samples"; `docs/SL4-COMMANDS.md`, "Sample rates and how they are set", "At a flip mid-stream one empty packet arrives").
- The box plays with no `0x37` (`docs/SL4-COMMANDS.md`, "`0x37` challenge", "the box plays USB audio with no `0x37` at all").
- No report of a known type follows a PHONO / CD flip (`docs/SL4-COMMANDS.md`, "Note `0x60`, PHONO/CD, other notes", "No PHONO/CD report."), nor of an unknown one on
  two boxes; BOX-02 asks it of every box.
- SYS-05: the installer follows the Mac's language: on an SL 4 tester's Mac [measured: its tester's answer in
  `kit-20261208-192330`], Spanish on a Spanish macOS 26.5.2 [reported: SL 3 #35], and English on an English macOS 27.0.1
  [measured: an SL 3 kit run, 2026-12-09]. How it picks is in `docs/LOCALISATION.md`, "How Installer picks".

## Counts

| Area | Rows | auto | guided | special | unsafe | none |
|---|---|---|---|---|---|---|
| USB | 4 | 3 | 0 | 1 | 0 | 0 |
| BOX | 2 | 0 | 2 | 0 | 0 | 0 |
| HID | 3 | 0 | 0 | 0 | 0 | 3 |
| FMT | 2 | 1 | 0 | 0 | 0 | 1 |
| PORT | 4 | 0 | 0 | 4 | 0 | 0 |
| FW | 8 | 1 | 0 | 4 | 1 | 2 |
| SERATO | 1 | 0 | 1 | 0 | 0 | 0 |
| SYS | 6 | 2 | 0 | 2 | 0 | 2 |
| **All** | **30** | **7** | **3** | **11** | **1** | **8** |

A row is counted by the first way its answer column gives. USB-03 also has an optional special step, not in
the kit.
