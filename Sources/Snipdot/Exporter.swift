import AppKit
import ImageIO
import UniformTypeIdentifiers

@MainActor
enum Exporter {
    static func fileName(format: ImageFormat, date: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "Snipdot \(formatter.string(from: date)).\(format.fileExtension)"
    }

    static func data(_ image: CGImage, scale: CGFloat, format: ImageFormat) -> Data? {
        let source: CGImage = format == .jpeg ? (flatten(image) ?? image) : image
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, format.utType.identifier as CFString, 1, nil) else { return nil }
        var props: [CFString: Any] = [
            kCGImagePropertyDPIWidth: 72 * scale,
            kCGImagePropertyDPIHeight: 72 * scale,
        ]
        if format == .jpeg { props[kCGImageDestinationLossyCompressionQuality] = 0.92 }
        CGImageDestinationAddImage(dest, source, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    /// JPEG has no alpha: composite onto white.
    private static func flatten(_ image: CGImage) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(rect)
        ctx.draw(image, in: rect)
        return ctx.makeImage()
    }

    static func copy(_ image: CGImage, scale: CGFloat) {
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.declareTypes([.png, .tiff], owner: nil)
        if let png = data(image, scale: scale, format: .png) { pasteboard.setData(png, forType: .png) }
        if let tiff = rep.tiffRepresentation { pasteboard.setData(tiff, forType: .tiff) }
    }

    static func write(_ image: CGImage, scale: CGFloat, format: ImageFormat, to url: URL) throws {
        guard let data = data(image, scale: scale, format: format) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url, options: .atomic)
    }

    @discardableResult
    static func saveToFolder(_ image: CGImage, scale: CGFloat) throws -> URL {
        let settings = AppSettings.shared
        let folder = settings.saveFolder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(fileName(format: settings.format))
        try write(image, scale: scale, format: settings.format, to: url)
        return url
    }

    static func temporaryFile(_ image: CGImage, scale: CGFloat) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Snipdot", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(fileName(format: .png))
        try write(image, scale: scale, format: .png, to: url)
        return url
    }
}
