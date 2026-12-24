// test-api-core.m — SL4Api against the shared Api core test (tools/test-api-core.inc.m, which says what it covers), and
// SL4Api's own cases (make apicoretest). Needs no box and no driver. SL4Api asks the box 0x13 at connect, as Rane's.
#define API_SOURCE "SL4Api.m"
#define STATUS_FILL(st, on) ((st) = (RaneStatusPacket){ .connected = (uint32_t)(on) })
#define TEST_REPORT SL4_REPORT_HIDI, 0, 0, 0, 0, 3, 0x91, 0x5C, 0x40   /* a deck's note, as the box reports it */
static void box_cases(void);
#include "test-api-core.inc.m"

static void box_cases(void) {}
