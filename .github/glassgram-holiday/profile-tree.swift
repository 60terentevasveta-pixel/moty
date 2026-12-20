import UIKit
import AVFoundation
import AccountContext
import AudioFeatureExtraction
import EmojiTextAttachmentView
import PeerMessagesMediaPlaylist
import ProfileMusicAnalysis
import SwiftSignalKit
import TelegramCore
import TextFormat
import UniversalMediaPlayer

enum GlassgramProfileTree {
    static let enabledKey = "glassgram.profileTree.enabled"
    static let hideGiftButtonKey = "glassgram.profile.hideLocalGiftButton"
    static let changed = Notification.Name("GlassgramProfileTreeChanged")
    static var isEnabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    struct Ornament: Codable, Equatable {
        let id: String
        let name: String
        let file: TelegramMediaFile
        let slot: Int
    }

    static let branches: [CGPoint] = [
        CGPoint(x: 0.49, y: 0.32), CGPoint(x: 0.37, y: 0.45), CGPoint(x: 0.61, y: 0.45),
        CGPoint(x: 0.28, y: 0.63), CGPoint(x: 0.50, y: 0.60), CGPoint(x: 0.71, y: 0.63),
        CGPoint(x: 0.38, y: 0.76), CGPoint(x: 0.61, y: 0.76)
    ]

    static func key(_ peerId: EnginePeer.Id, context: AccountContext) -> String {
        "glassgram.profileTree." + GlassgramLocalStarGiftStore.collectionKey(peerId: peerId, accountId: context.account.peerId)
    }

    static func ornaments(key: String) -> [Ornament] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Ornament].self, from: data)) ?? []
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
            let layer = GlassgramProfileTree.animation(ornament.file, context: context, size: CGSize(width: 62.0, height: 62.0))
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
                self?.artwork.setMusicPulse(pulse)
            }
        }
        self.music?.setVisible(self.window != nil && !self.isHidden)
    }

    override var isHidden: Bool {
        didSet { self.music?.setVisible(self.window != nil && !self.isHidden) }
    }

    private var treeBounds: CGRect {
        let side = min(self.bounds.width, self.bounds.height)
        return CGRect(x: self.bounds.midX - side / 2.0, y: self.bounds.midY - side / 2.0, width: side, height: side)
    }

    func sceneFrame(in view: UIView) -> CGRect {
        self.convert(self.treeBounds, to: view)
    }

    func closestBranch(to point: CGPoint, among slots: [Int]) -> Int? {
        let bounds = self.treeBounds
        guard bounds.insetBy(dx: bounds.width * 0.13, dy: bounds.height * 0.12).contains(point) else { return nil }
        func distance(_ slot: Int) -> CGFloat {
            let branch = GlassgramProfileTree.branches[slot]
            return hypot(bounds.minX + branch.x * bounds.width - point.x, bounds.minY + branch.y * bounds.height - point.y)
        }
        return slots.min { distance($0) < distance($1) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bounds = self.treeBounds
        self.artwork.frame = bounds
        let side = bounds.width * 0.18
        for (ornament, layer) in zip(self.ornaments, self.layers) {
            guard GlassgramProfileTree.branches.indices.contains(ornament.slot) else { continue }
            let branch = GlassgramProfileTree.branches[ornament.slot]
            layer.frame = CGRect(x: bounds.minX + branch.x * bounds.width - side / 2.0, y: bounds.minY + branch.y * bounds.height - side / 2.0, width: side, height: side)
        }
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
    private static let bulbs = [CGPoint(x: 39, y: 43), CGPoint(x: 48, y: 45), CGPoint(x: 58, y: 41), CGPoint(x: 65, y: 53), CGPoint(x: 55, y: 58), CGPoint(x: 42, y: 60), CGPoint(x: 30, y: 59), CGPoint(x: 25, y: 71), CGPoint(x: 40, y: 75), CGPoint(x: 58, y: 75), CGPoint(x: 74, y: 72)]
    private static let colors: [UIColor] = [.systemYellow, .systemPink, .systemTeal]
    private var lights: [CALayer] = []
    private var isFollowingMusic = false
    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        self.backgroundColor = .clear
        self.contentMode = .redraw
        self.isUserInteractionEnabled = false
        for index in 0...Self.bulbs.count {
            let light = CALayer()
            let color = index == 0 ? UIColor.systemYellow : Self.colors[(index - 1) % Self.colors.count]
            light.backgroundColor = color.withAlphaComponent(0.55).cgColor
            light.shadowColor = color.cgColor
            light.shadowOpacity = 1.0
            light.shadowOffset = .zero
            self.layer.addSublayer(light)
            self.lights.append(light)
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.updateTwinkle()
    }

    func setMusicPulse(_ pulse: ProfileMusicPulse?) {
        if self.isFollowingMusic != (pulse != nil) {
            self.isFollowingMusic = pulse != nil
            self.updateTwinkle()
        }
        guard let pulse else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, light) in self.lights.enumerated() {
            let beat = max(0.0, min(1.0, pulse.beat))
            let bass = max(0.0, min(1.0, pulse.bass))
            light.opacity = Float(index == 0 ? 0.22 + 0.74 * beat : 0.18 + 0.62 * beat + 0.16 * bass)
        }
        CATransaction.commit()
    }

    private func updateTwinkle() {
        for (index, light) in self.lights.enumerated() {
            light.removeAnimation(forKey: "twinkle")
            light.opacity = 0.35
            guard self.window != nil, !self.isFollowingMusic, !UIAccessibility.isReduceMotionEnabled else { continue }
            let twinkle = CABasicAnimation(keyPath: "opacity")
            twinkle.fromValue = 0.18
            twinkle.toValue = index == 0 ? 0.91 : 0.78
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
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, light) in self.lights.enumerated() {
            let point = index == 0 ? CGPoint(x: 50, y: 17) : Self.bulbs[index - 1]
            let side = self.bounds.width * (index == 0 ? 0.10 : 0.026)
            light.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            light.position = CGPoint(x: point.x * self.bounds.width / 100, y: point.y * self.bounds.height / 100)
            light.cornerRadius = side / 2
            light.shadowRadius = side
        }
        CATransaction.commit()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), self.bounds.width > 0 else { return }
        context.scaleBy(x: self.bounds.width / 100.0, y: self.bounds.height / 100.0)
        UIColor.black.withAlphaComponent(0.18).setFill()
        UIBezierPath(ovalIn: CGRect(x: 24, y: 87, width: 52, height: 7)).fill()
        UIColor(red: 0.46, green: 0.24, blue: 0.15, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: 45, y: 76, width: 10, height: 15), cornerRadius: 3).fill()
        for (index, tier) in [(CGFloat(42), CGFloat(35)), (35, 29), (29, 23), (22, 16)].enumerated() {
            let path = UIBezierPath()
            let (top, halfWidth) = tier
            path.move(to: CGPoint(x: 50, y: top))
            path.addQuadCurve(to: CGPoint(x: 50 - halfWidth, y: top + 34), controlPoint: CGPoint(x: 30, y: top + 24))
            path.addQuadCurve(to: CGPoint(x: 50, y: top + 40), controlPoint: CGPoint(x: 30, y: top + 43))
            path.addQuadCurve(to: CGPoint(x: 50 + halfWidth, y: top + 34), controlPoint: CGPoint(x: 70, y: top + 43))
            path.addQuadCurve(to: CGPoint(x: 50, y: top), controlPoint: CGPoint(x: 70, y: top + 25))
            path.close()
            UIColor(red: 0.04, green: 0.34 + CGFloat(index) * 0.065, blue: 0.28 + CGFloat(index) * 0.035, alpha: 1).setFill()
            path.fill()
            UIColor(red: 0.05, green: 0.29, blue: 0.22, alpha: 1).setStroke()
            path.lineWidth = 0.7
            path.stroke()
        }
        let garland = UIBezierPath()
        garland.move(to: Self.bulbs[0])
        for (start, end) in zip(Self.bulbs, Self.bulbs.dropFirst()) {
            garland.addQuadCurve(to: end, controlPoint: CGPoint(x: (start.x + end.x) / 2.0, y: (start.y + end.y) / 2.0 + 1.8))
        }
        UIColor(red: 0.88, green: 0.78, blue: 0.43, alpha: 0.62).setStroke()
        garland.lineWidth = 0.55
        garland.stroke()
        for (index, point) in Self.bulbs.enumerated() {
            let color = Self.colors[index % Self.colors.count]
            context.setShadow(offset: .zero, blur: 3, color: color.cgColor)
            color.setFill()
            UIBezierPath(ovalIn: CGRect(x: point.x - 1, y: point.y - 1, width: 2, height: 2)).fill()
        }
        context.setShadow(offset: .zero, blur: 5, color: UIColor.systemYellow.cgColor)
        UIColor.systemYellow.setFill()
        let star = UIBezierPath()
        for i in 0..<10 {
            let angle = CGFloat(i) * .pi / 5.0 - .pi / 2.0
            let radius: CGFloat = i.isMultiple(of: 2) ? 9.0 : 4.0
            let point = CGPoint(x: 50 + cos(angle) * radius, y: 17 + sin(angle) * radius)
            if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
        }
        star.close()
        star.fill()
    }
}

final class GlassgramProfileTreeEditor: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UICollectionViewDragDelegate, UIDropInteractionDelegate {
    private let context: AccountContext
    private let peerId: EnginePeer.Id
    private let giftsContext: ProfileGiftsContext
    private let storageKey: String
    private var ornaments: [GlassgramProfileTree.Ornament]
    private var choices: [GlassgramProfileTree.Ornament] = []
    private var disposable: Disposable?
    private let tree = GlassgramProfileTreeView(frame: .zero)
    private let collection = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
    private let hint = UILabel()
    var profileTreeTarget: (() -> GlassgramProfileTreeView?)?

    init(context: AccountContext, peerId: EnginePeer.Id, giftsContext: ProfileGiftsContext?) {
        self.context = context
        self.peerId = peerId
        self.giftsContext = giftsContext ?? ProfileGiftsContext(account: context.account, peerId: peerId)
        let key = GlassgramProfileTree.key(peerId, context: context)
        self.storageKey = key
        self.ornaments = GlassgramProfileTree.ornaments(key: key)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { self.disposable?.dispose() }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Ёлка профиля"
        self.view.backgroundColor = .systemGroupedBackground
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(self.cancel))
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.save))
        self.tree.backgroundColor = .secondarySystemGroupedBackground
        self.tree.layer.cornerRadius = 24
        self.tree.addInteraction(UIDropInteraction(delegate: self))
        self.tree.update(self.ornaments, context: self.context)
        self.hint.textAlignment = .center
        self.hint.font = .preferredFont(forTextStyle: .footnote)
        self.hint.textColor = .secondaryLabel
        self.hint.numberOfLines = 0
        self.collection.backgroundColor = .clear
        self.collection.register(GlassgramTreeGiftCell.self, forCellWithReuseIdentifier: "gift")
        self.collection.dataSource = self
        self.collection.delegate = self
        self.collection.dragDelegate = self
        self.collection.dragInteractionEnabled = true
        let stack = UIStackView(arrangedSubviews: [self.tree, self.hint, self.collection])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(stack)
        let safe = self.view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: safe.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
            self.tree.heightAnchor.constraint(equalTo: safe.heightAnchor, multiplier: 0.48)
        ])
        self.hint.text = "Загружаю подарки…"
        self.disposable = (self.giftsContext.state |> deliverOnMainQueue).start(next: { [weak self] state in
            self?.updateChoices(state.gifts)
        })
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
                for attribute in item.attributes {
                    if case let .model(_, file, _, _) = attribute {
                        return .init(id: item.slug, name: item.title, file: file, slot: 0)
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
        self.hint.text = self.choices.isEmpty ? "В этом профиле пока нет доступных подарков" : "Перетащи подарок на ветку или нажми на него · \(self.ornaments.count)/\(GlassgramProfileTree.branches.count)"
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
            self.ornaments.append(.init(id: gift.id, name: gift.name, file: gift.file, slot: slot))
        }
        self.refresh(animatedGiftId: gift.id, from: origin)
    }

    @objc private func cancel() { self.dismiss(animated: true) }

    @objc private func save() {
        guard let data = try? JSONEncoder().encode(self.ornaments) else { return }
        UserDefaults.standard.set(data, forKey: self.storageKey)
        NotificationCenter.default.post(name: GlassgramProfileTree.changed, object: nil)
        guard !UIAccessibility.isReduceMotionEnabled, !self.ornaments.isEmpty,
              let window = self.view.window, let target = self.profileTreeTarget?(), target.window === window,
              !target.isHidden, target.bounds.width > 0 else {
            self.dismiss(animated: true)
            return
        }
        self.navigationItem.rightBarButtonItem?.isEnabled = false
        let source = self.tree.sceneFrame(in: window)
        let movingTree = GlassgramProfileTreeView(frame: source)
        movingTree.isUserInteractionEnabled = false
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
        let width = max(1.0, floor((collectionView.bounds.width - 22.0) / 3.0))
        return CGSize(width: width, height: min(112.0, width))
    }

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
        return [item]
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

private final class GlassgramTreeGiftCell: UICollectionViewCell {
    private var animation: InlineStickerItemLayer?
    private let mark = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.contentView.layer.cornerRadius = 15
        self.contentView.backgroundColor = .secondarySystemGroupedBackground
        self.contentView.addSubview(self.mark)
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ gift: GlassgramProfileTree.Ornament, context: AccountContext, selected: Bool) {
        self.animation?.removeFromSuperlayer()
        let layer = GlassgramProfileTree.animation(gift.file, context: context, size: CGSize(width: 74, height: 74))
        self.contentView.layer.insertSublayer(layer, at: 0)
        layer.isVisibleForAnimations = self.window != nil
        self.animation = layer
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
        self.animation?.frame = self.contentView.bounds.insetBy(dx: 12, dy: 8)
        self.mark.frame = CGRect(x: self.contentView.bounds.maxX - 25, y: 6, width: 19, height: 19)
    }
}
