// test-thru.m — when the driver switches the decks by itself (make thrutest): with one computer on the box, at the first
// stream's start and after the last one's stop; with a computer on each USB port, never. The driver's own source, on a
// pretend box: one set of thru switches, two USB ports, and a count of the thru commands it was sent. Needs no box, and
// opens none: the stand-in is put where the opened device goes, and nothing is looked for on USB.
#import <Foundation/Foundation.h>
#import <IOKit/IOKitLib.h>
#import <IOUSBHost/IOUSBHost.h>
#include <stdio.h>
#define IOServiceMatching(name) NULL
static int services;   // how many the next iterator has
static io_service_t next_service(io_iterator_t i) { return services > 0 ? services--, (io_service_t)1 : IO_OBJECT_NULL; }
#define IOIteratorNext next_service
#define IOObjectRelease(o) ((void)(o))
#include "SL4Device.m"
#undef IOServiceMatching

// The box. Touched on g_q only, as its commands and reports are.
static bool box_thru[SL4_NDECKS];   // its switches: true = analogue thru
static int  thru_sent;              // thru commands from this Mac
static int  reports_sent;           // commands switching its reports on (0x36, 1)
static bool other;                  // a computer is on the other port
static int  silent;                 // how many of the next port questions it doesn't answer (-1: none)

typedef void (^Done)(IOReturn, NSUInteger);
static Done pending;                // the read the driver keeps queued
static NSMutableData *pending_buf;
static void to_mac(NSData *report) {
    dispatch_async(g_q, ^{
        Done d = pending;
        pending = nil;
        if (!d) return;
        memcpy(pending_buf.mutableBytes, report.bytes, HID_REPORT_LEN);
        d(kIOReturnSuccess, HID_REPORT_LEN);
    });
}
static void report(uint8_t type, const uint8_t *p, size_t n) {
    uint8_t b[HID_REPORT_LEN] = {type, 0x1C, 0xC5, 0x00, 0x0F};
    memcpy(b + 5, p, n);
    to_mac([NSData dataWithBytes:b length:sizeof b]);
}
static void report_deck(int d) { report(SL4_REPORT_HIDI, (uint8_t[]){3, box_thru[d] ? 0x91 : 0x81, SL4_NOTE_THRU_DECK1 + d, 0x40}, 4); }
static void command(const uint8_t *c) {
    uint8_t r[HID_REPORT_LEN] = {0};
    memcpy(r, c, 5);
    if (c[0] == SL4_CMD_NO_REPLY) return;
    if (c[0] == SL4_CMD_REPORTS && c[5] == 1) reports_sent++;
    if (c[0] == SL4_CMD_PORT_STATUS) {
        if (silent) { if (silent > 0) silent--; return; }
        r[5] = 1; r[6] = other;
    }
    if (c[0] == SL4_CMD_VERSION) { r[5] = 1; r[6] = 2; }
    if (c[0] == SL4_CMD_PORT_SPEED) r[5] = 2;
    if (c[0] == SL4_CMD_GET_RATE) { r[5] = 0; r[6] = 48000 >> 8; r[7] = 48000 & 0xFF; }
    to_mac([NSData dataWithBytes:r length:sizeof r]);
    if (c[0] != SL4_CMD_HIDI) return;
    if (c[6] == 0xF0) { for (int d = 0; d < SL4_NDECKS; d++) report_deck(d); return; }
    int d = c[7] - SL4_NOTE_THRU_DECK1;
    if (d < 0 || d >= SL4_NDECKS) return;
    box_thru[d] = c[6] == 0x90;
    thru_sent++;
    report_deck(d);
}

@interface Standin : NSObject { bool reports; }   // the pipe the box's reports come in on
@end
@implementation Standin
- (BOOL)enqueueIORequestWithData:(NSMutableData *)b completionTimeout:(NSTimeInterval)t error:(NSError **)e completionHandler:(Done)h {
    pending_buf = b; pending = h;
    return YES;
}
- (BOOL)enqueueIORequestWithData:(NSMutableData *)b transactionList:(void *)l transactionListCount:(NSUInteger)n firstFrameNumber:(uint64_t)f
                         options:(NSUInteger)o error:(NSError **)e completionHandler:(id)h { return YES; }
- (BOOL)sendIORequestWithData:(NSMutableData *)b bytesTransferred:(NSUInteger *)n completionTimeout:(NSTimeInterval)t error:(NSError **)e {
    NSData *c = [NSData dataWithData:b];
    dispatch_async(g_q, ^{ command(c.bytes); });
    return YES;
}
- (BOOL)clearStallWithError:(NSError **)e { return YES; }
- (BOOL)abortWithError:(NSError **)e { if (reports) pending = nil; return YES; }
- (BOOL)selectAlternateSetting:(NSUInteger)a error:(NSError **)e { return YES; }
- (void)destroy {}
- (id)copyPipeWithAddress:(NSUInteger)a error:(NSError **)e { Standin *p = [Standin new]; p->reports = a == EP_HID_IN; return p; }
- (NSMutableData *)ioDataWithCapacity:(NSUInteger)n error:(NSError **)e { return [NSMutableData dataWithLength:n]; }
- (uint64_t)currentMicroframeWithTime:(uint64_t *)t error:(NSError **)e { if (t) *t = mach_absolute_time(); return 8000; }
- (uint64_t)frameNumberWithTime:(uint64_t *)t { if (t) *t = mach_absolute_time(); return 1000; }
- (io_service_t)ioService { return IO_OBJECT_NULL; }
- (const void *)interfaceDescriptor { return NULL; }
- (const void *)configurationDescriptor { return NULL; }
- (BOOL)configureWithValue:(NSUInteger)v matchInterfaces:(BOOL)m error:(NSError **)e { return YES; }
- (id)forwardingTargetForSelector:(SEL)s { printf("FAIL: the stand-in has no %s\n", sel_getName(s)); exit(1); }
@end

static OSStatus host_copy(AudioServerPlugInHostRef h, CFStringRef key, CFPropertyListRef *v) { *v = NULL; return 0; }
static OSStatus host_write(AudioServerPlugInHostRef h, CFStringRef key, CFPropertyListRef v) { return 0; }
static OSStatus host_changed(AudioServerPlugInHostRef h, AudioObjectID o, UInt32 n, const AudioObjectPropertyAddress *a) { return 0; }
static OSStatus host_request(AudioServerPlugInHostRef h, AudioObjectID o, UInt64 a, void *i) { return 0; }
static const AudioServerPlugInHostInterface host = { .PropertiesChanged = host_changed, .CopyFromStorage = host_copy, .WriteToStorage = host_write,
                                                     .RequestDeviceConfigurationChange = host_request };

static int failed;
static void check(const char *what, bool ok) { printf("%s: %s\n", ok ? "PASS" : "FAIL", what); failed += !ok; }
static void settle(void) { for (int i = 0; i < 12; i++) { dispatch_sync(g_q, ^{}); usleep(1000); } }
static void wait_ms(int ms) { usleep((useconds_t)ms * 1000); settle(); }
// The decks at the box, "TTTT" = all on thru, "uuuu" = all on USB audio; and no thru command since the last look, or some.
static bool decks(const char *want) {
    __block bool same = true;
    dispatch_sync(g_q, ^{ for (int d = 0; d < SL4_NDECKS; d++) same = same && box_thru[d] == (want[d] == 'T'); });
    return same;
}
static void at_box(const char *now) {   // somebody else switches them: the other computer, or an app on this one
    dispatch_sync(g_q, ^{ for (int d = 0; d < SL4_NDECKS; d++) { box_thru[d] = now[d] == 'T'; report_deck(d); } });
    settle();
    thru_sent = 0;
}
static void interfaces(void) {          // as the driver finds them again for each stream
    if (!g_play) g_play = (id)[Standin new];
    if (!g_cap) g_cap = (id)[Standin new];
}
static void plug_in(void) {
    g_dev = (id)[Standin new]; g_hid = (id)[Standin new];
    g_hpipe_in = g_hpipe_out = nil;
    g_has_microframes = [g_dev respondsToSelector:@selector(currentMicroframeWithTime:error:)];   // as usb_open_hid finds it
    thru_sent = 0;
    atomic_store(&g_box_present, true);
    connect_box(0, atomic_load(&g_conn_gen));
    settle();
}
static void unplug(void) { services = 1; on_usb_removed(NULL, 0); settle(); }
static bool start(UInt32 app) { interfaces(); bool ok = SL4_StartIO(NULL, kObjDevice, app) == 0; settle(); return ok; }
static void stop(UInt32 app) { SL4_StopIO(NULL, kObjDevice, app); settle(); }
#define AFTER_STOP (STOP_WAIT_MS + 300)

int main(void) { @autoreleasepool {
    setvbuf(stdout, NULL, _IOLBF, 0);
    mach_timebase_info(&g_tb);
    g_host = &host;
    g_log = OS_LOG_DISABLED;
    g_q = usb_queue_create();
    g_hotplug_q = dispatch_queue_create("test.hotplug", DISPATCH_QUEUE_SERIAL);

    printf("One computer\n");
    plug_in();
    check("plugged in: every deck on thru", decks("TTTT") && thru_sent == 4);
    check("the first stream: every deck on USB audio", start(7) && decks("uuuu"));
    stop(7);
    check("it stops: the decks stay for now", decks("uuuu"));
    wait_ms(AFTER_STOP);
    check("and go on thru after the wait", decks("TTTT"));
    start(7); at_box("uTuT"); unplug(); plug_in();
    check("a replug while it streams: the decks as they were", decks("uTuT") && thru_sent == 4);
    check("and as the stream comes back", start(7) && decks("uTuT"));
    stop(7); wait_ms(AFTER_STOP);
    check("it stops: every deck on thru", decks("TTTT"));
    silent = 2; thru_sent = 0;
    check("the box is slow to say who is there: the decks are still set", start(7) && decks("uuuu") && thru_sent == 4);
    stop(7); wait_ms(AFTER_STOP);

    printf("A computer on each port\n");
    unplug(); other = true; at_box("uTuu"); plug_in();
    check("plugged in while the other one plays: nothing is sent", decks("uTuu") && thru_sent == 0);
    wait_ms(SETTLE_CHECK_MS + SETTLE_STATE_MS + 300);
    check("nor by the check 2 s later", decks("uTuu") && thru_sent == 0);
    check("a stream starts: nothing is sent", start(7) && decks("uTuu") && thru_sent == 0);
    at_box("uTuT");
    stop(7); wait_ms(AFTER_STOP);
    check("it stops: nothing is sent", decks("uTuT") && thru_sent == 0);
    at_box("TTTT");
    check("a stream starts with every deck on thru: nothing is sent", start(7) && decks("TTTT") && thru_sent == 0);
    start(8); stop(8);
    check("a second app comes and goes: nothing is sent", thru_sent == 0);
    at_box("uuTT"); unplug(); at_box("TuuT"); plug_in();
    check("a replug while it streams, the decks changed meanwhile: nothing is sent", decks("TuuT") && thru_sent == 0);
    start(7);
    check("nor as the stream comes back", decks("TuuT") && thru_sent == 0);
    stop(7); wait_ms(AFTER_STOP);
    dispatch_sync(g_q, ^{ box_thru[0] = false; });   // changed while this Mac slept: no report
    settle_check("After the Mac woke", atomic_load(&g_conn_gen)); wait_ms(SETTLE_STATE_MS + 300);
    check("the other one changed a deck while this Mac slept: nothing is sent", decks("uuuT") && thru_sent == 0);
    uint8_t on[4] = {3, 0x90, SL4_NOTE_THRU_DECK1, 0};
    hid_cmd(SL4_CMD_HIDI, on, 4, NULL, NULL); settle();
    check("an app's own command still goes through", decks("TuuT") && thru_sent == 1);

    printf("Who is there changes, with no report of it\n");
    thru_sent = 0; other = false;
    check("the other one has gone: a stream's start sets the decks", start(7) && decks("uuuu") && thru_sent == 4);
    other = true; thru_sent = 0;
    stop(7); wait_ms(AFTER_STOP);
    check("another has come: the stop sends nothing", decks("uuuu") && thru_sent == 0);

    printf("The other computer leaves\n");
    uint8_t port_a = 0;
    #define OTHER_GOES() do { other = false; dispatch_sync(g_q, ^{ report(SL4_REPORT_OTHER_GONE, &port_a, 1); }); settle(); thru_sent = 0; } while (0)
    #define AFTER_OTHER (RESUME_WAIT_MS + STOP_WAIT_MS + 300)
    other = true; at_box("uTuu"); OTHER_GOES();
    wait_ms(RESUME_WAIT_MS - 500);
    check("with nothing streaming here: the decks stay for now", decks("uTuu") && thru_sent == 0);
    wait_ms(AFTER_OTHER - RESUME_WAIT_MS + 500);
    check("and go on thru after the wait", decks("TTTT"));
    other = true; at_box("uTuu"); OTHER_GOES(); wait_ms(1000); other = true;
    wait_ms(AFTER_OTHER);
    check("it comes straight back: nothing is sent", decks("uTuu") && thru_sent == 0);
    start(7); OTHER_GOES(); wait_ms(AFTER_OTHER);
    check("while something streams here: nothing is sent", decks("uTuu") && thru_sent == 0);
    stop(7); wait_ms(AFTER_STOP);
    check("and the last stop then puts them on thru", decks("TTTT"));

    printf("The box doesn't answer\n");
    other = false; silent = -1; at_box("uTuu"); 
    check("it counts as a computer being there: nothing is sent", start(7) && decks("uTuu") && thru_sent == 0);
    stop(7); wait_ms(AFTER_STOP); unplug(); plug_in();
    check("nor as it is plugged in", decks("uTuu") && thru_sent == 0);
    silent = 0; wait_ms(SETTLE_CHECK_MS + SETTLE_STATE_MS + 300);
    check("but the check 2 s later puts the decks on thru, once it does", decks("TTTT"));

    printf("The box doesn't answer at a replug\n");   // it has just powered up: its decks are back on thru, and it has kept nothing
    #define POWERED_UP() dispatch_sync(g_q, ^{ for (int d = 0; d < SL4_NDECKS; d++) box_thru[d] = true; })
    other = false; silent = 0; unplug(); plug_in(); wait_ms(AFTER_STOP);
    start(7); at_box("uTuT");
    silent = -1; unplug(); POWERED_UP(); plug_in();
    check("silent at the connect: nothing is sent, and the decks at the unplug are still owed", thru_sent == 0 && g_resume_pending);
    silent = 0;
    check("the stream comes back and the box answers: the decks as at the unplug", start(7) && decks("uTuT"));
    stop(7); wait_ms(AFTER_STOP);
    start(7); at_box("TuTu");
    silent = -1; unplug(); POWERED_UP(); plug_in(); start(7);
    check("silent at the stream's restart too: nothing is sent yet", decks("TTTT") && thru_sent == 0);
    silent = 0; settle_check("After connecting", atomic_load(&g_conn_gen)); settle();
    check("the check after the connection, with the stream running: the decks as at the unplug", decks("TuTu"));
    stop(7); wait_ms(AFTER_STOP);
    silent = 0;

    printf("The box's reports\n");
    other = false; unplug(); plug_in();
    check("plugged in: switched on", reports_sent > 0);
    start(7); reports_sent = 0; thru_sent = 0;   // as if that was lost, and Serato's stream restarted after the replug
    settle_check("After connecting", atomic_load(&g_conn_gen)); settle();
    check("the check 2 s later switches them on again, with a stream running", reports_sent == 1 && thru_sent == 0);
    stop(7); wait_ms(AFTER_STOP);

    printf("Serato, with a computer on each port\n");
    AudioObjectPropertyAddress da = { kSL4PropAppDecks, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    int one = 1;
    CFNumberRef yes = CFNumberCreate(NULL, kCFNumberIntType, &one);
    #define SERATO_ASKS() do { SL4_SetPropertyData(NULL, kObjDevice, 1, &da, 0, NULL, sizeof yes, &yes); settle(); } while (0)
    for (int d = 0; d < SL4_NDECKS; d++) g_app_thru[d] = d == 0;   // as Serato left them here: Deck 1 on thru
    other = true; at_box("uTuT");
    SERATO_ASKS();
    check("it asks for its decks: nothing is sent", decks("uTuT") && thru_sent == 0);
    check("nor as its stream starts", start(7) && decks("uTuT") && thru_sent == 0);
    OTHER_GOES(); wait_ms(AFTER_OTHER);
    check("the other one leaves while it streams: nothing is sent", decks("uTuT") && thru_sent == 0);
    stop(7); wait_ms(AFTER_STOP);
    check("and the last stop then puts them on thru", decks("TTTT"));
    SERATO_ASKS();
    check("alone, it asks again: its decks as it left them", decks("uTuT"));
    start(7); stop(7); wait_ms(AFTER_STOP);
    CFRelease(yes);

    printf("test-thru: %s\n", failed ? "FAIL" : "PASS");
    return failed != 0;
} }
