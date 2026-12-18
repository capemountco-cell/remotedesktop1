import SwiftUI
import UIKit

/// Invisible first responder that forwards a paired hardware keyboard to the Mac as real key down/up events,
/// so layouts, shortcuts and key repeat behave like a keyboard plugged into the Mac.
struct HardwareKeyboardCapture: UIViewRepresentable {
    let session: SessionController
    var enabled: Bool

    func makeUIView(context: Context) -> KeyCaptureView {
        let v = KeyCaptureView()
        v.session = session
        return v
    }

    func updateUIView(_ v: KeyCaptureView, context: Context) {
        v.session = session
        v.enabled = enabled
        DispatchQueue.main.async {
            if enabled, v.window != nil, !v.isFirstResponder { v.becomeFirstResponder() }
            if !enabled, v.isFirstResponder { v.resignFirstResponder() }
        }
    }
}

final class KeyCaptureView: UIView {
    weak var session: SessionController?
    var enabled = true

    override var canBecomeFirstResponder: Bool { enabled }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, enabled { becomeFirstResponder() }
    }

    private func forward(_ presses: Set<UIPress>, down: Bool) -> Set<UIPress> {
        var unhandled = Set<UIPress>()
        for press in presses {
            guard enabled, let key = press.key,
                  let code = HIDKeyMap.macKeyCode(forHIDUsage: key.keyCode.rawValue) else {
                unhandled.insert(press)
                continue
            }
            session?.send(.key(code: code, down: down, modifiers: []))
        }
        return unhandled
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = forward(presses, down: true)
        if !rest.isEmpty { super.pressesBegan(rest, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = forward(presses, down: false)
        if !rest.isEmpty { super.pressesEnded(rest, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = forward(presses, down: false)
        if !rest.isEmpty { super.pressesCancelled(rest, with: event) }
    }
}
