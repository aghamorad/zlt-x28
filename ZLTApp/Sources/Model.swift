import AppKit
import CryptoKit
import Foundation
import SwiftUI

struct CarrierInfo: Equatable {
    var operatorName = "—"
    var networkType = "—"
    var signalLevel = 0
    var simReady = false
    var wanIP = "—"
    var dns = "—"
    var firmware = "—"
    var hardware = "—"
    var model = "—"
    var temperature = "—"
    var uptime = "—"
    var dataOn = true

    var shortOperator: String {
        let upper = operatorName.uppercased()
        if upper.contains("MCI") || upper.contains("HAMRAH") { return "MCI" }
        if upper.contains("IRANCELL") || upper.contains("MTN") { return "Irancell" }
        if upper.contains("RIGHTEL") { return "Rightel" }
        if operatorName.isEmpty || operatorName == "—" { return "Unknown" }
        return operatorName
            .replacingOccurrences(of: "IR - ", with: "")
            .replacingOccurrences(of: " Wap", with: "")
    }

    var carrierNote: String {
        switch shortOperator {
        case "MCI":
            return "MCI (Hamrah-e Aval). The SIM supplies its own APN, so the router "
                 + "already has what it needs. The main thing to improve is the path "
                 + "out — that is what the VPN does."
        case "Irancell":
            return "Irancell. Its APN is also supplied by the SIM. Signal and network "
                 + "mode are managed automatically; the app measures before changing "
                 + "anything."
        case "Rightel":
            return "Rightel. The SIM supplies the APN and roams onto MCI's antennas "
                 + "automatically where MCI has stronger 4G/5G coverage. Keep roaming "
                 + "enabled on the SIM so it can use MCI's towers seamlessly."
        default:
            return "This app does not recognise the operator name. It will still work; "
                 + "the carrier screen simply has less to say about it."
        }
    }
}

struct ConfigEntry: Identifiable, Equatable {
    let name: String
    var endpoint: String
    var id: String { name }
    var flag: String { CountryFlag.info(title: name, host: endpoint).flag }
    var countryName: String { CountryFlag.info(title: name, host: endpoint).name }
}

struct TunnelStatus: Equatable {
    var daemonRunning = false
    var bootEnabled = false
    var routeThroughTunnel = false
    var handshakeEpoch = 0
    var txBytes: Int64 = 0
    var rxBytes: Int64 = 0
    var exitIP = "—"
    var config = "—"
    var splitOn = false
    var killOn = false
    var wanted = false

    var isOn: Bool { daemonRunning && routeThroughTunnel }

    var handshakeText: String {
        guard handshakeEpoch > 0 else { return "no handshake yet" }
        let age = max(0, Int(Date().timeIntervalSince1970) - handshakeEpoch)
        if age < 60 { return "\(age)s ago" }
        if age < 3600 { return "\(age / 60)m ago" }
        return "\(age / 3600)h ago"
    }

    var trafficText: String {
        let total = txBytes + rxBytes
        if total < 1024 { return "\(total) B" }
        if total < 1_048_576 { return String(format: "%.0f KB", Double(total) / 1024) }
        if total < 1_073_741_824 {
            return String(format: "%.1f MB", Double(total) / 1_048_576)
        }
        return String(format: "%.2f GB", Double(total) / 1_073_741_824)
    }
}

/// The second engine. The router runs one engine at a time; this describes
/// whichever of them is selected, independently of AmneziaWG's TunnelStatus.
struct SBTunnelStatus: Equatable {
    var installed = false
    var running = false
    var bootEnabled = false
    var routed = false
    var active = "-"
    var exitIP = "—"

    var isOn: Bool { running && routed }
}

struct LinkEntry: Identifiable, Equatable {
    let name: String          // router file name, also the key for every action
    let kind: String
    let server: String
    var title: String
    var raw: String
    var sub: String = ""
    var status: LinkStatus = .untested
    var id: String { name }
    var label: String { title.isEmpty ? server : title }
    var flag: String { CountryFlag.info(title: label, host: server).flag }
    var countryName: String { CountryFlag.info(title: label, host: server).name }
}

struct SubscriptionEntry: Identifiable, Equatable {
    let name: String
    let url: String
    var id: String { name }
}

enum LinkStatus: Equatable {
    case untested
    case testing
    case alive(ms: Int, bytesPerSecond: Int)
    case dead(String)

    var isAlive: Bool { if case .alive = self { return true }; return false }

    var summary: String {
        switch self {
        case .untested: return "Not tested yet"
        case .testing: return "Testing…"
        case .alive(let ms, let bytes):
            let speed = bytes >= 1_000_000
                ? String(format: "%.1f MB/s", Double(bytes) / 1_000_000)
                : String(format: "%.0f KB/s", Double(bytes) / 1000)
            return "Alive · \(ms) ms · \(speed)"
        case .dead(let why): return why
        }
    }

    /// A result worth keeping between launches. "Testing" is not one.
    var settled: Bool {
        switch self {
        case .alive, .dead: return true
        case .untested, .testing: return false
        }
    }

    var stored: [String: Any] {
        switch self {
        case .alive(let ms, let bytes):
            return ["alive": true, "ms": ms, "bytes": bytes]
        case .dead(let why):
            return ["alive": false, "text": why]
        case .untested, .testing:
            return [:]
        }
    }

    static func restored(_ value: Any?) -> LinkStatus? {
        guard let dict = value as? [String: Any],
              let alive = dict["alive"] as? Bool else { return nil }
        if alive {
            return .alive(ms: dict["ms"] as? Int ?? 0,
                          bytesPerSecond: dict["bytes"] as? Int ?? 0)
        }
        return .dead(dict["text"] as? String ?? "Dead")
    }
}

enum VPNEngine: String, CaseIterable, Identifiable {
    case amnezia = "AmneziaWG"
    case links = "Links"

    var id: String { rawValue }

    var blurb: String {
        switch self {
        case .amnezia:
            return "A .conf file — plain WireGuard, or AmneziaWG (WireGuard with "
                 + "obfuscation). One tunnel, one server, nothing to test."
        case .links:
            return "Paste share links (vless, vmess, trojan, shadowsocks, "
                 + "hysteria2). Try several, keep the fastest, drop the dead ones."
        }
    }
}

struct SpeedResult: Equatable {
    let bytes: Int
    let seconds: Double
    var mbps: Double { seconds > 0 ? Double(bytes) * 8 / seconds / 1_000_000 : 0 }
    var megabytesPerSecond: Double {
        seconds > 0 ? Double(bytes) / seconds / 1_000_000 : 0
    }
}

struct SpeedSample: Identifiable, Equatable {
    let label: String
    let result: SpeedResult
    var id: String { label }
}

struct RadioCell: Identifiable, Equatable {
    let generation: String        // "4G" or "5G"
    let pci: String
    let earfcn: Int
    let rsrp: Int

    var id: String { "\(generation)-\(pci)-\(earfcn)" }
    var bandNumber: Int? {
        generation == "5G" ? BandPlan.nrBand(for: earfcn) : BandPlan.lteBand(for: earfcn)
    }
    var bandLabel: String {
        guard let band = bandNumber else { return "Band not recognised" }
        return generation == "5G" ? "n\(band)" : "Band \(band)"
    }
    var frequency: String {
        BandPlan.frequency(generation: generation, band: bandNumber)
    }
    var signalWord: String {
        if rsrp >= -85 { return "strong" }
        if rsrp >= -95 { return "good" }
        if rsrp >= -105 { return "fair" }
        return "weak"
    }
}

struct BandSettings: Equatable {
    var lock4g = false
    var lock5g = false
    var all4g = ""
    var all5g = ""
    var mask4g = ""
    var mask5g = ""

    var isLocked: Bool { lock4g || lock5g }
    var pinned4g: [Int] { lock4g ? BandPlan.bands(inMask: mask4g) : [] }
    var pinned5g: [Int] { lock5g ? BandPlan.bands(inMask: mask5g) : [] }

    var summary: String {
        guard isLocked else { return "Every band the SIM supports" }
        var parts: [String] = []
        if lock4g {
            parts.append(pinned4g.isEmpty ? "4G pinned"
                         : "4G " + pinned4g.map { "B\($0)" }.joined(separator: "+"))
        }
        if lock5g {
            parts.append(pinned5g.isEmpty ? "5G pinned"
                         : "5G " + pinned5g.map { "n\($0)" }.joined(separator: "+"))
        }
        return parts.joined(separator: " · ")
    }
}

enum BandPlan {
    // The X28 reports EARFCN, not the band number, so these are the standard
    // LTE and NR-ARFCN ranges for the bands this router supports.
    private static let lte: [(band: Int, range: ClosedRange<Int>)] = [
        (1, 0...599), (3, 1200...1949), (7, 2750...3449), (8, 3450...3799),
        (20, 6150...6449), (28, 9210...9659), (32, 9920...10359),
        (38, 37750...38249), (40, 38650...39649), (41, 39650...41589),
        (42, 41590...43589), (43, 43590...45589),
    ]
    private static let nr: [(band: Int, range: ClosedRange<Int>)] = [
        (1, 422000...434000), (3, 361000...376000), (5, 173800...178800),
        (8, 185000...192000), (28, 151600...160600), (40, 460000...479999),
        (41, 499200...537999), (78, 620000...653333),
    ]

    static func lteBand(for earfcn: Int) -> Int? {
        lte.first { $0.range.contains(earfcn) }?.band
    }
    static func nrBand(for arfcn: Int) -> Int? {
        nr.first { $0.range.contains(arfcn) }?.band
    }
    static func frequency(generation: String, band: Int?) -> String {
        guard let band else { return "frequency unknown" }
        switch (generation, band) {
        case ("4G", 1): return "2100 MHz"
        case ("4G", 3): return "1800 MHz"
        case ("4G", 7): return "2600 MHz"
        case ("4G", 8): return "900 MHz"
        case ("4G", 20): return "800 MHz"
        case ("4G", 28): return "700 MHz"
        case ("4G", 32): return "1500 MHz"
        case ("4G", 38): return "2600 MHz TDD"
        case ("4G", 40): return "2300 MHz TDD"
        case ("4G", 41): return "2500 MHz TDD"
        case ("4G", 42): return "3500 MHz TDD"
        case ("4G", 43): return "3700 MHz TDD"
        case ("5G", 1): return "2100 MHz"
        case ("5G", 3): return "1800 MHz"
        case ("5G", 5): return "850 MHz"
        case ("5G", 8): return "900 MHz"
        case ("5G", 28): return "700 MHz"
        case ("5G", 40): return "2300 MHz"
        case ("5G", 41): return "2500 MHz"
        case ("5G", 78): return "3500 MHz"
        default: return "frequency unknown"
        }
    }

    /// Router mask: bit N-1 means band N, written most-significant nibble first.
    static func mask(bands: [Int]) -> String {
        var bits = Array(repeating: "0", count: 128)
        for band in bands where band >= 1 && band <= 128 { bits[band - 1] = "1" }
        var text = bits.reversed().joined()
        while text.count % 4 != 0 { text = "0" + text }
        let chars = Array(text)
        var out = ""
        for index in stride(from: 0, to: chars.count, by: 4) {
            let nibble = String(chars[index..<index + 4])
            out += String(Int(nibble, radix: 2) ?? 0, radix: 16)
        }
        let trimmed = out.drop { $0 == "0" }
        return trimmed.isEmpty ? "0" : String(trimmed).uppercased()
    }

    static func bands(inMask mask: String) -> [Int] {
        let hex = mask.trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        guard !hex.isEmpty else { return [] }
        var bits = ""
        for character in hex {
            guard let value = character.hexDigitValue else { continue }
            let chunk = String(value, radix: 2)
            bits += String(repeating: "0", count: 4 - chunk.count) + chunk
        }
        var bands: [Int] = []
        for (index, bit) in String(bits.reversed()).enumerated() where bit == "1" {
            bands.append(index + 1)
        }
        return bands
    }
}

/// What is actually known about the two Iranian carriers this router is sold
/// for, kept next to the optimiser so the app decides from the carrier rather
/// than from a guess. Band numbers are the carriers' own holdings; the app
/// still only ever pins to a band it has seen a cell on.
enum CarrierProfile: String {
    case irancell, mci, rightel, other

    static func of(_ info: CarrierInfo) -> CarrierProfile {
        switch info.shortOperator {
        case "Irancell": return .irancell
        case "MCI": return .mci
        case "Rightel": return .rightel
        default: return .other
        }
    }

    var name: String {
        switch self {
        case .irancell: return "Irancell"
        case .mci: return "MCI"
        case .rightel: return "Rightel (MCI towers)"
        case .other: return "this SIM"
        }
    }

    /// Most useful first.
    var lteBands: [Int] {
        switch self {
        case .irancell: return [3, 7, 1, 8]
        case .mci, .rightel: return [3, 1, 8, 7]
        case .other: return [3, 7, 1, 8]
        }
    }

    var nrBands: [Int] {
        switch self {
        case .irancell, .mci, .rightel: return [78, 41, 40]
        case .other: return [78, 41, 40, 1, 3, 28]
        }
    }

    /// One sentence: where this carrier's speed actually comes from.
    var fastLane: String {
        switch self {
        case .irancell:
            return "Irancell's 4G sits on band 3 (1800 MHz) with band 7 (2600 MHz) "
                 + "able to add capacity, and its 5G is n78 (3500 MHz), which always "
                 + "rides on an LTE anchor. An anchor plus n78 is the fast lane."
        case .mci:
            return "MCI's 4G sits on band 3 (1800 MHz) with bands 1 and 8 as "
                 + "fallbacks, and its 5G is n78 (3500 MHz) riding on an LTE anchor. "
                 + "LTE band 3 plus n78 is the fast lane."
        case .rightel:
            return "Rightel connects through MCI's antennas for its fastest 4G/5G "
                 + "lanes: LTE band 3 (1800 MHz) with bands 1 and 8 as fallbacks, "
                 + "plus n78 (3500 MHz) 5G when available."
        case .other:
            return "The fast lane on any carrier is an LTE anchor plus a 5G carrier; "
                 + "when a 5G cell is visible, pinning to it usually beats a 4G-only lock."
        }
    }

    /// The thing that most often goes wrong and is worth saying plainly.
    var warning: String {
        switch self {
        case .irancell, .mci, .rightel:
            return "A 5G lock without an LTE anchor cannot register on these "
                 + "networks, so the app never tries it."
        case .other:
            return "A 5G lock without an LTE anchor can fail on non-standalone "
                 + "networks, so the app keeps the anchor."
        }
    }
}

struct CheckItem: Identifiable {
    let id = UUID()
    let title: String
    let ok: Bool
    let detail: String
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    enum Reach: Equatable { case checking, reachable, unreachable }

    @Published var reach: Reach = .checking
    @Published var provisioned = false
    /// True when this Mac has working SSH access to the router (needed only for
    /// uploading new .conf files, radio band scanning, and engine installs).
    /// Basic VPN control works immediately over HTTP even when sshPaired is false.
    @Published var sshPaired = false
    /// True when the router's own web API (/cgi-bin/zlt) answers, proving the
    /// VPN engine is already installed even if this Mac has no SSH key on the
    /// router yet (e.g. first launch on a new computer).
    @Published var routerAlreadySetUp = false
    /// True when 192.168.70.1 answered, but the admin panel rejected the stored
    /// password. Keeps the UI from falsely saying "Can't see the router".
    @Published var panelAuthFailed = false

    /// "Have I looked?" and "I looked and failed" are different answers, and
    /// the app should not print the second while it means the first.
    var reachWord: String {
        switch reach {
        case .checking: "Checking…"
        case .reachable: "Connected"
        case .unreachable: "Not reachable"
        }
    }
    @Published var carrier = CarrierInfo()
    @Published var status = TunnelStatus()
    @Published var configs: [ConfigEntry] = []
    @Published var currentConfig = "—"

    @Published var engine: VPNEngine =
        VPNEngine(rawValue: UserDefaults.standard.string(forKey: "vpnEngine") ?? "")
            ?? .amnezia {
        didSet { UserDefaults.standard.set(engine.rawValue, forKey: "vpnEngine") }
    }
    @Published var sb = SBTunnelStatus()
    @Published var links: [LinkEntry] = []
    @Published var subscriptions: [SubscriptionEntry] = []
    @Published var testingAllLinks = false
    @Published var busy: String?
    @Published var notice: String?

    /// The phone page the router serves at /zlt/. nil = not asked yet.
    @Published var webAppReady: Bool?
    /// The version of the page/API installed on the router. 5 adds grouped,
    /// collapsible link folders and country flags; anything lower is replaced.
    @Published var webVersion: Int = 0
    /// True when the router answered, the engine is installed, but a full status
    /// read did not come back. Screens say "busy", never "not installed".
    @Published var engineBusy = false

    enum UpdateState: Equatable {
        case idle
        case checking
        case upToDate(String)
        case available(version: String, label: String, pageURL: URL, assetName: String?, downloadURL: URL?, checksumsURL: URL?)
        case updating(String)
        case failed(String)
    }
    @Published var update: UpdateState = .idle

    /// The version this binary reports.
    var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    /// The commit this binary was built from, stamped into Info.plist by
    /// build.sh.
    var buildCommit: String {
        Bundle.main.object(forInfoDictionaryKey: "ZLTBuildCommit") as? String ?? "unknown"
    }

    private static let repoAPI = "https://api.github.com/repos/aghamorad/zlt-x28"

    func checkForUpdate() async {
        if case .checking = update { return }
        if case .updating = update { return }
        update = .checking
        do {
            let release = try await Self.get(Self.repoAPI + "/releases/latest", as: Release.self, missingOK: true)
            if let release, Self.version(release.tag_name, isNewerThan: appVersion),
               let page = URL(string: release.html_url) {
                let cleanVer = release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
                var zipAsset: (String, URL)?
                var checksumsURL: URL?
                for asset in (release.assets ?? []) {
                    guard let dl = URL(string: asset.browser_download_url) else { continue }
                    let low = asset.name.lowercased()
                    if low == "sha256sums.txt" || low.hasSuffix(".sha256") {
                        checksumsURL = dl
                    } else if low.hasSuffix(".zip") && (low.contains("universal") || low.contains("zlt")) {
                        zipAsset = (asset.name, dl)
                    }
                }
                update = .available(
                    version: cleanVer,
                    label: "Update to v\(cleanVer) & Install",
                    pageURL: page,
                    assetName: zipAsset?.0,
                    downloadURL: zipAsset?.1,
                    checksumsURL: checksumsURL
                )
                return
            }
            update = .upToDate("ZLT X28 v\(appVersion) is up to date.")
        } catch {
            update = .failed("Could not reach GitHub. The app keeps working offline.")
        }
    }

    nonisolated static func isAllowedUpdateURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else { return false }
        return host == "github.com"
            || host == "objects.githubusercontent.com"
            || host == "release-assets.githubusercontent.com"
    }

    func installUpdate() async {
        guard case .available(let ver, _, let pageURL, let assetName, let downloadURL, let checksumsURL) = update else { return }
        guard let assetName, let downloadURL else {
            NSWorkspace.shared.open(pageURL)
            return
        }
        guard Self.isAllowedUpdateURL(downloadURL) else {
            update = .failed("The update download link is not from an official GitHub HTTPS host; update aborted.")
            return
        }
        guard let checksumsURL, Self.isAllowedUpdateURL(checksumsURL) else {
            update = .failed("This release is missing SHA256SUMS.txt; refusing to install an unverified update.")
            return
        }
        let targetApp = Bundle.main.bundleURL.path.hasSuffix(".app")
            ? Bundle.main.bundleURL.standardizedFileURL
            : URL(fileURLWithPath: "/Applications/ZLT X28.app")
        let parentDir = targetApp.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parentDir.path) else {
            update = .failed("Move ZLT X28.app into Applications first to update automatically.")
            return
        }

        update = .updating("Downloading ZLT X28 v\(ver)…")
        let stageDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ZLTX28-Update-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: stageDir, withIntermediateDirectories: true)
            let zipURL = stageDir.appendingPathComponent(assetName)
            let extractDir = stageDir.appendingPathComponent("extracted", isDirectory: true)
            try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

            var dlReq = URLRequest(url: downloadURL, timeoutInterval: 240)
            dlReq.setValue("ZLTX28/\(appVersion)", forHTTPHeaderField: "User-Agent")
            let (tmpZip, dlResp) = try await URLSession.shared.download(for: dlReq)
            guard let http = dlResp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                update = .failed("Could not download the update right now.")
                return
            }
            try FileManager.default.moveItem(at: tmpZip, to: zipURL)

            update = .updating("Verifying download integrity (SHA-256)…")
            guard let (sumData, sumResp) = try? await URLSession.shared.data(from: checksumsURL),
                  let sumHTTP = sumResp as? HTTPURLResponse, (200..<300).contains(sumHTTP.statusCode),
                  let sumText = String(data: sumData, encoding: .utf8),
                  let expected = Self.parseExpectedSha256(sumText, assetName: assetName) else {
                try? FileManager.default.removeItem(at: stageDir)
                update = .failed("Could not verify SHA-256 checksum; update aborted safely.")
                return
            }
            let actual = try Self.sha256Hex(of: zipURL)
            guard actual.lowercased() == expected.lowercased() else {
                try? FileManager.default.removeItem(at: stageDir)
                update = .failed("Update failed SHA-256 verification and was discarded.")
                return
            }

            update = .updating("Unpacking ZLT X28 v\(ver)…")
            let unzip = Process()
            unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            unzip.arguments = ["-x", "-k", zipURL.path, extractDir.path]
            try unzip.run()
            unzip.waitUntilExit()

            let entries = (try? FileManager.default.contentsOfDirectory(at: extractDir, includingPropertiesForKeys: nil)) ?? []
            guard unzip.terminationStatus == 0,
                  let newApp = entries.first(where: { $0.pathExtension == "app" }),
                  FileManager.default.isExecutableFile(atPath: newApp.appendingPathComponent("Contents/MacOS/ZLTX28").path) else {
                update = .failed("Downloaded archive did not contain a valid ZLT X28.app.")
                return
            }

            let xattr = Process()
            xattr.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
            xattr.arguments = ["-dr", "com.apple.quarantine", newApp.path]
            try? xattr.run()
            xattr.waitUntilExit()

            let pid = ProcessInfo.processInfo.processIdentifier
            let backupApp = parentDir.appendingPathComponent(".ZLTX28-backup-\(UUID().uuidString).app")
            let scriptURL = stageDir.appendingPathComponent("apply-update.sh")
            let script = """
            #!/bin/sh
            PID=\(pid)
            TARGET=\(Self.shellQuote(targetApp.path))
            BACKUP=\(Self.shellQuote(backupApp.path))
            NEWAPP=\(Self.shellQuote(newApp.path))
            STAGE=\(Self.shellQuote(stageDir.path))
            i=0
            while kill -0 "$PID" 2>/dev/null && [ $i -lt 30 ]; do
              sleep 0.3
              i=$((i+1))
            done
            if [ -e "$TARGET" ]; then
              mv "$TARGET" "$BACKUP" || exit 1
            fi
            if mv "$NEWAPP" "$TARGET"; then
              if [ -e "$BACKUP" ]; then
                mv "$BACKUP" "$HOME/.Trash/ZLT-X28-replaced-$(date +%s).app" 2>/dev/null || true
              fi
              open "$TARGET"
            else
              if [ -e "$BACKUP" ]; then mv "$BACKUP" "$TARGET"; fi
            fi
            rm -rf "$STAGE"
            """
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

            update = .updating("Installing v\(ver) and reopening…")
            let launcher = Process()
            launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
            launcher.arguments = [scriptURL.path]
            launcher.standardInput = FileHandle.nullDevice
            launcher.standardOutput = FileHandle.nullDevice
            launcher.standardError = FileHandle.nullDevice
            try launcher.run()

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                NSApp.terminate(nil)
            }
        } catch {
            try? FileManager.default.removeItem(at: stageDir)
            update = .failed("Update failed: \(error.localizedDescription)")
        }
    }

    private static func parseExpectedSha256(_ text: String, assetName: String) -> String? {
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n") {
            let parts = raw.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard let first = parts.first else { continue }
            let hash = String(first).lowercased()
            guard hash.count == 64 else { continue }
            if parts.count == 1 { return hash }
            let file = String(parts.last!).trimmingCharacters(in: CharacterSet(charactersIn: "*"))
            let base = URL(fileURLWithPath: file).lastPathComponent
            if file.caseInsensitiveCompare(assetName) == .orderedSame || base.caseInsensitiveCompare(assetName) == .orderedSame {
                return hash
            }
        }
        return nil
    }

    private static func sha256Hex(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = handle.readData(ofLength: 1024 * 1024)
            if chunk.isEmpty { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func shellQuote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private struct ReleaseAsset: Decodable {
        let name: String
        let browser_download_url: String
    }

    private struct Release: Decodable {
        let tag_name: String
        let html_url: String
        let assets: [ReleaseAsset]?
    }

    private struct Commit: Decodable {
        struct Detail: Decodable { let committer: Person }
        struct Person: Decodable { let date: String }
        let sha: String
        let html_url: String
        let commit: Detail
    }

    private static func get<T: Decodable>(_ address: String, as type: T.Type,
                                          missingOK: Bool = false) async throws -> T? {
        guard let url = URL(string: address) else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("ZLTX28/\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")",
                         forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        if http.statusCode == 404, missingOK { return nil }
        guard http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    nonisolated private static func version(_ a: String, isNewerThan b: String) -> Bool {
        let parts = { (s: String) in
            s.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
                .split(separator: ".").map { Int($0) ?? 0 }
        }
        let lhs = parts(a), rhs = parts(b)
        for i in 0..<max(lhs.count, rhs.count) {
            let l = i < lhs.count ? lhs[i] : 0
            let r = i < rhs.count ? rhs[i] : 0
            if l != r { return l > r }
        }
        return false
    }
    @Published var lastRefresh: Date?
    @Published var speed: SpeedResult?
    @Published var samples: [SpeedSample] = []
    @Published var measuring = false
    @Published var cells: [RadioCell] = []
    @Published var bandSettings = BandSettings()
    @Published var scannedAt: Date?
    @Published var scanningRadio = false
    @Published var radioBusy: String?
    @Published var tuningRadio = false
    @Published var tuneLog: [String] = []
    @Published var tuneSamples: [SpeedSample] = []
    @Published var tuneVerdict: String?

    @Published var checks: [CheckItem] = []
    @Published var checking = false
    @Published var checksPassed: Int?
    @Published var checksTotal: Int?

    @Published var setupLog: [String] = []
    @Published var setupRunning = false
    @Published var engineRemoved = false
    @Published var setupFinished = false

    @Published var password: String =
        UserDefaults.standard.string(forKey: "panelPassword") ?? "admin" {
        didSet { UserDefaults.standard.set(password, forKey: "panelPassword") }
    }

    private var refreshing = false
    private var repairingWebApp = false
    private var attemptedAutoPair = false
    private let server = FileServer(root: AppResources.routerDirectory)

    var vpnOn: Bool { status.isOn || sb.isOn }
    var vpnCanTurnOff: Bool { vpnOn || status.daemonRunning || sb.running || status.wanted }
    var linksReady: Bool { sb.installed && !links.isEmpty }

    /// The name of whatever is actually carrying traffic, so no screen has to
    /// name one engine's config while the other one is running.
    var activeLinkLabel: String {
        links.first { $0.name == sb.active }?.label ?? sb.active
    }
    var activeLabel: String {
        (sb.isOn || (!status.isOn && engine != .amnezia))
            ? activeLinkLabel
            : (currentConfig == "—" ? "None" : currentConfig)
    }
    var activeExitIP: String {
        (sb.isOn || (!status.isOn && engine != .amnezia)) ? sb.exitIP : status.exitIP
    }

    // MARK: - Reading the router

    func refresh() async {
        if refreshing { return }
        refreshing = true
        defer { refreshing = false }
        if reach != .reachable { reach = .checking }

        // A 3-second TCP check first. Without it, every read of a router that is
        // not there costs a 20-second panel timeout plus a 45-second SSH timeout,
        // and the whole window looks frozen.
        guard await Self.routerAnswers() else {
            reach = .unreachable
            provisioned = false
            sshPaired = false
            routerAlreadySetUp = false
            panelAuthFailed = false
            engineBusy = false
            lastRefresh = Date()
            return
        }

        let panel = PanelClient(password: password)
        var info = CarrierInfo()
        var panelOK = false
        var authRejected = false
        do {
            let basics = try await panel.command(113)
            let network = try? await panel.command(0)
            let detail = try? await panel.command(207)
            panelOK = true
            info.operatorName = basics["network_operator"] as? String ?? "—"
            info.networkType = basics["network_type_str"] as? String ?? "—"
            info.signalLevel = Int(basics["signal_lvl"] as? String ?? "") ?? 0
            info.simReady = (basics["sim_status"] as? String) == "1"
            info.dataOn = (basics["data_switch"] as? String) != "0"
            info.model = basics["board_type"] as? String ?? "ZLT X28"
            info.firmware = basics["fake_version"] as? String ?? "—"
            info.uptime = Self.uptimeText(basics["uptime"] as? String)
            if let network {
                info.wanIP = network["wanIP"] as? String ?? "—"
                let dns1 = network["wanDNS"] as? String ?? ""
                let dns2 = network["wanDNS_2"] as? String ?? ""
                info.dns = [dns1, dns2].filter { !$0.isEmpty && $0 != "NULL" }
                    .joined(separator: ", ")
                if info.dns.isEmpty { info.dns = "—" }
            }
            if let detail {
                info.firmware = detail["real_fwversion"] as? String ?? info.firmware
                info.hardware = detail["hwversion"] as? String ?? "—"
                info.temperature = (detail["device_temperature"] as? String).map { "\($0) °C" } ?? "—"
            }
        } catch {
            panelOK = false
            authRejected = error.localizedDescription.lowercased().contains("rejected the admin password")
        }

        carrier = info
        panelAuthFailed = authRejected

        var probe = await Self.probeRouterOverSSH()
        engineRemoved = probe.ok && probe.trimmed == "ENGINE_UNINSTALLED"
        if engineRemoved {
            reach = .reachable
            provisioned = false
            sshPaired = true
            routerAlreadySetUp = false
            engineBusy = false
            webAppReady = false
            status = TunnelStatus()
            sb = SBTunnelStatus()
            lastRefresh = Date()
            return
        }
        var sshOK = probe.ok && probe.output.contains("daemon")

        if !sshOK {
            // SSH failed — either this is a new Mac whose key isn't on the router
            // yet, or the router has never been set up. Talk to the router's own
            // HTTP API (/cgi-bin/zlt) — the exact same API the browser page uses.
            if let httpStatus = await RouterHTTP.fetchStatus(timeout: 12) {
                reach = .reachable
                routerAlreadySetUp = true
                webAppReady = true
                engineBusy = false
                webVersion = httpStatus.web ?? 0
                applyHTTPStatus(httpStatus)
                provisioned = true
                sshPaired = false

                // If the default/saved admin password already worked, quietly pair
                // this Mac's SSH key once in the background so advanced features
                // (uploading .conf files, radio band scanning) work too.
                if panelOK, !attemptedAutoPair, !setupRunning {
                    attemptedAutoPair = true
                    let provisioner = Provisioner(
                        password: password,
                        server: server,
                        publish: { _ in })
                    if (try? await provisioner.pairKeyOnly()) == true {
                        let secondProbe = await Self.probeRouterOverSSH()
                        if secondProbe.ok && secondProbe.output.contains("daemon") {
                            probe = secondProbe
                            sshOK = true
                        }
                    }
                }

                if !sshOK {
                    lastRefresh = Date()
                    return
                }
            } else if let ping = await RouterHTTP.fetchPing(timeout: 5),
                      (ping.engine ?? 0) == 1 {
                // The engine is installed and the router is answering — the full
                // status read is just slow. Never call that "not installed".
                reach = .reachable
                routerAlreadySetUp = true
                provisioned = true
                sshPaired = false
                engineBusy = true
                webAppReady = true
                webVersion = ping.web ?? 0
                lastRefresh = Date()
                return
            } else {
                reach = (panelOK || authRejected) ? .reachable : .unreachable
                provisioned = false
                sshPaired = false
                routerAlreadySetUp = false
                engineBusy = false
                lastRefresh = Date()
                return
            }
        }

        reach = .reachable
        sshPaired = true
        routerAlreadySetUp = true
        provisioned = true
        engineBusy = false

        let sections = probe.output.components(separatedBy: "@@")
        let listing = sections.count > 1 ? sections[0] : ""
        let statusText = sections.count > 2 ? sections[1] : probe.output
        let configText = sections.count > 2 ? sections[2] : ""
        let sbText = sections.count > 4 ? sections[3] : ""
        let sbListText = sections.count > 5 ? sections[4] : ""
        let linkText = sections.count > 5 ? sections[5] : ""
        let markText = sections.count > 7 ? sections[6] : ""
        let subText = sections.count > 8 ? sections[7] : ""
        let webText = sections.count > 8 ? sections[8] : ""

        // A half-finished read must never repaint a good state. An empty answer
        // here used to mean "tunnel off" on a router that was simply busy.
        if !statusText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            status = Self.parseStatus(statusText)
            currentConfig = status.config
        }
        if !listing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            configs = Self.parseConfigs(listing: listing, details: configText)
        }
        var parsedSB = Self.parseSB(sbText, listing: sbListText)
        if parsedSB.isOn && parsedSB.exitIP == "—" { parsedSB.exitIP = sb.exitIP }
        sb = parsedSB
        mergeLinks(Self.parseLinks(linkText, marks: markText), installed: sb.installed)
        subscriptions = Self.parseSubscriptions(subText)
        webAppReady = webText.contains("WEB_OK")
        if let liveVersion = await RouterHTTP.fetchWebVersion(timeout: 5) {
            webVersion = liveVersion
            // A page older than this build cannot add a VPN. Replace it.
            if liveVersion < Self.requiredWebVersion, !repairingWebApp {
                webAppReady = false
            }
        }
        lastRefresh = Date()
        // Keep the router's web page up to date (and restore it after firmware wipes).
        if webAppReady == false, !repairingWebApp {
            Task { await self.repairWebApp() }
        }
    }

    private func applyHTTPStatus(_ payload: RouterHTTP.StatusPayload) {
        var nextStatus = status
        let isOn = payload.awg.on == 1
        nextStatus.daemonRunning = isOn
        nextStatus.routeThroughTunnel = (payload.awg.routed ?? payload.awg.on) == 1
        nextStatus.config = payload.awg.config.isEmpty ? "—" : payload.awg.config
        nextStatus.exitIP = payload.awg.exit.isEmpty ? "—" : payload.awg.exit
        nextStatus.splitOn = (payload.split ?? 0) == 1
        nextStatus.killOn = (payload.kill ?? 0) == 1
        nextStatus.wanted = payload.wanted == 1
        status = nextStatus
        currentConfig = nextStatus.config
        configs = payload.configs.map { ConfigEntry(name: $0.name, endpoint: $0.endpoint) }

        var nextSB = sb
        nextSB.installed = true
        nextSB.running = payload.sb.on == 1
        nextSB.routed = (payload.sb.routed ?? payload.sb.on) == 1
        nextSB.active = payload.sb.link.isEmpty ? "-" : payload.sb.link
        sb = nextSB
        links = payload.links.map { item in
            let raw = item.link ?? ""
            if let link = SingBox.parse(raw) {
                return LinkEntry(name: item.name, kind: link.kind, server: link.server,
                                 title: link.title, raw: link.raw, sub: item.sub ?? "")
            }
            return LinkEntry(name: item.name, kind: "link", server: item.name,
                             title: item.name, raw: raw, sub: item.sub ?? "")
        }
        subscriptions = (payload.subs ?? []).map {
            SubscriptionEntry(name: $0.name, url: $0.url)
        }
    }

    private static func probeRouterOverSSH() async -> ShellResult {
        await RouterSSH.run(
            "if [ -f /data/zltx28/engine-uninstalled ]; then echo ENGINE_UNINSTALLED; exit 0; fi; "
            + "/usr/bin/vpn awg list 2>/dev/null; echo '@@'; "
            + "/usr/bin/vpn awg status 2>/dev/null; echo '@@'; "
            + "for f in /etc/amneziawg/awg0.conf.*; do [ -f \"$f\" ] || continue; "
            + "n=${f##*.}; [ \"$n\" = current ] && continue; "
            + "case \"$n\" in disabled-*|*.disabled-*) continue ;; esac; echo \"cfg:$n\"; "
            + "awk -F' *= *' 'tolower($1)==\"endpoint\" {print \"endpoint:\" $2; exit}' \"$f\"; "
            + "done; echo '@@'; /usr/bin/vpn sb status quick 2>/dev/null; echo '@@'; "
            + "[ -x /data/zltx28/bin/sing-box ] && echo SB_INSTALLED || echo SB_MISSING; "
            + "/usr/bin/vpn sb list 2>/dev/null; echo '@@'; "
            + "for f in /data/zltx28/singbox/links/*.link; do [ -f \"$f\" ] || continue; "
            + "n=${f##*/}; n=${n%.link}; echo \"LINK:$n\"; cat \"$f\"; echo; done; "
            + "echo '@@'; "
            + "for f in /data/zltx28/singbox/links/*.sub; do [ -f \"$f\" ] || continue; "
            + "n=${f##*/}; n=${n%.sub}; echo \"MARK:$n:$(cat \"$f\")\"; done; "
            + "echo '@@'; "
            + "for f in /data/zltx28/singbox/subs/*.url; do [ -f \"$f\" ] || continue; "
            + "n=${f##*/}; n=${n%.url}; echo \"SUB:$n\"; cat \"$f\"; echo; done; "
            + "echo '@@'; [ -x /tzwww/cgi-bin/zlt ] && [ -f /tzwww/zlt.html ] "
            + "&& grep -q 'add_config' /tzwww/cgi-bin/zlt 2>/dev/null "
            + "&& grep -q 'Add a VPN config' /tzwww/zlt.html 2>/dev/null "
            + "&& echo WEB_OK || echo WEB_MISSING",
            timeout: 45)
    }

    /// True when the router's own web API (/cgi-bin/zlt) answers with live VPN
    /// status — meaning the router is already set up even if this Mac has no SSH
    /// key installed yet.
    static func webAppAnswers() async -> Bool {
        guard let url = URL(string: "http://\(RouterSSH.host)/cgi-bin/zlt?act=status") else {
            return false
        }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 4
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.connectionProxyDictionary = [:]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let text = String(data: data, encoding: .utf8) else {
                return false
            }
            return text.contains("\"awg\"")
        } catch {
            return false
        }
    }

    /// True when the router answers a TCP connection within a few seconds.
    static func routerAnswers() async -> Bool {
        let result = await Shell.run("/usr/bin/nc",
                                     ["-z", "-G", "3", "192.168.70.1", "80"],
                                     timeout: 6)
        return result.ok
    }

    // MARK: - The phone page that lives on the router

    var webAppURL: URL { URL(string: "http://192.168.70.1/zlt.html")! }

    func openWebApp() {
        NSWorkspace.shared.open(webAppURL)
    }

    /// Copies the page and its tiny API into /tzwww, where the router's own web
    /// server serves them. Safe to run any time; it overwrites its own files only.
    func repairWebApp() async {
        guard !repairingWebApp, provisioned, sshPaired, !setupRunning, !engineRemoved else { return }
        repairingWebApp = true
        defer { repairingWebApp = false }
        let ok = await Self.installWebAppFiles()
        webAppReady = ok
        if ok, notice == nil {
            notice = "The router's phone page is in place at 192.168.70.1/zlt.html"
        } else if !ok {
            notice = "The phone page could not be copied to the router. "
                   + "Run Router setup once, then try again."
        }
    }

    /// Web API version 8 adds the read-only SIM SMS inbox (`act=sms`).
    static let requiredWebVersion = 8

    @Published var smsMessages: [RouterHTTP.SMSItem] = []
    @Published var smsLoading = false
    @Published var smsError: String?

    func loadSMS() async {
        guard !smsLoading else { return }
        smsLoading = true
        smsError = nil
        defer { smsLoading = false }
        if let items = await RouterHTTP.fetchSMS() {
            smsMessages = items
        } else {
            smsError = "Could not read SMS messages from the router."
        }
    }

    static func installWebAppFiles() async -> Bool {
        let root = AppResources.routerDirectory
        // Version 6 introduces a router command as well as a CGI action. Ship
        // both together; a new Off button paired with the old engine is broken.
        let files = [("vpn", "/usr/bin/vpn", "755"),
                     ("vpn-keepalive", "/usr/bin/vpn-keepalive", "755"),
                     ("web/index.html", "/tzwww/zlt.html", "644"),
                     ("web/zlt.cgi", "/tzwww/cgi-bin/zlt", "755")]
        guard files.allSatisfy({ FileManager.default.fileExists(
            atPath: root.appendingPathComponent($0.0).path) }) else { return false }
        let stage = "/tmp/zlt-repair-" + UUID().uuidString.lowercased()
        let prepared = await RouterSSH.run("umask 077; mkdir '\(stage)'", timeout: 15)
        guard prepared.ok else { return false }
        for (index, file) in files.enumerated() {
            let result = await RouterSSH.scp(root.appendingPathComponent(file.0),
                                             to: "\(stage)/\(index)")
            if !result.ok {
                _ = await RouterSSH.run("rm -rf '\(stage)'", timeout: 15)
                return false
            }
        }
        let installs = files.enumerated().map { index, file in
            "put \(index) '\(file.1)' \(file.2)"
        }.joined(separator: "\n")
        // Validate every shell payload first and keep each previous file for
        // rollback if a later path fails. Never restart an active engine here.
        let done = await RouterSSH.run("""
            set -e
            stage='\(stage)'
            tag=$(basename "$stage")
            changed=""
            complete=0
            restore() {
                set +e
                failed=0
                if [ "$complete" = 0 ]; then
                    for entry in $changed; do
                        idx=$(echo "$entry" | cut -d: -f1)
                        dst=$(echo "$entry" | cut -d: -f2)
                        if [ -e "$stage/bak-$idx" ]; then
                            cp -p "$stage/bak-$idx" "$dst.$tag.restore" &&
                                mv -f "$dst.$tag.restore" "$dst" || failed=1
                        else
                            rm -f "$dst" || failed=1
                        fi
                        rm -f "$dst.$tag.new"
                    done
                fi
                if [ "$failed" = 0 ]; then
                    rm -rf "$stage"
                else
                    echo "Router rollback incomplete; backups kept in $stage" >&2
                fi
            }
            trap restore EXIT
            trap 'exit 1' HUP INT TERM
            [ ! -f /data/zltx28/engine-uninstalled ] || exit 1
            command -v flock >/dev/null 2>&1 || { echo "Router has no supported VPN control lock"; exit 1; }
            for idx in 0 1 3; do sh -n "$stage/$idx"; done
            [ "$(sh "$stage/0" power version)" = 7 ] || { echo "Router control files do not match"; exit 1; }
            mkdir -p /tzwww/cgi-bin
            put() {
                idx=$1; dst=$2; mode=$3
                if [ -e "$dst" ]; then
                    [ -f "$dst" ] && cp -p "$dst" "$stage/bak-$idx" || return 1
                fi
                changed="$idx:$dst $changed"
                cp "$stage/$idx" "$dst.$tag.new"
                chmod "$mode" "$dst.$tag.new"
                mv -f "$dst.$tag.new" "$dst"
            }
            \(installs)
            complete=1
            echo WEB_OK
            """, timeout: 50)
        return done.ok && done.output.contains("WEB_OK")
    }

    private static func parseSB(_ text: String, listing: String) -> SBTunnelStatus {
        var parsed = SBTunnelStatus()
        parsed.installed = listing.contains("SB_INSTALLED")
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("daemon") {
                parsed.running = line.contains("running")
            } else if line.hasPrefix("link") {
                let value = Self.value(after: ":", in: line)
                parsed.active = value.isEmpty ? "-" : value
            } else if line.hasPrefix("boot") {
                parsed.bootEnabled = line.contains("enabled")
            } else if line.hasPrefix("route") && line.contains("default") {
                if line.contains(SingBox.tunName) { parsed.routed = true }
            } else if line.hasPrefix("exit IP") {
                let value = Self.value(after: ":", in: line)
                parsed.exitIP = (value.isEmpty || value == "-" || value.contains("no answer"))
                    ? "—" : value
            }
        }
        return parsed
    }

    /// Each `.link` file holds the original share link, one line, so the app
    /// can show it and re-generate configs later without asking again.
    private static func parseLinks(_ text: String, marks: String = "") -> [LinkEntry] {
        var subOf: [String: String] = [:]
        for raw in marks.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("MARK:") else { continue }
            let rest = line.dropFirst(5)
            guard let colon = rest.firstIndex(of: ":") else { continue }
            let name = String(rest[..<colon])
            let sub = String(rest[rest.index(after: colon)...])
            if !name.isEmpty { subOf[name] = sub }
        }
        var entries: [LinkEntry] = []
        var pending: String?
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("LINK:") {
                pending = String(line.dropFirst(5))
                continue
            }
            guard let name = pending, !line.isEmpty else { continue }
            pending = nil
            guard let link = SingBox.parse(line) else {
                entries.append(LinkEntry(name: name, kind: "Unknown", server: "",
                                         title: name, raw: line, sub: subOf[name] ?? ""))
                continue
            }
            entries.append(LinkEntry(name: name, kind: link.kind,
                                     server: link.server, title: link.title,
                                     raw: link.raw, sub: subOf[name] ?? ""))
        }
        return entries
    }

    private static func parseSubscriptions(_ text: String) -> [SubscriptionEntry] {
        var entries: [SubscriptionEntry] = []
        var pending: String?
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("SUB:") {
                pending = String(line.dropFirst(4))
                continue
            }
            guard let name = pending, !line.isEmpty else { continue }
            pending = nil
            entries.append(SubscriptionEntry(name: name, url: line))
        }
        return entries
    }

    private func mergeLinks(_ fresh: [LinkEntry], installed: Bool) {
        sb.installed = installed
        let previous = Dictionary(uniqueKeysWithValues: links.map { ($0.name, $0.status) })
        let remembered = Self.rememberedLinkResults()
        links = fresh.map { entry in
            var copy = entry
            if let live = previous[entry.name] {
                copy.status = live
            } else if let saved = LinkStatus.restored(remembered[entry.name]) {
                copy.status = saved
            }
            return copy
        }
        if !installed { links = [] }
    }

    private static let linkResultsKey = "linkResults"

    /// Test results survive a relaunch, so a dead link stays flagged as dead
    /// until it is tested again. The router is the source of truth for which
    /// links exist; this only remembers what was measured about them.
    private static func rememberedLinkResults() -> [String: Any] {
        UserDefaults.standard.dictionary(forKey: linkResultsKey) ?? [:]
    }

    private static func remember(_ status: LinkStatus, for name: String) {
        guard status.settled else { return }
        var saved = rememberedLinkResults()
        saved[name] = status.stored
        UserDefaults.standard.set(saved, forKey: linkResultsKey)
    }

    private static func forget(_ name: String) {
        var saved = rememberedLinkResults()
        guard saved.removeValue(forKey: name) != nil else { return }
        UserDefaults.standard.set(saved, forKey: linkResultsKey)
    }

    private static func uptimeText(_ raw: String?) -> String {
        guard let raw, let seconds = Int(raw), seconds > 0 else { return "—" }
        if seconds < 3600 { return "\(seconds / 60) min" }
        if seconds < 86_400 { return "\(seconds / 3600) h" }
        return "\(seconds / 86_400) d \(seconds % 86_400 / 3600) h"
    }

    private static func parseConfigs(listing: String, details: String) -> [ConfigEntry] {
        var endpoints: [String: String] = [:]
        var pending: String?
        for line in details.components(separatedBy: .newlines) {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("cfg:") {
                pending = String(text.dropFirst(4))
            } else if text.hasPrefix("endpoint:"), let name = pending {
                endpoints[name] = String(text.dropFirst(9))
                    .trimmingCharacters(in: .whitespaces)
                    .components(separatedBy: ":").first ?? ""
            }
        }
        return listing.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { ConfigEntry(name: $0, endpoint: endpoints[$0] ?? "") }
    }

    private static func parseStatus(_ text: String) -> TunnelStatus {
        var parsed = TunnelStatus()
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("daemon") {
                parsed.daemonRunning = line.contains("running")
            } else if line.hasPrefix("config") {
                parsed.config = Self.value(after: ":", in: line)
            } else if line.hasPrefix("boot") {
                parsed.bootEnabled = line.contains("enabled")
            } else if line.hasPrefix("route") && line.contains("default") {
                parsed.routeThroughTunnel = line.contains("awg0")
            } else if line.hasPrefix("tunnel") {
                if let range = line.range(of: "last_handshake_time_sec=") {
                    let tail = line[range.upperBound...]
                    parsed.handshakeEpoch = Int(tail.prefix { $0.isNumber }) ?? 0
                }
                if let range = line.range(of: "tx_bytes=") {
                    let tail = line[range.upperBound...]
                    parsed.txBytes = Int64(tail.prefix { $0.isNumber }) ?? 0
                }
                if let range = line.range(of: "rx_bytes=") {
                    let tail = line[range.upperBound...]
                    parsed.rxBytes = Int64(tail.prefix { $0.isNumber }) ?? 0
                }
            } else if line.hasPrefix("split") {
                parsed.splitOn = line.contains("on")
            } else if line.hasPrefix("wanted") {
                parsed.wanted = Self.value(after: ":", in: line) == "on"
            } else if line.hasPrefix("kill") {
                parsed.killOn = line.contains("on")
            } else if line.hasPrefix("exit IP") {
                let value = Self.value(after: ":", in: line)
                parsed.exitIP = (value.isEmpty || value.contains("no answer")) ? "—" : value
            }
        }
        return parsed
    }

    private static func value(after marker: Character, in line: String) -> String {
        guard let index = line.firstIndex(of: marker) else { return "" }
        return String(line[line.index(after: index)...])
            .trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Tunnel actions

    /// Iranian destinations go straight out the carrier instead of the tunnel.
    func setSplitTunnel(_ on: Bool) async {
        if routerMissing() { return }
        busy = on ? "Turning split tunnelling on…" : "Turning split tunnelling off…"
        notice = nil
        if !sshPaired {
            let reply = await RouterHTTP.action(on ? "split_on" : "split_off", timeout: 90)
            busy = nil
            notice = reply.ok
                ? (on ? "Split tunnelling is on: Iranian sites go direct."
                      : "Split tunnelling is off: everything goes through the tunnel.")
                : reply.say
            await refresh()
            return
        }
        let result = await RouterSSH.run("/usr/bin/vpn split \(on ? "on" : "off")",
                                         timeout: 90)
        busy = nil
        if !result.ok {
            notice = result.trimmed.isEmpty
                ? "The router did not answer while changing split tunnelling."
                : result.trimmed
        } else {
            notice = on
                ? "Split tunnelling is on: Iranian sites go direct, everything else through the tunnel."
                : "Split tunnelling is off: everything goes through the tunnel."
        }
        await refresh()
    }

    /// Fail closed instead of falling back to the carrier when the tunnel drops.
    func setKillSwitch(_ on: Bool) async {
        if routerMissing() { return }
        busy = on ? "Turning the kill switch on…" : "Turning the kill switch off…"
        notice = nil
        if !sshPaired {
            let reply = await RouterHTTP.action(on ? "kill_on" : "kill_off", timeout: 45)
            busy = nil
            notice = reply.ok
                ? (on ? "Kill switch on: if the tunnel drops, internet stops until it is back."
                      : "Kill switch off: if the tunnel drops, traffic goes direct.")
                : reply.say
            await refresh()
            return
        }
        let result = await RouterSSH.run("/usr/bin/vpn kill \(on ? "on" : "off")",
                                         timeout: 45)
        busy = nil
        if !result.ok {
            notice = result.trimmed.isEmpty
                ? "The router did not answer while changing the kill switch."
                : result.trimmed
        } else {
            notice = on
                ? "Kill switch on: if the tunnel drops, internet stops until it is back."
                : "Kill switch off: if the tunnel drops, traffic goes direct."
        }
        await refresh()
    }

    func turnOn() async {
        await requestPower("on", engine: engine == .amnezia ? "awg" : "sb",
                           label: "Starting the VPN…")
    }

    func turnOff() async {
        await requestPower("off", engine: nil, label: "Turning the VPN off…")
    }

    func restartTunnel() async {
        await requestPower("restart", engine: "active", label: "Restarting the active VPN…")
    }

    private func requestPower(_ verb: String, engine: String?, label: String) async {
        guard !setupRunning, busy == nil, !routerMissing() else { return }
        guard webVersion >= Self.requiredWebVersion else {
            notice = "Open Router Setup and choose Repair VPN Controls first."
            return
        }
        busy = label
        notice = nil
        let ok: Bool
        let detail: String
        if sshPaired {
            // Verb and engine are selected exclusively by the three UI actions above.
            let suffix = engine.map { " " + $0 } ?? ""
            let result = await RouterSSH.run("/usr/bin/vpn power \(verb)\(suffix)", timeout: 155)
            ok = result.ok
            detail = result.trimmed
        } else {
            let reply = await RouterHTTP.power(verb, engine: engine)
            ok = reply.ok
            detail = reply.say
        }
        await refresh()
        busy = nil
        if !ok || (verb == "off" ? vpnCanTurnOff : !vpnOn) {
            notice = "VPN change not confirmed. " +
                (detail.isEmpty ? "Check the router connection and try again." : detail)
        }
    }

    /// Every action that talks to the router asks this first. A missing router
    /// used to mean a minute of spinner per press.
    private func routerMissing() -> Bool {
        guard reach == .reachable else {
            notice = "This Mac cannot see the router, so nothing was sent. "
                   + "Join the ZLT X28 Wi-Fi (192.168.70.x) and try again."
            return true
        }
        return false
    }

    private func runVPN(_ verb: String, label: String) async {
        guard !setupRunning else { return }
        guard reach == .reachable else {
            notice = "This Mac cannot see the router, so nothing was sent. "
                   + "Join the ZLT X28 Wi-Fi (192.168.70.x) and try again."
            return
        }
        busy = label
        notice = nil
        if !sshPaired {
            if verb == "restart" {
                _ = await RouterHTTP.action("awg_off", timeout: 45)
                let reply = await RouterHTTP.action("awg_on", timeout: 60)
                busy = nil
                if !reply.ok { notice = reply.say }
            } else {
                let reply = await RouterHTTP.action(verb == "on" ? "awg_on" : "awg_off", timeout: 60)
                busy = nil
                if !reply.ok { notice = reply.say }
            }
            await refresh()
            return
        }
        // 60 seconds is already generous: a working start finishes in about 20.
        // If the router stops answering, the user gets an answer instead of a spinner.
        let result = await RouterSSH.run("/usr/bin/vpn awg \(verb)", timeout: 60)
        busy = nil
        if !result.ok {
            if result.trimmed.isEmpty {
                notice = "The router stopped answering while turning the tunnel "
                       + "\(verb == "on" ? "on" : "off"). Check that this Mac is still on "
                       + "the X28 Wi-Fi, then try again."
            } else {
                notice = result.trimmed
            }
        }
        await refresh()
    }

    func useConfig(_ name: String) async {
        if routerMissing() { return }
        busy = "Switching to \(name)…"
        notice = nil
        if !sshPaired {
            let reply = await RouterHTTP.action("awg_use", params: [("name", name)], timeout: 90)
            busy = nil
            if !reply.ok { notice = reply.say }
            await refresh()
            return
        }
        let wasOn = status.isOn
        let suffix = wasOn ? " && /usr/bin/vpn awg restart" : ""
        let result = await RouterSSH.run(
            "/usr/bin/vpn awg use '\(name)'\(suffix)", timeout: 120)
        busy = nil
        if !result.ok { notice = result.trimmed }
        await refresh()
    }

    /// Renames a config on the router. The active tunnel is untouched: the live
    /// `awg0.conf` is a copy, and the "in use" marker follows the file contents,
    /// so a renamed active config still reads as the one in use.
    func renameConfig(_ name: String, to newName: String) async {
        if routerMissing() { return }
        let cleaned = newName.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "-")
        guard !cleaned.isEmpty else {
            notice = "A config needs a name."
            return
        }
        guard cleaned.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else {
            notice = "Use letters, digits, - or _ only. No spaces or slashes."
            return
        }
        guard cleaned != name else { return }
        guard !configs.contains(where: { $0.name == cleaned }) else {
            notice = "There is already a config called \(cleaned). Pick another name."
            return
        }
        busy = "Renaming \(name)…"
        notice = nil
        if !sshPaired {
            let reply = await RouterHTTP.action(
                "awg_rename", params: [("old", name), ("new", cleaned)], timeout: 30)
            busy = nil
            notice = reply.say
            await refresh()
            return
        }
        let result = await RouterSSH.run(
            "mv '/etc/amneziawg/awg0.conf.\(name)' '/etc/amneziawg/awg0.conf.\(cleaned)' "
            + "&& echo RENAMED", timeout: 30)
        busy = nil
        notice = result.output.contains("RENAMED")
            ? "\(name) is now called \(cleaned)."
            : "Could not rename \(name): \(result.trimmed)"
        await refresh()
    }

    /// Deletes several configs in one go. Each deletion is the same permanent
    /// one as the single trash button.
    func removeConfigs(_ names: [String]) async {
        for name in names {
            await removeConfig(name)
        }
    }

    /// Deletes the config outright: the named file, any older `.disabled-*`
    /// copies of it, and — if it is the one in use — the live `awg0.conf` too,
    /// after stopping the tunnel. Nothing is kept "in case".
    func removeConfig(_ name: String) async {
        if routerMissing() { return }
        busy = "Deleting \(name)…"
        notice = nil
        if !sshPaired {
            let reply = await RouterHTTP.action("awg_delete", params: [("name", name)], timeout: 30)
            busy = nil
            notice = reply.say
            await refresh()
            return
        }
        let wasActive = (name == currentConfig)
        // The name is limited to letters, digits, - and _ when it is created,
        // so it cannot break out of the quotes.
        var script = ""
        if wasActive {
            script += "/usr/bin/vpn awg off >/dev/null 2>&1; "
            script += "rm -f /etc/amneziawg/awg0.conf; "
        }
        script += "rm -f '/etc/amneziawg/awg0.conf.\(name)' "
        script += "/etc/amneziawg/awg0.conf.'\(name)'.disabled-*; "
        script += "[ -e '/etc/amneziawg/awg0.conf.\(name)' ] "
        script += "&& echo STILL_THERE || echo GONE"
        let result = await RouterSSH.run(script, timeout: 30)
        busy = nil
        if result.output.contains("GONE") {
            notice = wasActive
                ? "\(name) is deleted, and the tunnel that was using it is stopped."
                : "\(name) is deleted from the router."
        } else if result.ok {
            notice = "The router still lists \(name). Try again."
        } else {
            notice = "Could not delete the config: \(result.trimmed)"
        }
        await refresh()
    }

    // MARK: - Links (the sing-box engine)

    private func runSB(_ verb: String, label: String) async {
        guard !setupRunning else { return }
        if routerMissing() { return }
        busy = label
        notice = nil
        if !sshPaired {
            if verb == "restart" {
                _ = await RouterHTTP.action("sb_off", timeout: 45)
                let reply = await RouterHTTP.action("sb_on", timeout: 90)
                busy = nil
                if !reply.ok { notice = reply.say }
            } else {
                let reply = await RouterHTTP.action(verb == "on" ? "sb_on" : "sb_off", timeout: 90)
                busy = nil
                if !reply.ok { notice = reply.say }
            }
            await refresh()
            return
        }
        // sing-box legitimately takes longer than the AmneziaWG engine to settle.
        let result = await RouterSSH.run("/usr/bin/vpn sb \(verb)", timeout: 90)
        busy = nil
        if !result.ok {
            notice = result.trimmed.isEmpty
                ? "The router did not answer. Is this Mac still on the X28 Wi-Fi?"
                : result.trimmed
        }
        await refresh()
        if sb.isOn { await fetchSBExit() }
    }

    /// The polling status call skips the exit-IP lookup to stay quick, so it is
    /// fetched once right after the tunnel comes up.
    private func fetchSBExit() async {
        let result = await RouterSSH.run("/usr/bin/vpn sb status", timeout: 30)
        let detail = Self.parseSB(result.output, listing: "")
        if detail.isOn {
            sb.exitIP = detail.exitIP
            sb.active = detail.active
        }
    }

    func importLinks(_ text: String) async {
        if routerMissing() { return }
        guard sb.installed else {
            notice = "The link engine is not on this router yet. Open Router setup "
                   + "and run setup once — it installs it."
            return
        }
        let raws = text.components(separatedBy: .newlines)
            .flatMap { $0.components(separatedBy: " ") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !raws.isEmpty else { return }

        var known = Set(links.map(\.raw))
        var taken = Set(links.map(\.name))
        var additions: [(link: ShareLink, name: String)] = []
        var unrecognised = 0
        for raw in raws {
            guard let link = SingBox.parse(raw) else { unrecognised += 1; continue }
            if known.contains(link.raw) { continue }
            known.insert(link.raw)
            var name = link.fileBase
            var counter = 2
            while taken.contains(name) {
                name = "\(link.fileBase)-\(counter)"
                counter += 1
            }
            taken.insert(name)
            additions.append((link, name))
        }

        guard !additions.isEmpty else {
            if unrecognised > 0 {
                notice = "Nothing was added: \(unrecognised) line(s) were not a link "
                       + "this app can read. Links start with vless://, vmess://, "
                       + "trojan://, ss:// or hysteria2://."
            } else {
                notice = "Those links are already in the list."
            }
            return
        }

        busy = additions.count == 1
            ? "Copying the link to the router…"
            : "Copying \(additions.count) links to the router…"
        notice = nil

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zlt-links-\(Int(Date().timeIntervalSince1970))")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        var copied: [String] = []
        var failure: String?
        for (link, name) in additions {
            guard let tun = SingBox.tunConfig(outbound: link.outbound),
                  let test = SingBox.testConfig(outbound: link.outbound) else {
                failure = "Could not build a config for \(name)."
                continue
            }
            let tunURL = dir.appendingPathComponent("\(name).json")
            let testURL = dir.appendingPathComponent("\(name).test.json")
            let rawURL = dir.appendingPathComponent("\(name).link")
            do {
                try tun.write(to: tunURL)
                try test.write(to: testURL)
                try (link.raw + "\n").write(to: rawURL, atomically: true, encoding: .utf8)
            } catch {
                failure = "Could not write \(name): \(error.localizedDescription)"
                continue
            }

            let base = "/data/zltx28/singbox/links/\(name)"
            let copies = [(tunURL, "\(base).json"),
                          (testURL, "\(base).test.json"),
                          (rawURL, "\(base).link")]
            var ok = true
            for (file, remote) in copies {
                let result = await RouterSSH.scp(file, to: remote, timeout: 60)
                if !result.ok {
                    ok = false
                    failure = "Could not copy \(name) to the router: \(result.trimmed)"
                    break
                }
            }
            if ok { copied.append(name) }
        }

        if let first = copied.first, sb.active == "-" {
            _ = await RouterSSH.run("/usr/bin/vpn sb use '\(first)'", timeout: 30)
        }
        busy = nil
        await refresh()

        if let failure {
            notice = failure
        } else if unrecognised > 0 {
            notice = "Added \(copied.count) link(s). \(unrecognised) line(s) were skipped "
                   + "because they are not links this app can read."
        } else {
            notice = copied.count == 1
                ? "Link added. Press “Test” to see whether it works."
                : "\(copied.count) links added. Press “Test all” to sort the fast from the dead."
        }
    }

    // MARK: - Subscriptions

    private static func cleanSubscriptionName(_ raw: String) -> String {
        let lower = raw.lowercased()
        let mapped = lower.replacingOccurrences(of: "[^a-z0-9_-]+", with: "-",
                                                options: .regularExpression)
        let trimmed = mapped.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return String(trimmed.prefix(40))
    }

    private static func subscriptionNodeName(sub: String, link: ShareLink,
                                             taken: inout Set<String>) -> String {
        var base = cleanSubscriptionName("\(sub)-\(link.fileBase)")
        if base.isEmpty { base = "node" }
        if base.count > 36 {
            base = String(base.prefix(36))
                .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        }
        if base.isEmpty { base = "node" }
        var name = base
        var counter = 2
        while taken.contains(name) {
            let suffix = "-\(counter)"
            let room = max(1, 40 - suffix.count)
            let stem = String(base.prefix(room))
                .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
            name = (stem.isEmpty ? "node" : stem) + suffix
            counter += 1
        }
        return name
    }

    private static func linkPayload(_ link: ShareLink) -> (tun: String, test: String)? {
        guard let tun = SingBox.tunConfig(outbound: link.outbound),
              let test = SingBox.testConfig(outbound: link.outbound),
              let tunText = String(data: tun, encoding: .utf8),
              let testText = String(data: test, encoding: .utf8) else { return nil }
        return (tunText, testText)
    }

    /// Downloads a subscription on this Mac first (it may be on a different
    /// connection), then through the router if the Mac cannot reach it.
    private func fetchSubscriptionText(_ urlString: String) async -> (String?, String?) {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return (nil, "A subscription address must start with http:// or https://.")
        }
        var directError = "no answer"
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.connectionProxyDictionary = [:]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(from: url)
            if let http = response as? HTTPURLResponse,
               !(200...299).contains(http.statusCode) {
                directError = "the provider answered HTTP \(http.statusCode)"
            } else if let text = String(data: data, encoding: .utf8) {
                return (text, nil)
            } else {
                directError = "the answer was not readable text"
            }
        } catch {
            directError = error.localizedDescription
        }
        let viaRouter = await RouterHTTP.fetchURL(urlString)
        if viaRouter.ok, let body = viaRouter.body, !body.isEmpty {
            return (body, nil)
        }
        let routerError = viaRouter.say ?? "no answer"
        return (nil, "Could not download the subscription. This Mac: \(directError). "
                   + "Router: \(routerError)")
    }

    private static func parsedSubscription(_ text: String) -> [ShareLink] {
        var seen = Set<String>()
        var parsed: [ShareLink] = []
        for raw in SingBox.subscriptionCandidates(from: text) {
            guard let link = SingBox.parse(raw), seen.insert(link.raw).inserted else { continue }
            parsed.append(link)
        }
        return parsed
    }

    /// Adds a subscription URL and every link it currently contains. The URL is
    /// stored on the router so both this app and the phone page can refresh it.
    func addSubscription(url urlString: String, name requested: String?) async {
        if routerMissing() { return }
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            notice = "A subscription address must start with http:// or https://."
            return
        }
        if let existing = subscriptions.first(where: { $0.url == trimmed }) {
            notice = "That subscription is already saved as “\(existing.name)”. "
                   + "Press Refresh to update it."
            return
        }
        busy = "Downloading the subscription…"
        notice = nil
        let (text, error) = await fetchSubscriptionText(trimmed)
        guard let text else {
            busy = nil
            notice = error ?? "Could not download the subscription."
            return
        }
        let parsed = Self.parsedSubscription(text)
        guard !parsed.isEmpty else {
            busy = nil
            notice = "That subscription returned no links this app can read. "
                   + "It may be a Clash or YAML subscription instead of a link list."
            return
        }

        var base = Self.cleanSubscriptionName(requested ?? "")
        if base.isEmpty { base = Self.cleanSubscriptionName(url.host ?? "") }
        if base.isEmpty { base = "subscription" }
        let existingNames = Set(subscriptions.map(\.name))
        var wanted = base
        var counter = 2
        while existingNames.contains(wanted) {
            wanted = "\(base)-\(counter)"
            counter += 1
        }
        let saved = await RouterHTTP.action("sub_add",
                                            params: [("name", base), ("url", trimmed)],
                                            timeout: 20)
        guard saved.ok else {
            busy = nil
            notice = saved.say
            return
        }
        let actual = saved.name ?? base

        var taken = Set(links.map(\.name))
        var knownRaw = Set(links.map(\.raw))
        var added = 0, existing = 0, failed = 0
        for link in parsed {
            if knownRaw.contains(link.raw) {
                existing += 1
                continue
            }
            knownRaw.insert(link.raw)
            guard let payload = Self.linkPayload(link) else { failed += 1; continue }
            let node = Self.subscriptionNodeName(sub: actual, link: link, taken: &taken)
            taken.insert(node)
            let reply = await RouterHTTP.addLink(name: node, json: payload.tun,
                                                 test: payload.test, link: link.raw,
                                                 sub: actual)
            if reply.ok {
                if let used = reply.name { taken.insert(used) }
                if reply.say.lowercased().contains("already") { existing += 1 }
                else { added += 1 }
            } else {
                failed += 1
            }
        }
        busy = nil
        await refresh()
        if added == 0 && existing == 0 && failed > 0 {
            notice = "Subscription \(actual) was saved, but none of its links could be added. "
                   + "The router rejected them — open Links and try a single link to see why."
        } else {
            notice = "Subscription \(actual) added: \(added) new link"
                   + (added == 1 ? "" : "s")
                   + (existing > 0 ? ", \(existing) already there" : "")
                   + (failed > 0 ? ", \(failed) could not be added" : "") + "."
        }
    }

    /// Re-downloads a subscription, adds new links, and removes the ones the
    /// provider dropped. If the download or the list is empty, nothing is removed.
    func refreshSubscription(_ name: String) async {
        if routerMissing() { return }
        guard let sub = subscriptions.first(where: { $0.name == name }) else {
            notice = "No subscription named \(name)."
            return
        }
        busy = "Refreshing \(name)…"
        notice = nil
        let (text, error) = await fetchSubscriptionText(sub.url)
        guard let text else {
            busy = nil
            notice = error ?? "Could not download the subscription."
            return
        }
        let parsed = Self.parsedSubscription(text)
        guard !parsed.isEmpty else {
            busy = nil
            notice = "The subscription for \(name) returned no links this app can read. "
                   + "Nothing was removed."
            return
        }
        let newRaw = Set(parsed.map(\.raw))
        let owned = links.filter { $0.sub == name }
        var ownedByRaw: [String: String] = [:]
        for entry in owned where !entry.raw.isEmpty {
            ownedByRaw[entry.raw] = entry.name
        }
        var allRaw = Set(links.map(\.raw))
        let stale = owned.filter { !newRaw.contains($0.raw) }

        var taken = Set(links.map(\.name))
        var added = 0, removed = 0, failed = 0
        for old in stale {
            let reply = await RouterHTTP.action("sb_delete",
                                                params: [("name", old.name)],
                                                timeout: 45)
            if reply.ok {
                removed += 1
                taken.remove(old.name)
                Self.forget(old.name)
            } else {
                failed += 1
            }
        }
        for link in parsed {
            if ownedByRaw[link.raw] != nil || allRaw.contains(link.raw) { continue }
            allRaw.insert(link.raw)
            guard let payload = Self.linkPayload(link) else { failed += 1; continue }
            let node = Self.subscriptionNodeName(sub: name, link: link, taken: &taken)
            taken.insert(node)
            let reply = await RouterHTTP.addLink(name: node, json: payload.tun,
                                                 test: payload.test, link: link.raw,
                                                 sub: name)
            if reply.ok {
                if let used = reply.name { taken.insert(used) }
                added += 1
            } else {
                failed += 1
            }
        }
        busy = nil
        await refresh()
        notice = "\(name) refreshed: \(added) new, \(removed) removed"
               + (failed > 0 ? ", \(failed) failed" : "") + "."
    }

    /// Deletes the subscription and every link it added. The router stops the
    /// tunnel first if one of those links is the active one.
    func removeSubscription(_ name: String) async {
        if routerMissing() { return }
        busy = "Deleting \(name)…"
        notice = nil
        let reply = await RouterHTTP.action("sub_delete",
                                            params: [("name", name)], timeout: 60)
        busy = nil
        notice = reply.say
        await refresh()
    }

    func testLink(_ name: String) async {
        setLinkStatus(.testing, for: name)
        let result = await RouterSSH.run("/usr/bin/vpn sb test '\(name)'", timeout: 90)
        applyTest(result, expected: name)
    }

    func testAllLinks() async {
        guard !links.isEmpty else { return }
        testingAllLinks = true
        busy = "Testing \(links.count) link\(links.count == 1 ? "" : "s")…"
        notice = nil
        for entry in links { setLinkStatus(.testing, for: entry.name) }
        let timeout = min(600, max(120, Double(links.count) * 80))
        let result = await RouterSSH.run("/usr/bin/vpn sb testall", timeout: timeout)
        for line in result.output.components(separatedBy: .newlines)
            where line.hasPrefix("RESULT|") {
            applyTestLine(line)
        }
        for entry in links where entry.status == .testing {
            setLinkStatus(.dead(result.ok ? "No answer in time"
                                          : "No answer — the router did not finish"),
                          for: entry.name)
        }
        let alive = links.filter { $0.status.isAlive }.count
        busy = nil
        testingAllLinks = false
        notice = alive == 0
            ? "None of those links answered. They may be dead, or the carrier "
            + "may be blocking them."
            : "\(alive) of \(links.count) links answered."
    }

    private func applyTest(_ result: ShellResult, expected name: String) {
        if let line = result.output.components(separatedBy: .newlines)
            .first(where: { $0.hasPrefix("RESULT|") }) {
            applyTestLine(line)
            return
        }
        let reason = result.trimmed.isEmpty
            ? "No answer — the test could not reach the router"
            : result.trimmed.components(separatedBy: .newlines).last ?? "Test failed"
        setLinkStatus(.dead(reason), for: name)
    }

    private func applyTestLine(_ line: String) {
        let parts = line.components(separatedBy: "|")
        guard parts.count >= 5 else { return }
        let name = parts[1]
        let code = parts[2]
        let ms = Int(parts[3]) ?? 0
        let bps = Int(Double(parts[4]) ?? 0)
        if (code == "204" || code == "200") && ms > 0 {
            setLinkStatus(.alive(ms: ms, bytesPerSecond: bps), for: name)
        } else if code == "404" {
            setLinkStatus(.dead("The link file is missing on the router"), for: name)
        } else {
            setLinkStatus(.dead("No answer — dead, blocked, or wrong details"), for: name)
        }
    }

    private func setLinkStatus(_ status: LinkStatus, for name: String) {
        if let index = links.firstIndex(where: { $0.name == name }) {
            links[index].status = status
        }
        Self.remember(status, for: name)
    }

    func useLink(_ name: String) async {
        if routerMissing() { return }
        busy = "Switching to \(name)…"
        notice = nil
        if !sshPaired {
            let reply = await RouterHTTP.action("sb_use", params: [("name", name)], timeout: 120)
            busy = nil
            if !reply.ok { notice = reply.say }
            await refresh()
            return
        }
        let wasOn = sb.isOn
        let suffix = wasOn ? " && /usr/bin/vpn sb restart" : ""
        let result = await RouterSSH.run("/usr/bin/vpn sb use '\(name)'\(suffix)",
                                         timeout: 150)
        busy = nil
        if !result.ok { notice = result.trimmed }
        await refresh()
        if sb.isOn { await fetchSBExit() }
    }

    /// Deletes the link outright: the files the router made for it, any earlier
    /// copy already moved to the router's trash folder, and the tunnel itself
    /// when this was the link carrying traffic.
    func removeLink(_ name: String) async {
        if routerMissing() { return }
        busy = "Deleting \(name)…"
        notice = nil
        if !sshPaired {
            let reply = await RouterHTTP.action("sb_delete", params: [("name", name)], timeout: 45)
            busy = nil
            if reply.ok { Self.forget(name) }
            notice = reply.say
            await refresh()
            return
        }
        let wasActive = (name == sb.active)
        var script = ""
        if wasActive {
            script += "/usr/bin/vpn sb off >/dev/null 2>&1; "
            script += "rm -f /data/zltx28/singbox/active.json; "
            script += "echo '-' > /data/zltx28/singbox/active_name; "
        }
        script += "rm -f '/data/zltx28/singbox/links/\(name).json' "
        script += "'/data/zltx28/singbox/links/\(name).test.json' "
        script += "'/data/zltx28/singbox/links/\(name).link' "
        script += "'/data/zltx28/singbox/links/\(name).sub'; "
        script += "rm -rf /data/zltx28/singbox/trash/'\(name)'-*; "
        script += "[ -e '/data/zltx28/singbox/links/\(name).json' ] "
        script += "&& echo STILL_THERE || echo GONE"
        let result = await RouterSSH.run(script, timeout: 60)
        busy = nil
        if result.output.contains("GONE") {
            Self.forget(name)
            notice = wasActive
                ? "\(name) is deleted, and the link tunnel that was using it is stopped."
                : "\(name) is deleted from the router."
        } else if result.ok {
            notice = "The router still lists \(name). Try again."
        } else {
            notice = "Could not delete the link: \(result.trimmed)"
        }
        await refresh()
    }

    /// Accepts anything a user can paste: share links, Amnezia `vpn://` server
    /// links, subscription addresses, or a mixture.
    func importPasted(_ text: String) async {
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var shareLinks: [String] = []
        var subscriptionURLs: [String] = []
        for line in lines {
            let lowered = line.lowercased()
            if lowered.hasPrefix("vpn://") {
                await importAmneziaLink(line)
            } else if lowered.hasPrefix("http://") || lowered.hasPrefix("https://") {
                subscriptionURLs.append(line)
            } else {
                shareLinks.append(line)
            }
        }
        for url in subscriptionURLs {
            await addSubscription(url: url, name: nil)
        }
        if !shareLinks.isEmpty {
            await importLinks(shareLinks.joined(separator: "\n"))
        }
    }

    /// Amnezia's `vpn://` link carries a whole client config inside it. Decode it,
    /// write it as a normal .conf on this Mac, and import it the usual way.
    func importAmneziaLink(_ text: String) async {
        if routerMissing() { return }
        guard let config = AmneziaLink.configText(fromPastable: text) else {
            notice = "That vpn:// link could not be read. It may be cut off — "
                   + "copy the whole thing, starting with vpn:// and ending with the last letter."
            return
        }
        let name = AmneziaLink.suggestedName(fromPastable: text)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(name + ".conf")
        do {
            try config.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            notice = "The link was read, but the config could not be written: \(error.localizedDescription)"
            return
        }
        await importConfig(from: url)
        try? FileManager.default.removeItem(at: url)
        engine = .amnezia
    }

    /// Saves pasted config text on the router. Goes over the router's own HTTP
    /// API, so it works on a Mac with no SSH key — the normal state on a second
    /// computer, and the case that used to fail with "not installed".
    func pasteConfig(text: String, name: String?) async {
        if routerMissing() { return }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard body.contains("[Interface]"), body.contains("[Peer]") else {
            notice = "That is not a WireGuard or AmneziaWG config. "
                   + "It needs an [Interface] section and a [Peer] with the server address."
            return
        }
        busy = "Saving the config on the router…"
        notice = nil
        let requested = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let reply = await RouterHTTP.addConfig(name: requested, text: body)
        busy = nil
        notice = reply.ok
            ? "Added \(reply.name ?? requested). Press Use to switch to it."
            : reply.say
        await refresh()
    }

    /// A .conf dragged in from Finder or chosen in Add config. Read here and sent
    /// as text, so the same path works with or without an SSH key.
    func importConfig(from url: URL) async {
        if routerMissing() { return }
        guard url.pathExtension.lowercased() == "conf" else {
            notice = "Choose a .conf file (WireGuard or AmneziaWG)."
            return
        }
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) else {
            notice = "That file could not be read as text."
            return
        }
        await pasteConfig(text: text,
                          name: url.deletingPathExtension().lastPathComponent)
    }

    func testLogin() async {
        busy = "Checking the admin password…"
        notice = nil
        let panel = PanelClient(password: password)
        do {
            _ = try await panel.command(113)
            panelAuthFailed = false
            attemptedAutoPair = false
            notice = routerAlreadySetUp
                ? "The admin password works. Connecting this Mac…"
                : "The admin password works. You can install the engine."
        } catch {
            notice = error.localizedDescription
        }
        busy = nil
        await refresh()
    }

    func testTunnel() async {
        busy = "Testing the tunnel…"
        notice = nil
        if engine == .links {
            let result = await RouterSSH.run(
                "/usr/bin/vpn sb status; echo '@@'; "
                + "curl -s -o /dev/null --max-time 10 --interface sb0 "
                + "-w '%{http_code}' https://www.gstatic.com/generate_204 2>/dev/null",
                timeout: 60)
            busy = nil
            let answered = result.output.contains("204")
            notice = answered
                ? "The link tunnel is carrying traffic. Exit IP: \(sb.exitIP)."
                : "The link tunnel is not carrying traffic. Test the links, or "
                  + "try another one, then restart."
            await refresh()
            return
        }
        let result = await RouterSSH.run(
            "/usr/bin/vpn awg status; echo '@@'; "
            + "ping -c2 -W3 -I awg0 8.8.8.8 >/dev/null 2>&1 && echo PING_OK || echo PING_FAIL",
            timeout: 45)
        busy = nil
        let ok = result.output.contains("PING_OK") && result.output.contains("running")
        notice = ok
            ? "The tunnel is carrying traffic. Exit IP: \(status.exitIP)."
            : "The tunnel is not carrying traffic. Try Restart, then check the config."
        await refresh()
    }

    // MARK: - Checks

    /// Runs the same end-to-end checks a person would do by hand, and keeps a
    /// pass/fail row for each one so the user can see exactly where it stopped.
    func runChecks() async {
        guard !checking else { return }
        checking = true
        notice = nil
        checks = []

        await refresh()

        var rows: [CheckItem] = []

        rows.append(CheckItem(
            title: "This Mac can reach the router",
            ok: reach == .reachable,
            detail: reach == .reachable
                ? "The router answered at \(RouterSSH.host)."
                : "No answer. Join the router's Wi-Fi, then press Run the checks again."))

        guard reach == .reachable else {
            checks = rows
            checksPassed = nil
            checking = false
            return
        }

        // The SIM's line, before anything about the tunnel: a carrier can hand out
        // an address and a default route and still block everything but its own
        // site. Every later check then passes while the user has no internet.
        let lineProbe = await RouterSSH.run(
            "WAN=$(ip route | awk '/^default/{for(i=1;i<=NF;i++) if($i==\"dev\")"
            + "{print $(i+1); exit}}'); echo \"$WAN\"; echo '@@'; "
            + "curl -sk -m 10 -o /dev/null -w '%{http_code}' "
            + "-4 --interface \"$WAN\" https://www.digikala.com 2>/dev/null; echo; echo '@@'; "
            + "curl -sk -m 10 -o /dev/null -w '%{http_code}' "
            + "-4 --interface \"$WAN\" https://mci.ir 2>/dev/null; echo",
            timeout: 45)
        let lineParts = lineProbe.output.components(separatedBy: "@@")
        let wanIf = lineParts.first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let openNet = lineParts.count > 1 && lineParts[1].contains("200")
        let carrierAnswers = lineParts.count > 2 && lineParts[2].contains("200")

        if openNet {
            rows.append(CheckItem(
                title: "The SIM's line has internet of its own",
                ok: true,
                detail: wanIf.isEmpty
                    ? "The router reached an Iranian site directly, without the tunnel."
                    : "The router reached an Iranian site directly on \(wanIf), "
                    + "without the tunnel."))
        } else if carrierAnswers {
            rows.append(CheckItem(
                title: "The SIM's line is limited to the carrier",
                ok: false,
                detail: "The router can reach the carrier's own site but nothing else, "
                      + "so this line has been given a captive session. That is not a "
                      + "fault in the router or in the VPN, and the tunnel cannot fix "
                      + "it. It usually means the line has no data package for use in "
                      + "a modem — the carrier sells those separately from phone "
                      + "packages — or that the line's identity check (احراز هویت) is "
                      + "unfinished. Settle that with the carrier first."))
        } else {
            rows.append(CheckItem(
                title: "The SIM's line answers at all",
                ok: false,
                detail: "Nothing came back from the router's own connection. Check "
                      + "that the SIM is seated and that data is on, then run the "
                      + "checks again."))
        }

        rows.append(CheckItem(
            title: "The VPN engine is installed",
            ok: provisioned,
            detail: provisioned
                ? "The router has the VPN software and its start-up service."
                : "Not installed yet. Open Setup and run the one-time installation."))

        guard provisioned else {
            checks = rows
            checksPassed = nil
            checking = false
            return
        }

        let probe = await RouterSSH.run(
            "/usr/bin/vpn awg status 2>/dev/null; echo '@@'; "
            + "ping -c2 -W3 -I awg0 1.1.1.1 >/dev/null 2>&1 && echo PING_OK || echo PING_FAIL; "
            + "echo '@@'; "
            + "curl -s -m 8 -o /dev/null -w '%{http_code}' --interface awg0 "
            + "https://api.ipify.org 2>/dev/null; echo; echo '@@'; "
            + "ifconfig awg0 2>/dev/null | grep -o 'inet addr:[0-9.]*' | head -1",
            timeout: 60)

        let sections = probe.output.components(separatedBy: "@@")
        let statusText = sections.count > 0 ? sections[0] : ""
        let pingText = sections.count > 1 ? sections[1] : ""
        let httpText = sections.count > 2 ? sections[2] : ""
        let ifText = sections.count > 3 ? sections[3] : ""

        let live = Self.parseStatus(statusText)
        let pingOK = pingText.contains("PING_OK")
        let httpOK = httpText.contains("200")
        let hasTunnelIP = ifText.contains("inet addr:")

        rows.append(CheckItem(
            title: "The tunnel is running",
            ok: live.daemonRunning,
            detail: live.daemonRunning
                ? "The tunnel software is running on the router."
                : "The tunnel is switched off. Use the switch on the Home screen."))

        rows.append(CheckItem(
            title: "Traffic is routed through the tunnel",
            ok: live.routeThroughTunnel,
            detail: live.routeThroughTunnel
                ? "The router's default route points into the tunnel."
                : "Traffic is going out directly. This is normal when the VPN is off."))

        let fresh = live.handshakeEpoch > 0
            && Date().timeIntervalSince1970 - Double(live.handshakeEpoch) < 180
        rows.append(CheckItem(
            title: "The server has answered recently",
            ok: fresh,
            detail: live.handshakeEpoch > 0
                ? "Last handshake \(live.handshakeText)."
                : "No handshake yet. The server may be down or the config key is wrong."))

        rows.append(CheckItem(
            title: "The tunnel carries real traffic",
            ok: pingOK && (httpOK || hasTunnelIP),
            detail: pingOK && httpOK
                ? "A ping and an HTTPS request both left through the tunnel."
                : pingOK
                ? "Ping worked. The HTTPS test did not — DNS may be blocked."
                : "Nothing came back through the tunnel. Try Restart, then test again."))

        rows.append(CheckItem(
            title: "The tunnel starts after a power cut",
            ok: live.bootEnabled,
            detail: live.bootEnabled
                ? "The tunnel service is enabled at boot."
                : "The service will not start by itself after a reboot."))

        let exitIsDifferent = !live.exitIP.isEmpty && live.exitIP != "—"
            && live.exitIP != carrier.wanIP
        rows.append(CheckItem(
            title: "Websites see a different address",
            ok: exitIsDifferent,
            detail: exitIsDifferent
                ? "Sites see \(live.exitIP); the SIM's own address is \(carrier.wanIP)."
                : "This could not be confirmed. The exit address did not come back."))

        checks = rows
        let passed = rows.filter(\.ok).count
        checksPassed = passed
        checksTotal = rows.count
        checking = false
        notice = passed == rows.count
            ? "All \(rows.count) checks passed. The VPN works."
            : "\(passed) of \(rows.count) checks passed. The red ones say what to do."
        await refresh()
    }

    // MARK: - Speed

    func measureSpeed() async {
        guard !measuring else { return }
        measuring = true
        notice = nil
        let result = await SpeedTest.run()
        measuring = false
        if let result {
            speed = result
            samples = [SpeedSample(label: vpnOn ? "Through VPN" : "Direct (no VPN)",
                                   result: result)]
        } else {
            notice = "The speed test could not finish. The line may be busy or blocked."
        }
    }

    func compareSpeed() async {
        guard !measuring, provisioned else { return }
        measuring = true
        notice = nil
        samples = []
        let wasOn = vpnOn

        if wasOn {
            _ = await RouterSSH.run("/usr/bin/vpn awg off", timeout: 90)
        }
        try? await Task.sleep(nanoseconds: 2_500_000_000)
        if let direct = await SpeedTest.run() {
            samples.append(SpeedSample(label: "Direct (no VPN)", result: direct))
        }

        let start = await RouterSSH.run("/usr/bin/vpn awg on", timeout: 120)
        if start.ok {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if let tunnelled = await SpeedTest.run() {
                samples.append(SpeedSample(label: "Through VPN", result: tunnelled))
            }
        }

        if !wasOn {
            _ = await RouterSSH.run("/usr/bin/vpn awg off", timeout: 90)
        }
        measuring = false
        if samples.count < 2 {
            notice = "The comparison did not finish. The tunnel was restored to its "
                   + "original state."
        }
        await refresh()
    }

    // MARK: - Radio & bands

    func loadBands() async {
        guard radioBusy == nil else { return }
        let panel = PanelClient(password: password)
        if let reply = try? await panel.command(161) {
            bandSettings = Self.parseBands(reply)
        }
    }

    func scanRadio() async {
        guard !scanningRadio else { return }
        scanningRadio = true
        defer { scanningRadio = false }
        notice = nil

        let panel = PanelClient(password: password)
        if let reply = try? await panel.command(161) {
            bandSettings = Self.parseBands(reply)
        }
        guard let reply = try? await panel.command(342) else {
            notice = "The scan did not answer. The mobile link may be busy; try again."
            return
        }
        let found = Self.parseCells(reply)
        guard !found.isEmpty else {
            let message = Self.text(reply["message"])
            notice = message == "507"
                ? "The scan timed out. Your connection is still up; try again."
                : "No cells came back this time. The router may have dropped the mobile link for a moment; scan again."
            return
        }
        cells = found.sorted { $0.generation == $1.generation ? $0.rsrp > $1.rsrp : $0.generation == "5G" }
        scannedAt = Date()
    }

    func bestCell(_ generation: String) -> RadioCell? {
        cells.filter { $0.generation == generation }.max { $0.rsrp < $1.rsrp }
    }

    func restoreAutomaticBands() async {
        guard radioBusy == nil, !tuningRadio else { return }
        radioBusy = "Putting every band back…"
        defer { radioBusy = nil }
        do {
            try await applyBandLock(lte: nil, nr: nil)
            notice = "The router chooses its own bands again. That is the normal setting."
        } catch {
            notice = error.localizedDescription
        }
    }

    func pinToCurrentBands() async {
        guard radioBusy == nil, !tuningRadio else { return }
        let lte = bestCell("4G")?.bandNumber
        let nr = bestCell("5G")?.bandNumber
        guard lte != nil || nr != nil else {
            notice = "Scan first — there is nothing to pin to yet."
            return
        }
        radioBusy = "Pinning the router to the bands it is using…"
        defer { radioBusy = nil }
        do {
            try await applyBandLock(lte: lte, nr: nr)
            notice = "Pinned to \(Self.bandNames(lte: lte, nr: nr)). Your Wi-Fi is unaffected; the mobile link reconnects by itself."
        } catch {
            notice = error.localizedDescription
        }
    }

    func tuneRadio() async {
        guard !tuningRadio, !scanningRadio else { return }
        tuningRadio = true
        tuneLog = []
        tuneSamples = []
        tuneVerdict = nil
        notice = nil
        defer { tuningRadio = false }

        tuneLog.append("Looking at the cell towers the router can see…")
        await scanRadio()
        guard !cells.isEmpty else {
            tuneLog.append("No cells were visible, so there is nothing to pin to. Nothing was changed.")
            tuneVerdict = "The scan found no cells. Try again when the mobile signal is back."
            return
        }

        let lte = bestCell("4G")?.bandNumber
        let nr = bestCell("5G")?.bandNumber
        let names = Self.bandNames(lte: lte, nr: nr)
        tuneLog.append("Best cells right now: \(names).")

        if bandSettings.isLocked {
            tuneLog.append("The router was pinned before this test. Putting it back on automatic so the test starts from normal.")
            do {
                try await applyBandLock(lte: nil, nr: nil)
            } catch {
                tuneVerdict = "Could not return the router to automatic, so the test stopped: \(error.localizedDescription)"
                return
            }
            _ = await waitForRegistration(seconds: 75)
        }

        tuneLog.append("Measuring with every band allowed (about 8 MB)…")
        guard let automatic = await SpeedTest.run(bytes: 8_000_000) else {
            tuneLog.append("The measurement failed.")
            tuneVerdict = "The first speed test did not finish, so nothing was pinned. The router is on automatic."
            return
        }
        tuneSamples.append(SpeedSample(label: "Automatic (all bands)", result: automatic))
        tuneLog.append("Automatic: \(Self.speedText(automatic)).")

        guard lte != nil || nr != nil else {
            tuneVerdict = "The router's band could not be identified, so nothing was pinned. Automatic stays on."
            return
        }

        tuneLog.append("Pinning to \(names)…")
        do {
            try await applyBandLock(lte: lte, nr: nr)
        } catch {
            tuneLog.append("The router refused the lock.")
            tuneVerdict = "The router refused the band lock, so it stays on automatic. Nothing else changed."
            return
        }

        tuneLog.append("Waiting for it to reconnect on the pinned band…")
        if !(await waitForRegistration(seconds: 90)) {
            tuneLog.append("It did not come back on the pinned band in time.")
            _ = try? await applyBandLock(lte: nil, nr: nil)
            tuneVerdict = "Pinning did not reconnect, so the router was put back on automatic. On this SIM, a band lock would cost you the connection."
            return
        }

        tuneLog.append("Measuring again on the pinned band…")
        guard let pinned = await SpeedTest.run(bytes: 8_000_000) else {
            tuneLog.append("The pinned measurement failed.")
            _ = try? await applyBandLock(lte: nil, nr: nil)
            tuneVerdict = "The second speed test did not finish, so the router was put back on automatic. Not worth risking the link for an unproven gain."
            return
        }
        tuneSamples.append(SpeedSample(label: "Pinned to \(names)", result: pinned))
        tuneLog.append("Pinned: \(Self.speedText(pinned)).")

        let gain = automatic.mbps > 0
            ? (pinned.mbps - automatic.mbps) / automatic.mbps * 100 : 0
        if pinned.mbps > automatic.mbps * 1.08 {
            tuneLog.append("The pinned band wins — keeping it.")
            tuneVerdict = "Pinning is about \(Int(gain.rounded()))% faster (\(Self.speedText(pinned)) vs \(Self.speedText(automatic))). The router is staying on \(names)."
        } else {
            _ = try? await applyBandLock(lte: nil, nr: nil)
            tuneLog.append("No gain — put back on automatic.")
            if pinned.mbps < automatic.mbps * 0.92 {
                tuneVerdict = "Pinning was about \(Int(abs(gain).rounded()))% slower, so the router is back on automatic. A stronger signal does not always mean more speed."
            } else {
                tuneVerdict = "No real difference (\(Self.speedText(pinned)) vs \(Self.speedText(automatic))), so the router is back on automatic. When pinning buys nothing, automatic is the safer setting."
            }
        }
    }

    /// One press: measure the carrier's own fast lane against the band the
    /// router picked by itself, and keep the winner. Every dead end restores
    /// the router rather than leaving it on an unproven lock.
    func optimizeCarrier() async {
        guard !tuningRadio, !scanningRadio, radioBusy == nil else { return }
        tuningRadio = true
        tuneLog = []
        tuneSamples = []
        tuneVerdict = nil
        notice = nil
        defer { tuningRadio = false }

        let profile = CarrierProfile.of(carrier)
        tuneLog.append("Optimising for \(profile.name). \(profile.fastLane)")

        await scanRadio()
        guard !cells.isEmpty else {
            tuneLog.append("No cells were visible.")
            tuneVerdict = "The scan found no cells, so nothing was measured and nothing was changed."
            return
        }
        let seen4 = cells.filter { $0.generation == "4G" }
        let seen5 = cells.filter { $0.generation == "5G" }
        guard let anchor = seen4.max(by: { $0.rsrp < $1.rsrp }),
              let anchorBand = anchor.bandNumber else {
            tuneLog.append("No usable 4G cell was visible.")
            tuneVerdict = "Without a 4G anchor nothing can be pinned safely, so the "
                        + "router stays on automatic."
            return
        }
        let nrCell = seen5.max { $0.rsrp < $1.rsrp }
        let nrBand = nrCell?.bandNumber
        tuneLog.append("Visible now: \(anchor.bandLabel) at \(anchor.rsrp) dBm"
            + (nrCell.map { ", \($0.bandLabel) at \($0.rsrp) dBm" }
               ?? ", no 5G cell"))

        // Plans come from the carrier profile, filtered by bands the radio can
        // actually hear — a band with no cell on it is never one of them.
        struct Plan { let label: String; let lte: Int?; let nr: Int? }
        var plans: [Plan] = []
        if let nrBand {
            plans.append(Plan(label: "\(anchor.bandLabel) + n\(nrBand)",
                              lte: anchorBand, nr: nrBand))
            plans.append(Plan(label: "\(anchor.bandLabel) only (5G off)",
                              lte: anchorBand, nr: nil))
        } else {
            plans.append(Plan(label: "\(anchor.bandLabel) only",
                              lte: anchorBand, nr: nil))
        }
        let seenBands4 = Set(seen4.compactMap { $0.bandNumber })
        let seenBands5 = Set(seen5.compactMap { $0.bandNumber })
        if let preferred4 = profile.lteBands.first(where: { seenBands4.contains($0) }),
           let preferred5 = profile.nrBands.first(where: { seenBands5.contains($0) }),
           !plans.contains(where: { $0.lte == preferred4 && $0.nr == preferred5 }) {
            plans.append(Plan(label: "Band \(preferred4) + n\(preferred5) (carrier pair)",
                              lte: preferred4, nr: preferred5))
        }
        plans = Array(plans.prefix(3))

        // Honest numbers need the tunnel out of the way.
        let hadTunnel = vpnOn
        if hadTunnel {
            tuneLog.append("Turning the VPN off while measuring; it comes back at the end.")
            await turnOff()
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }

        if bandSettings.isLocked {
            tuneLog.append("The router was pinned before this test; returning it to automatic first.")
            _ = try? await applyBandLock(lte: nil, nr: nil)
            _ = await waitForRegistration(seconds: 75)
        }

        tuneLog.append("Measuring with every band allowed (about 8 MB)…")
        guard let automatic = await SpeedTest.run(bytes: 8_000_000) else {
            if hadTunnel { await turnOn() }
            tuneVerdict = "The first measurement did not finish, so nothing was pinned. "
                        + "The router is on automatic."
            return
        }
        tuneSamples.append(SpeedSample(label: "Automatic (all bands)", result: automatic))
        tuneLog.append("Automatic: \(Self.speedText(automatic)).")

        var best: (label: String, lte: Int?, nr: Int?, result: SpeedResult)?
        for plan in plans {
            tuneLog.append("Pinning to \(plan.label)…")
            do {
                try await applyBandLock(lte: plan.lte, nr: plan.nr)
            } catch {
                tuneLog.append("The router refused that lock; going on to the next one.")
                _ = try? await applyBandLock(lte: nil, nr: nil)
                continue
            }
            guard await waitForRegistration(seconds: 90) else {
                tuneLog.append("It did not come back on \(plan.label); skipping it.")
                _ = try? await applyBandLock(lte: nil, nr: nil)
                _ = await waitForRegistration(seconds: 60)
                continue
            }
            guard let result = await SpeedTest.run(bytes: 8_000_000) else {
                tuneLog.append("The measurement on \(plan.label) failed; skipping it.")
                _ = try? await applyBandLock(lte: nil, nr: nil)
                _ = await waitForRegistration(seconds: 60)
                continue
            }
            tuneSamples.append(SpeedSample(label: plan.label, result: result))
            tuneLog.append("\(plan.label): \(Self.speedText(result)).")
            if result.mbps > (best?.result.mbps ?? 0) {
                best = (plan.label, plan.lte, plan.nr, result)
            }
            _ = try? await applyBandLock(lte: nil, nr: nil)
            _ = await waitForRegistration(seconds: 60)
        }

        var kept = false
        if let best, best.result.mbps > automatic.mbps * 1.08 {
            do {
                try await applyBandLock(lte: best.lte, nr: best.nr)
                if await waitForRegistration(seconds: 90) {
                    kept = true
                    tuneLog.append("Keeping \(best.label).")
                    let gain = (best.result.mbps - automatic.mbps) / automatic.mbps * 100
                    tuneVerdict = "\(best.label) is about \(Int(gain.rounded()))% faster "
                        + "(\(Self.speedText(best.result)) vs \(Self.speedText(automatic))), "
                        + "so the router is staying on it. A pin lasts until the tower "
                        + "or your location changes — press Optimize again then."
                }
            } catch {
                tuneLog.append("The router refused to keep the winner.")
            }
        }
        if !kept {
            _ = try? await applyBandLock(lte: nil, nr: nil)
            tuneLog.append("No lock beat automatic, so the router is back on every band.")
            tuneVerdict = "Automatic was as good as or better than every lock this "
                + "time, so the router stays on automatic. That is normal on "
                + "\(profile.name): the network already combines the bands it wants. "
                + "\(profile.warning)"
        }

        if hadTunnel {
            tuneLog.append("Turning the VPN back on…")
            await turnOn()
        }
    }

    private func applyBandLock(lte: Int?, nr: Int?) async throws {
        let all4 = bandSettings.all4g.isEmpty ? "7A0880800D5" : bandSettings.all4g
        let all5 = bandSettings.all5g.isEmpty ? "3000000001A0080800D5" : bandSettings.all5g
        let extra: [String: Any] = [
            "band4gRadio": lte == nil ? "0" : "1",
            "band5gRadio": nr == nil ? "0" : "1",
            "lock4gBand": lte.map { BandPlan.mask(bands: [$0]) } ?? all4,
            "lock5gBand": nr.map { BandPlan.mask(bands: [$0]) } ?? all5,
        ]
        let panel = PanelClient(password: password)
        _ = try await panel.command(161, extra: extra, method: "POST")
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        if let reply = try? await PanelClient(password: password).command(161) {
            bandSettings = Self.parseBands(reply)
        } else {
            bandSettings.lock4g = lte != nil
            bandSettings.lock5g = nr != nil
        }
    }

    private func waitForRegistration(seconds: Int) async -> Bool {
        let deadline = Date().addingTimeInterval(Double(seconds))
        var goodPolls = 0
        while Date() < deadline {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            let panel = PanelClient(password: password)
            guard let reply = try? await panel.command(113) else {
                goodPolls = 0
                continue
            }
            let type = Self.text(reply["network_type_str"])
            let level = Int(Self.text(reply["signal_lvl"])) ?? 0
            if !type.isEmpty && level > 0 {
                goodPolls += 1
                if goodPolls >= 2 { return true }
            } else {
                goodPolls = 0
            }
        }
        return false
    }

    private static func parseBands(_ reply: [String: Any]) -> BandSettings {
        var settings = BandSettings()
        settings.lock4g = text(reply["band_4g_switch"]) == "1"
        settings.lock5g = text(reply["band_5g_switch"]) == "1"
        settings.all4g = text(reply["all_band_4g"])
        settings.all5g = text(reply["all_band_5g"])
        settings.mask4g = text(reply["band_4g_mask"])
        settings.mask5g = text(reply["band_5g_mask"])
        return settings
    }

    private static func parseCells(_ reply: [String: Any]) -> [RadioCell] {
        func list(_ key: String) -> [String] {
            text(reply[key]).split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
        }
        func number(_ raw: String) -> Int? {
            guard let value = Double(raw.filter { "0123456789.-".contains($0) })
            else { return nil }
            return Int(value)
        }
        var found: [RadioCell] = []
        let p4 = list("pcid_4g"), r4 = list("rsrp_4g"), e4 = list("earfcn_4g")
        for index in 0..<p4.count where index < r4.count && index < e4.count {
            guard !p4[index].isEmpty, let rsrp = number(r4[index]),
                  let earfcn = number(e4[index]) else { continue }
            found.append(RadioCell(generation: "4G", pci: p4[index],
                                   earfcn: earfcn, rsrp: rsrp))
        }
        let p5 = list("pcid_5g"), r5 = list("rsrp_5g"), e5 = list("earfcn_5g")
        for index in 0..<p5.count where index < r5.count && index < e5.count {
            guard !p5[index].isEmpty, let rsrp = number(r5[index]),
                  let earfcn = number(e5[index]) else { continue }
            found.append(RadioCell(generation: "5G", pci: p5[index],
                                   earfcn: earfcn, rsrp: rsrp))
        }
        return found
    }

    static func text(_ value: Any?) -> String {
        if let value = value as? String {
            return value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let value = value as? NSNumber { return value.stringValue }
        return ""
    }

    static func bandNames(lte: Int?, nr: Int?) -> String {
        var parts: [String] = []
        if let lte { parts.append("4G Band \(lte)") }
        if let nr { parts.append("5G n\(nr)") }
        return parts.isEmpty ? "no cell" : parts.joined(separator: " + ")
    }

    static func speedText(_ result: SpeedResult) -> String {
        String(format: "%.1f Mbps", result.mbps)
    }

    // MARK: - Setup

    /// Pairs this Mac's SSH key with a router that already has the VPN engine
    /// installed. Takes ~5 seconds and never reinstalls router binaries.
    func pairThisMac() async {
        guard !setupRunning else { return }
        setupRunning = true
        setupFinished = false
        setupLog = []
        notice = nil
        attemptedAutoPair = true
        let provisioner = Provisioner(
            password: password,
            server: server,
            publish: { [weak self] line in
                guard let self else { return }
                self.setupLog.append(line)
            })
        do {
            let hasEngine = try await provisioner.pairKeyOnly()
            setupFinished = hasEngine
            notice = hasEngine
                ? "Connected this Mac to the router."
                : "This Mac's key is installed. Run Install the VPN engine to finish."
        } catch {
            setupLog.append("Stopped: \(error.localizedDescription)")
            notice = error.localizedDescription
        }
        setupRunning = false
        await refresh()
    }

    func runSetup() async {
        guard !setupRunning else { return }
        setupRunning = true
        setupFinished = false
        setupLog = []
        notice = nil
        let provisioner = Provisioner(
            password: password,
            server: server,
            publish: { [weak self] line in
                guard let self else { return }
                self.setupLog.append(line)
            })
        do {
            try await provisioner.provision()
            setupLog.append("Setup finished.")
            setupFinished = true
            notice = "The router is ready. Add a VPN config next."
        } catch {
            setupLog.append("Stopped: \(error.localizedDescription)")
            notice = error.localizedDescription
        }
        setupRunning = false
        await refresh()
    }

    /// Maintenance works only through an already paired, authorized local connection.
    var canManageEngine: Bool {
        sshPaired && reach == .reachable && !setupRunning && !repairingWebApp && busy == nil
    }

    func uninstallEngine() async {
        guard canManageEngine, provisioned else { return }
        setupRunning = true
        setupLog = []
        notice = nil
        let script = AppResources.routerDirectory.appendingPathComponent("uninstall.sh")
        let remote = "/tmp/zlt-remove-" + UUID().uuidString.lowercased()
        let sent = await RouterSSH.scp(script, to: remote)
        if sent.ok {
            let run = await RouterSSH.run("sh '\(remote)'; rc=$?; rm -f '\(remote)'; exit $rc",
                                          timeout: 125)
            setupLog.append(run.trimmed)
            if run.ok && run.output.contains("ZLT_UNINSTALLED") {
                notice = "VPN engine removed. Your profiles are still on the router."
            } else {
                notice = "Uninstall could not be verified. " + run.trimmed
            }
        } else {
            notice = "Could not send the uninstall utility to the router. Nothing was removed."
        }
        setupRunning = false
        await refresh()
    }

    func reinstallPairedEngine() async {
        guard canManageEngine, provisioned || engineRemoved else { return }
        setupRunning = true
        setupLog = []
        notice = nil
        do {
            guard let ip = LocalAddress.onRouterLAN() else {
                throw ZLTError("Connect this Mac to the X28 Wi-Fi or a LAN port first.")
            }
            if !engineRemoved {
                let check = await RouterSSH.run("/usr/bin/vpn power version", timeout: 10)
                guard check.ok && ["6", "7"].contains(check.trimmed) else {
                    throw ZLTError("Repair VPN Controls first so the engine can be stopped safely.")
                }
                let stop = await RouterSSH.run("/usr/bin/vpn power off", timeout: 115)
                guard stop.ok else { throw ZLTError("Reinstall stopped before changing files: " + stop.trimmed) }
            }
            try server.start()
            defer { server.stop() }
            let base = "http://\(ip):\(server.port)"
            let remote = "/tmp/zlt-reinstall-" + UUID().uuidString.lowercased()
            let sent = await RouterSSH.scp(AppResources.routerDirectory.appendingPathComponent("install.sh"),
                                          to: remote)
            guard sent.ok else { throw ZLTError("Could not send the installer. No engine files were changed.") }
            let res = await RouterSSH.run(
                "sh '\(remote)' '\(base)'; rc=$?; rm -f '\(remote)'; exit $rc",
                timeout: 750)
            setupLog.append(res.trimmed)
            guard res.ok && res.output.contains("ZLT_INSTALL_OK") else {
                throw ZLTError("Reinstall was not verified. Your VPN profiles were kept. See the setup log.")
            }
            notice = "VPN engine reinstalled. It stays off until you turn it on."
        } catch {
            setupLog.append(error.localizedDescription)
            notice = error.localizedDescription
        }
        setupRunning = false
        await refresh()
    }

    func clearSetupLog() { setupLog = [] }
}

enum AppResources {
    static var routerDirectory: URL {
        if let bundled = Bundle.main.resourceURL?
            .appendingPathComponent("router", isDirectory: true),
           FileManager.default.fileExists(atPath: bundled.path) {
            return bundled
        }
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/router", isDirectory: true)
    }
}

enum SpeedTest {
    /// Measures through the network interface that reaches the router, so a
    /// band test reflects the X28's link even if the Mac's default route is
    /// somewhere else. Falls back to the ordinary route if that fails.
    static func run(bytes: Int = 10_000_000) async -> SpeedResult? {
        if let interface = await routerInterface(),
           let result = await throughInterface(interface, bytes: bytes) {
            return result
        }
        guard let url = URL(string:
            "https://speed.cloudflare.com/__down?bytes=\(bytes)") else { return nil }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 60
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.connectionProxyDictionary = [:]
        let session = URLSession(configuration: config)
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let started = Date()
        do {
            let (data, _) = try await session.data(for: request)
            let seconds = Date().timeIntervalSince(started)
            guard data.count > 100_000, seconds > 0 else { return nil }
            return SpeedResult(bytes: data.count, seconds: seconds)
        } catch {
            return nil
        }
    }

    private static func routerInterface() async -> String? {
        let reply = await Shell.run("/sbin/route",
                                    ["-n", "get", RouterSSH.host], timeout: 5)
        for line in reply.output.split(separator: "\n") {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("interface:") {
                let name = text.replacingOccurrences(of: "interface:", with: "")
                    .trimmingCharacters(in: .whitespaces)
                return name.isEmpty ? nil : name
            }
        }
        return nil
    }

    private static func throughInterface(_ interface: String,
                                         bytes: Int) async -> SpeedResult? {
        guard let url = URL(string:
            "https://speed.cloudflare.com/__down?bytes=\(bytes)") else { return nil }
        let reply = await Shell.run("/usr/bin/curl", [
            "-sS", "-L", "--interface", interface, "--max-time", "90",
            "-o", "/dev/null", "-w", "%{size_download} %{time_total}",
            url.absoluteString,
        ], timeout: 100)
        let parts = reply.output.split(separator: " ")
        guard reply.ok, parts.count >= 2,
              let size = Int(parts[parts.count - 2]),
              let seconds = Double(parts[parts.count - 1]),
              size > bytes / 2, seconds > 0 else { return nil }
        return SpeedResult(bytes: size, seconds: seconds)
    }
}
