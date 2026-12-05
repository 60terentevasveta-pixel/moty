import UIKit

public final class GlassgramCraftCubeView: UIView {
    private let cube = CubeAnimationView()

    public init(gifts: [UIView]) {
        super.init(frame: .zero)
        self.addSubview(self.cube)
        self.cube.isSuccess = true
        self.cube.setFaces((0..<6).map { _ in
            let face = UIView()
            face.backgroundColor = UIColor(red: 0.19, green: 0.33, blue: 0.53, alpha: 1)
            face.layer.cornerRadius = 13
            face.layer.borderWidth = 2
            face.layer.borderColor = UIColor(red: 0.42, green: 0.74, blue: 0.92, alpha: 1).cgColor
            return face
        })
        self.cube.setStickers(gifts)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func layoutSubviews() {
        super.layoutSubviews()
        self.cube.frame = self.bounds
    }

    public func play(completion: @escaping () -> Void) {
        self.layoutIfNeeded()
        self.cube.layoutIfNeeded()
        guard !UIAccessibility.isReduceMotionEnabled else { completion(); return }
        var finished = false
        let finish = {
            guard !finished else { return }
            finished = true
            completion()
        }
        self.cube.onFinishApproach = { _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: finish)
        }
        self.cube.startStickerSequence()
        DispatchQueue.main.asyncAfter(deadline: .now() + 7, execute: finish)
    }
}
