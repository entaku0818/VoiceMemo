import Foundation
import UIKit
import ComposableArchitecture

/// Opaque, 8-bit sRGB. Only ASCII RGB hex is accepted; alpha is never inferred.
struct AppIconRGB: Equatable, Sendable {
    let red: UInt8
    let green: UInt8
    let blue: UInt8

    init?(_ input: String) {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard [3, 6].contains(text.utf8.count), text.utf8.allSatisfy({
            (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
        }) else { return nil }
        if text.count == 3 { text = text.map { "\($0)\($0)" }.joined() }
        guard let value = UInt32(text, radix: 16) else { return nil }
        red = UInt8((value >> 16) & 255)
        green = UInt8((value >> 8) & 255)
        blue = UInt8(value & 255)
    }

    var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }
}

enum AppIconImageExporter {
    enum ExportError: Error { case missingSource, renderingFailed }
    static let size = 1024

    /// The existing black/white microphone supplies coverage, including antialiasing.
    /// Replaces the black background with a flat RGB, preserving the white glyph.
    static func png(color: AppIconRGB) throws -> Data {
        guard let source = UIImage(named: "AppIconPreview")?.cgImage,
              source.width == size, source.height == size else { throw ExportError.missingSource }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let info = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let data: Data? = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: size, height: size,
                                          bitsPerComponent: 8, bytesPerRow: size * 4,
                                          space: space, bitmapInfo: info) else { return nil }
            context.draw(source, in: CGRect(x: 0, y: 0, width: size, height: size))
            let bytes = buffer.bindMemory(to: UInt8.self)
            for offset in stride(from: 0, to: buffer.count, by: 4) {
                let coverage = Int(bytes[offset])
                let foreground = 255 * coverage + 127
                let background = 255 - coverage
                bytes[offset] = UInt8((Int(color.red) * background + foreground) / 255)
                bytes[offset + 1] = UInt8((Int(color.green) * background + foreground) / 255)
                bytes[offset + 2] = UInt8((Int(color.blue) * background + foreground) / 255)
                bytes[offset + 3] = 255
            }
            guard let image = context.makeImage() else { return nil }
            return UIImage(cgImage: image, scale: 1, orientation: .up).pngData()
        }
        guard let data else { throw ExportError.renderingFailed }
        return data
    }

    /// A unique immutable snapshot. Keep for 24h after share dismissal so activity
    /// extensions can finish reading. Only expired files inside our directory are removed.
    static func snapshot(data: Data, color: AppIconRGB,
                         root: URL = FileManager.default.temporaryDirectory,
                         now: Date = Date()) throws -> URL {
        let directory = root.appendingPathComponent("VoiLogIconExports", isDirectory: true)
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        let entries = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey])
        for entry in entries where entry.lastPathComponent.hasPrefix("VoiLog-Icon-") && entry.pathExtension == "png" {
            let values = try entry.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey])
            if values.isRegularFile == true, let date = values.contentModificationDate,
               now.timeIntervalSince(date) > 24 * 60 * 60 {
                try? manager.removeItem(at: entry)
            }
        }
        let name = "VoiLog-Icon-\(color.hex.dropFirst())-\(UUID().uuidString).png"
        let url = directory.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }
}

struct AppIconImageClient: DependencyKey, Sendable {
    var render: @Sendable (AppIconRGB) async throws -> Data
    var snapshot: @Sendable (Data, AppIconRGB) async throws -> URL

    static let liveValue = Self(
        render: { color in try await Task.detached { try AppIconImageExporter.png(color: color) }.value },
        snapshot: { data, color in
            try await Task.detached { try AppIconImageExporter.snapshot(data: data, color: color) }.value
        }
    )
    static let testValue = Self(render: { _ in Data() }, snapshot: { _, _ in URL(fileURLWithPath: "/test.png") })
}

extension DependencyValues {
    var appIconImageClient: AppIconImageClient {
        get { self[AppIconImageClient.self] }
        set { self[AppIconImageClient.self] = newValue }
    }
}
