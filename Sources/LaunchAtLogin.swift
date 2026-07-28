import SwiftUI
import ServiceManagement

enum LaunchAtLogin {
    static var binding: Binding<Bool> {
        Binding(
            get: { SMAppService.mainApp.status == .enabled },
            set: { enable in
                do {
                    if enable {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    NSSound.beep()
                }
            }
        )
    }
}
