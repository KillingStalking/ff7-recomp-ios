import Foundation

/// Download from Steam on the device (Game setup): the game files the signed-in Steam account owns
/// come straight from Steam (the Builder's SteamGameDownload) into `<root>/steam-download`, laid out
/// as Steam installs them, then move (not copy) into the game folder, so the 3.3 GB is never on the
/// device twice. A download that stopped goes on where it was: files already there with Steam's
/// size and SHA-1 are kept.
extension GameFiles {
    /// The depot files to fetch: ff7_en and data/, without the languages the game does not use.
    static func steamWants(_ path: String) -> Bool {
        guard SteamGameDownload.wanted(path) else { return false }
        let prefix = "ff7/workingdir/data/"
        let l = path.lowercased()
        if l.hasPrefix(prefix), let lang = languageFolder(String(l.dropFirst(prefix.count))) {
            return languages.contains(lang)
        }
        return true
    }

    /// Room for the download: what is still to come (about 3.3 GB in all), and a little over.
    @MainActor static func checkRoomForSteamDownload(staging: URL) throws {
        let need: Int64 = 3_400_000_000 - folderSize(staging)
        let home = URL(fileURLWithPath: NSHomeDirectory())
        guard let free = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage else { return }
        if free < need {
            throw ImportError(String(format: "The game files need about %.1f GB more space than this %@ has free (%.1f GB). Free some space, then download again.",
                                     Double(need) / 1e9, Device.name, Double(free) / 1e9))
        }
    }

    static func folderSize(_ url: URL) -> Int64 {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey]) else { return 0 }
        var n: Int64 = 0
        for case let f as URL in e {
            n += Int64((try? f.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize) ?? 0)
        }
        return n
    }

    /// After the download: moves ff7_en (as ff7_en.exe) and data/ into the game folder, fixes the
    /// dialog font as importFolder does, and removes the download folder. Blocking.
    func adoptSteamDownload(from staging: URL) throws {
        let fm = FileManager.default
        guard let srcExe = Self.child(of: staging, "ff7/resources/ff7_1.02/ff7_en"),
              let srcData = Self.child(of: staging, "ff7/workingdir/data") else {
            throw ImportError("Steam's download has no game program (ff7/resources/ff7_1.02/ff7_en). Download again.")
        }
        let sha = try Self.sha1(of: srcExe)
        guard sha == Self.exeSHA1 else {
            throw ImportError("Steam sent a game program (SHA-1 \(sha.prefix(12))…) that isn't the one FF7Recomp is made from. Steam may have updated the game; check for an FF7Recomp update.")
        }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if fm.fileExists(atPath: data.path) || (try? fm.destinationOfSymbolicLink(atPath: data.path)) != nil {
            try fm.removeItem(at: data)
        }
        try fm.moveItem(at: srcData, to: data)
        try? fm.removeItem(at: exe)
        try fm.moveItem(at: srcExe, to: exe)
        fixFontWidths()
        try? JSONSerialization.data(withJSONObject: ["release": "steam-2026", "steam_appid": SteamGameDownload.appID, "from": "steam"])
            .write(to: dir.appendingPathComponent("source.json"))
        try? fm.removeItem(at: staging)
    }

    /// A path under `base`, matching each name whatever its case (the device's disk tells case
    /// apart; Steam's depot names are not always lower case).
    static func child(of base: URL, _ rel: String) -> URL? {
        var url = base
        for part in rel.split(separator: "/") {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: url.path),
                  let name = names.first(where: { $0.lowercased() == part.lowercased() }) else { return nil }
            url.appendPathComponent(name)
        }
        return url
    }
}
