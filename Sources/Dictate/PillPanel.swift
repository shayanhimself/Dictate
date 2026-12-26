import AppKit
import SwiftUI

/// The floating pill at the bottom of the screen.
///
/// It must never take keyboard focus, or the paste would miss the app the user is in.
@MainActor
final class PillPanel: NSPanel {
    /// The pill sits at the bottom centre of this transparent area and grows upwards,
    /// so the panel never needs resizing.
    private static let size = NSSize(width: PillView.width + 8, height: 80)
    private static let gapAboveDock: CGFloat = 12

    private let model = PillModel()
    private var announced = ""

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        animationBehavior = .none
        contentView = NSHostingView(rootView: PillView(model: model))
    }

    func update(_ state: PillState, level: Float) {
        if case .listening = state { model.add(level: level) }
        if state != model.state {
            model.state = state
            announce(state)
        }
        if state == .hidden {
            if isVisible {
                orderOut(nil)
                model.clearLevels()
            }
            return
        }
        moveToMouseScreen()
        if !isVisible { orderFrontRegardless() }
    }

    private func moveToMouseScreen() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? .main
        else { return }
        let area = screen.visibleFrame
        let origin = NSPoint(
            x: (area.midX - Self.size.width / 2).rounded(), y: (area.minY + Self.gapAboveDock).rounded())
        if frame.origin != origin { setFrameOrigin(origin) }
    }

    /// Tells VoiceOver about a new state, but not about every second that passes.
    private func announce(_ state: PillState) {
        let text =
            switch state {
            case .hidden: ""
            case .listening(let key?, _, _): "Listening. Tap \(key.spokenName) to finish."
            case .listening(nil, _, _): "Listening"
            case .transcribing: "Transcribing"
            case .copied: PillState.copiedText
            case .message(let message): message
            }
        guard text != announced else { return }
        announced = text
        guard !text.isEmpty else { return }
        NSAccessibility.post(
            element: self, notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
