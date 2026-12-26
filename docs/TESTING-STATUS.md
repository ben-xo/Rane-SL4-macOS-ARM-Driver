# The testing status issue

The text of the first post of "SL 4 testing: status", a pinned, locked GitHub issue that testers subscribe to <!-- per-device: the box -->
for one short comment per release.
It opens with the release after 1.5.0. <!-- per-device: when it opens -->
That release writes its number here (`docs/RELEASING.md`, section 5). A change to the post is shown to the maintainers
first, then made here and there. Each release adds one comment, from the template at the end. Testers read the post,
so it stays plain: no file paths but the download's, no question IDs. The post is the text between the two rules,
without its Title line.

---

**Title:** SL 4 testing: status <!-- per-device: the box -->

**Subscribe to this issue** (the Subscribe button on the right) for one short comment per release: what changed,
and what to test. Only the maintainers post here. Your own issue is where we talk about your box: we answer there, <!-- per-device: the box -->
and say there when a release fixes what you found.

The newest release is always at the top of https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/releases <!-- per-device: the repository -->

<!-- per-device { -->
**What this is.** A Mac driver for the Rane SL 4, for macOS 12 (Monterey) or later, Apple silicon or Intel. It
replaces Rane's driver, which no longer runs on current Macs, and works with Serato DJ Pro 2.5.5 and any audio
app. The SL 4 chooses its own sample rate, 48 or 96 kHz, with the SAMPLE RATE switch on its back, and the driver
follows it.

**What has been tested:**

| Setup | Result |
|---|---|
| An SL 4 on firmware 1.02, an Apple silicon Mac on macOS 27, through two USB hubs | **Works**: 1.5.0 passed every automatic and hands-on test on it before release, at 48 and 96 kHz, with Serato DJ Pro 2.5.5 |
| The same SL 4 on an Intel Mac with USB 2 only (a 2010 MacBook Air), macOS 12 | **Works** in 1.5.0, with brief input glitches: see below |

On the 2010 MacBook Air, with the longer input safety offset the driver picks there, no step of the test kit failed, and
Serato DJ Pro 2.5.5 played a track cleanly. The automatic tests gave 29 PASS, 3 FAIL, 10 SKIP: the FAILs were one glitch
in the 30 s glitch test at each rate, and one input dropout.

The driver is made for firmware 1.02, the only firmware Rane released for the SL 4.
<!-- } -->

**What to test.**
1. Download `Rane-SL4-Installer-macOS-Universal.zip` from the release, unzip it, and read `README.md` <!-- per-device: the zip -->
   (its second half is in Spanish).
2. Run `Install.command`. The first time, macOS blocks it: `README.md` says what to do.
3. Plug in your box, keep the mixer's master, booth and headphone levels down, and run `Test-Kit.command`. It is <!-- per-device: the box -->
   guided, plays only quiet tones, asks you to do a few things at the box and a few questions, and never touches <!-- per-device: the box -->
   the box's firmware. <!-- per-device: the box -->
4. Open a new issue with the box's test report form, and attach the file the kit's last lines name: the zip it <!-- per-device: the box -->
   left on your Desktop.

`Diagnostic-Capture.command` is for when something's wrong: no questions, one text file on your Desktop to attach
to a Bug report. Never test before a gig. `Uninstall.command` removes the driver.

<!-- per-device { -->
**Tell us how it works on your Mac:** your Mac, your macOS, your USB ports and hubs, whether it works the same on
the SL 4's USB A port as on USB B, and Serato DJ Pro 2.5.5 if you play with it, including whether it follows the
SAMPLE RATE switch. The test kit records the rest, the SL 4's firmware included.

**You need:** a Mac on macOS 12 (Monterey) or later, Apple silicon or Intel; the SL 4 and its USB cable; and
Serato DJ Pro 2.5.5 if you want to test DVS (later versions don't support the SL 4).

**Known problems:**
- on an older Mac with USB 2 only (no USB 3 ports), heavy background work can cause brief input dropouts:
  close other apps while you play. The driver already gives the input more time there;
- the SL 4 doesn't report its PHONO / CD switches, so the Control Panel can't show them: check them on the box;
- the installer removes Rane's own SL 4 driver and its control panel pane: this driver replaces them. It
  removes its kext, the "SL 4 Audio Control Panel" pane and the SL4SettingsService service. Uninstalling
  removes this one.
<!-- } -->

Other ways to hear about new releases: Watch → Custom → Releases on the project's page, or the feed,
https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/releases.atom <!-- per-device: the repository -->

---

**Each later release's comment** (one per release, `docs/RELEASING.md`):

> **X.Y.Z is out** (link to the release). Fixed: one line each, with the issue it fixes (#N). What to test: the
> one or two things this release most needs a box for. Still known: what is still open from the list above, or <!-- per-device: the box, and the known problems -->
> "as before". If you tested an earlier release, please run Test-Kit.command again and attach the new zip to
> your own issue.
