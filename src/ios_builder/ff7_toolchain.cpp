// See ff7_toolchain.h. Built by tools/build_ios_toolchain.sh against LLVM's source, together
// with clang/tools/driver/cc1_main.cpp, into build-ios-toolchain/<sdk>/libff7_toolchain.a.
#include "ff7_toolchain.h"
#include "lld/Common/Driver.h"
#include "llvm/ADT/ArrayRef.h"
#include "llvm/Config/llvm-config.h"
#include "llvm/Support/raw_ostream.h"
#include <cstring>
#include <mutex>
#include <string>
#include <vector>

int cc1_main(llvm::ArrayRef<const char *> Argv, const char *Argv0, void *MainAddr);

LLD_HAS_DRIVER(macho)

extern "C" int ff7_tc_cc1(int argc, const char *const *argv) {
  std::vector<const char *> a(argv, argv + argc);
  return cc1_main(a, "clang", (void *)&cc1_main);
}

extern "C" int ff7_tc_link(int argc, const char *const *argv, char *err, size_t errlen) {
  static std::mutex one;
  std::lock_guard<std::mutex> lock(one);
  std::vector<const char *> a(argv, argv + argc);
  std::string out, errs;
  llvm::raw_string_ostream o(out), e(errs);
  lld::Result r = lld::lldMain(a, o, e, {{lld::Darwin, &lld::macho::link}});
  e.flush();
  if (err && errlen) {
    size_t n = errs.size() < errlen - 1 ? errs.size() : errlen - 1;
    memcpy(err, errs.data(), n);
    err[n] = 0;
  }
  return r.retCode;
}

extern "C" const char *ff7_tc_version(void) { return LLVM_VERSION_STRING; }
