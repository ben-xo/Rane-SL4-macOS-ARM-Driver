// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * The SL 4's part of the flasher's stand-in test (tools/firmware/test-sl4flash-standin.sh): its stand-in model, an SL 4
 * (1CC5:000F, and 1CC5:0010 after 0x1a), and its passthrough (tools/SL4Passthrough.h, in place of SL4Passthrough.m)
 * over the shared stand-in box, test-armflash-standin.inc.m, which says what the environment sets.
 */
#import "SL4Passthrough.h"

#define STANDIN_REPORT SL4_REPORT
#define PID_MAIN       0x000F
#define PID_ALT        0x0010
#define PID_OTHER      0          /* the SL 4 has one model */

#include "test-armflash-standin.inc.m"

AudioObjectID sl4h_find_device(void) { int pid; return standin_find_device(&pid); }
bool sl4h_version(AudioObjectID dev, uint8_t *maj, uint8_t *min) { return standin_version(maj, min); }
bool sl4h_is_streaming(AudioObjectID dev) { return standin_streaming(); }
bool sl4h_rate(AudioObjectID dev, uint32_t *rate) { return standin_rate(rate); }
bool sl4h_command(AudioObjectID dev, uint8_t req[SL4_REPORT], uint8_t reply[SL4_REPORT]) { return standin_command(req, reply); }
