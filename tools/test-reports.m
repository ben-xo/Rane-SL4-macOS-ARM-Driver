// test-reports.m — the SL 4's driver against the shared report test (tools/test-reports.inc.m, which says what it covers),
// and the SL 4's own cases: its five notes, a note it doesn't know in a 0x40 report, every note report reaching each
// client byte for byte, the rate it reports in its status, and its decks' names in the log (make reporttest). Needs no
// box, and opens none.
#define DRIVER_SOURCE "SL4Device.m"
#define DRIVER(fn)    SL4_##fn
#define OWN_PROPS     kSL4PropHIDCommand, kSL4PropStatus, kSL4PropUnsolQueue, kSL4PropMeters, kSL4PropAppDecks, kSL4PropInSafety
#define KEEP_ALSO     ""
static void box_cases(void);
#include "test-reports.inc.m"

// The note reports the box sends here, for what the clients should get.
static NSMutableData *sent;
static void notes(const uint8_t *m, uint8_t n) {
    uint8_t b[HID_REPORT_LEN] = {SL4_REPORT_HIDI, VID >> 8, VID & 0xFF, PID >> 8, PID & 0xFF, n};
    memcpy(b + 6, m, n);
    [sent appendBytes:b length:sizeof b];
    box_sends(SL4_REPORT_HIDI, m, n);
}
#define NOTES(...) do { const uint8_t m_[] = { __VA_ARGS__ }; notes(m_, sizeof m_); } while (0)
static void note(uint8_t status, uint8_t n) { NOTES(status, n, 0x40); }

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

static void box_cases(void) {
    sent = [NSMutableData new]; got[0] = [NSMutableData new]; got[1] = [NSMutableData new];
    check("two clients start reading", clients_have_all());

    // The five notes it knows, on and off, log nothing and set the status.
    int lines0 = lines;
    for (uint8_t n = 0x5C; n <= 0x60; n++) { note(0x80, n); note(0x90, n); }
    check("the five known notes: none logged", lines == lines0);
    check("and they set every deck's thru and the power supply",
          g_st.thru[0] && g_st.thru[1] && g_st.thru[2] && g_st.thru[3] && g_st.note60 == 1 && g_st.ext_power == 2);
    note(0x80, 0x60);
    check("the power supply out: the status says so", g_st.note60 == 0 && g_st.ext_power == 1 && lines == lines0);

    // A note it doesn't know: logged once a connection, and passed on.
    note(0x91, 0x61);
    check("an unknown note is logged", lines == lines0 + 1 && strstr(line, "a note the driver doesn't know: 0x61 (91 61 40, passed on"));
    printf("      %s\n", line);
    note(0x91, 0x61); note(0x81, 0x61);
    check("the same note again isn't, on or off", lines == lines0 + 1);
    note(0x90, 0x00); note(0x90, 0xE1);
    check("two other unknown notes are", lines == lines0 + 3 && strstr(line, "0xe1 ("));
    NOTES(0x80, 0x5E, 0x40, 0x90, 0x22, 0x40, 0x80, 0x5F, 0x40);
    check("one between two known notes is, and both of those count", lines == lines0 + 4 && strstr(line, "0x22 (") && !g_st.thru[2] && !g_st.thru[3]);
    check("both clients got every note report as it was sent", clients_have_all());
    box_sends(0x55, (const uint8_t[]){ 0x12 }, 1);   // a type it doesn't know: to no client (the shared test logs it)
    lines0 = lines;
    check("an unknown type goes to neither", clients_have_all());

    // After a reconnect: the same note logged again, once; the known ones still not.
    check("the driver connects again", connect_standin());
    note(0x91, 0x61); note(0x91, 0x61);
    check("the same note is logged again, once", lines == lines0 + 1 && strstr(line, "0x61 ("));
    note(0x90, 0x5C); note(0x90, 0x60);
    check("the known notes still aren't", lines == lines0 + 1);
    check("both clients still got every note report", clients_have_all());

    // The rate the box reports is the status's: the device follows the box's 96 kHz.
    box_answers = true; box_rate = 96000; g_sr = 48000.0; g_st.box_rate = 0; atomic_store(&g_hal_listed, false);
    pthread_mutex_lock(&g_mutex); rate_reconcile("Test"); pthread_mutex_unlock(&g_mutex);
    check("the box's rate is the status's", g_st.box_rate == 96000 && g_sr == 96000.0);
    box_rate = 0; g_sr = 48000.0;

    // The decks (engine/deck.inc.m): Note On (thru) or Off (USB) of 0x5C + the deck, and their names in the log.
    deck_write(3, false);
    check("a deck's command: Note Off (USB) of 0x5F for deck 4",
          last_cmd[0] == SL4_CMD_HIDI && last_cmd[5] == 0x03 && last_cmd[6] == 0x80 && last_cmd[7] == 0x5F && last_cmd[8] == 0);
    char list[64]; const uint8_t decks[4] = { 1, 0, 0, 1 };
    check("the decks in the log: \"deck 1 thru, deck 2 USB, deck 3 USB, deck 4 thru\"",
          !strcmp(deck_list(decks, list, sizeof list), "deck 1 thru, deck 2 USB, deck 3 USB, deck 4 thru"));
    uint8_t other[HID_REPORT_LEN] = { SL4_CMD_HIDI, 1, 0, 0, 0, 0x03, 0x90, 0x61, 0x00 };
    for (int d = 0; d < 4; d++) g_routing_known[d] = 0;
    deck_catch(other);
    check("a client's other note isn't caught as a deck's", !g_routing_known[0] && !g_routing_known[1] && !g_routing_known[2] && !g_routing_known[3]);
}
