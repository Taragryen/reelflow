import AppKit

final class WelcomeView: NSView {
    let title = NSTextField(labelWithString: "Reelflow")
    let subtitle = NSTextField(wrappingLabelWithString: "")
    let hint = NSTextField(wrappingLabelWithString: "")
    let chooseButton = NSButton(title: "", target: nil, action: nil)
    let settingsButton = NSButton(title: "", target: nil, action: nil)

    init(icon: NSImage?) {
        super.init(frame: .zero)
        let image = NSImageView()
        image.image = icon ?? NSImage(systemSymbolName: "photo.on.rectangle", accessibilityDescription: nil)
        image.imageScaling = .scaleProportionallyUpOrDown
        image.widthAnchor.constraint(equalToConstant: 100).isActive = true
        image.heightAnchor.constraint(equalToConstant: 100).isActive = true
        title.font = .systemFont(ofSize: 32, weight: .semibold)
        subtitle.font = .systemFont(ofSize: 15)
        subtitle.textColor = .secondaryLabelColor
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        for label in [title, subtitle, hint] { label.alignment = .center }
        chooseButton.bezelStyle = .rounded
        chooseButton.controlSize = .large
        chooseButton.bezelColor = .controlAccentColor
        chooseButton.image = NSImage(systemSymbolName: "folder.badge.plus", accessibilityDescription: nil)
        chooseButton.imagePosition = .imageLeading
        chooseButton.font = .systemFont(ofSize: 14, weight: .medium)
        chooseButton.heightAnchor.constraint(equalToConstant: 38).isActive = true
        chooseButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 190).isActive = true
        let stack = NSStackView(views: [image, title, subtitle, chooseButton, hint])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.setCustomSpacing(22, after: subtitle)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        settingsButton.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        settingsButton.isBordered = false
        settingsButton.imagePosition = .imageOnly
        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(settingsButton)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -6),
            stack.widthAnchor.constraint(equalTo: widthAnchor, constant: -120),
            subtitle.widthAnchor.constraint(equalTo: stack.widthAnchor),
            hint.widthAnchor.constraint(equalTo: stack.widthAnchor),
            settingsButton.topAnchor.constraint(equalTo: topAnchor, constant: 38),
            settingsButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            settingsButton.widthAnchor.constraint(equalToConstant: 32),
            settingsButton.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let colors: [(NSColor, NSRect)] = [
            (.systemIndigo, NSRect(x: bounds.width * 0.05, y: bounds.height * 0.15, width: bounds.width * 0.85, height: bounds.height * 1.0)),
            (.systemBlue, NSRect(x: bounds.width * 0.45, y: -bounds.height * 0.25, width: bounds.width * 0.8, height: bounds.height * 1.1))
        ]
        for (color, rect) in colors {
            NSGradient(starting: color.withAlphaComponent(dark ? 0.16 : 0.10), ending: color.withAlphaComponent(0))?
                .draw(in: NSBezierPath(ovalIn: rect), relativeCenterPosition: .zero)
        }
    }
}
