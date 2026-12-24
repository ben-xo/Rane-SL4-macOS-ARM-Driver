/*
 * test-model-uids.c — the SL 4's UIDs against its last release's (tools/test-model-uids.inc.c says what it checks).
 */
#include "SL4Models.h"
#define DRIVER_ID SL4_DRIVER_ID
/* As the SL 4's driver 1.5.0 gives them (plugin/SL4Device.m, kAudioDevicePropertyDeviceUID and ModelUID). */
static const char *const kReleased[][2] = {
    { "com.rane.sl4.hal.device", "com.rane.sl4.hal.model" },
};
#include "test-model-uids.inc.c"
