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
                    Capsule().fill(i <= step ? DeskTheme.textPrimary : DeskTheme.panelRaised)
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
                .buttonStyle(.plain)
                .font(DeskType.meta)
                .foregroundStyle(DeskTheme.textTertiary)
                .padding(.bottom, 16)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DeskTheme.background)
        .foregroundStyle(DeskTheme.textPrimary)
    }

    private var phone: some View {
        VStack(spacing: 12) {
            DeskHeroTitle("First, put Desk on your iPhone")
            Text("This Mac installs it for you.")
                .font(.body).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            PhoneInstallPanel(onFinished: { phoneStepDone = true })
                .deskCard(padding: 14)
            Button("Desk is already on my iPhone") { phoneStepDone = true }
                .buttonStyle(DeskMiniButtonStyle(.secondary))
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
                    Button("Restart Desk") { Self.relaunch() }
                        .buttonStyle(DeskMiniButtonStyle(.secondary, fullWidth: true, height: 36))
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
            DeskHeroTitle("All set! Scan this with your iPhone")
            Text("On your iPhone, open Desk, tap **+** and scan this code.")
                .font(.body).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            QRCodeView(text: host.pairingPayload.url.absoluteString)
                .frame(width: 200, height: 200)
                .padding(16)   // about 8% of the code's size
                .background(Color.white, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
                .accessibilityLabel("Pairing code picture")
            HStack(spacing: 18) {
                codeColumn("Desk ID", DeskID.format(host.deskID), DeskTheme.textSecondary)
                codeColumn("Code", PairCode.format(host.pairCode), DeskTheme.textPrimary)
            }
        }
        .onChange(of: host.trusted.count) { _, n in if n > 0 { onDone() } }
    }

    private func codeColumn(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(label).font(DeskType.label).foregroundStyle(DeskTheme.textTertiary)
            Text(value).font(.system(size: 15, weight: .medium, design: .monospaced)).tracking(1)
                .foregroundStyle(color).textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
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
            Image(systemName: icon).font(.system(size: 30, weight: .light)).foregroundStyle(DeskTheme.textPrimary)
                .frame(width: 72, height: 72)
                .background(DeskTheme.panelRaised, in: Circle())
                .overlay(Circle().strokeBorder(DeskTheme.hairlineStrong))
                .accessibilityHidden(true)
            DeskHeroTitle(title)
            Text(detail).font(.body).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                Text(button)
            }
            .buttonStyle(.desk(.primary))
            footer()
            Text("This page moves on by itself once it's on.")
                .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                .multilineTextAlignment(.center)
        }
    }
}
