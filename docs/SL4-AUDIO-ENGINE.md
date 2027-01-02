# SL 4 audio engine: low-latency streaming design, measurements and bug catalogue

This document describes how the SL 4 HAL plug-in (`plugin/SL4Device.m`) moves audio between CoreAudio and the
box, and how it handles the box coming and going and talking to clients (Serato, the control panel). The
driver is the SL 2 driver's engine (pepeleedj/Rane-SL2-Macos-ARM-Driver, `docs/SL2-AUDIO-ENGINE.md` there),
as the SL 3 driver is, with the SL 4's hardware in its place: the design, the reasoning and the SL 2's bug
catalogue apply as they stand, and this document gives the SL 4's differences and its own catalogue. The
SL 4's protocol is in `docs/SL4-COMMANDS.md`.

> What was measured on a box is in "Results" below. The SL 4's other facts come from Rane's driver, API and
> firmware (static analysis, `docs/SL4-COMMANDS.md`); "Still open" at the end lists what is left to check on a
> box.

> **Fixing a playback or capture bug? Start here.**
> 1. Build and install a debug driver: `make install DEBUG=1`, and the test tools: `make latency`.
> 2. Connect a stereo loopback cable from Deck 1's output to Deck 1's input, with Deck 1's PHONO / CD switch on
>    CD (`tools/latency/README.md`).
> 3. Run `tools/latency/restartcheck.sh` and `tools/latency/dptest.sh 60`. Both print PASS or FAIL.
> 4. Reproduce stalls and errors on demand with `tools/latency/bin/sl4dbg` (stall the USB queue, error capture
>    packets), and read the driver's log with `tools/latency/logq.sh`.
> 5. The SL 2's [bug catalogue][sl2-bugs] gives each past bug's symptom and regression test for the
>    shared engine; the SL 4's own entries are below.

## Results

An SL 4 with firmware 1.02, on its USB port B, connected directly to an
Apple Silicon Mac, with the 1.4.0 debug driver (2026-12-02). Loopback on Deck 1 (channel 1) at 48 kHz
and on Aux (channel 9) at 96 kHz:

- `make hwtest ARGS="--loopback"` passes at both rates: status, SL4Api in both slices, the rate
  following the box, thru on decks 1–4, the safety offset, restarts, the glitch tests (30 s with no
  heartbeat; idle and with every core busy), IO buffer sizes, volume and mute, meters, the early read
  under a 20 ms stall, and both fault hooks. Its steps at the box pass too: the SAMPLE RATE switch
  both ways, the Mac sleeping and waking, and unplugging and replugging while idle and mid-stream.
- **Round trip** (DVS estimate, `rtlat`): at 48 kHz 7.5 ms at a 32-frame IO buffer, 8.9 ms at 64,
  11.5 ms at 128, 27.5 ms at 512; at 96 kHz 6.5, 7.2, 8.5 and 16.5 ms. The latency the timestamps don't
  account for is 130 frames at 48 kHz and 225 at 96 kHz, at every buffer size (§4).
- **Capture packets**: 6 frames per microframe at 48 kHz and 12 at 96 kHz, with about one in 1200
  samples moving a frame between neighbouring packets (5/7, 11/13). The box's clock ran 11–30 ppm slow
  of nominal against the Mac's.
- **Channel order, thru, the rate switch**: as `docs/SL4-COMMANDS.md` gives them, each checked.
- A rate change mid-stream: the driver starts the stream again at the new rate about 350 ms after it stopped, as it holds
  the start (`RATE_GAP_MS`, entry 14) [measured: the driver's log, issue #28, 348 and 352 ms]. Serato DJ Pro 2.5.5 then
  stops and starts it twice more as it reconnects, and playback is steady about 1.2 s after the box reported the change
  [measured: the same log, both changes].
- **Stale and odd capture packets at stream start** (entry 9, fixed): every stream began with the end of
  the previous stream's audio (5–12 frames of a tone after a stream that played one), and about 1 in 20
  with an odd-length or overrun packet in its first 0.25 ms, which moved the timeline 5–14 frames until
  the clock tracking brought it back within about 2 s (`rtlat` missed clicks in such streams). With the
  first transfer discarded, at 48 and 96 kHz: no stale audio in any stream (`startcheck`, 10 of 10 at
  each rate), odd packets only in the discarded transfer, sent − captured within 1–2 frames in 81 of 81
  streams, the same latency (130 and 225 frames), and `make hwtest ARGS="--loopback"` passing at both.
- **Transaction lists that crossed a memory page** (entry 11, fixed): with every list in its own aligned
  256-byte block, `make hwtest ARGS="--loopback --no-physical"` passes at 48 and 96 kHz on the debug
  build (19 of 19 run) and on the release package (13 of 13 run). `check-txlists` passes on the installed
  driver. The steps at the box weren't repeated, as the fix moves only where the lists sit in memory.

## What differs from the SL 2

| | SL 2 | SL 4 | Where |
|---|---|---|---|
| USB | `1CC5:0013`, one FX2 with an FPGA | `1CC5:000F`, an ARM7 (LPC2148-class) main processor with an FPGA and **two FX2s, one per USB port** (A and B, for two computers) | `docs/SL4-COMMANDS.md` "Hardware" |
| Channels | 4 in / 4 out, 16-byte frames, 112-byte packets | **10 in / 10 out**, 40-byte frames, **520-byte packets** (13 frames: 96 kHz) | `NCH`, `FRAME_BYTES`, `PKT_MAX` |
| Sample rate | 44.1 or 48 kHz, set by the host (`0x31`) | **48 or 96 kHz, chosen on the box** (its input P0.29); no command sets it. Read with `0x4A`, reported when it changes with `0x4B` | §5 |
| Thru | 2 decks, notes `0x5C`/`0x5D` | **4 decks**, notes `0x5C`–`0x5F`; the fifth stereo pair (Aux) has no thru | `set_thru` |
| Input switch | LINE/PHONO, one switch, reported as note `0x61` | PHONO/CD, one per deck, not reported at all (not visible to software) | — |
| Firmware | FX2 + FPGA in an I2C EEPROM; USB bootloader at bcdDevice `0x0000`; RAM-loaded bootstrap | ARM flash behind a protected **firmware updater**, which enumerates as bcdDevice **`0x9900`** | §6, `tools/firmware/` |
| Reports | `0x40` Hidi | `0x40` Hidi, `0x43` bridge packet, `0x46`/`0x49` the other port's computer left/came, `0x4B` rate change; `0x36 [5]` must be exactly 1 | §7 |
| Serial | the USB serial string | the same constant `"RH.01.00"` on every SL 4 | — |

## Design

The engine (timeline clock, capture with the early read, deep-scheduled playback with late writes, output
volume, teardown on the USB queue, stream generations, hot-plug, the client properties) is the SL 2's,
unchanged except where listed here. Read `docs/SL2-AUDIO-ENGINE.md` §1–§8 there for how it works and why. What macOS
does with any box is in `docs/PLATFORM.md`: the HAL's timeline, how late USB completions can be, and the platform facts
worth knowing.

### 1. Timeline clock (`clk_*`)

Its code is `plugin/engine/clock.inc.m`, and following the box's clock `plugin/engine/clock-track.inc.m`, the same in
the four Rane drivers, which `plugin/SL4Device.m` includes.

As the SL 2's. The box's packets carry 5–7 frames per microframe at 48 kHz and 11–13 at 96 kHz (Rane's kext
accepts exactly those); the clock tracks the box's real count from capture either way. Its USB frame reference comes from
`currentMicroframeWithTime:`, or, on macOS 12 to 15, which don't have it, from when `frameNumberWithTime:`'s number changes
(entry 20).

### 2. Capture

As the SL 2's, the early read included: every capture buffer is filled with `0xFF` (`CAP_MARK`) before it
is queued, and a frame has arrived once the pad bytes of its first and last samples read 0. The SL 4
writes every pad byte as 0, as the SL 2 does [measured: "Still open" item 1]. The ring is 131072 frames
(1.36 s at 96 kHz). [early-read.html][early-read] shows the early read in an interactive diagram: GitHub shows the
page as code, so download it and open it in a browser.

**A stream's first capture transfer (1 ms) is discarded.** When capture starts (alternate setting 1),
the box's FX2 sends two packets of its buffer's stale contents first (240 bytes each at 48 kHz, 480 at
96 kHz; `docs/SL4-COMMANDS.md`, "Endpoint setup"): the end of the previous stream's audio, which clients
heard as 0.25 ms of it again at the start of the next stream. In about 1 stream in 20, a packet of an odd
length (e.g. 472 bytes) or one longer than the transfer asked for (`kIOReturnOverrun`) follows within the
same millisecond. The timeline is placed on the first live packet after that, by its bus time, so the
latency is unchanged. Throughout a stream, a packet that isn't whole frames within one of the nominal 6
(or 12) is treated as errored and filled with silence at the nominal size (`cap_bytes_live`), the window
Rane's kext keeps to (5–7 or 11–13 frames); the early reader leaves such a packet to the completion. Entry
9 below.

**So is each transfer after it until one is whole**: eight good packets, every pad byte 0 (`cap_transfer_whole` in
`plugin/engine/capture-start.inc.m`, the same in the four Rane drivers). At most 16 are discarded in all
(`CAP_START_MAX`); then the stream starts with what there is, as on a connection that damages packets. A normal stream
starts from its second transfer. Entry 73 below.

**On a USB 2 (EHCI) controller the driver chooses a 6 ms input safety offset by itself, and reads only finished packets
early** (`g_late_input`), as the SL 2's does. Only older Macs have one; every other Mac keeps 1.5 ms. It is decided when the box is
opened, before the device is listed, so no app sees it change; a setting somebody chose comes first. The 6 ms was measured
with the SL 2, on a 2010 MacBook Air with macOS 12.7.6 (`docs/SL2-AUDIO-ENGINE.md` there) [measured with the SL 2].

What load 6 ms takes [measured with the SL 2 on the same Air: the debug build, a 128-frame buffer, a glitch test on a loop
while each load ran, 20 s per load at 6 to 12 ms and 120 s at 6 ms, with the early read off, 2026-12-18]: idle, one or both cores busy, and `log show`
run over and over gave no input glitch. A load saturating memory bandwidth (both cores, 3.3 to 3.5 GB/s) gave about 2 brief
glitches a minute, now and then with a stall of 57 to 131 ms. 8, 10 and 12 ms did no better: the glitches come from rare long
stalls in completion delivery, which no offset a DJ would accept covers, so 6 ms stays. Serato in REL hears such a glitch as a
dropout and a small lasting slip (a DVS test on the same Air). The user docs therefore say only what was measured: heavy
background work on an older Mac can cause brief input dropouts; close other apps while playing. Not measured: an SL 4, or
Serato itself, under these loads, and any other kind of load (disk, other USB traffic, graphics), so the user docs give no
examples of one. The SL 4's own few runs on the same Mac, at 6 ms and with 8 ms set by hand, are in "Still open", item 4,
and entry 29: other tests than these.

Which packets are finished there (entry 72):

- The marks can't give a packet's length. A packet is written in whole 64-byte blocks, and the rest of its last block holds
  audio of earlier packets, where it could be traced [measured with the SL 2 on the same Air; inferred for the SL 4]. The SL 4's
  packets are 200, 240 or 280 bytes at 48 kHz and 440, 480 or 520 at 96 kHz, so none ends on a block's edge.
- So ReadInput takes a packet only once the kernel has finished it, with the kernel's count (`cap_frames_ready`). Each of its
  samples, 130 in the largest, must have replaced its mark too. With the SL 2 a packet was finished up to about 0.8 ms after
  its microframe ends, stalls of 20 and 60 ms made no gap, and the least margin at 6 ms was 5.0 ms [measured with the SL 2].
- Each stream is judged there too, by the frames placed differently alone: over 5% of transfers, and the early read is off
  until the box is connected again, which the log says. The offset allows for that.

**Input that goes wrong is counted by its cause.** The HAL gets silence for all of it, but the cure differs:

| Cause | What happened | How the driver knows |
|---|---|---|
| Late | it came whole, after the HAL had asked for it | ReadInput came up short, and the completion then placed a good packet there |
| Missed | the Mac didn't collect it | a gap in the USB frames captured, or a packet that failed with an error of the Mac's own |
| Damaged | it was damaged or lost on the way | a packet's status (`docs/PLATFORM.md`, "What a failed input packet's status means") |

- ReadInput can't tell why it came up short, so it only notes where the input stopped, in one atomic step
  (`cap_fault_short`). The completion that places that frame decides (`cap_fault_late`): a good packet was late; silence
  the driver put there itself was damaged or missed, and is counted as that alone, with the good frames behind it that it
  held up.
- Each cause counts at most once a second, so "3 times" means the same for each: a brief fault, which a person hears as
  one, counts once, and a constant one keeps climbing. The log has every gap, and at a stream's stop one line with the
  packets that failed, by status.
- A failed packet counts only once a good one follows it: an unplug can fail the requests still queued, and that is no
  fault of the cable. The stream's start doesn't count either (input is late only once playback has started and capture
  has caught up with ReadInput), nor what is unresolved when a stream stops.
- A packet that came whole but isn't live audio counts as none of the three. The empty packet at a SAMPLE RATE flip
  mid-stream (`docs/SL4-COMMANDS.md`, "Sample rates and how they are set") is taken to be one [inferred: its status wasn't
  noted].
- Late input counts from when the device was set up (the box connected, or the input safety offset changed), and the
  others from when the box connected. The status (`sl4s`) carries the three counts, and the SL 4 Control Panel warns about
  each.

**Where the code is.** The completions' progress, which the early reader reads (`cap_prog_*`, `pfc_get`), is
`plugin/engine/capture-progress.inc.m`, the same in the four Rane drivers, which `plugin/SL4Device.m` includes. The counts
by cause (`cap_fault_*`, `cap_count`) are `plugin/engine/capture-faults.inc.m`, also the same in the four.

The samples, both ways, are `plugin/engine/samples.h`, the same in the four drivers: `plugin/SL4Mix.h` sets the SL 4's
format, `SAMPLE_S32` (a 32-bit integer, the audio in its top 24 bits, the box's low byte 0), and includes it.
`sample_out` clips each playback sample to full scale (a NaN to 0) and stores it; `cap_frame_to_float` scales each
captured sample's top 24 bits to a float and counts those whose low byte wasn't 0 (`g_cap_pad_nonzero`). The format is
fixed when the driver is built, so the IO thread makes no call or branch for it.

### 3. Playback: deep schedule with late writes (`dp_*`)

Its USB frame clock (`dp_ref_*`) is `plugin/engine/frame-clock.inc.m`, and its start and steering (`dp_start`,
`dp_track_capture`) `plugin/engine/playback-start.inc.m`, the same in the four Rane drivers, which `plugin/SL4Device.m`
includes.

As the SL 2's. Packet sizes are predicted from the box's clock and steered to match capture, as the
box's playback endpoint is asynchronous with implicit feedback from capture (the same arrangement as the
SL 2's); `PKT_MAX` (520 bytes) bounds them at either rate.

### 4. Reported properties

As the SL 2's: input safety offset 1.5 ms (`'sl4i'`), output safety 2.0 ms, output latency 1.5 ms, 32
frames of input device latency. The output stream's latency is 0.6 ms (the SL 2's is 32 frames): the
round trip the HAL's timestamps don't account for, measured with `rtlat` on an SL 4 (firmware 1.02), is
130 frames at 48 kHz and 225 at 96 kHz, part fixed in time rather than in frames, and the reported total
is 135 and 238, slightly over at both rates (entry 7 below); it includes the playback reserve, 2 and 4 frames, added
after those measurements of 2026-12-02 (entry 17). Change them only to measured values.

### 4a. Output volume (`vol_*`)

Its code is `plugin/engine/volume.inc.m`, the same in the three SL drivers, which `plugin/SL4Device.m` includes after
the SL 4's own sizes and tables (`kVolNames`, `kVolObjs`, the level range).

Master and mute, and one volume per output channel: elements 1–10, named Deck 1–4 and Aux (the
channel order, confirmed on a box). The menu bar and the volume keys use the master and mute; Audio MIDI Setup
shows the channels' volumes too. macOS remembers them: the HAL saves them for the device, and sets them again
each time the device is published, as after a replug.

### 5. Sample-rate changes

The SL 4 chooses its rate itself, 48 or 96 kHz, from the SAMPLE RATE switch on its back panel (an input on
its main processor, P0.29), and the host cannot set it: `0x30`/`0x31` don't exist (`0xFF`), and the USB
Audio Class sampling-frequency SET is STALLed (`docs/SL4-COMMANDS.md`, FX2 0x1AD6). So the device publishes
**only the box's rate** (one nominal rate, one format), as Rane's kext does:

- At connect, `refresh_hw_status` reads it with `0x4A` and `rate_follow` takes it. The device is not in the
  HAL's list yet at that point (it is published after the box is opened), so the rate is simply set; the
  HAL reads it when it sets the device up.
- When the box changes its rate it sends `0x4B` (with reports enabled) and switches its clock once the
  FX2 on each active port has passed it on. `hid_read` hands it to `rate_follow`, which asks the HAL for a
  configuration change to the new rate (off the USB queue: the HAL may call back at once). The HAL stops
  IO, `SL4_PerformDeviceConfigurationChange` switches the rate and the timeline (restarting any stream
  still running), and the HAL starts IO again. That start waits until 350 ms after the stream stopped
  (`RATE_GAP_MS`), so Serato DJ Pro 2.5.5 sees the pause and reconnects at the new rate (bug catalogue
  entry 14). The first packets at the new size can reach the driver before the device has switched; they
  are a few milliseconds of wrong-rate audio before the restart.
- The settle check (§6) reads `0x4A` again 2 s after connecting and after a wake, in case a `0x4B` was
  missed.
- A client asking for another rate (Audio MIDI Setup, an app's format) is refused, and the log says the
  rate is set on the box.
- The last rate seen is kept in the plug-in's storage, so after a restart of coreaudiod the device comes up
  at it (48 kHz until a box has been read).

**Where the code is.** The rate policy is `plugin/engine/rate.inc.m`, the same in the four drivers: on the SL 4 the box owns
the rate (`RATE_BY_BOX 1`; 0 where the host does). The device follows the box's rate (`rate_follow`): read with 0x4A at
connect (`rate_at_connect`) and in the settle check (`rate_reconcile`), and reported by the box when its SAMPLE RATE switch
moves (0x4B); a client's other rate is refused (`request_sample_rate`), and the HAL's configuration change (`config_change`)
switches the device with IO stopped.

### 6. Connect, disconnect and status

As the SL 2's, with:

- **Boot mode**: a box in its firmware updater enumerates with bcdDevice `0x9900` (Rane's kext tells it
  apart the same way). The driver never opens it, so `sl4flash` can, and lists the device with
  `boot_mode` set so clients can say the box needs its firmware. There is no RAM-loaded bootstrap to
  detect by version (c.f. the SL 2's 1.02 and the SL 3's 2.25).
- **At connect**: first, as soon as the HID pipes are open, every deck on thru (or as before a replug
  mid-stream): a box that has just powered up passes thru until then. Then the firmware version (`0x01`),
  USB link (`0x0a`), the serial string, the port status (`0x45`: which of the box's ports this Mac is on,
  and whether a computer is on the other one), reports enabled (`0x36`, exactly 1) and a state dump
  (`F0 17 04 F7`: the four decks' thru and note `0x60`), and the rate (`0x4A`).
- **The settle check** (2 s after connecting, 4 s after a wake): with nothing streaming, the decks'
  routing from a state dump is put back if the box lost it (the box itself forces every deck to thru
  while its input P0.20 is high and no USB port is active), against the routing the driver knows
  (`g_routing_known`: what it set, what a client set through it, caught by `deck_catch`, and what the box
  reported); the rate as above; and the box's reports switched on again (`0x36`), streaming or not, in case
  the first try at connect was lost.
- **The decks' policy** is `plugin/engine/deck.inc.m`, the same in the three SL drivers. A deck's command comes from
  the box's facts (`deck_write`: on the SL 4, a Hidi Note On or Off of note 0x5C + the deck, through 0x41). The
  SL 4 has two USB ports (`TWO_PORTS`): no deck is set while a computer is on the other port, and decks the box
  didn't say it could set are owed, and set by the settle check. The decks count as in use from Serato's asking
  or a stream's start even when nothing was sent, so its stream's start doesn't put them on USB over the decks
  it is owed.
- **The routing across a replug mid-stream** is kept for all four decks, as on the SL 2 (entry 53 there).
- **The decks' thru is set at two moments only** (`g_decks_set`), as on the SL 2. The first stream to start takes the
  decks off thru: to USB audio or, for Serato, to how it left them (entry 25). 1 s after the last one stops
  (`STOP_WAIT_MS`) they go back on thru. Nothing in between changes them: a second client, one of two stopping, a stop
  shorter than that second, a rate change or a replug (which waits 5 s for the stream to restart, `RESUME_WAIT_MS`:
  entry 12). What the DJ or an app sets meanwhile stays. Neither moment sends anything with a computer on each port.
- **Two computers**: each of the box's USB ports is a separate USB device, both `1CC5:000F` with the same
  serial. The driver opens the first one it finds; a Mac connected to both ports gets one SL 4 device.
  The other computer's coming and going reaches clients as `0x46`/`0x49` reports and updates `port_b`
  in the status.
- **The rule for thru, settled (2026-12-17).** With a computer on each port, the driver never touches the decks: the
  box has one set of thru switches for both. The rule for two computers is the same for every app,
  Serato too. With one computer, the first stream takes the decks from thru to USB audio (for Serato, to how it left
  them: entry 25), and the last one off puts them back after a delay. In between, each deck is set by hand, and stays
  so across a brief interruption. When the other computer leaves
  with nothing streaming here, that was the last one off, so the decks go on thru, 6 s later.
- **A changeover between two DJs** is done in Serato DJ Pro 2.5.5, not by the driver. Rane's steps (the SL 4 owner's
  manual for Serato DJ, page 10, "Two Computer Connection" and "DJ Changeover",
  <https://www.ranecommercial.com/legacy/pdf/sl4_manual_dj.pdf>): the second computer is plugged in, the first DJ gives
  up a deck's USB source, the second takes it and mixes in, and the first computer is unplugged. A source can be used
  on one computer at a time. The two copies of Serato tell each other by bridge packets (`docs/SL4-COMMANDS.md`, "Bridge
  packets") [read], which the driver and SL4Api pass on in both directions [read]. The rule above fits each step, as
  none of them needs the driver to switch a deck.

**Where the code is.** What the driver reads from a box it has just opened (`hw_read_version` first, then the routing, then
`refresh_hw_status`: the USB link, the serial, the USB ports, the reports turned on and the state dump) is
`plugin/engine/hw-status.inc.m`, the same in the four drivers. The SL 4's own part follows its include: `version_is_loader`
(never true: a box in its firmware updater is known from its bcdDevice, before it is opened) and `box_read_state` (the state
dump); its open then reads the box's rate (0x4A), which the device follows.

Closing the box and telling the HAL the device list changed (`usb_release_hid` to `notify_device_list_changed`) is
`plugin/engine/usb-close.inc.m`, the same in the four drivers. What a USB device is to the driver comes from the box
table, `plugin/engine/models.inc.m`: one row per model (the SL 4 has one), with its product ID and name, the bcdDevice of
its firmware updater (0x9900) and of its firmware (0x0100), and no bootstrap version; `svc_model`, `svc_kind`,
`svc_name`, `usb_match_pid` and `version_is_loader` read it. A step refused once the HID interface is open (a pipe, clearing its halt, a buffer, the first
read) ends the open and undoes it, so the next try starts from scratch (`usb_open_hid`; entry 68). The box arriving and leaving, the settle check after connecting and after a wake, and setting the device up again
for a new input safety offset (`connect_box`, `on_usb_added`, `on_usb_removed`, `settle_check`, `on_power`,
`relist_device`) are `plugin/engine/lifecycle.inc.m`, also the same in the four drivers. Its part for the decks at
connect (`box_before_open`, `box_connected`), the decks at an unplug (`box_leaving`, `box_left`) and what the settle
check checks (`settle_box`) is `plugin/engine/deck.inc.m`, the same in the three SL drivers.
A removal knows the device the driver has open by its registry entry ID (`g_dev_regid`, set when the device is opened
and cleared when it closes), which a terminated service still has, so it needs no lock. A box that is attached but not
running its firmware is one state: the device is listed in boot mode, the box gets no routing and no settle check, and
isn't streamed from. On the SL 4 it is recognised from USB before it is opened (`svc_kind`: its firmware updater,
bcdDevice 0x9900, which is never opened), so `g_loader_open` stays false. The hot-plug notifications, the
scan of what is attached and the search for the box to open all use one matching dictionary (`usb_matching`: the SL 4's
vendor and product IDs); as it starts, the driver logs each SL 4 that search finds ("USB at start: sees Rane SL 4
(1cc5:000f), bcdDevice 0x0100", with ", in its loader" after a box in its firmware updater), or that it finds none.

### 7. The HID path for clients (`sl4h`, `sl4s`, `sl4q`, `sl4m`, `sl4i`, `sl4d`, `sl4t`)

As the SL 2's: `'sl4h'` passes any command to the box and gives the reply back to the process that sent
it (refusals `0xFF`, `0xFE` and `0xFD` included); `'sl4q'` gives every client process the box's
unsolicited reports (`0x40`, `0x43`, `0x46`, `0x49`, `0x4B`), unchanged; `'sl4s'` is `RaneStatusPacket`
(`plugin/RaneStatus.h`, the one layout of the four drivers: the SL 2's fields, the input missed, the input safety offset the
driver would choose and the power supply (note `0x60`, as `ext_power`), then the layout's mark, the box's rate, the
model's product ID, the open device's registry entry ID and the input damaged); `'sl4m'` is 20 peak levels (inputs 1–10, outputs 1–10). `'sl4d'` is written by SL4Api
inside Serato DJ Pro 2.5.5, before Serato asks the box about its decks: a write puts the decks back as Serato left them,
unless they are in use or a computer is on the other port (`app_decks`, entry 25). A read gives 1 from that write until
the decks go on thru again, else 0. `'sl4t'` is the decks' thru. Reading it gives each deck's thru as the status has
it, one byte a deck (1 analogue thru, 0 USB audio), while the box is connected. Writing [deck, 1 or 0] sets that deck
by hand, as a client's own command does: `deck_write`, then `deck_manual` (entry 67), and with a computer on the other
port too, as the THRU rules let either DJ set a deck (the driver's own settings, `set_thru`, send nothing then). The
status waits for the box's report. Refusals: no box (not running), a value not 2 bytes
(bad size), a deck or value out of range (illegal), not taken (unspecified). The SL 4 Control Panel switches a deck
through it, and listens to it so its switches follow a change made elsewhere at once; it reads the decks from the
status. Serato and `sl4panel` send their own commands over `sl4h`, as with Rane's driver. The driver adds no reports of its own (c.f. the SL 2's `0x4F` rate
event: the SL 4's own `0x4B` serves).

The driver tells the HAL each time it queues a report in `sl4q`, when the box opens or closes or its boot mode
changes (`sl4s`), and when a deck's thru changes (`sl4t`: the box's report, the driver's own setting; `deck_status`), so a client listening to either reads it at once (`prop_notify`, in `plugin/engine/usb-close.inc.m`).
It tells the HAL from a queue of its own, as the places these change often hold `g_mutex` inside a HAL call and the
`sl4s` getter takes it; changes made before it is told share one call; and only while the HAL has the device listed
(before then, and while it is out of the list, a client finds the change when the list changes). SL4Api listens to both
(§8).

**Where the code is.** How the driver reads what comes back on the HID IN pipe is `plugin/engine/hid-rules.inc.m`, the same
in the four drivers: a refusal is 0xFD to 0xFF (`reply_refused`); a reply is its command, or a refusal, with its request's
tag (`reply_is_awaited`); anything else is the box's own report when its tag bytes are Rane's vendor ID and 00 (1C C5 00, as
the SL 4 sends them) or zero (`report_is_boxs`), and otherwise a reply that came after `hid_cmd` gave up.

### 8. SL4Api (`tools/SL4Api.m`)

A replacement for Rane's `SL4Api.framework` 2.0.1f1 (Rane's "Sixty-Eight" API), on top of §7, with the same
exports, signatures and return codes. Serato DJ Pro 2.5.5 uses ten of them (`docs/SL4-COMMANDS.md`, "What
Serato DJ Pro 2.5.5 uses"); `tools/sl4apitest.c` checks them as Serato calls them. `make api` checks that it exports
exactly the names Rane's 2.0.1f1 exports for its API, 61 C functions and five C++ ones (`tools/api-exports/SL4Api.txt`,
`tools/check-api-exports.sh`), and nothing else.

What every Rane Api does alike is `tools/RaneApiCore.inc.m`, the same in the Api drivers (`tools/shared.txt`): a
handle per client and its callbacks (`open_handle`, `close_handle`), finding the driver's device and reading its status,
commands through the driver (`hid_request`, `hid_command`), the box's ports at connect (`0x13`, then `0x45`), and its
events. It doesn't poll: it listens to IOKit for the box's USB device arriving and going, as Rane's monitor thread did,
and to the driver's `sl4q` and `sl4s`, which the driver says have changed (`prop_notify`, §7). Reports are read when
`sl4q` changes and passed to every handle's callbacks on the core's own queue (`EVENT_Q_BLOCK`). When the driver has a box
open that the clients haven't been told of, the core asks it `0x13` and `0x45` and calls the port-status callbacks with
the answer (a command left without a reply is asked again, 10 times, 100 ms apart); `{0, 0}` ("gone") only when the USB
device they were told of goes, by its registry entry ID, which the status carries. `SL4Api.m` defines the SL 4's names for it (its properties, `0x13` and
`0x45`, the callbacks with MIDI and the rate) and keeps its own `send_hidi` and `dispatch_report`; its exports wrap the
core.

## Bug catalogue

Each entry: symptom → cause → fix → how to test for it again. Tests marked *(debug)* need a debug
build; *(hook)* uses `tools/latency/bin/sl4dbg`. An entry that names only another box was seen there. "Its entry N" is in
that box's catalogue, and isn't needed to follow the entry. What is still to run on an SL 4 is in `docs/TO-TEST.md`.

**The shared engine.** The SL 2 driver's catalogue (`docs/SL2-AUDIO-ENGINE.md` there) covers the engine
this driver shares: the timeline, capture, the deep schedule, teardown, connect and status handling, the
passthrough, the early read, the rate kept across restarts, the settle check, the routing across a replug,
and the interfaces kept from other drivers. All of it came to the SL 4 in the commit that rebuilt the
driver on that engine; each of its regression tests applies here, with channel 1 for the loopback. The
porting table in `docs/MAINTAINING.md`, section 5, lists which entries needed checking against the SL 4: they
are the entries below.

**Before that commit** the SL 4 driver (a port of an earlier SL 3 driver, written without the SL 4's own
firmware or Rane's SL 4 binaries) had, among the SL 2 catalogue's bugs, the following SL 4-specific ones.

### SL 4

1. **No audio at 96 kHz, and broken audio at 48 kHz whenever the box sends 7-frame packets near its limit.**
   - Cause: packet buffers of 280 bytes (7 frames of 40); the SL 4's endpoints are 520 bytes (13 frames, for
     96 kHz).
   - Fix: `PKT_MAX` 520, from the descriptors.
   - Test: `make hwtest ARGS="--loopback"`, which runs the rate-dependent tests at 48 and at 96 kHz (the SAMPLE
     RATE switch set at the box between them).
   - In the commit that rebuilt the driver.
2. **The device offered 44.1 kHz and set the rate with `0x31`; the box ignored both.**
   - Cause: the SL 2's rate handling. The SL 4 has no 44.1 kHz and no rate command (`0xFF`): the box chooses
     48 or 96 kHz itself. A device at 44.1 kHz (or at 48 kHz with the box at 96) plays at the wrong speed.
   - Fix: the device follows the box (§5): `0x4A` at connect and in the settle check, `0x4B` when it changes;
     only the box's rate is offered.
   - Test: `sl4panel` shows Device rate = Box rate; Audio MIDI Setup lists one rate; flip the box's rate
     with a stream running and the stream continues at the new rate.
   - In the commit that rebuilt the driver.
3. **Firmware version and serial always unknown.**
   - Cause: commands `0x10` (version) and `0x04` (serial) from other Rane boxes: the SL 4 answers `0xFF`.
   - Fix: `0x01` for the version, as Rane's SL4Api; the serial from the USB string (the same on every SL 4).
   - Test: `sl4panel` shows Firmware 1.02.
   - In the commit that rebuilt the driver.
4. **A `0x37` heartbeat, thought to be needed for USB audio.**
   - Cause: carried over from the SL 3 driver's earlier belief. On the SL 4 the FX2 answers `0x37` by itself
     and touches nothing else; Rane's kext never sends it.
   - Fix: no heartbeat, as on the SL 2 (its entry 29) and SL 3.
   - Test: `make hwtest ARGS="--loopback"`: the glitch test runs with no heartbeat.
   - In the commit that rebuilt the driver.
5. **A box in its firmware updater would have been streamed from.**
   - Cause: no boot-mode check; the updater enumerates with the same IDs (bcdDevice `0x9900`).
   - Fix: only bcdDevice `0x0100` is opened; `0x9900` sets boot mode (§6).
   - Test: `sl4flash --update` (with a box): while it runs, `sl4panel` reports boot mode and the driver's log says
     the box is in its firmware updater.
   - In the commit that rebuilt the driver.
6. **A second unplug before the stream restarted could put every deck on thru at the next replug.**
   - Cause: a replug's fallback (thru after 5 s with no stream) still fired when the box was unplugged again
     before it was due: it cleared the remembered routing with the box away.
   - Fix: every unplug moves the fallbacks' window on, so a waiting one does nothing; the next replug
     restores the routing and waits again. From the SL 2 (its entry 59, `c69b7db` there, found by its
     hardware test).
   - Test: unplug mid-stream, replug, unplug again within 5 s, replug within 30 s of the first unplug:
     "Decks routed as before the unplug" after each replug, and one "No stream restarted" line, 5 s after
     the last.
7. **At 96 kHz the reported latency was 17 frames (0.18 ms) short of the real round trip.**
   - Cause: the SL 2's figures, 32 frames of input device latency and 32 on the output stream, fixed in
     frames. Measured on an SL 4, the latency the HAL's timestamps don't account for is 130 frames at
     48 kHz (reported 136) and 225 at 96 kHz (reported 208): part of the box's share is fixed in time, so
     at 96 kHz the frame counts fall short, and a client lining up input with output is off by that much.
   - Fix: the output stream's latency is 0.6 ms (`OUT_STREAM_LATENCY_MS`), so the total is 133 and 234
     frames, slightly over at both rates.
   - Test: `tools/latency/bin/rtlat "SL 4" 1 1 8 128` at each rate: the hidden latency (130 frames at
     48 kHz, 225 at 96 kHz) at or a little under the reported total: the output's device latency
     (`devprobe`'s "Latency (out)") plus 32 frames plus 0.6 ms.
   - Found with `rtlat` in the first hardware session. Commit `5ba8099`.
8. *Withdrawn before release:* leaving the decks' routing to the clients while a computer is on the box's
   other USB port was withdrawn from 1.4.0; "Still open" item 2 says what it needs. Only the code was withdrawn:
   the rule stands (§6, "The rule for thru").
9. **Every stream began with the end of the previous stream's audio, and about 1 in 20 with its input
   and output 5–14 frames apart for 2 s.**
   - Cause: selecting capture's alternate setting 1 makes the box's FX2 reset its endpoint and commit
     two IN packets of its buffer's stale contents (FX2 0x140C–0x1475), the previous stream's last
     12 frames (24 at 96 kHz). The driver selects it at every stream start, so every stream got them;
     Rane's kext selects it once, when it loads. Sometimes a packet of backed-up data follows in the
     same millisecond, of an odd length (472 bytes, 11.8 frames) or longer than the 520 bytes asked for
     (`kIOReturnOverrun`): the driver counted its whole frames as audio, and could place the timeline on
     it.
   - Fix: the stream's first capture transfer is discarded, and the timeline placed on the next live
     packet by its bus time (the latency is unchanged: 130 frames at 48 kHz before and after). A packet
     that isn't whole frames within one of the nominal count is treated as errored, in the completion
     and in the early read (`cap_bytes_live`), as Rane's kext ignores packets outside 5–7 or 11–13 frames.
   - Found by logging each odd packet's position in the stream (debug build), then playing a tone and
     starting a silent stream: 5–12 frames of the tone in 6 of 6.
   - Test: `tools/latency/bin/startcheck "SL 4" <ch> <ch> 10` with the loopback cable (in `make hwtest
     ARGS="--loopback"`): "0 of 10". Debug build: the "odd capture packet" log lines say "discarded at
     stream start", and every stream's `DBG dp result` has sent − captured within ±2 of the reserve (2, or 4 at 96 kHz; entry 17).
   - Commit `99fc554` (the test, `startcheck`: `25d5e5d`).
10. **The SL 4 shared the SL 2's clock domain, so the HAL took the two boxes' clocks as one.**
   - Cause: `kAudioDevicePropertyClockDomain` returned `'RAN2'` (`0x52414E32`), the SL 2 driver's value,
     carried over with its engine. Devices in the same non-zero clock domain are declared to run from
     one clock, so with an SL 2 and an SL 4 on one Mac, an aggregate device of the two could leave out
     the drift correction their separate clocks need.
   - Fix: `'RAN4'` (`0x52414E34`), as the SL 3 uses `'RAN3'`. The driver publishes one SL 4 device
     whichever of the box's ports it is on, so one value is enough.
   - Found by the SL 3 driver's audit of the three drivers' shared code (read).
   - Test: the device's `kAudioDevicePropertyClockDomain`, read through the HAL, is `0x52414E34`,
     different from the SL 2's and the SL 3's (`devprobe` doesn't print it).
   - Commit `3bce310`.
11. **A transaction list that crossed a memory page could panic the Mac.**
   - Symptom: a kernel panic in Apple's XHCI driver (`AppleUSBXHCIIsochronousRequest::update`, a write
     fault). It came within seconds of a stream starting, three times in three runs, on macOS 27.0.1, with an
     SL 2 driver built from this engine.
   - Cause: the playback schedule's transaction lists (8 × 28 = 224 bytes each) were one static array,
     whose position the build fixes.
     - In that build, one list started 0x3f30 into a 16 KiB page, so its last transaction ran onto the
       next page. The kernel faulted writing that transaction's `timeStamp`, at the first bytes of the
       next page [read: the panic reports against the kernelcache, and `nm`].
     - Lists that cross a page with less of the list before the boundary haven't panicked. One rule fits
       every build checked: a list is fatal when 192 bytes or more lie before the boundary [inferred].
     - Any change to the code or data moves the lists, so any build can land on the fatal side. The
       SL 4's 1.4.0 build had two lists crossing a page, though not on the fatal side.
     - The capture lists were `calloc`'ed, so their placement varied from run to run.
   - Fix: every transaction list, playback and capture, is a `TxList`: one 256-byte block, aligned to
     256. 256 divides every page size, so no list crosses one.
   - Found from the panic reports: the process lists showed an SL 2 stream starting at each panic. The
     faulting address then matched that driver's list layout to the byte.
   - Test: `make plugin` runs `tools/check-txlists.sh` (`nm`: `g_dp_tx` and `g_cap_tx` aligned to 256
     bytes in every slice), and `make hwtest` runs it on the installed driver before any stream.
   - Commit `80262d7`.
12. **After a replug mid-stream, or at a client's launch, the decks passed thru for a few hundred ms.**
   - Symptom: an audible burst of the turntables' timecode at the mixer, with Serato DJ Pro 2.5.5: after a
     replug mid-stream (the THRU lamps flashing), and at every launch.
   - Cause, two parts:
     - Serato DJ Pro 2.5.5 stops and restarts its stream at launch and around a reconnect. The driver put
       the decks on thru as soon as the last stream stopped, so each of those stops passed thru until the
       restart: 131 ms after a replug, 320 ms at a launch, 194 ms around a rate flip [measured: driver
       log, 2026-12-03].
     - A box that has just powered up passes thru until the host routes it [measured: the THRU lamps
       flash on at a replug; read: the box forces thru while its input P0.20 is high and no USB port is
       active]. The driver routed it only after its status queries: 72 ms after it appeared, or 272 ms
       when the first open was refused [measured]. macOS refused it at 5 of 36 replugs and 1 of 39 other
       connects, and the second try always worked [measured: one box, the driver logs kept from 2026-12-03 to
       2026-12-17]; what holds the box isn't known.
   - Fix: thru at a stop waits 1 s (`STOP_WAIT_MS`, `thru_restore_later`), and a stream starting or an
     unplug cancels it. At connect the routing goes as soon as the HID pipes are open, before the status
     queries (`usb_open_hid`), but for the version since entry 51. The time before the box enumerates can't be shortened from the Mac.
   - Found: a booth test of 1.4.0 with Serato DJ Pro 2.5.5, and the driver log.
   - Test: `make hwtest`, "thru held across a stream restart" (two streams back to back: no thru read in
     between, and one restore logged, after the second). After a replug mid-stream, the driver logs how
     long the routing took ("routed N ms after the box appeared").
   - Commits `0bcaa86` (the stop wait), `ea099a8` (routing at connect), `638836d` (the test).
13. **Data from a client that wasn't audio played as a full-scale buzz.**
   - Symptom: with Serato DJ Pro 2.5.5 running and nothing playing, a SAMPLE RATE change 96 → 48 kHz
     could leave a continuous harsh buzz on the outputs until the switch went back or Serato was quit.
   - Cause: Serato wrote values around 1e34 into outputs 1-6 (the driver's output meters, which show the
     clients' mix, read about +680 dB) [measured, 2026-12-03]. The driver clipped every sample to
     [-1, 1], so the garbage went out at full scale. NaN wasn't caught either: its conversion to an
     integer is undefined in C.
   - Fix: in ProcessMix, a channel whose samples in that IO buffer include one that isn't finite or is
     beyond +24 dBFS (`MIX_MAX_AUDIO` 16) is silenced for the buffer, before the volume and the meters
     (`mix_mute_non_audio`, `plugin/engine/samples.h`). The whole channel, as the garbage's smaller values would
     still crackle. Overs up to 16 clip as before, and the conversion maps NaN to 0 (`sample_out`). Every
     build logs one line at stream stop if anything was muted.
   - Found: a booth test of 1.4.0, with the meters read while it buzzed; a test client holding its
     stream across the same changes and writing silence got clean output.
   - Test: `make mixtest` (`tools/test-mix.c`), on the Mac with no box. It fails on a copy without the
     limit or the NaN case.
   - Commit `625c48e`.
14. **Serato DJ Pro 2.5.5 followed only some SAMPLE RATE changes.**
   - Symptom: after about 3 changes in 4, Serato carried on at the old rate (and wrote the data of
     entry 13); after the rest it reconnected and showed its sample-rate message.
   - Cause: Serato DJ Pro 2.5.5 doesn't follow the device's rate by itself. It reconnects only when its
     dropout check finds IO stopped for over 200 ms, looking every 100 ms once its stream has run 4 s
     [inferred: a static reading of its binary, and its log: 52 changes, 11 reconnects]. The HAL's stop,
     rate change and start leave about 0.25 s without IO [measured: driver log], so a check landed in
     that window only sometimes.
   - Fix: the first StartIO after a rate change waits until 350 ms after the stream stopped
     (`RATE_GAP_MS`, `rate_gap_wait`), so IO stops for about 0.4 s. The decks stay off thru (`STOP_WAIT_MS`
     is 1 s). The log says how long the start was held.
   - Found: Serato's log next to the driver's.
   - Test: Serato DJ Pro 2.5.5 at the box: each change shows its message, with no buzz.
   - Commit `a00e988`.
15. **A transfer could still be queued when a stream's endpoints were removed.**
   - Symptom: none seen. It is a narrow race in the stop path [read].
   - Cause: `cap_submit` and `dp_submit` run on the USB queue. Each checks `stream_live()` and then
     queues its transfer a few microseconds later. The stop moves the generation on and aborts both pipes
     from the HAL's thread. A handler or retry that passed its check just before can therefore queue a
     transfer after the abort has returned. That transfer is still queued when `usb_release_audio`
     selects alternate setting 0 (no endpoints) and destroys the interface.
   - Fix: `usb_release_audio` aborts both pipes, waits for the USB queue, and aborts them again before
     it releases anything. After the wait nothing more is queued, and the second abort takes what was.
     It is the SL 2's fix (its entry 83), which the SL 4 hadn't taken.
   - Found comparing the stop paths of the SL 2, SL 3 and SL 4 drivers: the SL 2 and SL 3 had the
     second abort.
   - Test: a debug build logs, at each stop, the transfers still queued after each abort
     (`dbg_xf_queued`). `tools/stoplog.sh` reads those lines for `tools/latency/restartcheck.sh` and `make
     validate`, by entry 16's rule.
     The race itself can't be produced on demand.
   - Commit `033ddfc`.
16. **A stop can find all 192 transfers still queued after the second abort.** Open: what the driver logs to
   tell the two causes apart.
   - Symptom: a debug build's "DBG stop: 192 transfer(s) queued and not completed after the second abort",
     every transfer of the stream (64 capture, 128 playback). Seen on the SL 4 once, at the end of
     dptest's loaded stream at 96 kHz: 192 after both aborts, neither logged as failed, and the last of them
     completed 0.2 ms after the release; the run's other 99 stops left 0 after the second abort [measured:
     `validate-20261211-131157`'s driver log, 13:15:06]. None in the 49 stops of `validate-20261208-230647`
     or the 100 of `validate-20261215-153340` [measured: their driver logs]. Seen on the SL 3, whose stop
     path is the same: once, at the end of dptest's loaded stream at 44.1 kHz; 1 of 212 stops in the SL 3's validation run,
     and 1 of about 1,100 across the SL 2's, SL 3's and SL 4's runs before that SL 4 one. The SL 4's stop path has been the same
     since v1.4.2, which took the second abort (entry 15). The next stop counted 0, so the transfers did
     complete, later [measured: the SL 3's driver logs].
   - Cause, not yet known. Two candidates:
     - The kernel delivered the aborted transfers' completions to the USB queue late, after the release
       block had run: completion delivery stalls for 5–30 ms whatever the priority (`AGENTS.md`, "Platform
       lessons"). Of that range, 5–11 ms about once a minute was measured on the SL 2, and up to 30 ms under
       load is other projects' report (`docs/PLATFORM.md`, "Completion latency"); this
       stop came under dptest's load. The more likely, as the next stop counted 0 [inferred].
     - An abort returned early, without aborting. It can't be ruled out: both aborts passed `error:nil`, so
       a refused abort went unseen.
   - Diagnostics, no change to behaviour (the SL 2's, its entry 86):
     - Every build logs an abort that returns NO, with its error ("Stop: the capture pipe's first abort
       failed: …"; `usb_abort`). A line there points to the abort; none, with the debug line below, to
       late delivery. After "USB disconnected", a failed abort is expected and means nothing: the box is
       gone ("Unable to abort IO.", `0xE00002F0`, at every unplug mid-stream on the SL 3).
     - A debug build times the transfers still queued when the buffers are released: "DBG stop: the last
       queued transfer completed N ms after the release" once the count reaches 0 (`dbg_xf_done`), or, if
       it hasn't by the next stream's start, "DBG stop: still N transfer(s) queued X ms after the last
       release, at this stream's start". A time within the 5–30 ms stalls fits late delivery. A count still
       there at the next start means the transfers outlived their buffers' release, which entry 15's
       second abort is there to prevent.
   - Found: the SL 3's validation runs, then its trace of the stop path.
   - Test: `make plugin` and `make plugin DEBUG=1`, with 0 warnings, check-txlists and check-kernel-buffers.
     The stop itself can't be produced on demand; the lines are read from the next runs' driver logs
     (`tools/latency/restartcheck.sh`, `make validate`).
   - `tools/stoplog.sh` reads them, for `make validate`'s driver-log check and `tools/latency/restartcheck.sh`
     alike. It fails a failed abort with the box attached, a "still" line, a count after the second abort with
     no completion line before the next stream starts, and a completion later than 30 ms (the top of the stall
     range). A count that drained within 30 ms passes, as a note ("N stop(s) delivered a completion late (max
     X ms), none failed"). A stop with the box gone is exempt from the count rules: with the device gone its
     completions may never arrive, so a count proves nothing. A log without the completion lines fails any
     count, as before. The SL 3's first run with the lines had one such stop: a count of 1,
     completed 0.0 ms after the release, and no failed abort [measured: the SL 3's driver log, 2026-12-09].
   - Commit `18da0a5`.
17. **The audio slips by one sample: on the SL 2 while another Rane box streams on the same USB bus, and on the SL 4 by
   itself at 96 kHz on a Mac with a USB 2 controller.**
   - Cause, found since: the SL 2's was its playback running dry by one sample, and two samples more in reserve cured it
     beside an SL 4 (13 streams of 15 slipped with none, 0 of 30 with two; its entry 87). The SL 4 keeps the same two at
     48 kHz, and four at 96 (`DP_RESERVE`): its playback is balanced the same way, and its endpoint holds two packets of up
     to 25 frames, so there is room. Both play 0.04 ms later for it, and the latency reported includes them. `sl4dbg reserve <n>`
     *(hook)* sets more or fewer. Test: `make faulttest` checks the first packets and the latency reported.
   - The SL 4 at 96 kHz, by itself, on a 2010 MacBook Air (macOS 12.7.6): one sample of silence went in, 1.0 to 1.8 s after
     the start, in 5 tones of 15 with two samples of reserve, 0 of 14 with four and 0 of 15 with six [measured: 2027-01-01,
     a debug build, 7 s each, in turn]. Four more were recorded that day, at 1.1 to 1.9 s, and at 4.8 s under load; all nine
     were with debug builds. With two, sent − captured fell to 1 for a second or so in all 15 tones, and each slip came then; why
     only some of them slip isn't known. The SL 2 and SL 3 fall to 1 too, on another Mac, without a slip, at 44.1 and 48 kHz: a
     sample lasts twice as long [inferred: that this is the difference].
   - Symptom: on the SL 2, hwtest's 30 s glitch test at 48 kHz had 1 glitch, and `dptest.sh` failed straight after it,
     with an SL 3 and an SL 4 being tested on the same Mac. Both passed when they ran again with the other boxes idle (the
     SL 2's `docs/SL2-AUDIO-ENGINE.md`, bug catalogue entry 87). The SL 4's own glitch tests in that run passed
     [measured: `validate-20261216-092355`], and again beside both boxes' tests on 2026-12-17 [measured:
     `validate-20261217-083351`].
   - What brings it on: a second box streaming, on the same USB bus, with the SL 2 at 48 kHz. An SL 4 that only streams does
     it as often as one in its stress test (`tools/latency/stopstress.sh`). Streams of the SL 2 with a glitch, of 15 each
     [measured: `glitch-conditions-20261217-091622`]:

     | Beside the SL 2 | SL 2 at | With a glitch |
     |---|---|---|
     | Nothing, before and after the rest | 48 kHz | 0 of 15, 0 of 15 |
     | The SL 4's stress test | 48 kHz | 10 of 15 |
     | The SL 4 streaming without a break | 48 kHz | 10 of 15 |
     | The SL 3's stress test | 48 kHz | 1 of 15 |
     | The SL 4's stress test | 44.1 kHz | 0 of 15 |
     | The SL 4's stress test, the SL 2 on another USB bus of the Mac | 48 kHz | 0 of 15 |
     | The SL 4's stress test, the SL 2 on its released driver, 1.4.6 | 48 kHz | 11 of 15 |

   - USB reported no failed playback packet on the SL 4 in any of its streams there, and its driver logged nothing unusual
     [measured: the same run].
   - What it is: the sound carries on at the same level, exactly one sample later [measured: the same entry].
   - Whether another box's streams can do the same to the SL 4 isn't known: its tests beside the others passed,
     but it hasn't had a run like the SL 2's.
   - Diagnostics, debug builds only, no change to behaviour (the SL 2's): the playback completion counts the packets
     whose status isn't success (`dbg_dp_count`), which nothing in the driver looked at. The result line at stream stop
     ends "playback packets failed on USB N of M", and the first 8 in a stream are logged with their status and time.
     A count of 0 means the Mac sent every packet. It can't show one damaged on the way: isochronous packets aren't
     acknowledged.
   - Test: `make plugin` before and after gives the same file, byte for byte. On an SL 4, 280 streams of the stress
     test counted 0 failed of 2,832,576 packets [measured: the same run].

18. **A note from the box that the driver doesn't know left no trace.**
    - Symptom: none seen, which is the fault. Firmware 1.02 sends only the five notes the driver knows [read], but one
      from other firmware, or from a fault, would have gone unnoticed.
    - Cause: `hid_read` logged a report of an unknown type (from 1.4.2), but passed over an unknown note in a `0x40`
      report, a type it does know.
    - Fix: each such note is logged once a connection, in every build. Clients still get every note. The code runs only
      when the box sends a report, so the audio path is as it was: in the release build only `hid_read`'s completion
      and `usb_open_hid` have different instructions [measured: both slices' disassembly, before and after].
    - Test: `make reporttest` (`tools/test-reports.m`, the driver's own source on a stand-in for the box). hwtest's "no
      unknown reports from the box" fails on any since the driver started. Not run on a box.

19. **With a computer on each USB port, the driver switched decks the other one was playing through.**
    - Symptom: on a pretend box, this Mac being plugged in, or its last stream
      stopping, put every deck on thru, and its first stream took every deck off it.
    - Cause: the driver switches the decks by itself at a connection, a stream's start, after the last stop, after a replug
      and in the settle check. The box has one set of thru switches for both ports.
    - Fix: every change the driver makes by itself goes through `set_thru`, which first asks the box who is there
      (`0x45`). With a computer on each port, or no answer after three tries, it sends nothing. An app's own commands go
      through as before. If the box didn't answer at a connection, the settle check tries again, with a stream
      running too. After a replug the box has just powered up and kept nothing, so a silence then doesn't count as a computer
      on the other port for the replug's decks: they stay owed for the stream's restart and the check (`g_owed_thru`).
    - The other computer leaving (`0x46`) with nothing streaming here leaves nobody to put the decks on thru, so the driver
      does, after the wait a replug gets and then the one after a stop (`other_computer_left`, called by the shared
      `port_report`).
    - It replaces the code withdrawn before 1.4.0 (entry 8), which went by a status learned from reports.
    - Test: `make thrutest` (`tools/test-thru.m`, the driver's own source on a pretend box with two ports). Not run with
      two computers.

20. **On macOS 12 to 15 no stream started.**
    - Symptom: seen with the SL 2 (its entry 89, on macOS 12.7.6): the box opened, and the first app to play or record
      through it got nothing. The log, under CoreFoundation: "-[IOUSBHostDevice currentMicroframeWithTime:error:]:
      unrecognized selector". Every release since 1.3.0 has it, as this driver's USB clock came from the same call.
    - Cause: Apple's headers for macOS 12.3, 13.3, 14.5 and 15.5 don't have that call, and the newer ones don't say which
      macOS it is for, so the compiler gives no warning.
    - Fix: the SL 2's. The driver asks whether the call is there. Where it isn't, `frameNumberWithTime:` gives the 1 ms
      frame's number and the time of the call, anywhere in the frame, so the driver asks until the number changes, which is
      the frame's start (`fn_edge`). Everything that uses the clock is as it was, and so is the latency it reports.
    - Test: `make faulttest` measures the clock against a stand-in's own frames. `sl4dbg oldclock 1` *(hook)* uses it on any
      macOS, and the log at the stream's stop says how far it was from `currentMicroframeWithTime:`.

21. **An exception from a USB call left the driver locked.**
    - Symptom: seen with the SL 2 (its entry 90), after entry 20's exception: the driver answered nothing, an unplug went
      unnoticed, and its panel hung, until the audio system was restarted.
    - Cause: the exception left `StartIO` with `g_mutex` locked, and every other way into the driver waits for it.
    - Fix: the SL 2's. Every USB call made under `g_mutex` is in `usb_open_hid`, `usb_open_all`, `usb_stop_streaming`,
      `usb_close_all` or `hid_cmd`, and an exception ends there (`usb_guard`): it is logged and the caller gets an error. In
      the first four the box is closed, and the next use opens it again; in `hid_cmd` only that command fails. The driver is built with `-fobjc-arc-exceptions`, so the interrupted
      function's interfaces are released too.
    - Not covered: USB calls made in blocks on the USB queue, the completions' re-queues and the clock's frame calls. libdispatch
      ends the process on an exception that leaves a block, so one there would stop the driver's host process; every method called
      there is one `check-macos-calls` finds on macOS 12 (the SL 2's 1.5.0 review).
    - Test: `make faulttest`: each of those calls throws in turn, at a stream's start and stop, an unplug, a connect, a rate
      change and a command; the locks are free afterwards and the next stream starts.

22. **On Intel Macs the driver couldn't open the box.**
    - Symptom: seen with the SL 2 (its entry 91): "Failed to open IOUSBHostDevice", 0xE00002C7, at every connect. This driver
      looked for the box the same way.
    - Cause: the box was looked for as an `IOUSBDevice`. On Apple silicon one registry entry answers to that name and to
      `IOUSBHostDevice`; on Intel they are two objects, and IOUSBHost opens only the second.
    - Fix: the SL 2's. The driver, `sl4flash`, `sl4panel` and SL4Api all look for `IOUSBHostDevice`, and the driver opens only
      `IOUSBHostInterface` children. `scan_attached` too: while it asked for the older entry, it could count a box that had
      just gone. The diagnostic lists what each name gives.
    - Test: the SL 2's tester confirmed that a build with the driver's part opens the SL 2 on macOS 12.7.6 [measured with the
      SL 2]. 1.5.0 opened an SL 4 on an Intel Mac with the same macOS [measured, 2026-12-17].

23. **On macOS 12 the audio would be full of gaps: an IO cycle skipped about every 46 ms.**
    - Symptom: seen with the SL 2 (its entry 92), on macOS 12.7.6 once a stream could start (entry 20): about 600 glitches in
      an 8 s test. This driver's timeline is the same.
    - Cause: `GetZeroTimeStamp` worked the latest period boundary's host time out again at each call, from the line as it was
      by then. `clk_track` corrects the line's rate as capture runs, so the same boundary came back some microseconds off, and
      macOS 12's HAL then skipped an IO cycle.
    - Fix: the SL 2's. A boundary once given keeps its host time (`clk_zero`, `g_zts_*`); the next one is on the corrected
      line. The line and its corrections are unchanged. A correction reaches the HAL at the next boundary: 16384 frames,
      0.34 s at 48 kHz and 0.17 s at 96 kHz.
    - Test: `make faulttest` asks while the rate is being corrected: each boundary has one host time. It fails on the code
      before.

24. **After long USB stalls close together, playback could stay silent.**
    - Symptom: seen with the SL 2 (its entry 93), on macOS 12.7.6: during stalls of 10 to 200 ms, playback stopped for 33 s
      while the stream went on, every sample from the apps counted late. This driver's playback schedule is the same.
    - Cause: a stall that runs the 128 ms schedule dry restarts it (`dp_anchor`), and capture restarts too (`cap_submit`). If
      capture's first frame is the schedule's first or later, its completion brings the silence filled in for the whole gap,
      and `dp_track_capture` counted all of it as captured since the restart. So `dp_packet_frames` sent extra samples to
      catch up on audio the box had never been short of, and every write came too late.
    - Fix: the SL 2's. Of the filled frames, only those from the restart on count.
    - Not specific to macOS 12: the code is the same everywhere, and in every release since 1.3.0. The SL 2 hasn't seen it
      on macOS 26 or 27.
    - Test: `make faulttest`, on the driver's own code: after a 124 ms gap at 48 kHz, sent and captured stay within 18
      samples; without the fix they end 11,523 apart.

25. **Serato DJ Pro 2.5.5 opened every deck on INT, however it had been left.**
    - Symptom: a deck left on THRU opened on INT or REL; one left on INT opened as it was [measured: 16 openings, four ways of
      leaving four decks, 2026-12-17]. With the SL 2 each deck opened as the opposite (its entry 94).
    - Cause: Serato counts on the box to keep each deck's thru, as Rane's driver leaves it alone. This driver puts the decks
      on thru when nothing streams and on USB audio when a stream starts. Serato asks about the decks about 100 ms before its
      stream starts, and with the SL 4 asks again 135 to 215 ms after it [measured: SL4Api's trace]. By then every deck was
      off thru, and that answer is the one it goes by.
    - Fix: the SL 2's. SL4Api, inside Serato, first asks the driver for the decks as Serato left them (`kSL4PropAppDecks`,
      `ask_for_decks`). The driver puts them back (`app_decks`), leaves them alone when the stream starts, and notes them
      when it stops, in the plug-in's storage, so over a restart of the Mac too (`app_thru_note`). They go on thru after
      that, as for any app, or if no stream starts within 5 s. SL4Api knows Serato by its identifier,
      `com.serato.seratodj`, so a control panel asking the same leaves the turntables on thru. With another app streaming
      already, the decks are in use and stay as they are. With a computer on each port nothing is put back (entry 19).
    - Known limit: the decks are noted as the stream stops. A Mac that loses power or crashes in mid-stream opens them as
      they were at the stop before.
    - Test: `make faulttest`, "The decks", and the recorded openings: for each of the four ways the recorded run left the decks, the
      opening's question, stream start and second round of questions, with every deck as it was left and nothing sent as the
      stream starts. Without the fix all four fail.

26. **A short stop of an app's audio took a deck off thru.**
    - Symptom: seen with the SL 2 (its entry 95), by reading: with a deck put on thru by hand while an app streams, the app
      stopping and starting again within a second put the deck on USB audio, and what played through it went silent.
    - Cause: every stream's start sent the decks to USB audio, also while the thru of the last stop was still waiting, with
      the decks as the DJ had them.
    - Fix: the SL 2's. The decks are on thru or in use (`g_decks_set`), and only a start that finds them on thru sets them.
      A wait for thru (`decks_back_after`) is ended by a stream's start, an unplug or Serato's asking. With a computer on
      each port, a stream's start sends nothing but counts the decks as in use, so the other computer leaving in mid-stream
      changes nothing until the last stop.
    - Test: `make faulttest`, "The decks": a brief stop, a second app, a rate change and a replug each leave a deck on thru;
      what Serato left is kept, read at start-up, and a value that makes no sense left out. `make thrutest`, "Serato, with
      a computer on each port": its asking and its stream send nothing, and the other leaving in mid-stream changes nothing.

27. **On a USB 2 controller, every stream's start counted as late input.**
    - Symptom: seen with the SL 2 (its entry 96) on a Mac whose USB controller is EHCI (USB 2 only): the status's count of late
      input grew by one with every stream, however long, with no gap in the audio, 20 of 20 streams on macOS 12.7.6. The
      Control Panel would have told the owner to raise the input safety offset, which doesn't help. This driver counts the same way.
    - Cause: what counted was any read capture couldn't fill, from the stream's first capture on. On such a controller nothing is
      read early, and the stream's first read comes before its input has caught up with it: the stream is starting.
    - Fix: the SL 2's. A read capture can't fill counts only once capture has filled one in this stream (`g_rd_served`).
      That alone isn't enough: entry 71.
    - Test: `make faulttest`, "damaged, missed, late": nothing before capture has caught up, one for a short read after; both fail
      on the code before.

28. **The settle check could undo decks the driver had just set.**
    - Symptom: none seen; found by the code review for 1.5.0 [read]. Serato opening 2 s after the SL 4 is plugged in, or 4 s
      after the Mac wakes, would get every deck on thru for the session: entry 25 again. The same for the thru restore after
      a stop landing then.
    - Cause: the settle check notes the decks, asks the box for a state dump, and 200 ms later puts the noted decks back if the
      box reports others. It didn't see that the driver had set them itself in between: Serato's decks put back, or the thru
      after a stop.
    - Fix: the SL 2's (its entry 97). The driver counts its own settings of the decks (`g_thru_sets`, in `set_thru`, only
      when it sends them), and the put-back does nothing if the count has moved since the check began.
    - Test: `make faulttest`: Serato asks during the settle check's dump, and its decks stay; it fails on the code before.

29. **On a USB 2 controller, the HAL kept the 1.5 ms input offset after coreaudiod started with the box attached.**
    - Symptom: with an SL 4, after an install on the 2010 MacBook Air (macOS 12.7.6), the round trip at 64 frames was 8.8 to
      9.1 ms, the 1.5 ms figure, while the driver logged and reported 6 ms, and the glitch test found 33 to 61 glitches at
      48 kHz, each a jump of about half a period of the tone. Set up again at 6 ms: 13.3 ms, and 1 glitch; at 8 ms, none
      [measured, 2026-12-17].
    - Cause: the HAL reads the input offset as it sets the device up. When coreaudiod starts with the box attached, that can
      be before the box is open, so before the driver knows it is on a USB 2 controller (`g_late_input`), and it reads
      1.5 ms. The driver set the device up again only for an open on a later attempt, and compared its own two values, not
      what the HAL had read.
    - Fix: the SL 2's (its entry 98). The driver notes the input offset the HAL last read (`g_hal_safety_us`), and after
      every open of the box sets the device up again if that isn't its choice (`relist_if_hal_stale`). A stream running then
      puts that off (a device can't be set up again under it), so it is tried again once nothing has streamed for a second,
      where the decks go back on thru (also with a computer on the other port, where nothing is sent to the box): not at the
      stop itself, as an app's brief stop would lose the device. The driver logs when a stream puts it off, as that stream's
      input has the HAL's offset.
    - Why setting it up again, not a configuration change: only a configuration change that changes nothing was known not to
      have the HAL read the offsets again. Whether one that does change the offset has it read it is not known: Apple's
      `AudioServerPlugIn.h` names "changing the safety offset" among the changes that must go through
      `RequestDeviceConfigurationChange`, and libASPL's `SetSafetyOffsetAsync` relies on it [read].
      A debug build tries it (`sl4dbg cfgsafety 1`, as the SL 2's does): `relist_device` asks for a configuration
      change instead, and `PerformDeviceConfigurationChange` applies the offset. The test, on a box: with `cfgsafety 1`,
      `sl4panel safety 4` with an app holding the device idle; the log must say "the HAL read the input safety offset:
      4.0 ms" with no device list change, and the app must keep the device. If it passes, the release build changes over.
    - Test: `make faulttest`: the HAL reads 1.5 ms, the box opens on USB 2, and the HAL then reads 6 ms; with a stream running
      at the open, it reads 6 ms a second after the stream stops. Each fails on the code before.

30. **With a computer on each USB port, the other DJ's decks were kept as how Serato left them on this Mac.**
    - Symptom: none seen; found by the code review for 1.5.0 [read]. After a changeover, this DJ's next Serato
      alone would open with every deck as the other DJ had left it (entry 25's put-back), not as this Serato left them.
    - Cause: at a stream's stop, and at the unplug of a changeover, the driver notes the box's thru switches as how Serato left
      its decks (`app_thru_note`). With a computer on the other port the box reports every switch to both computers, so what it
      noted could be the other DJ's.
    - Fix: no note while the box says a computer is on the other port (`g_st.port_b`); the last value noted with this Mac alone
      stays kept.
    - Test: `make faulttest`: with the other port taken, Serato asks, streams, the decks change, and its stop, or unplugging this
      Mac in mid-stream, keeps nothing; each fails on the code before.

31. **On a USB 3 controller, a busy Mac could miss the SL 4's input for moments: "N ms not captured".**
    - Symptom: not seen on the SL 4; the SL 2's #59 (its entry 99): on a MacBookPro13,2 with a USB 3 controller, input missed 26 times
      in about 20 minutes, gaps of 5 to 108 ms, in bursts that came with load. The SL 4's capture queue was the same, 64 requests.
    - Cause: a gap is USB frames with no capture request queued. The driver kept 64 requests of 1 ms queued, each re-queued from its
      own completion, so a completion stall of more than about 60 ms left the next frame passed. The input safety offset can't cover
      it: the input was never collected.
    - Fix: the SL 2's (its entry 99). 256 requests on a USB 3 (XHCI) controller (`CAP_NXF`); 64 on an EHCI one
      (`CAP_NXF_EHCI`; entry 34: now 256 there too). A request refused for a frame more than 64 ahead (`CAP_FAR`) waits
      until it is 64 ahead and asks for that frame again, logged once a stream, so a controller that takes less keeps what
      it takes. At the SL 4's 4,160-byte transfers, the 256 capture buffers are about 1 MB [estimate, from the sizes asked
      for].
    - Test: `make faulttest`: 256 requests queued, those a stand-in refuses as too far ahead asked for once more and taken;
      64 on EHCI (now 256); it fails on the code before. On a box: `sl4dbg stall 100` and `150` during a stream, none "not
      captured" after.

32. **On a USB 3 controller, a stall over about 110 ms could still break the output, and leave Serato's REL playing late.**
    - Symptom: not seen on the SL 4; the SL 2's #59 Serato DVS test (its entry 100), with capture already 256 deep: stalls of 130 to
      165 ms gave output dropouts of 30 to 65 ms, and Serato's track in REL then played 20 to 57 ms late for the rest of the run.
      The SL 4's playback schedule was the same, 128 ms.
    - Cause: the playback schedule held 128 ms, so a longer stall emptied it and it restarted, passing over the positions of the
      frames that got nothing. The driver keeps time through that; the lasting delay is Serato's own response to the output's gap,
      so the cure is not to have the gap.
    - Fix: the SL 2's (its entry 100). 256 transfers on a USB 3 (XHCI) controller (`DP_SLOTS`), and 128 on EHCI
      (`DP_SLOTS_EHCI`; entry 34: now 256 there too). A slot whose request is refused for a frame more than 128 ahead
      (`DP_FAR`) gives the frame back, with its packet sizing as it was, and stays out for the stream, logged once. With
      entry 31, the SL 4's capture and playback buffers are about 2.1 MB [estimate, from the sizes asked for].
    - Test: `make faulttest`: 256 slots; with a stand-in refusing playback more than 150 frames ahead, 144 taken and 112
      left out once, the frames and their positions in a row; 128 on EHCI (now 256); it fails on the code before. On a box:
      `sl4dbg stall 150` during a stream, no playback restart.

33. **On a USB 2 controller, a stream's stop could log "Capture enqueue refused … 63 ahead", and hwtest's restarts failed on it.**
    - Symptom: with an SL 4 on the 2010 MacBook Air (EHCI, macOS 12.7.6), one such line in hwtest's "restarts" at 48 kHz in
      the final 1.5.0 check, which failed that test though every stream had all its clicks [measured, 2026-12-18]. The SL 2
      saw 7 in 143 streams there (its entry 101).
    - Cause: the stop turns the stream off (`g_io_running`), then aborts the pipes; a capture completion already running re-queued
      its request into that window, and the abort refused it. With the SL 2, every refusal came in the last 0.06 to 0.11 s of its
      stream, and the controller took capture and playback 256 deep without one: not a limit of the controller.
    - Fix: the SL 2's (its entry 101). A request refused once the stream has stopped is the stop's own: capture and playback return
      without a word.
    - Test: both builds and `make faulttest`. On a box with a USB 2 controller: hwtest's restarts with no such line.

34. **On a USB 2 controller, a stall over about 120 ms could still break the output.**
    - Symptom: not seen on the SL 4; with entry 32, playback held 128 ms on EHCI, so a longer stall emptied it there.
    - Cause: 128 and capture's 64 were kept for EHCI as all that was known to work, and for refusals later explained as the stop's
      own (entry 33).
    - Fix: the SL 2's (its entry 102). 256 for both on every controller (`DP_SLOTS`, `CAP_NXF`); the far-ahead guards (`DP_FAR`,
      `CAP_FAR`) stay for a controller that takes less. Shown first with the SL 2 on the 2010 MacBook Air with the debug hooks: 256
      and 256, no refusal and no glitch; with a 150 ms stall, no playback restart, the input late as silence (no early read on EHCI).
    - Test: `make faulttest`: 256 for both on EHCI too. On a USB 2 box: `sl4dbg stall 150` during a stream, no playback restart.

35. **A period boundary could still get two host times, when `GetZeroTimeStamp` ran as the clock's line changed.**
    - Symptom: none seen; found by reading (the SL 2's 1.5.0 review). The condition entry 23 fixes, which on
      macOS 12 skips an IO cycle.
    - Cause: `clk_zero` checked the sequence lock, then read the time. A `clk_set` in between took its own, later time, stored
      the boundary at that time on the old line as given (N), and changed the line; the reader's time could then be past
      boundary N+1, which it returned with the old line's host time, and every later call worked N+1 out on the new line.
      It needs a boundary (every 16384 frames) to fall in those few instructions, so it is very rare [inferred].
    - Fix: the SL 2's (its entry 103). The time is read inside the checked section, before the sequence is read again: a
      `clk_set` that takes its time after the reader's changes the sequence first, so the reader tries again.
    - Test: both builds, `make faulttest` (its zero-timestamp checks run from one thread, so they can't make the race).

36. **On a USB 2 controller, the status said the early read was "not judged yet" until a stream had captured for a second.**
    - Symptom: `sl4panel status` and the diagnostic would show "Early Read: not judged yet" on an EHCI controller after every
      connect and every change of the input safety offset, and for good with an app that only plays (the SL 2's 1.5.0 review).
    - Cause: the driver knows at open that the early read isn't possible there (`g_late_input`), but only `early_read_judge`,
      after a second of capture, stored that (`EARLY_NONE`); a connect and a new offset setting stored "not judged".
    - Fix: the SL 2's (its entry 104). The open stores `EARLY_NONE` when it finds an EHCI controller, and a new offset setting
      keeps it there.
    - Test: `make faulttest`: on EHCI, a new setting leaves the state "not possible"; on another controller, "not judged" until
      the next stream. On a USB 2 box: `sl4panel status` right after a connect.

37. **A HID read that completed after its pipe's abort threw could read through a released buffer.**
    - Symptom: none seen; found by reading (the SL 2's 1.5.0 review). The driver's host process would crash.
    - Cause: `hid_read`'s completion read `g_hbuf_in` first and checked that its pipe was still the open one after. When
      `abortWithError:` throws, `usb_fault` releases the HID side with the read still queued, and a report from the box then
      completes it: a NULL buffer, or the next connection's.
    - Fix: the SL 2's (its entry 105). The completion returns first if it was aborted or its pipe is no longer the open one,
      before it reads anything.
    - Test: `make faulttest`: the stand-in completes the HID read still queued after an unplug whose abort throws, with a
      report; on the code before, a segmentation fault.

38. **A failed store of Serato's decks was silent, and not tried again.**
    - Symptom: none seen; found by reading (the SL 2's 1.5.0 review). After a restart, Serato's decks would
      come up from an older stored value with no trace why.
    - Cause: `app_thru_note` noted the decks in memory, then ignored `WriteToStorage`'s result; the next stop saw no change and
      wrote nothing.
    - Fix: the SL 2's (its entry 106). The write's result is checked; a failure is logged once and the write is tried again at
      the next stop, the decks changed or not (`g_app_thru_unsaved`). The in-memory value is Serato's decks for this session
      either way.
    - Test: `make faulttest`: a stand-in store that fails, then works, stores the value at the next stop; it fails on the code
      before.

39. **On a USB 2 controller, an input safety offset kept from an older version went unremarked, and the status said it allowed for the missing early read.**
    - Symptom: none seen; found by reading (the SL 2's 1.5.0 review). An
      older version stored its offset whether or not anyone chose it (hwtest's offset test put 1.5 ms back), and a stored
      offset comes before the driver's own. On a USB 2 Mac that means 1.5 ms, not 6, with no early read, while `sl4panel
      status` said "the input safety offset allows for it" and the Control Panel said nothing.
    - Fix: the SL 2's (its entry 107). The Control Panel warns when the early read isn't possible and the offset is under the
      driver's own, naming it; `sl4panel status` marks an offset that is a setting, with the driver's own beside it, and says
      "use an input safety offset of N ms" instead of "allows for it" when it is under it.
    - Test: `make controlpaneltest`: the warning on USB 2 at 1.5 ms, none at 6 ms, and the one for an early read that doesn't
      work. On a USB 2 box: `sl4panel safety 1.5`, then the status.

40. **On macOS 12 to 15, a frame start overdue and not found was looked for again at every completion, each look holding the USB queue up to a frame.**
    - Symptom: none seen; found by reading (the SL 2's 1.5.0 review). On a loaded Mac, where the looks are
      interrupted, the USB queue would spend much of its time looking, while it also delivers the audio completions.
    - Cause: after 500 ms with none found (`FN_OVERDUE_MS`), `dp_ref_from_frames` waits up to 1.3 ms for the next; one not
      found, or too wide to use, left nothing to say it had just been tried, and the next completion, often in the same
      millisecond, looked again.
    - Fix: the SL 2's (its entry 108). After an overdue look that finds none it can use, the next waits `FN_RETRY_MS` (2 ms).
    - Not changed: the stream's first reference, the tightest of three frame starts, isn't held to `FN_WIDTH_MS`; whether an
      older Mac's frame starts are ever all that wide is entry 20's open measurement (`sl4dbg oldclock`'s counts there).
    - Test: `make faulttest`: with the frame number stuck after an overdue look, the next 5 completions ask for it 0 times, one
      after 2 ms does; the code before asks at each.
41. **Each time the device was added to the HAL's list, the driver told the HAL its DeviceIsAlive had changed, before the HAL knew the device.**
    - Symptom: [inferred for the SL 4] one "PropertiesChanged: the object is not valid" line in coreaudiod's log at each
      connect and each set-up-again, an error-looking line in every diagnostic. No audio effect. [measured on the
      Sixty-series driver, which has the same code: macOS 27.0.1.]
    - Cause: `notify_device_list_changed` sent `kAudioDevicePropertyDeviceIsAlive` on the device whichever way the list
      changed; while the device is being added the HAL hasn't set it up, so it has no such object.
    - Fix: the Sixty-series driver's, as the SL 2's (its entry 109): DeviceIsAlive only when the device leaves the list
      (`device_published()` false); the plug-in's device list and owned objects change both ways, as before.
    - Test: `make faulttest`: the stand-in HAL counts DeviceIsAlive by whether the device was listed; after the device is set
      up again, once while unlisted and never while listed (on the code before, FAIL). On a box: replug with coreaudiod's log
      open, no "the object is not valid".
42. **A removal waited for the driver's lock just to learn which device the driver had open.**
    - Symptom: [inferred] a USB removal on the hot-plug queue waits while a HAL thread holds `g_mutex`, up to about a
      second when a box being opened doesn't answer its commands. The close and the HAL's notification wait with it. No
      case seen on a box.
    - Cause: `on_usb_removed` took `g_mutex` to read `g_dev`'s service, retained it, and compared each terminated service
      with it.
    - Fix: the SL 3 driver's form, as the SL 2's (its entry 110): the open device's registry entry ID is stored when it is
      opened (`g_dev_regid`) and cleared when it closes, before the connection is marked closed; a removal compares each
      terminated service's ID with it, with no lock (`open_device_removed`, shared).
    - Test: `make faulttest`: the stand-in's services have a registry ID; the open device's removal is known by it, another
      device's isn't, and none is when nothing is open; the close clears it. On a box: unplug while streaming and while
      idle, the log says "disconnected" and the box reopens on replug.

43. **An open that failed after its HID pipes left the box looking open, and mute to commands.**
    - Symptom: [read; no case seen on a box] after a HID buffer allocation failed, every later open returned at once, so
      no buffer was allocated, no read queued and no status read: every command failed until an unplug.
    - Cause: `usb_open_hid_do` took the box for open when the device, the HID interface and both pipes were there; the
      buffers come after the pipes.
    - Fix: as the SL 2's (its entry 111): the box is open only once the open has got to the end (`g_hw_connected`). An
      open that failed part way is undone, and the next starts from scratch (entry 68). Found by the four drivers'
      lifecycle comparison (the same code in all four).
    - Test: `make faulttest`: each of the stand-in's two buffer allocations fails in turn (nil); the open fails, and the
      next allocates both, queues the read and marks the box connected.
44. **Retries and settle checks ran against whichever box was attached by then, and a settle check could open one.**
    - Symptom: [read; no case seen on a box] after an unplug and a replug within 2 s, the first connection's settle check
      ran against the second, and its retries, if it was still retrying, ran beside the second's. A settle check on a box
      that wasn't open (after a fault, say) opened it, without the routing an open at connect sends, and without a relist
      check.
    - Cause: `connect_box`'s retries and `settle_check` checked only that a box was present; `settle_box` opened the box
      with `usb_ensure_hid`.
    - Fix: as the SL 2's (its entry 112): each connection has a number (`g_conn_gen`), counted up by each arrival and by
      the reopen of a restarted box; the retries, the settle check after connecting, its state dump's follow-up and the
      one after a wake carry the number of the connection they are for, and do nothing for another. The settle check runs
      only on a box that is open. Found by the four drivers' lifecycle comparison (the same code in all four).
    - Test: `make faulttest`: with a newer connection started, a settle check for the older sends nothing and its retry
      opens nothing; for the current one it runs; on a box attached and not open it opens nothing.
45. **A stream could start on a box being unplugged.**
    - Symptom: [read; no case seen on a box] a client's StartIO between an unplug's notification and its close opened the
      departing box's interfaces and queued transfers on it; the close then stopped that stream and recorded it for a
      resume.
    - Cause: `on_usb_removed` cleared `g_box_present` before taking `g_mutex`, and `StartIO` never checked it: it opened
      whatever box was still open, or could be found.
    - Fix: as the SL 2's (its entry 113): the unplug clears `g_box_present` under `g_mutex`, and `StartIO` refuses
      (`kAudioHardwareNotRunningError`) when it is false, so a stream either starts before the unplug, which stops it, or
      not at all. Found by the four drivers' comparison (the same code in all four).
    - Test: `make faulttest`: with a stand-in box open but `g_box_present` false, StartIO is refused and opens nothing; with
      it true again a stream starts (on the code before, the stream started).
46. **The device was listed before the box was open, and after a refused first open, with the last connection's input safety offset.**
    - Symptom: [read; no case seen on a box] the HAL could read the device in its list from the moment a box arrived,
      before it was open; when the first open was refused (entry 12 has how often), the HAL was told the device was there
      and set it up with the input safety offset of the previous connection's controller, then had to be set up again
      after the retry opened the box.
    - Cause: `on_usb_added` set `g_box_present`, which lists the device, before `connect_box`, and told the HAL after the
      first try whatever its result.
    - Fix: as the SL 2's (its entry 114): a box running its firmware is listed once its first open has settled
      (`g_box_settled`): when `connect_box` opened it, or after its last try. `hal_sync` tells the HAL whenever the listing
      differs from what it was last told (`g_hal_listed`, noted in `notify_device_list_changed` before the HAL is told, as
      the SL 4 did for its rate following; now shared). A box in its firmware updater is listed at arrival, as before.
    - Test: `make faulttest`: a try that fails with one left tells the HAL nothing and lists nothing; the next, which
      opens the box, lists it and tells the HAL once; a last try that fails lists it once too.
47. **A box that restarted while streaming left its clients on a dead stream, and its new device's arrival sent commands to the old one.**
    - Symptom: [read; no case seen on a box] when a box restarts, its new USB device can arrive before the old one is
      removed. The arrival then routed the decks through the old device's pipes (each command timing out), and the
      removal closed the old device and opened the new one without telling the HAL: the device stayed listed, its
      clients' stream had ended with the old device, and nothing told them to start again.
    - Cause: `on_usb_added` ran `connect_box` for any arrival, and `connect_box` found the old device still open; the
      removal's reopen kept the device listed throughout, so no notification was sent.
    - Fix: as the SL 2's (its entry 115): an arrival while a device is open (`g_dev_regid`) sends nothing and waits; the old
      device's removal opens the new one as a new connection (`connection_begin`, which the arrival uses too) and, if
      clients were streaming, sets the device up again (`relist_device`), so the HAL tells them and they start again.
    - Test: `make faulttest`: with a stand-in box open, a new device's arrival sends no command and starts no connection
      (on the code before, FAIL). The removal's half needs a device still attached, which the stand-in can't report: on a
      box, restart it while streaming.
48. **After a replug, the offset the HAL had read for the previous setup was compared with the new one's.**
    - Symptom: [inferred; no case seen on a box] after the box moved between a USB 2 and a USB 3 port, the relist check after
      its open could find the HAL's last read (for the old setup) different from the driver's choice, and set the device
      up again for nothing, or skip one it needed until the next idle second.
    - Cause: `g_hal_safety_us`, the offset the HAL last read, was kept across the device leaving the list.
    - Fix: as the SL 2's (its entry 116): `notify_device_list_changed` forgets it (-1: not read) when it tells the HAL the
      device has left the list; the HAL reads it again when it sets the device up.
    - Test: `make faulttest`: after an unplug the offset read is forgotten, and the relist check after it does nothing (on
      the code before, FAIL).
49. **A box arriving with its firmware cleared boot mode while another, in its firmware updater, was still attached.**
    - Symptom: [read; no case seen on a box] with a box in its firmware updater attached, a second box running its
      firmware arriving set the status's `boot_mode` to 0 until the next removal, so the firmware tools couldn't see the
      box needing its firmware.
    - Cause: `on_usb_added` set `g_boot_mode` false for every arrival with firmware.
    - Fix: as the SL 2's (its entry 117): the arrival leaves boot mode as it is; each removal works it out again from what
      is still attached (`scan_attached`).
    - Test: `make faulttest`: with boot mode on, a box with firmware arriving leaves it on (on the code before, FAIL).
50. **A device with the box's IDs and an unexpected bcdDevice was listed as a box that never opened.**
    - Symptom: [read; no case seen on a box] a device with the SL 4's vendor and product IDs and a bcdDevice other than
      0x0100 or 0x9900 (or none readable) was taken for the box running its firmware: listed, then ten failed opens, as
      the open takes only 0x0100.
    - Cause: the arrival and the scan of what is attached counted anything that wasn't the firmware updater as the
      firmware; the open had its own, narrower, test.
    - Fix: as the SL 2's (its entry 118): one classifier, `svc_kind`: 0x0100 the firmware, 0x9900 the firmware updater,
      anything else neither (`SVC_UNKNOWN`, a kind of its own, so a driver that matches other devices too never logs those
      as the box), left alone and logged at its arrival (one that can't be read, as 0xffff). It isn't read again: macOS
      publishes it before it announces the box (`docs/PLATFORM.md`). The arrival, the scan and the open
      (`find_box_service`, now shared) all use it.
    - Test: `make faulttest`: the stand-in's bcdDevice is set: 0x0100 is the firmware, 0x9900 the updater, 0x1234 and
      none are neither, and an arrival of one is left alone (on the code before, FAIL).
51. **The open routed the decks before it asked the box's version.**
    - Symptom: [read] at each open the SL 4 driver sent its idle routing (0x45, then the 0x41 notes) before the version
      (0x01); the SL 2 and SL 3 drivers ask the version first. No fault on the SL 4, whose firmware updater is never
      opened, but the open was a different sequence from the other drivers'.
    - Cause: the version was read in `refresh_hw_status`, after the routing.
    - Fix: `hw_read_version` reads it, and clears the status fields the open reads afresh, first at each open, before the
      routing; `refresh_hw_status` reads the rest after it. One round trip more before the
      routing.
    - Test: `make faulttest`: the stand-in records the commands at an open: 0x01 first, then 0x45 and the routing (on the
      code before, FAIL).
52. **The samples were converted by code of each driver's own, in four forms.**
    - Symptom: none: the same conversions, written four times over (the SL 4's and the SL 2's word for word, the SL 3's
      and the Sixty's by their formats), so a fix to one reached the others only by hand.
    - Fix: as the SL 2's (its entry 121): `plugin/engine/samples.h`, shared, replaces the conversions in the driver and
      `plugin/SL4Mix.h`, which sets `SAMPLE_FORMAT` (S32), and gives `sample_out`, `cap_frame_to_float` and
      `cap_frame_to_float_live`, chosen when the driver is built. Every conversion keeps its arithmetic.
    - Test: `make mixtest`: the clipping and known samples, and -1 to 1 out and back within two 24-bit steps, the
      early reader's conversion the same. The driver's code before and after (`otool -tV`, both slices, both builds):
      the same instructions by count on arm64; on x86_64 two fewer register moves and one alignment no-op of another
      width, the arithmetic the same.
53. **A SAMPLE RATE switch moved and moved back quickly left the device at the other rate.**
    - Symptom: the device at 96 kHz with the box at 48 kHz (or the reverse) until a replug or a wake: wrong speed and
      pitch, then dropouts. Found by a review of the code.
    - Cause: `rate_follow` compared the box's rate with `g_sr`, the device's, and asked the HAL to switch; the HAL's
      configuration change then applied the rate the request named. A switch moved back before the HAL acted was
      taken as nothing to do, and the stale request then set the old rate. A request the HAL refused or aborted was
      never asked for again; the stream start only logged the difference. And a box's rate taken while the device
      wasn't listed could be written just after the HAL had read the old one, as the device was listed.
    - Fix: `config_change` takes the box's last reported rate (`g_st.box_rate`), not the request's; a stream starting
      at another rate than the box's asks for the switch again (`rate_at_stream_start`), and a refused request is
      logged; `rate_follow` asks for the switch as well when the device was listed as it took the box's rate.
    - Test: `make faulttest`: the switch moved and moved back before the HAL acts, the device stays at the box's
      rate; a request the HAL aborted is asked for again as a stream starts; the device listed as the box's rate is
      taken, the change is asked for too. Each fails on the code before.
54. **A box opened by a HAL thread before its arrival ran was never connected, nor any box after it.**
    - Symptom: none seen; the window is narrow. With a box's arrival held up on the hot-plug queue, a client's
      passthrough command (Serato, the panel, the flasher's version poll), a rate change or a configuration change opened
      the box from a HAL thread. Its arrival then waited for that device's removal as for an old one's: the device was
      never listed, and after the unplug every later arrival waited the same way, until coreaudiod restarted.
    - Cause: the open searched for a box whenever none was open, whether or not the hot-plug queue had begun a
      connection; and `on_usb_added` deferred on any open device, without comparing its registry entry ID with the
      arriving one's.
    - Fix: as the SL 2's (its entry 123): `find_box_service` returns nothing until the hot-plug queue has begun a
      connection (`g_box_present`); `on_usb_added` defers only for another device than the open one, and leaves the open
      one alone when it is already connected.
    - Test: `make faulttest`: a box asked for before its arrival is neither searched for nor opened; the arrival of the
      device that is open connects it if it wasn't, and does nothing if it was. Both fail before.
55. **A box unplugged during a relist: the HAL was told the device left a second time.**
    - Symptom: none heard. Unplugged within the half second a relist takes (a safety-offset change, or a restart while
      streaming), the HAL got a second DeviceList change, and an IsAlive change for a device it had already dropped; the
      log said "Device set up again" for a device that wasn't.
    - Cause: the relist's delayed block told the HAL unconditionally.
    - Fix: as the SL 2's (its entry 124): the block ends with `hal_sync()`, which tells the HAL only if the listing
      changed, and logs "set up again" only if the device is listed.
    - Test: `make faulttest`: a box unplugged during a relist, the HAL told once (fails before); and a box that restarts
      while streaming, out at once and back half a second later.
56. **While a restarted box's new device waited, the old connection's settle check still talked to the old device.**
    - Symptom: none seen. With the new device's arrival first and the old one's removal later, a settle check queued at
      the old connect or at a wake falling between them sent HID commands to the dead device, each waiting out its
      timeout under `g_mutex` on the hot-plug queue, which delayed the new device's open.
    - Cause: the arrival that defers didn't end the old connection, so its queued work still passed the connection
      number check.
    - Fix: as the SL 2's (its entry 125): the deferral moves `g_conn_gen` on, which ends the old connection's queued work.
    - Test: `make faulttest`: the old connection's settle check sends nothing once the new device waits (fails before).
57. **A restarted box's waiting device was never connected if something else closed the old one first.**
    - Symptom: none seen. A USB error that closed the old device first (`usb_fault`) left its removal not "ours": the box
      stayed listed but closed, with no connect-time setup and no settle check, until a StartIO or a passthrough command
      opened it.
    - Cause: only the removal of the device that was open opened the waiting one.
    - Fix: as the SL 2's (its entry 126): the deferral keeps the connection number it ended and the old device's registry
      entry ID (`g_waiting_gen`, `g_waiting_old`); while no connection has started since, a removal that finds the old
      device no longer open opens the new one.
    - Test: `make faulttest`: the old device closed by a USB error, its removal still opens the new one (fails before).
58. **A client's deck change the box didn't report could be undone at Serato's next launch, or after a replug.**
    - Symptom: none seen. Where the box didn't report a client's deck command, the DJ's deck choice in Serato DJ Pro
      2.5.5 was put back as it had been at Serato's next launch, or when the box came back after a replug mid-stream.
    - Cause: `app_thru_note` and `box_leaving` read the status's `thru`, which follows the box's reports only.
    - Fix: as the SL 2's (its entry 127): both read `g_routing_known`, what the driver set, what a client set through it
      (`deck_catch`) and the box's reports. The status still shows only what the box reported.
    - Test: `make faulttest`: a client's deck change the box doesn't report is kept as Serato's and put back after a
      replug. The deck cases' "the DJ sets the decks" step is now a client's command through the driver, then the box's
      report.
59. **The driver noted decks as set that the box hadn't taken.**
    - Symptom: none seen. A deck command that timed out or was refused (the SL 4's `0xFE` with its Hidi queue full, a box
      still starting up) was noted as done: the status showed a routing the box never confirmed, the log said "Analogue
      thru restored" or "Serato's decks put back", and Serato's kept decks and a replug's resume copied it.
    - Cause: `deck_write` ignored `hid_cmd`'s result, and `set_thru` returned true whatever happened.
    - Fix: as the SL 2's (its entry 128): `deck_write` returns whether the box took the deck; `set_thru` notes only the
      decks it took, and if any wasn't, returns false and marks the decks owed. Owed decks, until now only the SL 4's
      unanswered `0x45`, are kept on every box, and the settle check sets them.
    - Test: `make faulttest`: deck commands the box doesn't take leave the known routing and the status as they were, are
      owed, and are set by the settle check (fails before). The fault harness's stand-in takes deck commands as the box
      does (their tag back), and refuses them on request (`decks_refused`).
60. **Decks owed to Serato while idle were dropped by the settle check, and its stream then got every deck on USB.**
    - Symptom: none seen. Serato DJ Pro 2.5.5 asked for its decks and the box didn't take them (`0x45` unanswered just
      after connecting); the settle check that followed, before Serato's stream started, put every deck on thru and
      dropped Serato's claim; its stream then put every deck on USB, the inversion `app_decks` exists to prevent.
    - Cause: with nothing streaming, the settle check paid owed decks by running the idle routing again, whatever they had
      been owed for.
    - Fix: as the SL 2's (its entry 129): the settle check sets the owed decks as they were asked for, streaming or not.
    - Test: `make faulttest`: Serato's decks owed while idle are set by the settle check as Serato's, and its stream keeps
      them (fails before).
61. **Owed decks were tried again only by the settle check, so decks owed after it were never set.**
    - Symptom: none seen. Decks the box didn't take, or with `0x45` unanswered, at a stream's start long after the connect
      stayed on thru for the whole stream, with timecode to the mixer; at a stop, they stayed on USB with nothing
      streaming.
    - Cause: the settle check runs 2 s after a connect and 4 s after a wake, and nothing else tried owed decks again.
    - Fix: as the SL 2's (its entry 130): owed decks are tried again 500 ms later, up to four times, while no other setting
      has been made and the box is the same connection (`owed_retry_later`); a stream's start sets decks owed to it. Each
      try goes through `set_thru`, which asks `0x45` again and leaves the decks alone with a computer on the other port.
    - Test: `make faulttest`: Serato's owed decks are set as its stream starts, and a stream's within a second (fails
      before); the case for an unanswered `0x45` as Serato asks now expects its stream's start to set them.
62. **A computer that left the SL 4's other port unannounced was never noticed.**
    - Symptom: none seen. If the box's `0x46` (the other computer gone) reached this Mac while its reports were off
      (asleep, or before the settle check turned them on again), `port_b` kept saying a computer was there: the decks
      stayed on USB with no DJ, the status showed a phantom second computer, and Serato's decks weren't noted.
    - Cause: only the `0x46` report led to `other_computer_left`, and nothing asked `0x45` again.
    - Fix: as the SL 2's (its entry 131): the settle check asks who is on the ports (`ports_ask`, which `set_thru` uses
      too); a computer gone from the other port is handled as if the `0x46` had come. The decks are still left alone
      while a computer is on the other port, or while the box doesn't say.
    - Test: `make faulttest`: a computer gone from the other port unannounced is noticed by the settle check, and the
      decks go back on thru (fails before).
63. **Serato's stream starting more than 5 s after it asked for its decks got every deck on USB.**
    - Symptom: none seen; the gap between Serato's asking and its stream isn't measured (a slow launch or library load).
      The decks went back on thru after 5 s, Serato's claim was dropped, and its stream then put every deck on USB, the
      Serato DJ Pro 2.5.5 inversion `app_decks` exists to prevent.
    - Cause: the claim lasted only the 5 s wait; the stream's start didn't know whose stream it was.
    - Fix: as the SL 2's (its entry 132): the driver keeps the device's clients with their processes (`SL4_AddDeviceClient`,
      `SL4_RemoveDeviceClient`, `deck_client_added`) and the process that asked (`app_decks`, from the property write's
      process ID). When that process's stream starts it gets its own decks, however late; another app's stream gets USB
      audio; the claim ends with the process's last client.
    - Test: `make faulttest`: Serato's stream starting long after it asked gets its own decks; another app's stream after
      the same wait gets USB audio; once Serato's process has gone, nothing is kept (fails before).
64. **A closed Api handle's callback could still run after its close returned.**
    - Symptom: none seen. The Api core calls each handle's callbacks on its poll queue from a copy of the open handles; a
      handle closed meanwhile, on the client's own thread, still had its callback called after `RH_close` returned. A
      client that freed what its callback reaches on close (on quitting, or switching device) would crash.
    - Cause: `close_handle` didn't wait for the poll queue. Rane's library has the same window: not a regression, but it
      breaks "no handle used after close".
    - Fix: as the SL 2's (its entry 133): `close_handle` waits for the poll queue, unless called from it; every block on
      the queue is a `POLL_Q_BLOCK`, which notes its thread, SL4Api's own (`RH_set_midi_channels`) included.
    - Test: `make apicoretest` (new for the SL 4, from the SL 2's test, in `make hosttests`): a handle closed while
      another's callback runs gets none of its callbacks once its close has returned (fails before, three runs of three).
65. **A box the driver never opened was waited for on every Api call.**
    - Symptom: none seen. If the driver couldn't open an attached box (macOS refused the open, or something else held the
      device), every Api command, `RH_is_connected` and Serato's deck request waited the full 2 s for it before returning
      12: a client calling on its main thread stalled 2 s a call for as long as the box stayed so.
    - Cause: `ready_hal_device` waits up to `READY_WAIT_MS` for the driver to open a box that has just arrived, and nothing
      remembered that the wait for the same arrival had already timed out.
    - Fix: as the SL 2's (its entry 135): the registry entry whose wait timed out is kept (`g_ready_timed_out`); calls
      for the same arrival return at once, and a new arrival is waited for again.
    - Test: `make apicoretest`: a box the driver doesn't open is waited for once (2 s), not again for the same arrival,
      and again for a new one (fails before).
66. **One failed status read told the Api's clients the box had gone; a reply a little late gave them no port.**
    - Symptom: none seen on a box. The Api core polled the driver every 15 ms and took any poll that didn't find the box
      open (the status read failing once, the device list changing, coreaudiod restarting, the driver closing and
      opening the box again) for the box gone: every client, Serato DJ Pro 2.5.5 included, got `{0, 0}`, then a fresh
      connect, as if it had been unplugged. And a `0x45` unanswered at connect gave `{0, 0}` for good.
    - Cause: "gone" came from the driver's status, not from the USB device; Rane's libraries say it only when IOKit
      says the device has gone.
    - Fix: as the SL 2's (its entry 136): no polling. IOKit's notifications for the box's USB device (its removal the only
      "gone", and only for the device the clients were told of); the driver tells the HAL when its queue or status
      changes (`prop_notify`, §7), and the core listens to both and to the device list. The
      connect sequence runs once for each device the driver opens, asked again for a command without a reply, up to 10
      times. SL4Api's own block on the core's queue is an `EVENT_Q_BLOCK`.
    - Test: `make apicoretest`: a failed status read and a reopen of the same device tell nothing; only the told device's
      removal is "gone"; a restart's new device first gives `{0, 0}` then its port; the listeners follow a list change and
      read what was queued meanwhile; `0x45` asked again, and `{0, 0}` after 10. On a box: `tools/lifecycle.sh`'s listen
      step, and Serato DJ Pro 2.5.5 with this SL4Api.
67. **A deck switched by hand could be switched back by the driver's own paths.**
    - Symptom: none seen on a box; each window is short. A deck the DJ switched through a client (Serato, `sl4panel thru`
      or `usb`) went back to how the driver had it:
      - when switched in the settle check's wait for the box's state, 200 ms, 2 s after a connect and 4 s after a wake;
      - when switched before an owed retry, up to 2 s after the box refused a setting;
      - when switched between a replug mid-stream and its stream's restart, up to 5 s.
    - Cause: a client's command updated only the routing the driver knows (`deck_catch`), and three automatic paths keep
      their own copy of the decks and write it back. The settle check compares the status with its copy from before its
      wait, and a setting by hand didn't count as one made meanwhile (`g_thru_sets`). The owed retries put back
      `g_owed_thru`. A replug's restart puts back `g_resume_thru`. Ben's rule: "First onto the stream and last dj off the
      stream are the only times modes are set or reset automatically. All other settings are manual." Found by the
      fresh-eyes probe of the thru property's plan (12-25), as the property would have the same gaps.
    - Fix: one place for a setting by hand, `deck_manual` (shared `plugin/engine/deck.inc.m`), which `deck_catch` calls.
      It updates every copy: the routing the driver knows, the owed decks, a replug's decks and the settle check's count
      of settings.
    - Test: `make reporttest` (shared `tools/test-reports.inc.m`), each through `deck_catch`: a deck set by hand during the
      settle check's wait, before the owed retry, and before a replug's stream restarts is kept (each fails before).
      Release driver: only `deck_catch` changes (otool, both slices).
68. **A USB call refused as the box was opened was ignored, and the box taken for open.**
    - Symptom: [read; no case seen on a box] a refused halt clear or first read was passed over: the open went on, no reply
      could arrive, and the box counted as connected with no version, rate or status. A refused configuration or pipe
      ended the open with no line in the log. And after a refused try at taking the HID interface back from another driver,
      the driver didn't try again until a replug.
    - Cause: the results of `configureWithValue:` and `clearStallWithError:` weren't read; a refused first read was left to
      the retry that serves an open box, 100 ms later; and `g_hid_reconfigured` was set before the configuration was. An
      open that failed kept its HID interface for the next try, which can't work on an interface that has gone (setting
      the configuration again ends the interfaces open on it).
    - Fix: as the SL 2's (its entry 138): a refused step ends the open, with a line in the log saying which. Once the HID
      interface is open, `usb_open_hid` then undoes it all (`usb_release_hid`), and the next try, 100 ms later at connect,
      starts from scratch. While that interface is still to come, the device is kept, as before. The box's firmware
      accepts a halt clear on both HID endpoints (`docs/SL4-COMMANDS.md`, "Transport") [read: its disassembly], so
      checking the result refuses no working box. A read refused later, on an open box, is still tried again. Found by
      DJTTN, in a patch for this driver; the same code in all four.
    - Test: `make faulttest`, where the stand-in now refuses calls as well as throwing: each pipe, halt clear and buffer and
      the first read refused in turn; a refused configuration, then a HID interface that appears late; and an interface
      held by another driver with the configuration refused (each fails on the code before).
69. **A refused streaming setting was logged as "Failed to open Isoch pipes".**
    - Symptom: [read; no case seen on a box] when macOS or the box refused an audio interface's alternate setting 1, which
      has the isochronous endpoint, the stream didn't start and the log said only that. Which interface it was, and that
      the setting was refused rather than the endpoint missing, was lost.
    - Cause: the results of `selectAlternateSetting:` weren't read; the pipe asked for next wasn't there.
    - Fix: as the SL 2's (its entry 139): `open_isoch_pipe` selects the setting and opens the pipe, and logs which of the
      two failed, on which interface. As before, the audio interfaces are let go and the box stays open. Found by DJTTN, in
      the same patch as entry 68's.
    - Test: `make faulttest`: the playback and the capture setting refused in turn: StartIO fails, the log names the
      interface, and the next stream starts on the same open box (fails before).
70. **Input damaged on the way was counted as late, and missed input as both.**
    - Symptom: [read; not seen on a box] with a poor cable, plug, port or hub, some of the input's packets arrive damaged.
      The driver put silence in their place, as it should, and said nothing of them: a release build logged nothing. If
      ReadInput had wanted the frames by then, the status counted late input, and the Control Panel advised a longer input
      safety offset, which can't help. Missed input counted as late too, many times over, as each IO cycle counted.
    - Cause: the count was of ReadInput's symptom, a read it couldn't fill, not of what caused it.
    - Fix: as the SL 2's (its entry 140): each fault is counted by its cause, late, missed or damaged, at most once a second each
      (`plugin/engine/capture-faults.inc.m`; "Input that goes wrong is counted by its cause", above). The Mac's own
      controller errors count as missed. A stream with failed packets logs one line at its stop, with their statuses.
    - Test: `make faulttest`, "damaged, missed, late": each cause alone counts only itself, a mix counts each, constant faults
      count once a second, and an unplug, a stream's start and another stream's short read count nothing (fails before). On a
      box: `sl4dbg errpkts 20` *(hook)* makes packets damaged, `sl4dbg lose 50` *(hook)* missed ones.
71. **On a USB 2 controller, a stream's start still counted as late input.**
    - Symptom: seen with the SL 2 (its entry 141) on the 2010 MacBook Air (EHCI, macOS 12.7.6): hwtest's "early capture read
      working" failed with input late once in its 3 s, and 38 of 47 streams counted one at their start [measured with the
      SL 2, 2027-01-01]. The Control Panel would have told the owner to raise the input safety offset, which doesn't help.
      This driver counts the same way.
    - Cause: once about 9 ms of input has come, `dp_start` queues playback's 256 slots on the queue that handles capture's
      completions. With the SL 2 that took about 25 ms there. Nothing is read early on such a controller, so a read in that
      time comes up short. Entry 27's guard had opened on a read just before it, which capture could fill. What the HAL gets
      is silence, next to the silence each stream starts with.
    - Fix: the SL 2's. The guard (`g_rd_served`) opens only on a read capture can fill once playback has started
      (`g_dp_started`). The start still takes as long: only the count changes.
    - Test: `make faulttest`, "late input: a stream whose playback hasn't started yet": a short read before playback has
      started, and one just after, count nothing (both fail on the code before); one after capture has caught up counts. On a
      box: hwtest's "early capture read working" on a Mac with a USB 2 controller.
72. **On a USB 2 controller, input had a gap when the capture completions were handled late.**
    - Symptom: seen with the SL 2 (its entry 142) on the 2010 MacBook Air (EHCI, macOS 12.7.6): 12 of 13 runs of 30 s with
      the Control Panel open had 3 to 16 gaps, and none of 8 with it closed had any [measured with the SL 2, 2027-01-01]. Input
      Late went up with them, and each new count had the panel draw its window again, which made the next gap. This driver
      waited for the completions in the same way.
    - Cause: ReadInput waited for the completion handler there, and with the SL 2 the handler was started up to about 30 ms
      late while the panel drew its window. The USB side was on time: in all 488 late reads traced, the kernel had already
      finished every packet wanted. The early read was off there because the marks gave wrong lengths: the rest of a packet's
      last 64-byte block is written with it.
    - Fix: the SL 2's. On such a controller ReadInput reads the packets the kernel has finished, by the kernel's count
      (`cap_frames_ready`). A packet with no count yet, an error, or a sample that still has its mark is left to the
      completion. The 6 ms offset and the latency are as they were. If over 5% of the transfers read early turn out different
      at their completion, in a stream's first second or so, the driver logs it and reads nothing early until the box is
      connected again (`g_er_off`).
    - On every controller: a request's packets start with the status `kIOReturnInvalid`, which Apple's header says the kernel
      sets anyway, so a count seen before its status is left to the completion; and a packet whose count isn't whole frames is
      too, as the completion fills it with silence.
    - Test: `make faulttest`, "on a USB 2 controller, the packets the kernel has finished are read before their completion, by
      its count", at 48 and 96 kHz (it fails on the code before), and the checks after it, and "the early read judged there".
      On a box: hwtest's "early capture read" *(debug)* on a Mac with a USB 2 controller, and `sinetest` with the Control Panel
      open.
73. **At 96 kHz, on a Mac with a USB 2 controller, playback now and then went silent for over a second soon after it began.**
   - Symptom: in one recorded tone, the output was silent from 0.56 to 1.97 s, then slipped by one sample at least seven
     times, until 2.8 s. Its sent − captured rose to 29 [measured: a debug build, on a 2010 MacBook Air, macOS 12.7.6].
   - How often: the driver's line "assumption broken: 784 samples had a non-zero pad byte" marks the streams that began this
     way: 3 of 289 on that Mac before the fix, 1 of 49 with a release build and 2 of 240 with debug builds. Only the one
     above was recorded going silent; in another, sent − captured rose to 28 in the log. 1.5.0 logged the line there too. It
     hasn't been seen on a USB 3 controller (39 streams at 96 kHz).
   - Cause: in these streams the first packet of each of the first two transfers fails (`kIOReturnOverrun`), and macOS
     finishes the second transfer about 0.05 ms into its 1 ms, by its own time stamp; in the other streams the earliest is at
     0.84 ms [measured: 3 streams against 268]. The seven packets still to come are given as good and full, 13 frames each.
     Two faults in what the driver did with them, each of which puts the count out by itself:
     - the failed packet was filled and counted, though the timeline starts at the first good one after it: 12 samples too many;
     - the seven were counted as audio, though nearly nothing was in them: 7 samples too many.

     So the clock read about 1000 ppm fast for the first tenths of a second, the schedule was filled 256 ms ahead by it, and
     about 25 samples too many were sent, more than the two packets the box's endpoint holds [inferred: that this is what
     silences it].
   - What is in the seven packets: one was written, up to the end of a 64-byte block, and six still held only the `0xFF` the
     driver fills every buffer with [measured: one stream, in a debug build]. That is 6 × 130 + 4 samples, the 784 of the log
     line. The 520 bytes macOS gives for each is probably the size asked for, not yet replaced by the size received [inferred].
     Why it finishes the transfer early isn't known.
   - The early read (§2) checks each sample for that `0xFF`, but it runs only once the stream's timeline has begun, and it
     leaves such a packet to the completion, which went by macOS's status and count alone.
   - Fix: transfers are discarded until one is whole, 16 at most, and packets before the timeline's start aren't counted
     (§2, Capture). Such a stream's input and output start 1 ms later; a normal one's don't change.
   - Test: `make faulttest`, "a stream's start" and the six cases after it, at both rates. Before the fix, both faults together
     gave 19 samples too many at 96 kHz, a clock 1200 ppm fast at its furthest, and playback 24 samples off.

## Testing

As the SL 2's (`docs/SL2-AUDIO-ENGINE.md` there, "Testing"), with `tools/hwtest.sh` for the SL 4: the
loopback on channel 1, the rate tests at whatever rate the box is set to (and, as a physical step, after
flipping it), thru on decks 1–4, and the port status. In a debug build's log, a clean stream's result line
says `playback packets failed on USB 0` of those completed (entry 17).

In a test with Serato DJ Pro 2.5.5, name each channel by the SL 4's own deck number (Deck 1–4, Aux) and
the mixer channel it feeds by its position and label (for example, "the leftmost channel"), never by a
Serato deck number alone. Serato's 4-deck numbering is a user setting (1-2 the left pair, or 1-2 the
centre pair), so record the setting with the results.

## Still open

Every open question, with how a test run answers it, is in `docs/OPEN-QUESTIONS.md`.

Checked in the first session with a box ("Results"): streaming at both rates, the channel order, thru
polarity and deck order, the early read, latency, the rate switch (idle and mid-stream), sleep and
replugs, `sl4dump` and `sl4flash --check`. Serato DJ Pro 2.5.5's timecode control (ABS, REL and THRU)
was checked later, at 48 and 96 kHz. Left to check on a box:

1. **Whether the capture pad byte is 0.** **Answered:** yes.
   - [measured] Debug build, a tone on the loopback, firmware 1.02, port B through 2 USB hubs,
     2026-12-03: 0 non-zero in 1,910,860 samples at 48 kHz and in 3,822,670 at 96 kHz. Since then, 0 in
     about 950 million more at 96 kHz, over four runs' debug passes: the driver logs of
     `validate-20261208-184746`, `validate-20261208-230647`, `validate-20261211-131157` and
     `validate-20261215-153340`. The last two runs' release passes, at both rates, logged no broken
     assumption (below).
   - [read] The firmware can't show it. The SL 4's image has no DSP section, so the FPGA packs the AK4556
     codecs' samples, and its bitstream isn't decoded.
   - The early read relies on it (§2), and hwtest checks it in the debug build ("capture pad byte is 0").
     Every build counts the pad bytes that aren't 0, and at stream stop logs one error line if any
     weren't: "capture: assumption broken: N of M samples had a non-zero pad byte (the early read relies
     on it)".
2. **Port A, and two computers on ports A and B**: the port status, `0x46`/`0x49`, Serato's bridge
   packets, and the decks' routing. The box has one routing for both ports, and the driver routes the
   decks by itself, but not with a computer on each port (§6, "The rule for thru", entry 19). Left to do: test it
   with two computers. One Mac cabled to both of the box's ports needn't be designed for.
3. **A real firmware update** with `sl4flash` (the box should stay recoverable over USB, per the
   analysis of Rane's code). With 1.02 the only firmware there is, it would only rewrite what is there.
4. **An Intel Mac.** **Answered in part:** 1.5.0 worked on one, with FAILs in hwtest.
   - [measured] A 2010 MacBook Air (MacBookAir3,2, USB 2 only), macOS 12.7.6, firmware 1.02, port B, connected
     directly, the release driver, 2026-12-17 and 2026-12-18.
   - The test kit: 12 steps done, 0 failed, 4 skipped. In its Serato DJ Pro 2.5.5 step a track played cleanly for
     74 s, and Serato followed the SAMPLE RATE switch each time it was moved.
   - hwtest, the whole run: 29 PASS, 3 FAIL, 10 SKIP. No step at the box failed. The FAILs: one glitch in the
     30 s glitch test at 96 kHz, one in it at 48 kHz, and "early capture read working", for an input dropout
     counted (entry 27).
   - hwtest's audio section after a new install, before entry 29's fix: 33 to 61 glitches at 48 kHz in each of three
     runs, one of which also failed "restarts" (entry 33). With the offset set to 8 ms by hand: 10 PASS, 0 FAIL, 7 SKIP.
   - The same section with the final 1.5.0: at 48 kHz 9 PASS, 1 FAIL, 7 SKIP ("restarts", entry 33); at 96 kHz
     9 PASS, 1 FAIL, 7 SKIP (one glitch in the 30 s glitch test, 3.3 s in).

[sl2-bugs]: https://github.com/pepeleedj/Rane-SL2-Macos-ARM-Driver/blob/main/docs/SL2-AUDIO-ENGINE.md#bug-catalogue
[early-read]: early-read.html
