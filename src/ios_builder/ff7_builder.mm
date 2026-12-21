// See ff7_builder.h.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <Python/Python.h>
#include <dlfcn.h>
#include <os/proc.h>
#include <pthread.h>
#include <string.h>
#include <string>
#include <vector>
#include "ff7_builder.h"
#include "ff7_signer.h"
#include "ff7_toolchain.h"

extern "C" const uint32_t recomp_dispatch_count;   // the game's library (or the stand-in: 0)

static void put(char *dst, size_t n, const std::string &s) {
  if (!dst || !n) return;
  size_t k = s.size() < n - 1 ? s.size() : n - 1;
  memcpy(dst, s.data(), k);
  dst[k] = 0;
}

// ---------------------------------------------------------------- threads with big stacks

struct Job { void *(*fn)(void *); void *arg; };
static void runWithStack(size_t bytes, void *(*fn)(void *), void *arg) {
  pthread_attr_t at;
  pthread_attr_init(&at);
  pthread_attr_setstacksize(&at, bytes);
  pthread_t th;
  pthread_create(&th, &at, fn, arg);
  pthread_attr_destroy(&at);
  pthread_join(th, nullptr);
}

// ---------------------------------------------------------------- the lift (Python)

static bool gPyStarted = false;
static std::string gPyError;

struct LiftJob { std::string script, ondevice, exe, gen, work, log; int rc = -1; std::string err; };

static void *liftThread(void *p) {
  LiftJob *j = (LiftJob *)p;
  if (!gPyStarted) {
    PyPreConfig pre;
    PyPreConfig_InitIsolatedConfig(&pre);
    pre.utf8_mode = 1;
    PyStatus st = Py_PreInitialize(&pre);
    PyConfig cfg;
    if (!PyStatus_Exception(st)) {
      PyConfig_InitIsolatedConfig(&cfg);
      cfg.buffered_stdio = 0;
      cfg.write_bytecode = 0;
      cfg.install_signal_handlers = 0;
      std::string home = j->ondevice + "/python";
      PyConfig_SetBytesString(&cfg, &cfg.home, home.c_str());
      st = PyConfig_Read(&cfg);
      if (!PyStatus_Exception(st)) st = Py_InitializeFromConfig(&cfg);
      PyConfig_Clear(&cfg);
    }
    if (PyStatus_Exception(st)) {
      gPyError = std::string("Python didn't start: ") + (st.err_msg ? st.err_msg : "?");
      j->err = gPyError;
      return nullptr;
    }
    gPyStarted = true;
    PyEval_SaveThread();       // the GIL is taken per lift below
  }
  PyGILState_STATE g = PyGILState_Ensure();
  PyObject *main = PyImport_AddModule("__main__");
  PyObject *globals = PyModule_GetDict(main);
  PyObject *args = Py_BuildValue("[sssss]", j->ondevice.c_str(), j->exe.c_str(), j->gen.c_str(),
                                 j->work.c_str(), j->log.c_str());
  PyDict_SetItemString(globals, "FF7_ARGS", args);
  Py_DECREF(args);
  std::string code = "import runpy, sys\n"
                     "sys.argv = [" + std::string("FF7_SCRIPT") + "] + FF7_ARGS\n"
                     "try:\n"
                     "    runpy.run_path(FF7_SCRIPT, run_name='__main__')\n"
                     "    FF7_RC = 0\n"
                     "except SystemExit as e:\n"
                     "    FF7_RC = e.code if isinstance(e.code, int) else (0 if e.code is None else 1)\n"
                     "except BaseException as e:\n"
                     "    FF7_RC = 1\n"
                     "    FF7_ERR = repr(e)\n";
  PyObject *script = PyUnicode_FromString(j->script.c_str());
  PyDict_SetItemString(globals, "FF7_SCRIPT", script);
  Py_DECREF(script);
  PyDict_DelItemString(globals, "FF7_ERR");
  PyErr_Clear();
  if (PyRun_SimpleString(code.c_str()) != 0) {
    j->err = "the lift could not start";
  } else {
    PyObject *rc = PyDict_GetItemString(globals, "FF7_RC");
    j->rc = rc ? (int)PyLong_AsLong(rc) : 1;
    PyObject *e = PyDict_GetItemString(globals, "FF7_ERR");
    if (e) { const char *s = PyUnicode_AsUTF8(e); if (s) j->err = s; }
  }
  PyGILState_Release(g);
  return nullptr;
}

extern "C" int ff7_ob_lift(const char *ondevice, const char *exe, const char *gen, const char *work,
                           const char *log, char *err, size_t errlen) {
  LiftJob j;
  j.script = std::string(ondevice) + "/lift.py";
  j.ondevice = ondevice; j.exe = exe; j.gen = gen; j.work = work; j.log = log;
  runWithStack((size_t)256 << 20, liftThread, &j);   // the lifter recurses deeply
  if (j.rc != 0 && j.err.empty()) j.err = "the lifter stopped (code " + std::to_string(j.rc) + "); see the build log";
  put(err, errlen, j.err);
  return j.rc;
}

// ---------------------------------------------------------------- compile, link

struct CompileJob { std::vector<const char *> argv; int rc = 1; };
static void *compileThread(void *p) {
  CompileJob *j = (CompileJob *)p;
  j->rc = ff7_tc_cc1((int)j->argv.size(), j->argv.data());
  return nullptr;
}

extern "C" int ff7_ob_compile(int argc, const char *const *argv) {
  CompileJob j;
  j.argv.assign(argv, argv + argc);
  runWithStack((size_t)64 << 20, compileThread, &j);
  return j.rc;
}

extern "C" int ff7_ob_link(int argc, const char *const *argv, char *err, size_t errlen) {
  return ff7_tc_link(argc, argv, err, errlen);
}

// ---------------------------------------------------------------- signing

static bool ownCerts(std::vector<std::vector<uint8_t>> &certs, std::string &err) {
  std::string team, ident;
  return signer_read_signature(NSBundle.mainBundle.executablePath.fileSystemRepresentation, certs, team, ident, err);
}

extern "C" int ff7_ob_sign(const char *in, const char *out, const char *identifier, const void *p12, size_t p12len,
                           const char *password, char *err, size_t errlen) {
  std::vector<std::vector<uint8_t>> certs;
  std::string e, log;
  if (!ownCerts(certs, e)) { put(err, errlen, "this app's own signature: " + e); return 1; }
  NSData *data = [NSData dataWithBytes:p12 length:p12len];
  bool ok = signer_sign(in, out, identifier, data, @(password), certs, log, e);
  if (!ok) put(err, errlen, e);
  return ok ? 0 : 1;
}

extern "C" int ff7_ob_check_p12(const void *p12, size_t p12len, const char *password, char *err, size_t errlen) {
  NSData *data = [NSData dataWithBytes:p12 length:p12len];
  CFArrayRef items = nullptr;
  OSStatus st = SecPKCS12Import((__bridge CFDataRef)data, (__bridge CFDictionaryRef)@{(__bridge id)kSecImportExportPassphrase: @(password)}, &items);
  if (st == errSecAuthFailed) { put(err, errlen, "The password doesn't open this certificate."); return -1; }
  if (st != errSecSuccess || !items || CFArrayGetCount(items) == 0) {
    put(err, errlen, "This file isn't a certificate FF7Recomp can use (a .p12 with its private key).");
    if (items) CFRelease(items);
    return -1;
  }
  NSDictionary *first = (__bridge NSDictionary *)CFArrayGetValueAtIndex(items, 0);
  SecIdentityRef ident = (__bridge SecIdentityRef)first[(__bridge id)kSecImportItemIdentity];
  SecCertificateRef cert = nullptr;
  int result = -1;
  if (ident && SecIdentityCopyCertificate(ident, &cert) == errSecSuccess) {
    NSData *der = (__bridge_transfer NSData *)SecCertificateCopyData(cert);
    CFRelease(cert);
    std::vector<std::vector<uint8_t>> certs;
    std::string e;
    if (!ownCerts(certs, e)) { put(err, errlen, "this app's own signature: " + e); result = -1; }
    else {
      result = 1;
      for (auto &c : certs)
        if (c.size() == der.length && memcmp(c.data(), der.bytes, c.size()) == 0) result = 0;
    }
  } else {
    put(err, errlen, "This certificate has no private key.");
  }
  CFRelease(items);
  return result;
}

// ---------------------------------------------------------------- will iOS load it?

extern "C" int ff7_ob_signed_for_development(void) {
  static int answer = [] {
    NSDictionary *e = signer_read_entitlements(NSBundle.mainBundle.executablePath.fileSystemRepresentation);
    if (!e) return -1;
    id v = e[@"get-task-allow"];
    return [v isKindOfClass:NSNumber.class] && [v boolValue] ? 1 : 0;
  }();
  return answer;
}

extern "C" int ff7_ob_test_load(const char *work, const void *p12, size_t p12len, const char *password,
                                char *err, size_t errlen) {
  // one of Python's small modules: it needs only Python and libSystem, both loaded already
  NSString *src = [NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"_bisect.framework/_bisect"];
  // a new name each time: iOS remembers a file's signature, and dyld a library's path
  NSString *out = [@(work) stringByAppendingPathComponent:[NSString stringWithFormat:@"loadtest-%@.dylib", NSUUID.UUID.UUIDString]];
  if (ff7_ob_sign(src.fileSystemRepresentation, out.fileSystemRepresentation, "com.ff7recomp.loadtest",
                  p12, p12len, password, err, errlen) != 0) return -1;
  void *h = dlopen(out.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL);
  std::string why;
  if (!h) { const char *e = dlerror(); why = e ? e : "no reason given"; }
  if (h) dlclose(h);
  [NSFileManager.defaultManager removeItemAtPath:out error:nil];
  if (h) return 0;
  put(err, errlen, why);
  // not about the signature or the place: says nothing about the game's library
  for (const char *other : {"Symbol not found", "symbol not found", "Library not loaded", "incompatible"})
    if (why.find(other) != std::string::npos) return -1;
  return 1;
}

// ---------------------------------------------------------------- the device

extern "C" uint64_t ff7_ob_available_memory(void) { return os_proc_available_memory(); }

extern "C" int ff7_ob_game_built(void) { return recomp_dispatch_count > 0; }
