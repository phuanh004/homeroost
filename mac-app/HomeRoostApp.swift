import AppKit
import SwiftUI

// MARK: - Theme

enum HRTheme {
    static let chamfer: CGFloat = 14

    nonisolated(unsafe) static var highContrast = false

    static let brandNightTeal = Color(nsColor: rgb(0x12343B))
    static let brandCream     = Color(nsColor: rgb(0xF4EBDD))
    static let brandAmber     = Color(nsColor: rgb(0xFFB84D))

    static let window = dynamic(light: 0xF2F4F7, dark: 0x0B0D11, hcLight: 0xFFFFFF, hcDark: 0x000000)
    static let hero   = dynamic(light: 0xFFFFFF, dark: 0x14181F, hcLight: 0xFFFFFF, hcDark: 0x0A0C10)
    static let card   = dynamic(light: 0xFFFFFF, dark: 0x13171D, hcLight: 0xFFFFFF, hcDark: 0x0A0C10)
    static let card2  = dynamic(light: 0xEAEEF3, dark: 0x1E242D, hcLight: 0xE8ECF2, hcDark: 0x181D24)
    static let logBg  = dynamic(light: 0xF6F8FA, dark: 0x0D1015, hcLight: 0xFFFFFF, hcDark: 0x000000)

    static let ink        = dynamic(light: 0x10141A, dark: 0xF5F3EE, hcLight: 0x000000, hcDark: 0xFFFFFF)
    static let mute       = dynamic(light: 0x3B4452, dark: 0xB7C0CC, hcLight: 0x1F242C, hcDark: 0xE5E9F0)
    static let heroSub    = dynamic(light: 0x3B4452, dark: 0xC8D2DE, hcLight: 0x1F242C, hcDark: 0xE5E9F0)
    static let link       = dynamic(light: 0x2F3845, dark: 0xC4CDD9, hcLight: 0x000000, hcDark: 0xFFFFFF)
    static let disabledFg = dynamic(light: 0x5D6675, dark: 0x8B95A5, hcLight: 0x3D4552, hcDark: 0xB0B8C4)
    static let line       = dynamic(light: 0xC3CAD5, dark: 0x303846, hcLight: 0x434B57, hcDark: 0xA3ABB8)

    static let accent = dynamic(light: 0x6E4100, dark: 0xFFC870, hcLight: 0x4A2A00, hcDark: 0xFFE08A)
    static let ok     = dynamic(light: 0x065438, dark: 0x76EBC0, hcLight: 0x003D27, hcDark: 0x9CF7D3)
    static let warn   = dynamic(light: 0x6B3F00, dark: 0xFFCE73, hcLight: 0x4A2A00, hcDark: 0xFFE08A)
    static let danger = dynamic(light: 0x7F1D1D, dark: 0xFFB3B3, hcLight: 0x5C0000, hcDark: 0xFFC7C7)

    static let primaryBg  = dynamic(light: 0x12343B, dark: 0x1B4B54, hcLight: 0x0B2227, hcDark: 0x0F3D46)
    static let primaryFg  = dynamic(light: 0xFFFFFF, dark: 0xFFFFFF, hcLight: 0xFFFFFF, hcDark: 0xFFFFFF)
    static let dangerBg   = dynamic(light: 0xFDF2F2, dark: 0x2B1F25, hcLight: 0xFFF0F0, hcDark: 0x2D0A0A)
    static let okPillBg   = dynamic(light: 0xE9F0ED, dark: 0x1D3131, hcLight: 0xE6F5EE, hcDark: 0x092B1E)
    static let warnPillBg = dynamic(light: 0xF4EFE8, dark: 0x332D25, hcLight: 0xFFF4DB, hcDark: 0x332200)
    static let offPillBg  = dynamic(light: 0xE6EAF0, dark: 0x232A35, hcLight: 0xE2E6EC, hcDark: 0x1E232B)
    static let bannerBg   = dynamic(light: 0xF4ECDF, dark: 0x231E17, hcLight: 0xFFF6DF, hcDark: 0x241A00)

    static let logoPlate       = dynamic(light: 0xF5F7FA, dark: 0xF4EBDD, hcLight: 0xFFFFFF, hcDark: 0xFFFFFF)
    static let logoPlateBorder = dynamic(light: 0xD2D8E2, dark: 0x3A4250, hcLight: 0x434B57, hcDark: 0xFFE08A)

    static let stripe = Color(nsColor: NSColor(name: nil) { a in
        switch Appearance.match(a, highContrast: highContrast) {
        case .dark:             NSColor(white: 1, alpha: 0.035)
        case .highContrastDark: NSColor(white: 1, alpha: 0.055)
        case .light:            NSColor(white: 0, alpha: 0.030)
        case .highContrastLight:NSColor(white: 0, alpha: 0.045)
        }
    })

    static var borderWidth: CGFloat { highContrast ? 1.5 : 1.0 }

    static func heading(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold)
    }

    enum Appearance: Equatable {
        case light, dark, highContrastLight, highContrastDark

        static func match(_ a: NSAppearance, highContrast: Bool) -> Appearance {
            let name = a.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua])
            let dark = name == .darkAqua || name == .accessibilityHighContrastDarkAqua
            let hc = highContrast || name == .accessibilityHighContrastAqua || name == .accessibilityHighContrastDarkAqua
            return hc ? (dark ? .highContrastDark : .highContrastLight) : (dark ? .dark : .light)
        }
    }

    private static func dynamic(light: UInt32, dark: UInt32, hcLight: UInt32, hcDark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            switch Appearance.match(appearance, highContrast: highContrast) {
            case .light:             rgb(light)
            case .dark:              rgb(dark)
            case .highContrastLight: rgb(hcLight)
            case .highContrastDark:  rgb(hcDark)
            }
        })
    }

    private static func rgb(_ v: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((v >> 16) & 0xFF) / 255,
            green: CGFloat((v >> 8) & 0xFF) / 255,
            blue: CGFloat(v & 0xFF) / 255,
            alpha: 1
        )
    }
}

// MARK: - Chamfer Primitives

struct ChamferShape: InsettableShape {
    var cut: CGFloat = HRTheme.chamfer
    var cornerRadius: CGFloat = 6
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> ChamferShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > 0, r.height > 0 else { return Path() }
        let c = min(cut, min(r.width, r.height) / 3)
        let rad = min(cornerRadius, c * 0.65, min(r.width, r.height) * 0.25)

        let p0 = CGPoint(x: r.minX + c, y: r.minY)
        let p1 = CGPoint(x: r.maxX, y: r.minY)
        let p2 = CGPoint(x: r.maxX, y: r.maxY - c)
        let p3 = CGPoint(x: r.maxX - c, y: r.maxY)
        let p4 = CGPoint(x: r.minX, y: r.maxY)
        let p5 = CGPoint(x: r.minX, y: r.minY + c)
        let start = CGPoint(x: (p0.x + p1.x) / 2, y: r.minY)

        return Path { p in
            p.move(to: start)
            p.addArc(tangent1End: p1, tangent2End: p2, radius: rad)
            p.addArc(tangent1End: p2, tangent2End: p3, radius: rad)
            p.addArc(tangent1End: p3, tangent2End: p4, radius: rad)
            p.addArc(tangent1End: p4, tangent2End: p5, radius: rad)
            p.addArc(tangent1End: p5, tangent2End: p0, radius: rad)
            p.addArc(tangent1End: p0, tangent2End: p1, radius: rad)
            p.closeSubpath()
        }
    }
}

struct DiagonalStripes: View {
    var spacing: CGFloat = 18
    var body: some View {
        Canvas { ctx, size in
            var x = -size.height
            while x < size.width + size.height {
                var path = Path()
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x - size.height, y: size.height))
                ctx.stroke(path, with: .color(HRTheme.stripe), lineWidth: 2)
                x += spacing
            }
        }
        .allowsHitTesting(false)
    }
}

struct ChamferCard<Content: View>: View {
    var fill: Color = HRTheme.card
    var border: Color = HRTheme.line
    var cut: CGFloat = HRTheme.chamfer
    var cornerRadius: CGFloat = 6
    var striped: Bool = false
    var padding: CGFloat = 14
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            ZStack {
                fill
                if striped { DiagonalStripes() }
            }
            .clipShape(ChamferShape(cut: cut, cornerRadius: cornerRadius))
        }
        .overlay(
            ChamferShape(cut: cut, cornerRadius: cornerRadius)
                .inset(by: HRTheme.borderWidth / 2)
                .stroke(border.opacity(HRTheme.highContrast ? 1.0 : 0.85), lineWidth: HRTheme.borderWidth)
        )
    }
}

struct ChamferButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, danger }
    var kind: Kind = .secondary
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color
        let fg: Color
        let stroke: Color
        switch kind {
        case .primary:
            bg = isEnabled ? HRTheme.primaryBg : HRTheme.card2
            fg = isEnabled ? HRTheme.primaryFg : HRTheme.disabledFg
            stroke = isEnabled ? HRTheme.accent.opacity(HRTheme.highContrast ? 1.0 : 0.85) : HRTheme.line
        case .danger:
            bg = isEnabled ? HRTheme.dangerBg : HRTheme.card2
            fg = isEnabled ? HRTheme.danger : HRTheme.disabledFg
            stroke = isEnabled ? HRTheme.danger.opacity(HRTheme.highContrast ? 1.0 : 0.8) : HRTheme.line
        case .secondary:
            bg = HRTheme.card2
            fg = isEnabled ? HRTheme.ink : HRTheme.disabledFg
            stroke = HRTheme.line.opacity(HRTheme.highContrast ? 1.0 : 0.85)
        }

        let lw: CGFloat = HRTheme.highContrast ? 1.5 : 1.0
        let shape = ChamferShape(cut: 7, cornerRadius: 4)
        return configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(fg)
            .background(bg.clipShape(shape))
            .overlay(shape.inset(by: lw / 2).stroke(stroke, lineWidth: lw))
            .opacity(configuration.isPressed ? 0.85 : 1.0)
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .system: "laptopcomputer"
        case .light:  "sun.max.fill"
        case .dark:   "moon.fill"
        }
    }

    var label: String {
        switch self {
        case .system: "System appearance"
        case .light:  "Light appearance"
        case .dark:   "Dark appearance"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light:  NSAppearance(named: .aqua)
        case .dark:   NSAppearance(named: .darkAqua)
        }
    }
}

struct AppearanceSwitcher: View {
    @Binding var mode: AppearanceMode

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppearanceMode.allCases) { item in
                let isSelected = mode == item
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        mode = item
                    }
                } label: {
                    Image(systemName: item.symbol)
                        .font(.system(size: 11.5, weight: isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? HRTheme.ink : HRTheme.mute)
                        .frame(width: 24, height: 22)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(HRTheme.hero)
                                    .shadow(color: .black.opacity(HRTheme.highContrast ? 0 : 0.18), radius: 1.5, y: 0.5)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(HRTheme.highContrast ? HRTheme.line : Color.clear, lineWidth: 1)
                                    )
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(item.label)
                .accessibilityLabel(item.label)
            }
        }
        .padding(3)
        .background(HRTheme.card2, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(HRTheme.line.opacity(HRTheme.highContrast ? 1.0 : 0.8), lineWidth: HRTheme.borderWidth)
        )
    }
}

struct LiveBadge: View {
    enum Style { case off, ready, installed, active }
    let style: Style
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    private var color: Color {
        switch style {
        case .off:       HRTheme.mute
        case .ready:     HRTheme.warn
        case .installed: HRTheme.ok
        case .active:    HRTheme.ok
        }
    }

    private var background: Color {
        switch style {
        case .off:       HRTheme.offPillBg
        case .ready:     HRTheme.warnPillBg
        case .installed: HRTheme.okPillBg
        case .active:    HRTheme.okPillBg
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .overlay {
                    if style == .active {
                        Circle()
                            .stroke(color.opacity(pulse ? 0 : 0.65), lineWidth: pulse ? 6 : 0)
                            .scaleEffect(pulse ? 1.9 : 1)
                    }
                }
            Text(text)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 11)
        .padding(.vertical, 5)
        .background(background, in: Capsule())
        .overlay {
            if HRTheme.highContrast {
                Capsule().stroke(color, lineWidth: 1.25)
            }
        }
        .onAppear { startPulse() }
        .onChange(of: style) { startPulse() }
        .accessibilityElement(children: .combine)
    }

    private func startPulse() {
        pulse = false
        guard style == .active, !reduceMotion else { return }
        withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
            pulse = true
        }
    }
}

struct TablerIcon: View {
    let name: String
    var size: CGFloat = 15

    var body: some View {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("IconsPNG/\(name).png"),
           let nsImage = NSImage(contentsOf: url) {
            Image(nsImage: nsImage)
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: "square")
                .font(.system(size: size - 2))
                .frame(width: size, height: size)
        }
    }
}

// MARK: - Model & ViewModel

struct HubHome: Identifiable, Hashable {
    let id: String
    let name: String
    let joined: Bool

    static func parse(_ statusOutput: String) -> [HubHome] {
        var seen = Set<String>()
        return statusOutput.split(separator: "\n").compactMap { line in
            guard let r = line.range(of: "[homeroost] home-with-hub ") else { return nil }
            var fields: [String: String] = [:]
            var rest = Substring(line[r.upperBound...])
            for key in ["uuid", "hubs", "joined"] {
                guard rest.hasPrefix("\(key)="), let end = rest.firstIndex(of: " ") else { return nil }
                fields[key] = String(rest[rest.index(rest.startIndex, offsetBy: key.count + 1)..<end])
                rest = rest[rest.index(after: end)...]
            }
            guard let id = fields["uuid"], rest.hasPrefix("name="), seen.insert(id).inserted else { return nil }
            return HubHome(id: id, name: String(rest.dropFirst(5)), joined: fields["joined"] == "1")
        }
    }
}

struct APNsKeepaliveStatus: Equatable {
    static let validIntervals = [30, 45, 60]
    static let defaultInterval = 45
    static let launchDaemonPath = "/Library/LaunchDaemons/dev.anhpham.homeroost.apns.plist"

    enum State: Equatable {
        case off
        case active(idle: Int, connections: Int)
        case pausedByKillSwitch
        case inactive
    }

    var state: State = .off
    var launchDaemonInstalled: Bool = false

    var isRunning: Bool {
        if case .active = state { return true }
        return false
    }

    var activeIdleSeconds: Int? {
        if case .active(let idle, _) = state { return idle }
        return nil
    }

    var needsCleanup: Bool {
        !isRunning && (state == .inactive || state == .pausedByKillSwitch || launchDaemonInstalled)
    }

    var statusText: String {
        switch state {
        case .active(let idle, let connections):
            let conn = connections == 1 ? "1 connection" : "\(connections) connections"
            return "Active · \(idle)s · \(conn) · starts at boot"
        case .pausedByKillSwitch:
            return "Paused by kill switch · LaunchDaemon installed"
        case .inactive:
            return launchDaemonInstalled
                ? "Not running · LaunchDaemon installed"
                : "Inactive · leftover files present"
        case .off:
            return "Off · System-wide IPv4 Apple push (port 5223)"
        }
    }

    static func parse(_ statusOutput: String, launchDaemonInstalled: Bool) -> APNsKeepaliveStatus {
        let line = statusOutput
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .last(where: { !$0.isEmpty }) ?? ""

        if line.hasPrefix("APNs keepalive ready |"),
           let idle = firstInt(after: "idle ", in: line),
           let connections = firstInt(after: "active connections ", in: line) {
            return APNsKeepaliveStatus(
                state: .active(idle: idle, connections: connections),
                launchDaemonInstalled: launchDaemonInstalled
            )
        }
        if line.contains("kill switch") {
            return APNsKeepaliveStatus(state: .pausedByKillSwitch, launchDaemonInstalled: launchDaemonInstalled)
        }
        if line.contains("inactive") || launchDaemonInstalled {
            return APNsKeepaliveStatus(state: .inactive, launchDaemonInstalled: launchDaemonInstalled)
        }
        return APNsKeepaliveStatus(state: .off, launchDaemonInstalled: false)
    }

    private static func firstInt(after marker: String, in text: String) -> Int? {
        guard let range = text.range(of: marker) else { return nil }
        let digits = text[range.upperBound...].prefix { $0.isNumber }
        return Int(digits)
    }
}

struct SystemInfo {
    var osVersion: String = "Unknown"
    var arch: String = "Unknown"
    var model: String = "Unknown"
    var sipEnabled: Bool? = nil
    var sipRaw: String = "Checking..."
    var dylibInstalled: Bool = false
    var dylibLoaded: Bool = false
    var persistInstalled: Bool = false
    var keepalive = APNsKeepaliveStatus()
    var hubHomes: [HubHome] = []

    var hubStopsAtRestart: Bool { dylibInstalled && !persistInstalled }

    var badgeStyle: LiveBadge.Style {
        if dylibLoaded { return .active }
        if dylibInstalled { return .installed }
        if sipEnabled == false { return .ready }
        return .off
    }

    var statusLabel: String {
        if dylibLoaded { return "Hub active" }
        if dylibInstalled { return "Installed" }
        if sipEnabled == false { return "Ready (SIP off)" }
        return "Client only"
    }

    var readinessHeadline: String {
        if dylibLoaded { return "This Mac is running your home" }
        if dylibInstalled { return "Almost ready to go" }
        if sipEnabled == false { return "This Mac is ready to be your hub" }
        return "Great for checking in — not for setup"
    }

    var readinessDetail: String {
        if dylibLoaded { return "Keep it plugged in. Open Apple Home on your phone or Mac anytime." }
        if dylibInstalled { return "Tap Refresh on the main screen, or restart this Mac once." }
        if sipEnabled == false { return "Keep it plugged in and awake so your home stays reachable." }
        return "This looks like your main Mac. Open HomeRoost on a spare Mac that stays on."
    }

    var nextStepHint: String {
        if dylibLoaded { return "You're all set — open Apple Home." }
        if dylibInstalled { return "Almost done — tap Refresh or restart." }
        if sipEnabled == false { return "Next: tap Back Up, then Install Hub." }
        return "Run setup on your spare Mac instead."
    }

    var completedSetupSteps: Int {
        if dylibLoaded { return 3 }
        if dylibInstalled { return 2 }
        return 0
    }
}

@MainActor
final class HomeRoostViewModel: ObservableObject {
    @Published var info = SystemInfo()
    @Published var output: String = ""
    @Published var persistOnReboot: Bool = false
    @Published var cleanPersistedOnUninstall: Bool = false
    @Published var joinHomeIDs: Set<String> = []
    @Published var acceptJoinRisk: Bool = false
    @Published var showExperimental: Bool = false
    @Published var keepaliveInterval: Int = APNsKeepaliveStatus.defaultInterval
    private var joinHomesEdited = false
    private var previewHomes: [HubHome] = []
    @Published var showInstallConfirm: Bool = false
    @Published var showWalkthrough: Bool = false
    @Published var walkthroughStep: Int = 0
    @Published var isBusy: Bool = false
    @Published var copiedLog: Bool = false
    @Published var highContrast: Bool = false
    @Published var appearanceMode: AppearanceMode = .system {
        didSet {
            if !isPreviewAppearance {
                UserDefaults.standard.set(appearanceMode.rawValue, forKey: "appearanceMode")
            }
            applyAppearance()
        }
    }

    private var hcOverride: Bool? = nil
    private var isPreviewAppearance: Bool = false
    private var displayObserver: NSObjectProtocol? = nil

    init() {
        let env = ProcessInfo.processInfo.environment
        if env["HOMEROOST_HIGH_CONTRAST"] == "1" {
            hcOverride = true
        }
        if env["HOMEROOST_LIGHT_MODE"] == "1" {
            isPreviewAppearance = true
            appearanceMode = .light
        } else if env["HOMEROOST_DARK_MODE"] == "1" {
            isPreviewAppearance = true
            appearanceMode = .dark
        } else if let saved = UserDefaults.standard.string(forKey: "appearanceMode"),
                  let mode = AppearanceMode(rawValue: saved) {
            appearanceMode = mode
        }
        let savedInterval = UserDefaults.standard.integer(forKey: "apnsKeepaliveInterval")
        if APNsKeepaliveStatus.validIntervals.contains(savedInterval) {
            keepaliveInterval = savedInterval
        }
        applyContrast()
        applyAppearance()
        displayObserver = NotificationCenter.default.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.applyContrast()
            }
        }
        refresh()
    }

    deinit {
        if let obs = displayObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func setAppearanceMode(_ mode: AppearanceMode) {
        isPreviewAppearance = false
        appearanceMode = mode
    }

    func applyAppearance() {
        NSApp?.appearance = appearanceMode.nsAppearance
    }

    func openWalkthrough(step: Int = 0) {
        walkthroughStep = max(0, min(3, step))
        showWalkthrough = true
    }

    func completeWalkthrough() {
        UserDefaults.standard.set(true, forKey: "hasCompletedWalkthrough")
        showWalkthrough = false
    }

    private func applyContrast() {
        let effective = hcOverride ?? NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        HRTheme.highContrast = effective
        highContrast = effective
    }

    private func resourceURL(_ subpath: String) -> URL? {
        guard let res = Bundle.main.resourceURL else { return nil }
        let url = res.appendingPathComponent(subpath)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private func runShell(_ cmd: String) -> (status: Int32, text: String) {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/bin/bash")
        task.arguments = ["-lc", cmd]
        task.standardOutput = pipe
        task.standardError = pipe
        do {
            try task.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            return (task.terminationStatus, String(data: data, encoding: .utf8) ?? "")
        } catch {
            return (-1, error.localizedDescription)
        }
    }

    private func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    func refresh() {
        var next = SystemInfo()
        next.osVersion = runShell("sw_vers -productVersion").text.trimmingCharacters(in: .whitespacesAndNewlines)
        next.arch = runShell("uname -m").text.trimmingCharacters(in: .whitespacesAndNewlines)
        next.model = runShell("sysctl -n hw.model").text.trimmingCharacters(in: .whitespacesAndNewlines)

        let sip = runShell("/usr/bin/csrutil status").text.trimmingCharacters(in: .whitespacesAndNewlines)
        next.sipRaw = sip
        if sip.localizedCaseInsensitiveContains("disabled") {
            next.sipEnabled = false
        } else if sip.localizedCaseInsensitiveContains("enabled") {
            next.sipEnabled = true
        } else {
            next.sipEnabled = nil
        }

        next.dylibInstalled = FileManager.default.fileExists(atPath: "/Library/Apple/usr/lib/libhomeroost.dylib")
        let loaderPath = (NSHomeDirectory() as NSString).appendingPathComponent("Library/LaunchAgents/dev.anhpham.homeroost.loader.plist")
        next.persistInstalled = FileManager.default.fileExists(atPath: loaderPath)

        if let statusScript = resourceURL("scripts/status.sh") {
            let res = runShell("/bin/bash \(shellQuote(statusScript.path))")
            output = res.text
            let daemonInstalled = FileManager.default.fileExists(atPath: APNsKeepaliveStatus.launchDaemonPath)
            if let keepalive = resourceURL("scripts/keepalive.sh") {
                let keepaliveRes = runShell("/bin/bash \(shellQuote(keepalive.path)) status")
                output += "\n" + keepaliveRes.text
                next.keepalive = APNsKeepaliveStatus.parse(keepaliveRes.text, launchDaemonInstalled: daemonInstalled)
                if let activeIdle = next.keepalive.activeIdleSeconds,
                   APNsKeepaliveStatus.validIntervals.contains(activeIdle) {
                    keepaliveInterval = activeIdle
                    UserDefaults.standard.set(activeIdle, forKey: "apnsKeepaliveInterval")
                }
            } else {
                next.keepalive = APNsKeepaliveStatus.parse("", launchDaemonInstalled: daemonInstalled)
            }
            next.dylibLoaded = res.text.contains("/Library/Apple/usr/lib/libhomeroost.dylib")
            next.hubHomes = hubHomesKeptOutOfCopyableOutput(statusScript: statusScript, loaded: next.dylibLoaded)
            let listed = Set(next.hubHomes.map(\.id))
            joinHomeIDs = joinHomesEdited
                ? joinHomeIDs.intersection(listed)
                : Set(next.hubHomes.filter(\.joined).map(\.id))
        } else {
            output = "Bundled scripts/status.sh not found."
        }
        info = next
    }

    private func hubHomesKeptOutOfCopyableOutput(statusScript: URL, loaded: Bool) -> [HubHome] {
        if !previewHomes.isEmpty { return previewHomes }
        guard loaded else { return [] }
        return HubHome.parse(runShell("/bin/bash \(shellQuote(statusScript.path)) --homes").text)
    }

    func copyOutput() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(output, forType: .string)
        copiedLog = true
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            copiedLog = false
        }
    }

    func runAction(title: String, admin: Bool, scriptName: String, extraArgs: [String] = []) {
        guard let scriptURL = resourceURL("scripts/\(scriptName)") else {
            output = "Missing bundled script: \(scriptName)"
            return
        }
        isBusy = true
        output = "[\(title)] Running...\n"

        let actOnSignedInUser = "HOMEROOST_TARGET_UID=\(getuid())"
        var parts = admin ? [actOnSignedInUser] : []
        parts += ["/bin/bash", shellQuote(scriptURL.path)]
        for a in extraArgs {
            parts.append(shellQuote(a))
        }
        let command = parts.joined(separator: " ")
        let useAdmin = admin
        let actionTitle = title

        Task {
            let res = await Task.detached(priority: .userInitiated) { () -> (Int32, String) in
                let task = Process()
                let pipe = Pipe()
                if useAdmin {
                    let escaped = command
                        .replacingOccurrences(of: "\\", with: "\\\\")
                        .replacingOccurrences(of: "\"", with: "\\\"")
                    task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                    task.arguments = ["-e", "do shell script \"\(escaped)\" with administrator privileges"]
                } else {
                    task.executableURL = URL(fileURLWithPath: "/bin/bash")
                    task.arguments = ["-lc", command]
                }
                task.standardOutput = pipe
                task.standardError = pipe
                do {
                    try task.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    task.waitUntilExit()
                    return (task.terminationStatus, String(data: data, encoding: .utf8) ?? "")
                } catch {
                    return (-1, error.localizedDescription)
                }
            }.value
            self.isBusy = false
            let actionOutput = "[\(actionTitle)] exit=\(res.0)\n\n\(res.1)"
            self.refresh()
            self.output = actionOutput + "\n\n=== status after \(actionTitle) ===\n" + self.output
        }
    }

    func previewHubHomes() {
        previewHomes = [
            HubHome(id: "00000000-0000-0000-0000-000000000001", name: "Family Home", joined: false),
            HubHome(id: "00000000-0000-0000-0000-000000000002", name: "Studio", joined: false),
        ]
        joinHomesEdited = true
        joinHomeIDs = [previewHomes[1].id]
        info.hubHomes = previewHomes
        showExperimental = ProcessInfo.processInfo.environment["HOMEROOST_PREVIEW_EXPERIMENTAL_OPEN"] == "1"
    }

    func joinBinding(_ home: HubHome) -> Binding<Bool> {
        Binding(
            get: { self.joinHomeIDs.contains(home.id) },
            set: { on in
                self.joinHomesEdited = true
                self.acceptJoinRisk = false
                if on { self.joinHomeIDs.insert(home.id) } else { self.joinHomeIDs.remove(home.id) }
            }
        )
    }

    var experimentalHeaderTitle: String {
        var parts: [String] = []
        if !joinHomeIDs.isEmpty {
            parts.append("\(joinHomeIDs.count) home\(joinHomeIDs.count == 1 ? "" : "s") joined")
        }
        if info.keepalive.isRunning {
            parts.append("APNs active")
        } else if info.keepalive.needsCleanup {
            parts.append("APNs stopped")
        }
        return parts.isEmpty ? "Experimental settings" : "Experimental settings · " + parts.joined(separator: " · ")
    }

    var experimentalHeaderColor: Color {
        if !joinHomeIDs.isEmpty || info.keepalive.needsCleanup { return HRTheme.warn }
        if info.keepalive.isRunning { return HRTheme.ok }
        return HRTheme.mute
    }

    var keepaliveBinding: Binding<Bool> {
        Binding(
            get: { self.info.keepalive.isRunning },
            set: { on in self.setKeepaliveEnabled(on) }
        )
    }

    var keepaliveIntervalBinding: Binding<Int> {
        Binding(
            get: { self.keepaliveInterval },
            set: { seconds in self.setKeepaliveInterval(seconds) }
        )
    }

    func setKeepaliveEnabled(_ enable: Bool) {
        guard !isBusy else { return }
        if enable {
            let subcommand = info.keepalive.needsCleanup ? "restart" : "start"
            runAction(
                title: "Start APNs Keepalive",
                admin: true,
                scriptName: "keepalive.sh",
                extraArgs: [subcommand, String(keepaliveInterval)]
            )
        } else {
            runAction(
                title: "Stop APNs Keepalive",
                admin: true,
                scriptName: "keepalive.sh",
                extraArgs: ["stop"]
            )
        }
    }

    func setKeepaliveInterval(_ seconds: Int) {
        guard APNsKeepaliveStatus.validIntervals.contains(seconds), !isBusy else { return }
        if info.keepalive.isRunning {
            guard info.keepalive.activeIdleSeconds != seconds else { return }
            runAction(
                title: "Update APNs Keepalive",
                admin: true,
                scriptName: "keepalive.sh",
                extraArgs: ["restart", String(seconds)]
            )
            return
        }
        keepaliveInterval = seconds
        UserDefaults.standard.set(seconds, forKey: "apnsKeepaliveInterval")
    }

    func performInstall() {
        guard joinHomeIDs.isEmpty || acceptJoinRisk else { return }
        showInstallConfirm = false
        guard let dylibURL = resourceURL("libhomeroost.dylib") else {
            output = "Missing bundled libhomeroost.dylib"
            return
        }
        var args: [String] = []
        if persistOnReboot {
            args.append("--persist")
        }
        if !joinHomeIDs.isEmpty {
            args += ["--all-homes=" + joinHomeIDs.sorted().joined(separator: ","), "--accept-risk"]
        }
        args.append(dylibURL.path)
        runAction(title: "Install HomeRoost", admin: true, scriptName: "install.sh", extraArgs: args)
    }

    func performUninstall() {
        let args = cleanPersistedOnUninstall ? ["--clean-persisted"] : []
        runAction(title: "Uninstall HomeRoost", admin: true, scriptName: "uninstall.sh", extraArgs: args)
    }
}

// MARK: - Views

struct InfoRow: View {
    let icon: String
    let label: String
    let value: String
    var valueColor: Color = HRTheme.ink
    var iconColor: Color = HRTheme.mute

    var body: some View {
        HStack(spacing: 8) {
            TablerIcon(name: icon, size: 15)
                .foregroundStyle(iconColor)
            Text(label)
                .font(.system(size: 12.5))
                .foregroundStyle(HRTheme.mute)
                .frame(width: 92, alignment: .leading)
            Text(value)
                .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(valueColor)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
    }
}

struct BrandLogoBadge: View {
    var size: CGFloat = 52

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(HRTheme.logoPlate)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(HRTheme.highContrast ? 0 : 0.22), radius: 4, y: 1.5)
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(
                            HRTheme.highContrast ? HRTheme.logoPlateBorder : HRTheme.logoPlateBorder.opacity(0.45),
                            lineWidth: HRTheme.highContrast ? 2 : 0.75
                        )
                )
            if let url = Bundle.main.resourceURL?.appendingPathComponent("HomeRoost.icns"),
               let icon = NSImage(contentsOf: url) {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .scaledToFit()
                    .frame(width: size - 4, height: size - 4)
            } else {
                TablerIcon(name: "home-cog", size: size * 0.56)
                    .foregroundStyle(HRTheme.brandNightTeal)
            }
        }
    }
}

struct InstallConfirmSheet: View {
    @ObservedObject var vm: HomeRoostViewModel

    private var fileCountLabel: String {
        vm.persistOnReboot ? "4 files" : "2 files"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(HRTheme.warnPillBg)
                        .frame(width: 42, height: 42)
                        .overlay {
                            if HRTheme.highContrast {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(HRTheme.accent, lineWidth: 1.5)
                            }
                        }
                    TablerIcon(name: "download", size: 20)
                        .foregroundStyle(HRTheme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Confirm Hub Install")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(HRTheme.ink)
                    Text("Review every file written before entering your admin password.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(HRTheme.heroSub)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(fileCountLabel)
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(HRTheme.mute)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(HRTheme.offPillBg, in: Capsule())
                    .overlay {
                        if HRTheme.highContrast {
                            Capsule().stroke(HRTheme.line, lineWidth: 1.25)
                        }
                    }
            }
            .padding(14)
            .background {
                ZStack {
                    HRTheme.hero
                    DiagonalStripes()
                }
                .clipShape(ChamferShape(cut: 12, cornerRadius: 6))
            }
            .overlay(
                ChamferShape(cut: 12, cornerRadius: 6)
                    .inset(by: HRTheme.borderWidth / 2)
                    .stroke(HRTheme.line.opacity(HRTheme.highContrast ? 1.0 : 0.85), lineWidth: HRTheme.borderWidth)
            )

            ChamferCard(cut: 12, cornerRadius: 6, padding: 14) {
                Text("FILES WRITTEN · NO APPLE SYSTEM FILES MODIFIED")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(HRTheme.mute)

                VStack(spacing: 8) {
                    fileRow(
                        icon: "plug-connected",
                        label: "Hub shim library",
                        path: "/Library/Apple/usr/lib/libhomeroost.dylib"
                    )
                    fileRow(
                        icon: "home-cog",
                        label: "LaunchAgent copy (loaded instead of stock)",
                        path: "/Library/Application Support/homeroost/com.apple.homed.plist"
                    )
                    if vm.persistOnReboot {
                        fileRow(
                            icon: "refresh",
                            label: "Reboot loader LaunchAgent (--persist)",
                            path: "~/Library/LaunchAgents/dev.anhpham.homeroost.loader.plist"
                        )
                        fileRow(
                            icon: "cpu",
                            label: "Reload helper script (--persist)",
                            path: "/Library/Application Support/homeroost/reload_homed.sh"
                        )
                    }
                }
                .padding(.top, 2)
            }

            HStack(alignment: .center, spacing: 9) {
                TablerIcon(name: "shield-lock", size: 16)
                    .foregroundStyle(HRTheme.ok)
                Text("Reversible anytime via Uninstall — restores stock com.apple.homed.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(HRTheme.ink)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .background(HRTheme.card2, in: ChamferShape(cut: 10, cornerRadius: 5))
            .overlay(
                ChamferShape(cut: 10, cornerRadius: 5)
                    .inset(by: HRTheme.borderWidth / 2)
                    .stroke(HRTheme.line.opacity(HRTheme.highContrast ? 1.0 : 0.75), lineWidth: HRTheme.borderWidth)
            )

            if !vm.joinHomeIDs.isEmpty {
                joinRiskBox
            }

            HStack(spacing: 10) {
                Spacer()
                Button {
                    vm.showInstallConfirm = false
                } label: {
                    HStack(spacing: 5) {
                        TablerIcon(name: "x", size: 13)
                        Text("Cancel")
                    }
                }
                .buttonStyle(ChamferButtonStyle(kind: .secondary))

                Button {
                    vm.performInstall()
                } label: {
                    HStack(spacing: 6) {
                        TablerIcon(name: "shield-lock", size: 13)
                        Text("Continue to Admin Prompt")
                    }
                }
                .buttonStyle(ChamferButtonStyle(kind: .primary))
                .disabled(!vm.joinHomeIDs.isEmpty && !vm.acceptJoinRisk)
            }
        }
        .padding(18)
        .frame(width: 608)
        .background(HRTheme.window)
        .id(vm.highContrast)
    }

    private var joinRiskBox: some View {
        let names = vm.info.hubHomes.filter { vm.joinHomeIDs.contains($0.id) }.map(\.name)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TablerIcon(name: "alert-triangle", size: 16)
                    .foregroundStyle(HRTheme.warn)
                Text("Experimental: joining \(names.joined(separator: ", "))")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(HRTheme.ink)
            }
            Text("These homes already have an Apple TV or HomePod. This Mac joins them as one more hub, and Apple Home may make it the main one. If this Mac sleeps, restarts or loses HomeRoost, remote access and automations in these homes can stop until another hub takes over. Everyone in these homes is affected. Not tested yet: please report what happens on GitHub.")
                .font(.system(size: 12))
                .foregroundStyle(HRTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Toggle(isOn: $vm.acceptJoinRisk) {
                Text("I understand the risk and accept it")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(HRTheme.ink)
            }
        }
        .padding(13)
        .background(HRTheme.warnPillBg, in: ChamferShape(cut: 10, cornerRadius: 5))
        .overlay(
            ChamferShape(cut: 10, cornerRadius: 5)
                .inset(by: HRTheme.borderWidth / 2)
                .stroke(HRTheme.warn.opacity(0.8), lineWidth: HRTheme.borderWidth)
        )
    }

    private func fileRow(icon: String, label: String, path: String) -> some View {
        HStack(alignment: .center, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(HRTheme.hero)
                    .frame(width: 30, height: 30)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(HRTheme.line.opacity(HRTheme.highContrast ? 1.0 : 0.6), lineWidth: 1)
                    )
                TablerIcon(name: icon, size: 15)
                    .foregroundStyle(HRTheme.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(HRTheme.mute)
                Text(path)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(HRTheme.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HRTheme.card2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(HRTheme.highContrast ? HRTheme.line : HRTheme.line.opacity(0.45), lineWidth: 1)
        )
    }
}

struct WalkthroughSheet: View {
    @ObservedObject var vm: HomeRoostViewModel
    private let totalSteps = 4

    private var headerIcon: String {
        switch vm.walkthroughStep {
        case 0:  "home-cog"
        case 1:  "device-desktop"
        case 2:  "download"
        default: "check"
        }
    }

    private var headerTitle: String {
        switch vm.walkthroughStep {
        case 0:  "Meet HomeRoost"
        case 1:  "Is this Mac ready?"
        case 2:  "3 quick taps to set up"
        default: "You're ready"
        }
    }

    private var headerSubtitle: String {
        switch vm.walkthroughStep {
        case 0:  "Turn a spare Mac into your Apple Home hub."
        case 1:  "We checked this Mac for you."
        case 2:  "Just follow along in order."
        default: "Your home, running quietly in the background."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(vm.walkthroughStep == 3 ? HRTheme.okPillBg : HRTheme.warnPillBg)
                        .frame(width: 42, height: 42)
                        .overlay {
                            if HRTheme.highContrast {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(vm.walkthroughStep == 3 ? HRTheme.ok : HRTheme.accent, lineWidth: 1.5)
                            }
                        }
                    TablerIcon(name: headerIcon, size: 20)
                        .foregroundStyle(vm.walkthroughStep == 3 ? HRTheme.ok : HRTheme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(headerTitle)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(HRTheme.ink)
                    Text(headerSubtitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(HRTheme.heroSub)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text("Step \(vm.walkthroughStep + 1) of \(totalSteps)")
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(HRTheme.mute)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(HRTheme.offPillBg, in: Capsule())
                    .overlay {
                        if HRTheme.highContrast {
                            Capsule().stroke(HRTheme.line, lineWidth: 1.25)
                        }
                    }
            }
            .padding(14)
            .background {
                ZStack {
                    HRTheme.hero
                    DiagonalStripes()
                }
                .clipShape(ChamferShape(cut: 12, cornerRadius: 6))
            }
            .overlay(
                ChamferShape(cut: 12, cornerRadius: 6)
                    .inset(by: HRTheme.borderWidth / 2)
                    .stroke(HRTheme.line.opacity(HRTheme.highContrast ? 1.0 : 0.85), lineWidth: HRTheme.borderWidth)
            )

            ChamferCard(cut: 12, cornerRadius: 6, padding: 14) {
                switch vm.walkthroughStep {
                case 0:
                    stepLabel("THE SHORT VERSION")
                    guideRow(
                        icon: "home-cog",
                        iconTint: HRTheme.accent,
                        title: "Control home from anywhere",
                        detail: "Lights, locks, and routines work even when you're away."
                    )
                    guideRow(
                        icon: "shield-lock",
                        iconTint: HRTheme.ok,
                        title: "Your main Mac stays safe",
                        detail: "Nothing changes unless a Mac is ready for setup."
                    )
                    guideRow(
                        icon: "trash",
                        iconTint: HRTheme.mute,
                        title: "Undo in one click",
                        detail: "Changed your mind? Uninstall puts everything back."
                    )
                case 1:
                    HStack {
                        stepLabel("THIS MAC")
                        Spacer()
                        LiveBadge(style: vm.info.badgeStyle, text: vm.info.statusLabel)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(vm.info.readinessHeadline)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(HRTheme.ink)
                        Text(vm.info.readinessDetail)
                            .font(.system(size: 12.5))
                            .foregroundStyle(HRTheme.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(HRTheme.card2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(HRTheme.highContrast ? HRTheme.line : HRTheme.line.opacity(0.45), lineWidth: 1)
                    )
                    HStack(spacing: 14) {
                        Text("\(vm.info.model) · macOS \(vm.info.osVersion)")
                            .font(.system(size: 11.5).monospacedDigit())
                            .foregroundStyle(HRTheme.mute)
                        Spacer()
                        Text(vm.info.sipEnabled == false ? "Setup unlocked" : "Setup locked for safety")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(vm.info.sipEnabled == false ? HRTheme.warn : HRTheme.ok)
                    }
                    .padding(.top, 2)
                case 2:
                    HStack {
                        stepLabel("YOUR NEXT MOVE")
                        Spacer()
                        Text(vm.info.nextStepHint)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(vm.info.dylibLoaded ? HRTheme.ok : HRTheme.accent)
                            .lineLimit(1)
                    }
                    numberedRow(
                        num: "1",
                        done: vm.info.completedSetupSteps >= 1,
                        title: "Save a backup",
                        detail: "Tap Back Up first — just in case, takes two seconds."
                    )
                    numberedRow(
                        num: "2",
                        done: vm.info.completedSetupSteps >= 2,
                        title: "Turn it on",
                        detail: "Tap Install Hub. We show every change before asking."
                    )
                    numberedRow(
                        num: "3",
                        done: vm.info.completedSetupSteps >= 3,
                        title: "Open Apple Home",
                        detail: "Reopen the Home app and your Automations show up."
                    )
                default:
                    stepLabel("GOOD TO KNOW")
                    guideRow(
                        icon: "refresh",
                        iconTint: HRTheme.ok,
                        title: "Keep your spare Mac awake",
                        detail: "Leave it plugged in so your home works from anywhere."
                    )
                    guideRow(
                        icon: "copy",
                        iconTint: HRTheme.accent,
                        title: "Need help later?",
                        detail: "Tap Refresh or Copy if something ever looks off."
                    )
                    guideRow(
                        icon: "home-cog",
                        iconTint: HRTheme.mute,
                        title: "See this guide again",
                        detail: "Tap the ? button at the top right anytime."
                    )
                }
            }
            .frame(minHeight: 196, alignment: .topLeading)

            ZStack {
                HStack(spacing: 6) {
                    ForEach(0..<totalSteps, id: \.self) { idx in
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                vm.walkthroughStep = idx
                            }
                        } label: {
                            Capsule()
                                .fill(idx == vm.walkthroughStep ? HRTheme.accent : HRTheme.line)
                                .frame(width: idx == vm.walkthroughStep ? 18 : 7, height: 7)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Go to step \(idx + 1)")
                    }
                }

                HStack(spacing: 10) {
                    if vm.walkthroughStep < totalSteps - 1 {
                        Button("Skip") {
                            vm.completeWalkthrough()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(HRTheme.mute)
                    }

                    Spacer()

                    if vm.walkthroughStep > 0 {
                        Button("Back") {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                vm.walkthroughStep -= 1
                            }
                        }
                        .buttonStyle(ChamferButtonStyle(kind: .secondary))
                    }

                    Button {
                        if vm.walkthroughStep < totalSteps - 1 {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                vm.walkthroughStep += 1
                            }
                        } else {
                            vm.completeWalkthrough()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(vm.walkthroughStep < totalSteps - 1 ? "Next" : "Let's Go")
                            if vm.walkthroughStep == totalSteps - 1 {
                                TablerIcon(name: "check", size: 13)
                            }
                        }
                    }
                    .buttonStyle(ChamferButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(18)
        .frame(width: 656)
        .background(HRTheme.window)
        .id(vm.highContrast)
    }

    private func stepLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .tracking(0.6)
            .foregroundStyle(HRTheme.mute)
    }

    private func guideRow(icon: String, iconTint: Color, title: String, detail: String) -> some View {
        HStack(alignment: .center, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(HRTheme.hero)
                    .frame(width: 30, height: 30)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(HRTheme.line.opacity(HRTheme.highContrast ? 1.0 : 0.6), lineWidth: 1)
                    )
                TablerIcon(name: icon, size: 15)
                    .foregroundStyle(iconTint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(HRTheme.ink)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(HRTheme.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HRTheme.card2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(HRTheme.highContrast ? HRTheme.line : HRTheme.line.opacity(0.45), lineWidth: 1)
        )
    }

    private func numberedRow(num: String, done: Bool, title: String, detail: String) -> some View {
        HStack(alignment: .center, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(done ? HRTheme.okPillBg : HRTheme.warnPillBg)
                    .frame(width: 30, height: 30)
                    .overlay {
                        if HRTheme.highContrast {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(done ? HRTheme.ok : HRTheme.accent, lineWidth: 1.25)
                        }
                    }
                if done {
                    TablerIcon(name: "check", size: 15)
                        .foregroundStyle(HRTheme.ok)
                } else {
                    Text(num)
                        .font(.system(size: 12.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(HRTheme.accent)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(HRTheme.ink)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(HRTheme.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HRTheme.card2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(HRTheme.highContrast ? HRTheme.line : HRTheme.line.opacity(0.45), lineWidth: 1)
        )
    }
}

struct ContentView: View {
    @StateObject private var vm = HomeRoostViewModel()
    @ObservedObject var updates: UpdateController

    private var updateSheetWhenNothingElseIsOpen: Binding<Bool> {
        Binding(
            get: { updates.isSheetPresented && !vm.showWalkthrough && !vm.showInstallConfirm },
            set: { updates.isSheetPresented = $0 }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ChamferCard(fill: HRTheme.hero, border: HRTheme.line, striped: true, padding: 14) {
                HStack(spacing: 10) {
                    BrandLogoBadge(size: 52)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("HomeRoost")
                            .font(HRTheme.heading(22))
                            .foregroundStyle(HRTheme.ink)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Text("Use an always-on spare Mac as an Apple Home hub")
                            .font(.system(size: 12.5))
                            .foregroundStyle(HRTheme.heroSub)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Spacer(minLength: 10)

                    LiveBadge(style: vm.info.badgeStyle, text: vm.info.statusLabel)

                    AppearanceSwitcher(mode: Binding(
                        get: { vm.appearanceMode },
                        set: { vm.setAppearanceMode($0) }
                    ))

                    Button {
                        vm.openWalkthrough(step: 0)
                    } label: {
                        Image(systemName: "questionmark")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 10, height: 14)
                    }
                    .buttonStyle(ChamferButtonStyle(kind: .secondary))
                    .help("Open setup walkthrough")
                    .accessibilityLabel("Open setup walkthrough")

                    Button {
                        vm.refresh()
                    } label: {
                        HStack(spacing: 5) {
                            TablerIcon(name: "refresh", size: 13)
                            Text("Refresh")
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .buttonStyle(ChamferButtonStyle(kind: .secondary))
                    .disabled(vm.isBusy)
                }
            }

            HStack(alignment: .top, spacing: 12) {
                ChamferCard(cut: 12, padding: 14) {
                    Text("THIS MAC")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(HRTheme.mute)
                    InfoRow(icon: "cpu", label: "Model / Arch", value: "\(vm.info.model) (\(vm.info.arch))")
                    InfoRow(icon: "device-desktop", label: "macOS", value: vm.info.osVersion)
                    InfoRow(
                        icon: vm.info.sipEnabled == false ? "shield-off" : "shield-lock",
                        label: "SIP Status",
                        value: vm.info.sipEnabled == false ? "Disabled" : (vm.info.sipEnabled == true ? "Enabled" : vm.info.sipRaw),
                        valueColor: vm.info.sipEnabled == false ? HRTheme.warn : HRTheme.ok,
                        iconColor: vm.info.sipEnabled == false ? HRTheme.warn : HRTheme.ok
                    )
                    InfoRow(
                        icon: "plug-connected",
                        label: "Hub Library",
                        value: vm.info.dylibLoaded ? "Loaded in homed" : (vm.info.dylibInstalled ? "Installed (idle)" : "Not installed"),
                        valueColor: vm.info.dylibLoaded ? HRTheme.ok : HRTheme.ink,
                        iconColor: vm.info.dylibLoaded ? HRTheme.ok : HRTheme.mute
                    )
                }
                .frame(maxWidth: .infinity)

                ChamferCard(cut: 12, padding: 14) {
                    HStack {
                        Text("ACTIONS")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.6)
                            .foregroundStyle(HRTheme.mute)
                        Spacer()
                        Text(vm.isBusy ? "Working…" : vm.info.nextStepHint)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(vm.info.dylibLoaded ? HRTheme.ok : HRTheme.accent)
                            .lineLimit(1)
                    }

                    let installDisabled = vm.info.sipEnabled != false || vm.isBusy
                    let uninstallDisabled = vm.isBusy || !vm.info.dylibInstalled

                    Toggle(isOn: $vm.persistOnReboot) {
                        Text("Restart after reboot (--persist)")
                            .font(.system(size: 12))
                            .foregroundStyle(installDisabled ? HRTheme.disabledFg : HRTheme.ink)
                    }
                    .disabled(installDisabled)

                    if vm.info.hubStopsAtRestart {
                        Text("After a restart, this Mac may stop being a hub. Turn on the option above and install again.")
                            .font(.system(size: 11))
                            .foregroundStyle(HRTheme.warn)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button {
                        vm.showExperimental.toggle()
                    } label: {
                        HStack(spacing: 6) {
                            TablerIcon(name: "home-cog", size: 13)
                            Text(vm.experimentalHeaderTitle)
                                .font(.system(size: 12, weight: .semibold))
                            Spacer()
                            Text(vm.showExperimental ? "Hide" : "Show")
                                .font(.system(size: 11.5))
                        }
                        .foregroundStyle(vm.experimentalHeaderColor)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if vm.showExperimental {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Toggle(isOn: vm.keepaliveBinding) {
                                    Text("APNs Keepalive")
                                        .font(.system(size: 12))
                                        .foregroundStyle(vm.isBusy ? HRTheme.disabledFg : HRTheme.ink)
                                }
                                .disabled(vm.isBusy)

                                Spacer()

                                Picker("", selection: vm.keepaliveIntervalBinding) {
                                    ForEach(APNsKeepaliveStatus.validIntervals, id: \.self) { seconds in
                                        Text("\(seconds) seconds").tag(seconds)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 112)
                                .disabled(vm.isBusy)
                            }

                            HStack(spacing: 6) {
                                Circle()
                                    .fill(vm.info.keepalive.isRunning
                                          ? HRTheme.ok
                                          : (vm.info.keepalive.needsCleanup ? HRTheme.warn : HRTheme.mute.opacity(0.45)))
                                    .frame(width: 6, height: 6)
                                Text(vm.info.keepalive.statusText)
                                    .font(.system(size: 11))
                                    .foregroundStyle(vm.info.keepalive.needsCleanup ? HRTheme.warn : HRTheme.mute)
                                    .fixedSize(horizontal: false, vertical: true)
                                if vm.info.keepalive.needsCleanup {
                                    Spacer()
                                    Button("Stop") {
                                        vm.setKeepaliveEnabled(false)
                                    }
                                    .font(.system(size: 11, weight: .semibold))
                                    .buttonStyle(.link)
                                    .disabled(vm.isBusy)
                                }
                            }
                        }
                        .help("Use a local TCP relay as a LaunchDaemon for new IPv4 Apple push connections on port 5223. Starts at boot once enabled and requires administrator approval.")

                        if vm.info.hubHomes.isEmpty {
                            Text("Homes with an Apple TV or HomePod show up here after the first install. Install, then tap Refresh.")
                                .font(.system(size: 11))
                                .foregroundStyle(HRTheme.mute)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text("Also join homes with an Apple TV or HomePod (experimental, untested)")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(installDisabled ? HRTheme.disabledFg : HRTheme.warn)
                            ForEach(vm.info.hubHomes) { home in
                                Toggle(isOn: vm.joinBinding(home)) {
                                    Text(home.name)
                                        .font(.system(size: 12))
                                        .foregroundStyle(installDisabled ? HRTheme.disabledFg : HRTheme.ink)
                                }
                                .disabled(installDisabled)
                            }
                        }
                    }

                    Toggle(isOn: $vm.cleanPersistedOnUninstall) {
                        Text("Clean persisted rows on uninstall")
                            .font(.system(size: 12))
                            .foregroundStyle(uninstallDisabled ? HRTheme.disabledFg : HRTheme.ink)
                    }
                    .disabled(uninstallDisabled)

                    HStack(spacing: 8) {
                        Button {
                            vm.showInstallConfirm = true
                        } label: {
                            HStack(spacing: 5) {
                                TablerIcon(name: "download", size: 13)
                                Text("Install Hub")
                            }
                        }
                        .buttonStyle(ChamferButtonStyle(kind: .primary))
                        .disabled(installDisabled)

                        Button {
                            vm.runAction(title: "Back Up", admin: false, scriptName: "backup.sh")
                        } label: {
                            HStack(spacing: 5) {
                                TablerIcon(name: "database-export", size: 13)
                                Text("Back Up")
                            }
                        }
                        .buttonStyle(ChamferButtonStyle(kind: .secondary))
                        .disabled(vm.isBusy)

                        Button {
                            vm.performUninstall()
                        } label: {
                            HStack(spacing: 5) {
                                TablerIcon(name: "trash", size: 13)
                                Text("Uninstall")
                            }
                        }
                        .buttonStyle(ChamferButtonStyle(kind: .danger))
                        .disabled(uninstallDisabled)
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity)
            }

            if vm.info.sipEnabled != false {
                HStack(spacing: 0) {
                    Rectangle().fill(HRTheme.accent).frame(width: 4)
                    HStack(alignment: .center, spacing: 10) {
                        TablerIcon(name: "alert-triangle", size: 17)
                            .foregroundStyle(HRTheme.warn)
                        Text("SIP is enabled on this Mac. HomeRoost requires SIP off on the hub Mac and will not modify com.apple.homed here. You can still use this Mac as an Apple Home client.")
                            .font(.system(size: 12))
                            .foregroundStyle(HRTheme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
                .background(HRTheme.bannerBg)
                .clipShape(ChamferShape(cut: 10, cornerRadius: 5))
                .overlay(
                    ChamferShape(cut: 10, cornerRadius: 5)
                        .inset(by: HRTheme.borderWidth / 2)
                        .stroke(HRTheme.accent.opacity(HRTheme.highContrast ? 1.0 : 0.45), lineWidth: HRTheme.borderWidth)
                )
            }

            ChamferCard(cut: 12, padding: 13) {
                HStack {
                    Text("STATUS & OUTPUT")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(HRTheme.mute)
                    Spacer()
                    Button {
                        vm.copyOutput()
                    } label: {
                        HStack(spacing: 4) {
                            TablerIcon(name: vm.copiedLog ? "check" : "copy", size: 13)
                            Text(vm.copiedLog ? "Copied" : "Copy")
                        }
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(vm.copiedLog ? HRTheme.ok : HRTheme.mute)
                    }
                    .buttonStyle(.plain)
                }

                ScrollView {
                    Text(vm.output.isEmpty ? "No output yet." : vm.output)
                        .font(.system(size: 11.5, design: .monospaced))
                        .lineSpacing(2)
                        .foregroundStyle(HRTheme.ink)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .frame(maxWidth: .infinity, minHeight: 178, idealHeight: 196, maxHeight: 214)
                .background(HRTheme.logBg)
                .clipShape(ChamferShape(cut: 8, cornerRadius: 4))
                .overlay(
                    ChamferShape(cut: 8, cornerRadius: 4)
                        .inset(by: HRTheme.borderWidth / 2)
                        .stroke(HRTheme.line.opacity(HRTheme.highContrast ? 1.0 : 0.8), lineWidth: HRTheme.borderWidth)
                )
            }

            HStack {
                Text("v\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?") · Ad-hoc signed universal build (arm64 + x86_64) · Tested on macOS 15.8.x and 14.8.x")
                    .font(.system(size: 11.5))
                    .foregroundStyle(HRTheme.mute)
                Spacer()
                UpdateFooterButton(updates: updates)
                    .font(.system(size: 11.5, weight: .semibold))
                if let url = URL(string: "https://github.com/phuanh004/homeroost") {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            TablerIcon(name: "brand-github", size: 13)
                            Text("GitHub")
                        }
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(HRTheme.link)
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 840)
        .fixedSize(horizontal: false, vertical: true)
        .background(HRTheme.window)
        .id(vm.highContrast)
        .sheet(isPresented: $vm.showInstallConfirm) {
            InstallConfirmSheet(vm: vm)
                .onAppear { vm.acceptJoinRisk = false }
        }
        .sheet(isPresented: $vm.showWalkthrough) {
            WalkthroughSheet(vm: vm)
        }
        .sheet(isPresented: updateSheetWhenNothingElseIsOpen) {
            UpdateSheet(updates: updates, isHubBusy: vm.isBusy)
        }
        .onAppear {
            vm.applyAppearance()
            let env = ProcessInfo.processInfo.environment
            if env["HOMEROOST_PREVIEW_UPDATE"] == "1" {
                updates.showPreview()
            } else {
                updates.start()
            }
            if env["HOMEROOST_PREVIEW_PERSIST"] == "1" {
                vm.persistOnReboot = true
            }
            if env["HOMEROOST_PREVIEW_HUB_HOMES"] == "1" {
                vm.previewHubHomes()
            }
            if env["HOMEROOST_PREVIEW_INSTALL_SHEET"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    vm.showInstallConfirm = true
                }
            } else if env["HOMEROOST_PREVIEW_WALKTHROUGH"] == "1" {
                let step = Int(env["HOMEROOST_PREVIEW_WALKTHROUGH_STEP"] ?? "0") ?? 0
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    vm.openWalkthrough(step: step)
                }
            } else if env["HOMEROOST_SKIP_WALKTHROUGH"] != "1",
                      !UserDefaults.standard.bool(forKey: "hasCompletedWalkthrough") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    vm.openWalkthrough(step: 0)
                }
            }
        }
    }
}

@main
struct HomeRoostApp: App {
    @StateObject private var updates = UpdateController()

    var body: some Scene {
        WindowGroup("HomeRoost") {
            ContentView(updates: updates)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { Task { await updates.checkNow() } }
                    .disabled(updates.isWorking)
            }
        }
        Settings {
            UpdateSettingsView(updates: updates)
        }
    }
}
