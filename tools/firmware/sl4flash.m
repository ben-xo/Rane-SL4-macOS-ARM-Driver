// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * sl4flash — write the Rane SL 4's firmware into its ARM's flash over USB, with Rane's own update
 * sequence.
 *
 *   sl4flash --update | --check | --backup-only | --leave-updater [options]
 *   sl4flash --help | --version
 *
 * The flow, its actions and options, and its checks are the ARM family's, shared with the Sixty-series
 * driver's sixtyflash: tools/firmware/armflash.inc.m, with its types in tools/firmware/armflash.h. This file
 * holds what is the SL 4's: the words its messages use, its one model's row, and its passthrough.
 * --leave-updater is UNTESTED.
 *
 * The box. The SL 4's ARM (an LPC2148-class ARM7, 512 KiB of flash) holds a protected boot program
 * at 0x0000-0x3FFF, a summary table at 0x4000, a copy of the boot program at 0x5000, the application
 * at 0x8000, the FPGA bitstream at 0x68000 and the FX2 (USB controller) firmware at 0x7A000: five
 * sections, the table included [read: Rane's 1.02 image; docs/SL4-COMMANDS.md, "Firmware storage and
 * update"]. The running firmware enumerates as 1CC5:000F, bcdDevice 0x0100; the updater as 1CC5:000F,
 * bcdDevice 0x9900, HID only.
 *
 * The sequence is Rane's (ASL4ApiState::UpdateFirmware in SL4Api 2.0.1f1). All of this is according
 * to the analysis of Rane's code, and untested: no SL 4 has been updated with this tool. Only --check
 * has been run on one (build/validate-20261215-153340).
 *
 * Transport. A running box is reached through the HAL driver's 'sl4h' passthrough
 * (tools/SL4Passthrough.h); a box in its updater is opened directly with IOUSBHost.
 * tools/sl4dump.m includes this file, with ARMFLASH_NO_MAIN, for its image and updater helpers.
 *
 * The image comes from the user's own copy of Rane's driver (tools/firmware/extract-sl4-firmware.py);
 * it is not distributed with this project.
 */
#import "SL4Passthrough.h"
#import "armflash.h"
#include "../../plugin/SL4Models.h"   /* the box's IDs, its name and Rane's last firmware */

#define ARM_REPORT        SL4_REPORT
#define ARM_CMD_VERSION   SL4_CMD_VERSION
#define ARM_CMD_USB_STATE SL4_CMD_USB_STATE
#define ARM_CMD_BOOT_DEV  SL4_CMD_BOOT_DEV
#define ARM_CMD_PORTS     SL4_CMD_PORTS
#define ARMFLASH_VERSION  SL4_VERSION

/* ---- the SL 4: everything here that is particular to it ---- */

static const flash_family_t kFamily = {
    .tool = "sl4flash",
    .dump = "sl4dump",
    .what = "the Rane SL 4's firmware into its ARM's flash",
    .help_about = "It checks the image as Rane's updater does before anything is sent, saves the box's summary table, and\n"
                  "asks before writing. A box left in its firmware updater (bcdDevice 0x9900) can be written again.",
    .any = "SL 4",
    .an_any = "an SL 4",
    .usb_devices = "SL 4",
    .image_kind = "an SL 4",
    .pid_owner = "the SL 4's",
    .noun = "box",
    .nouns = "boxes",
    .driver = "the SL 4 driver",
    .firmware = "/Library/Audio/Plug-Ins/HAL/SL4Device.firmware",
    .extractor = "extract-sl4-firmware.py",
    .rane_copy = "your own copy of Rane's driver",
    .analysis_note = " and has not been tested on an SL 4",
    .leave_mark = "UNTESTED: ",
    .leave_aside = ", untested,",
    .check_asks = "0x01, 0x13, 0x45, 0x0a and 0x4A",
    .check_image_arg = false,   /* --check IMAGE isn't wanted for the SL 4 */
    .vid = SL4_VID,
};

/* Its one model [read: Rane's 1.02 image, its header and summary table; the FX2 firmware's descriptors]. Its name is
   written out, not SL4_NAME: test-sl4flash-standin.sh finds the row's image digest by the name and --model words. */
static const flash_model_t kModels[] = {
    { SL4_PID, SL4_ALT_PID, "SL 4", "sl4", { 0x02, 0x1C, 0xC5, 0x00, 0x0F, 0x01, 0x00 }, 5, 0x4000, 0x7D000,
      SL4_FW_LATEST_MAJ, SL4_FW_LATEST_MIN, "93f22e8e241e1ad273f250a3fecd0684b36acd6b33bf2113a27b1f3266312aa1" },
};
#define NMODELS (sizeof kModels / sizeof kModels[0])

/* The row against SL4Passthrough.h: Rane's last firmware is the known build's version. */
static bool models_consistent(void) {
    return NMODELS == 1 && kModels[0].maj == SL4_FIRMWARE_CURRENT_MAJOR && kModels[0].min == SL4_FIRMWARE_CURRENT_MINOR;
}

/* The passthrough: one model, so the driver's device is always the SL 4's. */
static AudioObjectID dev_find(const flash_model_t *m, int *other) { *other = 0; return sl4h_find_device(); }
static bool dev_version(AudioObjectID dev, uint8_t *maj, uint8_t *min) { return sl4h_version(dev, maj, min); }
static bool dev_command(AudioObjectID dev, uint8_t req[ARM_REPORT], uint8_t reply[ARM_REPORT]) { return sl4h_command(dev, req, reply); }
static bool dev_is_streaming(AudioObjectID dev) { return sl4h_is_streaming(dev); }
static bool dev_rate(AudioObjectID dev, uint32_t *rate) { return sl4h_rate(dev, rate); }

/* ---- end of the SL 4's values ---- */

#include "armflash.inc.m"
