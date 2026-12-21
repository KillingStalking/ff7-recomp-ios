// The on-device Builder's steps for Swift (OnDeviceBuilder.swift): the lift (Python, in-process),
// compiling one lifted file (clang's cc1), linking the game's library (lld) and signing it with
// the player's certificate. Each call blocks: run them off the main thread. FF7RecompOnDevice only.
#pragma once
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Runs ondevice/lift.py: the Builder kit's lifter on `exe`, into `gen`. Python starts on the
/// first call and stays (it can't be restarted in one run of the app). stdout and stderr of the
/// lifter go to `log`. Returns 0 when the lift finished; otherwise `err` says why.
int ff7_ob_lift(const char *ondevice, const char *exe, const char *gen, const char *work,
                const char *log, char *err, size_t errlen);

/// Compiles one file with cc1 (`argv`: the arguments after "-cc1") on a thread of its own with
/// a 64 MB stack, and waits for it. Returns cc1's result (0: the object was written).
int ff7_ob_compile(int argc, const char *const *argv);

/// Links with ld64.lld (argv[0] = "ld64.lld"); 0 on success, else lld's messages in `err`.
int ff7_ob_link(int argc, const char *const *argv, char *err, size_t errlen);

/// Signs the Mach-O `in` into `out` with the .p12's identity, as `identifier`, with Apple's
/// certificates taken from this app's own signature. 0 on success, else `err` says why.
int ff7_ob_sign(const char *in, const char *out, const char *identifier, const void *p12, size_t p12len,
                const char *password, char *err, size_t errlen);

/// Checks a .p12 before keeping it: 0 when it opens with `password` and its certificate is the
/// one this app's own signature carries (SideStore's); 1 when it opens but is another
/// certificate; -1 when it can't be opened (`err` says why).
int ff7_ob_check_p12(const void *p12, size_t p12len, const char *password, char *err, size_t errlen);

/// Whether this app is signed so that iOS lets it load a library it built itself: 1 with
/// get-task-allow in its entitlements (a development certificate), 0 without (a distribution
/// one), -1 when its signature doesn't say.
int ff7_ob_signed_for_development(void);

/// Asks iOS: signs a copy of a small library the app carries with the .p12, puts it in `work`
/// and loads it, as the loader does with the game. 0: it loaded. 1: iOS refused it (`err` is
/// iOS's reason). -1: it couldn't be tried, or it failed for a reason that isn't its signature
/// or place (`err` says why): no verdict.
int ff7_ob_test_load(const char *work, const void *p12, size_t p12len, const char *password,
                     char *err, size_t errlen);

/// Memory iOS still lets this app use (os_proc_available_memory).
uint64_t ff7_ob_available_memory(void);

/// Whether the game's library loaded at start is a built game (not the stand-in).
int ff7_ob_game_built(void);

#ifdef __cplusplus
}
#endif
