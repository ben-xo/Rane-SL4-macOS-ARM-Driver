/*
 * SL4Models.h — the Rane SL 4: each fact that tells it from another Rane box, given once (plugin/RaneModel.h says how
 * the drivers' model tables work). The driver reads the macros; the tools and the Control Panel read the row,
 * kRaneModels[], which is built from them. Each value is [read] from the box's firmware and Rane's SL4Api and driver
 * (docs/SL4-COMMANDS.md), unless marked otherwise.
 */
#ifndef SL4_MODELS_H
#define SL4_MODELS_H
#include "RaneModel.h"

/* The driver: its log subsystem and the stem of its UIDs; its custom properties. */
#define SL4_DRIVER_ID        "com.rane.sl4"
#define SL4_DEVICE_UID       SL4_DRIVER_ID ".hal.device"   /* rane_device_uid's, for the SL 4's one model (no uid) */
#define SL4_MODEL_UID        SL4_DRIVER_ID ".hal.model"
#define kSL4PropHIDCommand   'sl4h'   /* CFDataRef (64B cmd in -> 64B reply out) */
#define kSL4PropStatus       'sl4s'   /* CFDataRef (RaneStatusPacket out) */
#define kSL4PropUnsolQueue   'sl4q'   /* CFDataRef (this client's queued 64B reports, oldest first) */
#define kSL4PropMeters       'sl4m'   /* CFDataRef (20 Float32: peak level of inputs 1-10, then outputs 1-10) */
#define kSL4PropAppDecks     'sl4d'   /* CFNumberRef: set by SL4Api inside Serato, which expects its decks back (app_decks); reads 1 from then until they go on thru */
#define kSL4PropInSafety     'sl4i'   /* CFNumberRef (int): the input safety offset setting in us; set with nothing streaming */
#define kSL4PropThru         'sl4t'   /* CFDataRef: read, each deck's thru (1 = analogue thru, 0 = USB audio), as the status has it;
                                         written, [deck, 1 or 0]: that deck set by hand. Announced when a deck changes */

/* Its USB identity: one product ID, running its firmware and in its firmware updater alike; 0x0010 after HID 0x1A,
   until it is power-cycled (docs/SL4-COMMANDS.md). */
#define SL4_VID              0x1cc5
#define SL4_PID              0x000f
#define SL4_ALT_PID          0x0010
#define SL4_NAME             "SL 4"        /* the audio device's name */
#define SL4_PRODUCT          "Rane SL 4"   /* the USB product string and model name */

/* Its audio: ten channels each way (decks 1-4, then Aux), 24-bit samples left-justified in 32-bit words, up to 13
   frames a microframe (at 96 kHz). The channels' order was measured through a loopback cable on each jack: the box's
   descriptors name them only "CH1".."CH10" (docs/SL4-COMMANDS.md, "Channel order"). */
#define SL4_NCH              10
#define SL4_FRAME_BYTES      40
#define SL4_PKT_MAX          520   /* wMaxPacketSize of EP 0x06 and EP 0x82 */
#define SL4_IN_NAMES(X)      X("Deck 1 In L") X("Deck 1 In R") X("Deck 2 In L") X("Deck 2 In R") \
                             X("Deck 3 In L") X("Deck 3 In R") X("Deck 4 In L") X("Deck 4 In R") \
                             X("Aux In L") X("Aux In R")
#define SL4_OUT_NAMES(X)     X("Deck 1 Out L") X("Deck 1 Out R") X("Deck 2 Out L") X("Deck 2 Out R") \
                             X("Deck 3 Out L") X("Deck 3 Out R") X("Deck 4 Out L") X("Deck 4 Out R") \
                             X("Aux Out L") X("Aux Out R")

/* Its rates: 48 and 96 kHz, set with the SAMPLE RATE switch on its back; no command sets it. */
#define SL4_RATE_1           48000
#define SL4_RATE_2           96000
#define SL4_RATE_OWNER       RANE_RATE_BOX

/* Its decks: four with analogue thru, set by a Hidi note each, 0x5C (deck 1) to 0x5F (deck 4); the fifth pair, Aux,
   has none. */
#define SL4_THRU_PAIRS       4
#define SL4_THRU_BASE        0x5C
#define SL4_THRU_STRIDE      1

/* What it reports and has: no PHONO / CD switch reported; its power supply (note 0x60); no overload flags; two USB
   ports, a computer on each. */
#define SL4_PHONO_SWITCHES   0
#define SL4_REPORTS_POWER    true
#define SL4_OVERLOAD_FLAGS   0
#define SL4_USB_PORTS        2

/* Its firmware: 1.02, the firmware in Rane's last driver (SL4Api 2.0.1f1). sl4flash has not yet written it to an
   SL 4. */
#define SL4_FW_LATEST_MAJ    1
#define SL4_FW_LATEST_MIN    2
#define SL4_FLASHER_PROVEN   false

static const char *const kSL4InNames[] = { SL4_IN_NAMES(RANE_STR) };
static const char *const kSL4OutNames[] = { SL4_OUT_NAMES(RANE_STR) };
static const double kSL4Rates[] = { SL4_RATE_1, SL4_RATE_2 };
_Static_assert(sizeof kSL4InNames / sizeof *kSL4InNames == SL4_NCH && sizeof kSL4OutNames / sizeof *kSL4OutNames == SL4_NCH,
               "a name for each channel");

static const RaneModel kRaneModels[] = {
    { .pid = SL4_PID, .alt_pid = SL4_ALT_PID,
      .nch_out = SL4_NCH, .nch_in = SL4_NCH, .frame_out = SL4_FRAME_BYTES, .frame_in = SL4_FRAME_BYTES,
      .pkt_out = SL4_PKT_MAX, .pkt_in = SL4_PKT_MAX,
      .name = SL4_NAME, .product = SL4_PRODUCT, .uid = NULL, .out_names = kSL4OutNames, .in_names = kSL4InNames,
      .usb_ports = SL4_USB_PORTS, .fw_maj = SL4_FW_LATEST_MAJ, .fw_min = SL4_FW_LATEST_MIN,
      .title = SL4_NAME, .rates = kSL4Rates, .nrates = sizeof kSL4Rates / sizeof *kSL4Rates, .rate_owner = SL4_RATE_OWNER,
      .thru_pairs = SL4_THRU_PAIRS, .thru_base = SL4_THRU_BASE, .thru_stride = SL4_THRU_STRIDE,
      .phono_switches = SL4_PHONO_SWITCHES, .reports_power = SL4_REPORTS_POWER, .overload_flags = SL4_OVERLOAD_FLAGS,
      .flasher_proven = SL4_FLASHER_PROVEN },
};
#define RANE_NMODELS (sizeof kRaneModels / sizeof *kRaneModels)

#endif
