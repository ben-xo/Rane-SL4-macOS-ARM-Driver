// test-reports.m — what the driver does with the reports the box sends (make reporttest): one of a type it doesn't
// know, or a note it doesn't know in a 0x40 report, is logged once a connection; clients get every note, and no report
// of an unknown type; and a reply that comes too late isn't taken for a report. The driver's own source, with a stand-in
// for the box's HID interface and the log's lines kept here. Needs no box, and opens none: usb_open_hid looks for one
// only when it has no device, and the stand-in is there first.
#import <Foundation/Foundation.h>
#import <IOUSBHost/IOUSBHost.h>
#include <os/log.h>
#include <stdarg.h>

static int lines;          // "doesn't know" lines logged
static char line[256];     // the last of them
static void keep(const char *fmt, ...) {
    if (!strstr(fmt, "the driver doesn't know")) return;
    va_list a;
    va_start(a, fmt); vsnprintf(line, sizeof line, fmt, a); va_end(a);
    lines++;
}
#undef os_log
#define os_log(log, fmt, ...) keep(fmt, ##__VA_ARGS__)
#include "SL4Device.m"

typedef void (^Done)(IOReturn, NSUInteger);
static bool box_answers;
static uint8_t box_refuses;   // the box answers with this refusal (0: with the command)
static uint32_t box_rate;     // the rate the box answers 0x4A with (0: zeros, as to any command)
static uint8_t last_cmd[HID_REPORT_LEN];
static Done pending;       // the read the driver keeps queued
static NSMutableData *pending_buf;

// Deliver 64 bytes from the box on the driver's USB queue, as a completion is.
static void from_box(const uint8_t *report) {
    Done d = pending;
    pending = nil;
    if (!d) { printf("FAIL: the driver has no read queued\n"); exit(1); }
    memcpy(pending_buf.mutableBytes, report, HID_REPORT_LEN);
    d(kIOReturnSuccess, HID_REPORT_LEN);
}
// A report of the box's own: its USB IDs where a reply has its tag, then n bytes.
static NSMutableData *sent;    // the note reports, for what the clients should get
static void box_sends(uint8_t type, const uint8_t *bytes, uint8_t n) {
    uint8_t b[HID_REPORT_LEN] = {type, 0x1C, 0xC5, 0x00, 0x0F, n};
    const uint8_t *r = b;
    memcpy(b + 6, bytes, n);
    if (type == SL4_REPORT_HIDI) [sent appendBytes:b length:sizeof b];
    dispatch_sync(g_q, ^{ from_box(r); });
}
static void box_note(uint8_t status, uint8_t note) { box_sends(SL4_REPORT_HIDI, (uint8_t[]){status, note, 0x40}, 3); }

@interface Standin : NSObject
@end
@implementation Standin
- (BOOL)enqueueIORequestWithData:(NSMutableData *)b completionTimeout:(NSTimeInterval)t error:(NSError **)e completionHandler:(Done)h {
    pending_buf = b; pending = h;
    return YES;
}
- (BOOL)sendIORequestWithData:(NSMutableData *)b bytesTransferred:(NSUInteger *)n completionTimeout:(NSTimeInterval)t error:(NSError **)e {
    memcpy(last_cmd, b.bytes, HID_REPORT_LEN);
    if (box_answers && last_cmd[0] != SL4_CMD_NO_REPLY) {
        uint8_t r[HID_REPORT_LEN] = {0};
        memcpy(r, last_cmd, 5);
        if (box_refuses) r[0] = box_refuses;
        if (r[0] == SL4_CMD_GET_RATE && box_rate) { r[5] = box_rate >> 16; r[6] = box_rate >> 8; r[7] = box_rate; }
        NSData *d = [NSData dataWithBytes:r length:sizeof r];
        dispatch_async(g_q, ^{ from_box(d.bytes); });
    }
    return YES;
}
- (BOOL)abortWithError:(NSError **)e {
    dispatch_sync(g_q, ^{ Done d = pending; pending = nil; if (d) d(kIOReturnAborted, 0); });
    return YES;
}
- (BOOL)clearStallWithError:(NSError **)e { return YES; }
- (id)copyPipeWithAddress:(NSUInteger)a error:(NSError **)e { return [Standin new]; }
- (NSMutableData *)ioDataWithCapacity:(NSUInteger)n error:(NSError **)e { return [NSMutableData dataWithLength:n]; }
- (io_service_t)ioService { return IO_OBJECT_NULL; }
- (const void *)configurationDescriptor { static int configured; return &configured; }
- (void)destroy {}
- (id)forwardingTargetForSelector:(SEL)s { printf("FAIL: the stand-in has no %s\n", sel_getName(s)); exit(1); }
@end

static int failed;
static void check(const char *what, bool ok) { printf("%s: %s\n", ok ? "PASS" : "FAIL", what); failed += !ok; }
static bool connect_standin(void) {
    g_dev = (id)[Standin new]; g_hid = (id)[Standin new];
    atomic_store(&g_hw_connected, false);   /* as a close leaves it */
    return usb_open_hid(false, NULL);
}
// Two clients read the reports queued for them ('sl4q'), as coreaudiod asks for it. True if each has had every note
// report sent, byte for byte, and nothing else.
static NSMutableData *got[2];
static bool clients_have_all(void) {
    AudioObjectPropertyAddress a = {kSL4PropUnsolQueue, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
    bool all = true;
    for (int i = 0; i < 2; i++) {
        CFDataRef d = NULL;
        UInt32 n = sizeof d;
        if (SL4_GetPropertyData(NULL, kObjDevice, 101 + i, &a, 0, NULL, sizeof d, &n, &d) || !d) return false;
        [got[i] appendData:CFBridgingRelease(d)];
        all = all && [got[i] isEqual:sent];
    }
    return all;
}

int main(void) { @autoreleasepool {
    sent = [NSMutableData new]; got[0] = [NSMutableData new]; got[1] = [NSMutableData new];
    box_answers = true;
    check("the driver connects to the stand-in", connect_standin());
    check("two clients start reading", clients_have_all());

    // The five notes it knows, on and off, log nothing and set the status.
    for (uint8_t n = 0x5C; n <= 0x60; n++) { box_note(0x80, n); box_note(0x90, n); }
    check("the five known notes: none logged", lines == 0);
    check("and they set every deck's thru and the power supply", g_st.thru[0] && g_st.thru[1] && g_st.thru[2] && g_st.thru[3] && g_st.note60 == 1 && g_st.ext_power == 2);
    box_note(0x80, 0x60);
    check("the power supply out: the status says so", g_st.note60 == 0 && g_st.ext_power == 1 && lines == 0);

    // A note it doesn't know.
    box_note(0x91, 0x61);
    check("an unknown note is logged", lines == 1 && strstr(line, "a note the driver doesn't know: 0x61 (91 61 40, passed on"));
    printf("      %s\n", line);
    box_note(0x91, 0x61); box_note(0x81, 0x61);
    check("the same note again isn't, on or off", lines == 1);
    box_note(0x90, 0x00); box_note(0x90, 0xE1);
    check("two other unknown notes are", lines == 3 && strstr(line, "0xe1 ("));
    box_sends(SL4_REPORT_HIDI, (uint8_t[]){0x80, 0x5E, 0x40, 0x90, 0x22, 0x40, 0x80, 0x5F, 0x40}, 9);
    check("one between two known notes is, and both of those count", lines == 4 && strstr(line, "0x22 (") && !g_st.thru[2] && !g_st.thru[3]);
    check("both clients got every note report as it was sent", clients_have_all());

    // A report of a type it doesn't know.
    box_sends(0x55, (uint8_t[]){0x12}, 1);
    check("an unknown type is logged", lines == 5 && strstr(line, "a report of a type the driver doesn't know: 0x55"));
    printf("      %s\n", line);
    box_sends(0x55, (uint8_t[]){0x34}, 1);
    check("a second of the same type isn't", lines == 5);
    check("neither goes to a client", clients_have_all());

    // A reply after hid_cmd gave up (150 ms), and a refusal: each has the command's tag.
    box_answers = false;
    uint8_t reply[HID_REPORT_LEN];
    __block struct { uint8_t b[HID_REPORT_LEN]; } late = {{0}};
    check("a command with no answer fails", !hid_cmd(SL4_CMD_VERSION, NULL, 0, reply, NULL));
    memcpy(late.b, last_cmd, 5);
    dispatch_sync(g_q, ^{ from_box(late.b); });
    late.b[0] = 0xFF;
    dispatch_sync(g_q, ^{ from_box(late.b); });
    check("its late reply isn't logged, nor a late refusal", lines == 5);

    // After a reconnect.
    usb_close_all();
    box_answers = true;
    check("the driver connects again", connect_standin() && lines == 5);
    box_note(0x91, 0x61); box_note(0x91, 0x61);
    check("the same note is logged again, once", lines == 6 && strstr(line, "0x61 ("));
    box_sends(0x55, (uint8_t[]){0x12}, 1); box_sends(0x55, (uint8_t[]){0x12}, 1);
    check("and the same type, once", lines == 7 && strstr(line, "0x55"));
    box_note(0x90, 0x5C); box_note(0x90, 0x60);
    check("the known notes still aren't", lines == 7);
    check("both clients still got every note report", clients_have_all());
    check("and a command is still answered", hid_cmd(SL4_CMD_VERSION, NULL, 0, reply, NULL));
    box_refuses = 0xFE;
    check("a refusal of 0xFD to 0xFF, with the command's tag, refuses it", !hid_cmd(SL4_CMD_VERSION, NULL, 0, reply, NULL) && reply[0] == 0xFE);
    box_refuses = 0;
    static uint8_t zero_tag[HID_REPORT_LEN] = { 0x47 };   // a report type no box sends, its tag bytes zero (as the SL 3's are)
    dispatch_sync(g_q, ^{ from_box(zero_tag); });
    check("a report with a zero tag is the box's own: logged once as one", lines == 8);

    // Each of the driver's own properties is in the list the HAL reads: one left out can't be read or set by any client.
    AudioObjectPropertyAddress pa = { kAudioObjectPropertyCustomPropertyInfoList, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    AudioServerPlugInCustomPropertyInfo listed[16];
    UInt32 size = 0, got = 0;
    SL4_GetPropertyDataSize(NULL, kObjDevice, 0, &pa, 0, NULL, &size);
    check("the list fits the test's room for it", size <= sizeof listed);   /* else make `listed` bigger */
    SL4_GetPropertyData(NULL, kObjDevice, 0, &pa, 0, NULL, sizeof listed, &got, listed);
    const UInt32 own[] = { kSL4PropHIDCommand, kSL4PropStatus, kSL4PropUnsolQueue, kSL4PropMeters, kSL4PropAppDecks, kSL4PropInSafety };
    int there = 0;
    for (size_t i = 0; i < sizeof own / sizeof *own; i++) {
        AudioObjectPropertyAddress oa = { own[i], kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
        for (UInt32 k = 0; k < got / sizeof *listed; k++) there += listed[k].mSelector == own[i] && SL4_HasProperty(NULL, kObjDevice, 0, &oa);
    }
    check("each of the driver's own properties is declared, once", size == got && there == sizeof own / sizeof *own && got == sizeof own / sizeof *own * sizeof *listed);


    // The rate (engine/rate.inc.m), owned by the box on the SL 4: in the settle check, the device follows the box's rate
    // (taken at once while the HAL hasn't listed the device); a box that doesn't answer changes nothing; a client's other
    // rate is refused, and the configuration change takes only a rate the box has.
    box_answers = true; box_rate = 96000; g_sr = 48000.0; atomic_store(&g_hal_listed, false);
    pthread_mutex_lock(&g_mutex); rate_reconcile("Test"); pthread_mutex_unlock(&g_mutex);
    check("the box at 96 kHz, the device not listed: followed at once", g_sr == 96000.0 && g_st.box_rate == 96000);
    box_answers = false; g_sr = 48000.0; g_st.box_rate = 0;
    pthread_mutex_lock(&g_mutex); rate_reconcile("Test"); pthread_mutex_unlock(&g_mutex);
    check("the box not saying: nothing changes", g_sr == 48000.0 && g_st.box_rate == 0 && last_cmd[0] == SL4_CMD_GET_RATE);
    box_answers = true; box_rate = 0;
    check("a client's other rate, and a rate the box hasn't: refused",
          request_sample_rate(96000.0) == kAudioDeviceUnsupportedFormatError && request_sample_rate(48000.0) == kAudioHardwareNoError &&
          config_change(kObjDevice, 44100) == kAudioHardwareBadObjectError && g_sr == 48000.0);

    // The decks (engine/deck.inc.m), from the SL 4's facts: a deck's command, and the log's list of them.
    box_answers = true;
    deck_write(1, true);
    bool on = last_cmd[0] == SL4_CMD_HIDI && last_cmd[5] == 0x03 && last_cmd[6] == 0x90 && last_cmd[7] == 0x5D && last_cmd[8] == 0;
    deck_write(3, false);
    bool off = last_cmd[0] == SL4_CMD_HIDI && last_cmd[5] == 0x03 && last_cmd[6] == 0x80 && last_cmd[7] == 0x5F && last_cmd[8] == 0;
    check("a deck's command: Note On (thru) or Off (USB) of its note, 0x5C + the deck", on && off);
    char list[64]; const uint8_t decks[4] = { 1, 0, 0, 1 };
    check("the decks in the log: \"deck 1 thru, deck 2 USB, deck 3 USB, deck 4 thru\"",
          !strcmp(deck_list(decks, list, sizeof list), "deck 1 thru, deck 2 USB, deck 3 USB, deck 4 thru"));
    // A client's deck command through the passthrough: the routing the driver knows follows it; another note doesn't.
    uint8_t usb_2[HID_REPORT_LEN] = { SL4_CMD_HIDI, 1, 0, 0, 0, 0x03, 0x80, 0x5D, 0x00 };
    uint8_t other[HID_REPORT_LEN] = { SL4_CMD_HIDI, 1, 0, 0, 0, 0x03, 0x90, 0x61, 0x00 };
    for (int d = 0; d < 4; d++) g_routing_known[d] = g_st.thru[d] = 1;
    deck_catch(usb_2); deck_catch(other);
    check("a client's deck is caught (deck 2 to USB), another note isn't; the status waits for the box's report",
          g_routing_known[0] == 1 && g_routing_known[1] == 0 && g_routing_known[2] == 1 && g_routing_known[3] == 1 &&
          g_st.thru[1] == 1);
    // The other USB port's reports (port_report, [5]: the other port's index): the status follows, clients get each, none is
    // logged as unknown.
    static const uint8_t none[1];
    uint64_t q0 = g_unsol_w; int lines0 = lines;
    box_sends(SL4_REPORT_OTHER_CAME, none, 1);   // a computer came on port B
    bool came = g_st.port_b == 2 && other_computer_here();
    box_sends(SL4_REPORT_BRIDGE, none, 0);       // a packet from it
    box_sends(SL4_REPORT_OTHER_GONE, none, 1);   // it went
    check("the other port: a computer coming and going, and its packet, reach the status and the clients",
          came && g_st.port_b == 0 && !other_computer_here() && g_unsol_w - q0 == 3 && lines == lines0);

    printf("test-reports: %s\n", failed ? "FAIL" : "PASS");
    return failed != 0;
} }
