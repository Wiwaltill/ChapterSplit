import SwiftUI

#if canImport(ChapterSplitCore)
    import ChapterSplitCore
#endif
struct CoverEditor: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    @State var mode: CoverService.Mode = .crop
    @State var size = 1200
    @State var zoom = 1.0
    @State var x = 0.0
    @State var y = 0.0
    @State var blur = 30.0
    @State var background = Color.black
    @State var preview: Data?
    @State var dragOrigin: CGSize?
    var body: some View {
        VStack(spacing: 14) {
            Text("Cover Editor").font(.headline)
            if let data = preview ?? model.project.cover, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFit().frame(width: 300, height: 300).gesture(
                    DragGesture().onChanged { value in
                        if dragOrigin == nil { dragOrigin = CGSize(width: x, height: y) }
                        x = max(-1, min(1, (dragOrigin?.width ?? 0) + value.translation.width / 300))
                        y = max(-1, min(1, (dragOrigin?.height ?? 0) - value.translation.height / 300))
                    }.onEnded { _ in dragOrigin = nil })
            }
            Picker("Mode", selection: $mode) {
                Text("Crop").tag(CoverService.Mode.crop)
                Text("Fit").tag(CoverService.Mode.fit)
                Text("Blurred Background").tag(CoverService.Mode.blur)
            }.pickerStyle(.segmented)
            HStack {
                Text("Zoom")
                Slider(value: $zoom, in: 1...4)
                Text("X")
                Slider(value: $x, in: -1...1)
                Text("Y")
                Slider(value: $y, in: -1...1)
            }
            HStack {
                ColorPicker("Background", selection: $background)
                Text("Blur")
                Slider(value: $blur, in: 0...100)
                Picker("Pixels", selection: $size) {
                    ForEach([600, 1000, 1200, 1500, 2000, 3000], id: \.self) { Text("\($0)").tag($0) }
                }.frame(width: 150)
            }
            HStack {
                Button("Cancel") { dismiss() }
                Button("Save JPG…") {
                    do {
                        let p = NSSavePanel()
                        p.nameFieldStringValue = "cover.jpg"
                        if p.runModal() == .OK, let url = p.url { try render().write(to: url) }
                    } catch { model.error = error.localizedDescription }
                }
                Spacer()
                Button("Apply") {
                    do {
                        model.checkpoint()
                        model.project.cover = try render()
                        model.project.coverConfiguration.mode = mode.rawValue
                        model.project.coverConfiguration.size = size
                        model.project.coverConfiguration.zoom = zoom
                        model.project.coverConfiguration.x = x
                        model.project.coverConfiguration.y = y
                        model.project.coverConfiguration.blur = blur
                        let rgb = NSColor(background).usingColorSpace(.sRGB)!
                        model.project.coverConfiguration.red = rgb.redComponent
                        model.project.coverConfiguration.green = rgb.greenComponent
                        model.project.coverConfiguration.blue = rgb.blueComponent
                        dismiss()
                    } catch { model.error = error.localizedDescription }
                }.keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width: 650).onAppear {
            let c = model.project.coverConfiguration
            mode = CoverService.Mode(rawValue: c.mode) ?? .crop
            size = c.size
            zoom = c.zoom
            x = c.x
            y = c.y
            blur = c.blur
            background = Color(red: c.red, green: c.green, blue: c.blue)
            update()
        }.onChange(of: mode) { update() }.onChange(of: zoom) { update() }.onChange(of: x) { update() }
            .onChange(of: y) { update() }.onChange(of: blur) { update() }.onChange(of: background) {
                update()
            }
    }
    func render(size: Int? = nil) throws -> Data {
        guard let data = model.project.coverSource ?? model.originalCover ?? model.project.cover else {
            throw AppError.message("Choose a cover first")
        }
        return try CoverService.render(
            data, size: size ?? self.size, mode: mode, zoom: zoom, x: x, y: y, blur: blur,
            background: NSColor(background), quality: model.project.coverConfiguration.quality)
    }
    func update() { preview = try? render(size: 400) }
}
