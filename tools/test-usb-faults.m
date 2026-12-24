// test-usb-faults.m — the SL 4's driver against the shared fault test (tools/test-faults.inc.m, which says what it
// covers), and the SL 4's own cases (make faulttest). Needs no box, and opens none.
#define DRIVER_SOURCE  "SL4Device.m"
#define DRIVER(fn)     SL4_##fn
#define PROP_APP_DECKS kSL4PropAppDecks
#define PROP_IN_SAFETY kSL4PropInSafety
static void box_cases(void);
#include "test-faults.inc.m"

static void box_cases(void) {
    // The box table's row (engine/models.inc.m): its name, and no version is Rane's bootstrap (its 1.02 is a firmware).
    check(!strcmp(svc_name((io_service_t)1), "Rane SL 4") && !version_is_loader(1, 2, 0x4d46f2ac) && !version_is_loader(1, 2, 0) && !version_is_loader(0, 0, 0),
          "the SL 4's row: its name; no version is a bootstrap (its 1.02 is a firmware)", "");
}
