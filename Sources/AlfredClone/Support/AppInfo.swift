import Foundation

enum AppInfo {
    /// 版本号以 Info.plist 的 CFBundleShortVersionString 为唯一来源；
    /// 直接运行 `swift build` 产物（没有 Info.plist）时回退到默认值。
    static var version: String {
        let value = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        if let value, !value.isEmpty { return value }
        return "1.0.0"
    }

    /// 侧边栏用的短版本号（major.minor）。
    static var shortVersion: String {
        let parts = version.split(separator: ".")
        return parts.count >= 2 ? parts.prefix(2).joined(separator: ".") : version
    }
}
