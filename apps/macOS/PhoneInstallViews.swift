import SwiftUI
import AppKit

/// Sign in, plug in, one button. Used in the first-run wizard and in the "Desk on iPhone" sheet.
struct PhoneInstallPanel: View {
    @ObservedObject private var installer = PhoneInstaller.shared
    @State private var email = PhoneInstaller.shared.appleID
    @State private var password = ""
    var onFinished: (() -> Void)? = nil

    private let poll = Timer.publish(every: 3, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch installer.phase {
            case .working, .needsCode:
                progress
            case .done:
                TrustSteps()
                Button {
                    installer.dismissResult(); onFinished?()
                } label: {
                    Text("I've trusted it")
                }
                .buttonStyle(.desk(.primary))
                .keyboardShortcut(.defaultAction)
            default:
                if case .failed(let message) = installer.phase {
                    PhoneNotice(good: false, title: "Not installed yet", detail: message) { installer.dismissResult() }
                }
                if !installer.hasPassword { signIn }
                else { account }
                deviceRow
                Button {
                    if !installer.hasPassword { installer.signIn(appleID: email, password: password) }
                    installer.install()
                } label: {
                    Text(installer.hasInstalled ? "Install Desk again" : "Put Desk on my iPhone")
                }
                .buttonStyle(.desk(.primary))
                .disabled(!canInstall)
                .keyboardShortcut(.defaultAction)
                Text("Your Apple ID goes only to Apple, to sign Desk for your iPhone. It's saved in this Mac's Keychain so Desk can renew itself each week.")
                    .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { Task { await installer.refreshDevices(); await installer.fetchLatest() } }
        .onReceive(poll) { _ in
            if installer.phase != .working { Task { await installer.refreshDevices() } }
        }
    }

    private var canInstall: Bool {
        guard !installer.devices.isEmpty, installer.engineAvailable else { return false }
        return installer.hasPassword || (email.contains("@") && !password.isEmpty)
    }

    private var signIn: some View {
        VStack(alignment: .leading, spacing: 8) {
            DeskSectionLabel("Your Apple ID")
            TextField("Apple ID email", text: $email).textContentType(.username)
            SecureField("Apple ID password", text: $password).textContentType(.password)
            Text("Any Apple ID works, including a free one.").font(.callout).foregroundStyle(DeskTheme.textSecondary)
        }
        .textFieldStyle(.roundedBorder)
        .controlSize(.large)
    }

    private var account: some View {
        HStack(spacing: 10) {
            Text(installer.appleID.first.map { String($0).uppercased() } ?? "?")
                .font(.headline).foregroundStyle(DeskTheme.textPrimary)
                .frame(width: 30, height: 30).background(DeskTheme.panelRaised, in: Circle())
                .overlay(Circle().strokeBorder(DeskTheme.hairlineStrong))
            VStack(alignment: .leading, spacing: 1) {
                Text("signed in").font(DeskType.label).foregroundStyle(DeskTheme.textTertiary)
                Text(installer.appleID).font(.body.weight(.medium)).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Button("Use another Apple ID") { installer.signOut(); password = "" }
                .buttonStyle(DeskMiniButtonStyle(.secondary, height: 26))
        }
    }

    private var deviceRow: some View {
        HStack(spacing: 10) {
            if let d = installer.devices.first {
                DeskDot(DeskTheme.success)
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.name).font(.body.weight(.medium))
                    Text(d.usb ? "connected by cable" : "found on Wi-Fi").font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                }
            } else {
                DeskDot(DeskTheme.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Plug in your iPhone").font(.body.weight(.medium))
                    Text("Use a cable, unlock the iPhone, and tap Trust if it asks.")
                        .font(.callout).foregroundStyle(DeskTheme.textSecondary)
                }
            }
            Spacer()
        }
        .padding(12)
        .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeskTheme.hairline))
        .accessibilityElement(children: .combine)
    }

    private var progress: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
            Text(installer.automatic ? "Keeping Desk on your iPhone up to date" : "Putting Desk on your iPhone")
                .font(.system(size: 20, weight: .light)).multilineTextAlignment(.center)
            Text(installer.status).font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            if let p = installer.progress { ProgressView(value: p).tint(DeskTheme.textPrimary) }
            else { ProgressView().progressViewStyle(.linear).tint(DeskTheme.textPrimary) }
            Text("Keep your iPhone connected and unlocked.").font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
            Button("Cancel") { installer.cancel() }.buttonStyle(DeskMiniButtonStyle(.secondary))
        }
        .frame(maxWidth: .infinity)
    }
}

/// After installing: the steps to trust Desk on the iPhone, as a numbered checklist.
struct TrustSteps: View {
    private let steps: [LocalizedStringKey] = [
        "On your iPhone, open **Settings › General › VPN & Device Management**",
        "Tap your Apple ID, then tap **Trust**",
        "First time only: turn on **Privacy & Security › Developer Mode**",
        "Open **Desk** and scan the code on this Mac",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                DeskDot(DeskTheme.success)
                Text("Desk is on your iPhone").font(.system(size: 15, weight: .medium))
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(steps.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(DeskTheme.background)
                            .frame(width: 20, height: 20)
                            .background(DeskTheme.textPrimary, in: Circle())
                            .accessibilityHidden(true)
                        Text(steps[i])
                            .font(.system(size: 13))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text("Step \(i + 1): ") + Text(steps[i]))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
    }
}

struct PhoneNotice: View {
    let good: Bool
    let title: String
    let detail: String
    var onDismiss: (() -> Void)? = nil

    var body: some View {
        let tone = good ? DeskTheme.success : DeskTheme.danger
        HStack(alignment: .top, spacing: 10) {
            DeskDot(tone, size: 8).padding(.top, 5)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .medium))
                Text(detail).font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let onDismiss {
                Button(action: onDismiss) { Image(systemName: "xmark").foregroundStyle(DeskTheme.textSecondary) }.buttonStyle(.plain)
                    .accessibilityLabel("Dismiss")
            }
        }
        .padding(12)
        .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tone.opacity(0.35)))
    }
}

/// Dashboard card: what's on the iPhone, when it renews, and whether an update is waiting.
struct PhoneAppCard: View {
    @ObservedObject private var installer = PhoneInstaller.shared
    @State private var showInstall = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "iphone.gen3").font(.system(size: 15))
                    .foregroundStyle(DeskTheme.textSecondary).frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(DeskTheme.textPrimary).lineLimit(1)
                    Text(subtitle).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(subtitleColor)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if installer.phase == .working {
                    ProgressView().controlSize(.small)
                } else {
                    Button(buttonTitle) {
                        if installer.hasInstalled && installer.hasPassword && installer.knownDeviceReachable { installer.install() }
                        else { showInstall = true }
                    }
                    .buttonStyle(DeskMiniButtonStyle(installer.hasInstalled && !installer.updateAvailable ? DeskButtonStyle.Role.secondary : DeskButtonStyle.Role.primary))
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeskTheme.hairline))
        .sheet(isPresented: $showInstall) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Put Desk on your iPhone").font(.system(size: 24, weight: .light)).tracking(-0.4)
                    .accessibilityAddTraits(.isHeader)
                PhoneInstallPanel(onFinished: { showInstall = false })
                // After installing, "I've trusted it" is the one way out.
                if installer.phase != .done {
                    HStack {
                        Spacer()
                        Button("Close") { showInstall = false }
                            .buttonStyle(DeskMiniButtonStyle(.secondary))
                            .keyboardShortcut(.cancelAction)
                    }
                }
            }
            .padding(20)
            .frame(width: 340)
            .background(DeskTheme.background)
            .foregroundStyle(DeskTheme.textPrimary)
            .preferredColorScheme(.dark)
            .phoneCodeSheet()
        }
    }

    private var title: String {
        guard installer.hasInstalled else { return "Desk on iPhone" }
        return "Desk on \(installer.installedDeviceName ?? "your iPhone")"
    }

    private var subtitle: String {
        if installer.phase == .working { return installer.status }
        guard installer.hasInstalled, let expires = installer.expiresAt else {
            return "Install it from this Mac. No App Store needed."
        }
        if expires < Date() { return "Signing ran out. Connect your iPhone and click Renew." }
        if installer.updateAvailable { return "Update ready. Installs when your iPhone is nearby." }
        let days = max(0, Int(expires.timeIntervalSinceNow / 86_400))
        let version = installer.installedVersion.map { "Version \($0) · " } ?? ""
        return installer.autoKeep ? "\(version)renews by itself" : "\(version)expires in \(days) day\(days == 1 ? "" : "s")"
    }

    private var subtitleColor: Color {
        if let e = installer.expiresAt, e < Date() { return DeskTheme.danger }
        return DeskTheme.textSecondary
    }

    private var buttonTitle: String {
        guard installer.hasInstalled else { return "Install…" }
        if installer.updateAvailable { return "Update" }
        return "Renew"
    }
}

/// The 6-digit code Apple sends while signing in. Shown wherever Desk is, even for automatic renewals.
struct PhoneCodeSheet: View {
    @ObservedObject private var installer = PhoneInstaller.shared
    @State private var code = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Enter the code from Apple").font(.system(size: 24, weight: .light)).tracking(-0.4)
                .accessibilityAddTraits(.isHeader)
            if case .needsCode(let to) = installer.phase {
                Text("Apple sent a 6-digit code to \(to). Desk needs it to sign the iPhone app with your Apple ID.")
                    .font(.body).foregroundStyle(DeskTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            TextField("123456", text: $code)
                .textFieldStyle(.roundedBorder).controlSize(.large)
                .font(.system(.title2, design: .monospaced, weight: .semibold))
                .onSubmit(submit)
            HStack {
                Button("Send again") { installer.resendCode() }
                    .buttonStyle(.plain).font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary)
                Spacer()
                Button("Cancel") { installer.cancel() }
                    .buttonStyle(DeskMiniButtonStyle(.secondary))
                Button("Continue", action: submit)
                    .buttonStyle(DeskMiniButtonStyle(.primary))
                    .keyboardShortcut(.defaultAction)
                    .disabled(code.filter(\.isNumber).count != 6)
            }
        }
        .padding(20)
        .frame(width: 340)
        .background(DeskTheme.background)
        .foregroundStyle(DeskTheme.textPrimary)
        .preferredColorScheme(.dark)
    }

    private func submit() {
        let digits = code.filter(\.isNumber)
        guard digits.count == 6 else { return }
        installer.submit(code: digits)
        code = ""
    }
}

extension View {
    /// Shows the Apple code sheet whenever an install is waiting for it.
    func phoneCodeSheet() -> some View {
        modifier(PhoneCodeSheetModifier())
    }
}

private struct PhoneCodeSheetModifier: ViewModifier {
    @ObservedObject private var installer = PhoneInstaller.shared
    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { if case .needsCode = installer.phase { return true } else { return false } },
                                           set: { _ in })) {
            PhoneCodeSheet()
        }
    }
}
