import AppKit
import SwiftUI
import Combine

final class FloatingPanelController: NSObject, NSWindowDelegate, ObservableObject {
    private let panel: NSPanel
    private let model: BatteryViewModel
    private let hosting: NSHostingView<WidgetView>
    private var cancellables = Set<AnyCancellable>()

    private static let cornerRadius: CGFloat = 18
    private static let frameKey = "NibbleWidgetFrame"
    private static let shownKey = "NibbleWidgetShown"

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

    init(model: BatteryViewModel) {
        self.model = model
        hosting = NSHostingView(rootView: WidgetView(model: model))

        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 160, height: 80),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        configurePanel()
        installContent()
        restorePosition()
        panel.delegate = self

        // Property observers don't fire during init — apply visibility manually.
        let shown = UserDefaults.standard.object(forKey: Self.shownKey) as? Bool ?? true
        isShown = shown
        if shown {
            panel.orderFrontRegardless()
        }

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

        // Background blur as a sibling behind the content, with reduced
        // alpha — this fades only the backdrop, not the rings and labels.
        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = Self.roundedMask(radius: Self.cornerRadius)
        effect.alphaValue = 0.55

        effect.translatesAutoresizingMaskIntoConstraints = false
        hosting.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(effect)
        container.addSubview(hosting)
        NSLayoutConstraint.activate([
            effect.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            effect.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            effect.topAnchor.constraint(equalTo: container.topAnchor),
            effect.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            hosting.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: container.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        panel.contentView = container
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
