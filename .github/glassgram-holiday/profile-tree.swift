import UIKit
import AVFoundation
import AccountContext
import AnimatedStickerNode
import AudioFeatureExtraction
import EmojiTextAttachmentView
import PeerMessagesMediaPlaylist
import ProfileMusicAnalysis
import SwiftSignalKit
import TelegramCore
import TelegramAnimatedStickerNode
import TextFormat
import UniversalMediaPlayer

enum GlassgramProfileTree {
    static let enabledKey = "glassgram.profileTree.enabled"
    static let hideGiftButtonKey = "glassgram.profile.hideLocalGiftButton"
    static let changed = Notification.Name("GlassgramProfileTreeChanged")
    static var isEnabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    struct Palette {
        let inner: UIColor
        let outer: UIColor

        init?(status: PeerEmojiStatus?) {
            guard let status, case let .starGift(_, _, _, _, _, inner, outer, _, _) = status.content else { return nil }
            self.inner = Self.color(inner)
            self.outer = Self.color(outer)
        }

        private static func color(_ value: Int32) -> UIColor {
            let rgb = UInt32(bitPattern: value)
            return UIColor(red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
    }

    struct Ornament: Codable, Equatable {
        let id: String
        let name: String
        let file: TelegramMediaFile
        let slot: Int
        var color: Int32? = nil
    }

    static let branches: [CGPoint] = [
        CGPoint(x: 0.32, y: 0.42), CGPoint(x: 0.65, y: 0.42), CGPoint(x: 0.62, y: 0.69),
        CGPoint(x: 0.24, y: 0.69), CGPoint(x: 0.49, y: 0.24), CGPoint(x: 0.76, y: 0.58),
        CGPoint(x: 0.43, y: 0.78), CGPoint(x: 0.47, y: 0.55)
    ]

    static func key(_ peerId: EnginePeer.Id, context: AccountContext) -> String {
        "glassgram.profileTree." + GlassgramLocalStarGiftStore.collectionKey(peerId: peerId, accountId: context.account.peerId)
    }

    static func ornaments(key: String) -> [Ornament] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Ornament].self, from: data)) ?? []
    }

    static func isHidden(key: String) -> Bool {
        UserDefaults.standard.bool(forKey: key + ".hidden")
    }

    static func setHidden(_ hidden: Bool, key: String) {
        UserDefaults.standard.set(hidden, forKey: key + ".hidden")
    }

    static func animation(_ file: TelegramMediaFile, context: AccountContext, size: CGSize) -> InlineStickerItemLayer {
        let layer = InlineStickerItemLayer(
            context: context, userLocation: .other, attemptSynchronousLoad: true,
            emoji: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: file.fileId.id, file: file),
            file: file, cache: context.animationCache, renderer: context.animationRenderer,
            placeholderColor: .clear, pointSize: size
        )
        return layer
    }
}

final class GlassgramProfileTreeView: UIView {
    private let artwork = GlassgramTreeArtwork()
    private var ornaments: [GlassgramProfileTree.Ornament] = []
    private var layers: [InlineStickerItemLayer] = []
    private var music: GlassgramTreeMusic?
    private var musicPeerId: EnginePeer.Id?
    var musicPlaybackChanged: ((Bool) -> Void)?
    private(set) var isMusicPlaying = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.addSubview(self.artwork)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(_ ornaments: [GlassgramProfileTree.Ornament], context: AccountContext, animatedGiftId: String? = nil, from origin: CGPoint? = nil) {
        guard self.ornaments != ornaments else { return }
        let previousLayers = Dictionary(zip(self.ornaments.map(\.id), self.layers), uniquingKeysWith: { first, _ in first })
        let previousPosition = animatedGiftId.flatMap { previousLayers[$0]?.position }
        self.ornaments = ornaments
        let ids = Set(ornaments.map(\.id))
        for (id, layer) in previousLayers where !ids.contains(id) { layer.removeFromSuperlayer() }
        self.layers = ornaments.map { ornament in
            if let layer = previousLayers[ornament.id] { return layer }
            let layer = GlassgramProfileTree.animation(ornament.file, context: context, size: CGSize(width: 96.0, height: 96.0))
            self.layer.addSublayer(layer)
            layer.isVisibleForAnimations = self.window != nil
            return layer
        }
        self.setNeedsLayout()
        guard !UIAccessibility.isReduceMotionEnabled, let animatedGiftId,
              let index = ornaments.firstIndex(where: { $0.id == animatedGiftId }) else { return }
        self.layoutIfNeeded()
        let layer = self.layers[index]
        if let source = origin ?? previousPosition {
            let end = layer.position
            let path = CGMutablePath()
            path.move(to: source)
            path.addQuadCurve(to: end, control: CGPoint(x: (source.x + end.x) / 2.0, y: min(source.y, end.y) - 30.0))
            let flight = CAKeyframeAnimation(keyPath: "position")
            flight.path = path
            flight.duration = 0.34
            flight.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(flight, forKey: "treeGiftFlight")
        }
        let snap = CAKeyframeAnimation(keyPath: "transform.scale")
        snap.values = [0.65, 1.18, 0.94, 1.0]
        snap.keyTimes = [0, 0.60, 0.81, 1]
        snap.duration = 0.46
        layer.add(snap, forKey: "treeGiftSnap")
        self.sparkle(at: layer.position)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.layers.forEach { $0.isVisibleForAnimations = self.window != nil }
        self.music?.setVisible(self.window != nil && !self.isHidden)
    }

    func followMusic(peerId: EnginePeer.Id, context: AccountContext) {
        if self.musicPeerId != peerId {
            self.music?.setVisible(false)
            self.musicPeerId = peerId
            self.music = GlassgramTreeMusic(context: context, peerId: peerId) { [weak self] pulse in
                self?.updateMusicPulse(pulse)
            }
        }
        self.music?.setVisible(self.window != nil && !self.isHidden)
    }

    func updateMusicPulse(_ pulse: ProfileMusicPulse?) {
        let isPlaying = pulse != nil
        if self.isMusicPlaying != isPlaying {
            self.isMusicPlaying = isPlaying
            self.musicPlaybackChanged?(isPlaying)
        }
        self.artwork.setMusicPulse(pulse)
    }

    func setPalette(_ palette: GlassgramProfileTree.Palette?) {
        self.artwork.setPalette(palette)
    }

    override var isHidden: Bool {
        didSet {
            guard oldValue != self.isHidden else { return }
            self.music?.setVisible(self.window != nil && !self.isHidden)
            self.artwork.setVisible(!self.isHidden)
        }
    }

    private var treeBounds: CGRect {
        let side = min(self.bounds.width, self.bounds.height)
        return CGRect(x: self.bounds.midX - side / 2.0, y: self.bounds.midY - side / 2.0, width: side, height: side)
    }

    func sceneFrame(in view: UIView) -> CGRect {
        self.convert(self.treeBounds, to: view)
    }

    func closestBranch(to point: CGPoint, among slots: [Int]) -> Int? {
        let bounds = GlassgramTreeArtwork.artFrame(in: self.treeBounds)
        guard bounds.insetBy(dx: bounds.width * 0.13, dy: bounds.height * 0.12).contains(point) else { return nil }
        func distance(_ slot: Int) -> CGFloat {
            let branch = GlassgramProfileTree.branches[slot]
            return hypot(bounds.minX + branch.x * bounds.width - point.x, bounds.minY + branch.y * bounds.height - point.y)
        }
        return slots.min { distance($0) < distance($1) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.artwork.frame = self.treeBounds
        let bounds = GlassgramTreeArtwork.artFrame(in: self.treeBounds)
        let side = bounds.width * 0.20
        for (ornament, layer) in zip(self.ornaments, self.layers) {
            guard GlassgramProfileTree.branches.indices.contains(ornament.slot) else { continue }
            let branch = GlassgramProfileTree.branches[ornament.slot]
            layer.frame = CGRect(x: bounds.minX + branch.x * bounds.width - side / 2.0, y: bounds.minY + branch.y * bounds.height - side / 2.0, width: side, height: side)
        }
    }

    private func sparkle(at center: CGPoint) {
        let burst = CAEmitterLayer()
        burst.emitterPosition = center
        burst.emitterShape = .point
        let sparkle = CAEmitterCell()
        sparkle.contents = UIImage(systemName: "sparkle")?.withTintColor(.white, renderingMode: .alwaysOriginal).cgImage
        sparkle.birthRate = 112
        sparkle.lifetime = 0.38
        sparkle.velocity = 48
        sparkle.velocityRange = 24
        sparkle.emissionRange = 2 * .pi
        sparkle.scale = 0.42
        sparkle.scaleSpeed = -0.5
        sparkle.alphaSpeed = -2.6
        burst.emitterCells = [sparkle]
        self.layer.addSublayer(burst)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.075) { burst.birthRate = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { burst.removeFromSuperlayer() }
    }
}

private final class GlassgramTreeMusic: NSObject {
    private let context: AccountContext
    private let peerId: EnginePeer.Id
    private let render: (ProfileMusicPulse?) -> Void
    private let analysis = ProfileMusicLiveAnalysis(framesPerSecond: 44100.0 / Double(AudioFeatureExtractor.hop))
    private let playback = MetaDisposable()
    private let features = MetaDisposable()
    private var item: (SharedMediaPlaylistId, SharedMediaPlaylistItemId)?
    private var status: MediaPlayerStatus?
    private var clock: CADisplayLink?
    private var visible = false

    init(context: AccountContext, peerId: EnginePeer.Id, render: @escaping (ProfileMusicPulse?) -> Void) {
        self.context = context
        self.peerId = peerId
        self.render = render
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(self.refresh), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(self.suspend), name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(self.refresh), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    deinit {
        self.playback.dispose()
        self.features.dispose()
    }

    func setVisible(_ visible: Bool) {
        guard self.visible != visible else { return }
        self.visible = visible
        self.refresh()
    }

    @objc private func suspend() {
        self.playback.set(nil)
        self.stopTrack()
    }

    @objc private func refresh() {
        self.suspend()
        guard self.visible, UIApplication.shared.applicationState == .active, !UIAccessibility.isReduceMotionEnabled else { return }
        let player = self.context.sharedContext.mediaManager
        self.playback.set((player.globalMediaPlayerState |> deliverOnMainQueue).start(next: { [weak self] value in
            guard let self else { return }
            guard let (account, playback, type) = value, account.id == self.context.account.id, case .music = type,
                  case let .state(state) = playback, case .playing = state.status.status,
                  let location = state.playlistLocation as? PeerMessagesPlaylistLocation,
                  case let .savedMusic(savedMusicContext, _, _) = location, savedMusicContext.peerId == self.peerId else {
                self.stopTrack()
                return
            }
            self.status = state.status
            if let (playlistId, itemId) = self.item, playlistId.isEqual(to: state.playlistId), itemId.isEqual(to: state.item.id) {
                return
            }
            self.analysis.reset()
            self.item = (state.playlistId, state.item.id)
            self.render(ProfileMusicPulse())
            self.features.set((player.filteredMusicPlayerAudioFeatures(accountId: account.id, playlistId: state.playlistId, itemId: state.item.id)
            |> deliverOnMainQueue).start(next: { [weak self] frames in
                self?.analysis.append(frames)
            }))
            if self.clock == nil {
                let clock = CADisplayLink(target: self, selector: #selector(self.tick))
                clock.preferredFramesPerSecond = 30
                clock.add(to: .main, forMode: .common)
                self.clock = clock
            }
        }))
    }

    private func stopTrack() {
        guard self.item != nil else { return }
        self.status = nil
        self.item = nil
        self.clock?.invalidate()
        self.clock = nil
        self.features.set(nil)
        self.analysis.reset()
        self.render(nil)
    }

    @objc private func tick() {
        guard let status = self.status else { return }
        let position = status.timestamp + (CACurrentMediaTime() - status.generationTimestamp) * status.baseRate
            - AVAudioSession.sharedInstance().outputLatency
        self.render(self.analysis.sample(at: position) ?? ProfileMusicPulse())
    }
}

private final class GlassgramTreeArtwork: UIView {
    private static let image: UIImage? = {
        let chunks = [
            "__GLASSGRAM_TREE_ARTWORK__"
        ]
        return Data(base64Encoded: chunks.joined()).flatMap { UIImage(data: $0) }
    }()
    private static let bulbs: [(CGPoint, UIColor)] = [
        (CGPoint(x: 0.51, y: 0.074), .systemYellow),
        (CGPoint(x: 0.53, y: 0.27), .systemYellow),
        (CGPoint(x: 0.64, y: 0.29), .cyan),
        (CGPoint(x: 0.30, y: 0.41), .systemPink),
        (CGPoint(x: 0.35, y: 0.47), .systemGreen),
        (CGPoint(x: 0.32, y: 0.60), .systemYellow),
        (CGPoint(x: 0.56, y: 0.56), .systemYellow),
        (CGPoint(x: 0.79, y: 0.51), .systemPink),
        (CGPoint(x: 0.42, y: 0.75), .cyan),
        (CGPoint(x: 0.54, y: 0.81), .systemPink),
        (CGPoint(x: 0.71, y: 0.84), .systemGreen),
        (CGPoint(x: 0.89, y: 0.76), .systemYellow),
    ]
    private let imageView = UIImageView(image: GlassgramTreeArtwork.image)
    private let sticker = DefaultAnimatedStickerNodeImpl()
    private var hasStickerFrame = false
    private var isTreeVisible = true
    private var palette: GlassgramProfileTree.Palette?
    private let shadow = CALayer()
    private let ambient = CAGradientLayer()
    private let starFlare = CAShapeLayer()
    private var lights: [CAGradientLayer] = []
    private var isFollowingMusic = false

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.backgroundColor = .clear
        self.shadow.backgroundColor = UIColor.black.withAlphaComponent(0.27).cgColor
        self.layer.addSublayer(self.shadow)
        self.ambient.type = .radial
        self.ambient.startPoint = CGPoint(x: 0.48, y: 0.46)
        self.ambient.endPoint = CGPoint(x: 1.0, y: 0.94)
        self.setPalette(nil)
        self.layer.addSublayer(self.ambient)
        self.addSubview(self.imageView)
        if Bundle.main.url(forResource: "GlassgramProfileTree", withExtension: "tgs") != nil {
            self.sticker.isUserInteractionEnabled = false
            self.addSubview(self.sticker.view)
            self.sticker.started = { [weak self] in
                guard let self else { return }
                self.hasStickerFrame = true
                self.updateStickerVisibility()
            }
            self.sticker.setup(
                source: AnimatedStickerNodeLocalFileSource(name: "GlassgramProfileTree"),
                width: 512, height: 512, playbackMode: .loop, mode: .direct(cachePathPrefix: nil)
            )
        }
        for (_, color) in Self.bulbs {
            let light = CAGradientLayer()
            light.type = .radial
            light.startPoint = CGPoint(x: 0.5, y: 0.5)
            light.endPoint = CGPoint(x: 1.0, y: 1.0)
            light.colors = [UIColor.white.cgColor, color.withAlphaComponent(0.58).cgColor, color.withAlphaComponent(0).cgColor]
            light.locations = [0, 0.23, 0.71]
            self.layer.addSublayer(light)
            self.lights.append(light)
        }
        self.starFlare.fillColor = UIColor(red: 1.0, green: 0.98, blue: 0.82, alpha: 1.0).cgColor
        self.starFlare.shadowColor = UIColor.systemYellow.cgColor
        self.starFlare.shadowRadius = 11
        self.starFlare.shadowOpacity = 1
        self.starFlare.shadowOffset = .zero
        self.starFlare.opacity = 0
        self.layer.addSublayer(self.starFlare)
        NotificationCenter.default.addObserver(self, selector: #selector(self.updateMotionPreference), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    static func artFrame(in bounds: CGRect) -> CGRect {
        let height = bounds.height * 0.97
        let width = height * (341.0 / 443.0)
        return CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.updateStickerVisibility()
        self.updateTwinkle()
    }

    func setVisible(_ visible: Bool) {
        self.isTreeVisible = visible
        self.updateStickerVisibility()
        self.updateTwinkle()
    }

    @objc private func updateMotionPreference() {
        self.updateStickerVisibility()
        self.updateTwinkle()
    }

    private func updateStickerVisibility() {
        let animates = self.window != nil && self.isTreeVisible && !UIAccessibility.isReduceMotionEnabled
        if self.sticker.visibility != animates { self.sticker.visibility = animates }
        self.imageView.isHidden = self.hasStickerFrame && animates
        self.sticker.view.isHidden = !self.imageView.isHidden
    }

    func setPalette(_ palette: GlassgramProfileTree.Palette?) {
        if self.palette?.inner == palette?.inner && self.palette?.outer == palette?.outer && self.ambient.colors != nil { return }
        self.palette = palette
        let inner = palette?.inner ?? UIColor(red: 0.32, green: 0.39, blue: 1.0, alpha: 1)
        let outer = palette?.outer ?? UIColor(red: 0.40, green: 0.28, blue: 0.96, alpha: 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.ambient.colors = [inner.withAlphaComponent(0.90).cgColor, outer.withAlphaComponent(0.53).cgColor, outer.withAlphaComponent(0).cgColor]
        self.ambient.opacity = palette == nil ? 0 : 0.52
        CATransaction.commit()
    }

    func setMusicPulse(_ pulse: ProfileMusicPulse?) {
        if self.isFollowingMusic != (pulse != nil) {
            self.isFollowingMusic = pulse != nil
            self.updateTwinkle()
        }
        let beat = pulse.map { max(0.0, min(1.0, $0.beat * 1.42)) } ?? 0
        let bass = pulse.map { max(0.0, min(1.0, $0.bass)) } ?? 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.ambient.opacity = pulse == nil ? (self.palette == nil ? 0 : 0.52) : Float(min(1.0, 0.45 + 0.38 * bass + 0.52 * beat))
        self.starFlare.opacity = Float(max(0.0, (beat - 0.24) / 0.76))
        if pulse != nil {
            for (index, light) in self.lights.enumerated() {
                light.opacity = Float(min(1.0, index == 0 ? 0.16 + 1.2 * beat : 0.12 + 1.0 * beat + 0.27 * bass))
                let scale = 1.0 + CGFloat(beat) * (index == 0 ? 0.62 : 0.43)
                light.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            }
        }
        CATransaction.commit()
    }

    private func updateTwinkle() {
        for (index, light) in self.lights.enumerated() {
            light.removeAnimation(forKey: "twinkle")
            light.setAffineTransform(.identity)
            light.opacity = 0.20
            guard self.window != nil, self.isTreeVisible, !self.isFollowingMusic, !UIAccessibility.isReduceMotionEnabled else { continue }
            let twinkle = CABasicAnimation(keyPath: "opacity")
            twinkle.fromValue = 0.08
            twinkle.toValue = index == 0 ? 0.92 : 0.75
            twinkle.duration = 0.58 + Double(index % 4) * 0.19
            twinkle.beginTime = light.convertTime(CACurrentMediaTime(), from: nil) + Double(index) * 0.10
            twinkle.autoreverses = true
            twinkle.repeatCount = .infinity
            twinkle.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            light.add(twinkle, forKey: "twinkle")
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let art = Self.artFrame(in: self.bounds)
        self.imageView.frame = art
        let scale = art.height / 443.0
        let canvas = CGRect(x: art.minX - 84.0 * scale, y: art.minY - 30.0 * scale, width: 512.0 * scale, height: 512.0 * scale)
        self.sticker.frame = canvas
        self.sticker.updateLayout(size: canvas.size)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.ambient.frame = self.bounds.insetBy(dx: -self.bounds.width * 0.26, dy: -self.bounds.height * 0.16)
        let shadowHeight = art.height * 0.052
        self.shadow.frame = CGRect(x: art.midX - art.width * 0.33, y: art.maxY - shadowHeight * 0.66, width: art.width * 0.66, height: shadowHeight)
        self.shadow.cornerRadius = shadowHeight / 2
        for (index, light) in self.lights.enumerated() {
            let point = Self.bulbs[index].0
            let side = art.width * (index == 0 ? 0.48 : 0.28)
            light.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            light.position = CGPoint(x: art.minX + point.x * art.width, y: art.minY + point.y * art.height)
        }
        let star = self.lights[0].position
        let ray = art.width * 0.19
        let arm = ray * 0.16
        let flare = UIBezierPath()
        flare.move(to: CGPoint(x: star.x - ray, y: star.y))
        flare.addLine(to: CGPoint(x: star.x - arm, y: star.y - arm))
        flare.addLine(to: CGPoint(x: star.x, y: star.y - ray))
        flare.addLine(to: CGPoint(x: star.x + arm, y: star.y - arm))
        flare.addLine(to: CGPoint(x: star.x + ray, y: star.y))
        flare.addLine(to: CGPoint(x: star.x + arm, y: star.y + arm))
        flare.addLine(to: CGPoint(x: star.x, y: star.y + ray))
        flare.addLine(to: CGPoint(x: star.x - arm, y: star.y + arm))
        flare.close()
        self.starFlare.path = flare.cgPath
        CATransaction.commit()
    }
}

final class GlassgramProfileTreeEditor: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UICollectionViewDragDelegate, UIDropInteractionDelegate {
    private let context: AccountContext
    private let peerId: EnginePeer.Id
    private let giftsContext: ProfileGiftsContext
    private let palette: GlassgramProfileTree.Palette?
    private let storageKey: String
    private var ornaments: [GlassgramProfileTree.Ornament]
    private var choices: [GlassgramProfileTree.Ornament] = []
    private var disposable: Disposable?
    private let tree = GlassgramProfileTreeView(frame: .zero)
    private let collection = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
    private let wallpaper = CAGradientLayer()
    private let panel = UIView()
    private let handle = UIView()
    private let titleLabel = UILabel()
    private let giftsTitle = UILabel()
    private let hint = UILabel()
    private let closeButton = UIButton(type: .system)
    private let doneButton = UIButton(type: .system)
    var profileTreeTarget: (() -> GlassgramProfileTreeView?)?
    private var isRussian: Bool { self.context.sharedContext.currentPresentationData.with { $0.strings.baseLanguageCode.hasPrefix("ru") } }

    init(context: AccountContext, peerId: EnginePeer.Id, giftsContext: ProfileGiftsContext?, status: PeerEmojiStatus?) {
        self.context = context
        self.peerId = peerId
        self.giftsContext = giftsContext ?? ProfileGiftsContext(account: context.account, peerId: peerId)
        self.palette = GlassgramProfileTree.Palette(status: status)
        let key = GlassgramProfileTree.key(peerId, context: context)
        self.storageKey = key
        self.ornaments = GlassgramProfileTree.ornaments(key: key)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { self.disposable?.dispose() }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = UIColor(red: 0.64, green: 0.37, blue: 0.19, alpha: 1.0)
        if let palette = self.palette {
            self.view.backgroundColor = palette.outer
            self.wallpaper.colors = [palette.outer.cgColor, palette.inner.cgColor, palette.outer.cgColor]
        } else {
            self.wallpaper.colors = [
                UIColor(red: 0.75, green: 0.49, blue: 0.30, alpha: 1).cgColor,
                UIColor(red: 0.83, green: 0.55, blue: 0.32, alpha: 1).cgColor,
                UIColor(red: 0.63, green: 0.36, blue: 0.16, alpha: 1).cgColor,
            ]
        }
        self.wallpaper.locations = [0, 0.52, 1]
        self.wallpaper.startPoint = CGPoint(x: 0.35, y: 0)
        self.wallpaper.endPoint = CGPoint(x: 0.64, y: 1)
        self.view.layer.insertSublayer(self.wallpaper, at: 0)
        self.titleLabel.text = self.isRussian ? "Моя ёлка" : "My Tree"
        self.titleLabel.textAlignment = .center
        self.titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        self.titleLabel.textColor = .white
        self.closeButton.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        self.closeButton.accessibilityLabel = self.isRussian ? "Закрыть" : "Close"
        self.closeButton.tintColor = .white
        self.closeButton.backgroundColor = .white.withAlphaComponent(0.16)
        self.closeButton.layer.borderWidth = 0.5
        self.closeButton.layer.borderColor = UIColor.white.withAlphaComponent(0.30).cgColor
        self.closeButton.layer.cornerRadius = 22
        self.closeButton.addTarget(self, action: #selector(self.cancel), for: .touchUpInside)
        self.doneButton.setTitle(self.isRussian ? "Готово" : "Done", for: .normal)
        self.doneButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        self.doneButton.setTitleColor(.white, for: .normal)
        self.doneButton.backgroundColor = UIColor(red: 0.03, green: 0.53, blue: 0.99, alpha: 1)
        self.doneButton.layer.cornerRadius = 22
        self.doneButton.addTarget(self, action: #selector(self.save), for: .touchUpInside)
        self.tree.addInteraction(UIDropInteraction(delegate: self))
        self.tree.setPalette(self.palette)
        self.tree.update(self.ornaments, context: self.context)
        self.panel.backgroundColor = UIColor(white: 0.025, alpha: 1)
        self.panel.layer.cornerRadius = 27
        self.panel.layer.cornerCurve = .continuous
        self.panel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        self.panel.clipsToBounds = true
        self.handle.backgroundColor = UIColor(white: 1, alpha: 0.24)
        self.handle.layer.cornerRadius = 2
        self.giftsTitle.text = self.peerId == self.context.account.peerId ? (self.isRussian ? "Мои подарки" : "My Gifts") : (self.isRussian ? "Подарки" : "Gifts")
        self.giftsTitle.textAlignment = .center
        self.giftsTitle.font = .systemFont(ofSize: 17, weight: .semibold)
        self.giftsTitle.textColor = .white
        self.hint.textAlignment = .center
        self.hint.font = .systemFont(ofSize: 13)
        self.hint.textColor = UIColor(white: 1.0, alpha: 0.62)
        self.hint.numberOfLines = 0
        self.collection.backgroundColor = .clear
        self.collection.register(GlassgramTreeGiftCell.self, forCellWithReuseIdentifier: "gift")
        self.collection.dataSource = self
        self.collection.delegate = self
        self.collection.dragDelegate = self
        self.collection.dragInteractionEnabled = true
        for view in [self.tree, self.panel, self.titleLabel, self.closeButton, self.doneButton] { self.view.addSubview(view) }
        for view in [self.handle, self.giftsTitle, self.hint, self.collection] { self.panel.addSubview(view) }
        self.hint.text = self.isRussian ? "Загрузка подарков…" : "Loading gifts…"
        self.disposable = (self.giftsContext.state |> deliverOnMainQueue).start(next: { [weak self] state in
            self?.updateChoices(state.gifts)
        })
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = self.view.safeAreaInsets
        let width = self.view.bounds.width
        let height = self.view.bounds.height
        let top = safe.top + 6
        let left = safe.left + 14
        let right = width - safe.right - 14
        let panelTop = min(height * 0.68, height - safe.bottom - 155)
        self.wallpaper.frame = self.view.bounds
        self.closeButton.frame = CGRect(x: left, y: top, width: 44, height: 44)
        self.doneButton.frame = CGRect(x: right - 77, y: top, width: 77, height: 44)
        self.titleLabel.frame = CGRect(x: max(left + 54, width * 0.25), y: top, width: width * 0.50, height: 44)
        self.tree.frame = CGRect(x: safe.left, y: top + 50, width: width - safe.left - safe.right, height: max(1, panelTop - top - 56))
        self.panel.frame = CGRect(x: 0, y: panelTop, width: width, height: height - panelTop)
        self.handle.frame = CGRect(x: (width - 34) / 2, y: 7, width: 34, height: 4)
        self.giftsTitle.frame = CGRect(x: left, y: 16, width: right - left, height: 22)
        self.hint.frame = CGRect(x: left, y: 39, width: right - left, height: 21)
        let gridWidth = right - left + 8
        if self.collection.frame.width != gridWidth { self.collection.collectionViewLayout.invalidateLayout() }
        self.collection.frame = CGRect(x: left - 4, y: 67, width: gridWidth, height: max(1, height - panelTop - 67))
        self.collection.contentInset.bottom = safe.bottom
    }

    private func updateChoices(_ gifts: [ProfileGiftsContext.State.StarGift]) {
        let local = GlassgramLocalStarGiftStore.gifts(peerId: self.peerId, accountId: self.context.account.peerId).map { StarGift.generic($0) }
        let key = GlassgramLocalStarGiftStore.collectionKey(peerId: self.peerId, accountId: self.context.account.peerId)
        let localCollectibles = UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([StarGift.UniqueGift].self, from: $0) } ?? []
        func option(_ gift: StarGift, reference: StarGiftReference?) -> GlassgramProfileTree.Ornament? {
            switch gift {
            case let .generic(item):
                let id = reference.map { String(describing: $0) } ?? "regular-\(item.id)"
                return .init(id: id, name: item.title ?? "Подарок за \(item.price) ⭐", file: item.file, slot: 0)
            case let .unique(item):
                let backdrop = item.attributes.compactMap { attribute -> Int32? in
                    if case let .backdrop(_, _, inner, _, _, _, _) = attribute { return inner }
                    return nil
                }.first
                for attribute in item.attributes {
                    if case let .model(_, file, _, _) = attribute {
                        return .init(id: item.slug, name: item.title, file: file, slot: 0, color: backdrop)
                    }
                }
                return nil
            }
        }
        let available = gifts.filter { !$0.isRefunded }.compactMap { option($0.gift, reference: $0.reference) }
            + (local + localCollectibles.map { .unique($0) }).compactMap { option($0, reference: nil) }
            + self.ornaments
        var seen = Set<String>()
        self.choices = available.filter { seen.insert($0.id).inserted }
        self.refresh()
    }

    private func refresh(animatedGiftId: String? = nil, from origin: CGPoint? = nil) {
        if self.choices.isEmpty {
            self.hint.text = self.isRussian ? "Здесь пока нет подарков" : "No gifts yet"
        } else if self.ornaments.isEmpty {
            self.hint.text = self.isRussian ? "Перетащи подарок на ветку" : "Drag a gift onto a branch"
        } else {
            self.hint.text = self.isRussian ? "Или нажми на подарок, чтобы добавить" : "Or tap a gift to add it"
        }
        self.tree.update(self.ornaments, context: self.context, animatedGiftId: animatedGiftId, from: origin)
        self.collection.reloadData()
    }

    private func place(_ gift: GlassgramProfileTree.Ornament, at point: CGPoint?, comingFrom origin: CGPoint?) {
        let oldSlot = self.ornaments.first(where: { $0.id == gift.id })?.slot
        if point == nil, oldSlot != nil {
            self.ornaments.removeAll { $0.id == gift.id }
        } else {
            let occupied = Set(self.ornaments.filter { $0.id != gift.id }.map { $0.slot })
            let free = GlassgramProfileTree.branches.indices.filter { !occupied.contains($0) }
            let slot: Int?
            if let point { slot = self.tree.closestBranch(to: point, among: free) } else { slot = free.first }
            guard let slot else { return }
            self.ornaments.removeAll { $0.id == gift.id }
            self.ornaments.append(.init(id: gift.id, name: gift.name, file: gift.file, slot: slot, color: gift.color))
        }
        self.refresh(animatedGiftId: gift.id, from: origin)
    }

    @objc private func cancel() { self.dismiss(animated: true) }

    @objc private func save() {
        guard let data = try? JSONEncoder().encode(self.ornaments) else { return }
        self.doneButton.isEnabled = false
        self.closeButton.isEnabled = false
        UserDefaults.standard.set(data, forKey: self.storageKey)
        GlassgramProfileTree.setHidden(false, key: self.storageKey)
        NotificationCenter.default.post(name: GlassgramProfileTree.changed, object: nil)
        DispatchQueue.main.async { [weak self] in self?.finishSave() }
    }

    private func finishSave() {
        guard !UIAccessibility.isReduceMotionEnabled, !self.ornaments.isEmpty,
              let window = self.view.window, let target = self.profileTreeTarget?(), target.window === window,
              !target.isHidden, target.bounds.width > 0, self.tree.bounds.width > 0 else {
            self.dismiss(animated: true)
            return
        }
        let source = self.tree.sceneFrame(in: window)
        let movingTree = GlassgramProfileTreeView(frame: source)
        movingTree.isUserInteractionEnabled = false
        movingTree.setPalette(self.palette)
        movingTree.update(self.ornaments, context: self.context)
        window.addSubview(movingTree)
        let destination = target.sceneFrame(in: window)
        self.tree.alpha = 0
        target.alpha = 0
        self.dismiss(animated: true)
        UIView.animate(withDuration: 0.53, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0, options: [.allowUserInteraction], animations: {
            movingTree.center = CGPoint(x: destination.midX, y: destination.midY)
            let scale = destination.width / source.width
            movingTree.transform = CGAffineTransform(scaleX: scale, y: scale)
        }, completion: { [weak target] _ in
            target?.alpha = 1
            movingTree.removeFromSuperview()
        })
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { self.choices.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "gift", for: indexPath) as! GlassgramTreeGiftCell
        let gift = self.choices[indexPath.item]
        cell.configure(gift, context: self.context, selected: self.ornaments.contains { $0.id == gift.id })
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let width = max(1.0, floor((collectionView.bounds.width - 16.0) / 3.0))
        return CGSize(width: width, height: width)
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, minimumInteritemSpacingForSectionAt section: Int) -> CGFloat { 8 }
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, minimumLineSpacingForSectionAt section: Int) -> CGFloat { 8 }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let origin = collectionView.cellForItem(at: indexPath).map {
            $0.convert(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY), to: self.tree)
        }
        self.place(self.choices[indexPath.item], at: nil, comingFrom: origin)
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        if indexPath.item == self.choices.count - 1 { self.giftsContext.loadMore() }
    }

    func collectionView(_ collectionView: UICollectionView, itemsForBeginning session: UIDragSession, at indexPath: IndexPath) -> [UIDragItem] {
        let gift = self.choices[indexPath.item]
        let item = UIDragItem(itemProvider: NSItemProvider(object: gift.name as NSString))
        item.localObject = gift
        let contents = (collectionView.cellForItem(at: indexPath) as? GlassgramTreeGiftCell)?.giftContents
        let context = self.context
        item.previewProvider = {
            let bubble = GlassgramTreeDragBubble(gift: gift, context: context, contents: contents)
            let parameters = UIDragPreviewParameters()
            parameters.backgroundColor = .clear
            parameters.visiblePath = UIBezierPath(ovalIn: bubble.bounds.insetBy(dx: 2, dy: 2))
            return UIDragPreview(view: bubble, parameters: parameters)
        }
        return [item]
    }

    func collectionView(_ collectionView: UICollectionView, dragPreviewParametersForItemAt indexPath: IndexPath) -> UIDragPreviewParameters? {
        guard let cell = collectionView.cellForItem(at: indexPath) else { return nil }
        let preview = UIDragPreviewParameters()
        preview.backgroundColor = .clear
        let size = min(cell.bounds.width, cell.bounds.height) * 0.88
        preview.visiblePath = UIBezierPath(ovalIn: CGRect(x: cell.bounds.midX - size / 2, y: cell.bounds.midY - size / 2, width: size, height: size))
        return preview
    }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
        session.localDragSession != nil && session.items.contains { $0.localObject is GlassgramProfileTree.Ornament }
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        UIDropProposal(operation: .copy)
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        guard let gift = session.items.first?.localObject as? GlassgramProfileTree.Ornament else { return }
        let point = session.location(in: self.tree)
        self.place(gift, at: point, comingFrom: point)
    }
}

private final class GlassgramTreeDragBubble: UIView {
    init(gift: GlassgramProfileTree.Ornament, context: AccountContext, contents: Any?) {
        super.init(frame: CGRect(x: 0, y: 0, width: 94, height: 94))
        self.isOpaque = false
        self.backgroundColor = .clear
        let giftFrame = CGRect(x: 18, y: 18, width: 58, height: 58)
        if let contents {
            let image = CALayer()
            image.frame = giftFrame
            image.contentsGravity = .resizeAspect
            image.contents = contents
            self.layer.addSublayer(image)
        } else {
            let animation = GlassgramProfileTree.animation(gift.file, context: context, size: giftFrame.size)
            animation.frame = giftFrame
            animation.isVisibleForAnimations = true
            self.layer.addSublayer(animation)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let circle = UIBezierPath(ovalIn: self.bounds.insetBy(dx: 4, dy: 4))
        let blue = UIColor(red: 0.21, green: 0.56, blue: 0.89, alpha: 0.21)
        UIColor(red: 0.46, green: 0.70, blue: 1.0, alpha: 0.16).setFill()
        circle.fill()
        context.saveGState()
        circle.addClip()
        let colors = [UIColor.clear.cgColor, blue.cgColor, UIColor.white.withAlphaComponent(0.52).cgColor]
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.76, 1]) {
            context.drawRadialGradient(gradient, startCenter: CGPoint(x: 44, y: 40), startRadius: 8, endCenter: CGPoint(x: 47, y: 47), endRadius: 43, options: [.drawsAfterEndLocation])
        }
        context.restoreGState()
        UIColor.white.withAlphaComponent(0.42).setStroke()
        circle.lineWidth = 0.8
        circle.stroke()
        let highlight = UIBezierPath()
        highlight.move(to: CGPoint(x: 16, y: 32))
        highlight.addQuadCurve(to: CGPoint(x: 39, y: 12), controlPoint: CGPoint(x: 24, y: 17))
        UIColor.white.withAlphaComponent(0.82).setStroke()
        highlight.lineWidth = 2.2
        highlight.lineCapStyle = .round
        highlight.stroke()
        for (x, y, radius) in [(16.0, 58.0, 3.8), (28, 76, 2.4), (74, 26, 3.1), (76, 66, 4.1), (58, 81, 2.1)] {
            let x = CGFloat(x)
            let y = CGFloat(y)
            let r = CGFloat(radius)
            let glint = UIBezierPath()
            glint.move(to: CGPoint(x: x, y: y - r))
            glint.addQuadCurve(to: CGPoint(x: x + r, y: y), controlPoint: CGPoint(x: x, y: y))
            glint.addQuadCurve(to: CGPoint(x: x, y: y + r), controlPoint: CGPoint(x: x, y: y))
            glint.addQuadCurve(to: CGPoint(x: x - r, y: y), controlPoint: CGPoint(x: x, y: y))
            glint.addQuadCurve(to: CGPoint(x: x, y: y - r), controlPoint: CGPoint(x: x, y: y))
            glint.close()
            UIColor.white.withAlphaComponent(0.76).setFill()
            glint.fill()
        }
    }
}

private final class GlassgramTreeGiftCell: UICollectionViewCell {
    private var animation: InlineStickerItemLayer?
    private let backdrop = CAGradientLayer()
    private let shade = UIView()
    private let mark = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
    var giftContents: Any? { self.animation?.contents }

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.contentView.layer.cornerRadius = 15
        self.contentView.layer.cornerCurve = .continuous
        self.contentView.clipsToBounds = true
        self.backdrop.type = .radial
        self.backdrop.startPoint = CGPoint(x: 0.42, y: 0.35)
        self.backdrop.endPoint = CGPoint(x: 1, y: 1)
        self.contentView.layer.addSublayer(self.backdrop)
        self.shade.backgroundColor = UIColor.black.withAlphaComponent(0.54)
        self.contentView.addSubview(self.shade)
        self.contentView.addSubview(self.mark)
        self.mark.tintColor = UIColor(red: 0.04, green: 0.56, blue: 1, alpha: 1)
        self.mark.backgroundColor = .white
        self.mark.layer.cornerRadius = 9.5
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ gift: GlassgramProfileTree.Ornament, context: AccountContext, selected: Bool) {
        self.animation?.removeFromSuperlayer()
        let layer = GlassgramProfileTree.animation(gift.file, context: context, size: CGSize(width: 74, height: 74))
        self.contentView.layer.insertSublayer(layer, above: self.backdrop)
        layer.isVisibleForAnimations = self.window != nil
        self.animation = layer
        let color = UInt32(bitPattern: gift.color ?? 0x735542)
        let red = CGFloat((color >> 16) & 255) / 255.0
        let green = CGFloat((color >> 8) & 255) / 255.0
        let blue = CGFloat(color & 255) / 255.0
        self.backdrop.colors = [
            UIColor(red: min(1, red * 1.16), green: min(1, green * 1.16), blue: min(1, blue * 1.16), alpha: 1).cgColor,
            UIColor(red: red * 0.61, green: green * 0.61, blue: blue * 0.61, alpha: 1).cgColor,
        ]
        self.shade.isHidden = !selected
        self.contentView.layer.borderWidth = selected ? 1.5 : 0
        self.contentView.layer.borderColor = self.mark.tintColor.cgColor
        self.mark.isHidden = !selected
        self.accessibilityTraits = selected ? [.button, .selected] : .button
        self.accessibilityLabel = gift.name
        self.setNeedsLayout()
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.animation?.isVisibleForAnimations = self.window != nil
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        self.backdrop.frame = self.contentView.bounds
        self.shade.frame = self.contentView.bounds
        self.animation?.frame = self.contentView.bounds.insetBy(dx: 12, dy: 8)
        self.mark.frame = CGRect(x: self.contentView.bounds.maxX - 25, y: 6, width: 19, height: 19)
    }
}
