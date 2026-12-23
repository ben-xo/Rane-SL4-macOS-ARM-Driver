/*
 * test-panel-commands.m — each of sl4panel's commands: what it prints, its exit status and what it sends the box
 * (make paneltest). It builds the panel's own source with CoreAudio's calls and the box replaced: no box, no CoreAudio.
 */
#import <Foundation/Foundation.h>
#import <CoreAudio/CoreAudio.h>
#import <IOKit/IOKitLib.h>
#include <math.h>
#include "SL4Passthrough.h"

/* The stand-in driver and its box. */
static bool b_usb, b_driver, b_answers, b_streaming, b_leaves;
static uint8_t b_power;             /* 1 in, 0 out, 0xFF the box hasn't said: the driver's status has it */
static double b_rate;
static uint8_t b_sent[16][3];       /* each thru message sent: status, note */
static int b_nsent, b_safety, b_reads;
static NSMutableData *b_queue;      /* this process's reports; nil until its first read */
static void b_report(const uint8_t *m, uint8_t n) {
    uint8_t r[64] = { 0x40, 0x1C, 0xC5, 0x00, 0x0F, n };
    memcpy(r + 6, m, n);
    [b_queue appendBytes:r length:64];
}
static OSStatus t_get(AudioObjectID o, const AudioObjectPropertyAddress *a, UInt32 qs, const void *q, UInt32 *sz, void *d) {
    (void)o; (void)qs; (void)q; (void)sz;
    switch (a->mSelector) {
        case kAudioDevicePropertyNominalSampleRate: *(Float64 *)d = b_rate; return 0;
        case kAudioDevicePropertyStreams: *(AudioObjectID *)d = 8; return 0;
        case kAudioDevicePropertyLatency:   /* the stream's (8) has the same code */
            *(UInt32 *)d = o == 8 ? 24 : a->mScope == kAudioObjectPropertyScopeOutput ? 48 : 24; return 0;
        case kAudioDevicePropertySafetyOffset: *(UInt32 *)d = 72; return 0;
        case 'sl4i': *(CFNumberRef *)d = CFNumberCreate(NULL, kCFNumberIntType, &b_safety); return 0;
        case 'sl4q': {
            if (b_leaves && ++b_reads > 5) b_driver = false;      /* the box goes while it is watched */
            CFDataRef r = (__bridge_retained CFDataRef)[(b_queue ?: [NSData data]) copy];
            b_queue = [NSMutableData data];
            *(CFDataRef *)d = r; return 0;
        }
        case 'sl4s': {
            extern NSData *t_status(void);
            *(CFDataRef *)d = (__bridge_retained CFDataRef)t_status(); return 0;
        }
    }
    return -1;
}
static OSStatus t_set(AudioObjectID o, const AudioObjectPropertyAddress *a, UInt32 qs, const void *q, UInt32 sz, const void *d) {
    (void)o; (void)qs; (void)q; (void)sz;
    if (a->mSelector == 'sl4i') {
        if (b_streaming) return -2;
        CFNumberGetValue(*(const CFNumberRef *)d, kCFNumberIntType, &b_safety); return 0;
    }
    printf("FAIL  set a property the panel has no command for\n"); exit(1);   /* the rate: only the box sets it */
}
static AudioObjectID t_find(void) { return b_driver ? 7 : kAudioObjectUnknown; }
static bool t_rate(AudioObjectID dev, uint32_t *hz) { (void)dev; *hz = (uint32_t)b_rate; return b_answers; }
static bool t_command(AudioObjectID dev, uint8_t req[SL4_REPORT], uint8_t reply[SL4_REPORT]) {
    (void)dev;
    memset(reply, 0, SL4_REPORT);
    /* Thru, and the request for its state, and nothing else: this box's other commands can write to it. */
    bool state = req[5] == 4 && !memcmp(req + 6, "\xF0\x17\x04\xF7", 4);
    bool thru = req[5] == 3 && (req[6] == 0x90 || req[6] == 0x80) && req[7] >= 0x5C && req[7] <= 0x5F;
    if (req[0] != 0x41 || !(state || thru)) { printf("FAIL  sent the box command 0x%02x\n", req[0]); exit(1); }
    if (thru) memcpy(b_sent[b_nsent++ & 15], req + 6, 3);
    if (!b_answers) return false;
    if (state) {
        uint8_t m[15] = { 0x91, 0x5C, 0x40, 0x81, 0x5D, 0x40, 0x81, 0x5E, 0x40, 0x81, 0x5F, 0x40, b_power == 1 ? 0x91 : 0x81, 0x60, 0x40 };
        b_report(m, 15);
    }
    return true;
}
static io_service_t t_match(mach_port_t p, CFDictionaryRef m) { (void)p; CFRelease(m); return b_usb ? 1 : 0; }
static kern_return_t t_release(io_object_t o) { (void)o; return 0; }
#define AudioObjectGetPropertyData t_get
#define AudioObjectSetPropertyData t_set
#define IOServiceGetMatchingService t_match
#define IOObjectRelease t_release
#define sl4h_command t_command
#define sl4h_rate t_rate
#define sl4h_find_device t_find
#define main panel_main
#include "sl4panel.m"
#undef main

NSData *t_status(void) {
    SL4StatusPacket s = { .connected = 1, .streaming = b_streaming, .sample_rate = (uint32_t)b_rate, .box_rate = (uint32_t)b_rate, .version_maj = 1, .version_min = 2,
                          .usb_link = 2, .port_a = 2, .note60 = b_power, .ext_power = b_power == 1 ? 2 : b_power == 0 ? 1 : 0, .in_safety_us = (uint32_t)b_safety, .early_read = 1, .hub_depth = 1 };
    return [NSData dataWithBytes:&s length:sizeof s];
}

static int bad, cases;
/* Run a command line; its exit status, and everything it printed to either output holding `want`. */
static void check(const char *line, int rc, const char *want) {
    char words[128]; const char *argv[8] = { "sl4panel" }; int argc = 1;
    snprintf(words, sizeof words, "%s", line);
    for (char *w = strtok(words, " "); w && argc < 8; w = strtok(NULL, " ")) argv[argc++] = w;
    fflush(stdout); fflush(stderr);
    char path[] = "/tmp/test-panel-commands.XXXXXX"; int f = mkstemp(path), out = dup(1), err = dup(2);
    unlink(path); dup2(f, 1); dup2(f, 2);
    int got = panel_main(argc, argv);
    fflush(stdout); fflush(stderr); dup2(out, 1); dup2(err, 2); close(out); close(err);
    static char all[8192]; ssize_t n = pread(f, all, sizeof all - 1, 0); close(f); all[n > 0 ? n : 0] = 0;
    cases++;
    if (got != rc || !strstr(all, want)) { bad++; printf("FAIL  sl4panel %s: exit %d, wanted %d and \"%s\" in:\n%s", line, got, rc, want, all); }
}
static void sent(const char *what, int n, uint8_t st, uint8_t note) {
    cases++;
    if (b_nsent != n || (n && (b_sent[n - 1][0] != st || b_sent[n - 1][1] != note))) { bad++; printf("FAIL  %s: %d sent, the last %02x %02x\n", what, b_nsent, b_sent[0][0], b_sent[0][1]); }
    b_nsent = 0;
}
static void box(void) {
    b_usb = b_driver = b_answers = true; b_power = b_streaming = b_leaves = false;
    b_rate = 48000; b_safety = 1500; b_nsent = b_reads = 0; b_queue = nil;
}

int main(void) {
    /* Wrong usage, with no box: 2, and no box is looked for. */
    b_usb = false;
    const char *wrongs[] = { "bogus", "rate 96000", "rate 48000x", "sr up", "usb middle", "usb 0", "thru 5", "thru aux", "thru 1x", "watch x", "watch 0",
                             "stream -1", "stream 5 up", "stream 5 5", "safety 0.2", "safety 21", "status now", "usb 1 2", "stream 5 1 2", "--version x" };
    for (size_t i = 0; i < sizeof wrongs / sizeof *wrongs; i++) check(wrongs[i], 2, "lists the commands");
    check("--help", 0, "Usage: sl4panel [command]"); check("--version", 0, "sl4panel "); check("-v", 0, "sl4panel ");
    /* No box, then no driver. */
    const char *all[] = { "", "status", "rate", "sr", "usb", "thru 1", "watch 1", "stream 1", "safety" };
    for (size_t i = 0; i < sizeof all / sizeof *all; i++) check(all[i], 1, "No SL 4 connected");
    box(); b_driver = false; check("status", 1, "driver is not loaded");
    /* The status, with the supply as the driver has it. */
    box(); check("", 0, "  Ext. Power    : no\n"); check("status", 0, "  Box Rate      : 48000 Hz");
    check("status", 0, "  Latency       : output 3.0 ms, input 2.5 ms");
    b_power = 1; check("status", 0, "  Ext. Power    : yes\n");
    b_power = 0xFF; check("status", 0, "  Ext. Power    : not known\n");
    /* The rate, which only the box sets. */
    box(); check("rate", 0, "Sample rate: 48000 Hz"); b_rate = 96000; check("sr", 0, "Sample rate: 96000 Hz");
    check("rate 48000", 2, "SAMPLE RATE switch sets the rate, not \"48000\""); check("rate", 0, "Sample rate: 96000 Hz");
    b_rate = 0; check("rate", 1, "could not read");
    /* Thru, one deck or all four. */
    box(); check("thru", 0, "Analogue thru on all four decks"); sent("thru", 4, 0x90, 0x5F);
    check("thru 1", 0, "Analogue thru on Deck 1"); sent("thru 1", 1, 0x90, 0x5C);
    check("usb 4", 0, "USB audio on Deck 4"); sent("usb 4", 1, 0x80, 0x5F);
    check("usb", 0, "USB audio on all four decks"); sent("usb", 4, 0x80, 0x5F);
    b_answers = false; check("usb 2", 1, "The SL 4 didn't answer: Deck 2 may not have changed");
    /* Watch: the state, and a box that goes. */
    box(); b_power = 1; check("watch 0.1", 0, "note 60 on (power supply in)");
    box(); b_leaves = true; check("watch 5", 3, "the SL 4 went away");
    /* The input safety offset. */
    box(); check("safety", 0, "1.5 ms"); check("safety 2", 0, "setting: 2 ms"); b_streaming = true; check("safety 3", 1, "Refused");
    if (bad) { printf("test-panel-commands: FAIL (%d of %d)\n", bad, cases); return 1; }
    printf("test-panel-commands: PASS (%d checks)\n", cases);
    return 0;
}
