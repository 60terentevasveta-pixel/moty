import UIKit

public enum GlassgramVideoCircleAppearance: String, CaseIterable {
    case circle
    case heart
    case hexagon
    case square
    case animated

    public static let changed = Notification.Name("GlassgramVideoCircleAppearanceChanged")
    private static let key = "glassgram.videoCircle.appearance"

    public static var current: Self {
        return UserDefaults.standard.string(forKey: self.key).flatMap(Self.init(rawValue:)) ?? .circle
    }

    public var title: String {
        switch self {
        case .circle: return "Круг"
        case .heart: return "Сердце"
        case .hexagon: return "Шестиугольник"
        case .square: return "Скруглённый квадрат"
        case .animated: return "Смена формы"
        }
    }

    public func select() {
        guard Self.current != self else { return }
        UserDefaults.standard.set(self.rawValue, forKey: Self.key)
        NotificationCenter.default.post(name: Self.changed, object: nil)
    }

    public static func presentPicker(from presenter: UIViewController) {
        let picker = UIAlertController(title: "Форма видеокружка", message: "Выбрано: \(self.current.title)", preferredStyle: .alert)
        for appearance in Self.allCases {
            picker.addAction(UIAlertAction(title: appearance.title, style: .default, handler: { _ in
                appearance.select()
            }))
        }
        picker.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        presenter.present(picker, animated: true)
    }

    private static let sampleCount = 64
    private static let circlePoints = Self.polar { _ in 0.5 }
    private static let squarePoints = Self.polar { angle in
        let x = cos(angle)
        let y = sin(angle)
        return 0.46 / sqrt(sqrt(x * x * x * x + y * y * y * y))
    }
    private static let hexagonPoints: [CGPoint] = {
        let sector = CGFloat.pi / 3.0
        let points = Self.polar { angle in
            let offset = (angle + .pi * 2.5).truncatingRemainder(dividingBy: sector) - sector * 0.5
            return 0.49 * cos(sector * 0.5) / cos(offset)
        }
        return points.indices.map { index in
            let previous = points[(index + points.count - 2) % points.count]
            let next = points[(index + 2) % points.count]
            return Self.mix(Self.mix(previous, next, fraction: 0.5), points[index], fraction: 0.5)
        }
    }()
    private static let heartPoints: [CGPoint] = {
        let segments: [[CGPoint]] = [
            [CGPoint(x: 0.50, y: 0.22), CGPoint(x: 0.36, y: 0.04), CGPoint(x: 0.05, y: 0.10), CGPoint(x: 0.06, y: 0.37)],
            [CGPoint(x: 0.06, y: 0.37), CGPoint(x: 0.06, y: 0.61), CGPoint(x: 0.26, y: 0.80), CGPoint(x: 0.50, y: 0.95)]
        ]
        let leftEdge = segments.flatMap { segment in
            (0..<32).map { index -> CGPoint in
                let t = CGFloat(index) / 32.0
                let ab = Self.mix(segment[0], segment[1], fraction: t)
                let bc = Self.mix(segment[1], segment[2], fraction: t)
                let cd = Self.mix(segment[2], segment[3], fraction: t)
                return Self.mix(Self.mix(ab, bc, fraction: t), Self.mix(bc, cd, fraction: t), fraction: t)
            }
        }
        let contour = leftEdge + [CGPoint(x: 0.50, y: 0.95)] + leftEdge.dropFirst().reversed().map { CGPoint(x: 1.0 - $0.x, y: $0.y) }
        func cross(_ a: CGPoint, _ b: CGPoint) -> CGFloat { a.x * b.y - a.y * b.x }
        return Self.polar { angle in
            let ray = CGPoint(x: cos(angle), y: sin(angle))
            var nearest = CGFloat.greatestFiniteMagnitude
            for index in contour.indices {
                let start = contour[index]
                let end = contour[(index + 1) % contour.count]
                let edge = CGPoint(x: end.x - start.x, y: end.y - start.y)
                let fromCenter = CGPoint(x: start.x - 0.5, y: start.y - 0.5)
                let divisor = cross(ray, edge)
                guard abs(divisor) > 0.000001 else { continue }
                let side = cross(fromCenter, ray) / divisor
                let distance = cross(fromCenter, edge) / divisor
                if side >= -0.000001 && side <= 1.000001 && distance > 0.0 {
                    nearest = min(nearest, distance)
                }
            }
            return nearest == .greatestFiniteMagnitude ? 0.48 : nearest
        }
    }()

    private static func polar(_ radius: (CGFloat) -> CGFloat) -> [CGPoint] {
        return (0..<Self.sampleCount).map { index in
            let angle = CGFloat(index) / CGFloat(Self.sampleCount) * .pi * 2.0 - .pi / 2.0
            let r = radius(angle)
            return CGPoint(x: 0.5 + cos(angle) * r, y: 0.5 + sin(angle) * r)
        }
    }

    private static func mix(_ a: CGPoint, _ b: CGPoint, fraction: CGFloat) -> CGPoint {
        return CGPoint(x: a.x + (b.x - a.x) * fraction, y: a.y + (b.y - a.y) * fraction)
    }

    public func outline(elapsed: Double = 0.0) -> [CGPoint] {
        switch self {
        case .circle: return Self.circlePoints
        case .heart: return Self.heartPoints
        case .hexagon: return Self.hexagonPoints
        case .square: return Self.squarePoints
        case .animated:
            let shapes = [Self.heartPoints, Self.hexagonPoints, Self.squarePoints, Self.circlePoints]
            let step = (elapsed / 1.35).truncatingRemainder(dividingBy: Double(shapes.count))
            let index = Int(step)
            let transition = CGFloat(min(1.0, max(0.0, (step - Double(index) - 0.48) / 0.52)))
            let blend = transition * transition * (3.0 - 2.0 * transition)
            return zip(shapes[index], shapes[(index + 1) % shapes.count]).map { pair in
                Self.mix(pair.0, pair.1, fraction: blend)
            }
        }
    }

    public static func path(for outline: [CGPoint], in bounds: CGRect) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: outline.map { CGPoint(x: bounds.minX + $0.x * bounds.width, y: bounds.minY + $0.y * bounds.height) })
        path.closeSubpath()
        return path
    }
}
