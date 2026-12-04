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
        VStack(spacing: 24) {
            HStack(spacing: 10) {
                ForEach(0..<4) { i in
                    Capsule().fill(i <= step ? DeskTheme.accent : DeskTheme.panelRaised)
                        .frame(width: i == step ? 36 : 12, height: 12)
                }
            }
            .accessibilityLabel("Step \(step + 1) of 4")
            .padding(.top, 28)

            ScrollView {
            Group {
                switch step {
                case 0: phone
                case 1: screen
                case 2: accessibility
                default: scan
                }
            }
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
            .animation(.easeInOut, value: step)
            }

            Spacer(minLength: 0)
            Button("Show all settings") { onDone() }
                .buttonStyle(.link).font(.title3)
                .padding(.bottom, 20)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DeskTheme.background)
        .foregroundStyle(DeskTheme.textPrimary)
    }

    private var phone: some View {
        VStack(spacing: 18) {
            Image(systemName: "iphone.gen3").font(.system(size: 64)).foregroundStyle(DeskTheme.accent)
                .accessibilityHidden(true)
            Text("First, put Desk on your iPhone").font(.system(.largeTitle, design: .serif)).multilineTextAlignment(.center)
            Text("This Mac installs it for you. Sign in with your Apple ID and plug in your iPhone.")
                .font(.title3).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            PhoneInstallPanel(onFinished: { phoneStepDone = true })
                .padding(20)
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
            Button("Desk is already on my iPhone") { phoneStepDone = true }
                .buttonStyle(.link).font(.title3)
        }
    }

    private var screen: some View {
        SetupStep(icon: "rectangle.on.rectangle", title: "Let your iPhone see this screen",
                  detail: "Click the button. In the window that opens, turn on the switch next to **Desk**. If your Mac asks, type your Mac password.",
                  button: "Turn on Screen Recording") {
            askedScreen = true
            ScreenStreamer.requestPermission()
            open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        } footer: {
            if askedScreen {
                VStack(spacing: 8) {
                    Text("Switched it on but still here? Your Mac needs Desk to restart once.")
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
            InputInjector.requestTrust()
            open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        } footer: { EmptyView() }
    }

    private var scan: some View {
        VStack(spacing: 18) {
            Text("All set! Now scan this with your iPhone")
                .font(.system(.largeTitle, design: .serif)).multilineTextAlignment(.center)
            Text("Open Desk on your iPhone and tap **Open the camera**.")
                .font(.title3).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            QRCodeView(text: host.pairingPayload.url.absoluteString)
                .frame(width: 260, height: 260)
                .padding(16)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityLabel("Pairing code picture")
            Text("Or type: Desk ID \(DeskID.format(host.deskID)) · code \(PairCode.format(host.pairCode))")
                .font(.system(.title3, design: .monospaced)).textSelection(.enabled)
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
            Image(systemName: icon).font(.system(size: 64)).foregroundStyle(DeskTheme.accent)
                .accessibilityHidden(true)
            Text(title).font(.system(.largeTitle, design: .serif)).multilineTextAlignment(.center)
            Text(detail).font(.title3).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                Text(button).font(.title3.weight(.semibold)).frame(minWidth: 280, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.extraLarge)
            footer()
            Label("Desk checks by itself. This page moves on as soon as it's on.", systemImage: "checkmark.circle")
                .font(.body).foregroundStyle(DeskTheme.textTertiary)
        }
    }
}
