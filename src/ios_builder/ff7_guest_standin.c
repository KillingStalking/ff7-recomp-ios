/* The stand-in for the game's library in FF7RecompOnDevice (Frameworks/libff7_guest.dylib), with
 * src/guest/ff7_guest_globals.c: the state the engine reads from the game, and empty tables. The
 * app runs on it until the game is built on the device; then the loader loads that library first
 * and the app binds to it instead (dyld matches it by its install name). */
#include <stdint.h>

const uint64_t recomp_dispatch_table[1] = {0};
const uint32_t recomp_dispatch_count = 0;
const uint64_t recomp_retn_table[1] = {0};
const uint32_t recomp_retn_count = 0;
const uint64_t ff7_fn_extents[1] = {0};
const uint32_t ff7_fn_extent_count = 0;
const uint64_t ff7_code_variants[1] = {0};
const uint32_t ff7_code_variant_count = 0;
const uint32_t ff7_live_dword_sites[1] = {0};
const uint32_t ff7_live_dword_site_count = 0;
