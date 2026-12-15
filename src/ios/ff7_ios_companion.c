#include "ff7_ios_companion.h"

#if defined(FF7_BUNDLE_GAME) && FF7_BUNDLE_GAME
extern int ff7_companion_json(char *out, int cap);   /* companion.cpp, in the core */
extern void ff7_companion_command(int cmd);
extern void ff7_bm_tap(int kind, int a, int b);     /* battle_menu.cpp, in the core */
extern void ff7_set_screen_filter(int filter);      /* companion.cpp, in the core */
extern void ff7_set_sharpen(int level) __attribute__((weak));               /* companion.cpp */
extern int ff7_areamap_geometry(char *out, int cap) __attribute__((weak));  /* areamap.cpp */

int ff7_ios_companion_json(char *out, int cap) { return ff7_companion_json(out, cap); }
void ff7_ios_companion_command(int cmd) { ff7_companion_command(cmd); }
void ff7_ios_battle_tap(int kind, int a, int b) { ff7_bm_tap(kind, a, b); }
void ff7_ios_set_screen_filter(int filter) { ff7_set_screen_filter(filter); }
void ff7_ios_set_sharpen(int level) { if (ff7_set_sharpen) ff7_set_sharpen(level); }
int ff7_ios_areamap_geometry(char *out, int cap) { return ff7_areamap_geometry ? ff7_areamap_geometry(out, cap) : 0; }
#else
/* The launcher alone (FF7Recomp target): no game, no state. */
int ff7_ios_companion_json(char *out, int cap) {
  if (out && cap > 0) out[0] = '\0';
  return 0;
}
void ff7_ios_companion_command(int cmd) { (void)cmd; }
void ff7_ios_battle_tap(int kind, int a, int b) { (void)kind; (void)a; (void)b; }
void ff7_ios_set_screen_filter(int filter) { (void)filter; }
void ff7_ios_set_sharpen(int level) { (void)level; }
int ff7_ios_areamap_geometry(char *out, int cap) { if (out && cap > 0) out[0] = '\0'; return 0; }
#endif
