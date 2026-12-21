// FF7RecompOnDevice's own program: loads the game's library this device built (signed with the
// player's certificate, in Application Support/FF7Recomp/build), if there is one, then the app
// itself (Frameworks/FF7RecompKit.dylib: SwiftUI, the engine, the on-device Builder) and runs it.
// FF7RecompKit links @rpath/libff7_guest.dylib: dyld takes the library already loaded, by its
// install name; with none it finds the stand-in in Frameworks (no game built yet).
#import <Foundation/Foundation.h>
#include <dlfcn.h>

static void note(NSString *s) {
  NSLog(@"[loader] %@", s);
  NSString *dir = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES)[0]
                      stringByAppendingPathComponent:@"FF7Recomp"];
  [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
  // the last starts are kept, not only this one: why a game didn't load is said once, at the
  // start after the build, and the player may open the app again before sharing the logs
  NSString *path = [dir stringByAppendingPathComponent:@"loader.log"];
  NSData *before = [NSData dataWithContentsOfFile:path];
  const NSUInteger keep = 12000;
  BOOL trim = before.length > keep;
  FILE *f = fopen(path.fileSystemRepresentation, trim ? "w" : "a");
  if (!f) return;
  if (trim) {
    NSData *tail = [before subdataWithRange:NSMakeRange(before.length - keep / 2, keep / 2)];
    fwrite(tail.bytes, 1, tail.length, f);
  }
  fprintf(f, "%s %s\n", NSDate.date.description.UTF8String, s.UTF8String);
  fclose(f);
}

int main(int argc, char *argv[]) {
  @autoreleasepool {
    NSString *support = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES)[0];
    NSString *guest = [support stringByAppendingPathComponent:@"FF7Recomp/build/libff7_guest.dylib"];
    // built for this app's engine (the kit's VERSION, written beside it by the Builder)
    NSString *built = [NSString stringWithContentsOfFile:[guest stringByAppendingString:@".version"]
                                                encoding:NSUTF8StringEncoding error:nil];
    NSString *want = [NSString stringWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"ondevice/VERSION" ofType:nil]
                                               encoding:NSUTF8StringEncoding error:nil];
    built = [built stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    want = [want stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([NSFileManager.defaultManager fileExistsAtPath:guest] && !(built.length && [built isEqualToString:want])) {
      note([NSString stringWithFormat:@"game: built for another version (%@, this app %@); not loaded", built, want]);
    } else if ([NSFileManager.defaultManager fileExistsAtPath:guest]) {
      // iOS's reason when it refuses the game, for Game setup (OnDeviceBuilder.refusal)
      NSString *reason = [guest stringByAppendingString:@".error"];
      if (dlopen(guest.fileSystemRepresentation, RTLD_NOW | RTLD_GLOBAL)) {
        [NSFileManager.defaultManager removeItemAtPath:reason error:nil];
        note(@"game: the library built on this device");
      } else {
        // a library that no longer loads (a new certificate, a new app version): set aside, so
        // the app starts and the Builder can make it again
        const char *e = dlerror();
        NSString *why = (e ? [NSString stringWithUTF8String:e] : nil) ?: @"no reason given";
        [why writeToFile:reason atomically:YES encoding:NSUTF8StringEncoding error:nil];
        note([NSString stringWithFormat:@"game: did not load (%@); set aside", why]);
        [NSFileManager.defaultManager removeItemAtPath:[guest stringByAppendingString:@".bad"] error:nil];
        [NSFileManager.defaultManager moveItemAtPath:guest toPath:[guest stringByAppendingString:@".bad"] error:nil];
      }
    } else {
      note(@"game: not built yet");
    }
    NSString *app = [NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"FF7RecompKit.dylib"];
    void *k = dlopen(app.fileSystemRepresentation, RTLD_NOW | RTLD_GLOBAL);
    if (!k) { note([NSString stringWithFormat:@"app: %s", dlerror()]); return 1; }
    int (*appMain)(int, char **) = (int (*)(int, char **))dlsym(k, "main");
    if (!appMain) { note(@"app: no main"); return 1; }
    return appMain(argc, argv);
  }
}
