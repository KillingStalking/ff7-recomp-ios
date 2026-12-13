// The compiler and linker built into the app for building the game on the device
// (tools/build_ios_toolchain.sh): clang's cc1 and lld's Mach-O linker, called in-process
// (iOS starts no other programs). From LLVM's own source; no JIT: they only write files.
#pragma once
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Compiles one file: clang's cc1 with the arguments that follow "-cc1" (argv[0] is the first
/// of them). Several may run at once, each on its own thread with a large stack (64 MB).
/// Returns 0 when the object was written. Diagnostics go to stderr.
int ff7_tc_cc1(int argc, const char *const *argv);

/// Links with ld64.lld (argv[0] = "ld64.lld"). One at a time. Returns 0 on success; on failure
/// `err` holds lld's messages (truncated to errlen).
int ff7_tc_link(int argc, const char *const *argv, char *err, size_t errlen);

/// LLVM's version ("23.1.6").
const char *ff7_tc_version(void);

#ifdef __cplusplus
}
#endif
