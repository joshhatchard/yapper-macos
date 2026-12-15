import SwiftUI

/// The Settings window. Sends intents only; the choice and its persistence live in `AppComposition`.
struct SettingsView: View {
    let app: AppComposition

    var body: some View {
        Form {
            PushToTalkShortcutRow(app: app)
            Picker(
                "Output",
                selection: Binding(get: { app.outputMode }, set: { app.selectOutputMode($0) })
            ) {
                ForEach(OutputMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .help(StatusPresentation.summary(for: app.outputMode))
        }
        .formStyle(.grouped)
        .frame(width: 420)
    }
}
