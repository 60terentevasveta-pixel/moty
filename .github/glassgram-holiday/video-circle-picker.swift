import UIKit
import Display

final class GlassgramVideoCirclePicker: UIVisualEffectView {
    static let size = CGSize(width: 224.0, height: 47.0)
    private let stack = UIStackView()
    private var buttons: [UIButton] = []
    private(set) var selection: GlassgramVideoCircleAppearance = .circle
    var changed: ((GlassgramVideoCircleAppearance) -> Void)?

    init(selection: GlassgramVideoCircleAppearance) {
        super.init(effect: UIBlurEffect(style: .systemUltraThinMaterial))
        self.clipsToBounds = true
        self.layer.cornerCurve = .continuous
        self.layer.cornerRadius = Self.size.height / 2.0
        self.stack.distribution = .fillEqually
        self.stack.spacing = 2.0
        self.contentView.addSubview(self.stack)
        for (index, appearance) in GlassgramVideoCircleAppearance.allCases.enumerated() {
            let button = UIButton(type: .system)
            button.tag = index
            button.setImage(Self.icon(for: appearance), for: .normal)
            button.accessibilityLabel = appearance.title
            button.layer.cornerRadius = 19.0
            button.addTarget(self, action: #selector(self.tapped(_:)), for: .touchUpInside)
            self.stack.addArrangedSubview(button)
            self.buttons.append(button)
        }
        self.updateSelection(selection)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.stack.frame = self.contentView.bounds.insetBy(dx: 4.0, dy: 3.0)
    }

    func updateSelection(_ appearance: GlassgramVideoCircleAppearance) {
        self.selection = appearance
        for (option, button) in zip(GlassgramVideoCircleAppearance.allCases, self.buttons) {
            let selected = option == appearance
            button.backgroundColor = selected ? UIColor.label.withAlphaComponent(0.14) : .clear
            button.tintColor = .label
            button.accessibilityTraits = selected ? [.button, .selected] : .button
        }
    }

    func step(by delta: Int) {
        let appearances = GlassgramVideoCircleAppearance.allCases
        guard let index = appearances.firstIndex(of: self.selection) else { return }
        self.changed?(appearances[(index + delta + appearances.count) % appearances.count])
    }

    @objc private func tapped(_ button: UIButton) {
        self.changed?(GlassgramVideoCircleAppearance.allCases[button.tag])
    }

    private static func icon(for appearance: GlassgramVideoCircleAppearance) -> UIImage? {
        if appearance == .animated {
            return UIImage(systemName: "arrow.triangle.2.circlepath", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17.0, weight: .semibold))
        }
        let bounds = CGRect(x: 0.0, y: 0.0, width: 23.0, height: 23.0)
        return UIGraphicsImageRenderer(size: bounds.size).image { renderer in
            let context = renderer.cgContext
            context.addPath(GlassgramVideoCircleAppearance.path(for: appearance.outline(), in: bounds.insetBy(dx: 2.0, dy: 2.0)))
            context.setLineWidth(1.7)
            context.setLineJoin(.round)
            context.setStrokeColor(UIColor.black.cgColor)
            context.strokePath()
        }.withRenderingMode(.alwaysTemplate)
    }
}
