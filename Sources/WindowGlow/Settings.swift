import AppKit

enum GlowColorTheme: String, CaseIterable {
    case moonlight = "moonlight"
    case accent = "accent"
    case cyan = "cyan"
    case amber = "amber"

    var displayName: String {
        switch self {
        case .moonlight: return "月光白（原生質感）"
        case .accent:    return "系統強調色"
        case .cyan:      return "冰川青"
        case .amber:     return "暖琥珀"
        }
    }

    var resolvedColor: NSColor {
        switch self {
        case .moonlight:
            return NSColor(calibratedWhite: 0.96, alpha: 1.0)
        case .accent:
            let base = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? NSColor.systemBlue
            return base.blended(withFraction: 0.38, of: .white) ?? base
        case .cyan:
            return NSColor(srgbRed: 0.52, green: 0.88, blue: 0.98, alpha: 1.0)
        case .amber:
            return NSColor(srgbRed: 0.98, green: 0.78, blue: 0.45, alpha: 1.0)
        }
    }
}

final class GlowSettings {
    static let shared = GlowSettings()
    static let didChangeNotification = Notification.Name("GlowSettingsDidChangeNotification")

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let isEnabled = "isEnabled"
        static let contentOpacity = "contentOpacity"
        static let edgeOpacity = "edgeOpacity"
        static let glowActiveContent = "glowActiveContent"
        static let xrayMode = "xrayMode"
        static let lineWidth = "lineWidth"
        static let edgeSensitivity = "edgeSensitivity"
        static let colorTheme = "colorTheme"
    }

    private init() {
        defaults.register(defaults: [
            Keys.isEnabled: true,
            Keys.contentOpacity: 0.13,
            Keys.edgeOpacity: 0.35,
            Keys.glowActiveContent: false,
            Keys.xrayMode: false,
            Keys.lineWidth: 1.5,
            Keys.edgeSensitivity: 12.0,
            Keys.colorTheme: GlowColorTheme.moonlight.rawValue
        ])
    }

    var isEnabled: Bool {
        get { defaults.bool(forKey: Keys.isEnabled) }
        set { defaults.set(newValue, forKey: Keys.isEnabled); notifyChange() }
    }

    /// 第 2、3...N 層背景視窗露出區域的微亮透明度
    var contentOpacity: Double {
        get { defaults.double(forKey: Keys.contentOpacity) }
        set { defaults.set(newValue, forKey: Keys.contentOpacity); notifyChange() }
    }

    /// 靠近四周邊緣或標題列時的加亮透明度
    var edgeOpacity: Double {
        get { defaults.double(forKey: Keys.edgeOpacity) }
        set { defaults.set(newValue, forKey: Keys.edgeOpacity); notifyChange() }
    }

    /// 第 1 層（當前焦點）視窗在內容區是否也要維持微亮
    var glowActiveContent: Bool {
        get { defaults.bool(forKey: Keys.glowActiveContent) }
        set { defaults.set(newValue, forKey: Keys.glowActiveContent); notifyChange() }
    }

    /// false = 夾在目標視窗原本的 Z 層級（真實遮擋）；true = 浮在最上層透視整圈邊框
    var xrayMode: Bool {
        get { defaults.bool(forKey: Keys.xrayMode) }
        set { defaults.set(newValue, forKey: Keys.xrayMode); notifyChange() }
    }

    var lineWidth: Double {
        get { defaults.double(forKey: Keys.lineWidth) }
        set { defaults.set(newValue, forKey: Keys.lineWidth); notifyChange() }
    }

    var edgeSensitivity: Double {
        get { defaults.double(forKey: Keys.edgeSensitivity) }
        set { defaults.set(newValue, forKey: Keys.edgeSensitivity); notifyChange() }
    }

    var colorTheme: GlowColorTheme {
        get {
            let raw = defaults.string(forKey: Keys.colorTheme) ?? GlowColorTheme.moonlight.rawValue
            return GlowColorTheme(rawValue: raw) ?? .moonlight
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.colorTheme)
            notifyChange()
        }
    }

    func resetToDefaults() {
        isEnabled = true
        contentOpacity = 0.13
        edgeOpacity = 0.35
        glowActiveContent = false
        xrayMode = false
        lineWidth = 1.5
        edgeSensitivity = 12.0
        colorTheme = .moonlight
    }

    private func notifyChange() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }
}
