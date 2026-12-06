import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Keeps the most recent captures as PNG files in ~/Library/Application Support/Snipdot/History.
final class CaptureHistory: @unchecked Sendable {
    static let shared = CaptureHistory()
    static let limit = 20

    let folder: URL
    private let queue = DispatchQueue(label: "snipdot.history", qos: .utility)

    private init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = support.appendingPathComponent("Snipdot/History", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func add(_ capture: Capture) {
        let image = capture.image
        let scale = capture.scale
        let folder = folder
        queue.async {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
            let url = folder.appendingPathComponent("Capture \(formatter.string(from: .now)).png")
            guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
            let props: [CFString: Any] = [kCGImagePropertyDPIWidth: 72 * scale, kCGImagePropertyDPIHeight: 72 * scale]
            CGImageDestinationAddImage(dest, image, props as CFDictionary)
            CGImageDestinationFinalize(dest)
            self.prune()
        }
    }

    func items(limit: Int = 10) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "png" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .prefix(limit)
            .map { $0 }
    }

    func thumbnail(for url: URL, maxPixels: Int = 96) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let size = NSSize(width: CGFloat(cg.width) / 2, height: CGFloat(cg.height) / 2)
        return NSImage(cgImage: cg, size: size)
    }

    func clear() {
        queue.async {
            for url in self.items(limit: .max) { try? FileManager.default.removeItem(at: url) }
        }
    }

    private func prune() {
        let all = items(limit: .max)
        for url in all.dropFirst(Self.limit) { try? FileManager.default.removeItem(at: url) }
    }
}
