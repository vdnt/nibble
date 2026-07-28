import AppKit
import SwiftUI
import Combine

enum WidgetBackgroundStyle: String, CaseIterable {
    case opaque, translucent, transparent

    /// Menu label, phrased as a transparency level.
    var label: String {
        switch self {
        case .opaque: return "None"
        case .translucent: return "Translucent"
        case .transparent: return "Full"
        }
    }
}

final class FloatingPanelController: NSObject, NSWindowDelegate, ObservableObject {
    private let panel: NSPanel
    private let model: BatteryViewModel
    private var hosting: NSHostingView<WidgetView>!
    private var effectView: NSVisualEffectView!
    private var solidView: NSView!
    private var cancellables = Set<AnyCancellable>()

    private static let cornerRadius: CGFloat = 18
    private static let frameKey = "NibbleWidgetFrame"
    private static let shownKey = "NibbleWidgetShown"
    private static let backgroundKey = "NibbleWidgetBackground"

    /// Widget visibility — toggled from the menubar popover, persisted.
    @Published var isShown: Bool = true {
        didSet {
            UserDefaults.standard.set(isShown, forKey: Self.shownKey)
            if isShown {
                panel.orderFrontRegardless()
            } else {
                panel.orderOut(nil)
            }
        }
    }

    /// Widget background transparency — set from the menus, persisted.
    @Published var background: WidgetBackgroundStyle = .translucent {
        didSet {
            UserDefaults.standard.set(background.rawValue, forKey: Self.backgroundKey)
            applyBackground()
        }
    }

    init(model: BatteryViewModel) {
        self.model = model

        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 160, height: 80),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        hosting = NSHostingView(rootView: WidgetView(model: model, widget: self))
        configurePanel()
        installContent()
        restorePosition()
        panel.delegate = self

        // Property observers don't fire during init — apply visibility and
        // background manually.
        let shown = UserDefaults.standard.object(forKey: Self.shownKey) as? Bool ?? true
        isShown = shown
        if shown {
            panel.orderFrontRegardless()
        }
        background = UserDefaults.standard.string(forKey: Self.backgroundKey)
            .flatMap(WidgetBackgroundStyle.init) ?? .translucent
        applyBackground()

        // Re-fit the window whenever the set of devices (and thus rings) changes.
        model.$devices
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.resizeToFit() }
            .store(in: &cancellables)
        resizeToFit()
    }

    private func configurePanel() {
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.animationBehavior = .utilityWindow
    }

    private func installContent() {
        let container = NSView()

        // Solid backdrop for the "no transparency" style.
        let solid = SolidBackgroundView()
        solid.wantsLayer = true
        solid.layer?.cornerRadius = Self.cornerRadius
        solid.layer?.cornerCurve = .continuous
        solidView = solid

        // Background blur as a sibling behind the content, with reduced
        // alpha — this fades only the backdrop, not the rings and labels.
        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = Self.roundedMask(radius: Self.cornerRadius)
        effect.alphaValue = 0.55
        effectView = effect

        hosting.translatesAutoresizingMaskIntoConstraints = false
        for background in [solid, effect] {
            background.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(background)
        }
        container.addSubview(hosting)
        NSLayoutConstraint.activate([solid, effect, hosting].flatMap { view in
            [
                view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                view.topAnchor.constraint(equalTo: container.topAnchor),
                view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ]
        })
        panel.contentView = container
    }

    private func applyBackground() {
        solidView.isHidden = background != .opaque
        effectView.isHidden = background != .translucent
        // A shadow around a fully transparent panel would outline each ring.
        panel.hasShadow = background != .transparent
        panel.invalidateShadow()
    }

    /// Layer-backed solid fill that tracks the system appearance.
    private final class SolidBackgroundView: NSView {
        override var wantsUpdateLayer: Bool { true }
        override func updateLayer() {
            layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
    }

    /// Stretchable rounded-rect mask so the blur itself has rounded corners.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    // MARK: - Sizing & position

    private func resizeToFit() {
        let size = hosting.fittingSize
        guard size.width > 0, size.height > 0 else { return }
        var frame = panel.frame
        let topLeft = NSPoint(x: frame.minX, y: frame.maxY)
        frame.size = size
        frame.origin = NSPoint(x: topLeft.x, y: topLeft.y - size.height)
        panel.setFrame(frame, display: true)
    }

    private func restorePosition() {
        if let saved = UserDefaults.standard.string(forKey: Self.frameKey) {
            let frame = NSRectFromString(saved)
            if !frame.isEmpty {
                panel.setFrame(frame, display: false)
                return
            }
        }
        // Default: top-right corner, under the menubar, like the battery widget.
        if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            let frame = panel.frame
            panel.setFrameOrigin(NSPoint(
                x: visible.maxX - frame.width - 16,
                y: visible.maxY - frame.height - 16
            ))
        }
    }

    func windowDidMove(_ notification: Notification) {
        UserDefaults.standard.set(NSStringFromRect(panel.frame), forKey: Self.frameKey)
    }
}
