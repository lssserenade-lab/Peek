import SwiftUI
import CryptoKit

struct PeekUpdate: Decodable {
    let product, version, notes, mac, windows: String
    static let releases = "https://github.com/lssserenade-lab/Peek/releases"
    static let latest = "https://api.github.com/repos/lssserenade-lab/Peek/releases/latest"
    static let invalid = Problem("更新验证失败，已停止。请从发布页核对版本。")
    private struct Envelope: Decodable { let payload, signature: Data }
    private struct Release: Decodable { let tag_name: String; let draft, prerelease: Bool }

    static func components(_ value: String) throws -> [Int] {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { throw invalid }
        return try parts.map {
            guard $0.count <= 5, let n = Int($0), n >= 0, String(n) == $0 else { throw invalid }
            return n
        }
    }

    static func newer(_ data: Data, than current: String) throws -> String? {
        let release = try JSONDecoder().decode(Release.self, from: data)
        guard !release.draft, !release.prerelease, release.tag_name.first == "v" else { return nil }
        let name = String(release.tag_name.dropFirst())
        return try components(current).lexicographicallyPrecedes(components(name)) ? name : nil
    }

    static func verified(_ data: Data, key: String, current: String, expected: String? = nil) throws -> Self {
        guard data.count <= 8192, let der = Data(base64Encoded: key),
              let publicKey = try? P256.Signing.PublicKey(derRepresentation: der),
              let box = try? JSONDecoder().decode(Envelope.self, from: data),
              let signature = try? P256.Signing.ECDSASignature(derRepresentation: box.signature),
              publicKey.isValidSignature(signature, for: box.payload),
              let item = try? JSONDecoder().decode(Self.self, from: box.payload),
              item.product == "Peek-1", expected == nil || expected == item.version,
              try components(current).lexicographicallyPrecedes(components(item.version)),
              item.notes.utf8.count <= 600, item.mac.count == 64, item.mac.allSatisfy(\.isHexDigit)
        else { throw invalid }
        return item
    }

    static func fetch(_ address: String, limit: Int) async throws -> Data {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: URL(string: address)!, cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: limit > 262144 ? 120 : 15)
        request.setValue("Peek-Desktop", forHTTPHeaderField: "User-Agent")
        let (bytes, response) = try await session.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url?.scheme == "https",
              response.expectedContentLength <= limit else { throw URLError(.badServerResponse) }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw invalid }
            data.append(byte)
        }
        return data
    }

    func verifyImage(_ data: Data) throws {
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard hash == mac else { throw Self.invalid }
    }

    // The staging directory is private and on the target volume so the swap is atomic.
    func stage(_ data: Data, in directory: URL, key: String) throws -> URL {
        try verifyImage(data)
        let image = directory.appendingPathComponent("Peek.dmg")
        let mount = directory.appendingPathComponent("mount")
        let app = directory.appendingPathComponent("一眼.app")
        try data.write(to: image, options: .withoutOverwriting)
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: false)
        try Self.run("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-noautoopen",
                                        "-mountpoint", mount.path, image.path])
        // Never remove a directory containing a live mount.
        do {
            try Self.run("/usr/bin/ditto", [mount.appendingPathComponent("一眼.app").path, app.path])
        } catch {
            try? Self.run("/usr/bin/hdiutil", ["detach", mount.path])
            throw error
        }
        try Self.run("/usr/bin/hdiutil", ["detach", mount.path])
        try FileManager.default.removeItem(at: mount)
        try FileManager.default.removeItem(at: image)
        try Self.run("/usr/bin/codesign", ["--verify","--strict","--deep","--all-architectures",app.path])
        guard let bundle = Bundle(url: app), bundle.bundleIdentifier == "local.huaanwatch.etf588260",
              bundle.infoDictionary?["CFBundleShortVersionString"] as? String == version,
              bundle.infoDictionary?["PeekUpdatePublicKey"] as? String == key,
              bundle.executableURL?.lastPathComponent == "Yiyan",
              let minimum = bundle.infoDictionary?["LSMinimumSystemVersion"] as? String,
              minimum.compare(ProcessInfo.processInfo.operatingSystemVersionStringForPeek, options: .numeric) != .orderedDescending
        else { throw Self.invalid }
        return app
    }

    private static func run(_ path: String, _ arguments: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = arguments
        p.standardOutput = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw Problem("无法验证或打开更新包，请从发布页手动安装。") }
    }

    static func swap(_ installed: URL, _ staged: URL) throws {
        guard renamex_np(installed.path, staged.path, UInt32(RENAME_SWAP)) == 0 else {
            throw Problem("无法替换应用。请检查文件夹权限，或从发布页手动安装。")
        }
    }
}

private extension ProcessInfo {
    var operatingSystemVersionStringForPeek: String {
        let v = operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }
}

@MainActor final class UpdateController: ObservableObject {
    static let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.0"
    private let key = Bundle.main.infoDictionary?["PeekUpdatePublicKey"] as? String ?? ""
    private let defaults = UserDefaults.standard
    @Published var automatic = UserDefaults.standard.object(forKey: "updates.enabled") as? Bool ?? true {
        didSet {
            defaults.set(automatic, forKey: "updates.enabled")
            if automatic { checkIfDue() }
        }
    }
    @Published private(set) var available: PeekUpdate? { didSet { changed?() } }
    @Published private(set) var busy = false
    @Published private(set) var status = ""
    @Published private(set) var failed = false
    var changed: (() -> Void)?
    var canRestart: () -> Bool = { false }
    private var timer: Timer?

    func start() {
        if let data = defaults.data(forKey: "updates.available"),
           let update = try? PeekUpdate.verified(data, key: key, current: Self.current),
           update.version != defaults.string(forKey: "updates.skipped") { available = update }
        checkIfDue()
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIfDue() }
        }
    }

    func checkIfDue() {
        let elapsed = Date().timeIntervalSince1970 - defaults.double(forKey: "updates.checked")
        if automatic && (elapsed < 0 || elapsed >= 86400) { check(manual: false) }
    }

    func skip() {
        defaults.set(available?.version, forKey: "updates.skipped")
        available = nil
        status = "已忽略此版本。手动检查可再次查看。"
        failed = false
    }

    func check(manual: Bool = true) {
        guard !busy else { return }
        busy = true
        failed = false
        status = "正在检查更新…"
        Task {
            defer { busy = false }
            do {
                let latest = try await PeekUpdate.fetch(PeekUpdate.latest, limit: 262144)
                if let name = try PeekUpdate.newer(latest, than: Self.current) {
                    let data = try await PeekUpdate.fetch("\(PeekUpdate.releases)/download/v\(name)/Peek-Update.json", limit: 8192)
                    let item = try PeekUpdate.verified(data, key: key, current: Self.current, expected: name)
                    defaults.set(data, forKey: "updates.available")
                    if manual || item.version != defaults.string(forKey: "updates.skipped") {
                        available = item
                    } else { available = nil }
                    status = ""
                } else {
                    available = nil
                    defaults.removeObject(forKey: "updates.available")
                    status = manual ? "已是最新版本。" : ""
                }
                defaults.set(Date().timeIntervalSince1970, forKey: "updates.checked")
            } catch {
                failed = manual
                status = manual ? ((error as? Problem)?.text ?? "检查失败，请检查网络或访问发布页。") : ""
            }
        }
    }

    func install() {
        guard let update = available, !busy else { return }
        let installed = Bundle.main.bundleURL
        let parent = installed.deletingLastPathComponent()
        let directory = parent.appendingPathComponent(".peek-update-" + UUID().uuidString)
        let fm = FileManager.default
        guard installed.pathExtension == "app", !installed.path.contains("/AppTranslocation/"),
              !installed.path.hasPrefix("/Volumes/"), fm.isWritableFile(atPath: parent.path) else {
            failed = true
            status = "请将一眼移至可写的「应用程序」文件夹后重试。"
            return
        }
        busy = true
        failed = false
        status = "正在下载，验证后将自动重启…"
        Task {
            defer { busy = false }
            var cleanup = false
            defer {
                if cleanup && !fm.fileExists(atPath: directory.appendingPathComponent("mount").path) {
                    try? fm.removeItem(at: directory)
                }
            }
            do {
                let data = try await PeekUpdate.fetch("\(PeekUpdate.releases)/download/v\(update.version)/Peek-\(update.version)-macOS.dmg", limit: 64 * 1024 * 1024)
                status = "正在验证并安装…"
                try fm.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                cleanup = true
                let app = try await Task.detached { [key] in try update.stage(data, in: directory, key: key) }.value
                guard canRestart(), NSApp.modalWindow == nil else { throw Problem("请先完成编辑或关闭对话框，再重试更新。") }
                try PeekUpdate.swap(installed, app)
                cleanup = false
                let config = NSWorkspace.OpenConfiguration()
                config.createsNewApplicationInstance = true
                do {
                    _ = try await NSWorkspace.shared.openApplication(at: installed, configuration: config)
                } catch {
                    try PeekUpdate.swap(installed, app)
                    cleanup = true
                    throw Problem("新版无法启动，已恢复原版本。")
                }
                try? fm.trashItem(at: directory, resultingItemURL: nil)
                NSApp.terminate(nil)
            } catch {
                failed = true
                status = (error as? Problem)?.text ?? "更新未完成，请检查网络及文件夹权限，或手动下载。"
            }
        }
    }
}

struct UpdateSettings: View {
    @ObservedObject var updates: UpdateController
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("一眼 · \(UpdateController.current)").font(.headline)
                Spacer()
                Button("检查更新") { updates.check() }.disabled(updates.busy)
            }
            Toggle("每天自动检查更新", isOn: $updates.automatic)
            if let update = updates.available {
                VStack(alignment: .leading, spacing: 8) {
                    Label("发现新版本 \(update.version)", systemImage: "arrow.up.circle.fill")
                        .font(.headline).foregroundStyle(.blue)
                    ScrollView { Text(verbatim: update.notes).frame(maxWidth: .infinity, alignment: .leading) }
                        .font(.callout).frame(height: 58)
                    HStack {
                        Button("忽略此版本") { updates.skip() }.buttonStyle(.link)
                        Spacer()
                        Button("立即更新并重启") { updates.install() }.buttonStyle(.borderedProminent)
                    }.disabled(updates.busy)
                }.padding(10).background(.blue.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
            }
            if !updates.status.isEmpty {
                Text(updates.status).font(.callout).foregroundStyle(updates.failed ? Color.orange : .secondary)
            }
            Link("前往 GitHub 发布页", destination: URL(string: PeekUpdate.releases + "/latest")!).font(.callout)
        }
    }
}
