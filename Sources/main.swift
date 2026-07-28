import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = BatteryViewModel()
    private var widgetController: FloatingPanelController?
    private var statusController: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let widget = FloatingPanelController(model: model)
        widgetController = widget
        statusController = StatusItemController(model: model, widget: widget)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)  // menubar only, no Dock icon
let delegate = AppDelegate()
app.delegate = delegate
app.run()
