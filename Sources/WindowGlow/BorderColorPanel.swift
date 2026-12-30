import AppKit

final class BorderColorPanel: NSObject {
    private let settings: GlowSettings
    private let preview = GlowOverlayView(frame: NSRect(x: 0, y: 0, width: 208, height: 56))
    private let slider = NSSlider()
    private let value = NSTextField(labelWithString: "")
    private let accessory = NSStackView()
    private var panel: NSColorPanel?
    private var syncing = false

    init(settings: GlowSettings) {
        self.settings = settings
        super.init()
        slider.minValue = GlowSettings.brightnessRange.lowerBound
        slider.maxValue = GlowSettings.brightnessRange.upperBound
        slider.isContinuous = true
        slider.target = self
        slider.action = #selector(changeBrightness)
        slider.setAccessibilityLabel("線條亮度")
        value.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        value.alignment = .right

        let background = NSView(frame: preview.frame)
        background.wantsLayer = true
        background.layer?.backgroundColor = NSColor(white: 0.13, alpha: 1).cgColor
        background.layer?.cornerRadius = 8
        background.addSubview(preview)
        let row = NSStackView(views: [NSTextField(labelWithString: "線條亮度"), slider, value])
        let stack = accessory
        stack.addArrangedSubview(background)
        stack.addArrangedSubview(row)
        stack.orientation = .vertical
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 10, right: 8)
        NSLayoutConstraint.activate([
            background.widthAnchor.constraint(equalToConstant: 208),
            background.heightAnchor.constraint(equalToConstant: 56),
            row.widthAnchor.constraint(equalTo: background.widthAnchor),
            value.widthAnchor.constraint(equalToConstant: 44)
        ])
        stack.setFrameSize(stack.fittingSize)
        NotificationCenter.default.addObserver(
            self, selector: #selector(updatePreview),
            name: GlowSettings.didChangeNotification, object: nil
        )
    }

    func show(color: NSColor) {
        let picker = NSColorPanel.shared
        panel = picker
        syncing = true
        picker.showsAlpha = false
        picker.isContinuous = true
        picker.color = color
        picker.accessoryView = accessory
        picker.setTarget(self)
        picker.setAction(#selector(changeColor(_:)))
        slider.doubleValue = settings.brightness
        updatePreview()
        syncing = false
        NSApp.activate(ignoringOtherApps: true)
        picker.makeKeyAndOrderFront(nil)
    }

    func close() {
        panel?.orderOut(nil)
    }

    @objc private func changeColor(_ sender: NSColorPanel) {
        guard !syncing else { return }
        settings.selectCustomColor(sender.color)
    }

    @objc private func changeBrightness() {
        settings.brightness = (slider.doubleValue * 100).rounded() / 100
    }

    @objc private func updatePreview() {
        guard panel != nil else { return }
        value.stringValue = "\(Int((settings.brightness * 100).rounded()))%"
        preview.applyStyle(color: settings.borderColor, lineWidth: settings.lineWidth)
        preview.alphaValue = settings.adjustedOpacity(settings.edgeOpacity)
    }
}
