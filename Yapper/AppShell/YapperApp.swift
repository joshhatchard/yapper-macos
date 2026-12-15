import SwiftUI

@main
struct YapperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            if let composition = appDelegate.composition {
                MenuBarContentView(app: composition)
            } else {
                Text(verbatim: "Yapper test host")
                    .padding()
            }
        } label: {
            MenuBarIconView(icon: StatusPresentation.icon(for: appDelegate.composition?.coordinator.state ?? .idle))
        }
        .menuBarExtraStyle(.window)
        Settings {
            if let composition = appDelegate.composition {
                SettingsView(app: composition)
            } else {
                Text(verbatim: "Yapper test host")
                    .padding()
            }
        }
    }
}
