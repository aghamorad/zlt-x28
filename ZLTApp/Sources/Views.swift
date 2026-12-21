import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum SidebarSection: String, CaseIterable, Identifiable {
    case home, vpn, radio, setup, carrier, sms, health, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .vpn: return "VPN"
        case .radio: return "Radio & bands"
        case .setup: return "Router setup"
        case .carrier: return "SIM & carrier"
        case .sms: return "SMS inbox"
        case .health: return "Health"
        case .about: return "What it does"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house"
        case .vpn: return "lock.shield"
        case .radio: return "dot.radiowaves.left.and.right"
        case .setup: return "gearshape"
        case .carrier: return "antenna.radiowaves.left.and.right"
        case .sms: return "message"
        case .health: return "stethoscope"
        case .about: return "info.circle"
        }
    }
}

// MARK: - Root

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selection: SidebarSection? = .home
    @State private var showUpdateAlert = false
    @State private var promptedVersion = ""

    var body: some View {
        NavigationSplitView {
            // Plain buttons, not a List: a sidebar List treats its section header
            // as a collapsible outline row, so an arrow key can fold the whole
            // sidebar away and row clicks can miss the selection.
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ZLT X28")
                            .font(.caption).fontWeight(.semibold)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.top, 16)
                            .padding(.bottom, 8)
                        ForEach(SidebarSection.allCases) { item in
                            SidebarRow(item: item, selected: selection == item) {
                                selection = item
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                }
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        BenignMonsterSignature()
                        Spacer()
                        Button {
                            Task { await model.checkForUpdate() }
                        } label: {
                            Text("v\(model.appVersion)")
                                .font(.system(size: 7.5, weight: .regular))
                                .foregroundStyle(.secondary.opacity(0.27))
                        }
                        .buttonStyle(.plain)
                        .help("Check GitHub for a newer version")
                    }
                    updateLine
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .background(Theme.paper)
            .navigationSplitViewColumnWidth(min: 205, ideal: 220, max: 280)
        } detail: {
            page
                .frame(minWidth: 600, minHeight: 480)
        }
        .tint(Theme.amber)
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                if let busy = model.busy {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(busy).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Button {
                    Task { await model.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("Read the router again")
                .disabled(model.setupRunning)
            }
        }
        .overlay(alignment: .bottom) {
            if let notice = model.notice, !notice.isEmpty {
                NoticeToast(text: notice) { model.notice = nil }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 18)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeInOut(duration: 0.18), value: model.notice)
        .task {
            await model.checkForUpdate()
        }
        .onChange(of: model.update) { newState in
            if case .available(let ver, _, _, _, _, _) = newState, promptedVersion != ver {
                promptedVersion = ver
                showUpdateAlert = true
            }
        }
        .alert("A New ZLT X28 Update is Ready", isPresented: $showUpdateAlert) {
            Button("Update & Install") {
                showUpdateAlert = false
                Task { await model.installUpdate() }
            }
            Button("Later", role: .cancel) {
                showUpdateAlert = false
            }
        } message: {
            if case .available(let ver, _, _, _, _, _) = model.update {
                Text("ZLT X28 v\(ver) is ready (you are on v\(model.appVersion)). Press Update & Install to download, verify, and reopen automatically — no GitHub needed.")
            } else {
                Text("A newer version of ZLT X28 is ready to install automatically.")
            }
        }
    }

    private struct SidebarRow: View {
        let item: SidebarSection
        let selected: Bool
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                Label(item.title, systemImage: item.icon)
                    .font(.system(size: 15, weight: selected ? .semibold : .regular))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 12)
                    .contentShape(Rectangle())
                    .background(
                        RoundedRectangle(cornerRadius: 5)
                            .fill(selected ? Theme.raised : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5)
                            .strokeBorder(selected ? Theme.hairline : Color.clear)
                    )
                    .foregroundStyle(selected ? Theme.amber : Theme.ink.opacity(0.82))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private var page: some View {
        switch selection ?? .home {
        case .home: HomeView(section: $selection)
        case .vpn: VPNView()
        case .radio: RadioView()
        case .setup: SetupView(section: $selection)
        case .carrier: CarrierView()
        case .sms: SMSView()
        case .health: HealthView()
        case .about: ScopeView()
        }
    }

    /// One short line, only when there is something to say. Silence is the
    /// right answer for "I have not checked", not a permanent "up to date".
    @ViewBuilder private var updateLine: some View {
        switch model.update {
        case .idle:
            EmptyView()
        case .checking:
            HStack(spacing: 5) {
                ProgressView().controlSize(.mini)
                Text("Checking GitHub…").font(.caption2).foregroundStyle(.secondary)
            }
        case .upToDate(let note):
            Text(note)
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        case .available(_, let label, _, _, _, _):
            Button {
                Task { await model.installUpdate() }
            } label: {
                Label(label, systemImage: "arrow.down.circle.fill")
                    .font(.caption2)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.amber)
            .help("Download, verify, and install the update right inside the app")
        case .updating(let status):
            HStack(spacing: 5) {
                ProgressView().controlSize(.mini)
                Text(status).font(.caption2).foregroundStyle(.secondary)
            }
        case .failed(let message):
            Text(message)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Binding var section: SidebarSection?

    var body: some View {
        PageScroll {
            PageHeader(title: "ZLT X28",
                       subtitle: "Your home internet, with one switch that matters.")

            hero

            if model.reach == .reachable && model.provisioned {
                quickActionsRow
            }

            if model.reach == .unreachable {
                InfoBox(title: "This Mac cannot see the router",
                        text: "The app talks to the router at 192.168.70.1. Join the X28's "
                            + "Wi-Fi (or plug into one of its LAN ports), then press the "
                            + "refresh button. If you are already on its Wi-Fi, the router "
                            + "may still be starting — give it a minute.",
                        icon: "wifi.exclamationmark")
            }

            if !model.provisioned && model.reach == .reachable {
                setupBanner
            }

            HStack(alignment: .top, spacing: 16) {
                routerCard
                simCard
            }

            phoneCard

            InfoBox(title: "What the switch actually does",
                    text: "On uses the selected profile. Off returns connected devices to "
                        + "the mobile carrier. If a VPN drops on its own, the kill switch "
                        + "setting still applies. This switch never changes your SIM or Wi-Fi settings.")
        }
    }

    private var phoneCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Open on your phone").font(.headline)
                    Spacer()
                    if model.webAppReady == false {
                        Chip(text: "Not on the router", color: .orange)
                    }
                }
                Text("The router serves its own page at 192.168.70.1/zlt.html — "
                     + "any phone, tablet or TV browser on this Wi-Fi can open it. "
                     + "Nothing to install, and it keeps working when this Mac is off.")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    Button {
                        model.openWebApp()
                    } label: {
                        Label("Open web app", systemImage: "safari")
                    }
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("http://192.168.70.1/zlt.html",
                                                       forType: .string)
                        model.notice = "Address copied. Paste it into your phone's browser."
                    } label: {
                        Label("Copy address", systemImage: "doc.on.doc")
                    }
                    if model.webAppReady == false {
                        Button {
                            Task { await model.repairWebApp() }
                        } label: {
                            Label("Put it back", systemImage: "arrow.down.to.line")
                        }
                    }
                    Spacer()
                }
                .disabled(model.busy != nil || !model.provisioned)

                if model.webAppReady == false {
                    Text("A firmware update erases the router's web folder. Press "
                         + "Put it back — the app copies the page again in a few seconds.")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
        }
    }

    private var hero: some View {
        let text = heroText()
        return VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(text.title)
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                    Text(text.detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 8) {
                    Button {
                        Task {
                            if model.vpnCanTurnOff { await model.turnOff() } else { await model.turnOn() }
                        }
                    } label: {
                        Label(model.vpnCanTurnOff ? "Turn VPN Off" : "Turn VPN On",
                              systemImage: model.vpnCanTurnOff ? "power" : "lock.shield.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(minWidth: 150, minHeight: 46)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(model.vpnCanTurnOff ? Theme.brick : Theme.amber)
                    .disabled(!model.provisioned || model.reach != .reachable
                              || model.busy != nil || model.setupRunning)
                    .help(model.provisioned ? "Turn the VPN on or off"
                                            : "Set up the router first")
                }
            }

            Rectangle().fill(Theme.hairline).frame(height: 1)

            HStack(spacing: 26) {
                miniStat(label: "Router",
                         value: model.reachWord,
                         ok: model.reach == .reachable)
                miniStat(label: model.vpnCanTurnOff ? "VPN Profile" : "Selected Profile",
                         value: model.activeLabel,
                         ok: model.activeLabel != "—" && model.activeLabel != "None")
                miniStat(label: "Last check",
                         value: model.lastRefresh.map(Self.timeText) ?? "—",
                         ok: model.lastRefresh != nil)
                Spacer(minLength: 0)
                Button { section = .vpn } label: {
                    Label("Profiles", systemImage: "list.bullet")
                }
                .buttonStyle(.borderless)
                .disabled(!model.provisioned)
            }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(Theme.hairline))
    }

    private func heroText() -> (title: String, detail: String) {
        if model.reach == .checking {
            return ("Looking for the router",
                    "Asking 192.168.70.1 for an answer. Nothing is wrong yet — the app "
                    + "has simply not heard back.")
        }
        if model.reach == .unreachable {
            return ("Can't see the router",
                    "Connect this Mac to the X28's Wi-Fi, then press refresh.")
        }
        if model.panelAuthFailed {
            return ("Admin password needed",
                    model.routerAlreadySetUp
                    ? "The router is already set up, but it rejected the stored admin password. "
                      + "Enter it in Router setup to connect this Mac."
                    : "The router answered, but rejected the admin password. "
                      + "Enter it in Router setup.")
        }
        if !model.provisioned {
            if model.routerAlreadySetUp {
                return ("Connect this Mac",
                        "The router's VPN is already set up. This Mac just needs its own "
                        + "access key — about 5 seconds, nothing on the router is reinstalled.")
            }
            return ("Not set up yet",
                    "The switch needs one short setup step before it can work. "
                    + "It takes about a minute.")
        }
        if model.vpnOn {
            return ("VPN is on",
                    "Every device on this Wi-Fi is going out through "
                    + "\(model.activeLabel). Exit address \(model.activeExitIP).")
        }
        if model.vpnCanTurnOff {
            return ("VPN is not connected", "The router is still set to use the VPN. Turn it off to return to the carrier.")
        }
        return ("VPN is off",
                "Traffic goes straight out through \(model.carrier.shortOperator). "
                + "Flip the switch to route it through the VPN.")
    }

    private var toggle: Binding<Bool> {
        Binding(
            get: { model.vpnCanTurnOff },
            set: { value in
                Task {
                    if value { await model.turnOn() } else { await model.turnOff() }
                }
            })
    }

    private func miniStat(label: String, value: String, ok: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                StatusDot(ok: ok)
                Text(value).font(.callout.weight(.medium)).lineLimit(1)
            }
        }
    }

    private var quickActionsRow: some View {
        HStack(spacing: 0) {
            quickButton(title: "Switch or Paste VPN", icon: "lock.shield") {
                section = .vpn
            }
            Rectangle().fill(Theme.hairline).frame(width: 1)
            quickButton(title: "Carrier & Speed", icon: "antenna.radiowaves.left.and.right") {
                section = .carrier
            }
            Rectangle().fill(Theme.hairline).frame(width: 1)
            quickButton(title: "Check Connection", icon: "stethoscope") {
                section = .health
            }
        }
        .frame(height: 52)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .strokeBorder(Theme.hairline))
    }

    private func quickButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.amber)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var setupBanner: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: model.routerAlreadySetUp ? "key.horizontal" : "wand.and.stars")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.amber)
            VStack(alignment: .leading, spacing: 6) {
                Text(model.routerAlreadySetUp
                     ? "This router is already set up"
                     : "One-time setup")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(model.routerAlreadySetUp
                     ? (model.panelAuthFailed
                        ? "Your VPN is already running on the router, so the browser page works. "
                          + "Enter the router's admin password once so this Mac can add its own access key."
                        : "Your VPN is already running on the router (that's why the browser page works). "
                          + "This Mac just needs its own access key added — nothing is reinstalled.")
                     : "This app has not prepared the router yet. Setup installs the VPN "
                       + "engine and is safe to repeat. It does not flash firmware or "
                       + "change your internet settings.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            HStack(spacing: 8) {
                if model.routerAlreadySetUp {
                    Button("Open in browser") { model.openWebApp() }
                        .buttonStyle(.bordered)
                    if model.panelAuthFailed {
                        Button("Enter password") { section = .setup }
                            .buttonStyle(.borderedProminent)
                            .tint(Theme.amber)
                    } else {
                        Button("Connect this Mac") { Task { await model.pairThisMac() } }
                            .buttonStyle(.borderedProminent)
                            .tint(Theme.amber)
                            .disabled(model.setupRunning || model.busy != nil)
                    }
                } else {
                    Button("Open setup") { section = .setup }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.amber)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .strokeBorder(Theme.hairline))
    }

    private var routerCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Router").font(.headline)
                InfoRow(label: "Name", value: model.carrier.model)
                InfoRow(label: "Firmware", value: model.carrier.firmware)
                InfoRow(label: "Up time", value: model.carrier.uptime)
                InfoRow(label: "Temperature", value: model.carrier.temperature)
            }
        }
    }

    private var simCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("SIM").font(.headline)
                InfoRow(label: "Operator", value: model.carrier.shortOperator)
                HStack {
                    Text("Signal").foregroundStyle(.secondary)
                    Spacer()
                    SignalBars(level: model.carrier.signalLevel)
                }
                .font(.callout)
                InfoRow(label: "Network", value: model.carrier.networkType)
                InfoRow(label: "Internet address", value: model.carrier.wanIP)
            }
        }
    }

    private static func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

// MARK: - VPN

struct VPNView: View {
    @EnvironmentObject private var model: AppModel
    @State private var pendingRemoval: ConfigEntry?
    @State private var pendingLinkRemoval: LinkEntry?
    @State private var confirmRestart = false
    @State private var pasted = ""
    @State private var isDropTarget = false
    @State private var selection: Set<String> = []
    @State private var selectAnchor: String?
    @State private var renaming: ConfigEntry?
    @State private var confirmBulkDelete = false
    @State private var showPasteSheet = false
    @State private var showSubscriptionSheet = false
    @State private var pendingSubscriptionRemoval: SubscriptionEntry?
    @AppStorage("zlt.openGroups") private var openGroupsCSV = "local"
    @State private var splitUI = false
    @State private var killUI = false

    var body: some View {
        PageScroll {
            PageHeader(title: "VPN",
                       subtitle: "Pick how the router connects, then switch it on.")

            ScopeNote("This page only manages the tunnel. It does not change the SIM, "
                      + "the APN, the Wi-Fi, or the firmware. Switching config while the "
                      + "tunnel is on restarts it, and devices drop for a few seconds.")

            engineCard
            tunnelCard
            routingCard

            if isDropTarget {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.doc")
                    Text("Drop the .conf file to add it to the router")
                        .font(.callout.weight(.medium))
                    Spacer()
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Theme.amber.opacity(0.12)))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Theme.amber.opacity(0.45)))
            }

            switch model.engine {
            case .amnezia:
                configsCard

                InfoBox(title: "What is a config?",
                        text: "A small text file from whoever runs your VPN — your own "
                            + "AmneziaWG server, or a provider. It contains the server "
                            + "address and the keys that let the router connect. The router "
                            + "does the encrypting, so every phone, TV and laptop on the "
                            + "Wi-Fi is covered, not just this Mac.")

                InfoBox(title: "Where do I get one?",
                        text: "This app does not come with a server and does not connect you "
                            + "to anyone's. A config is the file that ends in .conf, and this "
                            + "engine takes plain WireGuard as well as AmneziaWG. Get one from "
                            + "a friend who shares their server, from a VPN provider — "
                            + "Windscribe, Mullvad, Proton and IVPN all hand out WireGuard "
                            + "files — or from a server you run yourself. Importing it here "
                            + "only copies the file to the router; nothing starts until you "
                            + "flip the switch.",
                        icon: "questionmark.circle")

            case .links:
                linksCard

                InfoBox(title: "What is a link?",
                        text: "A single line of text that starts with vless://, vmess://, "
                            + "trojan://, ss:// or hysteria2://. It carries the server "
                            + "address, the port and the password, all in one. Links are "
                            + "what V2Ray, Shadowrocket and most providers hand out — you "
                            + "can copy them from a subscription or a chat message and paste "
                            + "them here. The router turns each one into its own tunnel and "
                            + "sends the whole Wi-Fi through whichever one you pick. "
                            + "Right-click a row, or press the ⋯ button, for its actions.")

                InfoBox(title: "What is a subscription?",
                        text: "A subscription is one web address your provider gives you. "
                            + "Opening it returns a fresh list of links. Add it here once; "
                            + "the app downloads the list and adds every link it understands. "
                            + "Press Refresh whenever the provider changes your servers. "
                            + "A refresh adds new links and removes links this subscription "
                            + "dropped — it does not touch your other links or switch the VPN.")

                InfoBox(title: "Why is there a Test button?",
                        text: "A link can look fine and still be dead — the server moved, "
                            + "the traffic got blocked, or the subscription ran out. Test "
                            + "opens the link on the router and asks a website for a tiny "
                            + "file through it. If it gets an answer you see the delay and "
                            + "the speed; if it does not, the link is marked dead. Testing "
                            + "never changes which link the Wi-Fi is using.",
                        icon: "questionmark.circle")
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTarget) { providers in
            handleDrop(providers)
        }
        .sheet(item: $renaming) { entry in
            RenameConfigSheet(entry: entry)
                .environmentObject(model)
        }
        .sheet(isPresented: $showPasteSheet) {
            PasteConfigSheet()
                .environmentObject(model)
        }
        .sheet(isPresented: $showSubscriptionSheet) {
            AddSubscriptionSheet()
                .environmentObject(model)
        }
        .alert("Delete \(selection.count) configs?", isPresented: $confirmBulkDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                let names = model.configs.map(\.name).filter { selection.contains($0) }
                selection.removeAll()
                Task { await model.removeConfigs(names) }
            }
        } message: {
            Text("They are removed from the router for good, together with any older "
                 + "copies. If one is in use, the tunnel stops first.")
        }
        .alert("Delete this config?",
               isPresented: Binding(
                    get: { pendingRemoval != nil },
                    set: { if !$0 { pendingRemoval = nil } })) {
            Button("Cancel", role: .cancel) { pendingRemoval = nil }
            Button("Delete", role: .destructive) {
                let name = pendingRemoval?.name
                pendingRemoval = nil
                if let name { Task { await model.removeConfig(name) } }
            }
        } message: {
            Text("\(pendingRemoval?.name ?? "This config") is removed from the router "
                 + "for good, together with any older copies of it. If it is the one "
                 + "in use, the tunnel stops first. This cannot be undone.")
        }
        .alert("Delete this link?",
               isPresented: Binding(
                    get: { pendingLinkRemoval != nil },
                    set: { if !$0 { pendingLinkRemoval = nil } })) {
            Button("Cancel", role: .cancel) { pendingLinkRemoval = nil }
            Button("Delete", role: .destructive) {
                let name = pendingLinkRemoval?.name
                pendingLinkRemoval = nil
                if let name { Task { await model.removeLink(name) } }
            }
        } message: {
            Text("\(pendingLinkRemoval?.label ?? "This link") is removed from the router "
                 + "for good, together with any copy already sitting in its trash "
                 + "folder. If it is the one in use, the tunnel stops first. This "
                 + "cannot be undone.")
        }
        .alert("Delete this subscription?",
               isPresented: Binding(
                    get: { pendingSubscriptionRemoval != nil },
                    set: { if !$0 { pendingSubscriptionRemoval = nil } })) {
            Button("Cancel", role: .cancel) { pendingSubscriptionRemoval = nil }
            Button("Delete", role: .destructive) {
                let name = pendingSubscriptionRemoval?.name
                pendingSubscriptionRemoval = nil
                if let name { Task { await model.removeSubscription(name) } }
            }
        } message: {
            Text("\(pendingSubscriptionRemoval?.name ?? "This subscription") and every link "
                 + "it added are removed from the router. If one of those links is active, "
                 + "the tunnel stops first. Existing manual links stay.")
        }
        .alert("Restart the tunnel?", isPresented: $confirmRestart) {
            Button("Cancel", role: .cancel) {}
            Button("Restart") { Task { await model.restartTunnel() } }
        } message: {
            Text("Every device on the Wi-Fi will lose its connection for a few seconds "
                 + "while the tunnel comes back. Nothing on the router is changed.")
        }
    }

    // MARK: Engine

    private var routingCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Text("Routing").font(.headline)

                Toggle(isOn: $splitUI) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Send Iranian sites direct")
                        Text("Their traffic skips the tunnel and goes out the carrier, "
                             + "the way it does without a VPN. Everything else still "
                             + "uses the tunnel.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .disabled(model.busy != nil || !model.provisioned)
                .onChange(of: splitUI) { value in
                    guard value != model.status.splitOn else { return }
                    Task { await model.setSplitTunnel(value) }
                }

                Divider()

                Toggle(isOn: $killUI) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Kill switch")
                        Text("If the tunnel drops, the internet stops instead of "
                             + "falling back to the carrier. Iranian sites above stay "
                             + "reachable either way.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .disabled(model.busy != nil || !model.provisioned)
                .onChange(of: killUI) { value in
                    guard value != model.status.killOn else { return }
                    Task { await model.setKillSwitch(value) }
                }
            }
            .onAppear {
                splitUI = model.status.splitOn
                killUI = model.status.killOn
            }
            .onChange(of: model.status.splitOn) { splitUI = $0 }
            .onChange(of: model.status.killOn) { killUI = $0 }
        }
    }

    private var engineCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("How the router connects").font(.headline)
                Picker("", selection: $model.engine) {
                    ForEach(VPNEngine.allCases) { engine in
                        Text(engine.rawValue).tag(engine)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .disabled(model.busy != nil || model.setupRunning)

                Text(model.engine.blurb)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !model.provisioned {
                    Text("The engine installs with setup. Open Router setup to do that once.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Tunnel

    private var tunnelCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            StatusDot(ok: model.vpnOn)
                            Text(model.vpnOn ? "Tunnel is on" : (model.vpnCanTurnOff ? "Tunnel is not connected" : "Tunnel is off"))
                                .font(.title3.weight(.semibold))
                        }
                        Text(tunnelDetail)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { model.vpnCanTurnOff },
                        set: { value in
                            Task {
                                if value { await model.turnOn() }
                                else { await model.turnOff() }
                            }
                        }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.large)
                    .disabled(!model.provisioned || model.busy != nil
                              || model.setupRunning)
                }

                if model.provisioned {
                    Divider()
                    HStack(spacing: 24) {
                        if model.engine == .amnezia {
                            smallStat("Handshake", model.status.handshakeText)
                            smallStat("Traffic", model.status.trafficText)
                        } else {
                            smallStat("Active link", model.activeLinkLabel)
                            smallStat("Engine", !model.sb.running ? "Stopped"
                                      : model.sb.routed ? "Running"
                                      : "Up, not carrying traffic")
                        }
                        smallStat("Exit IP", model.engine == .amnezia
                                  ? model.status.exitIP : model.sb.exitIP)
                        Spacer()
                    }
                    HStack(spacing: 10) {
                        Button("Restart") {
                            confirmRestart = true
                        }
                        .disabled(model.busy != nil)
                        Button("Test the tunnel") {
                            Task { await model.testTunnel() }
                        }
                        .disabled(model.busy != nil || !model.vpnOn)
                        Spacer()
                        if model.engine == .amnezia, model.status.bootEnabled {
                            Chip(text: "Starts after a power cut", color: .green)
                        }
                        if model.engine == .links, model.sb.bootEnabled {
                            Chip(text: "Starts after a power cut", color: .green)
                        }
                    }
                } else {
                    Text(model.reach == .unreachable
                         ? "This Mac cannot see the router. Join the ZLT X28 Wi-Fi, then press refresh."
                         : (model.engineBusy
                            ? "The router has the engine installed but is not answering its "
                              + "full status right now. Press refresh in a moment."
                            : "The VPN engine is not installed yet. Open Router setup."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var tunnelDetail: String {
        if model.engine == .amnezia {
            return model.vpnOn
                ? "Using \(model.currentConfig). Traffic leaves through "
                  + "\(model.status.exitIP)."
                : "Traffic is going straight out through the mobile network."
        }
        if model.vpnOn {
            return "Using \(model.activeLinkLabel). Traffic leaves through \(model.sb.exitIP)."
        }
        if model.sb.running {
            return "The engine is up but nothing is being sent through it, so your "
                + "Wi-Fi is still on the mobile network. Press Restart to give it "
                + "another go."
        }
        if model.links.isEmpty {
            return "Add a link below, test it, then switch this on."
        }
        return "Traffic is going straight out through the mobile network."
    }

    private var configsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Configs on the router").font(.headline)
                    Spacer()
                    if !selection.isEmpty {
                        Text("\(selection.count) selected")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.secondary)
                        Button(role: .destructive) {
                            confirmBulkDelete = true
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .disabled(model.busy != nil)
                        Button("Clear") { selection.removeAll() }
                            .buttonStyle(.borderless)
                    } else if !model.configs.isEmpty {
                        Button("Select all") {
                            selection = Set(model.configs.map(\.name))
                        }
                        .buttonStyle(.borderless)
                    }
                    Button {
                        showPasteSheet = true
                    } label: {
                        Label("Paste config", systemImage: "doc.on.clipboard")
                    }
                    .disabled(!model.provisioned || model.busy != nil)
                    .help("Paste the text of a .conf file")
                    Button {
                        openPanel()
                    } label: {
                        Label("Add config", systemImage: "plus")
                    }
                    .disabled(!model.provisioned || model.busy != nil)
                    .help("Choose a .conf file from this Mac")
                }

                if model.configs.isEmpty {
                    Text(model.provisioned
                         ? (model.reach == .unreachable
                            ? "This Mac cannot see the router."
                            : "No configs yet. Paste or add the .conf file from your VPN server.")
                         : "Setup the router first, then add a config.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                } else {
                    ForEach(Array(model.configs.enumerated()), id: \.element.id) {
                        index, entry in
                        if index > 0 { Divider() }
                        configRow(entry)
                    }
                }
            }
        }
    }

    /// Drag a .conf in from Finder — one or many. Each is copied to the router
    /// through the same import path as the Add config button.
    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier("public.file-url") }
        guard !fileProviders.isEmpty else { return false }
        for provider in fileProviders {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url, url.pathExtension.lowercased() == "conf" else { return }
                Task { await model.importConfig(from: url) }
            }
        }
        return true
    }

    private func configRow(_ entry: ConfigEntry) -> some View {
        let active = entry.name == model.currentConfig
        let picked = selection.contains(entry.name)
        return HStack(spacing: 12) {
            CountryBadge(flag: entry.flag, name: entry.countryName)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(entry.name)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    if active {
                        Text("Active")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.green)
                    }
                }
                Text(entry.endpoint.isEmpty ? "No server address in this file"
                                            : entry.endpoint)
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer()
            Button(active ? "In use" : "Use") {
                Task { await model.useConfig(entry.name) }
            }
            .buttonStyle(.bordered)
            .disabled(active || model.busy != nil)
            Menu {
                configActions(entry, active: active)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 26, height: 28)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Rename, copy or delete this config")
            .accessibilityLabel("Actions for \(entry.name)")
            .disabled(model.busy != nil)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .rowBackdrop(selected: picked, active: active)
        .contentShape(Rectangle())
        .onTapGesture { selectConfig(entry.name) }
        .contextMenu {
            configActions(entry, active: active)
        }
        .onDeleteCommand { if !selection.isEmpty { confirmBulkDelete = true } }
    }

    @ViewBuilder
    private func configActions(_ entry: ConfigEntry, active: Bool) -> some View {
        Button(active ? "In use" : "Use this config") {
            Task { await model.useConfig(entry.name) }
        }
        .disabled(active || model.busy != nil)
        Button("Rename…") { renaming = entry }
            .disabled(model.busy != nil)
        Button("Copy name") { copyText(entry.name, say: "Name copied.") }
        if !entry.endpoint.isEmpty {
            Button("Copy server address") {
                copyText(entry.endpoint, say: "Server address copied.")
            }
        }
        Divider()
        Button("Delete…", role: .destructive) { pendingRemoval = entry }
            .disabled(model.busy != nil)
    }

    /// ⌘-click toggles one row, ⇧-click selects a range, a plain click selects
    /// just that row — the way Finder works.
    private func selectConfig(_ name: String) {
        let flags = NSEvent.modifierFlags
        if flags.contains(.command) {
            if selection.contains(name) { selection.remove(name) } else { selection.insert(name) }
            selectAnchor = name
        } else if flags.contains(.shift), let anchor = selectAnchor,
                  let a = model.configs.firstIndex(where: { $0.name == anchor }),
                  let b = model.configs.firstIndex(where: { $0.name == name }) {
            let range = a <= b ? a...b : b...a
            selection = Set(model.configs[range].map(\.name))
        } else {
            selection = [name]
            selectAnchor = name
        }
    }

    // MARK: Links

    private var linksCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Links").font(.headline)
                    if model.testingAllLinks {
                        ProgressView().controlSize(.small)
                    }
                    Spacer()
                    Button {
                        showSubscriptionSheet = true
                    } label: {
                        Label("Add subscription", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(model.busy != nil)
                    Button {
                        Task { await model.testAllLinks() }
                    } label: {
                        Label("Test all", systemImage: "waveform.path.ecg")
                    }
                    .disabled(model.links.isEmpty || model.busy != nil)
                }

                TextField("Paste a link or subscription URL — vless://, vmess://, trojan://, ss://, hysteria2://, https://…",
                          text: $pasted, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())
                    .lineLimit(3...6)

                HStack(spacing: 10) {
                    Text("One link per line. Paste as many as you like — the router "
                         + "keeps each one as its own tunnel.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        if let raw = NSPasteboard.general.string(forType: .string) {
                            let cleaned = raw
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                            if !cleaned.isEmpty {
                                pasted = pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    ? cleaned
                                    : pasted + "\n" + cleaned
                            }
                        }
                    } label: {
                        Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                            .frame(minHeight: 36)
                    }
                    .buttonStyle(.bordered)
                    .disabled(model.busy != nil)

                    Button {
                        let text = pasted
                        pasted = ""
                        Task { await model.importPasted(text) }
                    } label: {
                        Label("Add links", systemImage: "plus")
                            .frame(minHeight: 36)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              || model.busy != nil)
                }

                if !model.sb.installed {
                    Text("The link engine installs with setup. Open Router setup and run "
                         + "it once, then paste links here.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Divider()
                    localLinksGroup
                    ForEach(model.subscriptions) { entry in
                        Divider()
                        subscriptionGroup(entry)
                    }
                }
            }
        }
    }

    private var localLinkEntries: [LinkEntry] {
        let names = Set(model.subscriptions.map(\.name))
        return model.links.filter { $0.sub.isEmpty || !names.contains($0.sub) }
    }

    private var groupSet: Set<String> {
        Set(openGroupsCSV.split(separator: ",").map(String.init))
    }

    private func isGroupOpen(_ id: String) -> Bool {
        groupSet.contains(id)
    }

    private func toggleGroup(_ id: String) {
        var groups = groupSet
        if groups.contains(id) { groups.remove(id) } else { groups.insert(id) }
        openGroupsCSV = groups.sorted().joined(separator: ",")
    }

    private func subscriptionGroupID(_ name: String) -> String {
        "sub:" + name
    }

    private func groupToggleLabel(open: Bool, title: String, meta: String,
                                  active: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: open ? "chevron.down" : "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .frame(width: 12)
            Image(systemName: "folder")
                .font(.system(size: 12))
                .foregroundStyle(Theme.amber)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if active {
                        Text("In use")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.green)
                    }
                }
                Text(meta)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private var localLinksGroup: some View {
        let entries = localLinkEntries
        let open = isGroupOpen("local")
        let active = entries.contains { $0.name == model.sb.active }
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                toggleGroup("local")
            } label: {
                groupToggleLabel(open: open, title: "Local VPNs",
                                 meta: "\(entries.count) link\(entries.count == 1 ? "" : "s")",
                                 active: active)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .rowBackdrop(active: active)
            .accessibilityLabel("Local VPNs, \(entries.count) links, \(open ? "expanded" : "collapsed")")

            if open {
                if entries.isEmpty {
                    Text("No local links yet. Paste one above and press Add links.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 28)
                        .padding(.vertical, 8)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) {
                            index, entry in
                            if index > 0 { Divider().padding(.leading, 22) }
                            linkRow(entry)
                        }
                    }
                    .padding(.leading, 18)
                }
            }
        }
    }

    private func subscriptionGroup(_ entry: SubscriptionEntry) -> some View {
        let children = model.links.filter { $0.sub == entry.name }
        let id = subscriptionGroupID(entry.name)
        let open = isGroupOpen(id)
        let active = children.contains { $0.name == model.sb.active }
        let host = URL(string: entry.url)?.host ?? entry.url
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    toggleGroup(id)
                } label: {
                    groupToggleLabel(open: open, title: entry.name,
                                     meta: "\(children.count) link\(children.count == 1 ? "" : "s") · \(host)",
                                     active: active)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(entry.name), \(children.count) links, \(open ? "expanded" : "collapsed")")

                Button("Refresh") {
                    Task { await model.refreshSubscription(entry.name) }
                }
                .buttonStyle(.bordered)
                .disabled(model.busy != nil)
                .help("Re-download this subscription and update its links")

                Menu {
                    subscriptionActions(entry)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 26, height: 28)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Refresh, copy or delete this subscription")
                .accessibilityLabel("Actions for \(entry.name)")
                .disabled(model.busy != nil)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .rowBackdrop(active: active)
            .contextMenu {
                subscriptionActions(entry)
            }

            if open {
                if children.isEmpty {
                    Text("This subscription has no links yet.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 28)
                        .padding(.vertical, 8)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(children.enumerated()), id: \.element.id) {
                            index, child in
                            if index > 0 { Divider().padding(.leading, 22) }
                            linkRow(child)
                        }
                    }
                    .padding(.leading, 18)
                }
            }
        }
    }

    private func copyText(_ text: String, say message: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        model.notice = message
    }

    private func linkRow(_ entry: LinkEntry) -> some View {
        let active = entry.name == model.sb.active
        let testing = entry.status == .testing
        return HStack(spacing: 12) {
            CountryBadge(flag: entry.flag, name: entry.countryName)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.label)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                    Chip(text: entry.kind)
                    if !entry.sub.isEmpty { Chip(text: entry.sub) }
                    if active { Chip(text: "In use", color: .green) }
                }
                HStack(spacing: 5) {
                    Image(systemName: statusIcon(entry.status))
                        .font(.system(size: 11))
                    Text(entry.status.summary)
                        .font(.caption)
                }
                .foregroundStyle(statusColor(entry.status))
                Text(entry.server)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Button(testing ? "Testing…" : "Test") {
                Task { await model.testLink(entry.name) }
            }
            .disabled(model.busy != nil || testing)

            Button("Use") {
                Task { await model.useLink(entry.name) }
            }
            .disabled(active || model.busy != nil)

            Menu {
                linkActions(entry)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 26, height: 28)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Test, copy, switch or delete this link")
            .accessibilityLabel("Actions for \(entry.label)")
            .disabled(model.busy != nil)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .rowBackdrop(active: active)
        .contextMenu {
            linkActions(entry)
        }
    }

    @ViewBuilder
    private func linkActions(_ entry: LinkEntry) -> some View {
        let active = entry.name == model.sb.active
        let testing = entry.status == .testing
        Button(active ? "In use" : "Use this link") {
            Task { await model.useLink(entry.name) }
        }
        .disabled(active || model.busy != nil)
        Button(testing ? "Testing…" : "Test") {
            Task { await model.testLink(entry.name) }
        }
        .disabled(model.busy != nil || testing)
        if !entry.raw.isEmpty {
            Button("Copy link") { copyText(entry.raw, say: "Link copied.") }
        }
        if !entry.server.isEmpty {
            Button("Copy server address") {
                copyText(entry.server, say: "Server address copied.")
            }
        }
        Divider()
        Button("Delete link…", role: .destructive) { pendingLinkRemoval = entry }
            .disabled(model.busy != nil)
    }

    @ViewBuilder
    private func subscriptionActions(_ entry: SubscriptionEntry) -> some View {
        Button("Refresh now") {
            Task { await model.refreshSubscription(entry.name) }
        }
        .disabled(model.busy != nil)
        Button("Copy subscription address") {
            copyText(entry.url, say: "Subscription address copied.")
        }
        Divider()
        Button("Delete subscription…", role: .destructive) {
            pendingSubscriptionRemoval = entry
        }
        .disabled(model.busy != nil)
    }

    private func statusIcon(_ status: LinkStatus) -> String {
        switch status {
        case .untested: return "circle.dashed"
        case .testing: return "hourglass"
        case .alive: return "checkmark.circle.fill"
        case .dead: return "xmark.circle.fill"
        }
    }

    private func statusColor(_ status: LinkStatus) -> Color {
        switch status {
        case .untested, .testing: return .secondary
        case .alive: return .green
        case .dead: return .red
        }
    }

    private func openPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "conf") ?? .data]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose the .conf file from your VPN provider"
        panel.prompt = "Add"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await model.importConfig(from: url) }
    }

    private func smallStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout.monospacedDigit())
        }
    }
}

// MARK: - Setup

struct SetupView: View {
    @EnvironmentObject private var model: AppModel
    @Binding var section: SidebarSection?
    @State private var confirmInstall = false
    @State private var confirmRemove = false
    @State private var confirmReinstall = false

    var body: some View {
        PageScroll {
            PageHeader(title: "Router setup",
                       subtitle: "Connect to the X28, then manage its VPN engine.")

            if model.provisioned || model.engineRemoved {
                maintenanceCard
            } else if model.routerAlreadySetUp {
                pairOnlyCard
            }
            if !model.provisioned && !model.engineRemoved {
                StepCard(number: 1,
                         title: "Be on the router's Wi-Fi",
                         detail: "The app talks to the router over your own home network; "
                               + "nothing leaves the house during setup. The router lives at "
                               + "192.168.70.1. Join the X28's Wi-Fi, or plug this Mac into "
                               + "one of its LAN ports.",
                         done: model.reach == .reachable) {
                    HStack(spacing: 10) {
                        if model.reach == .reachable {
                            Text("The router answered.").font(.callout).foregroundStyle(.green)
                        } else {
                            Text("Waiting for the router.").font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        Button("Check again") { Task { await model.refresh() } }
                            .disabled(model.busy != nil)
                    }
                }

                StepCard(number: 2,
                         title: "Type the router's admin password",
                         detail: "Every X28 has a settings page protected by a password. "
                               + "The stock one is usually “admin” — it is printed on the "
                               + "sticker under the router. The app uses it once, to install "
                               + "its own key; after that it never needs the password again. "
                               + "It is stored only on this Mac.",
                         done: model.provisioned) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            SecureField("Admin password", text: $model.password)
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 220)
                            Button("Test password") {
                                Task { await model.testLogin() }
                            }
                            .disabled(model.busy != nil || model.reach != .reachable)
                        }
                        if model.reach != .reachable {
                            Text("Connect to the router first.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }

                StepCard(number: 3,
                         title: "Install the VPN engine",
                         detail: "This copies a small VPN program onto the router and gives "
                               + "it a start-up service, so it comes back by itself after a "
                               + "power cut. To do that, the app briefly opens the router's "
                               + "own setup door, installs its key, and closes the door "
                               + "again — exactly as it was. It does not touch the SIM, the "
                               + "APN, the Wi-Fi settings, or the firmware.",
                         done: model.provisioned,
                         caution: "Keep the router powered during installation. If it’s "
                                + "interrupted, reconnect and use the setup log to see what finished.") {
                    HStack(spacing: 10) {
                        Button("Install the VPN engine") { confirmInstall = true }
                            .buttonStyle(.borderedProminent)
                            .disabled(model.setupRunning || model.reach != .reachable
                                      || model.password.isEmpty)
                        if model.setupRunning { ProgressView().controlSize(.small) }
                    }
                    logView
                }
            }
        }
        .alert("Install the VPN engine on this router?",
               isPresented: $confirmInstall) {
            Button("Cancel", role: .cancel) { }
            Button("Install") { Task { await model.runSetup() } }
        } message: {
            Text("The router is at 192.168.70.1. Files are copied over your local "
                 + "network. Nothing is flashed and the router is not rebooted.")
        }
        .alert("Uninstall the VPN engine?", isPresented: $confirmRemove) {
            Button("Cancel", role: .cancel) { }
            Button("Uninstall Engine", role: .destructive) {
                Task { await model.uninstallEngine() }
            }
        } message: {
            Text("This stops the VPN and returns devices to the SIM carrier. "
                + "Your VPN profiles, links, subscriptions, and router settings stay on the router.")
        }
        .alert("Reinstall the VPN engine?", isPresented: $confirmReinstall) {
            Button("Cancel", role: .cancel) { }
            Button("Reinstall Engine") { Task { await model.reinstallPairedEngine() } }
        } message: {
            Text("The VPN will stop while the engine files are replaced. Your profiles "
                + "stay in place, and the VPN stays off until you turn it on.")
        }
    }

    private var maintenanceCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    StatusDot(ok: model.provisioned)
                    Text(model.engineRemoved ? "VPN engine removed" : "VPN engine installed")
                        .font(.headline)
                }
                Text(model.engineRemoved
                     ? "Your profiles are still on the router. Reinstall to use them again."
                     : "Start with Repair if the switch or web page is wrong. Reinstall replaces the engine. Uninstall removes it without deleting your profiles.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if model.provisioned && !model.sshPaired {
                    Text("Connect this Mac to the router before changing the engine.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if model.provisioned {
                    Button("Open VPN Controls") { section = .home }
                    Button("Repair VPN Controls") { Task { await model.repairWebApp() } }
                        .disabled(!model.canManageEngine)
                }
                Button("Reinstall Engine") { confirmReinstall = true }
                    .disabled(!model.canManageEngine)
                if model.provisioned {
                    Button("Uninstall Engine…", role: .destructive) { confirmRemove = true }
                        .disabled(!model.canManageEngine)
                }
                if !model.sshPaired && model.reach == .reachable {
                    SecureField("Router admin password", text: $model.password)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 220)
                    Button("Connect this Mac") { Task { await model.pairThisMac() } }
                        .disabled(model.setupRunning || model.password.isEmpty)
                }
                logView
            }
        }
    }

    private var pairOnlyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "key.horizontal")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.amber)
                VStack(alignment: .leading, spacing: 4) {
                    Text("This router is already set up")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("The VPN engine is already installed on the router. You do not "
                        + "need to reinstall it — just add this Mac's access key (takes about "
                        + "5 seconds). Type the admin password below first if you changed it "
                        + "from the default.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            HStack(spacing: 10) {
                Button("Connect this Mac (key only)") {
                    Task { await model.pairThisMac() }
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.amber)
                .disabled(model.setupRunning || model.reach != .reachable || model.password.isEmpty)
                Button("Open in browser") { model.openWebApp() }
                    .buttonStyle(.bordered)
                if model.setupRunning {
                    ProgressView().controlSize(.small)
                }
            }
            logView
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .strokeBorder(Theme.hairline))
    }

    private var alreadyCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 18))
                .foregroundStyle(Theme.green)
            VStack(alignment: .leading, spacing: 4) {
                Text("This router is already set up")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("The VPN engine is installed and starts after a power cut. "
                    + "You can run the steps below again at any time — they replace "
                    + "the engine cleanly.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .strokeBorder(Theme.hairline))
    }

    @ViewBuilder private var logView: some View {
        if model.setupRunning || !model.setupLog.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(model.setupRunning ? "Working…" : "Setup log")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    if !model.setupRunning {
                        Button("Clear") { model.clearSetupLog() }
                            .buttonStyle(.link)
                            .font(.caption)
                    }
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(model.setupLog.enumerated()),
                                    id: \.offset) { index, line in
                                Text(line)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(index)
                            }
                        }
                        .padding(8)
                    }
                    .frame(height: 150)
                    .background(RoundedRectangle(cornerRadius: 8)
                        .fill(Color(nsColor: .textBackgroundColor)))
                    .onChange(of: model.setupLog.count) { _ in
                        guard let last = model.setupLog.indices.last else { return }
                        withAnimation { proxy.scrollTo(last, anchor: .bottom) }
                    }
                }
            }
            .padding(.top, 4)
        }
    }
}

// MARK: - SMS Inbox

struct SMSView: View {
    @EnvironmentObject private var model: AppModel
    @State private var query = ""

    private var filtered: [RouterHTTP.SMSItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return model.smsMessages }
        return model.smsMessages.filter {
            $0.sender.lowercased().contains(q)
            || $0.date.lowercased().contains(q)
            || $0.text.lowercased().contains(q)
        }
    }

    var body: some View {
        PageScroll {
            PageHeader(title: "SMS inbox",
                       subtitle: "Read-only messages saved by the router's SIM — helpful for "
                            + "checking data balance, expiry, and carrier alerts.")

            HStack(spacing: 10) {
                TextField("Filter by sender or text", text: $query)
                    .textFieldStyle(.roundedBorder)
                Button {
                    Task { await model.loadSMS() }
                } label: {
                    if model.smsLoading {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(model.smsLoading)
            }

            if let err = model.smsError {
                InfoBox(title: "Could not read SMS", text: err, icon: "exclamationmark.triangle")
            } else if model.smsLoading && model.smsMessages.isEmpty {
                Card {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("Reading text messages from the router…")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                }
            } else if filtered.isEmpty {
                Card {
                    Text(query.isEmpty
                         ? "No text messages on the SIM yet."
                         : "No messages match \"\(query)\".")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                }
            } else {
                Card {
                    VStack(spacing: 0) {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { Divider() }
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(item.sender.isEmpty ? "Unknown sender" : item.sender)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Theme.ink)
                                    Spacer()
                                    Text(item.date)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                                Text(item.text)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(Theme.ink.opacity(0.9))
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(16)
                        }
                    }
                }
            }
        }
        .task {
            if model.smsMessages.isEmpty {
                await model.loadSMS()
            }
        }
    }
}

// MARK: - Carrier

struct CarrierView: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirmCompare = false

    var body: some View {
        PageScroll {
            PageHeader(title: "SIM & carrier",
                       subtitle: "What the router reads from the SIM — and the little "
                            + "that is worth changing.")

            ScopeNote("This page reads the SIM. The only change Optimize can make is a "
                      + "band preference on the router, and it puts that back if the test "
                      + "does not show an improvement.")

            carrierCard
            speedCard
            honestCard
            firmwareCard
        }
        .alert("Compare VPN on and off?",
               isPresented: $confirmCompare) {
            Button("Cancel", role: .cancel) { }
            Button("Start the comparison") { Task { await model.compareSpeed() } }
        } message: {
            Text("The VPN will switch off for about 20 seconds and then be put back "
                 + "the way it was. Devices on the Wi-Fi may hiccup while this happens.")
        }
    }

    private var carrierCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(model.carrier.shortOperator)
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                    Chip(text: model.carrier.networkType,
                         color: model.carrier.networkType.contains("5G") ? .green : .orange)
                    Spacer()
                    SignalBars(level: model.carrier.signalLevel)
                }

                HStack(spacing: 10) {
                    Chip(text: model.carrier.simReady ? "SIM ready" : "No SIM",
                         color: model.carrier.simReady ? .green : .red)
                    Chip(text: model.carrier.dataOn ? "Mobile data on" : "Data off",
                         color: model.carrier.dataOn ? .green : .orange)
                    Spacer()
                }

                Divider()
                InfoRow(label: "Full operator name", value: model.carrier.operatorName)
                InfoRow(label: "Internet address", value: model.carrier.wanIP)
                InfoRow(label: "DNS from the network", value: model.carrier.dns)

                Text(model.carrier.carrierNote)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var speedCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Measure the line").font(.headline)
                        Text("Downloads 10 MB from Cloudflare and times it. "
                             + "It uses about 10 MB of your data.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.measuring { ProgressView().controlSize(.small) }
                }

                HStack(spacing: 10) {
                    Button {
                        Task { await model.measureSpeed() }
                    } label: {
                        Label("Measure now", systemImage: "speedometer")
                    }
                    .disabled(model.measuring || model.reach != .reachable)

                    Button {
                        confirmCompare = true
                    } label: {
                        Label("Compare VPN on vs off", systemImage: "arrow.left.arrow.right")
                    }
                    .disabled(model.measuring || !model.provisioned
                              || model.configs.isEmpty)
                    Spacer()
                }

                if model.samples.isEmpty && !model.measuring {
                    Text("A VPN adds encryption and a detour, so it is often slower "
                         + "than the raw line. Measure both before deciding whether "
                         + "to keep it on for speed-heavy tasks.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(model.samples) { sample in
                            speedRow(sample)
                        }
                    }
                }
            }
        }
    }

    private func speedRow(_ sample: SpeedSample) -> some View {
        let best = max(model.samples.map { $0.result.mbps }.max() ?? 1, 0.1)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(sample.label).font(.callout.weight(.medium))
                Spacer()
                Text(String(format: "%.1f Mbit/s  ·  %.1f MB/s",
                            sample.result.mbps, sample.result.megabytesPerSecond))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: sample.result.mbps, total: best)
                .tint(sample.label.contains("VPN") ? Theme.amber : Theme.green)
        }
    }

    private var honestCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("What this app will not change").font(.headline)
                bullet("APN", "The SIM supplies it. Editing it by hand is the "
                       + "usual way people lose mobile data.")
                bullet("Band lock", "It lives on the Radio & bands page, where the app "
                       + "measures before and after instead of guessing.")
                bullet("Network mode", "5G and 4G are negotiated automatically. "
                       + "Forcing one can strand the router on a dead band.")
                Text("The strongest lever on speed is the VPN path itself. If the "
                     + "direct line is faster, the server or its route is the "
                     + "bottleneck — not the SIM.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func bullet(_ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "minus.circle")
                .foregroundStyle(.secondary)
                .font(.caption)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.medium))
                Text(text).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var firmwareCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("This device").font(.headline)
                InfoRow(label: "Model", value: model.carrier.model)
                InfoRow(label: "Firmware", value: model.carrier.firmware)
                InfoRow(label: "Hardware", value: model.carrier.hardware)
                InfoRow(label: "Router temperature", value: model.carrier.temperature)
                InfoRow(label: "Up time", value: model.carrier.uptime)
            }
        }
    }
}

// MARK: - Health

struct HealthView: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirmRestart = false

    var body: some View {
        PageScroll {
            headerBlock
            runCard
            readingsCard
            actionRow
            honestyCard
        }
        .alert("Restart the tunnel?", isPresented: $confirmRestart) {
            Button("Cancel", role: .cancel) {}
            Button("Restart") { Task { await model.restartTunnel() } }
        } message: {
            Text("Every device on the Wi-Fi will lose its connection for a few seconds "
                 + "while the tunnel comes back. Nothing on the router is changed.")
        }
    }

    @ViewBuilder
    private var headerBlock: some View {
        PageHeader(title: "Health",
               subtitle: "Press one button and the app tests the whole path, "
                    + "then shows you a pass or fail for each step.")

        ScopeNote("Health only looks. Every check reads the router and changes "
              + "nothing. Restart tunnel is the one button here that interrupts "
              + "anything, and it asks first.")
    }

    @ViewBuilder
    private var runCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Run the checks").font(.headline)
                    Spacer()
                    if let passed = model.checksPassed,
                       let total = model.checksTotal {
                        Chip(text: "\(passed) of \(total) passed",
                             color: passed == total ? .green : .orange)
                    }
                }

                Text("This is the same test a person would do by hand: can this Mac "
                     + "reach the router, is the engine installed, is the tunnel up, "
                     + "is traffic actually leaving through it, and do websites see "
                     + "a different address. It takes about ten seconds.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    Task { await model.runChecks() }
                } label: {
                    Label(model.checking ? "Testing…" : "Run the checks",
                          systemImage: "checkmark.shield")
                        .frame(minWidth: 150)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .disabled(model.checking || model.busy != nil)

                if model.checking {
                    ProgressView().progressViewStyle(.linear)
                }

                if !model.checks.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(model.checks) { item in
                            checkRow(item)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var readingsCard: some View {
        Card {
            if model.reach == .reachable {
                readingsList
            } else {
                noReadings
            }
        }
    }

    private var readingsList: some View {
        VStack(alignment: .leading, spacing: 0) {
            readingsTop
            divider
            readingsBottom
        }
    }

    private var readingsTop: some View {
        VStack(alignment: .leading, spacing: 0) {
            row(ok: true,
                title: "Router",
                value: "Answering at 192.168.70.1",
                detail: "This is how the app reaches the router.")
            divider
            row(ok: model.provisioned,
                title: "VPN engine",
                value: engineWord,
                detail: "The program on the router that does the encrypting.")
            divider
            row(ok: model.vpnOn,
                title: "Route",
                value: model.status.routeThroughTunnel
                    ? "Traffic goes through the tunnel" : "Traffic goes direct",
                detail: "Only traffic from your Wi-Fi devices is redirected; the "
                      + "router's own traffic keeps its normal path.")
        }
    }

    private var readingsBottom: some View {
        VStack(alignment: .leading, spacing: 0) {
            row(ok: model.status.handshakeEpoch > 0,
                title: "Handshake",
                value: model.status.handshakeText,
                detail: "A fresh handshake means the server is answering. If it "
                      + "is hours old, the tunnel is up but the server is not.")
            divider
            row(ok: model.status.exitIP != "—",
                title: "Exit address",
                value: model.status.exitIP,
                detail: "The address websites see when the VPN is on. It should "
                      + "be your server's, not your SIM's.")
            divider
            row(ok: model.status.bootEnabled,
                title: "After a power cut",
                value: model.status.bootEnabled
                    ? "Starts by itself" : "Will not start by itself",
                detail: "The start-up service brings the tunnel back without "
                      + "anyone touching the app.")
        }
    }

    private var engineWord: String {
        guard model.provisioned else { return "Not installed" }
        return model.status.daemonRunning ? "Running" : "Installed, stopped"
    }

    private var noReadings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.reach == .checking ? "Asking the router" : "Nothing has been read")
                .font(.headline)
            Text(unreadDetail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var unreadDetail: String {
        if model.reach == .checking {
            return "192.168.70.1 has not answered yet. The readings take its place "
                 + "once it does."
        }
        return "The engine, the route, the handshake, the exit address: all of them "
             + "live on the router behind 192.168.70.1, and this Mac cannot see it. "
             + "So the app prints none of them rather than guess. Join the X28's "
             + "Wi-Fi or plug into a LAN port, then press Check again."
    }

    @ViewBuilder
    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                Task { await model.refresh() }
            } label: {
                Label("Check again", systemImage: "arrow.clockwise")
            }
            Button {
                confirmRestart = true
            } label: {
                Label("Restart tunnel", systemImage: "arrow.triangle.2.circlepath")
            }
            .disabled(!model.provisioned || model.busy != nil)
            Button {
                Task { await model.testTunnel() }
            } label: {
                Label("Test traffic", systemImage: "checkmark.shield")
            }
            .disabled(!model.vpnOn || model.busy != nil)
            Button {
                copyReport()
            } label: {
                Label("Copy report", systemImage: "doc.on.doc")
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var honestyCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Health only looks").font(.headline)
                Text("Every check here reads the router. None of them changes it, and "
                     + "a check is safe to run with the tunnel on. The one action that "
                     + "interrupts anything is Restart tunnel, which stops and starts "
                     + "the tunnel — devices drop for a few seconds, and the router's "
                     + "settings stay as they are.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
                Text("The full list — what the app changes, what it never touches, and "
                     + "what it cannot do — is under \"What it does\" in the sidebar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var divider: some View {
        Divider().padding(.vertical, 10)
    }

    private func checkRow(_ item: CheckItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(item.ok ? Color.green : Color.red)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.callout.weight(.semibold))
                Text(item.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Text(item.ok ? "Pass" : "Fail")
                .font(.caption.weight(.semibold))
                .foregroundStyle(item.ok ? Color.green : Color.red)
        }
    }

    private func row(ok: Bool, title: String, value: String,
                     detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            StatusDot(ok: ok).padding(.top, 5)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.callout.weight(.semibold))
                    Spacer()
                    Text(value)
                        .font(.callout)
                        .foregroundStyle(ok ? .primary : .secondary)
                }
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func copyReport() {
        let stamp = ISO8601DateFormatter().string(from: Date())
        let report = """
        ZLT X28 report — \(stamp)
        Router: \(model.reachWord)
        Model: \(model.carrier.model), firmware \(model.carrier.firmware)
        SIM: \(model.carrier.shortOperator), \(model.carrier.networkType), signal \(model.carrier.signalLevel)/5
        WAN IP: \(model.carrier.wanIP)
        Provisioned: \(model.provisioned ? "yes" : "no")
        Tunnel: \(model.vpnOn ? "on" : "off"), config \(model.currentConfig)
        Daemon: \(model.status.daemonRunning ? "running" : "stopped")
        Route through tunnel: \(model.status.routeThroughTunnel ? "yes" : "no")
        Boot service: \(model.status.bootEnabled ? "enabled" : "disabled")
        Handshake: \(model.status.handshakeText)
        Traffic: \(model.status.trafficText)
        Exit IP: \(model.status.exitIP)
        Temperature: \(model.carrier.temperature)
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        model.notice = "Report copied to the clipboard."
    }
}

// MARK: - Radio

struct RadioView: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirmTune = false
    @State private var confirmOptimize = false
    @State private var confirmPin = false

    var body: some View {
        PageScroll {
            PageHeader(
                title: "Radio & bands",
                subtitle: "The router's mobile link. See which cell it is using, "
                        + "and test whether pinning it to one band is faster.")
            ScopeNote("Only the router's band preference changes here. Wi-Fi stays up "
                      + "while it tests, the SIM is untouched, and Put back undoes a pin.")
            cellsCard
            lockCard
            tuneCard
            honestyCard
        }
        .task { await model.loadBands() }
    }

    private var cellsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("What the router can hear").font(.headline)
                        Text("A scan asks the radio which cells it can see. It briefly "
                             + "drops the mobile link; Wi-Fi stays up.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.scanningRadio { ProgressView().controlSize(.small) }
                    Button {
                        Task { await model.scanRadio() }
                    } label: {
                        Label("Scan now", systemImage: "antenna.radiowaves.left.and.right")
                    }
                    .disabled(model.scanningRadio || model.tuningRadio
                              || model.reach != .reachable)
                }

                if model.cells.isEmpty {
                    Text(model.scanningRadio
                         ? "Scanning… this takes about ten seconds."
                         : "No scan yet. Press Scan now to see the tower the router is on.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 10) {
                        ForEach(model.cells) { cell in cellRow(cell) }
                    }
                    if let date = model.scannedAt {
                        Text("Scanned at \(date.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func cellRow(_ cell: RadioCell) -> some View {
        HStack(spacing: 12) {
            Chip(text: cell.generation,
                 color: cell.generation == "5G" ? .blue : .green)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(cell.bandLabel) · \(cell.frequency)")
                    .font(.callout.weight(.medium))
                Text("Cell \(cell.pci) · channel \(cell.earfcn)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(cell.rsrp) dBm").font(.callout.monospacedDigit())
                Text(cell.signalWord).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var lockCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Band lock").font(.headline)
                    Spacer()
                    Chip(text: model.bandSettings.isLocked ? "Pinned" : "Automatic",
                         color: model.bandSettings.isLocked ? .orange : .green)
                }
                Text(model.bandSettings.isLocked
                     ? "The router may only use \(model.bandSettings.summary). If that "
                       + "band gets busy, or you move away from the tower, speed can "
                       + "drop — or the link can go."
                     : "The router is free to use every band the SIM supports. This is "
                       + "the normal, safest setting.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button {
                        Task { await model.restoreAutomaticBands() }
                    } label: {
                        Label("Use every band", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(!model.bandSettings.isLocked || model.radioBusy != nil
                              || model.tuningRadio)

                    Button { confirmPin = true } label: {
                        Label("Pin to current bands", systemImage: "pin")
                    }
                    .disabled(model.cells.isEmpty || model.bandSettings.isLocked
                              || model.radioBusy != nil || model.tuningRadio)

                    Spacer()
                    if let busy = model.radioBusy {
                        ProgressView().controlSize(.small)
                        Text(busy).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .alert("Pin the router?", isPresented: $confirmPin) {
            Button("Cancel", role: .cancel) {}
            Button("Pin it") { Task { await model.pinToCurrentBands() } }
        } message: {
            Text("The router will only use the bands it is on right now. It reconnects "
                 + "by itself and your Wi-Fi stays up. If that band gets busy or you "
                 + "move, you can lose speed; Use every band undoes it.")
        }
    }

    private var tuneCard: some View {
        let profile = CarrierProfile.of(model.carrier)
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Optimize for \(profile.name)").font(.headline)
                        Text("Measures the router's own choice against the bands "
                             + "\(profile.name) actually uses for speed, then keeps "
                             + "the faster one. Takes a few minutes.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.tuningRadio { ProgressView().controlSize(.small) }
                }

                HStack(spacing: 10) {
                    Button {
                        confirmOptimize = true
                    } label: {
                        Label("Optimize", systemImage: "wand.and.stars")
                    }
                    .disabled(model.tuningRadio || model.scanningRadio
                              || model.radioBusy != nil || model.reach != .reachable)

                    Button("Simple A/B test") { confirmTune = true }
                        .disabled(model.tuningRadio || model.scanningRadio
                                  || model.reach != .reachable)
                    Spacer()
                }

                if !model.tuneSamples.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(model.tuneSamples) { sample in tuneRow(sample) }
                    }
                }

                if !model.tuneLog.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(model.tuneLog.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.03)))
                }

                if let verdict = model.tuneVerdict {
                    InfoBox(title: "Result", text: verdict,
                            icon: "checkmark.seal")
                }

                if model.tuneLog.isEmpty {
                    Text(profile.fastLane)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(profile.warning)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Only bands the router can actually hear are tried, and if "
                         + "nothing beats automatic the router is put back on every "
                         + "band. Speed is measured with the VPN off, then the VPN "
                         + "is switched back on.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .alert("Optimize the radio?", isPresented: $confirmOptimize) {
            Button("Cancel", role: .cancel) {}
            Button("Optimize") { Task { await model.optimizeCarrier() } }
        } message: {
            Text("The app measures the line with every band allowed, then tries up "
                 + "to three pinned combinations and keeps the fastest. Each change "
                 + "reconnects the mobile link for up to a minute; Wi-Fi stays up. "
                 + "The VPN is paused while measuring and comes back on at the end. "
                 + "About 32 MB of data is used.")
        }
        .alert("Test the bands?", isPresented: $confirmTune) {
            Button("Cancel", role: .cancel) {}
            Button("Run the test") { Task { await model.tuneRadio() } }
        } message: {
            Text("The router reconnects when it changes bands, so the mobile link "
                 + "drops for up to a minute. About 16 MB of data is used. Wi-Fi stays "
                 + "up and the VPN reconnects by itself. If pinning is not faster, the "
                 + "app puts it back on automatic.")
        }
    }

    private func tuneRow(_ sample: SpeedSample) -> some View {
        HStack {
            Text(sample.label).font(.callout.weight(.medium))
            Spacer()
            Text(String(format: "%.1f Mbit/s  ·  %.1f MB/s",
                        sample.result.mbps, sample.result.megabytesPerSecond))
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private var honestyCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Label("What a band lock can and cannot do", systemImage: "info.circle")
                    .font(.headline)
                point("It cannot create signal",
                      "If only one cell is visible — the usual case here — pinning "
                      + "cannot find a second tower. It can only stop the router "
                      + "moving to a weaker band.")
                point("Stronger is not always faster",
                      "A distant band can be less crowded. That is why the app "
                      + "measures instead of trusting the signal bars.")
                point("It does not lift the VPN ceiling",
                      "Slow international routes are a network problem, not a radio "
                      + "one. Band tuning will not make that tunnel faster.")
                point("Wi-Fi is untouched",
                      "Phones and laptops keep their Wi-Fi connection. Only the "
                      + "router-to-tower link changes.")
            }
        }
    }

    private func point(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.callout.weight(.semibold))
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - What it does

/// The canonical answer to "what am I installing?". Every other page states
/// its own boundary in a line; this one holds the whole list, so a person can
/// read the limits before they trust the thing with their only internet line.
struct ScopeView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        PageScroll {
            headerBlock
            shortVersionCard
            doesCard
            neverTouchesCard
            needsCard
            cannotCard
            writesCard
            closingBox
        }
    }

    private var headerBlock: some View {
        PageHeader(title: "What it does", subtitle: headerSubtitle)
    }

    private var headerSubtitle: String {
        "The whole job in one place — and the lines it does not cross."
    }

    private var shortVersionCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("The short version").font(.headline)
                Text(shortVersionText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var shortVersionText: String {
        "The VPN runs on the router, not on this Mac. The app is the remote "
        + "control: it sets the router up once, keeps your connections on it, "
        + "switches between them, tunes the radio, and tests the whole path "
        + "when something stops working. Close the app and the tunnel keeps "
        + "running — the Mac is never part of the path."
    }

    @ViewBuilder
    private var doesCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("What it does").font(.headline)
                point("Sets the router up once. It copies the VPN engine onto it and "
                      + "adds a start-up service, so the tunnel comes back by itself "
                      + "after a power cut. Running setup again repairs it; it does "
                      + "not duplicate anything.")
                Divider()
                point("Runs one tunnel at a time. AmneziaWG (a .conf file) or "
                      + "sing-box (share links) — one engine, never both. The app "
                      + "always says which one is carrying traffic and never swaps "
                      + "behind your back.")
                Divider()
                point("Keeps your connections and tells the dead from the alive. "
                      + "Configs and links live on the router. A link test downloads "
                      + "a real file through it, so \"works\" means traffic moved, not "
                      + "that a program started.")
                Divider()
                point("Measures the radio. It scans the cells the router can hear, "
                      + "tests whether pinning a band is actually faster, keeps the "
                      + "winner, and puts back what it changed if it cannot show an "
                      + "improvement.")
                Divider()
                point("Explains the failure. Health tests the SIM's own line first — "
                      + "with the VPN out of the picture — then the router, the engine, "
                      + "the route, the handshake and the internet, and names the first "
                      + "thing that failed.")
            }
        }
    }

    @ViewBuilder
    private var neverTouchesCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("What it never touches").font(.headline)
                ScopeRow(label: "SIM and plan",
                         value: "Read only — it can show what the SIM reports, but it "
                              + "cannot activate the SIM, add a package, or change the plan")
                Divider()
                ScopeRow(label: "APN and network mode", value: "Never changed")
                Divider()
                ScopeRow(label: "Firmware",
                         value: "Never flashed or replaced — setup works with the stock "
                              + "firmware as it is")
                Divider()
                ScopeRow(label: "Wi-Fi name and password", value: "Never changed")
                Divider()
                ScopeRow(label: "Router web password",
                         value: "Never changed — setup uses it once to log in")
                Divider()
                ScopeRow(label: "This Mac's internet",
                        value: "Never routed through the router and never modified. "
                             + "The app only uses the local network to reach "
                             + "192.168.70.1")
            }
        }
    }

    @ViewBuilder
    private var needsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("What it needs").font(.headline)
                ScopeRow(label: "Router",
                         value: "A ZLT X28. Firmware 1.5.x is what this was built and "
                              + "tested on; another version is reported, not guessed at")
                Divider()
                ScopeRow(label: "This Mac",
                         value: "macOS 13 or newer, Apple Silicon or Intel. On the "
                              + "router's Wi-Fi or a LAN cable for setup and readings")
                Divider()
                ScopeRow(label: "Password",
                         value: "The router's admin password — its web page, often "
                              + "\"admin\". This is not the Wi-Fi password")
                Divider()
                ScopeRow(label: "A VPN of your own",
                         value: "A .conf from your server or a provider, or share links. "
                              + "The app does not come with a server and does not "
                              + "connect you to anyone's")
                Divider()
                ScopeRow(label: "First launch",
                        value: "The app is signed ad-hoc, not notarised, so macOS "
                             + "wants right-click → Open once. After that it opens "
                             + "normally")
            }
        }
    }

    @ViewBuilder
    private var cannotCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("What it cannot do").font(.headline)
                point("Create signal. Where the SIM has no usable line there is "
                      + "nothing for the tunnel to carry, and no setting here "
                      + "changes that. Health will name it.")
                Divider()
                point("Make a slow line fast. Band locking picks the best of what the "
                      + "carrier is already giving you. It does not add capacity.")
                Divider()
                point("Lift a carrier wall. If the line only reaches the carrier's own "
                      + "sites — a walled garden — the problem is the SIM's data "
                      + "package or its identity check, not the router and not the "
                      + "VPN. Switching the tunnel on will not change it.")
                Divider()
                point("Import OpenVPN files. A config must be a WireGuard or "
                      + "AmneziaWG .conf (Windscribe, Mullvad, Proton and IVPN all "
                      + "hand out WireGuard .conf files). OpenVPN profiles are refused.")
                Divider()
                point("Run both engines at once. It is AmneziaWG or links, one at a "
                      + "time, and the app says which.")
                Divider()
                point("Survive a factory reset. A reset erases the engine, the "
                      + "start-up service and every config. Run setup again.")
                Divider()
                point("Reach the router from outside the house. Everything goes over "
                      + "the local network at 192.168.70.1. There is no remote "
                      + "control.")
            }
        }
    }

    @ViewBuilder
    private var writesCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("What it writes, and where").font(.headline)
                ScopeRow(label: "On the router",
                         value: "The VPN engine, its start-up service, an SSH key for "
                              + "this app, configs in /etc/amneziawg/, links under "
                              + "/data/zltx28/")
                Divider()
                ScopeRow(label: "On this Mac",
                         value: "An SSH key in Application Support, and the remembered "
                              + "list of what is installed. Nothing else")
                Divider()
                ScopeRow(label: "Anywhere else", value: "Nothing")
                Divider()
                HStack(spacing: 4) {
                    Text("ZLT X28 \(model.appVersion)")
                        .font(.system(size: 9.5, weight: .regular))
                        .foregroundStyle(.secondary.opacity(0.55))
                    Text("·").font(.system(size: 9.5)).foregroundStyle(.tertiary)
                    BenignMonsterSignature(height: 9, fontSize: 9, opacity: 0.45)
                }
            }
        }
    }

    @ViewBuilder
    private var closingBox: some View {
        InfoBox(title: "Delete means delete",
                text: "The trash button removes the file from the router outright — the "
                    + "config or link, any older copies of it, and the tunnel if it was "
                    + "the one in use. Nothing is kept on the router in case you change "
                    + "your mind, so keep your own copy of any config you may want again.",
                icon: "trash.circle")
    }

    private func point(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(Color.secondary.opacity(0.55))
                .frame(width: 5, height: 5)
                .padding(.top, 6)
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Shared pieces

struct PageScroll<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(.horizontal, 30)
            .padding(.top, 34)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.paper)
    }
}

struct PageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(Theme.title)
                    .tracking(-0.4)
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(Theme.body)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Card<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Theme.hairline))
    }
}

struct InfoBox: View {
    let title: String
    let text: String
    var icon: String = "info.circle"

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.faint)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(Theme.sectionTitle)
                    .foregroundStyle(Theme.ink)
                Text(text)
                    .font(Theme.body)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .padding(.leading, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One muted line at the top of a page: what this page can change, and what it
/// leaves alone. Quieter than an InfoBox on purpose — it is a boundary marker,
/// not a lesson.
struct ScopeNote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.shield")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 2)
            Text(text)
                .font(Theme.caption)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
    }
}

/// Label above value, for long sentences that would choke a trailing label.
struct ScopeRow: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.callout.weight(.medium))
            Text(value)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).foregroundStyle(Theme.muted).font(Theme.body)
            Spacer(minLength: 12)
            Text(value)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.callout)
    }
}

struct StatusDot: View {
    let ok: Bool

    var body: some View {
        Circle()
            .fill(ok ? Color.green : Color.secondary.opacity(0.45))
            .frame(width: 8, height: 8)
    }
}

struct Chip: View {
    let text: String
    var color: Color = .secondary

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(Theme.label)
                .foregroundStyle(color)
        }
    }
}

struct CountryBadge: View {
    let flag: String
    let name: String

    var body: some View {
        Group {
            if flag.isEmpty {
                Image(systemName: "globe")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(Theme.faint)
            } else {
                Text(flag)
                    .font(.system(size: 17))
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityLabel(name.isEmpty ? "Country not recognised" : name)
    }
}

private struct RowBackdropModifier: ViewModifier {
    let selected: Bool
    let active: Bool
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(selected ? Theme.amber.opacity(0.14)
                      : (active ? Theme.amber.opacity(0.065)
                         : (hovering ? Theme.ink.opacity(0.045) : Color.clear))))
            .animation(.easeOut(duration: 0.12), value: hovering)
            .onHover { hovering = $0 }
    }
}

extension View {
    fileprivate func rowBackdrop(selected: Bool = false,
                                 active: Bool = false) -> some View {
        modifier(RowBackdropModifier(selected: selected, active: active))
    }
}

struct SignalBars: View {
    let level: Int

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(1...5, id: \.self) { step in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(step <= level ? Theme.green
                                        : Theme.faint.opacity(0.45))
                    .frame(width: 5, height: CGFloat(5 + step * 3))
            }
        }
        .accessibilityLabel("Signal \(level) of 5")
    }
}

struct NoticeToast: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(Theme.amber)
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 520, alignment: .leading)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .strokeBorder(Theme.hairlineStrong))
    }
}

struct StepCard<Content: View>: View {
    let number: Int
    let title: String
    let detail: String
    var done: Bool = false
    var caution: String?
    private let content: Content

    init(number: Int, title: String, detail: String, done: Bool = false,
         caution: String? = nil, @ViewBuilder content: () -> Content) {
        self.number = number
        self.title = title
        self.detail = detail
        self.done = done
        self.caution = caution
        self.content = content()
    }

    var body: some View {
        Card {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(done ? Theme.green.opacity(0.16)
                                   : Theme.raised)
                        .frame(width: 28, height: 28)
                    if done {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.green)
                    } else {
                        Text("\(number)")
                            .font(.system(size: 12, weight: .bold).monospacedDigit())
                            .foregroundStyle(Theme.muted)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(.headline)
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let caution {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.orange)
                                .padding(.top, 2)
                            Text(caution)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8)
                            .fill(Color.orange.opacity(0.09)))
                    }
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}


/// Paste the text of a .conf file instead of hunting for it in Finder. This is
/// how a config gets onto the router from a phone screenshot, a chat message, or
/// a provider's web page — the same thing the router's own page now does.
private struct PasteConfigSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var name = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add a VPN config").font(.headline)
            Text("Paste the whole .conf file your VPN provider gave you. It needs an "
                 + "[Interface] section with the private key, and a [Peer] with the "
                 + "server address.")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextEditor(text: $text)
                .font(.system(size: 11.5, design: .monospaced))
                .frame(minHeight: 190)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.hairline))
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("[Interface]\nPrivateKey = …\nAddress = …")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(Theme.faint)
                            .padding(.top, 8).padding(.leading, 6)
                            .allowsHitTesting(false)
                    }
                }

            HStack(spacing: 10) {
                Button {
                    if let raw = NSPasteboard.general.string(forType: .string) {
                        text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                } label: {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.bordered)
                Spacer()
            }

            TextField("Name (optional)", text: $name)
                .textFieldStyle(.roundedBorder)

            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add") { commit() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
    }

    private func commit() {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard body.contains("[Interface]") else {
            error = "This is missing [Interface]. Paste the whole .conf file."
            return
        }
        guard body.contains("[Peer]") || body.contains("Endpoint") else {
            error = "This has no [Peer] with a server address, so there is nothing to connect to."
            return
        }
        let requested = name.trimmingCharacters(in: .whitespacesAndNewlines)
        dismiss()
        Task { await model.pasteConfig(text: body, name: requested.isEmpty ? nil : requested) }
    }
}

/// Add a provider subscription. One web address replaces pasting every link by
/// hand, and Refresh brings in whatever the provider changed later.
private struct AddSubscriptionSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var urlText = ""
    @State private var name = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add a subscription").font(.headline)
            Text("Paste the subscription address from your VPN provider. The app "
                 + "downloads the list — plain links or base64, including Shadowrocket "
                 + "links — and adds every link it understands. You can refresh it later.")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextField("https://provider.example/subscription/…", text: $urlText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))

            HStack(spacing: 10) {
                Button {
                    if let raw = NSPasteboard.general.string(forType: .string) {
                        urlText = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                } label: {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.bordered)
                Spacer()
            }

            TextField("Name (optional)", text: $name)
                .textFieldStyle(.roundedBorder)

            Text("If you leave the name empty, the provider’s host name is used.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Subscription") { commit() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 560)
    }

    private func commit() {
        let url = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = URL(string: url),
              let scheme = parsed.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            error = "The subscription address must start with http:// or https://."
            return
        }
        let requested = name.trimmingCharacters(in: .whitespacesAndNewlines)
        dismiss()
        Task { await model.addSubscription(url: url,
                                           name: requested.isEmpty ? nil : requested) }
    }
}

/// A proper rename dialog: prefilled every time, validated before it submits,
/// and it does not touch the running tunnel.
private struct RenameConfigSheet: View {
    let entry: ConfigEntry
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var error: String?

    init(entry: ConfigEntry) {
        self.entry = entry
        _name = State(initialValue: entry.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Rename config").font(.headline)
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit { commit() }
            Text("Letters, digits, - and _ only. The tunnel keeps running.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Rename") { commit() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 400)
    }

    private func commit() {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "-")
        guard !cleaned.isEmpty else {
            error = "A config needs a name."
            return
        }
        guard cleaned.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else {
            error = "Use letters, digits, - or _ only."
            return
        }
        if cleaned != entry.name {
            let old = entry.name
            Task { await model.renameConfig(old, to: cleaned) }
        }
        dismiss()
    }
}

/// Barely-there Benign Monster maker's signature (auto-tinted template octopus + tiny muted label).
struct BenignMonsterSignature: View {
    var height: CGFloat = 9
    var fontSize: CGFloat = 7.5
    var opacity: Double = 0.30

    private static let mark: NSImage? = {
        guard let url = Bundle.main.url(forResource: "benign-monster-octopus", withExtension: "png"),
              let raw = NSImage(contentsOf: url) else { return nil }
        let copy = (raw.copy() as? NSImage) ?? raw
        copy.isTemplate = true
        return copy
    }()

    var body: some View {
        HStack(spacing: 3.5) {
            if let img = Self.mark {
                Image(nsImage: img)
                    .renderingMode(.template)
                    .interpolation(.high)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(height: height)
                    .accessibilityHidden(true)
            }
            Text("Made by Morad")
                .font(.system(size: fontSize, weight: .regular))
        }
        .foregroundStyle(.secondary.opacity(opacity))
        .help("Benign Monster")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Made by Morad, Benign Monster")
    }
}
