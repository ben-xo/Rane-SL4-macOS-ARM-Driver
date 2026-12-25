/* tools/facts.c — the SL 4's facts for the shell tools, from plugin/SL4Models.h (tools/facts.inc.c says which): make facts
   writes tools/facts.sh with it. */
#include "SL4Models.h"
#define FACTS_VID    SL4_VID
#define FACTS_MODELS "plugin/SL4Models.h"
#include "facts.inc.c"

int main(void) { return facts_print(stdout, kRaneModels, RANE_NMODELS, FACTS_VID, FACTS_MODELS); }
