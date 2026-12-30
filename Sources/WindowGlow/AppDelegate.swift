import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = GlowSettings.shared
    private let glowController = GlowController()
    private var statusItem: NSStatusItem?
    private lazy var appearancePanel = BorderColorPanel(settings: settings)
    private let statusMenu = NSMenu()

    private let contentOpacityOptions: [(title: String, value: Double)] = [
        ("極淡 (8%)", 0.08),
        ("標準 (13%)", 0.13),
        ("明顯 (20%)", 0.20),
        ("強 (28%)", 0.28),
        ("關閉（僅邊緣觸發）", 0.0)
    ]

    private let edgeOpacityOptions: [(title: String, value: Double)] = [
        ("柔和 (24%)", 0.24),
        ("標準 (35%)", 0.35),
        ("清晰 (48%)", 0.48),
        ("高對比 (65%)", 0.65)
    ]

    private let edgeWidthOptions: [(title: String, value: Double)] = [
        ("窄 (8 pt)", 8.0),
        ("標準 (12 pt)", 12.0),
        ("寬 (18 pt)", 18.0)
    ]

    private let lineWidthOptions: [(title: String, value: Double)] = [
        ("極細 (1.0 pt)", 1.0),
        ("標準 (1.5 pt)", 1.5),
        ("明顯 (2.0 pt)", 2.0)
    ]

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusBar()
        glowController.start()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(updateStatusIcon),
            name: GlowSettings.didChangeNotification,
            object: nil
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        glowController.stop()
    }

    private func setupStatusBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusMenu.delegate = self
        item.menu = statusMenu
        statusItem = item
        updateStatusIcon()
        rebuildMenu()
    }

    @objc private func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        let symbolName = settings.isEnabled ? "macwindow.on.rectangle" : "macwindow"
        if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "WindowGlow") {
            image.isTemplate = true
            button.image = image
            button.title = ""
            button.alphaValue = settings.isEnabled ? 1.0 : 0.45
        } else {
            button.title = settings.isEnabled ? "▣" : "▢"
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu()
    }

    private func rebuildMenu() {
        statusMenu.removeAllItems()

        let headerItem = NSMenuItem(
            title: settings.isEnabled ? "WindowGlow：運作中" : "WindowGlow：已暫停",
            action: nil,
            keyEquivalent: ""
        )
        headerItem.isEnabled = false
        statusMenu.addItem(headerItem)

        let toggleItem = NSMenuItem(
            title: settings.isEnabled ? "暫停微光邊界" : "啟用微光邊界",
            action: #selector(toggleEnabled),
            keyEquivalent: "e"
        )
        toggleItem.target = self
        statusMenu.addItem(toggleItem)

        statusMenu.addItem(.separator())

        // 層級遮擋模式
        let occlusionItem = NSMenuItem(
            title: "真實層級遮擋（只亮露出部分）",
            action: #selector(selectNaturalOcclusion),
            keyEquivalent: ""
        )
        occlusionItem.target = self
        occlusionItem.state = settings.xrayMode ? .off : .on
        statusMenu.addItem(occlusionItem)

        let xrayItem = NSMenuItem(
            title: "透視完整框線（浮於最上層）",
            action: #selector(selectXrayMode),
            keyEquivalent: ""
        )
        xrayItem.target = self
        xrayItem.state = settings.xrayMode ? .on : .off
        statusMenu.addItem(xrayItem)

        statusMenu.addItem(.separator())

        // 第 1 層焦點視窗行為
        let activeContentItem = NSMenuItem(
            title: "第 1 層內容區也維持微亮",
            action: #selector(toggleActiveContentGlow),
            keyEquivalent: ""
        )
        activeContentItem.target = self
        activeContentItem.state = settings.glowActiveContent ? .on : .off
        statusMenu.addItem(activeContentItem)

        statusMenu.addItem(.separator())

        // 子選單：背景層微亮強度
        statusMenu.addItem(makeSubmenuItem(
            title: "第 2、3 層微亮強度",
            options: contentOpacityOptions,
            current: settings.contentOpacity,
            selector: #selector(selectContentOpacity(_:))
        ))

        // 子選單：邊緣加亮強度
        statusMenu.addItem(makeSubmenuItem(
            title: "靠近邊緣加亮強度",
            options: edgeOpacityOptions,
            current: settings.edgeOpacity,
            selector: #selector(selectEdgeOpacity(_:))
        ))

        // 子選單：邊緣感應寬度
        statusMenu.addItem(makeSubmenuItem(
            title: "邊緣感應範圍",
            options: edgeWidthOptions,
            current: settings.edgeSensitivity,
            selector: #selector(selectEdgeSensitivity(_:))
        ))

        // 子選單：線條粗細
        statusMenu.addItem(makeSubmenuItem(
            title: "邊框粗細",
            options: lineWidthOptions,
            current: settings.lineWidth,
            selector: #selector(selectLineWidth(_:))
        ))

        let appearance = NSMenuItem(
            title: "邊框顏色與亮度…（\(Int((settings.brightness * 100).rounded()))%）",
            action: #selector(showAppearance),
            keyEquivalent: ""
        )
        appearance.target = self
        let color = settings.borderColor
        appearance.image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            color.drawSwatch(in: rect.insetBy(dx: 1, dy: 1))
            return true
        }
        statusMenu.addItem(appearance)

        // 子選單：微光色調
        let themeParent = NSMenuItem(title: "微光色調", action: nil, keyEquivalent: "")
        let themeSubmenu = NSMenu()
        for theme in GlowColorTheme.allCases {
            let item = NSMenuItem(
                title: theme.displayName,
                action: #selector(selectColorTheme(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = theme.rawValue
            item.state = (settings.colorTheme == theme) ? .on : .off
            themeSubmenu.addItem(item)
        }
        themeParent.submenu = themeSubmenu
        statusMenu.addItem(themeParent)

        statusMenu.addItem(.separator())

        let resetItem = NSMenuItem(
            title: "重置為預設值",
            action: #selector(resetDefaults),
            keyEquivalent: ""
        )
        resetItem.target = self
        statusMenu.addItem(resetItem)

        let quitItem = NSMenuItem(
            title: "結束 WindowGlow",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        statusMenu.addItem(quitItem)
    }

    private func makeSubmenuItem(
        title: String,
        options: [(title: String, value: Double)],
        current: Double,
        selector: Selector
    ) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for option in options {
            let item = NSMenuItem(title: option.title, action: selector, keyEquivalent: "")
            item.target = self
            item.representedObject = NSNumber(value: option.value)
            item.state = (abs(current - option.value) < 0.005) ? .on : .off
            submenu.addItem(item)
        }
        parent.submenu = submenu
        return parent
    }

    @objc private func toggleEnabled() {
        settings.isEnabled.toggle()
    }

    @objc private func selectNaturalOcclusion() {
        settings.xrayMode = false
    }

    @objc private func selectXrayMode() {
        settings.xrayMode = true
    }

    @objc private func toggleActiveContentGlow() {
        settings.glowActiveContent.toggle()
    }

    @objc private func selectContentOpacity(_ sender: NSMenuItem) {
        guard let num = sender.representedObject as? NSNumber else { return }
        settings.contentOpacity = num.doubleValue
    }

    @objc private func selectEdgeOpacity(_ sender: NSMenuItem) {
        guard let num = sender.representedObject as? NSNumber else { return }
        settings.edgeOpacity = num.doubleValue
    }

    @objc private func selectEdgeSensitivity(_ sender: NSMenuItem) {
        guard let num = sender.representedObject as? NSNumber else { return }
        settings.edgeSensitivity = num.doubleValue
    }

    @objc private func selectLineWidth(_ sender: NSMenuItem) {
        guard let num = sender.representedObject as? NSNumber else { return }
        settings.lineWidth = num.doubleValue
    }

    @objc private func selectColorTheme(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let theme = GlowColorTheme(rawValue: raw) else { return }
        if theme == .custom {
            if settings.hasCustomColor { settings.colorTheme = .custom }
            showAppearance()
        } else {
            settings.colorTheme = theme
            appearancePanel.close()
        }
    }

    @objc private func showAppearance() {
        appearancePanel.show(color: settings.borderColor)
    }

    @objc private func resetDefaults() {
        appearancePanel.close()
        settings.resetToDefaults()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
