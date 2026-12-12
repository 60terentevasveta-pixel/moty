import UIKit
import AVFoundation

final class GlassgramProfileMediaView: UIView {
    static let changed = Notification.Name("GlassgramProfileMediaChanged")

    private let image = UIImageView()
    private let shade = UIView()
    private let videoLayer = AVPlayerLayer()
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var identifier: String?
    private var fileName: String?
    private var shouldDisplay = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.clipsToBounds = true
        self.image.contentMode = .scaleAspectFill
        self.addSubview(self.image)
        self.videoLayer.videoGravity = .resizeAspectFill
        self.layer.addSublayer(self.videoLayer)
        self.shade.backgroundColor = UIColor.black.withAlphaComponent(0.25)
        self.addSubview(self.shade)
        NotificationCenter.default.addObserver(self, selector: #selector(self.refresh), name: Self.changed, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.image.frame = self.bounds
        self.shade.frame = self.bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.videoLayer.frame = self.bounds
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.updatePlayback()
    }

    func update(identifier: String?, visible: Bool) {
        if self.identifier != identifier {
            self.identifier = identifier
            self.refresh()
        }
        self.shouldDisplay = visible
        self.updatePlayback()
    }

    private func updatePlayback() {
        self.isHidden = !self.shouldDisplay || self.fileName == nil
        if self.isHidden || self.window == nil {
            self.player?.pause()
        } else {
            self.player?.play()
        }
    }

    @objc private func refresh() {
        let name = self.identifier.flatMap { UserDefaults.standard.string(forKey: $0) }
        guard name != self.fileName else { return }
        self.fileName = nil
        self.player?.pause()
        self.videoLayer.player = nil
        self.looper = nil
        self.player = nil
        self.image.image = nil
        if let name, let folder = try? Self.directory() {
            let url = folder.appendingPathComponent(name)
            if url.pathExtension == "jpg", let picture = UIImage(contentsOfFile: url.path) {
                self.image.image = picture
                self.fileName = name
            } else if url.pathExtension != "jpg", FileManager.default.fileExists(atPath: url.path) {
                let player = AVQueuePlayer()
                player.isMuted = true
                self.looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
                self.player = player
                self.videoLayer.player = player
                self.fileName = name
            }
        }
        self.updatePlayback()
    }

    static func directory() throws -> URL {
        let folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("GlassgramProfileMedia", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
