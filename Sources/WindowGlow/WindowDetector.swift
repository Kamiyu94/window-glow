import AppKit
import CoreGraphics

struct DetectedWindow: Equatable {
    let id: CGWindowID
    let ownerPID: pid_t
    let ownerName: String
    /// Quartz 全域座標（原點為主螢幕左上角，Y 向下）
    let cgBounds: CGRect
    /// AppKit 全域座標（原點為主螢幕左下角，Y 向上）
    let nsFrame: NSRect
    /// 畫面上的真實前後層級：0 = 最上層第 1 層，1 = 第 2 層，2 = 第 3 層...
    let zIndex: Int
}

enum HoverZone: Equatable {
    /// 視窗內容露出區域（點下去會選中／切換至該視窗）
    case content
    /// 四周邊緣或頂部標題列（點下去可直接拖曳移動或縮放）
    case edge
}

struct HitTestResult: Equatable {
    let window: DetectedWindow
    let zone: HoverZone
}

final class WindowDetector {
    /// macOS 視窗邊框往外約 4~5pt 仍屬於該視窗的縮放游標感應區
    private let outerResizeMargin: CGFloat = 5.0
    /// macOS 一般標題列／整合工具列的可拖曳高度
    private let titlebarHeight: CGFloat = 38.0
    private let minWindowWidth: CGFloat = 80.0
    private let minWindowHeight: CGFloat = 60.0

    private let ignoredOwners: Set<String> = [
        "Dock",
        "Window Server",
        "WindowManager",
        "Wallpaper",
        "SystemUIServer",
        "Control Center",
        "Notification Center",
        "Spotlight",
        "loginwindow",
        "CursorUIViewService"
    ]

    private let ownPID = ProcessInfo.processInfo.processIdentifier

    /// 取得目前畫面上所有一般應用程式視窗（已依 Z-Order 由上而下排序）
    func fetchVisibleWindows() -> [DetectedWindow] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let rawList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        let screens = NSScreen.screens
        let primaryHeight = screens.first?.frame.height ?? 1080.0
        let screenFrames = screens.map(\.frame)

        var results: [DetectedWindow] = []
        results.reserveCapacity(16)

        for entry in rawList {
            guard let ownerPID = entry[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID != ownPID else {
                continue
            }

            // 只鎖定一般應用程式視窗層級 (Layer 0)
            guard let layer = entry[kCGWindowLayer as String] as? Int,
                  layer == 0 else {
                continue
            }

            if let alpha = entry[kCGWindowAlpha as String] as? Double, alpha <= 0.01 {
                continue
            }

            let ownerName = (entry[kCGWindowOwnerName as String] as? String) ?? ""
            if ignoredOwners.contains(ownerName) {
                continue
            }

            guard let windowNumber = entry[kCGWindowNumber as String] as? UInt32,
                  let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let cgBounds = CGRect(dictionaryRepresentation: boundsDict),
                  cgBounds.width >= minWindowWidth,
                  cgBounds.height >= minWindowHeight else {
                continue
            }

            let nsFrame = Self.cgToNSRect(cgBounds, primaryScreenHeight: primaryHeight)

            // 排除原生全螢幕（佔滿整個螢幕含選單列高度，無法拖曳）
            let isNativeFullscreen = screenFrames.contains { screenFrame in
                abs(nsFrame.origin.x - screenFrame.origin.x) < 1.5 &&
                abs(nsFrame.origin.y - screenFrame.origin.y) < 1.5 &&
                abs(nsFrame.width - screenFrame.width) < 1.5 &&
                abs(nsFrame.height - screenFrame.height) < 1.5
            }
            if isNativeFullscreen {
                continue
            }

            let detected = DetectedWindow(
                id: windowNumber,
                ownerPID: ownerPID,
                ownerName: ownerName,
                cgBounds: cgBounds,
                nsFrame: nsFrame,
                zIndex: results.count
            )
            results.append(detected)
        }

        return results
    }

    /// 依 Z-Order 從第 1 層往下測試，找出滑鼠目前真正指向的視窗與區域
    func hitTest(at nsMousePoint: NSPoint, innerEdgeMargin: CGFloat) -> HitTestResult? {
        let screens = NSScreen.screens
        guard let primaryHeight = screens.first?.frame.height else {
            return nil
        }

        // 若滑鼠位於頂部系統 Menu Bar 區域內，不觸發下方視窗邊框
        if let activeScreen = screens.first(where: { NSMouseInRect(nsMousePoint, $0.frame, false) }) {
            if nsMousePoint.y > activeScreen.visibleFrame.maxY + 2.0 {
                return nil
            }
        }

        let cgMouse = Self.nsToCGPoint(nsMousePoint, primaryScreenHeight: primaryHeight)
        let windows = fetchVisibleWindows()

        for window in windows {
            let rect = window.cgBounds
            let expandedRect = rect.insetBy(dx: -outerResizeMargin, dy: -outerResizeMargin)

            guard expandedRect.contains(cgMouse) else {
                continue
            }

            // 第一個命中的視窗即為真實點擊目標（更下層的同座標視窗皆被此視窗遮擋）
            let innerRect = rect.insetBy(dx: innerEdgeMargin, dy: innerEdgeMargin)
            let isNearOuterOrInnerEdge: Bool
            if innerRect.isNull || innerRect.isEmpty || innerRect.width <= 0 || innerRect.height <= 0 {
                isNearOuterOrInnerEdge = true
            } else {
                isNearOuterOrInnerEdge = !innerRect.contains(cgMouse)
            }

            // Quartz 座標中 minY 為視窗頂部（標題列位置）
            let isInTitlebar = cgMouse.y >= (rect.minY - outerResizeMargin) &&
                               cgMouse.y <= (rect.minY + titlebarHeight)

            let zone: HoverZone = (isNearOuterOrInnerEdge || isInTitlebar) ? .edge : .content
            return HitTestResult(window: window, zone: zone)
        }

        return nil
    }

    func findWindow(id: CGWindowID) -> DetectedWindow? {
        return fetchVisibleWindows().first(where: { $0.id == id })
    }

    static func cgToNSRect(_ cgRect: CGRect, primaryScreenHeight: CGFloat) -> NSRect {
        let nsY = primaryScreenHeight - (cgRect.origin.y + cgRect.height)
        return NSRect(
            x: cgRect.origin.x,
            y: nsY,
            width: cgRect.width,
            height: cgRect.height
        )
    }

    static func nsToCGPoint(_ nsPoint: NSPoint, primaryScreenHeight: CGFloat) -> CGPoint {
        return CGPoint(
            x: nsPoint.x,
            y: primaryScreenHeight - nsPoint.y
        )
    }
}
