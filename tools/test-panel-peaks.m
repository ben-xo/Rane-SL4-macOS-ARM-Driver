/*
 * test-panel-peaks.m — the SL 4's sl4panel against the shared stream test (tools/test-panel-peaks.inc.m, which says what
 * it covers; make paneltest).
 */
#define PANEL_SOURCE "sl4panel.m"
/* The input pairs, as sl4panel's stream prints them. */
static const char *const pair_names[] = { "1", "2", "3", "4", "AUX" };
#include "test-panel-peaks.inc.m"
