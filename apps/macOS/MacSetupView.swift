import SwiftUI
import AppKit

/// First-run setup on the Mac: one big step at a time, moving on by itself as each switch is turned on.
struct MacSetupView: View {
    @EnvironmentObject var host: HostController
    let onDone: () -> Void
    @State private var askedScreen = false
    @AppStorage("setup.phoneStepDone") private var phoneStepDone = false
    @ObservedObject private var installer = PhoneInstaller.shared

    private var step: Int {
        if !phoneStepDone && !installer.hasInstalled { return 0 }
        if !host.screenPermission { return 1 }
        if !host.accessibilityPermission { return 2 }
        return 3
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                ForEach(0..<4) { i in
                    Capsule().fill(i <= step ? DeskTheme.accent : DeskTheme.panelRaised)
                        .frame(width: i == step ? 24 : 8, height: 8)
                }
            }
            .accessibilityLabel("Step \(step + 1) of 4")
            .padding(.top, 36)

            ScrollView {
            Group {
                switch step {
                case 0: phone
                case 1: screen
                case 2: accessibility
                default: scan
                }
            }
            .frame(maxWidth: .infinity)
            .animation(.easeInOut, value: step)
            }

            Spacer(minLength: 0)
            Button("Skip setup") { onDone() }
                .buttonStyle(.link)
                .padding(.bottom, 16)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DeskTheme.background)
        .foregroundStyle(DeskTheme.textPrimary)
    }

    private var phone: some View {
        VStack(spacing: 12) {
            Text("First, put Desk on your iPhone").font(.system(.title, design: .serif)).multilineTextAlignment(.center)
            Text("This Mac installs it for you.")
                .font(.body).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            PhoneInstallPanel(onFinished: { phoneStepDone = true })
                .padding(14)
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
            Button("Desk is already on my iPhone") { phoneStepDone = true }
                .buttonStyle(.link)
        }
    }

    private var screen: some View {
        SetupStep(icon: "rectangle.on.rectangle", title: "Let your iPhone see this screen",
                  detail: "Click the button. In the window that opens, turn on the switch next to **Desk**. If your Mac asks, type your Mac password.",
                  button: "Turn on Screen Recording") {
            askedScreen = true
            MacPermissions.repair(.screen)
        } footer: {
            if askedScreen {
                VStack(spacing: 8) {
                    Text("Switched it on but still here? Your Mac needs Desk to restart once. If Desk isn't in the list, click + and choose Desk in Applications.")
                        .font(.body).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
                    Button("Restart Desk") { Self.relaunch() }.controlSize(.large)
                }
            }
        }
    }

    private var accessibility: some View {
        SetupStep(icon: "hand.tap", title: "Let your taps work on this Mac",
                  detail: "Click the button. Turn on the switch next to **Desk**. This lets your iPhone move the pointer and type.",
                  button: "Turn on Accessibility") {
            MacPermissions.repair(.accessibility)
        } footer: { EmptyView() }
    }

    private var scan: some View {
        VStack(spacing: 14) {
            Text("All set! Scan this with your iPhone")
                .font(.system(.title, design: .serif)).multilineTextAlignment(.center)
            Text("On your iPhone, open Desk, tap **+** and scan this code.")
                .font(.body).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            QRCodeView(text: host.pairingPayload.url.absoluteString)
                .frame(width: 200, height: 200)
                .padding(16)   // about 8% of the code's size
                .background(Color.white, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
                .accessibilityLabel("Pairing code picture")
            Text("Desk ID \(DeskID.format(host.deskID)) · code \(PairCode.format(host.pairCode))")
                .font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                .foregroundStyle(DeskTheme.textSecondary)
        }
        .onChange(of: host.trusted.count) { _, n in if n > 0 { onDone() } }
    }

    private func open(_ s: String) { if let u = URL(string: s) { NSWorkspace.shared.open(u) } }

    static func relaunch() {
        let path = Bundle.main.bundlePath
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; /usr/bin/open \"\(path)\""]
        try? p.run()
        NSApp.terminate(nil)
    }
}

private struct SetupStep<Footer: View>: View {
    let icon: String
    let title: String
    let detail: LocalizedStringKey
    let button: String
    let action: () -> Void
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: icon).font(.system(size: 40)).foregroundStyle(DeskTheme.accent)
                .accessibilityHidden(true)
            Text(title).font(.system(.title, design: .serif)).multilineTextAlignment(.center)
            Text(detail).font(.body).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                Text(button).font(.headline).frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.extraLarge)
            footer()
            Label("This page moves on by itself once it's on.", systemImage: "checkmark.circle")
                .font(.callout).foregroundStyle(DeskTheme.textTertiary)
                .multilineTextAlignment(.center)
        }
    }
}
