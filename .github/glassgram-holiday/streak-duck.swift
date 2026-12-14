
private enum GlassgramStreakTier: Int {
    case yellow, orange, red, purple

    init(days: Int) {
        switch days {
        case 100...: self = .purple
        case 30...: self = .red
        case 7...: self = .orange
        default: self = .yellow
        }
    }

    var color: UIColor {
        switch self {
        case .yellow: return .systemYellow
        case .orange: return .systemOrange
        case .red: return .systemRed
        case .purple: return .systemPurple
        }
    }

    var waveCount: Int { self.rawValue + 1 }
    var sparkCount: Int { [16, 38, 53, 68][self.rawValue] }
    var hold: TimeInterval { [2.05, 2.85, 3.10, 3.55][self.rawValue] }
    var flareScale: CGFloat { [1.08, 1.16, 1.23, 1.30][self.rawValue] }
}

private final class GlassgramStreakFlame: UIView {
    private let halo = CAGradientLayer()
    private let outer = CAGradientLayer()
    private let inner = CAGradientLayer()
    private let outerShape = CAShapeLayer()
    private let innerShape = CAShapeLayer()
    private let embers = (0..<3).map { _ in CALayer() }

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.halo.type = .radial
        self.halo.startPoint = CGPoint(x: 0.5, y: 0.55)
        self.halo.endPoint = CGPoint(x: 0.94, y: 0.97)
        self.halo.locations = [0, 0.36, 0.65, 1]
        self.layer.addSublayer(self.halo)
        self.outer.mask = self.outerShape
        self.inner.mask = self.innerShape
        self.layer.addSublayer(self.outer)
        self.layer.addSublayer(self.inner)
        for ember in self.embers {
            ember.opacity = 0
            self.layer.addSublayer(ember)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(self.updateMotion), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.updateMotion()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.halo.frame = self.bounds.insetBy(dx: -self.bounds.width * 0.23, dy: -self.bounds.height * 0.18)
        for layer in [self.outer, self.inner] {
            layer.frame = self.bounds
        }
        self.outerShape.frame = self.outer.bounds
        self.innerShape.frame = self.inner.bounds
        for (index, ember) in self.embers.enumerated() {
            let diameter = self.bounds.width * (index == 1 ? 0.08 : 0.055)
            ember.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            ember.cornerRadius = diameter / 2
        }
        CATransaction.commit()
        self.updateMotion()
    }

    func update(color: UIColor, pending: Bool = false) {
        let warm = pending ? UIColor(white: 0.84, alpha: 1.0) : UIColor(red: 1.0, green: 0.81, blue: 0.39, alpha: 1.0)
        let hot = pending ? UIColor(white: 0.97, alpha: 1.0) : UIColor(red: 1.0, green: 0.97, blue: 0.78, alpha: 1.0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.halo.colors = [
            color.withAlphaComponent(0.36).cgColor,
            color.withAlphaComponent(0.16).cgColor,
            color.withAlphaComponent(0.045).cgColor,
            color.withAlphaComponent(0).cgColor
        ]
        self.outer.colors = [color.cgColor, color.cgColor, warm.cgColor]
        self.inner.colors = [warm.cgColor, hot.cgColor]
        for ember in self.embers {
            ember.backgroundColor = warm.cgColor
        }
        CATransaction.commit()
    }

    private func silhouette(phase: CGFloat, inner: Bool) -> CGPath {
        let sway = sin(phase) * 2.4 + sin(phase * 3.0) * 0.8
        let flicker = cos(phase * 2.0) * 1.6
        let side = cos(phase * 3.0) * 1.7
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 16.0 + sway, y: 4.0 + flicker))
        path.addCurve(to: CGPoint(x: 22.0, y: 19.0), control1: CGPoint(x: 15.0 + sway, y: 11.0), control2: CGPoint(x: 25.0, y: 12.0))
        path.addQuadCurve(to: CGPoint(x: 26.0 + side, y: 14.0 - flicker), control: CGPoint(x: 26.0, y: 18.0))
        path.addCurve(to: CGPoint(x: 16.0, y: 35.0), control1: CGPoint(x: 34.0 + side, y: 26.0), control2: CGPoint(x: 28.0, y: 35.0))
        path.addCurve(to: CGPoint(x: 7.0 - side, y: 15.0 + flicker), control1: CGPoint(x: 4.0, y: 35.0), control2: CGPoint(x: 1.0 - side, y: 25.0))
        path.addQuadCurve(to: CGPoint(x: 10.0, y: 21.0), control: CGPoint(x: 7.0 - side, y: 19.0))
        path.addCurve(to: CGPoint(x: 16.0 + sway, y: 4.0 + flicker), control1: CGPoint(x: 9.0, y: 14.0), control2: CGPoint(x: 15.0 + sway, y: 11.0))
        path.closeSubpath()
        let xScale = self.bounds.width / 32.0
        let yScale = self.bounds.height / 38.0
        let scale: CGFloat = inner ? 0.57 : 1.0
        var transform = CGAffineTransform(a: xScale * scale, b: 0, c: 0, d: yScale * scale, tx: inner ? 7.0 * xScale : 0, ty: inner ? 14.0 * yScale : 0)
        return path.copy(using: &transform) ?? path
    }

    @objc private func updateMotion() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.outerShape.path = self.silhouette(phase: 0, inner: false)
        self.innerShape.path = self.silhouette(phase: 1, inner: true)
        CATransaction.commit()
        guard self.window != nil, !UIAccessibility.isReduceMotionEnabled, !self.bounds.isEmpty else {
            self.outerShape.removeAnimation(forKey: "flame")
            self.innerShape.removeAnimation(forKey: "flame")
            for ember in self.embers { ember.removeAnimation(forKey: "rise") }
            return
        }

        for (index, shape) in [self.outerShape, self.innerShape].enumerated() {
            let animation = CAKeyframeAnimation(keyPath: "path")
            animation.values = (0...32).map { step in
                self.silhouette(phase: CGFloat(step) * 2.0 * .pi / 32.0 + CGFloat(index), inner: index == 1)
            }
            animation.duration = index == 0 ? 1.23 : 0.94
            animation.repeatCount = .infinity
            shape.add(animation, forKey: "flame")
        }

        for (index, ember) in self.embers.enumerated() {
            let offset = CGFloat(index - 1) * 0.14
            let rise = CABasicAnimation(keyPath: "position")
            rise.fromValue = CGPoint(x: self.bounds.width * (0.50 + offset), y: self.bounds.height * 0.59)
            rise.toValue = CGPoint(x: self.bounds.width * (0.50 + offset * 1.95), y: self.bounds.height * 0.04)
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 0.9, 0.62, 0]
            fade.keyTimes = [0, 0.23, 0.56, 1]
            let duration = 0.73 + Double(index) * 0.31
            rise.duration = duration
            fade.duration = duration
            let group = CAAnimationGroup()
            group.animations = [rise, fade]
            group.duration = duration
            group.repeatCount = .infinity
            group.beginTime = ember.convertTime(CACurrentMediaTime(), from: nil) + Double(index) * 0.19
            ember.add(group, forKey: "rise")
        }
    }
}

private final class GlassgramStreakBadge: UIView {
    private let flame = GlassgramStreakFlame(frame: .zero)
    private let count = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.addSubview(self.flame)
        self.count.font = .monospacedDigitSystemFont(ofSize: 16, weight: .bold)
        self.count.textColor = .white
        self.count.adjustsFontSizeToFitWidth = true
        self.count.minimumScaleFactor = 0.65
        self.count.layer.shadowColor = UIColor.black.cgColor
        self.count.layer.shadowOpacity = 0.85
        self.count.layer.shadowRadius = 2
        self.count.layer.shadowOffset = .zero
        self.addSubview(self.count)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset = min(9.0, self.bounds.width * 0.10)
        let availableWidth = max(0, self.bounds.width - inset * 2 - 3.0)
        let countWidth = min(ceil(self.count.intrinsicContentSize.width), availableWidth * 0.57)
        let flameWidth = min(33.0, max(0, self.bounds.height - 4.0) * 0.93, availableWidth - countWidth)
        let flameHeight = flameWidth / 0.93
        let flameX = (self.bounds.width - flameWidth - 3.0 - countWidth) / 2
        self.flame.frame = CGRect(x: flameX, y: self.bounds.midY - flameHeight / 2, width: flameWidth, height: flameHeight)
        self.count.frame = CGRect(x: self.flame.frame.maxX + 3.0, y: 0, width: countWidth, height: self.bounds.height)
    }

    func flameCenter(in view: UIView) -> CGPoint {
        self.layoutIfNeeded()
        return self.flame.convert(CGPoint(x: self.flame.bounds.midX, y: self.flame.bounds.midY), to: view)
    }

    func update(days: Int, pending: Bool) {
        let color = pending ? UIColor.systemGray : Self.color(for: days)
        let countText = String(days)
        if self.count.text != countText {
            self.count.text = countText
            self.setNeedsLayout()
        }
        self.flame.update(color: color, pending: pending)
    }

    static func color(for days: Int) -> UIColor {
        return GlassgramStreakTier(days: days).color
    }
}

private func glassgramDuckPickerFont(_ style: UIFont.TextStyle, size: CGFloat, weight: UIFont.Weight) -> UIFont {
    let base = UIFont.systemFont(ofSize: size, weight: weight)
    let descriptor = base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor
    return UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(descriptor: descriptor, size: size))
}

private final class GlassgramStreakDuckView: UIControl {
    private var sticker: DefaultAnimatedStickerNodeImpl?
    private var currentSticker: GlassgramDuckSticker?
    private var renderedSticker: GlassgramDuckSticker?
    private var renderedPixelSide = 0
    private let label = UILabel()
    private var active = true

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.label.font = glassgramDuckPickerFont(.caption1, size: 13, weight: .semibold)
        self.label.adjustsFontSizeToFitWidth = true
        self.label.minimumScaleFactor = 0.7
        self.label.textColor = .white
        self.label.textAlignment = .center
        self.label.layer.shadowColor = UIColor.black.cgColor
        self.label.layer.shadowOpacity = 0.9
        self.label.layer.shadowRadius = 2
        self.addSubview(self.label)
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = max(1.0, self.traitCollection.displayScale)
        let availableSide = max(0, min(self.bounds.width, self.bounds.height - 19))
        let pixelSide = Int((availableSide * scale).rounded(.down))
        let side = CGFloat(pixelSide) / scale
        let x = (((self.bounds.width - side) / 2) * scale).rounded() / scale
        let y = (((self.bounds.height - 19 - side) / 2) * scale).rounded() / scale
        let icon = CGRect(x: x, y: y, width: side, height: side)
        if let currentSticker = self.currentSticker, self.active, self.window != nil, pixelSide >= 2,
           self.renderedSticker != currentSticker || self.renderedPixelSide != pixelSide {
            self.configureSticker(currentSticker, pixelSide: pixelSide)
        }
        self.sticker?.view.frame = icon
        self.sticker?.updateLayout(size: icon.size)
        self.label.frame = CGRect(x: 0, y: icon.maxY, width: self.bounds.width, height: 19)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.sticker?.visibility = self.active && self.window != nil
        self.setNeedsLayout()
    }

    private func configureSticker(_ selection: GlassgramDuckSticker, pixelSide: Int) {
        self.sticker?.visibility = false
        self.sticker?.reset()
        self.sticker?.view.removeFromSuperview()
        let sticker = DefaultAnimatedStickerNodeImpl()
        sticker.overrideVisibility = true
        sticker.view.isUserInteractionEnabled = false
        self.insertSubview(sticker.view, belowSubview: self.label)
        sticker.setup(source: AnimatedStickerNodeLocalFileSource(name: selection.asset), width: pixelSide, height: pixelSide, playbackMode: .loop, mode: .direct(cachePathPrefix: nil))
        self.sticker = sticker
        self.renderedSticker = selection
        self.renderedPixelSide = pixelSide
        sticker.visibility = true
    }

    func update(outfit: GlassgramDuckOutfit, active: Bool) {
        if self.currentSticker != outfit.sticker || self.active != active {
            self.currentSticker = outfit.sticker
            self.setNeedsLayout()
        }
        self.active = active
        self.isHidden = !active
        self.sticker?.visibility = active && self.window != nil
        self.label.text = outfit.name
        self.accessibilityLabel = outfit.name
    }

    func animateSelection(direction: Int) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        self.transform = CGAffineTransform(translationX: CGFloat(direction) * 28, y: 0)
        self.alpha = 0.55
        UIView.animate(withDuration: 0.32, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.transform = .identity
            self.alpha = 1
        }
    }

}


private enum GlassgramDuckSticker: Int, CaseIterable {
    case waving = 28
    case laughter = 34
    case hearts = 16
    case cool = 29
    case shock = 2
    case thinking = 27
    case angry = 31
    case crying = 33
    case sleeping = 15
    case money = 26

    var title: String {
        switch self {
        case .waving: return "Помахать"
        case .laughter: return "Хохот"
        case .hearts: return "Влюблённость"
        case .cool: return "Крутая"
        case .shock: return "В шоке"
        case .thinking: return "Задумалась"
        case .angry: return "Злится"
        case .crying: return "Плачет"
        case .sleeping: return "Спит"
        case .money: return "Денежки"
        }
    }

    var emoji: String {
        switch self {
        case .waving: return "👋"
        case .laughter: return "😂"
        case .hearts: return "🥰"
        case .cool: return "😎"
        case .shock: return "😱"
        case .thinking: return "🤔"
        case .angry: return "😠"
        case .crying: return "😢"
        case .sleeping: return "😴"
        case .money: return "🤑"
        }
    }

    var asset: String { "GlassgramDuckSticker" + String(self.rawValue) }
}

private enum GlassgramDuckBackdrop: String, CaseIterable {
    case clear, midnight, aurora, cranberry

    var title: String {
        switch self {
        case .clear: return "Стандартный"
        case .midnight: return "Зимняя ночь"
        case .aurora: return "Северное сияние"
        case .cranberry: return "Клюквенный"
        }
    }

    private var wallpaperColors: [UInt32]? {
        switch self {
        case .clear: return nil
        case .midnight: return [0x5954AD, 0x192654]
        case .aurora: return [0x3DBAA3, 0x1A3066]
        case .cranberry: return [0xD1527D, 0x4D1C57]
        }
    }

    var pickerColors: [CGColor] {
        let colors = self.wallpaperColors ?? [0x38305F, 0x10162C]
        return colors.map { UIColor(rgb: $0).cgColor }
    }

    var wallpaper: TelegramWallpaper? {
        guard let colors = self.wallpaperColors else { return nil }
        return .gradient(.init(id: nil, colors: colors, settings: WallpaperSettings(rotation: 45)))
    }

}

private enum GlassgramDuckDecoration: String, CaseIterable {
    case none, snowfall, confetti, sparks

    var title: String {
        switch self {
        case .none: return "Без эффектов"
        case .snowfall: return "Снег"
        case .confetti: return "Конфетти"
        case .sparks: return "Искры"
        }
    }

    static func load(key: String) -> GlassgramDuckDecoration {
        let defaults = UserDefaults.standard
        return defaults.string(forKey: key + ".decoration").flatMap(Self.init(rawValue:))
            ?? (defaults.bool(forKey: key + ".glow") ? .sparks : .none)
    }
}

private final class GlassgramChatDecorationView: UIView {
    private var decoration: GlassgramDuckDecoration = .none
    private let particleLayer = CALayer()
    private var renderedSize = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.accessibilityElementsHidden = true
        self.clipsToBounds = true
        self.layer.addSublayer(self.particleLayer)
        NotificationCenter.default.addObserver(self, selector: #selector(self.refreshParticles), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.refreshParticles()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.refreshParticles()
    }

    func update(_ decoration: GlassgramDuckDecoration) {
        guard self.decoration != decoration else { return }
        self.decoration = decoration
        self.renderedSize = .zero
        self.refreshParticles()
    }

    @objc private func refreshParticles() {
        guard self.window != nil, !self.bounds.isEmpty, self.decoration != .none, !UIAccessibility.isReduceMotionEnabled else {
            self.particleLayer.sublayers = nil
            self.renderedSize = .zero
            return
        }
        let size = self.bounds.size
        guard size != self.renderedSize else { return }
        self.renderedSize = size
        self.particleLayer.sublayers = nil

        let textures: [CGImage]
        let count: Int
        let speed: Double
        switch self.decoration {
        case .none:
            return
        case .snowfall:
            textures = [Self.symbolImage("snowflake", color: .white)].compactMap { $0 }
            count = 34
            speed = 43
        case .confetti:
            let colors: [UInt32] = [0xFF577F, 0xFFD66C, 0x60E4C5, 0x77B5FF, 0xC98DFF]
            textures = colors.enumerated().compactMap { index, color in
                Self.confettiImage(color: UIColor(rgb: color), diagonal: index.isMultiple(of: 2))
            }
            count = 38
            speed = 92
        case .sparks:
            textures = [Self.symbolImage("sparkle", color: UIColor(rgb: 0xFFD065))].compactMap { $0 }
            count = 27
            speed = 65
        }
        guard !textures.isEmpty else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.particleLayer.frame = self.bounds
        for index in 0..<count {
            let particle = CALayer()
            let side = CGFloat(7 + (index * 7) % 15)
            let x = size.width * CGFloat((index * 23) % count) / CGFloat(count) + 3
            let drift = CGFloat((index * 19) % 29 - 14)
            let from = CGPoint(x: x, y: -side)
            let to = CGPoint(x: x + drift, y: size.height + side)
            particle.contents = textures[index % textures.count]
            particle.contentsScale = 2
            particle.contentsGravity = .resizeAspect
            particle.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            particle.position = from
            particle.opacity = Float(0.82 + Double(index % 4) * 0.055)
            if self.decoration == .snowfall {
                particle.shadowColor = (side >= 15 ? UIColor(rgb: 0xC5F6FF) : UIColor.black).cgColor
                particle.shadowOpacity = side >= 15 ? 0.54 : 0.25
                particle.shadowOffset = .zero
                particle.shadowRadius = side >= 15 ? 2.8 : 1.0
            }
            self.particleLayer.addSublayer(particle)

            let duration = Double(to.y - from.y) / (speed * (0.78 + Double(index % 7) * 0.075))
            let fall = CAKeyframeAnimation(keyPath: "position")
            let sway = CGFloat(3 + index % 8)
            let direction: CGFloat = index.isMultiple(of: 2) ? 1 : -1
            fall.values = (0...20).map { step in
                let progress = CGFloat(step) / 20
                let x = from.x + drift * progress + sin(progress * .pi * 4) * sway * direction
                return NSValue(cgPoint: CGPoint(x: x, y: from.y + (to.y - from.y) * progress))
            }
            fall.duration = duration
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = CGFloat(index) * 0.65
            spin.toValue = CGFloat(index) * 0.65 + (index.isMultiple(of: 2) ? 1 : -1) * CGFloat.pi * (self.decoration == .confetti ? 3 : 1)
            spin.duration = duration
            let loop = CAAnimationGroup()
            loop.animations = [fall, spin]
            loop.duration = duration
            loop.repeatCount = .infinity
            // Stagger the loop phases so opening the chat shows particles across the entire screen.
            loop.beginTime = particle.convertTime(CACurrentMediaTime(), from: nil) - duration * Double((index * 11) % count) / Double(count)
            particle.add(loop, forKey: "fall")
        }
        CATransaction.commit()
    }

    private static func symbolImage(_ name: String, color: UIColor) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        return UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20), format: format).image { _ in
            UIImage(systemName: name)?.withTintColor(color, renderingMode: .alwaysOriginal).draw(in: CGRect(x: 2, y: 2, width: 16, height: 16))
        }.cgImage
    }

    private static func confettiImage(color: UIColor, diagonal: Bool) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        return UIGraphicsImageRenderer(size: CGSize(width: 16, height: 21), format: format).image { _ in
            color.setFill()
            if diagonal {
                let shard = UIBezierPath()
                shard.move(to: CGPoint(x: 4, y: 5))
                shard.addLine(to: CGPoint(x: 13, y: 2))
                shard.addLine(to: CGPoint(x: 11, y: 16))
                shard.addLine(to: CGPoint(x: 2, y: 19))
                shard.close()
                shard.fill()
            } else {
                UIBezierPath(roundedRect: CGRect(x: 4, y: 3, width: 8, height: 15), cornerRadius: 2).fill()
            }
        }.cgImage
    }
}


private struct GlassgramDuckOutfit {
    static let defaultName = "Утка"

    var name: String
    var sticker: GlassgramDuckSticker
    var backdrop: GlassgramDuckBackdrop
    var decoration: GlassgramDuckDecoration

    init(key: String) {
        let defaults = UserDefaults.standard
        let storedId = defaults.integer(forKey: key + ".sticker")
        self.sticker = GlassgramDuckSticker(rawValue: storedId) ?? .waving
        self.name = defaults.string(forKey: key + ".name") ?? Self.defaultName
        self.backdrop = defaults.string(forKey: key + ".backdrop").flatMap(GlassgramDuckBackdrop.init(rawValue:)) ?? .clear
        self.decoration = GlassgramDuckDecoration.load(key: key)
    }

    func save(key: String) {
        let defaults = UserDefaults.standard
        defaults.set(self.name, forKey: key + ".name")
        defaults.set(self.sticker.rawValue, forKey: key + ".sticker")
        self.saveChatAppearance(key: key)
    }

    func saveChatAppearance(key: String) {
        let defaults = UserDefaults.standard
        defaults.set(self.backdrop.rawValue, forKey: key + ".backdrop")
        defaults.set(self.decoration.rawValue, forKey: key + ".decoration")
    }
}

private final class GlassgramDuckPickerController: UIViewController {
    private let key: String
    private let initialOutfit: GlassgramDuckOutfit
    private var outfit: GlassgramDuckOutfit
    private let preview = GlassgramStreakDuckView(frame: .zero)
    private let categories = UISegmentedControl(items: ["Стикеры", "Фон чата", "Эффекты"])
    private let nameField = UITextField()
    private let itemName = UILabel()
    private let page = UIPageControl()
    private let screenBackdrop = CAGradientLayer()
    private let screenDecoration = GlassgramChatDecorationView(frame: .zero)

    private func glassPanel(_ content: UIView, cornerRadius: CGFloat, inset: CGFloat) -> UIView {
        let effect: UIVisualEffect
        if #available(iOS 26.0, *) {
            effect = UIGlassEffect(style: .regular)
        } else {
            effect = UIBlurEffect(style: .systemThinMaterialDark)
        }
        let panel = UIVisualEffectView(effect: effect)
        panel.layer.cornerRadius = cornerRadius
        panel.layer.cornerCurve = .continuous
        panel.clipsToBounds = true
        panel.contentView.addSubview(content)
        content.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: panel.contentView.topAnchor, constant: inset),
            content.bottomAnchor.constraint(equalTo: panel.contentView.bottomAnchor, constant: -inset),
            content.leadingAnchor.constraint(equalTo: panel.contentView.leadingAnchor, constant: inset),
            content.trailingAnchor.constraint(equalTo: panel.contentView.trailingAnchor, constant: -inset)
        ])
        return panel
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.screenBackdrop.frame = self.view.bounds
        CATransaction.commit()
        self.screenDecoration.frame = self.view.bounds
    }

    init(key: String) {
        self.key = key
        let outfit = GlassgramDuckOutfit(key: key)
        self.initialOutfit = outfit
        self.outfit = outfit
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Выбор утки"
        self.overrideUserInterfaceStyle = .dark
        self.view.backgroundColor = UIColor(red: 0.05, green: 0.06, blue: 0.13, alpha: 1)
        self.screenBackdrop.endPoint = CGPoint(x: 1.0, y: 1.0)
        self.view.layer.insertSublayer(self.screenBackdrop, at: 0)
        self.view.addSubview(self.screenDecoration)
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.titleTextAttributes = [
            .foregroundColor: UIColor.white,
            .font: glassgramDuckPickerFont(.headline, size: 18, weight: .bold)
        ]
        self.navigationController?.navigationBar.standardAppearance = appearance
        self.navigationController?.navigationBar.scrollEdgeAppearance = appearance
        self.navigationController?.navigationBar.tintColor = .white
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(self.cancel))
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.save))

        let scroll = UIScrollView()
        scroll.keyboardDismissMode = .interactive
        self.view.addSubview(scroll)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 16
        scroll.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        ])

        self.nameField.text = self.outfit.name
        self.nameField.placeholder = GlassgramDuckOutfit.defaultName
        self.nameField.accessibilityLabel = "Имя утки"
        self.nameField.borderStyle = .none
        self.nameField.font = glassgramDuckPickerFont(.body, size: 17, weight: .medium)
        self.nameField.adjustsFontForContentSizeCategory = true
        self.nameField.textAlignment = .center
        self.nameField.clearButtonMode = .whileEditing
        self.nameField.addTarget(self, action: #selector(self.nameChanged), for: .editingChanged)

        let stage = UIView()
        stack.addArrangedSubview(stage)
        stage.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor, multiplier: 0.58).isActive = true
        stage.addSubview(self.preview)
        self.preview.isUserInteractionEnabled = false
        self.preview.isAccessibilityElement = false
        self.preview.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            self.preview.centerXAnchor.constraint(equalTo: stage.centerXAnchor),
            self.preview.centerYAnchor.constraint(equalTo: stage.centerYAnchor),
            self.preview.heightAnchor.constraint(equalTo: stage.heightAnchor, multiplier: 0.87),
            self.preview.widthAnchor.constraint(equalTo: stage.widthAnchor, multiplier: 0.94),
            self.preview.widthAnchor.constraint(lessThanOrEqualTo: stage.widthAnchor)
        ])
        for direction in [UISwipeGestureRecognizer.Direction.left, .right] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(self.swipe(_:)))
            swipe.direction = direction
            stage.addGestureRecognizer(swipe)
        }

        let categoryFont = glassgramDuckPickerFont(.subheadline, size: 14, weight: .semibold)
        self.categories.setTitleTextAttributes([.font: categoryFont], for: .normal)
        self.categories.selectedSegmentIndex = 0
        self.categories.addTarget(self, action: #selector(self.categoryChanged), for: .valueChanged)
        stack.addArrangedSubview(self.glassPanel(self.categories, cornerRadius: 24, inset: 5))

        let previous = UIButton(type: .system)
        previous.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        previous.accessibilityLabel = "Предыдущий вариант"
        previous.addTarget(self, action: #selector(self.previous), for: .touchUpInside)
        let next = UIButton(type: .system)
        next.setImage(UIImage(systemName: "chevron.right"), for: .normal)
        next.accessibilityLabel = "Следующий вариант"
        next.addTarget(self, action: #selector(self.nextOption), for: .touchUpInside)
        for button in [previous, next] {
            button.widthAnchor.constraint(equalToConstant: 44).isActive = true
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }
        self.itemName.textAlignment = .center
        self.itemName.font = glassgramDuckPickerFont(.title3, size: 20, weight: .bold)
        self.itemName.adjustsFontForContentSizeCategory = true
        self.itemName.adjustsFontSizeToFitWidth = true
        self.itemName.minimumScaleFactor = 0.7
        let navigation = UIStackView(arrangedSubviews: [previous, self.itemName, next])
        navigation.alignment = .center
        self.page.isUserInteractionEnabled = false
        self.page.pageIndicatorTintColor = UIColor.white.withAlphaComponent(0.25)
        self.page.currentPageIndicatorTintColor = .white
        let carousel = UIStackView(arrangedSubviews: [navigation, self.page])
        carousel.axis = .vertical
        carousel.spacing = 0
        stack.addArrangedSubview(self.glassPanel(carousel, cornerRadius: 27, inset: 6))

        let nameLabel = UILabel()
        nameLabel.text = "Имя утки"
        nameLabel.font = glassgramDuckPickerFont(.caption1, size: 12, weight: .semibold)
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = .secondaryLabel
        nameLabel.textAlignment = .center
        nameLabel.isAccessibilityElement = false
        let nameEditor = UIStackView(arrangedSubviews: [nameLabel, self.nameField])
        nameEditor.axis = .vertical
        nameEditor.spacing = 2
        self.nameField.heightAnchor.constraint(greaterThanOrEqualToConstant: 32).isActive = true
        stack.addArrangedSubview(self.glassPanel(nameEditor, cornerRadius: 24, inset: 9))
        self.refresh()
    }

    private var items: [String] {
        switch self.categories.selectedSegmentIndex {
        case 0: return GlassgramDuckSticker.allCases.map { "\($0.emoji) \($0.title)" }
        case 1: return GlassgramDuckBackdrop.allCases.map { $0.title }
        default: return GlassgramDuckDecoration.allCases.map { $0.title }
        }
    }

    private var selected: Int {
        switch self.categories.selectedSegmentIndex {
        case 0: return GlassgramDuckSticker.allCases.firstIndex(of: self.outfit.sticker) ?? 0
        case 1: return GlassgramDuckBackdrop.allCases.firstIndex(of: self.outfit.backdrop) ?? 0
        default: return GlassgramDuckDecoration.allCases.firstIndex(of: self.outfit.decoration) ?? 0
        }
    }

    private func cycle(by step: Int) {
        let count = self.items.count
        let index = (self.selected + step + count) % count
        switch self.categories.selectedSegmentIndex {
        case 0:
            self.outfit.sticker = GlassgramDuckSticker.allCases[index]
        case 1:
            self.outfit.backdrop = GlassgramDuckBackdrop.allCases[index]
            self.applyChatAppearance(self.outfit)
        default:
            self.outfit.decoration = GlassgramDuckDecoration.allCases[index]
            self.applyChatAppearance(self.outfit)
        }
        self.refresh()
        if self.categories.selectedSegmentIndex == 0 {
            self.preview.animateSelection(direction: step)
        }
    }

    private func refresh() {
        self.preview.update(outfit: self.outfit, active: true)
        self.screenBackdrop.colors = self.outfit.backdrop.pickerColors
        self.screenDecoration.update(self.outfit.decoration)
        self.itemName.text = self.items[self.selected]
        self.page.numberOfPages = self.items.count
        self.page.currentPage = self.selected
    }

    @objc private func swipe(_ recognizer: UISwipeGestureRecognizer) {
        self.cycle(by: recognizer.direction == .left ? 1 : -1)
    }
    @objc private func previous() { self.cycle(by: -1) }
    @objc private func nextOption() { self.cycle(by: 1) }
    @objc private func categoryChanged() { self.refresh() }
    @objc private func nameChanged() {
        let name = self.nameField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.outfit.name = name.isEmpty ? GlassgramDuckOutfit.defaultName : String(name.prefix(24))
        self.refresh()
    }
    private func applyChatAppearance(_ outfit: GlassgramDuckOutfit) {
        outfit.saveChatAppearance(key: self.key)
        NotificationCenter.default.post(name: Notification.Name("GlassgramStreakSettingsChanged"), object: nil)
    }

    @objc private func cancel() {
        if self.outfit.backdrop != self.initialOutfit.backdrop || self.outfit.decoration != self.initialOutfit.decoration {
            self.applyChatAppearance(self.initialOutfit)
        }
        self.dismiss(animated: true)
    }
    @objc private func save() {
        self.nameChanged()
        self.outfit.save(key: self.key)
        NotificationCenter.default.post(name: Notification.Name("GlassgramStreakSettingsChanged"), object: nil)
        self.dismiss(animated: true)
    }
}


extension ChatControllerNode {
    @objc private func glassgramStreakSettingsChanged() {
        self.requestLayout(.immediate)
    }

    private func glassgramTrackStreakMessages() {
        guard case let .peer(peerId) = self.chatLocation, peerId.namespace == Namespaces.Peer.CloudUser,
              peerId != self.context.account.peerId else { return }
        let location = self.context.chatLocationInput(for: self.chatLocation, contextHolder: self.chatLocationContextHolder)
        self.glassgramStreakHistory.set((self.context.account.viewTracker.aroundMessageHistoryViewForLocation(
            location, index: .upperBound, anchorIndex: .upperBound, count: 1000,
            clipHoles: false, fixedCombinedReadStates: nil, tag: nil
        )
        |> deliverOnMainQueue).start(next: { [weak self] view, _, _ in
            guard let self else { return }
            let key = self.glassgramStreakDuckKey + ".activity"
            let defaults = UserDefaults.standard
            var activity = defaults.dictionary(forKey: key) as? [String: Int] ?? [:]
            let calendar = Calendar.current
            for entry in view.entries {
                let message = entry.message
                guard message.id.namespace == Namespaces.Message.Cloud,
                      !message.media.contains(where: { $0 is TelegramMediaAction }) else { continue }
                let day = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(message.timestamp)))
                let dayKey = String(Int(day.timeIntervalSince1970))
                let direction = message.flags.contains(.Incoming) ? 1 : 2
                activity[dayKey, default: 0] |= direction
            }
            if activity != (defaults.dictionary(forKey: key) as? [String: Int] ?? [:]) {
                defaults.set(activity, forKey: key)
            }
            self.requestLayout(.immediate)
        }))
    }

    private func glassgramStreakDays() -> Int {
        let defaults = UserDefaults.standard
        let key = self.glassgramStreakDuckKey
        if let manual = defaults.object(forKey: key + ".days") as? Int {
            return manual
        }
        let activity = defaults.dictionary(forKey: key + ".activity") as? [String: Int] ?? [:]
        let calendar = Calendar.current
        var date = calendar.startOfDay(for: Date())
        if activity[String(Int(date.timeIntervalSince1970))] != 3,
           let yesterday = calendar.date(byAdding: .day, value: -1, to: date) {
            date = yesterday
        }
        var days = 0
        while activity[String(Int(date.timeIntervalSince1970))] == 3 {
            days += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: date) else { break }
            date = previous
        }
        return days
    }

    private func glassgramShowStreakCelebration(days: Int, previousDays: Int, fromGray: Bool) {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "glassgram.streak.enabled"),
              defaults.object(forKey: "glassgram.streak.showFlame") as? Bool ?? true,
              defaults.object(forKey: "glassgram.streak.celebration") as? Bool ?? true,
              self.view.window != nil else { return }
        guard self.glassgramStreakOverlay?.superview == nil else { return }
        let restoreKeyboard = self.isInputViewFocused
        let chatKey = self.glassgramStreakDuckKey
        let overlay = GlassgramStreakCelebration(frame: self.view.bounds)
        overlay.alpha = 0
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.view.addSubview(overlay)
        self.glassgramStreakOverlay = overlay
        if restoreKeyboard {
            overlay.onFinish = { [weak self] in
                guard let self, self.glassgramStreakDuckKey == chatKey,
                      let window = self.view.window, window.isKeyWindow,
                      let controller = self.controller, controller.presentedViewController == nil,
                      window.findFirstResponder() == nil else { return }
                self.ensureInputViewFocused()
            }
        }
        let play = { [weak self, weak overlay] in
            guard let self, let overlay, overlay.window != nil else { return }
            let badge = self.glassgramStreakBadge
            let origin = badge.window == overlay.window ? badge.flameCenter(in: overlay) : nil
            overlay.show(days: days, previousDays: previousDays, fromGray: fromGray, origin: origin)
        }
        if restoreKeyboard {
            overlay.waitForKeyboardToHide(play)
            self.dismissInput()
        } else {
            play()
        }
    }

    private func glassgramCelebrateStreak(days: Int) {
        let defaults = UserDefaults.standard
        let key = self.glassgramStreakDuckKey + ".milestone"
        let tier = days > 0 ? GlassgramStreakTier(days: days).rawValue : -1
        let previous = defaults.object(forKey: key) as? Int
        guard previous != tier else { return }
        if let previous, tier > previous, self.view.window == nil {
            return
        }
        defaults.set(tier, forKey: key)
        if let previous, tier > previous {
            self.glassgramShowStreakCelebration(days: days, previousDays: max(0, days - 1), fromGray: previous == -1)
        }
    }

    private func glassgramStreakMessageSent() {
        guard case let .peer(peerId) = self.chatLocation, peerId.namespace == Namespaces.Peer.CloudUser,
              peerId != self.context.account.peerId else { return }
        let key = self.glassgramStreakDuckKey + ".recording"
        guard let recording = GlassgramStreakRecording.load(key: key), recording.armed else { return }
        GlassgramStreakRecording(target: recording.target, armed: false).save(key: key)
        self.requestLayout(.immediate)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self, self.glassgramStreakDuckKey + ".recording" == key,
                  let current = GlassgramStreakRecording.load(key: key),
                  current.target == recording.target, !current.armed else { return }
            self.glassgramShowStreakCelebration(days: recording.target, previousDays: recording.displayedDays, fromGray: true)
        }
    }

    private func glassgramUpdateChatWallpaper(presentationState: ChatPresentationInterfaceState, force: Bool, animated: Bool) {
        guard self.ownsBackgroundNode else { return }
        var wallpaper = presentationState.chatWallpaper
        var decoration: GlassgramDuckDecoration = .none
        if case let .peer(peerId) = self.chatLocation, peerId.namespace == Namespaces.Peer.CloudUser,
           peerId != self.context.account.peerId {
            let key = self.glassgramStreakDuckKey
            if let value = UserDefaults.standard.string(forKey: key + ".backdrop"),
               let selected = GlassgramDuckBackdrop(rawValue: value)?.wallpaper {
                wallpaper = selected
            }
            decoration = GlassgramDuckDecoration.load(key: key)
        }
        let decorationView = self.glassgramChatDecoration
        decorationView.update(decoration)
        if decoration == .none {
            decorationView.removeFromSuperview()
        } else if decorationView.superview !== self.view {
            decorationView.frame = self.view.bounds
            decorationView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            if let overlay = self.glassgramStreakOverlay, overlay.superview === self.view {
                self.view.insertSubview(decorationView, belowSubview: overlay)
            } else {
                self.view.addSubview(decorationView)
            }
        }
        let wallpaperChanged = self.glassgramAppliedChatWallpaper != wallpaper
        guard force || wallpaperChanged else { return }
        self.glassgramAppliedChatWallpaper = wallpaper
        if wallpaperChanged {
            // The edge nodes sample the wallpaper they were created for.
            self.topBackgroundEdgeEffectNode?.view.removeFromSuperview()
            self.topBackgroundEdgeEffectNode = nil
            self.bottomBackgroundEdgeEffectNode?.view.removeFromSuperview()
            self.bottomBackgroundEdgeEffectNode = nil
        }
        self.backgroundNode.update(wallpaper: wallpaper, starGift: presentationState.theme.starGift, animated: animated)
    }

    private func glassgramUpdateStreak(layout: ContainerViewLayout, top: CGFloat) {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "glassgram.streak.enabled"),
              case let .peer(peerId) = self.chatLocation, peerId.namespace == Namespaces.Peer.CloudUser,
              peerId != self.context.account.peerId else {
            self.glassgramStreakBadge.removeFromSuperview()
            self.glassgramStreakDuck.removeFromSuperview()
            self.glassgramStreakOverlay?.removeFromSuperview()
            return
        }

        let key = self.glassgramStreakDuckKey
        let recording = GlassgramStreakRecording.load(key: key + ".recording")
        let days = recording?.displayedDays ?? self.glassgramStreakDays()
        let showFlame = defaults.object(forKey: "glassgram.streak.showFlame") as? Bool ?? true
        let showDuck = defaults.object(forKey: "glassgram.streak.showDuck") as? Bool ?? true

        let duck = self.glassgramStreakDuck
        if showDuck, days > 0 || recording != nil {
            duck.update(outfit: GlassgramDuckOutfit(key: key), active: true)
            duck.frame = CGRect(x: layout.size.width - layout.safeInsets.right - 120, y: top + 5, width: 110, height: 118)
            if duck.superview == nil {
                duck.removeTarget(self, action: #selector(self.glassgramEditStreakDuck), for: .touchUpInside)
                duck.addTarget(self, action: #selector(self.glassgramEditStreakDuck), for: .touchUpInside)
                self.contentContainerNode.contentNode.view.insertSubview(duck, belowSubview: self.navigateButtons.view)
            }
        } else {
            duck.removeFromSuperview()
        }

        let badge = self.glassgramStreakBadge
        if showFlame, days > 0 || recording != nil,
           let titleView = self.controller?.chatTitleView, let slot = titleView.glassgramStreakSlot,
           slot.width >= 24 {
            let width = min(slot.width, CGFloat(37 + String(days).count * 9))
            badge.frame = CGRect(x: slot.maxX - width, y: slot.minY, width: width, height: slot.height)
            badge.update(days: days, pending: recording?.armed ?? false)
            if badge.superview !== titleView {
                titleView.addSubview(badge)
            }
        } else {
            badge.removeFromSuperview()
            self.glassgramStreakOverlay?.removeFromSuperview()
        }
        if recording == nil {
            self.glassgramCelebrateStreak(days: days)
        }
    }


    private var glassgramStreakDuckKey: String {
        return "glassgram.streak.duck." + String(self.context.account.peerId.toInt64()) + "." + String(self.chatLocation.peerId?.toInt64() ?? 0)
    }

    @objc private func glassgramEditStreakDuck() {
        guard let controller = self.controller else { return }
        self.glassgramPresentStreakDuckSettings(from: controller)
    }

    private func glassgramPresentStreakDuckSettings(from controller: UIViewController) {
        let wardrobe = GlassgramDuckPickerController(key: self.glassgramStreakDuckKey)
        let navigation = UINavigationController(rootViewController: wardrobe)
        navigation.modalPresentationStyle = .fullScreen
        controller.present(navigation, animated: true)
    }
}


private final class GlassgramStreakCelebration: UIView {
    private let glow = CAGradientLayer()
    private let flame = GlassgramStreakFlame(frame: .zero)
    private let oldNumber = UILabel()
    private let newNumber = UILabel()
    private let caption = UILabel()
    private var pendingPlayback: (() -> Void)?
    var onFinish: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = true
        self.accessibilityElementsHidden = true
        self.backgroundColor = UIColor(red: 0.045, green: 0.034, blue: 0.075, alpha: 0.91)
        self.glow.type = .radial
        self.glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        self.glow.endPoint = CGPoint(x: 0.98, y: 0.98)
        self.glow.locations = [0, 0.46, 1]
        self.layer.addSublayer(self.glow)
        self.addSubview(self.flame)
        for label in [self.oldNumber, self.newNumber] {
            label.textAlignment = .center
            label.font = .monospacedDigitSystemFont(ofSize: 76, weight: .bold)
            label.textColor = UIColor(red: 1.0, green: 0.98, blue: 0.90, alpha: 1.0)
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.4
            self.addSubview(label)
        }
        self.caption.text = "ДНЕЙ ПОДРЯД"
        self.caption.textAlignment = .center
        self.caption.font = glassgramDuckPickerFont(.headline, size: 15, weight: .bold)
        self.caption.textColor = UIColor(red: 0.96, green: 0.79, blue: 0.59, alpha: 1.0)
        self.addSubview(self.caption)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let center = CGPoint(x: self.bounds.midX, y: self.bounds.height * 0.385)
        let side = min(150.0, self.bounds.height * 0.24, self.bounds.width * 0.45)
        for label in [self.oldNumber, self.newNumber] {
            label.bounds = CGRect(x: 0, y: 0, width: self.bounds.width - 40, height: 94)
            label.center = CGPoint(x: center.x, y: center.y + side * 0.83)
        }
        self.caption.bounds = CGRect(x: 0, y: 0, width: self.bounds.width - 40, height: 28)
        self.caption.center = CGPoint(x: center.x, y: center.y + side * 0.83 + 56)
        self.flame.bounds = CGRect(x: 0, y: 0, width: side * 0.90, height: side)
        self.flame.center = center
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.glow.frame = CGRect(x: center.x - side * 1.65, y: center.y - side * 1.59, width: side * 3.3, height: side * 3.3)
        CATransaction.commit()
    }

    func waitForKeyboardToHide(_ play: @escaping () -> Void) {
        self.pendingPlayback = play
        NotificationCenter.default.addObserver(self, selector: #selector(self.startPendingPlayback), name: UIResponder.keyboardDidHideNotification, object: nil)
        // Hardware keyboards and custom input views may resign without a keyboard notification.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            self?.startPendingPlayback()
        }
    }

    @objc private func startPendingPlayback() {
        let play = self.pendingPlayback
        self.pendingPlayback = nil
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardDidHideNotification, object: nil)
        play?()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func show(days: Int, previousDays: Int, fromGray: Bool, origin: CGPoint?) {
        self.layoutIfNeeded()
        let tier = GlassgramStreakTier(days: days)
        let oldColor = fromGray ? UIColor.systemGray : GlassgramStreakTier(days: previousDays).color
        let color = tier.color
        let end = self.flame.center
        let start = origin ?? CGPoint(x: end.x, y: max(self.safeAreaInsets.top, end.y * 0.24))
        self.oldNumber.text = String(previousDays)
        self.newNumber.text = String(days)
        self.alpha = 0
        self.glow.opacity = 0
        self.glow.colors = [color.withAlphaComponent(0.65).cgColor, color.withAlphaComponent(0.16).cgColor, color.withAlphaComponent(0).cgColor]

        if UIAccessibility.isReduceMotionEnabled {
            self.oldNumber.alpha = 0
            self.flame.update(color: color)
            self.glow.opacity = 1
            UIView.animate(withDuration: 0.22) { self.alpha = 1 }
            self.dismiss(after: 1.65)
            return
        }

        self.flame.update(color: oldColor, pending: fromGray)
        self.oldNumber.alpha = 0
        self.oldNumber.transform = CGAffineTransform(translationX: 0, y: 18)
        self.newNumber.alpha = 0
        self.newNumber.transform = CGAffineTransform(translationX: 0, y: 30)
        self.caption.alpha = 0
        self.caption.transform = CGAffineTransform(translationX: 0, y: 10)

        let flyIn = CGMutablePath()
        flyIn.move(to: start)
        flyIn.addQuadCurve(to: end, control: CGPoint(x: end.x - self.flame.bounds.width * 0.65, y: start.y + (end.y - start.y) * 0.15))
        let flight = CAKeyframeAnimation(keyPath: "position")
        flight.path = flyIn
        flight.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        let growth = CAKeyframeAnimation(keyPath: "transform.scale")
        growth.values = [0.07, 0.27, 1.12, 1.0]
        growth.keyTimes = [0, 0.45, 0.84, 1]
        for animation in [flight, growth] {
            animation.duration = 0.76
        }
        let arrival = CAAnimationGroup()
        arrival.animations = [flight, growth]
        arrival.duration = 0.76
        self.flame.layer.add(arrival, forKey: "flight")
        self.addTrail(from: start, to: end, color: oldColor)

        UIView.animate(withDuration: 0.58, delay: 0, options: .curveEaseOut) {
            self.alpha = 1
        }
        let glowArrival = CABasicAnimation(keyPath: "opacity")
        glowArrival.fromValue = 0
        glowArrival.toValue = 0.85
        glowArrival.duration = 0.65
        self.glow.opacity = 0.85
        self.glow.add(glowArrival, forKey: "arrival")
        UIView.animate(withDuration: 0.24, delay: 0.62, options: .curveEaseOut) {
            self.oldNumber.alpha = 1
            self.oldNumber.transform = .identity
        }
        UIView.animate(withDuration: 0.22, delay: 1.11, options: .curveEaseIn) {
            self.oldNumber.alpha = 0
            self.oldNumber.transform = CGAffineTransform(translationX: 0, y: -25)
        }
        UIView.animate(withDuration: 0.38, delay: 1.12, usingSpringWithDamping: 0.66, initialSpringVelocity: 0.5, options: []) {
            self.newNumber.alpha = 1
            self.newNumber.transform = .identity
        }
        UIView.animate(withDuration: 0.25, delay: 1.38, options: .curveEaseOut) {
            self.caption.alpha = 1
            self.caption.transform = .identity
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.11) { [weak self] in
            guard let self, self.window != nil else { return }
            self.flame.update(color: color)
            let flash = CAKeyframeAnimation(keyPath: "opacity")
            flash.values = [0.85, 1.0, 0.85]
            flash.duration = 0.64
            self.glow.add(flash, forKey: "flash")
            UIView.animateKeyframes(withDuration: 0.48, delay: 0, options: []) {
                UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.29) {
                    self.flame.transform = CGAffineTransform(scaleX: tier.flareScale, y: tier.flareScale)
                }
                UIView.addKeyframe(withRelativeStartTime: 0.29, relativeDuration: 0.71) {
                    self.flame.transform = .identity
                }
            }
            let center = self.flame.center
            for index in 0..<tier.waveCount {
                self.addWave(center: center, color: color, delay: Double(index) * 0.17)
            }
            self.addSparks(center: center, color: color, count: tier.sparkCount)
            if tier == .red || tier == .purple {
                self.addOrbit(center: center, color: color, scale: 0.94, reverse: false)
            }
            if tier == .purple {
                self.addOrbit(center: center, color: UIColor(red: 0.48, green: 0.70, blue: 1, alpha: 1), scale: 1.24, reverse: true)
            }
        }
        self.dismiss(after: tier.hold)
    }

    private func addTrail(from start: CGPoint, to end: CGPoint, color: UIColor) {
        let control = CGPoint(x: end.x - self.flame.bounds.width * 0.65, y: start.y + (end.y - start.y) * 0.15)
        for index in 1...11 {
            let time = CGFloat(index) / 12
            let inverse = 1 - time
            let x = inverse * inverse * start.x + 2 * inverse * time * control.x + time * time * end.x
            let y = inverse * inverse * start.y + 2 * inverse * time * control.y + time * time * end.y
            let spark = self.makeSpark(at: CGPoint(x: x, y: y), size: 2 + time * 4, color: color, pointed: index.isMultiple(of: 3))
            UIView.animateKeyframes(withDuration: 0.31, delay: Double(time) * 0.68, options: [], animations: {
                UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.23) { spark.alpha = 0.94 }
                UIView.addKeyframe(withRelativeStartTime: 0.23, relativeDuration: 0.77) {
                    spark.alpha = 0
                    spark.transform = CGAffineTransform(translationX: -4, y: 6).scaledBy(x: 0.28, y: 0.28)
                }
            }, completion: { _ in spark.removeFromSuperview() })
        }
    }

    private func addWave(center: CGPoint, color: UIColor, delay: Double) {
        let radius = min(self.bounds.width * 0.48, self.flame.bounds.height * 1.27)
        let ring = UIView(frame: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        ring.layer.cornerRadius = radius
        ring.layer.borderColor = color.withAlphaComponent(0.72).cgColor
        ring.layer.borderWidth = 1
        ring.transform = CGAffineTransform(scaleX: 0.25, y: 0.25)
        ring.alpha = 0
        self.insertSubview(ring, belowSubview: self.flame)
        UIView.animateKeyframes(withDuration: 0.83, delay: delay, options: [], animations: {
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.13) { ring.alpha = 0.8 }
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 1) { ring.transform = .identity }
            UIView.addKeyframe(withRelativeStartTime: 0.13, relativeDuration: 0.87) { ring.alpha = 0 }
        }, completion: { _ in ring.removeFromSuperview() })
    }

    private func addOrbit(center: CGPoint, color: UIColor, scale: CGFloat, reverse: Bool) {
        let orbit = CAShapeLayer()
        let radius = min(self.bounds.width * 0.38, self.flame.bounds.height * 0.8) * scale
        orbit.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
        orbit.position = center
        orbit.strokeColor = color.withAlphaComponent(0.8).cgColor
        orbit.fillColor = UIColor.clear.cgColor
        orbit.lineWidth = reverse ? 1 : 2
        orbit.lineCap = .round
        orbit.path = UIBezierPath(arcCenter: CGPoint(x: radius, y: radius), radius: radius - 1, startAngle: 0, endAngle: .pi * 0.74, clockwise: true).cgPath
        orbit.opacity = 0
        self.layer.addSublayer(orbit)
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = reverse ? CGFloat.pi : -CGFloat.pi / 2
        spin.toValue = reverse ? -CGFloat.pi * 1.1 : CGFloat.pi * 1.4
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 0.92, 0.73, 0]
        fade.keyTimes = [0, 0.18, 0.68, 1]
        let duration = reverse ? 1.65 : 1.23
        spin.duration = duration
        fade.duration = duration
        let animation = CAAnimationGroup()
        animation.animations = [spin, fade]
        animation.duration = duration
        orbit.add(animation, forKey: "orbit")
    }

    private func addSparks(center: CGPoint, color: UIColor, count: Int) {
        let warm = UIColor(red: 1.0, green: 0.88, blue: 0.64, alpha: 1.0)
        let radius = min(self.bounds.width, self.bounds.height) * 0.49
        for index in 0..<count {
            let angle = CGFloat(index) * 2.399963
            let distance = radius * (0.32 + CGFloat((index * 17) % 35) / 50)
            let dx = cos(angle)
            let dy = sin(angle)
            let start = CGPoint(x: center.x + dx * 23, y: center.y + dy * 23)
            let spark = self.makeSpark(at: start, size: CGFloat(3 + (index * 7) % 6), color: index.isMultiple(of: 3) ? color : warm, pointed: index.isMultiple(of: 4))
            let duration = 0.64 + Double(index % 7) * 0.11
            let delay = Double(index % 9) * 0.022
            UIView.animateKeyframes(withDuration: duration, delay: delay, options: [], animations: {
                UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.16) { spark.alpha = 1 }
                UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.53) {
                    spark.center = CGPoint(x: start.x + dx * distance * 0.80, y: start.y + dy * distance * 0.67)
                }
                UIView.addKeyframe(withRelativeStartTime: 0.49, relativeDuration: 0.51) {
                    spark.alpha = 0
                    spark.center = CGPoint(x: start.x + dx * distance, y: start.y + dy * distance * 0.81 + 21)
                    spark.transform = CGAffineTransform(scaleX: 0.4, y: 0.4)
                }
            }, completion: { _ in spark.removeFromSuperview() })
        }
    }

    private func makeSpark(at point: CGPoint, size: CGFloat, color: UIColor, pointed: Bool) -> UIView {
        let spark = UIView(frame: CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size))
        spark.alpha = 0
        if pointed {
            let path = CGMutablePath()
            let middle = size / 2
            let inset = size * 0.14
            path.move(to: CGPoint(x: middle, y: 0))
            for vertex in [
                CGPoint(x: middle + inset, y: middle - inset), CGPoint(x: size, y: middle),
                CGPoint(x: middle + inset, y: middle + inset), CGPoint(x: middle, y: size),
                CGPoint(x: middle - inset, y: middle + inset), CGPoint(x: 0, y: middle),
                CGPoint(x: middle - inset, y: middle - inset)
            ] {
                path.addLine(to: vertex)
            }
            path.closeSubpath()
            let star = CAShapeLayer()
            star.path = path
            star.fillColor = color.cgColor
            spark.layer.addSublayer(star)
        } else {
            spark.backgroundColor = color
            spark.layer.cornerRadius = size / 2
        }
        self.insertSubview(spark, belowSubview: self.flame)
        return spark
    }

    private func dismiss(after delay: TimeInterval) {
        UIView.animate(withDuration: 0.59, delay: delay, options: [.curveEaseInOut], animations: {
            self.alpha = 0
        }, completion: { _ in
            let wasVisible = self.window != nil
            self.removeFromSuperview()
            if wasVisible {
                self.onFinish?()
            }
        })
    }
}
