import CryptoKit
import Foundation
import Security
import UIKit

/// Builds the game on the device (FF7RecompOnDevice): the same steps as FF7Recomp Builder on a
/// Mac (mac/builder/build_ipa.py), with the compiler, linker and Python built into the app
/// (ff7_builder.h):
///   0. test     signs a tiny library with the certificate and loads it: if iOS refuses that, it
///               would refuse the game too, and the build stops here instead of after 6 minutes
///   1. lift     the player's ff7_en into C (the kit's lifter, ~1 min)
///   2. compile  the C, the big files first, 1 to 3 at once as memory allows (~5 min)
///   3. link     the game's library against this app (FF7RecompKit.dylib)
///   4. sign     with the player's certificate (the .p12 SideStore signs with), so iOS loads it
///   5. install  in Application Support/FF7Recomp/build; the loader loads it at the next start
/// Everything goes in `<root>/build`. A build that stopped goes on where it was: each compiled
/// file is kept (for the same kit and game program; anything else builds from the start). The lifted C is
/// deleted as soon as it is compiled.
@MainActor
final class OnDeviceBuilder: ObservableObject {
    enum State: Equatable {
        case idle
        case running(String, Double)       // the step, 0...1 overall
        case built                         // installed: close and reopen to play
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var hasCertificate = false
    @Published var certificateError: String?
    /// What Test Certificate found: whether iOS loads what the kept certificate signs, and a line
    /// for the screen. Nil until it's tapped.
    @Published private(set) var certificateTest: (ok: Bool, text: String)?
    /// The last lines of the build log, for the screen.
    @Published private(set) var recent: [String] = []

    let paths: AppPaths
    private let fm = FileManager.default
    private var cancelled = false
    private let certificates = CertificateStore()

    /// The app has the on-device Builder (its ondevice folder).
    nonisolated static var available: Bool { ondevice != nil }
    nonisolated static var ondevice: URL? { Bundle.main.url(forResource: "ondevice", withExtension: nil) }
    /// The game's library this app runs is a built game (not the stand-in).
    nonisolated static var gameLoaded: Bool { ff7_ob_game_built() != 0 }

    /// FF7Recomp is signed with a distribution certificate: iOS won't let it load a game it built
    /// (only an app signed for development may load a library from its own folder). False when
    /// it's a development one, or the signature doesn't say.
    nonisolated static var signedForDistribution: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-FF7DistributionCert") { return true }
        #endif
        return ff7_ob_signed_for_development() == 0
    }
    /// Which certificate the app is signed with, for the logs.
    nonisolated static var signedFor: String {
        switch ff7_ob_signed_for_development() {
        case 1: return "development"
        case 0: return "distribution (no get-task-allow)"
        default: return "unknown"
        }
    }

    var work: URL { paths.root.appendingPathComponent("build", isDirectory: true) }
    var library: URL { work.appendingPathComponent("libff7_guest.dylib") }
    private var gen: URL { work.appendingPathComponent("gen", isDirectory: true) }
    private var obj: URL { work.appendingPathComponent("obj", isDirectory: true) }
    private var logURL: URL { work.appendingPathComponent("build.log") }

    init(paths: AppPaths = .standard) {
        self.paths = paths
        hasCertificate = certificates.load() != nil
        if Self.libraryInstalled(work: work), !Self.gameLoaded { state = .built }
        // iOS pauses the build while FF7Recomp is in the background: noted in the build log
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.running == true { self?.note("app in the background: the build pauses") } }
        }
        nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.running == true { self?.note("app in front again") } }
        }
    }

    /// A library for this app's engine is installed (the loader loads it at the next start).
    nonisolated static func libraryInstalled(work: URL) -> Bool {
        guard let od = ondevice,
              let want = try? String(contentsOf: od.appendingPathComponent("VERSION"), encoding: .utf8),
              let got = try? String(contentsOf: work.appendingPathComponent("libff7_guest.dylib.version"), encoding: .utf8)
        else { return false }
        return FileManager.default.fileExists(atPath: work.appendingPathComponent("libff7_guest.dylib").path)
            && want.trimmingCharacters(in: .whitespacesAndNewlines) == got.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var running: Bool { if case .running = state { return true } else { return false } }

    /// A game was built here for another version of FF7Recomp (or no longer loads): after an
    /// update whose engine changed, the game is built again.
    var needsRebuild: Bool {
        let fm = FileManager.default
        let lib = library.path
        return !Self.gameLoaded && !Self.libraryInstalled(work: work)
            && (fm.fileExists(atPath: lib) || fm.fileExists(atPath: lib + ".bad"))
    }

    /// Why iOS refused the game built here for this version of FF7Recomp, when it did: the loader
    /// tried it at this start or an earlier one, and set it aside. Building it again with the
    /// same certificate ends the same way.
    var refusal: String? {
        guard !Self.gameLoaded, let od = Self.ondevice else { return nil }
        let lib = library.path
        func text(_ path: String) -> String? {
            (try? String(contentsOfFile: path, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard FileManager.default.fileExists(atPath: lib + ".bad"), !FileManager.default.fileExists(atPath: lib),
              let built = text(lib + ".version"), built == text(od.appendingPathComponent("VERSION").path)
        else { return nil }
        return LogBundle.scrub(text(lib + ".error") ?? "No reason given.")
    }

    /// A line in the build log (the steps write their own; this is for how a build ended).
    private func note(_ text: String) {
        let line = Data("\(Date()) \(text)\n".utf8)
        if let h = try? FileHandle(forWritingTo: logURL) {
            h.seekToEndOfFile()
            h.write(line)
            try? h.close()
        } else {
            try? line.write(to: logURL)
        }
    }

    // MARK: the certificate

    /// Keeps the player's .p12 and its password in the Keychain, if it is the certificate this
    /// app was installed with.
    func importCertificate(_ url: URL, password: String) {
        certificateError = nil
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            certificateError = "That file can't be read."
            return
        }
        var err = [CChar](repeating: 0, count: 512)
        let r = data.withUnsafeBytes { ff7_ob_check_p12($0.baseAddress, data.count, password, &err, err.count) }
        switch r {
        case 0:
            if certificates.save(p12: data, password: password) {
                hasCertificate = true
                certificateTest = nil
            } else {
                certificateError = "The \(Device.name)'s Keychain didn't keep the certificate. Try again."
            }
        case 1:
            certificateError = "This certificate isn't the one FF7Recomp was installed with. Use the certificate your app store installed FF7Recomp with, or reinstall FF7Recomp with this one."
        default:
            certificateError = String(cString: err)
        }
    }

    func forgetCertificate() {
        certificates.clear()
        hasCertificate = false
        certificateTest = nil
    }

    /// The build's first step on its own (ff7_ob_test_load), so a certificate can be checked
    /// without building: also with a game already built, before an update that needs a build.
    func testCertificate() {
        guard !running, let cert = certificates.load() else { return }
        try? fm.createDirectory(at: work, withIntermediateDirectories: true)
        var why = [CChar](repeating: 0, count: 4096)
        let verdict = cert.p12.withUnsafeBytes {
            ff7_ob_test_load(work.path, $0.baseAddress, cert.p12.count, cert.password, &why, why.count)
        }
        let reason = LogBundle.scrub(String(cString: why))
        switch verdict {
        case 0: certificateTest = (true, "It works: iOS loads what this certificate signs.")
        case 1: certificateTest = (false, "iOS refuses what this certificate signs, so a game built here wouldn't start. iOS says: \(reason)")
        default: certificateTest = (false, "The test couldn't tell: \(reason)")
        }
        note("certificate test: signed for \(Self.signedFor), result \(verdict) \(reason)")
        LogBundle.refreshFolder(paths: paths)
    }

    // MARK: building

    func cancel() { cancelled = true }

    func build(exe: URL) {
        guard !running, let od = Self.ondevice else { return }
        guard let cert = certificates.load() else {
            state = .failed("Add your signing certificate first.")
            return
        }
        cancelled = false
        recent = []
        state = .running("Getting ready…", 0)
        UIApplication.shared.isIdleTimerDisabled = true
        let job = BuildJob(ondevice: od, exe: exe, work: work, p12: cert.p12, password: cert.password,
                           kitDylib: Bundle.main.privateFrameworksURL!.appendingPathComponent("FF7RecompKit.dylib"),
                           deviceName: Device.name)
        Task.detached(priority: .userInitiated) { [weak self] in
            let result: Result<Void, Error>
            do {
                try job.run(progress: { step, fraction in
                    Task { @MainActor in self?.state = .running(step, fraction) }
                }, line: { text in
                    Task { @MainActor in
                        guard let self else { return }
                        self.recent.append(text)
                        if self.recent.count > 12 { self.recent.removeFirst(self.recent.count - 12) }
                    }
                }, cancelled: { await MainActor.run { self?.cancelled ?? true } })
                result = .success(())
            } catch {
                result = .failure(error)
            }
            await MainActor.run {
                guard let self else { return }
                UIApplication.shared.isIdleTimerDisabled = false
                switch result {
                case .success: self.state = .built
                case .failure(let e as BuildJob.Failure): self.state = .failed(e.message)
                case .failure(is CancellationError): self.state = .failed("Stopped. Build again to go on where it was.")
                case .failure(let e): self.state = .failed(e.localizedDescription)
                }
                if case .failed(let why) = self.state { self.note("== stopped: \(why)") }
                LogBundle.refreshFolder(paths: self.paths)     // Files › FF7Recomp › Logs has this build
            }
        }
    }
}

/// One build, off the main actor.
private struct BuildJob: Sendable {
    struct Failure: Error { let message: String }

    let ondevice: URL, exe: URL, work: URL
    let p12: Data, password: String
    let kitDylib: URL
    let deviceName: String

    var gen: URL { work.appendingPathComponent("gen", isDirectory: true) }
    var obj: URL { work.appendingPathComponent("obj", isDirectory: true) }
    var kit: URL { ondevice.appendingPathComponent("kit", isDirectory: true) }

    func run(progress: @escaping @Sendable (String, Double) -> Void, line: @escaping @Sendable (String) -> Void,
             cancelled: @escaping @Sendable () async -> Bool) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        var noBackup = URLResourceValues()
        noBackup.isExcludedFromBackup = true
        var w = work
        try? w.setResourceValues(noBackup)
        let logURL = work.appendingPathComponent("build.log")
        let log: (String) -> Void = { text in
            line(text)
            let stamped = "\(Date()) \(text)\n"
            if let h = try? FileHandle(forWritingTo: logURL) {
                h.seekToEndOfFile()
                h.write(Data(stamped.utf8))
                try? h.close()
            } else {
                try? Data(stamped.utf8).write(to: logURL)
            }
        }
        let started = Date()
        let version = try read(ondevice.appendingPathComponent("VERSION"))
        let liftVersion = try read(ondevice.appendingPathComponent("LIFT_VERSION"))
        let cc1 = try read(ondevice.appendingPathComponent("cc1.args")).split(separator: "\n").map(String.init)
        let cc1Globals = try read(ondevice.appendingPathComponent("cc1-globals.args")).split(separator: "\n").map(String.init)
        let exeSHA = try GameFiles.sha1(of: exe)
        log("== build: kit \(version), lift \(liftVersion), LLVM \(String(cString: ff7_tc_version())), \(ProcessInfo.processInfo.activeProcessorCount) cores, \(ff7_ob_available_memory() / 1_048_576) MB free")

        // 0. would iOS load what this certificate signs, from this folder?
        progress("Checking your certificate…", 0)
        log("signed for: \(OnDeviceBuilder.signedFor)")
        var why = [CChar](repeating: 0, count: 4096)
        let verdict = p12.withUnsafeBytes { ff7_ob_test_load(work.path, $0.baseAddress, p12.count, password, &why, why.count) }
        switch verdict {
        case 0: log("load test: iOS loads what this certificate signs")
        case 1:
            log("load test: iOS refused it: \(String(cString: why))")
            throw Failure(message: OnDeviceBuilder.signedForDistribution
                ? "iOS won't load a game built on this \(deviceName), because FF7Recomp is signed with a distribution certificate. See above for how to play."
                : "iOS won't load what this certificate signs, so the game wouldn't start. Remove the certificate and add the one your app store installed FF7Recomp with. iOS says: \(LogBundle.scrub(String(cString: why)))")
        default: log("load test: no verdict (\(String(cString: why))); building anyway")
        }

        // 1. the lift, unless this kit already lifted this exe and the files are compiled or here
        let liftStamp = "\(liftVersion) \(exeSHA)"
        // what the objects in obj/ were compiled with: the kit (its headers and flags), the lift,
        // the game program and cc1's arguments. Written when compiling starts, so a stopped build
        // resumes only with the same; anything else compiles (and so lifts) again.
        let compileStamp = "\(version) \(liftStamp) " + SHA256.hash(data: Data(cc1.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
        let compileStampURL = work.appendingPathComponent("compile.stamp")
        if let old = try? read(compileStampURL), old != compileStamp {
            log("compiled with another kit or settings: starting again")
            try? fm.removeItem(at: obj)
            try? fm.removeItem(at: work.appendingPathComponent("lift.stamp"))
            try? fm.removeItem(at: compileStampURL)
        }
        let sourcesFile = work.appendingPathComponent("sources.txt")
        var sources = (try? read(sourcesFile))?.split(separator: "\n").map(String.init) ?? []
        let lifted = (try? read(work.appendingPathComponent("lift.stamp"))) == liftStamp && !sources.isEmpty
            && sources.allSatisfy { fm.fileExists(atPath: obj.appendingPathComponent($0 + ".o").path)
                                    || fm.fileExists(atPath: gen.appendingPathComponent($0).path) }
        if !lifted {
            progress("Turning the game program into C…", 0.01)
            try? fm.removeItem(at: obj)
            try? fm.removeItem(at: work.appendingPathComponent("lift.stamp"))
            let t0 = Date()
            var err = [CChar](repeating: 0, count: 1024)
            let rc = ff7_ob_lift(ondevice.path, exe.path, gen.path, work.path, logURL.path, &err, err.count)
            guard rc == 0 else {
                throw Failure(message: "The lift stopped: \(String(cString: err)). FF7Recomp can only lift once each time it starts: close it and open it again to retry.")
            }
            let files = try fm.contentsOfDirectory(at: gen, includingPropertiesForKeys: [.fileSizeKey])
                .filter { $0.lastPathComponent.hasPrefix("recomp_") && $0.pathExtension == "c" }
                .map { ($0.lastPathComponent, (try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
                .sorted { $0.1 > $1.1 }            // the big ones first
            guard !files.isEmpty else { throw Failure(message: "The lift wrote no C files.") }
            sources = files.map(\.0)
            try (sources.joined(separator: "\n") + "\n").write(to: sourcesFile, atomically: true, encoding: .utf8)
            try liftStamp.write(to: work.appendingPathComponent("lift.stamp"), atomically: true, encoding: .utf8)
            log("lift: \(sources.count) files in \(Int(Date().timeIntervalSince(t0))) s")
        } else {
            log("lift: already done (same kit, same game program)")
        }
        if await_(cancelled) { throw CancellationError() }

        // 2. compile; clang's own messages (and LLVM's, if it gives up) go to compile.err
        try fm.createDirectory(at: obj, withIntermediateDirectories: true)
        try compileStamp.write(to: compileStampURL, atomically: true, encoding: .utf8)
        freopen(work.appendingPathComponent("compile.err").path, "a", stderr)
        setvbuf(stderr, nil, _IONBF, 0)
        let todo = sources.filter { !fm.fileExists(atPath: obj.appendingPathComponent($0 + ".o").path) }
        let res = ondevice.appendingPathComponent("clang").path
        func args(_ template: [String], src: URL, out: URL) -> [String] {
            template.map {
                $0.replacingOccurrences(of: "@RES@", with: res)
                    .replacingOccurrences(of: "@KIT@", with: kit.path)
                    .replacingOccurrences(of: "@GEN@", with: gen.path)
                    .replacingOccurrences(of: "@SRC@", with: src.path)
                    .replacingOccurrences(of: "@OUT@", with: out.path)
                    .replacingOccurrences(of: "@NAME@", with: src.lastPathComponent)
            }
        }
        let total = sources.count
        let lock = NSLock()
        var next = 0, done = total - todo.count, failure: String?
        let t0 = Date()
        let free = ff7_ob_available_memory()
        let workers = max(1, min(3, Int(free / 1_700_000_000)))
        log("compile: \(todo.count) of \(total) files, \(workers) at a time")
        progress("Compiling the game…", 0.15 + 0.8 * Double(done) / Double(total))
        let group = DispatchGroup()
        for w in 0..<workers {
            group.enter()
            Thread.detachNewThread {
                defer { group.leave() }
                // a few seconds apart: cc1 starting on several threads at the same moment is
                // suspected of a hang once (2026-12-12)
                if w > 0 { Thread.sleep(forTimeInterval: 3 * Double(w)) }
                while true {
                    lock.lock()
                    guard failure == nil, next < todo.count else { lock.unlock(); return }
                    let name = todo[next]
                    next += 1
                    lock.unlock()
                    let src = gen.appendingPathComponent(name)
                    let out = obj.appendingPathComponent(name + ".o")
                    let part = obj.appendingPathComponent(name + ".o.part")
                    let a = args(cc1, src: src, out: part)
                    let started = Date()
                    let rc = withCStrings(a) { ff7_ob_compile(Int32(a.count), $0) }
                    lock.lock()
                    if rc == 0, (try? fm.moveItem(at: part, to: out)) != nil {
                        try? fm.removeItem(at: src)          // compiled: the lifted C is not needed again
                        done += 1
                        let d = done
                        lock.unlock()
                        log("compiled \(name) in \(Int(Date().timeIntervalSince(started))) s (\(d)/\(total)), \(ff7_ob_available_memory() / 1_048_576) MB free")
                        progress("Compiling the game… \(d) of \(total)", 0.15 + 0.8 * Double(d) / Double(total))
                    } else {
                        failure = failure ?? "\(name) did not compile (\(rc))"
                        lock.unlock()
                    }
                    if FileManager.default.fileExists(atPath: work.appendingPathComponent("cancel").path) { return }
                }
            }
        }
        // cancelling: the workers finish the file they are on
        let cancelFlag = work.appendingPathComponent("cancel")
        try? fm.removeItem(at: cancelFlag)
        // a stall (no file finished for 6 minutes; the biggest takes about 1): said on screen,
        // since a stuck cc1 can't be stopped from here; reopening the app goes on where it was
        var lastDone = done, lastChange = Date(), warned = false
        while group.wait(timeout: .now() + 0.5) == .timedOut {
            if await_(cancelled) { fm.createFile(atPath: cancelFlag.path, contents: nil) }
            lock.lock(); let d = done; lock.unlock()
            if d != lastDone { lastDone = d; lastChange = Date(); warned = false }
            if !warned, Date().timeIntervalSince(lastChange) > 360 {
                warned = true
                log("== no file finished in 6 minutes (\(d)/\(total))")
                progress("The build seems stuck. Close FF7Recomp and open it again: the build goes on where it stopped.",
                         0.15 + 0.8 * Double(d) / Double(total))
            }
        }
        let wasCancelled = fm.fileExists(atPath: cancelFlag.path)
        try? fm.removeItem(at: cancelFlag)
        if let failure { throw Failure(message: "Compiling stopped: \(failure). See the build log.") }
        if wasCancelled { throw CancellationError() }
        log("compile: done in \(Int(Date().timeIntervalSince(t0))) s")
        let globals = obj.appendingPathComponent("zz_ff7_guest_globals.o")
        if !fm.fileExists(atPath: globals.path) {
            let a = args(cc1Globals, src: kit.appendingPathComponent("guest/ff7_guest_globals.c"), out: globals)
            guard withCStrings(a, { ff7_ob_compile(Int32(a.count), $0) }) == 0 else {
                throw Failure(message: "The game's state (ff7_guest_globals.c) did not compile.")
            }
        }
        try? fm.removeItem(at: gen)

        // 3. link, as build_ipa.py link_guest(), against this app instead of looking it up at load
        progress("Linking the game…", 0.96)
        let objects = (sources.map { obj.appendingPathComponent($0 + ".o").path } + [globals.path])
        let list = work.appendingPathComponent("guest.list")
        try (objects.joined(separator: "\n") + "\n").write(to: list, atomically: true, encoding: .utf8)
        let unsigned = work.appendingPathComponent("libff7_guest.unsigned.dylib")
        try? fm.removeItem(at: unsigned)
        var link = ["ld64.lld", "-arch", "arm64", "-platform_version", "ios", "17.0", "17.0", "-dylib",
                    "-install_name", "@rpath/libff7_guest.dylib", "-filelist", list.path,
                    kit.appendingPathComponent("guest/libSystem.tbd").path, kitDylib.path,
                    "-rpath", "@executable_path/Frameworks", "-adhoc_codesign", "-o", unsigned.path]
        for s in try read(kit.appendingPathComponent("guest/exports.txt")).split(whereSeparator: \.isWhitespace) {
            link += ["-u", String(s)]
        }
        var err = [CChar](repeating: 0, count: 4096)
        let lrc = withCStrings(link) { ff7_ob_link(Int32(link.count), $0, &err, err.count) }
        guard lrc == 0 else { throw Failure(message: "Linking failed: \(String(cString: err))") }
        log("link: \((try? fm.attributesOfItem(atPath: unsigned.path)[.size] as? Int) ?? 0) bytes")

        // 4. sign, 5. install
        progress("Signing the game…", 0.98)
        let signed = work.appendingPathComponent("libff7_guest.signed.dylib")
        try? fm.removeItem(at: signed)
        let src = p12
        let src_rc = src.withUnsafeBytes {
            ff7_ob_sign(unsigned.path, signed.path, "com.ff7recomp.guest", $0.baseAddress, src.count, password, &err, err.count)
        }
        guard src_rc == 0 else { throw Failure(message: "Signing failed: \(String(cString: err))") }
        try? fm.removeItem(at: unsigned)
        let lib = work.appendingPathComponent("libff7_guest.dylib")
        try? fm.removeItem(at: lib)
        try? fm.removeItem(at: work.appendingPathComponent("libff7_guest.dylib.bad"))
        try? fm.removeItem(at: work.appendingPathComponent("libff7_guest.dylib.error"))
        try fm.moveItem(at: signed, to: lib)
        try version.write(to: work.appendingPathComponent("libff7_guest.dylib.version"), atomically: true, encoding: .utf8)
        progress("Built", 1)
        log("== built in \(Int(Date().timeIntervalSince(started)) / 60) min \(Int(Date().timeIntervalSince(started)) % 60) s")
    }

    private func read(_ url: URL) throws -> String {
        do { return try String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines) }
        catch { throw Failure(message: "\(url.lastPathComponent) is missing from the app.") }
    }

    /// Waits for an async check from synchronous code (the build runs on its own threads).
    private func await_(_ f: @escaping @Sendable () async -> Bool) -> Bool {
        let s = DispatchSemaphore(value: 0)
        let box = Box()
        Task { box.value = await f(); s.signal() }
        s.wait()
        return box.value
    }
    private final class Box: @unchecked Sendable { var value = false }
}

/// argv for a C call.
private func withCStrings<R>(_ args: [String], _ body: (UnsafePointer<UnsafePointer<CChar>?>) -> R) -> R {
    let c = args.map { strdup($0) }
    defer { c.forEach { free($0) } }
    let p = c.map { UnsafePointer<CChar>($0) }
    return p.withUnsafeBufferPointer { body($0.baseAddress!) }
}

/// The player's signing certificate (.p12) and its password, in the Keychain, this device only.
private struct CertificateStore {
    private let service = "FF7Recomp signing certificate"

    func load() -> (p12: Data, password: String)? {
        guard let p12 = item("p12"), let pw = item("password").flatMap({ String(data: $0, encoding: .utf8) }) else { return nil }
        return (p12, pw)
    }

    func save(p12: Data, password: String) -> Bool {
        clear()
        return add("p12", p12) && add("password", Data(password.utf8))
    }

    func clear() {
        for account in ["p12", "password"] {
            SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account] as CFDictionary)
        }
    }

    private func add(_ account: String, _ data: Data) -> Bool {
        SecItemAdd([kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
                    kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                    kSecValueData: data] as CFDictionary, nil) == errSecSuccess
    }

    private func item(_ account: String) -> Data? {
        var out: CFTypeRef?
        let q = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
                 kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne] as CFDictionary
        guard SecItemCopyMatching(q, &out) == errSecSuccess else { return nil }
        return out as? Data
    }
}
