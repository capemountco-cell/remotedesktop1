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
                    Text("I've trusted it").font(.headline).frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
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
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.extraLarge)
                .disabled(!canInstall)
                .keyboardShortcut(.defaultAction)
                Text("Your Apple ID goes only to Apple, to sign Desk for your iPhone. It's saved in this Mac's Keychain so Desk can renew itself each week.")
                    .font(.callout).foregroundStyle(DeskTheme.textTertiary)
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
            Text("Your Apple ID").font(.headline)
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
                .font(.headline).foregroundStyle(.white)
                .frame(width: 30, height: 30).background(DeskTheme.accent, in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text("Signed in").font(.caption).foregroundStyle(DeskTheme.textTertiary)
                Text(installer.appleID).font(.body.weight(.medium)).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Button("Use another Apple ID") { installer.signOut(); password = "" }.buttonStyle(.link)
        }
    }

    private var deviceRow: some View {
        HStack(spacing: 10) {
            if let d = installer.devices.first {
                Image(systemName: "iphone").font(.title2).foregroundStyle(DeskTheme.success)
                VStack(alignment: .leading, spacing: 1) {
                    Text(d.name).font(.body.weight(.semibold))
                    Text(d.usb ? "Connected by cable" : "Found on Wi-Fi").font(.callout).foregroundStyle(DeskTheme.textSecondary)
                }
            } else {
                Image(systemName: "cable.connector").font(.title2).foregroundStyle(DeskTheme.warning)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Plug in your iPhone").font(.body.weight(.semibold))
                    Text("Use a cable, unlock the iPhone, and tap Trust if it asks.")
                        .font(.callout).foregroundStyle(DeskTheme.textSecondary)
                }
            }
            Spacer()
        }
        .padding(12)
        .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var progress: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
            Text(installer.automatic ? "Keeping Desk on your iPhone up to date" : "Putting Desk on your iPhone")
                .font(.title3.weight(.semibold))
            Text(installer.status).font(.body).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            if let p = installer.progress { ProgressView(value: p).tint(DeskTheme.accent) }
            else { ProgressView().progressViewStyle(.linear).tint(DeskTheme.accent) }
            Text("Keep your iPhone connected and unlocked.").font(.callout).foregroundStyle(DeskTheme.textTertiary)
            Button("Cancel") { installer.cancel() }.buttonStyle(.link)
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
                Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(DeskTheme.success)
                    .accessibilityHidden(true)
                Text("Desk is on your iPhone").font(.headline)
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(steps.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1)")
                            .font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(DeskTheme.accent, in: Circle())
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
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DeskTheme.success.opacity(0.10), in: RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous).strokeBorder(DeskTheme.success.opacity(0.35)))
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
            Image(systemName: good ? "checkmark.circle.fill" : "exclamationmark.circle.fill").font(.title3).foregroundStyle(tone)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(DeskTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let onDismiss {
                Button(action: onDismiss) { Image(systemName: "xmark") }.buttonStyle(.borderless)
                    .accessibilityLabel("Dismiss")
            }
        }
        .padding(12)
        .background(tone.opacity(0.10), in: RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous).strokeBorder(tone.opacity(0.35)))
    }
}

/// Dashboard card: what's on the iPhone, when it renews, and whether an update is waiting.
struct PhoneAppCard: View {
    @ObservedObject private var installer = PhoneInstaller.shared
    @State private var showInstall = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "iphone.gen3").font(.system(size: 17))
                    .foregroundStyle(DeskTheme.accent).frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(subtitleColor)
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
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous))
        .sheet(isPresented: $showInstall) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Put Desk on your iPhone").font(.title2.weight(.bold))
                PhoneInstallPanel(onFinished: { showInstall = false })
                // After installing, "I've trusted it" is the one way out.
                if installer.phase != .done {
                    HStack { Spacer(); Button("Close") { showInstall = false }.keyboardShortcut(.cancelAction) }
                }
            }
            .padding(20)
            .frame(width: 340)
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
            Text("Enter the code from Apple").font(.title2.weight(.bold))
            if case .needsCode(let to) = installer.phase {
                Text("Apple sent a 6-digit code to \(to). Desk needs it to sign the iPhone app with your Apple ID.")
                    .font(.body).foregroundStyle(DeskTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            TextField("123456", text: $code)
                .textFieldStyle(.roundedBorder).controlSize(.large)
                .font(.system(.title2, design: .monospaced, weight: .semibold))
                .onSubmit(submit)
            HStack {
                Button("Send again") { installer.resendCode() }.buttonStyle(.link)
                Spacer()
                Button("Cancel") { installer.cancel() }
                Button("Continue", action: submit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(code.filter(\.isNumber).count != 6)
            }
        }
        .padding(20)
        .frame(width: 340)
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
