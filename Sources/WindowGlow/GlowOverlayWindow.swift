import AppKit
import QuartzCore
import SwiftUI

final class GlowOverlayWindow: NSWindow {
    static let outsetPadding: CGFloat = 10.0

    private let glowView = GlowOverlayView(frame: .zero)

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        level = .normal
        alphaValue = 0.0
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]

        contentView = glowView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func updateTargetFrame(_ targetWindowFrame: NSRect) {
        let paddedFrame = targetWindowFrame.insetBy(
            dx: -Self.outsetPadding,
            dy: -Self.outsetPadding
        )
        if frame != paddedFrame {
            setFrame(paddedFrame, display: true)
        }
        glowView.updateLayout()
    }

    func applyStyle(color: NSColor, lineWidth: CGFloat) {
        glowView.applyStyle(color: color, lineWidth: lineWidth)
    }
}

private final class GlowOverlayView: NSView {
    private let ambientHaloLayer = CAShapeLayer()
    private let gradientLayer = CAGradientLayer()
    private let strokeMaskLayer = CAShapeLayer()

    private let windowCornerRadius: CGFloat = 11.0
    private var baseColor: NSColor = NSColor(calibratedWhite: 0.96, alpha: 1.0)
    private var strokeWidth: CGFloat = 1.5

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setupLayers()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupLayers() {
        guard let rootLayer = layer else { return }
        rootLayer.masksToBounds = false

        // 外層極柔和光暈，幫助深色背景分離但不刺眼
        ambientHaloLayer.fillColor = nil
        ambientHaloLayer.shadowOffset = .zero
        ambientHaloLayer.shadowRadius = 4.5
        ambientHaloLayer.shadowOpacity = 0.45
        rootLayer.addSublayer(ambientHaloLayer)

        // 模仿 macOS 原生頂光材質：上方微亮、下方柔和收斂
        gradientLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        gradientLayer.endPoint = CGPoint(x: 0.5, y: 0.0)

        strokeMaskLayer.fillColor = nil
        strokeMaskLayer.strokeColor = NSColor.white.cgColor
        gradientLayer.mask = strokeMaskLayer
        rootLayer.addSublayer(gradientLayer)

        applyStyle(color: baseColor, lineWidth: strokeWidth)
    }

    override func layout() {
        super.layout()
        updateLayout()
    }

    func applyStyle(color: NSColor, lineWidth: CGFloat) {
        baseColor = color
        strokeWidth = lineWidth

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let topColor = color.withAlphaComponent(1.0).cgColor
        let midColor = color.withAlphaComponent(0.78).cgColor
        let bottomColor = color.withAlphaComponent(0.52).cgColor
        gradientLayer.colors = [topColor, midColor, bottomColor]
        gradientLayer.locations = [0.0, 0.45, 1.0]

        strokeMaskLayer.lineWidth = lineWidth

        ambientHaloLayer.strokeColor = color.withAlphaComponent(0.32).cgColor
        ambientHaloLayer.lineWidth = lineWidth + 0.75
        ambientHaloLayer.shadowColor = color.cgColor

        CATransaction.commit()
        updateLayout()
    }

    func updateLayout() {
        guard bounds.width > GlowOverlayWindow.outsetPadding * 2,
              bounds.height > GlowOverlayWindow.outsetPadding * 2 else {
            return
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        gradientLayer.frame = bounds
        ambientHaloLayer.frame = bounds
        strokeMaskLayer.frame = bounds

        // 往外偏移 0.5pt 緊貼視窗外緣，不遮擋視窗內文字且貼合度最高
        let borderRect = bounds
            .insetBy(dx: GlowOverlayWindow.outsetPadding, dy: GlowOverlayWindow.outsetPadding)
            .insetBy(dx: -0.5, dy: -0.5)

        let continuousPath = RoundedRectangle(
            cornerRadius: windowCornerRadius,
            style: .continuous
        ).path(in: borderRect).cgPath

        strokeMaskLayer.path = continuousPath
        ambientHaloLayer.path = continuousPath

        CATransaction.commit()
    }
}
