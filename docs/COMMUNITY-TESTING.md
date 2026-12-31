<!-- per-device { -->
# Testing the SL 4 driver: how you can help

If you have an SL 4, the test kit in the download checks the driver on yours, and asks you a few short
questions. You send back one zip file. Every answer settles a question in `docs/OPEN-QUESTIONS.md`.
<!-- } -->

**Never test before a gig.** Keep the mixer's master, booth and headphone levels low. The kit plays quiet
tones.

## 1. What we want to find out, and why

<!-- per-device { -->
| We want to know | Why it matters | Who can answer |
|---|---|---|
| Does it work on your Mac, your macOS and your USB ports and hubs? | Every Mac, macOS and USB setup is different | everyone |
| Does audio come out of the SL 4 and go in? | The basics, on a box other than ours | everyone |
| Does the SL 4 report anything when you flip a PHONO / CD switch? | The driver could then show the switches | everyone, with driver 1.4.2 or later |
| Is a power supply plugged in, and what does the box report for it? | The box may switch its decks to thru at power-up by it | everyone |
| Does every box send its audio in the same format? | The driver reads capture early, relying on it | everyone (automatic) |
| Does Serato DJ Pro 2.5.5 follow the SAMPLE RATE switch every time? | It needs the driver's help to notice | Serato DJ Pro 2.5.5 users |
| Does USB A work as USB B does? | A DJ may use either port | anyone who can move the cable |

What we don't ask of testers, and why:
- **Two computers on the SL 4 at once** (one on USB A, one on USB B), except in the kit's optional DJ
  changeover (section 4), which asks for it only if you have a second Mac. If you use two computers, say so in
  your issue.
- **Firmware updates.** The kit never writes to the SL 4, and never runs a firmware tool. Firmware is updated
  only by the maintainers.
<!-- } -->

## 2. Before you start

You need:
<!-- per-device { -->
- the SL 4, connected to the Mac by USB, with its decks cabled to your DJ mixer as you use them;
- the driver installed from the download (`Install.command`, or `Español/Instalar.command`), version 1.4.2 or later;
- headphones or speakers on the mixer, turned down;
- Serato DJ Pro 2.5.5, only if you use it. The kit opens it for that step, and never closes it.
<!-- } -->

## 3. Running the test kit

<!-- per-device { -->
1. Open the download's `Rane-SL4-Installer` folder and double-click **`Test-Kit.command`** (in Spanish,
   **`Español/Pruebas.command`**). If macOS blocks it, step 3 of `README.md`'s "Install" (in
   Spanish, "Instalar") says what to do.
2. A Terminal window opens. The kit speaks English, or Spanish when run from `Español/Pruebas.command`.
3. First it checks things by itself. You don't need to do anything yet.
4. Then it asks you short questions, one at a time. Each starts with `>>>`, and the line under it says how
   long it waits. Type your answer and press Return. **Press Return without typing anything to skip a question.**
   A question you skip, or don't answer in time, is marked SKIP: that's fine.
5. At the end it writes **one zip on your Desktop**, named `rane-sl4-results-<date>.zip`, and opens a Finder
   window with the zip selected.

If you close the window or press Control-C, the kit stops and still writes the zip with what it has.
<!-- } -->

## 4. What each step asks, and what to expect

<!-- per-device { -->
- **The microphone** (only if macOS hasn't asked before). macOS treats the SL 4's inputs as a microphone, so it asks
  whether Terminal may use it. Click **Allow** (or **OK**). If you refuse, the kit still plays its tone, but can't check
  what the SL 4 records, and says how to allow it.
  - What's normal: macOS asks once, or not at all if you've allowed it before.
- **Automatic checks.** Lines starting `DONE`: your Mac, the driver, the SL 4's firmware and USB link, then 10 seconds
  of silence played through the driver.
  - What's normal: all `DONE`. A `FAIL` line says what went wrong.
- **The tone.** Bring up the mixer channel for the SL 4's **Deck 1** output: a quiet tone is playing there. Type **y**
  if you hear it, **n** if not.
  - What's normal: you hear a steady tone.
- **PHONO / CD.** Turn that channel down, then flip Deck 1's **PHONO / CD** switch and back. Type **y**.
  - What's normal: nothing visible happens: the kit reads what the SL 4 reports.
- **Which socket?** Type **A** or **B**: which socket the USB cable is in, USB A or USB B.
  - What's normal: either.
- **Power supply?** Type **y** or **n**: is a power supply plugged into the SL 4?
  - What's normal: either.
- **Serato** (only if Serato DJ Pro 2.5.5 is installed). Quit Serato if it's open; the kit then opens version 2.5.5.
  When its decks appear, type what Decks 1 and 2 show: **REL**, **ABS**, **INT** or **THRU**. Then play any track for
  about a minute, and type **y** if it played cleanly. Then type what Decks 3 and 4 showed. Then, with a track playing,
  move the **SAMPLE RATE switch, on the back of the SL 4**, to the other side; wait 10 seconds; move it back; type **y**
  if Serato showed its sample-rate message each time and played on.
  - What's normal: each deck as you left it; the track plays cleanly; Serato shows its message and carries on.
- **USB A** (optional, if you're on USB B). Move the USB cable from USB B to USB A, then answer the tone question again.
  Type **n** to skip.
  - What's normal: the tone plays on USB A as on USB B.
- **A DJ changeover** (optional: an SL 4 with both USB ports working, and a second Mac with this driver and Serato DJ
  Pro 2.5.5). Play a track on Deck 1 in Serato on this Mac. Connect the second Mac to the SL 4's other USB socket and
  open Serato there. Give it Deck 2 ("OFF (Changeover)" on this Mac), play a track on it there, then fade out Deck 1 and
  unplug this Mac. Answer **y** or **n** at each step, or **x** to stop. The kit keeps the driver's log meanwhile, with
  the packets the two Seratos send each other: they say only which decks are in use.
  - What's normal: both tracks play with no click or gap, and the second Mac's keeps playing after this one is unplugged.
- **Did you unplug the SL 4?** Only if it was disconnected during the test when no step asked for it. Type **y** if you
  unplugged it, **n** if not.
  - What's normal: you aren't asked.
- **Where did you hear about this project?** The last question, and it's optional. Type your answer, or press Return to
  skip it.
<!-- } -->

## 5. Sending the results

<!-- per-device { -->
1. Open a new issue on GitHub: <https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/issues/new/choose>
   and choose **SL 4 test report**. (You need a free GitHub account.)
<!-- } -->
2. Fill in the short form: your setup, and anything you noticed.
3. Drag the zip from your Desktop into the form's box for it, and submit.

<!-- per-device { -->
Double-click **`Diagnostic-Capture.command`** (English only) for when something's wrong: no questions, one text
file on your Desktop to attach to a Bug report. It writes `rane-sl4-diagnostic-<date>.txt` and opens a Finder
window with it selected. Open a **Bug report** issue, say what happened, and attach that file.
<!-- } -->

## 6. What the zip holds, and what it never holds

<!-- per-device { -->
The zip holds:
- `results.txt`: one line per step (its result, the step's name, the questions it answers, and what was
  seen), then a summary and your setup: the SL 4's firmware and USB port and link, the driver's version, macOS, and the
  Mac's model;
- `steps.txt` and `timings.txt`: how long each step took, and the whole run and the steps for you;
- where you heard about the project, if you said;
- the diagnostic: which of the driver's and Rane's files are installed, the SL 4's USB details, `sl4panel`'s
  status, the USB hubs between it and the Mac (by their IDs), how often macOS says each of those ports has connected or
  failed, the process that runs the driver, Serato DJ Pro's
  version, the driver's log and that process's errors during the run, and how long the diagnostic took.

It never holds your name, your Mac's name, its serial number, anything from your home folder (a path there
becomes `~`), the SL 4's serial number (only "RH.01.00", which every SL 4 has, or "other"), other devices'
names, or network details. Read the files before you attach them: they are plain text.
<!-- } -->

## 7. For maintainers: reading results

<!-- per-device { -->
- Each line of `results.txt` is `RESULT<tab>step<tab>question IDs<tab>what was seen`, RESULT being DONE,
  FAIL or SKIP. The IDs are `docs/OPEN-QUESTIONS.md`'s; its "Kit step" column maps each question to its steps.
- `steps.txt` has each step's `key`, `section`, `status` (done, failed or not-run) and `seconds`, the
  Sixty-series kit's field names, then its start and end; `timings.txt` has the whole run (`run_seconds`), the
  time at the box from the first change the tester made to the last step (`at_box_seconds`), when the first
  prompt came (`at_box_prompt_seconds`) and the wait from it to that change (`at_box_wait_seconds`), the names
  the Sixty-series kit's `results.json` uses. `tools/timings.sh <zip>` gives them as the texts write a time
  (`docs/PHRASES.md`, section 2), for the timings below.
- An answer becomes a [measured] fact where the question's "Used in" column says, with the configuration from
  the summary, and the question moves to "Answered" there. One tester's answer settles a question about their
  box; "every box" questions (USB-04, FMT-01, FW-01) need several.
- BOX-02 needs the driver line "The box sent a report of a type the driver doesn't know", which only a driver
  of 1.4.2 or later logs: check the driver's version in the summary before reading "none" as an answer. 1.4.2
  itself doesn't log an unknown note.
- **macOS blocks the first command a tester opens**, because the download isn't notarized. Unzipping a
  downloaded zip passes its quarantine to every file in it, and Gatekeeper rejects each command ("no usable
  signature") and the pkg [measured: a quarantined copy of the SL 4 zip, `ditto -x -k`, `spctl -a`, macOS 27.0.1].
  On macOS 15 and later the right-click → Open override is gone [read: Apple's Mac User Guide for macOS 15,
  "Open a Mac app from an unknown developer"]. What the tester sees [measured: a quarantined copy of the
  Sixty-series driver's `Diagnostic-Capture.command`, macOS 27, British English, 2026-12-04]: a dialog, "“…command”
  Not Opened", with "Done" and "Move to Bin" ("Move to Trash" in US English); then, in System Settings → Privacy
  & Security, "Open Anyway"; then a second dialog, "Open “…command”?", with "Move to Bin", "Open Anyway" and
  "Done"; "Open Anyway" runs it in Terminal. No password was asked that time, so the steps say "may ask" or "if
  asked". Only the first command needs it: `Install.command` clears the quarantine from the whole folder (`xattr -cr`),
  leaving none [measured: `xattr -cr` on the same copy], and a Spanish twin runs its English command through
  `/bin/bash`, which Gatekeeper doesn't check [inferred]. The Spanish names ("Ajustes del Sistema", "Privacidad y
  seguridad", "Abrir igualmente") are [inferred] until a person has seen them, so the Spanish names no dialog
  button but "Abrir igualmente". `README.md` ("Install", step 3, and "Instalar") and the release notes give the
  steps.
- Timings, from real runs only. The whole kit took 82 s on an SL 4 (the 1.4.2 kit run from the download's
  zip, 8 Dec 2026, 96 kHz: started 19:28:31, first step at the box 29 s in, results zip written 82 s in), with
  a tester who knew the steps and ended the tone step after 6 s; a first-time tester, reading each prompt,
  will take longer. That was the 1.4.2 kit: 1.5.0's asks more about Serato, so the texts give no time until it
  is timed. The diagnostic alone took 9.5 s
  with no SL 4 attached and a day of test runs in the log (16 Dec 2026). The
  kit's own fixed parts: the silent stream is 10 s, as `sl4panel stream` is told.
- The kit's design is `docs/TEST-DESIGN.md`'s: automatic checks first, prompts that lead with the instruction,
  generous waits, SKIP for a step nobody did, results printed as they come, and one zip.
<!-- } -->
