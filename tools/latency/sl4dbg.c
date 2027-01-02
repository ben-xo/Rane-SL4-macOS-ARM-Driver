// sl4dbg — send a debug command to the SL 4 driver (debug build only: make plugin DEBUG=1).
// The driver handles these itself and never sends them to the box; a release build refuses them.
//   sl4dbg stall <ms>         hold the driver's USB queue this long, once, as a stall in USB
//                             completion delivery would
//   sl4dbg errpkts <n>        treat the next n capture packets as errored
//   sl4dbg lose <ms>          the next capture request skips that many USB frames (1-1000): that much input is missed,
//                             filled with silence and counted as after a long stall, with playback untouched; the gap
//                             comes where the capture queue ends, its depth (256 ms) later
//   sl4dbg capdepth <n>       the next streams' capture requests in flight (0: the driver's own; 1-256)
//   sl4dbg caplead <n>        the next streams' first capture request n frames ahead (0: the driver's 32; 8-200)
//   sl4dbg playdepth <n>      the next streams' playback transfers queued (0: the driver's own; 1-256)
//   sl4dbg noearly 1|0        1: the early capture read places nothing, as on a Mac where it can't
//                             work (the next stream judges it not working, and the status and
//                             log say so)
//   sl4dbg oldclock 1|0       1: the USB clock from frame numbers, as on macOS 12 to 15; 0: as this
//                             macOS has it. Set it with nothing streaming
//   sl4dbg cfgsafety 1|0      1: a new input safety offset (sl4panel safety) reaches the HAL by a
//                             configuration change, the device staying listed; 0: by taking the device
//                             out of the list for half a second, as a release build does. On trial: the
//                             log says when the HAL reads the offset
//   sl4dbg reserve <n>        keep n samples more (or fewer) in the box's playback reserve than the driver
//                             does, from the next stream (-6 to 12; normally 0): how near it is to running dry
//   sl4dbg other 1|0          1: pretend a second computer is on the SL 4's other USB port; 0: it goes.
//                             Serato DJ Pro 2.5.5 then does its changeover with it
//   sl4dbg packet <hex> ...   a bridge packet from that computer, its first bytes, 58 at most (docs/SL4-COMMANDS.md,
//                             "Bridge packets"): 00 hello, 01 01 <decks>, 01 01 00 01 goodbye
//   sl4dbg fault              close the box as after an exception in a USB call (the driver's usb_fault): the next use
//                             (a stream, a command) opens it again
//   sl4dbg relist             set the device up again, as a new input safety offset does (it leaves the HAL's list for
//                             half a second), with nothing streaming
#include <CoreAudio/CoreAudio.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../plugin/SL4Models.h"   /* the device's UID and the driver's HID property */

/* The driver's debug commands (SL4_CMD_DBG_* in plugin/SL4Device.m). */
enum {
    SL4_CMD_DBG_STALL   = 0xF3,   /* [5..6] ms, big-endian */
    SL4_CMD_DBG_ERRPKTS = 0xF4,   /* [5] n */
    SL4_CMD_DBG_NOEARLY = 0xF5,   /* [5] 1 = off, 0 = on */
    SL4_CMD_DBG_OLDCLOCK = 0xF6,  /* [5] 1 = from frame numbers, 0 = as this macOS has it */
    SL4_CMD_DBG_LOSE    = 0xF9,   /* [5..6] ms, big-endian */
    SL4_CMD_DBG_CAPDEPTH = 0xF0,  /* [5..6] n, big-endian */
    SL4_CMD_DBG_CAPLEAD  = 0xF1,  /* [5] n */
    SL4_CMD_DBG_CFGSAFETY = 0xF2, /* [5] 1|0 */
    SL4_CMD_DBG_PLAYDEPTH = 0xFC, /* [5..6] n, big-endian */
    SL4_CMD_DBG_RESERVE = 0xF8,   /* [5] n, signed */
    SL4_CMD_DBG_OWN     = 0xF7,   /* [5] which of the SL 4's own hooks (SL4_DBG_OWN_*), [6..] its arguments */
    SL4_CMD_DBG_FAULT   = 0xFA,   /* no argument */
    SL4_CMD_DBG_RELIST  = 0xFB,   /* no argument */
};
enum {
    SL4_DBG_OWN_OTHER   = 2,      /* [6] 1 = there, 0 = gone */
    SL4_DBG_OWN_PACKET  = 3,      /* [6..63] the packet's first 58 bytes */
};

static int usage(void) {
    fprintf(stderr, "usage: sl4dbg stall <ms> | errpkts <n> | lose <ms> | capdepth <n> | caplead <n> | playdepth <n> | noearly 1|0 | oldclock 1|0 | reserve <n> | cfgsafety 1|0 | other 1|0 | packet <hex> ... | fault | relist\n");
    return 2;
}

int main(int argc, char **argv) {
    // Every command but fault and relist takes an argument.
    bool fault = argc == 2 && !strcmp(argv[1], "fault"), relist = argc == 2 && !strcmp(argv[1], "relist");
    bool bare = fault || relist;
    if (argc < 3 && !bare) return usage();

    // Build the command: opcode at [0], argument from [5] (bytes [1..4] are the request tag).
    UInt8 cmd[64] = {0};
    long v = bare ? 0 : strtol(argv[2], NULL, 10);
    if (fault)                              { cmd[0] = SL4_CMD_DBG_FAULT; }
    else if (relist)                        { cmd[0] = SL4_CMD_DBG_RELIST; }
    else if (!strcmp(argv[1], "stall"))          { cmd[0] = SL4_CMD_DBG_STALL; cmd[5] = (UInt8)(v >> 8); cmd[6] = (UInt8)v; }
    else if (!strcmp(argv[1], "errpkts"))   { cmd[0] = SL4_CMD_DBG_ERRPKTS; cmd[5] = (UInt8)v; }
    else if (!strcmp(argv[1], "capdepth") || !strcmp(argv[1], "playdepth")) {
        if (v < 0 || v > 256) return usage();
        cmd[0] = argv[1][0] == 'c' ? SL4_CMD_DBG_CAPDEPTH : SL4_CMD_DBG_PLAYDEPTH; cmd[5] = (UInt8)(v >> 8); cmd[6] = (UInt8)v;
    }
    else if (!strcmp(argv[1], "caplead"))   { if (v != 0 && (v < 8 || v > 200)) return usage(); cmd[0] = SL4_CMD_DBG_CAPLEAD; cmd[5] = (UInt8)v; }
    else if (!strcmp(argv[1], "lose"))      { if (v < 1 || v > 1000) return usage(); cmd[0] = SL4_CMD_DBG_LOSE; cmd[5] = (UInt8)(v >> 8); cmd[6] = (UInt8)v; }
    else if (!strcmp(argv[1], "noearly"))   { cmd[0] = SL4_CMD_DBG_NOEARLY; cmd[5] = v ? 1 : 0; }
    else if (!strcmp(argv[1], "oldclock"))  { cmd[0] = SL4_CMD_DBG_OLDCLOCK; cmd[5] = v ? 1 : 0; }
    else if (!strcmp(argv[1], "cfgsafety")) { cmd[0] = SL4_CMD_DBG_CFGSAFETY; cmd[5] = v ? 1 : 0; }
    else if (!strcmp(argv[1], "reserve"))   { if (v < -6 || v > 12) return usage(); cmd[0] = SL4_CMD_DBG_RESERVE; cmd[5] = (UInt8)(int8_t)v; }
    else if (!strcmp(argv[1], "other"))     { cmd[0] = SL4_CMD_DBG_OWN; cmd[5] = SL4_DBG_OWN_OTHER; cmd[6] = v ? 1 : 0; }
    else if (!strcmp(argv[1], "packet"))    {
        if (argc - 2 > 58) return usage();   // [6..63]
        cmd[0] = SL4_CMD_DBG_OWN; cmd[5] = SL4_DBG_OWN_PACKET;
        for (int i = 2; i < argc; i++) cmd[4 + i] = (UInt8)strtol(argv[i], NULL, 16);
    }
    else return usage();

    // Find the driver's device by its UID.
    AudioObjectPropertyAddress ta = { kAudioHardwarePropertyTranslateUIDToDevice, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    CFStringRef uid = CFSTR(SL4_DEVICE_UID);
    AudioObjectID dev = 0; UInt32 sz = sizeof dev;
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &ta, sizeof(CFStringRef), &uid, &sz, &dev) || !dev) {
        fprintf(stderr, "SL 4 not found (no box attached, or the driver is not loaded)\n");
        return 1;
    }

    // Send it through the driver's 'sl4h' property; a release build answers with an error.
    CFDataRef d = CFDataCreate(NULL, cmd, sizeof cmd);
    AudioObjectPropertyAddress a = { kSL4PropHIDCommand, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    OSStatus e = AudioObjectSetPropertyData(dev, &a, 0, NULL, sizeof(CFDataRef), &d);
    CFRelease(d);
    if (e) {
        fprintf(stderr, "refused (error %d): is the driver a debug build (make plugin DEBUG=1)?\n", (int)e);
        return 1;
    }
    printf("%s%s%s: done\n", argv[1], bare ? "" : " ", bare ? "" : argv[2]);
    return 0;
}
