import CoreImage.CIFilterBuiltins
import SwiftUI

// MARK: - Outlet State

struct OutletInfo: Equatable {
    enum State { case unavailable, off, stopped, readyToPair, paired }
    var state: State = .unavailable
    var statusLine: String = ""

    var isInstalled: Bool { state != .unavailable && state != .off }
    var isRunning: Bool { state == .readyToPair || state == .paired }

    static let isSupportedMac: Bool = {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("hw.optional.arm64", &value, &size, nil, 0) == 0 && value == 1
    }()

    static func parse(_ line: String) -> OutletInfo {
        let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let state: State
        if line == "Outlet off" {
            state = .off
        } else if line.hasPrefix("Outlet running"), line.hasSuffix(", paired") {
            state = .paired
        } else if line.hasPrefix("Outlet running") {
            state = .readyToPair
        } else if line.hasPrefix("Outlet ") {
            state = .stopped
        } else {
            state = .unavailable
        }
        return OutletInfo(state: state, statusLine: line)
    }

    static func read(script: URL) -> OutletInfo {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/bin/bash")
        task.arguments = [script.path, "status"]
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return OutletInfo() }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return parse(String(data: data, encoding: .utf8) ?? "")
    }

    static func readPairingCode() -> String? {
        let file = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/homeroost/outlet/pairing-code")
        guard let code = try? String(contentsOf: file, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines), code.hasPrefix("MT:") else { return nil }
        return code
    }
}

// MARK: - Settings

struct OutletSettings: View {
    @ObservedObject var vm: HomeRoostViewModel
    @State private var confirmReset = false

    private var detail: String {
        switch vm.outlet.state {
        case .paired: "Paired. Off sleeps the display. The Mac and the hub stay on."
        case .readyToPair: "Running. Scan the QR code with your iPhone to add it."
        case .stopped: "Installed but not running. Turn it off and on again."
        case .off, .unavailable: "Adds an outlet with this Mac's estimated watts. Off sleeps the display, not the Mac."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(get: { vm.outlet.isInstalled }, set: { vm.setOutletEnabled($0) })) {
                Text("Show this Mac in Apple Home (experimental)")
                    .font(.system(size: 12))
                    .foregroundStyle(vm.isBusy ? HRTheme.disabledFg : HRTheme.ink)
            }
            .disabled(vm.isBusy)

            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(vm.outlet.state == .stopped ? HRTheme.warn : HRTheme.mute)
                .fixedSize(horizontal: false, vertical: true)

            if vm.outlet.isInstalled {
                HStack(spacing: 8) {
                    if vm.outlet.state == .readyToPair {
                        Button("Show QR Code") { vm.showOutletPairing = true }
                            .buttonStyle(ChamferButtonStyle(kind: .primary))
                    }
                    Button("Reset Pairing") { confirmReset = true }
                        .buttonStyle(ChamferButtonStyle(kind: .secondary))
                }
                .disabled(vm.isBusy)
            }
        }
        .alert("Reset the outlet's pairing?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { vm.resetOutlet() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The outlet gets a new QR code and its energy total starts at zero. Remove the old outlet from Apple Home yourself.")
        }
    }
}

// MARK: - Pairing

struct OutletPairingSheet: View {
    @ObservedObject var vm: HomeRoostViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(vm.outlet.state == .paired ? "This Mac is in Apple Home" : "Add this Mac to Apple Home")
                .font(HRTheme.heading(18))
                .foregroundStyle(HRTheme.ink)

            if vm.outlet.state == .paired {
                Text("The outlet is paired. Watts show in Apple Home on iOS 27 or later.")
                    .foregroundStyle(HRTheme.ink)
            } else if let code = vm.outletPairingCode {
                HStack(alignment: .top, spacing: 18) {
                    QRCode(text: code)
                        .frame(width: 190, height: 190)
                    VStack(alignment: .leading, spacing: 9) {
                        Text("1. On your iPhone, open Home and tap + → Add Accessory.")
                        Text("2. Scan this code.")
                        Text("3. Apple Home says the accessory is not certified. Choose Add Anyway.")
                        Text("If macOS asks about devices on your local network, choose Allow.")
                            .foregroundStyle(HRTheme.mute)
                        Text("Anyone with this code can add the outlet until it is paired. Do not share it.")
                            .foregroundStyle(HRTheme.warn)
                    }
                    .foregroundStyle(HRTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("The pairing code could not be read. Turn the outlet off and on again.")
                    .foregroundStyle(HRTheme.warn)
            }

            HStack {
                Spacer()
                Button(vm.outlet.state == .paired ? "Done" : "Close") { vm.showOutletPairing = false }
                    .buttonStyle(ChamferButtonStyle(kind: vm.outlet.state == .paired ? .primary : .secondary))
                    .keyboardShortcut(.cancelAction)
            }
        }
        .font(.system(size: 12.5))
        .padding(20)
        .frame(width: 500)
        .background(HRTheme.window)
        .task { await vm.watchOutletPairing() }
    }
}

private struct QRCode: View {
    let text: String

    private var image: NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: image, size: output.extent.size)
    }

    var body: some View {
        if let image {
            Image(nsImage: image)
                .interpolation(.none)
                .resizable()
                .padding(12)
                .background(Color.white)
                .accessibilityLabel("Pairing QR code")
        }
    }
}

// MARK: - Actions

extension HomeRoostViewModel {
    private var outletScript: URL? { resourceURL("scripts/outlet.sh") }

    var canShowOutlet: Bool {
        OutletInfo.isSupportedMac && resourceURL("homeroost-outlet") != nil && outlet.state != .unavailable
    }

    var outletPairingCode: String? {
        isOutletPreview ? "MT:-24J0AFN00KA0648G00" : OutletInfo.readPairingCode()
    }

    private var isOutletPreview: Bool {
        ProcessInfo.processInfo.environment["HOMEROOST_PREVIEW_OUTLET"] != nil
    }

    func refreshOutlet() {
        switch ProcessInfo.processInfo.environment["HOMEROOST_PREVIEW_OUTLET"] {
        case "off": outlet = OutletInfo(state: .off)
        case "pair": outlet = OutletInfo(state: .readyToPair)
        case "paired": outlet = OutletInfo(state: .paired)
        case "stopped": outlet = OutletInfo(state: .stopped)
        default:
            guard OutletInfo.isSupportedMac, let outletScript else { return }
            outlet = OutletInfo.read(script: outletScript)
        }
    }

    func setOutletEnabled(_ enabled: Bool) {
        guard enabled else {
            runAction(title: "Remove Outlet", admin: false, scriptName: "outlet.sh", extraArgs: ["uninstall"])
            return
        }
        guard let helper = resourceURL("homeroost-outlet") else { return }
        runAction(title: "Show This Mac in Apple Home", admin: false, scriptName: "outlet.sh",
                  extraArgs: ["install", helper.path], onSuccess: showPairingIfNeeded)
    }

    func resetOutlet() {
        runAction(title: "Reset Outlet Pairing", admin: false, scriptName: "outlet.sh",
                  extraArgs: ["reset"], onSuccess: showPairingIfNeeded)
    }

    private func showPairingIfNeeded() {
        showOutletPairing = outlet.state == .readyToPair
    }

    func watchOutletPairing() async {
        guard !isOutletPreview, let outletScript else { return }
        while !Task.isCancelled, outlet.state != .paired {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            let latest = await Task.detached { OutletInfo.read(script: outletScript) }.value
            if !Task.isCancelled, !isBusy { outlet = latest }
        }
    }
}
