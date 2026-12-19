import AppKit
import ImageIO
import SwiftUI

extension Color {
    init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        var int: UInt64 = 0
        Scanner(string: value).scanHexInt64(&int)
        let r, g, b: Double
        if value.count == 6 {
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        } else {
            r = 0.3; g = 0.55; b = 1.0
        }
        self.init(red: r, green: g, blue: b)
    }
}

enum AccentPreset: String, CaseIterable, Identifiable {
    case blue = "#4C8DFF"
    case purple = "#A46BFF"
    case green = "#4CC38A"
    case orange = "#FF9F43"
    case pink = "#FF6B9D"
    case graphite = "#A6B0C0"

    var id: String { rawValue }

    var color: Color { Color(hex: rawValue) }

    var name: String {
        switch self {
        case .blue: return "蓝色"
        case .purple: return "紫色"
        case .green: return "绿色"
        case .orange: return "橙色"
        case .pink: return "粉色"
        case .graphite: return "石墨"
        }
    }
}

struct LauncherTheme {
    let accent: Color
    let fontSize: CGFloat
    let showSubtitles: Bool
    let showKindBadge: Bool
    let backgroundOpacity: Double

    init(config: ThemeConfig) {
        accent = Color(hex: config.accentHex)
        fontSize = CGFloat(max(11, min(20, config.fontSize)))
        showSubtitles = config.showSubtitles
        showKindBadge = config.showKindBadge
        backgroundOpacity = config.backgroundOpacity
    }

    var rowHeight: CGFloat { max(44, fontSize + 32) }

    var overlayOpacity: Double {
        min(0.82, max(0.04, 0.10 + (1.0 - backgroundOpacity) * 1.25))
    }

    var primaryText: Color { Color.white.opacity(0.94) }
    var secondaryText: Color { Color.white.opacity(0.52) }
    var tertiaryText: Color { Color.white.opacity(0.38) }
}

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

final class IconProvider {
    static let shared = IconProvider()

    /// 使用 NSCache 自动淘汰；键里带尺寸，避免大图与缩略图互相污染。
    private let cache = NSCache<NSString, NSImage>()
    private let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "heic", "tiff", "bmp", "webp", "icns"]

    private init() {
        cache.countLimit = 400
    }

    /// `size` 为逻辑尺寸；实际解码到 2x 像素，兼顾 Retina 与内存。
    func image(forFile path: String, size: CGFloat = 32) -> NSImage {
        let key = "\(path)#\(Int(size))" as NSString
        if let cached = cache.object(forKey: key) { return cached }

        let ext = (path as NSString).pathExtension.lowercased()
        var image: NSImage?
        if imageExtensions.contains(ext) {
            // 直接按目标像素解码，避免把 4000px 的原图整张读进内存。
            image = Self.thumbnail(path: path, maxPixel: max(16, Int(size * 2)))
        }
        if image == nil {
            image = NSWorkspace.shared.icon(forFile: path)
        }
        let result = image ?? NSImage(size: NSSize(width: size, height: size))
        cache.setObject(result, forKey: key)
        return result
    }

    func image(forApp path: String) -> NSImage {
        image(forFile: path)
    }

    private static func thumbnail(path: String, maxPixel: Int) -> NSImage? {
        let url = URL(fileURLWithPath: path) as CFURL
        guard let source = CGImageSourceCreateWithURL(url, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
