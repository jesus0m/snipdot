import AppKit
import Security

/// Checks GitHub Releases for a newer version and installs it in place (download DMG → replace app → relaunch).
@MainActor
final class Updater {
    static let shared = Updater()

    private let repo = "jesus0m/snipdot"
    private var checking = false
    private var timer: Timer?

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let browser_download_url: URL
        }
        let tag_name: String
        let body: String?
        let html_url: URL
        let assets: [Asset]
    }

    /// Checks shortly after launch and then once a day, if enabled in Settings.
    func start() {
        timer?.invalidate()
        guard AppSettings.shared.checkUpdates else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { Task { await self.check(userInitiated: false) } }
        timer = Timer.scheduledTimer(withTimeInterval: 60 * 60 * 24, repeats: true) { _ in
            Task { @MainActor in await Updater.shared.check(userInitiated: false) }
        }
    }

    func check(userInitiated: Bool) async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        do {
            let release: Release
            do {
                release = try await latestFromAPI()
            } catch {
                // The API allows only 60 requests/hour per IP (shared IPs like VPNs hit it); the web page has no such limit.
                release = try await latestFromWeb()
            }
            let latest = release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))

            guard Self.isVersion(latest, newerThan: currentVersion) else {
                if userInitiated { showUpToDate() }
                return
            }
            let skipped = UserDefaults.standard.string(forKey: "skippedVersion")
            if !userInitiated && skipped == latest { return }
            offer(release, version: latest)
        } catch {
            if userInitiated {
                Toast.show(String(localized: "Could not check for updates"), symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    private func latestFromAPI() async throws -> Release {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Snipdot-Updater", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Release.self, from: data)
    }

    /// github.com/<repo>/releases/latest redirects to .../releases/tag/vX.Y.Z; the DMG name follows build.sh's convention.
    private func latestFromWeb() async throws -> Release {
        var request = URLRequest(url: URL(string: "https://github.com/\(repo)/releases/latest")!)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 20
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, let final = http.url,
              final.path.contains("/releases/tag/") else { throw URLError(.badServerResponse) }
        let tag = final.lastPathComponent
        let version = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        let dmg = URL(string: "https://github.com/\(repo)/releases/download/\(tag)/Snipdot-\(version).dmg")!
        return Release(tag_name: tag, body: nil, html_url: final,
                       assets: [Release.Asset(name: dmg.lastPathComponent, browser_download_url: dmg)])
    }

    /// Release notes are Markdown; NSAlert shows plain text.
    static func plainText(fromMarkdown md: String) -> String {
        md.components(separatedBy: "\n").map { line in
            var l = line.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
            while l.hasPrefix("#") { l.removeFirst() }
            if l.hasPrefix("- ") { l = "• " + l.dropFirst(2) }
            // [text](url) → text
            l = l.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
            return l.trimmingCharacters(in: .whitespaces)
        }.joined(separator: "\n")
    }

    static func isVersion(_ a: String, newerThan b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private func showUpToDate() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = String(localized: "Snipdot is up to date")
        alert.informativeText = String(localized: "You have the latest version (\(currentVersion)).")
        alert.runModal()
    }

    private func offer(_ release: Release, version: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = String(localized: "Snipdot \(version) is available")
        var info = String(localized: "You have version \(currentVersion).")
        if let notes = release.body?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
            info += "\n\n" + String(Self.plainText(fromMarkdown: notes).prefix(600))
        }
        alert.informativeText = info
        alert.addButton(withTitle: String(localized: "Install and Relaunch"))
        alert.addButton(withTitle: String(localized: "Later"))
        alert.addButton(withTitle: String(localized: "Skip This Version"))
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            if let dmg = release.assets.first(where: { $0.name.hasSuffix(".dmg") })?.browser_download_url {
                Task { await install(from: dmg, fallback: release.html_url) }
            } else {
                NSWorkspace.shared.open(release.html_url)
            }
        case .alertThirdButtonReturn:
            UserDefaults.standard.set(version, forKey: "skippedVersion")
        default:
            break
        }
    }

    private func install(from dmgURL: URL, fallback: URL) async {
        Toast.show(String(localized: "Downloading update…"), symbol: "arrow.down.circle.fill")
        let bundlePath = Bundle.main.bundlePath
        let parent = (bundlePath as NSString).deletingLastPathComponent
        do {
            let (downloaded, _) = try await URLSession.shared.download(from: dmgURL)
            let work = FileManager.default.temporaryDirectory.appendingPathComponent("SnipdotUpdate-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            let dmg = work.appendingPathComponent("update.dmg")
            try FileManager.default.moveItem(at: downloaded, to: dmg)
            let mount = work.appendingPathComponent("mnt")
            let staged = work.appendingPathComponent("Snipdot.app")

            try await Self.run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-mountpoint", mount.path])
            defer { Task { try? await Self.run("/usr/bin/hdiutil", ["detach", mount.path, "-force"]) } }
            try await Self.run("/usr/bin/ditto", [mount.appendingPathComponent("Snipdot.app").path, staged.path])
            try await Self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", staged.path])
            // Only accept an update signed by the same identity as the running app.
            try Self.verifySameSigner(staged)

            guard FileManager.default.isWritableFile(atPath: parent) else {
                NSWorkspace.shared.open(dmg)
                return
            }
            // Replace the bundle once this process has exited, then relaunch.
            let script = """
            while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done
            rm -rf "$1" && /usr/bin/ditto "$2" "$1" && /usr/bin/xattr -dr com.apple.quarantine "$1"
            /usr/bin/open "$1"
            rm -rf "$3"
            """
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/bin/sh")
            task.arguments = ["-c", script, "sh", bundlePath, staged.path, work.path]
            try task.run()
            NSApp.terminate(nil)
        } catch {
            Toast.show(String(localized: "The update failed. Opening the download page…"), symbol: "exclamationmark.triangle.fill")
            NSWorkspace.shared.open(fallback)
        }
    }

    /// Checks that `url` satisfies the running app's designated requirement (same bundle id and signing certificate).
    private static func verifySameSigner(_ url: URL) throws {
        func check(_ status: OSStatus) throws {
            guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        }
        var me: SecCode?
        try check(SecCodeCopySelf([], &me))
        var meStatic: SecStaticCode?
        try check(SecCodeCopyStaticCode(me!, [], &meStatic))
        var requirement: SecRequirement?
        try check(SecCodeCopyDesignatedRequirement(meStatic!, [], &requirement))
        var candidate: SecStaticCode?
        try check(SecStaticCodeCreateWithPath(url as CFURL, [], &candidate))
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        try check(SecStaticCodeCheckValidity(candidate!, flags, requirement))
    }

    private static func run(_ tool: String, _ args: [String]) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let task = Process()
            task.executableURL = URL(fileURLWithPath: tool)
            task.arguments = args
            task.standardOutput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            task.terminationHandler = { p in
                if p.terminationStatus == 0 { cont.resume() }
                else { cont.resume(throwing: NSError(domain: "Snipdot.Updater", code: Int(p.terminationStatus))) }
            }
            do { try task.run() } catch { cont.resume(throwing: error) }
        }
    }
}
