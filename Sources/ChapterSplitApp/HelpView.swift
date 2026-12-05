import SwiftUI

struct HelpView: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("ChapterSplit Help").font(.headline)
            Text("1. Paste a YouTube URL and analyze it, or import your own timestamp list for offline work.")
            Text(
                "2. Enter the album title and artist. Check titles, composers and track boundaries. Press Return to commit time edits."
            )
            Text(
                "3. Choose a local audio file or download audio you are authorized to use. Check any duration warning."
            )
            Text(
                "4. Choose or edit a cover. Select your export format, filename template and output folder, then export."
            )
            Text(
                "Stream copy preserves quality with frame-based cuts. Disable it for precise cuts with re-encoding."
            )
            Text(
                "Use the track context menu to duplicate, merge, split, copy or preview tracks. Save your work as a ChapterSplit project."
            )
            Text(
                "Missing or outdated tools can be installed and updated in Settings → Tools. Detailed errors are shown in the error dialog; optional logs are available in Advanced settings."
            )
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 600)
    }
}
