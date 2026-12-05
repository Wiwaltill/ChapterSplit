import SwiftUI

struct ErrorView: View {
    @ObservedObject var model: AppModel
    @State private var details = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("The operation could not be completed", systemImage: "exclamationmark.triangle").font(
                .headline)
            Text(
                "Check the audio source, track boundaries and installed tools. For YouTube errors, update yt-dlp and Deno in Settings, then try again."
            )
            DisclosureGroup("Technical details", isExpanded: $details) {
                ScrollView {
                    Text(model.error ?? "").font(.system(.caption, design: .monospaced)).textSelection(
                        .enabled
                    ).frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 180)
            }
            HStack {
                SettingsLink { Text("Settings") }
                Spacer()
                if model.retryOperation != nil {
                    Button("Retry") {
                        model.error = nil
                        if let op = model.retryOperation { model.run(op) }
                    }
                }
                Button("Done") { model.error = nil }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 620)
    }
}
