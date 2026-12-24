import AppKit
import CoreGraphics

final class GlowController {
    private let settings = GlowSettings.shared
    private let detector = WindowDetector()
    private let overlayWindow = GlowOverlayWindow()

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var animationTimer: Timer?
    private var housekeepingTimer: Timer?
    private var pendingSwitchWorkItem: DispatchWorkItem?

    private var currentWindowID: CGWindowID?
    private var currentZone: HoverZone?
    private var dragLockedWindowID: CGWindowID?

    private var currentAlpha: CGFloat = 0.0
    private var targetAlpha: CGFloat = 0.0

    private var lastHitTestTimestamp: TimeInterval = 0
    private let minHitTestInterval: TimeInterval = 1.0 / 60.0
    private let windowSwitchDebounce: TimeInterval = 0.04

    func start() {
        syncStyleFromSettings()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSettingsChanged),
            name: GlowSettings.didChangeNotification,
            object: nil
        )

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleActiveAppChanged),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )

        let mask: NSEvent.EventTypeMask = [
            .mouseMoved,
            .leftMouseDown,
            .leftMouseDragged,
            .leftMouseUp
        ]

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handleMouseEvent(event)
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handleMouseEvent(event)
            return event
        }
    }

    func stop() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
        }
        animationTimer?.invalidate()
        housekeepingTimer?.invalidate()
        pendingSwitchWorkItem?.cancel()
        overlayWindow.orderOut(nil)
    }

    @objc private func handleSettingsChanged() {
        syncStyleFromSettings()
        if !settings.isEnabled {
            pendingSwitchWorkItem?.cancel()
            dragLockedWindowID = nil
            setTargetAlpha(0.0)
            return
        }
        if let currentWindowID, let win = detector.findWindow(id: currentWindowID) {
            applyWindowOrdering(for: win)
        }
        evaluateAtCurrentMouse(immediateSwitch: true)
    }

    @objc private func handleActiveAppChanged() {
        // 切換焦點 App 後重新檢查一次 Z-Order（例如原本微亮的第 2 層變成第 1 層後自動淡出）
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.evaluateAtCurrentMouse(immediateSwitch: true)
        }
    }

    private func syncStyleFromSettings() {
        overlayWindow.applyStyle(
            color: settings.colorTheme.resolvedColor,
            lineWidth: CGFloat(settings.lineWidth)
        )
    }

    private func handleMouseEvent(_ event: NSEvent) {
        guard settings.isEnabled else { return }

        switch event.type {
        case .leftMouseDown:
            if currentZone == .edge, let currentWindowID {
                dragLockedWindowID = currentWindowID
            }
        case .leftMouseDragged:
            handleMouseDragged()
        case .leftMouseUp:
            let wasDragging = (dragLockedWindowID != nil)
            dragLockedWindowID = nil
            let delay = wasDragging ? 0.01 : 0.05
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.evaluateAtCurrentMouse(immediateSwitch: true)
            }
        case .mouseMoved:
            let now = ProcessInfo.processInfo.systemUptime
            guard now - lastHitTestTimestamp >= minHitTestInterval else { return }
            lastHitTestTimestamp = now
            evaluateAtCurrentMouse(immediateSwitch: false)
        default:
            break
        }
    }

    private func handleMouseDragged() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastHitTestTimestamp >= minHitTestInterval else { return }
        lastHitTestTimestamp = now

        guard let lockedID = dragLockedWindowID else {
            return
        }

        if let tracked = detector.findWindow(id: lockedID) {
            overlayWindow.updateTargetFrame(tracked.nsFrame)
            applyWindowOrdering(for: tracked)
            setTargetAlpha(CGFloat(settings.edgeOpacity))
        }
    }

    private func evaluateAtCurrentMouse(immediateSwitch: Bool) {
        guard settings.isEnabled else {
            setTargetAlpha(0.0)
            return
        }

        if dragLockedWindowID != nil {
            return
        }

        let mouseLocation = NSEvent.mouseLocation
        guard let hit = detector.hitTest(
            at: mouseLocation,
            innerEdgeMargin: CGFloat(settings.edgeSensitivity)
        ) else {
            pendingSwitchWorkItem?.cancel()
            currentZone = nil
            setTargetAlpha(0.0)
            return
        }

        let desiredAlpha = computeDesiredAlpha(for: hit)
        if desiredAlpha <= 0.001 {
            pendingSwitchWorkItem?.cancel()
            currentZone = hit.zone
            setTargetAlpha(0.0)
            return
        }

        // 同一個視窗內移動（例如從第 2 層內容區滑向它的邊緣）：零延遲直接加亮
        if hit.window.id == currentWindowID {
            pendingSwitchWorkItem?.cancel()
            currentZone = hit.zone
            overlayWindow.updateTargetFrame(hit.window.nsFrame)
            applyWindowOrdering(for: hit.window)
            setTargetAlpha(desiredAlpha)
            return
        }

        // 切換到不同視窗：加 40ms 微防抖，避免滑鼠快速甩過多層背景視窗時一路閃爍
        pendingSwitchWorkItem?.cancel()
        if immediateSwitch {
            activateTarget(hit: hit, alpha: desiredAlpha)
        } else {
            let targetID = hit.window.id
            let workItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                let latestMouse = NSEvent.mouseLocation
                guard let verifiedHit = self.detector.hitTest(
                    at: latestMouse,
                    innerEdgeMargin: CGFloat(self.settings.edgeSensitivity)
                ), verifiedHit.window.id == targetID else {
                    return
                }
                let latestAlpha = self.computeDesiredAlpha(for: verifiedHit)
                guard latestAlpha > 0.001 else {
                    self.setTargetAlpha(0.0)
                    return
                }
                self.activateTarget(hit: verifiedHit, alpha: latestAlpha)
            }
            pendingSwitchWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + windowSwitchDebounce, execute: workItem)
        }
    }

    private func computeDesiredAlpha(for hit: HitTestResult) -> CGFloat {
        switch hit.zone {
        case .edge:
            return CGFloat(settings.edgeOpacity)
        case .content:
            if hit.window.zIndex == 0 {
                // 第 1 層焦點視窗：預設內容區不亮，避免打字閱讀時干擾
                return settings.glowActiveContent ? CGFloat(settings.contentOpacity) : 0.0
            } else {
                // 第 2、3...N 層重疊視窗：滑鼠移到露出區域即微亮
                return CGFloat(settings.contentOpacity)
            }
        }
    }

    private func activateTarget(hit: HitTestResult, alpha: CGFloat) {
        currentWindowID = hit.window.id
        currentZone = hit.zone
        overlayWindow.updateTargetFrame(hit.window.nsFrame)
        applyWindowOrdering(for: hit.window)
        setTargetAlpha(alpha)
        ensureHousekeepingTimerRunning()
    }

    private func applyWindowOrdering(for targetWindow: DetectedWindow) {
        if settings.xrayMode {
            if overlayWindow.level != .floating {
                overlayWindow.level = .floating
            }
            overlayWindow.orderFrontRegardless()
        } else {
            if overlayWindow.level != .normal {
                overlayWindow.level = .normal
            }
            // 將邊框精準插在「目標視窗正上方、更上層視窗正下方」，自然遮擋不穿透
            overlayWindow.order(.above, relativeTo: Int(targetWindow.id))
        }
    }

    private func setTargetAlpha(_ newTarget: CGFloat) {
        targetAlpha = max(0.0, min(1.0, newTarget))
        guard animationTimer == nil else { return }

        animationTimer = Timer.scheduledTimer(
            withTimeInterval: 1.0 / 60.0,
            repeats: true
        ) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            self.stepAlphaAnimation()
        }
        if let animationTimer {
            RunLoop.main.add(animationTimer, forMode: .common)
        }
    }

    private func stepAlphaAnimation() {
        let diff = targetAlpha - currentAlpha
        if abs(diff) < 0.004 {
            currentAlpha = targetAlpha
            overlayWindow.alphaValue = currentAlpha
            animationTimer?.invalidate()
            animationTimer = nil

            if currentAlpha <= 0.001 {
                overlayWindow.orderOut(nil)
                currentWindowID = nil
                currentZone = nil
                stopHousekeepingTimer()
            }
            return
        }

        // 平滑指數趨近（約 110ms 完成過渡）
        currentAlpha += diff * 0.24
        overlayWindow.alphaValue = currentAlpha
    }

    private func ensureHousekeepingTimerRunning() {
        guard housekeepingTimer == nil else { return }
        // 當微光顯示中且滑鼠靜止時，低頻檢查視窗是否被快捷鍵關閉或移位
        let timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self,
                  self.dragLockedWindowID == nil,
                  let activeID = self.currentWindowID else {
                return
            }
            if let updatedWindow = self.detector.findWindow(id: activeID) {
                self.overlayWindow.updateTargetFrame(updatedWindow.nsFrame)
            } else {
                self.setTargetAlpha(0.0)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        housekeepingTimer = timer
    }

    private func stopHousekeepingTimer() {
        housekeepingTimer?.invalidate()
        housekeepingTimer = nil
    }
}
