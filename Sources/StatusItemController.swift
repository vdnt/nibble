import AppKit
import SwiftUI
import Combine

final class StatusItemController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let model: BatteryViewModel
    private let widget: FloatingPanelController

    private var panel: NSPanel?
    private var hosting: NSHostingView<MenuPanelView>?
    private var eventMonitors: [Any] = []
    private var cancellables = Set<AnyCancellable>()

    private static let lowBatteryThreshold = 20
    private static let cornerRadius: CGFloat = 14

    init(model: BatteryViewModel, widget: FloatingPanelController) {
        self.model = model
        self.widget = widget
        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(toggleMenuPanel)
        }

        model.$devices
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateTitle()
                self?.repositionPanelIfShown()
            }
            .store(in: &cancellables)
        updateTitle()
    }

    // MARK: - Stats panel

    @objc private func toggleMenuPanel() {
        if panel?.isVisible == true {
            closePanel()
        } else {
            showPanel()
        }
    }

    private func showPanel() {
        model.refresh()

        if panel == nil {
            buildPanel()
        }
        guard let panel else { return }

        positionPanel()
        panel.orderFrontRegardless()
        installEventMonitors()
    }

    private func closePanel() {
        panel?.orderOut(nil)
        removeEventMonitors()
    }

    private func buildPanel() {
        let hosting = NSHostingView(
            rootView: MenuPanelView(model: model, widget: widget))
        self.hosting = hosting

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: hosting.fittingSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.animationBehavior = .utilityWindow

        // The SwiftUI view paints its own opaque dark rounded background.
        panel.contentView = hosting
        self.panel = panel
    }

    /// Pin the panel directly under the status item, centered on the icon but
    /// kept inside the screen.
    private func positionPanel() {
        guard
            let panel,
            let hosting,
            let button = statusItem.button,
            let buttonWindow = button.window
        else { return }

        let size = hosting.fittingSize
        let buttonRect = buttonWindow.convertToScreen(
            button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? buttonRect

        var x = buttonRect.midX - size.width / 2
        x = min(x, visible.maxX - size.width - 8)
        x = max(x, visible.minX + 8)
        let y = buttonRect.minY - size.height - 6

        panel.setFrame(
            NSRect(x: x, y: y, width: size.width, height: size.height),
            display: true
        )
    }

    private func repositionPanelIfShown() {
        guard panel?.isVisible == true else { return }
        positionPanel()
    }

    /// Close when the user clicks anywhere outside the panel.
    private func installEventMonitors() {
        removeEventMonitors()
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]

        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            self?.closePanel()
        }) {
            eventMonitors.append(global)
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            guard let self else { return event }
            // Clicking the status item again is handled by its own action;
            // clicks inside the panel pass through, anything else closes it.
            if event.window != self.panel, event.window != self.statusItem.button?.window {
                self.closePanel()
            }
            return event
        }
        if let local { eventMonitors.append(local) }
    }

    private func removeEventMonitors() {
        for monitor in eventMonitors {
            NSEvent.removeMonitor(monitor)
        }
        eventMonitors.removeAll()
    }

    /// Twin Rings gauge (outer-ring small-size cut) as a template image —
    /// adapts to menubar light/dark automatically.
    private static let gaugeIcon: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let s = rect.width / 86
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let radius = 34 * s

            let remainder = NSBezierPath(ovalIn: NSRect(
                x: center.x - radius, y: center.y - radius,
                width: 2 * radius, height: 2 * radius))
            remainder.lineWidth = 10 * s
            NSColor.black.withAlphaComponent(0.3).setStroke()
            remainder.stroke()

            // 300° gauge sweep, gap centered top-right (compass 45°).
            let arc = NSBezierPath()
            arc.appendArc(
                withCenter: center, radius: radius,
                startAngle: 90 - 75, endAngle: 90 - 375, clockwise: true)
            arc.lineWidth = 10 * s
            arc.lineCapStyle = .round
            NSColor.black.setStroke()
            arc.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Nibble: no Bluetooth devices connected"
        return image
    }()

    // MARK: - Menubar title

    private func updateTitle() {
        guard let button = statusItem.button else { return }
        let withBattery = model.devices.filter { !$0.batteries.isEmpty }

        guard !withBattery.isEmpty else {
            button.attributedTitle = NSAttributedString(string: "")
            button.image = Self.gaugeIcon
            return
        }
        button.image = nil

        let title = NSMutableAttributedString()
        let font = NSFont.monospacedDigitSystemFont(
            ofSize: NSFont.systemFontSize(for: .small), weight: .regular)

        // Resolve the dynamic label color against the menubar's appearance —
        // attachment images get a baked tint, unlike text.
        var labelColor = NSColor.labelColor
        button.effectiveAppearance.performAsCurrentDrawingAppearance {
            labelColor = NSColor(cgColor: NSColor.labelColor.cgColor) ?? .labelColor
        }

        for (index, device) in withBattery.enumerated() {
            guard let percent = device.worstPercent else { continue }
            if index > 0 {
                title.append(NSAttributedString(string: "  ", attributes: [.font: font]))
            }
            let color: NSColor = percent <= Self.lowBatteryThreshold
                ? .systemRed
                : labelColor
            title.append(Self.symbolString(device.symbolName, color: color, font: font))
            title.append(NSAttributedString(
                string: "\u{2009}\(percent)",
                attributes: [.font: font, .foregroundColor: color]
            ))
        }
        button.attributedTitle = title
    }

    /// An SF Symbol as an inline attributed-string attachment, tinted to match
    /// the adjacent text.
    private static func symbolString(_ name: String, color: NSColor, font: NSFont) -> NSAttributedString {
        let configuration = NSImage.SymbolConfiguration(
            pointSize: font.pointSize, weight: .medium)
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: name)?
            .withSymbolConfiguration(configuration)
        else { return NSAttributedString(string: "") }

        let tinted = NSImage(size: symbol.size, flipped: false) { rect in
            symbol.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        let attachment = NSTextAttachment()
        attachment.image = tinted
        attachment.bounds = CGRect(
            x: 0,
            y: (font.capHeight - symbol.size.height) / 2,
            width: symbol.size.width,
            height: symbol.size.height
        )
        return NSAttributedString(attachment: attachment)
    }
}
