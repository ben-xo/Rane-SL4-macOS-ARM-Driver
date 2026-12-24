# Firmware history

Every firmware Rane released for the box, where it came from, which one is best, and how owners were offered
it. It is the background to "Work toward the best available firmware" in `AGENTS.md`: the drivers and panels
build toward the best firmware Rane released, and offer the update to a box that runs older. The structure and the method are the same in the four Rane
drivers; each driver's block below is its own box's.

Facts only: versions, packages, dates and where they were found. The firmware itself, Rane's code and its keys
are not in this repository and never go in it (`CONTRIBUTING.md`, section 11).

## How it was found

- **The packages.** Every Rane driver package for the box that can still be found was downloaded and unpacked,
  Mac and Windows, without running or installing anything. Most come from inMusic's CDN
  (`https://cdn.inmusicbrands.com/rane/legacy-product-downloads/<file>`), which still serves Rane's legacy
  downloads; the file names come from Rane's download pages as the Wayback Machine kept them. Serato's
  installers that bundle Rane's drivers were read the same way.
- **The images.** Each package was searched for Rane's firmware images. An image was identified by its header:
  the product ID and the version it names, with its body's CRC checked. Images found more than once were
  compared by SHA-256, so the same build in two packages is known to be one build.
- **The dates.** The date on Rane's download page where the package was listed there; otherwise the newest file
  date inside it, marked "built". Rane's release notes inside the packages, Serato's release notes and Rane's
  knowledge base give the rest.
- **How owners were offered it.** Read from Rane's control panels (their strings and layouts) and from Serato's
  applications (which Rane functions they load), with Serato's and Rane's support pages.

## How to read the tables

- **Firmware:** the version the box reports (HID `0x01`) once it runs it. **Bold** is the best: the newest Rane
  released, and the one the driver builds toward.
- **Package:** Rane's name for the driver package that carries it, or the application that does.
- **Platform:** the system the package installs on.
- **Date, Source:** when it was released, and where that is known from.
- **Loader:** what runs in the box when it has no firmware to run, and the bootstrap Rane's software loads into
  it to write firmware. Neither is firmware an owner chooses; both are listed so a version seen in the driver's
  log can be placed.

<!-- per-device { -->
## The SL 4

### Every firmware Rane released

| Firmware | Package | Platform | Date | Source |
|---|---|---|---|---|
| **1.02** | SL4 ASIO 1.0.1f4 (x86, x64) | Windows | 29 Apr 2013 (built 30 May 2011) | `SL4_Asio_x86_1.0.1f4.zip`, `SL4_Asio_x64_1.0.1f4.zip` |
| **1.02** | SL4 CoreAudio 1.0.1f3; Scratch Live 2.5's installer has it in its "Rane Device Drivers" folder | Mac | 29 Apr 2013 (built 12 Sep 2012) | `SL4_CoreAudio_1.0.1f3.zip` |
| **1.02** | SL4 ASIO 1.0.2f1 (x86, x64), never on Rane's download page | Windows | built 19 Nov 2013 | `RaneAsioSl4x86Ver1.0.2f1.zip`, `RaneAsioSl4x64Ver1.0.2f1.zip`, on inMusic's CDN only |
| **1.02** | SL4 CoreAudio 1.0.2f1 | Mac | 5 Sep 2014 | `SL4-1.0.2f1.zip`, on inMusic's CDN (not in the Wayback Machine) |
| **1.02** | SL4 ASIO 1.0.3f2, Rane's last for Windows | Windows 7 SP1 to 10 | 5 Sep 2014 | `RaneAsioSl4Ver1.0.3f2.zip` |
| **1.02** | SL4 CoreAudio 1.0.3f1 | Mac OS X 10.7.5 to 10.10.5 | 12 Dec 2014 | `SL4-1.0.3f1.zip` |
| **1.02** | SL 4 CoreAudio 2.0.1f1, Rane's last; Serato DJ Pro 2.5.5 bundles the same package | Mac OS X 10.11.4 and later | 19 Jul 2016 | `SL4-2.0.1f1.zip` |

Every 1.02 above is one build, byte for byte (image SHA-256 `93f22e8e…`). Its build stamp (HID `0x01`, bytes 7 to
10) read as a Unix time is 31 January 2011. No package with an older SL 4 firmware was found; before 2013 Rane's
drivers also shipped inside Scratch Live's installers, of which only 2.5's was read.

### The best: 1.02

Firmware 1.02 is the only SL 4 firmware Rane released: every SL 4 package found, Mac and Windows, 2011 to 2016,
carries the same build, and none carries anything newer. Rane never released a firmware update for the SL 4. Its
legacy product pages list three SL 4 drivers (2.0.1f1, 1.0.3f1 and ASIO 1.0.3f2) and no firmware download. So for
an owner, writing the SL 4's firmware is a way back for a box left in its firmware updater, not an upgrade.

### The loader

- **The firmware updater:** the box's protected boot program checks every section of its flash at each power-up.
  A box whose check fails (an update that didn't finish), or one an update has started (`0x17`), runs the boot
  program's firmware updater instead, and enumerates with bcdDevice `0x9900`: HID only, no audio. Rane's software
  writes the firmware into it over USB; this driver never opens it, and leaves it to `sl4flash`.
- **No bootstrap:** the updater is in the box's own flash, so nothing is loaded into the box to write it. In the
  updater no firmware version can be read: it answers `0x01` with its own.

### What owners were offered, and how

- **Scratch Live (to 2.5, 2013):** its own updater, a button in Setup > Hardware ("Update SL4 firmware: Click this
  button to update the firmware on your SL4."). Scratch Live moved the box to its alternate product ID (`0x10`)
  and drove it with Serato's own kext; the SL 4 image it carries wasn't found. It is a 32-bit Intel application,
  so it runs on no Mac this driver supports.
- **Rane's control panel (the "SL 4 Audio Control Panel" pane, 2011 to 2016):** the only route from Rane after
  Scratch Live. It is passive: an owner had to open it. Its "Update Firmware" button turned active only when the
  panel's embedded firmware was newer than the box's, and every package embeds 1.02, so a box on 1.02 was never
  offered anything. A box found in its firmware updater ("Device Firmware Version: Boot") was written after a
  short delay, without a click.
- **Serato DJ and Serato DJ Pro (to 2.5.5):** never offered firmware: they load none of Rane's firmware
  functions. They showed driver notices, and a button that opened Rane's control panel.
- **This driver:** the SL 4 Control Panel and `sl4panel status` flag a box on firmware older than 1.02, and
  `sl4flash` writes 1.02 from the owner's copy of Rane's driver (`tools/firmware/README.md`), into a running box
  or one left in its firmware updater. `SL4Api` gives 1.02 as its embedded firmware, so Rane's pane, if still
  installed, offers nothing to a box on 1.02.
<!-- } -->
