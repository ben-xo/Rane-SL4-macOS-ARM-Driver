// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * sl4panel.m — Rane SL 4 status and control from the command line
 *
 * Works while CoreAudio / Serato is streaming: everything goes through the SL4Device HAL plug-in
 * ('sl4s' status, 'sl4h' commands, 'sl4i' input safety offset), which holds the box.
 *
 * Its commands and exit statuses are HELP, below: the same set in the SL 2's and SL 3's panels, but for what a box
 * has. What was typed is checked before anything looks for a box, so wrong usage is 2 with or without one.
 *
 * The SL 4's PHONO/CD switches are not reported to the computer, so they are not shown.
 */
#import <Foundation/Foundation.h>
#import <CoreAudio/CoreAudio.h>
#import <IOKit/IOKitLib.h>
#import <IOKit/usb/IOUSBLib.h>
#import <IOKit/usb/IOUSBHostFamilyDefinitions.h>
#import "SL4Passthrough.h"
#include "RaneStatus.h"   /* the driver's status packet ('sl4s') */
#include <sys/time.h>
#include <math.h>
#include <signal.h>
#include <stdatomic.h>
#include <unistd.h>

#ifndef SL4_VERSION
#error "SL4_VERSION is set by the Makefile, from VERSION"
#endif
#define kSL4PropStatus      'sl4s'
#define kSL4PropInSafety    'sl4i'
#define kSL4PropUnsolQueue  'sl4q'    /* this process's queued reports from the box, 64 bytes each */

#define SL4_VENDOR_ID       0x1cc5
#define SL4_PRODUCT_ID      0x000f    /* the SL 4 */
#define SL4_PRODUCT_ID_ALT  0x0010    /* the same box after 0x1a (alternate product ID) */
#define SL4_BCD_BOOT        0x9900    /* bcdDevice of a box in its firmware updater */

#define SL4_DECKS           4
#define SL4_CMD_HIDI        0x41      /* [5] message length, [6..] MIDI bytes; reply 0x41 = queued, 0xFE = refused */
#define SL4_MIDI_NOTE_OFF   0x80      /* channel 1: a deck's thru off (USB audio) */
#define SL4_MIDI_NOTE_ON    0x90      /* channel 1: a deck's thru on (analog thru) */
#define SL4_NOTE_THRU_DECK1 0x5C      /* decks 1-4: notes 0x5C-0x5F */
#define SL4_NOTE_POWER      0x60      /* input P0.20: on with the power supply in (docs/OPEN-QUESTIONS.md, BOX-01) */

static const char HELP[] =
    "sl4panel: the Rane SL 4's status and controls. It works while Serato or any other app is using the box.\n"
    "\n"
    "Usage: sl4panel [command]\n"
    "\n"
    "  status                    Show the SL 4's and the driver's state. Also what you get with no command.\n"
    "  rate                      Show the sample rate. It's set with the SAMPLE RATE switch on the SL 4. \"sr\" is the same.\n"
    "  usb [1-4]                 Play the computer through a deck's output (USB audio). All four decks if none is given.\n"
    "  thru [1-4]                Play a deck's input straight through its output (analogue thru). All four if none is given.\n"
    "  watch [seconds]           Show what the SL 4 reports as it happens: thru, the power supply, the sample rate,\n"
    "                            a computer on its other USB port. 60 seconds if none are given.\n"
    "  stream [seconds] [1-4|aux]\n"
    "                            Play silence, or a quiet tone on one deck or Aux, and show each input's level every\n"
    "                            second. 10 seconds if none are given.\n"
    "  safety [ms]               Show the input safety offset, or set it: 0.5 to 20 ms, while nothing is playing.\n"
    "  --version                 Show this tool's version.\n"
    "  --help                    Show this.\n"
    "\n"
    "Exit status: 0 it worked; 1 no SL 4, no driver, or the SL 4 didn't do it; 2 wrong usage; 3 the SL 4 went away,\n"
    "or its sample rate changed during \"stream\".\n";
/* What was typed wasn't a command: what is wrong with it, ending in the word at fault, in a line. */
static int wrong(const char *what, const char *arg) {
    fprintf(stderr, "sl4panel: %s \"%s\". \"sl4panel --help\" lists the commands.\n", what, arg);
    return 2;
}
/* A number, the whole argument, above 0 and at most max; 0 if it isn't one. */
static double number(const char *arg, double max) {
    char *end;
    double v = strtod(arg, &end);
    return end != arg && *end == 0 && v > 0 && v <= max ? v : 0;
}

/* ANSI colours for warnings, used only when stdout is a terminal. */
static const char *warn_on(void)  { return isatty(STDOUT_FILENO) ? "\033[31m" : ""; }
static const char *warn_off(void) { return isatty(STDOUT_FILENO) ? "\033[0m" : ""; }

/* An SL 4 in the USB registry, under either product ID. The driver only lists its device while a box
   is attached, so this tells "no box" from "driver not loaded". Sets *boot_mode if the box is in its
   firmware updater (bcdDevice 0x9900). */
static bool sl4_on_usb(bool *boot_mode) {
    const int pids[] = { SL4_PRODUCT_ID, SL4_PRODUCT_ID_ALT };
    for (size_t i = 0; i < sizeof pids / sizeof pids[0]; i++) {
        /* Match USB devices with the SL 4's vendor and product IDs. */
        CFMutableDictionaryRef m = IOServiceMatching(kIOUSBHostDeviceClassName);   /* the entry the driver opens (find_box_service) */
        if (!m) return false;
        int v = SL4_VENDOR_ID, p = pids[i];
        CFNumberRef vn = CFNumberCreate(NULL, kCFNumberIntType, &v);
        CFNumberRef pn = CFNumberCreate(NULL, kCFNumberIntType, &p);
        CFDictionarySetValue(m, CFSTR(kUSBVendorID), vn);
        CFDictionarySetValue(m, CFSTR(kUSBProductID), pn);
        CFRelease(vn); CFRelease(pn);
        io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, m);
        if (!svc) continue;
        /* Found: read its bcdDevice to tell the firmware updater from running firmware. */
        int bcd = 0;
        CFTypeRef r = IORegistryEntryCreateCFProperty(svc, CFSTR(kUSBDeviceReleaseNumber), NULL, 0);
        if (r) {
            if (CFGetTypeID(r) == CFNumberGetTypeID()) CFNumberGetValue(r, kCFNumberIntType, &bcd);
            CFRelease(r);
        }
        *boot_mode = bcd == SL4_BCD_BOOT;
        IOObjectRelease(svc);
        return true;
    }
    return false;
}

/* A deck number on the command line, 1-4, as an index 0-3; -1 if it isn't one. */
static int deck_index(const char *arg) {
    char *end = NULL;
    long n = strtol(arg, &end, 10);
    return (end && *end == 0 && n >= 1 && n <= SL4_DECKS) ? (int)n - 1 : -1;
}

/* Switch one deck's thru with a Hidi message (0x41): Note On of its note = analog thru, Note Off = USB
   audio, channel 1, velocity 0. True if the box queued it. */
static bool send_thru(AudioObjectID dev, int deck, bool thru) {
    uint8_t req[SL4_REPORT] = { SL4_CMD_HIDI }, reply[SL4_REPORT];
    req[5] = 3;
    req[6] = thru ? SL4_MIDI_NOTE_ON : SL4_MIDI_NOTE_OFF;
    req[7] = (uint8_t)(SL4_NOTE_THRU_DECK1 + deck);
    req[8] = 0;
    return sl4h_command(dev, req, reply);
}

/* The driver's status ('sl4s'); a shorter packet (an older driver) is zero-filled. */
static bool read_status(AudioObjectID dev, RaneStatusPacket *s) {
    AudioObjectPropertyAddress a = { kSL4PropStatus, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    CFDataRef d = NULL;
    UInt32 sz = sizeof(d);
    if (AudioObjectGetPropertyData(dev, &a, 0, NULL, &sz, &d) != noErr || !d) return false;
    memset(s, 0, sizeof *s);
    CFIndex n = CFDataGetLength(d);
    memcpy(s, CFDataGetBytePtr(d), (size_t)(n < (CFIndex)sizeof *s ? n : (CFIndex)sizeof *s));
    CFRelease(d);
    return true;
}

static const char *port_name(uint8_t port) {
    return port == 1 ? "A" : port == 2 ? "B" : "?";
}

static UInt32 u32(AudioObjectID o, AudioObjectPropertySelector what, AudioObjectPropertyScope scope) {
    AudioObjectPropertyAddress a = { what, scope, kAudioObjectPropertyElementMain };
    UInt32 v = 0, sz = sizeof v;
    return AudioObjectGetPropertyData(o, &a, 0, NULL, &sz, &v) == noErr ? v : 0;
}
/* The latency the driver reports in one direction, in frames: the device's, its safety offset and the stream's. An app
   adds its own buffer. */
static UInt32 latency(AudioObjectID dev, AudioObjectPropertyScope scope) {
    UInt32 stream = u32(dev, kAudioDevicePropertyStreams, scope);
    return u32(dev, kAudioDevicePropertyLatency, scope) + u32(dev, kAudioDevicePropertySafetyOffset, scope) +
           (stream ? u32(stream, kAudioStreamPropertyLatency, kAudioObjectPropertyScopeGlobal) : 0);
}

/* The status, printed; false if the driver doesn't give one. */
static bool print_status(AudioObjectID dev) {
    /* Read the driver's status ('sl4s'). */
    RaneStatusPacket s;
    if (!read_status(dev, &s)) {
        printf("Error: Could not read SL 4 status from CoreAudio HAL.\n");
        return false;
    }

    /* Print it; a box in its firmware updater has no other status to show. */
    printf("==================================================\n");
    printf("  Rane SL 4 — Hardware & CoreAudio Status\n");
    printf("==================================================\n");
    printf("  USB Connected : %s\n", s.connected ? "YES" : "NO");
    printf("  Driver Build  : %s\n", s.debug_build ? "DEBUG" : "release");
    if (s.boot_mode) {
        printf("  Firmware      : %sNOT RUNNING — the box is in its firmware updater%s\n", warn_on(), warn_off());
        printf("                  it passes no audio until its firmware is written again\n");
        printf("==================================================\n");
        return true;
    }
    printf("  Streaming I/O : %s\n", s.streaming ? "ACTIVE" : "IDLE");
    printf("  Sample Rate   : %u Hz (the device's)\n", s.sample_rate);
    /* The box's own rate (0x4A), asked now: shown only when the box answers, so the line means a live
       answer (hwtest's status reads count it), as the SL 2's panel does. */
    uint32_t box_hz = 0;
    if (s.connected && sl4h_rate(dev, &box_hz))
        printf("  Box Rate      : %u Hz%s\n", box_hz, box_hz == s.sample_rate ? "" : " (the device is following it)");
    /* The firmware, flagged if it is older than the newest Rane released. */
    bool known = s.version_maj || s.version_min;
    bool old = known && (s.version_maj < SL4_FIRMWARE_CURRENT_MAJOR ||
                         (s.version_maj == SL4_FIRMWARE_CURRENT_MAJOR && s.version_min < SL4_FIRMWARE_CURRENT_MINOR));
    if (!known)   printf("  Firmware Ver  : not known\n");
    else if (old) printf("  Firmware Ver  : %s%u.%02u (older than %d.%02d, the current firmware)%s\n", warn_on(), s.version_maj, s.version_min,
                         SL4_FIRMWARE_CURRENT_MAJOR, SL4_FIRMWARE_CURRENT_MINOR, warn_off());
    else          printf("  Firmware Ver  : %u.%02u\n", s.version_maj, s.version_min);
    printf("  Serial Number : %s\n", s.serial[0] ? (const char *)s.serial : "N/A");
    printf("  USB Link      : %s%s%s\n", s.usb_link == 1 ? warn_on() : "",
           s.usb_link == 2 ? "high speed" : s.usb_link == 1 ? "FULL SPEED (no audio: use a USB 2.0 port)" : "not known",
           s.usb_link == 1 ? warn_off() : "");
    /* The box's two USB ports: which one this Mac is on, and whether a computer is on the other. */
    printf("  USB Port      : %s\n", port_name(s.port_a));
    printf("  Other Port    : %s%s\n", s.port_b ? "a computer is connected on " : "no computer",
           s.port_b ? port_name(s.port_b) : "");
    for (int k = 0; k < SL4_DECKS; k++)
        printf("  Deck %d        : %s\n", k + 1, s.thru[k] ? "ANALOG THRU" : "USB AUDIO");
    /* Its power supply (note 0x60), which the driver keeps as the box reports it. */
    printf("  Ext. Power    : %s\n", !s.connected || !s.ext_power ? "not known" : s.ext_power == 2 ? "yes" : "no");
    printf("  Captured Frms : %llu\n", s.cap_frames);
    printf("  Playback Frms : %llu\n", s.play_frames);
    if (s.sample_rate)
        printf("  Latency       : output %.1f ms, input %.1f ms (as the driver reports it)\n",
               latency(dev, kAudioObjectPropertyScopeOutput) * 1000.0 / s.sample_rate,
               latency(dev, kAudioObjectPropertyScopeInput) * 1000.0 / s.sample_rate);
    if (s.in_safety_us) {
        /* The offset, and whether it is the driver's own for this USB controller or a setting (one kept from an older
           version, say); where the early read isn't possible, whether it allows for that. */
        if (s.in_safety_auto_us && s.in_safety_us != s.in_safety_auto_us)
            printf("  Input Safety  : %g ms (a setting; the driver's own here: %g ms)\n", s.in_safety_us / 1000.0, s.in_safety_auto_us / 1000.0);
        else printf("  Input Safety  : %g ms\n", s.in_safety_us / 1000.0);
        bool short_ = s.in_safety_auto_us && s.in_safety_us < s.in_safety_auto_us;
        char none[96];
        snprintf(none, sizeof none, short_ ? "not possible on this Mac's USB (use an input safety offset of %g ms)"
                                           : "not possible on this Mac's USB (the input safety offset allows for it)", s.in_safety_auto_us / 1000.0);
        printf("  Early Read    : %s\n", s.early_read == 1 ? "working" : s.early_read == 2 ? "NOT WORKING (use an input safety offset of 8 ms)" :
               s.early_read == 3 ? none : "not judged yet");
        printf("  Input Dropouts: %llu\n", s.in_dropouts);
        if (s.in_lost) {
            char at[16];
            time_t t = (time_t)s.in_lost_at;
            strftime(at, sizeof at, "%H:%M:%S", localtime(&t));
            printf("  Input Lost    : %u time%s, last at %s\n", s.in_lost, s.in_lost == 1 ? "" : "s", at);
        } else {
            printf("  Input Lost    : none\n");
        }
        printf("  USB Hubs      : %u%s\n", s.hub_depth, s.hub_depth ? "" : " (connected directly)");
    }
    printf("==================================================\n");
    return true;
}

/* This process's reports queued by the driver since its last read ('sl4q'), or NULL. The first read
   registers this process and returns nothing: its queue starts then. */
static CFDataRef read_reports(AudioObjectID dev) {
    AudioObjectPropertyAddress a = { kSL4PropUnsolQueue, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    CFDataRef d = NULL;
    UInt32 sz = sizeof d;
    if (AudioObjectGetPropertyData(dev, &a, 0, NULL, &sz, &d) != noErr) return NULL;
    return d;
}

/* One report from the box, on one line: the time, its bytes, and what it says. Notes the SL 4 isn't
   known to send are marked, so a new one (a switch, say) stands out. */
static void print_report(const uint8_t *b) {
    struct timeval tv; gettimeofday(&tv, NULL);
    char ts[16]; strftime(ts, sizeof ts, "%H:%M:%S", localtime(&tv.tv_sec));
    uint8_t len = b[5] > SL4_REPORT - 6 ? SL4_REPORT - 6 : b[5];
    char hex[3 * 24 + 1] = ""; int o = 0;
    for (int i = 0; i < 6 + len && i < 24; i++) o += snprintf(hex + o, sizeof hex - o, "%02X ", b[i]);
    printf("%s.%03d  %-48s ", ts, (int)(tv.tv_usec / 1000), hex);
    switch (b[0]) {
        case 0x40:
            for (uint8_t i = 0; i + 2 < len; i += 3) {
                uint8_t st = b[6 + i], note = b[7 + i], vel = b[8 + i];
                const char *onoff = (st & 0xF0) == 0x90 ? "on" : (st & 0xF0) == 0x80 ? "off" : "?";
                if (note >= SL4_NOTE_THRU_DECK1 && note < SL4_NOTE_THRU_DECK1 + SL4_DECKS)
                    printf("note %02X %s (deck %d %s)  ", note, onoff, note - SL4_NOTE_THRU_DECK1 + 1,
                           (st & 0xF0) == 0x90 ? "thru" : "USB audio");
                else if (note == SL4_NOTE_POWER)
                    printf("note 60 %s (power supply %s)  ", onoff, (st & 0xF0) == 0x90 ? "in" : "out");
                else
                    printf("%sstatus %02X note %02X velocity %02X: NOT A KNOWN SL 4 NOTE%s  ", warn_on(), st, note, vel, warn_off());
            }
            printf("\n");
            break;
        case 0x43: printf("bridge packet from the other port's computer, %u bytes\n", len); break;
        case 0x46: printf("the other port's computer left\n"); break;
        case 0x49: printf("a computer came on the other port\n"); break;
        case 0x4B: printf("sample rate changed: %u Hz\n", (unsigned)b[5] << 16 | (unsigned)b[6] << 8 | b[7]); break;
        default:   printf("%sreport type %02X: NOT A KNOWN SL 4 REPORT%s\n", warn_on(), b[0], warn_off()); break;
    }
    fflush(stdout);
}

/* Ask the box to report its state (F0 17 04 F7: the decks' thru and the power supply), which changes
   nothing on it. True if it took the request. */
static bool ask_state(AudioObjectID dev) {
    uint8_t req[SL4_REPORT] = { SL4_CMD_HIDI }, reply[SL4_REPORT];
    req[5] = 4; req[6] = 0xF0; req[7] = 0x17; req[8] = 0x04; req[9] = 0xF7;
    return sl4h_command(dev, req, reply);
}

/* "watch [seconds]": the box's state, asked of it, then every report it sends, as it arrives. 3 if the box goes. The
   driver passes on report types 0x40, 0x43, 0x46, 0x49 and 0x4B, and every note in a 0x40; a report of another type
   is dropped before it reaches here. */
static int watch(AudioObjectID dev, double secs) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    CFDataRef first = read_reports(dev);   /* registers this process: its queue starts now */
    if (first) CFRelease(first);
    printf("Watching the SL 4's reports for %.0f s (Ctrl-C to stop). First, its state now:\n", secs);
    if (!ask_state(dev)) printf("(the box did not take the request for its state)\n");
    struct timeval t0, t;
    gettimeofday(&t0, NULL);
    int turn = 0;
    for (double elapsed = 0; elapsed < secs; turn++) {
        CFDataRef d = read_reports(dev);
        if (d) {
            const uint8_t *p = CFDataGetBytePtr(d);
            for (CFIndex i = 0; i + SL4_REPORT <= CFDataGetLength(d); i += SL4_REPORT) print_report(p + i);
            CFRelease(d);
        }
        usleep(10000);
        gettimeofday(&t, NULL);
        elapsed = (double)(t.tv_sec - t0.tv_sec) + (t.tv_usec - t0.tv_usec) / 1e6;
        /* The driver takes its device off the list as the box goes, so this one isn't found any more. Looked for every
           0.2 s, and at once if it gives no reports. */
        if ((!d || turn % 20 == 19) && sl4h_find_device() != dev) { printf("Stopped at %.1f s: the SL 4 went away.\n", elapsed); return 3; }
    }
    return 0;
}

/* ---- "stream": a stream through the driver, for a test (the community test kit, docs/COMMUNITY-TESTING.md).
   Plays silence, or a quiet tone (440 Hz at -30 dBFS) on one output pair, and prints each input pair's peak
   once a second, so a cut-short run still shows what it saw (docs/TEST-DESIGN.md, goal 8). It takes the
   device's rate once, at the start: if the rate changes or the box goes away, it stops and says so, exit
   status 3 (goal 11). */
#define STREAM_TONE_HZ     440.0
#define STREAM_TONE_DBFS   (-30.0)
#define STREAM_MAX_CH      16
static _Atomic uint32_t g_peak_bits[STREAM_MAX_CH];   /* each input channel's peak since the last print, as float bits */
static int g_tone_ch = -1;                            /* the tone's first channel (0-based), -1 for silence */
static double g_tone_phase, g_tone_step;
static float g_tone_amp;
static _Atomic int g_stream_change;                   /* 1 the rate changed, 2 the device went away */
static volatile sig_atomic_t g_stream_stop;

/* The higher of a peak and a sample's size; a NaN, once met, stays. */
static float peak_of(float pk, float v) { return isnan(pk) || v <= pk ? pk : v; }

/* A NaN's bits are above every number's, so it stays here too. */
static void stream_note_peak(int ch, float v) {
    uint32_t nb, cur;
    memcpy(&nb, &v, sizeof nb);
    cur = atomic_load_explicit(&g_peak_bits[ch], memory_order_relaxed);
    while (nb > cur && !atomic_compare_exchange_weak_explicit(&g_peak_bits[ch], &cur, nb,
                                                              memory_order_relaxed, memory_order_relaxed)) {}
}

static OSStatus stream_io(AudioObjectID d, const AudioTimeStamp *now, const AudioBufferList *in,
                          const AudioTimeStamp *in_time, AudioBufferList *out, const AudioTimeStamp *out_time,
                          void *ctx) {
    (void)d; (void)now; (void)in_time; (void)out_time; (void)ctx;
    int ch0 = 0;
    for (UInt32 i = 0; in && i < in->mNumberBuffers; i++) {
        const AudioBuffer *b = &in->mBuffers[i];
        UInt32 nc = b->mNumberChannels;
        if (nc && b->mData) {
            UInt32 frames = b->mDataByteSize / (nc * (UInt32)sizeof(float));
            const float *x = b->mData;
            for (UInt32 c = 0; c < nc && ch0 + (int)c < STREAM_MAX_CH; c++) {
                float pk = 0;
                for (UInt32 f = 0; f < frames; f++) pk = peak_of(pk, fabsf(x[f * nc + c]));
                stream_note_peak(ch0 + (int)c, pk);
            }
        }
        ch0 += (int)nc;
    }
    ch0 = 0;
    double phase = g_tone_phase;
    for (UInt32 i = 0; out && i < out->mNumberBuffers; i++) {
        AudioBuffer *b = &out->mBuffers[i];
        UInt32 nc = b->mNumberChannels;
        if (!nc || !b->mData) { ch0 += (int)nc; continue; }
        UInt32 frames = b->mDataByteSize / (nc * (UInt32)sizeof(float));
        float *y = b->mData;
        memset(y, 0, b->mDataByteSize);
        phase = g_tone_phase;
        for (UInt32 f = 0; f < frames; f++) {
            float v = g_tone_amp * (float)sin(phase);
            phase += g_tone_step;
            if (phase > 2 * M_PI) phase -= 2 * M_PI;
            for (int c = g_tone_ch; g_tone_ch >= 0 && c < g_tone_ch + 2; c++)
                if (c >= ch0 && c < ch0 + (int)nc) y[f * nc + (UInt32)(c - ch0)] = v;
        }
        ch0 += (int)nc;
    }
    g_tone_phase = phase;
    return noErr;
}

static OSStatus stream_listen(AudioObjectID d, UInt32 n, const AudioObjectPropertyAddress *a, void *ctx) {
    (void)d; (void)ctx;
    for (UInt32 i = 0; i < n; i++) {
        if (a[i].mSelector == kAudioDevicePropertyNominalSampleRate) atomic_store(&g_stream_change, 1);
        if (a[i].mSelector == kAudioDevicePropertyDeviceIsAlive) atomic_store(&g_stream_change, 2);
    }
    return noErr;
}

static void stream_on_signal(int sig) { (void)sig; g_stream_stop = 1; }

static double stream_rate(AudioObjectID dev) {
    AudioObjectPropertyAddress a = { kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal,
                                     kAudioObjectPropertyElementMain };
    Float64 hz = 0;
    UInt32 sz = sizeof hz;
    return AudioObjectGetPropertyData(dev, &a, 0, NULL, &sz, &hz) == noErr ? hz : 0;
}

/* The pair's printed name: 1-4 for decks 1-4 (channels 1-8), AUX for channels 9-10. */
static const char *pair_name(int pair) {
    static const char *names[] = { "1", "2", "3", "4", "AUX" };
    return pair >= 0 && pair < 5 ? names[pair] : "?";
}

static int stream(AudioObjectID dev, double secs, int pair) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    double hz = stream_rate(dev);
    if (hz <= 0) { printf("Error: could not read the device's sample rate.\n"); return 1; }
    g_tone_ch = pair >= 0 ? pair * 2 : -1;
    g_tone_amp = (float)pow(10.0, STREAM_TONE_DBFS / 20.0);
    g_tone_step = 2 * M_PI * STREAM_TONE_HZ / hz;
    AudioObjectPropertyAddress ar = { kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal,
                                      kAudioObjectPropertyElementMain };
    AudioObjectPropertyAddress aa = { kAudioDevicePropertyDeviceIsAlive, kAudioObjectPropertyScopeGlobal,
                                      kAudioObjectPropertyElementMain };
    AudioObjectAddPropertyListener(dev, &ar, stream_listen, NULL);
    AudioObjectAddPropertyListener(dev, &aa, stream_listen, NULL);
    AudioDeviceIOProcID proc = NULL;
    if (AudioDeviceCreateIOProcID(dev, stream_io, NULL, &proc) != noErr || AudioDeviceStart(dev, proc) != noErr) {
        printf("Error: could not start a stream on the SL 4.\n");
        if (proc) AudioDeviceDestroyIOProcID(dev, proc);
        return 1;
    }
    signal(SIGINT, stream_on_signal);
    signal(SIGTERM, stream_on_signal);
    if (pair >= 0)
        printf("Streaming for %g s at %.0f Hz: a quiet tone (%.0f Hz, %.0f dBFS) on output %s; each input's peak every second.\n",
               secs, hz, STREAM_TONE_HZ, STREAM_TONE_DBFS, pair_name(pair));
    else
        printf("Streaming silence for %g s at %.0f Hz; each input's peak every second.\n", secs, hz);
    int rc = 0;
    struct timeval t0, t;
    gettimeofday(&t0, NULL);
    for (int tick = 1; ; tick++) {
        double elapsed;
        do {
            usleep(20000);
            gettimeofday(&t, NULL);
            elapsed = (double)(t.tv_sec - t0.tv_sec) + (t.tv_usec - t0.tv_usec) / 1e6;
        } while (elapsed < tick && elapsed < secs && !g_stream_stop && !atomic_load(&g_stream_change));
        int change = atomic_load(&g_stream_change);
        if (change == 1) {
            printf("Stopped at %.1f s: the SL 4's sample rate changed (it was %.0f Hz, now %.0f Hz). Run it again.\n",
                   elapsed, hz, stream_rate(dev));
            rc = 3; break;
        }
        if (change == 2) { printf("Stopped at %.1f s: the SL 4 went away.\n", elapsed); rc = 3; break; }
        char line[256];
        int o = snprintf(line, sizeof line, "%4.0f s  inputs (dBFS):", elapsed);
        for (int p = 0; p < 5; p++) {
            float pk = 0;
            for (int c = p * 2; c < p * 2 + 2; c++) {
                uint32_t nb = atomic_exchange(&g_peak_bits[c], 0);
                float v;
                memcpy(&v, &nb, sizeof v);
                pk = peak_of(pk, v);
            }
            if (isnan(pk))      o += snprintf(line + o, sizeof line - o, "  %s NaN", pair_name(p));
            else if (pk <= 0)   o += snprintf(line + o, sizeof line - o, "  %s silent", pair_name(p));
            else                o += snprintf(line + o, sizeof line - o, "  %s %.1f", pair_name(p), 20 * log10(pk));
        }
        printf("%s\n", line);
        if (g_stream_stop) { printf("Stopped at %.1f s (interrupted).\n", elapsed); rc = 130; break; }
        if (elapsed >= secs) break;
    }
    AudioDeviceStop(dev, proc);
    AudioDeviceDestroyIOProcID(dev, proc);
    AudioObjectRemovePropertyListener(dev, &ar, stream_listen, NULL);
    AudioObjectRemovePropertyListener(dev, &aa, stream_listen, NULL);
    return rc;
}

/* "usb" and "thru" [1-4]: one deck's thru, or all four's. */
static int set_thru(AudioObjectID dev, bool thru, int deck) {
    for (int d = 0; d < SL4_DECKS; d++) {
        if (deck >= 0 && d != deck) continue;
        if (!send_thru(dev, d, thru)) {
            printf("The SL 4 didn't answer: Deck %d may not have changed.\n", d + 1);
            return 1;
        }
    }
    char one[16];
    snprintf(one, sizeof one, "Deck %d", deck + 1);
    printf("%s on %s.\n", thru ? "Analogue thru" : "USB audio", deck < 0 ? "all four decks" : one);
    return 0;
}

/* "rate": the rate. The box chooses it, and the driver's device follows. */
static int rate(AudioObjectID dev) {
    double hz = stream_rate(dev);
    if (hz <= 0) { printf("Error: could not read the device's sample rate.\n"); return 1; }
    printf("Sample rate: %.0f Hz\n", hz);
    return 0;
}

/* "safety [ms]": the input safety offset setting. The driver takes it only with nothing streaming, and sets the
   device up again with it (about half a second). */
static int safety(AudioObjectID dev, double ms) {
    AudioObjectPropertyAddress a = { kSL4PropInSafety, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    CFNumberRef n = NULL;
    int us = (int)lround(ms * 1000.0);
    if (us) {
        n = CFNumberCreate(NULL, kCFNumberIntType, &us);
        OSStatus e = AudioObjectSetPropertyData(dev, &a, 0, NULL, sizeof n, &n);
        CFRelease(n);
        if (e) {
            printf("Refused (error %d): the setting must be 0.5 to 20 ms, with nothing streaming.\n", (int)e);
            return 1;
        }
    } else {
        UInt32 sz = sizeof n;
        if (AudioObjectGetPropertyData(dev, &a, 0, NULL, &sz, &n) || !n) {
            printf("This driver has no input safety offset setting.\n");
            return 1;
        }
        CFNumberGetValue(n, kCFNumberIntType, &us);
        CFRelease(n);
    }
    printf("Input safety offset setting: %g ms.\n", us / 1000.0);
    return 0;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        /* What was typed, checked whole before anything looks for a box. */
        const char *cmd = argc < 2 ? "status" : argv[1];
        enum { STATUS, RATE, USB, THRU, WATCH, STREAM, SAFETY } what;
        double value = 0;   /* the seconds or the ms given; 0: none */
        int deck = -1, most = 2;   /* for stream, 4 is Aux */
        if (!strcmp(cmd, "--version") || !strcmp(cmd, "-v")) {
            if (argc > 2) return wrong("it takes no", argv[2]);
            printf("sl4panel %s\n", SL4_VERSION);
            return 0;
        }
        if (!strcmp(cmd, "--help") || !strcmp(cmd, "-h") || !strcmp(cmd, "help")) { fputs(HELP, stdout); return 0; }
        if (!strcmp(cmd, "status")) what = STATUS;
        else if (!strcmp(cmd, "rate") || !strcmp(cmd, "sr")) {
            what = RATE;
            if (argc >= 3) return wrong("the SL 4's SAMPLE RATE switch sets the rate, not", argv[2]);
        } else if (!strcmp(cmd, "usb") || !strcmp(cmd, "thru")) {
            what = cmd[0] == 'u' ? USB : THRU; most = 3;
            if (argc >= 3 && (deck = deck_index(argv[2])) < 0) return wrong("the deck is 1 to 4, not", argv[2]);
        } else if (!strcmp(cmd, "watch")) {
            what = WATCH; most = 3;
            value = argc >= 3 ? number(argv[2], 86400) : 60;
            if (!value) return wrong("the seconds are a number, up to 86400, not", argv[2]);
        } else if (!strcmp(cmd, "stream")) {
            what = STREAM; most = 4;
            value = argc >= 3 ? number(argv[2], 3600) : 10;
            if (!value) return wrong("the seconds are a number, up to 3600, not", argv[2]);
            if (argc >= 4 && (deck = strcasecmp(argv[3], "aux") ? deck_index(argv[3]) : 4) < 0) return wrong("the output is 1 to 4 or aux, not", argv[3]);
        } else if (!strcmp(cmd, "safety")) {
            what = SAFETY; most = 3;
            if (argc >= 3 && (value = number(argv[2], 20)) < 0.5) return wrong("the offset is 0.5 to 20 ms, not", argv[2]);
        } else return wrong("there is no command", cmd);
        if (argc > most) return wrong("it takes no", argv[most]);

        /* No box on USB: say so before any CoreAudio call, so a run with no box never waits on coreaudiod
           or adds to its load (a slow or flooded coreaudiod can hold a client's first call for minutes). */
        bool boot_mode = false;
        if (!sl4_on_usb(&boot_mode)) {
            printf("No SL 4 connected.\n");
            return 1;
        }
        /* Find the driver's device; without it, say why. */
        AudioObjectID dev = sl4h_find_device();
        if (dev == kAudioObjectUnknown) {
            if (boot_mode)
                printf("The SL 4 is in its firmware updater: it passes no audio until its firmware is written again.\n");
            else
                printf("Error: an SL 4 is connected, but the SL 4 CoreAudio driver is not loaded in coreaudiod.\n");
            return 1;
        }
        switch (what) {
            case STATUS: return print_status(dev) ? 0 : 1;
            case RATE:   return rate(dev);
            case USB:    return set_thru(dev, false, deck);
            case THRU:   return set_thru(dev, true, deck);
            case WATCH:  return watch(dev, value);
            case STREAM: return stream(dev, value, deck);
            case SAFETY: return safety(dev, value);
        }
    }
    return 0;
}
