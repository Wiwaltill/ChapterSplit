import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins

public struct CoverService {
    public enum Mode: String, CaseIterable { case crop, fit, blur }
    public static func render(
        _ data: Data, size: Int = 1200, mode: Mode = .crop, zoom: Double = 1, x: Double = 0, y: Double = 0,
        blur: Double = 30, background: NSColor = .black, quality: Double = 0.94
    ) throws -> Data {
        guard [600, 1000, 1200, 1500, 2000, 3000, 400].contains(size), zoom.isFinite, zoom >= 1, zoom <= 4,
            x.isFinite, y.isFinite, blur.isFinite, quality.isFinite
        else { throw AppError.message("Invalid cover configuration") }
        guard let image = NSImage(data: data),
            let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
            let context = CGContext(
                data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw AppError.message("Invalid cover image") }
        let s = Double(size)
        let w = Double(cg.width)
        let h = Double(cg.height)
        context.setFillColor(background.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: s, height: s))
        if mode == .blur {
            let ci = CIImage(cgImage: cg)
            let filter = CIFilter.gaussianBlur()
            filter.inputImage = ci.clampedToExtent()
            filter.radius = Float(blur)
            if let output = filter.outputImage,
                let blurred = CIContext().createCGImage(output, from: ci.extent)
            {
                let scale = max(s / w, s / h)
                context.draw(
                    blurred,
                    in: CGRect(
                        x: (s - w * scale) / 2, y: (s - h * scale) / 2, width: w * scale, height: h * scale))
            }
        }
        let scale = (mode == .crop ? max(s / w, s / h) : min(s / w, s / h)) * zoom
        context.draw(
            cg,
            in: CGRect(
                x: (s - w * scale) / 2 + x * s, y: (s - h * scale) / 2 + y * s, width: w * scale,
                height: h * scale))
        guard let rendered = context.makeImage(),
            let result = NSBitmapImageRep(cgImage: rendered).representation(
                using: .jpeg, properties: [.compressionFactor: max(0.5, min(1, quality))])
        else { throw AppError.message("Cover rendering failed") }
        return result
    }
}
