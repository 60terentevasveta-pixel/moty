import re
import shutil
import sys
from pathlib import Path


checkout, assets = map(Path, sys.argv[1:3])
components = checkout / "submodules/TelegramUI/Components/Chat"


def patch(source, replacements):
    content = source.read_text(encoding="utf-8")
    for before, after in replacements:
        pattern = re.escape(before).replace("\\\n\\\n", "\\n[ \\t]*\\n")
        matches = list(re.finditer(pattern, content))
        if len(matches) != 1:
            raise RuntimeError(f"{source}: expected exactly one occurrence of {before!r}")
        match = matches[0]
        content = content[:match.start()] + after + content[match.end():]
    source.write_text(content, encoding="utf-8", newline="\n")


decoration = checkout / "submodules/TelegramUniversalVideoContent/Sources/ChatBubbleInstantVideoDecoration.swift"
patch(decoration, [
    (
        "    private let inset: CGFloat\n",
        """    private let inset: CGFloat
    public var usesGlassgramVideoShape = false {
        didSet {
            if oldValue != self.usesGlassgramVideoShape, let layout = self.validLayout {
                self.updateLayout(size: layout.size, actualSize: layout.actualSize, transition: .immediate)
            }
        }
    }
""",
    ),
    (
        "        self.contentContainerNode.cornerRadius = (diameter - 3.0) / 2.0",
        """        self.contentContainerNode.cornerRadius = self.usesGlassgramVideoShape ? 0.0 : (diameter - 3.0) / 2.0
        self.backgroundNode?.isHidden = self.usesGlassgramVideoShape""",
    ),
])

interactive = components / "ChatMessageInteractiveInstantVideoNode/Sources"
shutil.copyfile(assets / "video-circle-appearance.swift", interactive / "GlassgramVideoCircleAppearance.swift")
patch(interactive / "ChatMessageInteractiveInstantVideoNode.swift", [
    (
        "    private var videoNode: UniversalVideoNode?\n",
        """    private var videoNode: UniversalVideoNode?
    private let glassgramVideoMask = CAShapeLayer()
    private weak var glassgramMaskedVideo: UniversalVideoNode?
    private var glassgramShapeAnimator: ConstantDisplayLinkAnimator?
    private var glassgramShapeAppearance: GlassgramVideoCircleAppearance = .circle
    private var glassgramShapeElapsed: Double = 0.0
    private var glassgramShapeTimestamp: Double?
""",
    ),
    (
        """            if self.trackingIsInHierarchy != oldValue {
                Queue.mainQueue().justDispatch {
                    self.videoNode?.canAttachContent = self.shouldAcquireVideoContext
                }""",
        """            if self.trackingIsInHierarchy != oldValue {
                Queue.mainQueue().justDispatch {
                    self.videoNode?.canAttachContent = self.shouldAcquireVideoContext
                    self.updateGlassgramVideoShape()
                }""",
    ),
    (
        "    override public func didLoad() {\n        super.didLoad()\n",
        """    override public func didLoad() {
        super.didLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(self.updateGlassgramVideoShape), name: GlassgramVideoCircleAppearance.changed, object: nil)
""",
    ),
    (
        "                self.videoNode?.canAttachContent = self.shouldAcquireVideoContext\n            }\n        }\n    }\n    \n    public var shouldOpen:",
        """                self.videoNode?.canAttachContent = self.shouldAcquireVideoContext
                self.updateGlassgramVideoShape()
            }
        }
    }

    public var shouldOpen:""",
    ),
    (
        "                    strongSelf.updateStatus(animator: animation.animator)\n",
        """                    strongSelf.updateStatus(animator: animation.animator)
                    strongSelf.updateGlassgramVideoShape()
""",
    ),
    (
        "    @objc private func tapLongTapOrDoubleTapGesture(_ recognizer: TapLongTapOrDoubleTapGestureRecognizer) {",
        """    @objc private func updateGlassgramVideoShape() {
        guard let item = self.item, let videoNode = self.videoNode,
              let decoration = videoNode.decoration as? ChatBubbleInstantVideoDecoration else {
            self.glassgramShapeAnimator?.isPaused = true
            self.glassgramShapeTimestamp = nil
            return
        }
        let appearance: GlassgramVideoCircleAppearance
        if item.message.containsSecretMedia || item.message.minAutoremoveOrClearTimeout == viewOnceTimeout {
            appearance = .circle
        } else {
            appearance = .current
        }
        if self.glassgramShapeAppearance != appearance {
            self.glassgramShapeAppearance = appearance
            self.glassgramShapeElapsed = 0.0
            self.glassgramShapeTimestamp = nil
        }
        let canAnimate = appearance == .animated && self.isPlaying && self.visibility && self.trackingIsInHierarchy && !UIAccessibility.isReduceMotionEnabled
        if canAnimate, self.glassgramShapeAnimator == nil {
            self.glassgramShapeAnimator = ConstantDisplayLinkAnimator(update: { [weak self] in
                self?.advanceGlassgramVideoShape()
            })
        }
        self.glassgramShapeAnimator?.isPaused = !canAnimate
        if !canAnimate {
            self.glassgramShapeTimestamp = nil
        }
        decoration.usesGlassgramVideoShape = appearance != .circle
        self.applyGlassgramVideoShape(to: videoNode)
    }

    private func advanceGlassgramVideoShape() {
        let now = CACurrentMediaTime()
        if let timestamp = self.glassgramShapeTimestamp {
            self.glassgramShapeElapsed += min(now - timestamp, 0.1)
        }
        self.glassgramShapeTimestamp = now
        if let videoNode = self.videoNode {
            self.applyGlassgramVideoShape(to: videoNode)
        }
    }

    private func applyGlassgramVideoShape(to videoNode: UniversalVideoNode) {
        guard self.glassgramShapeAppearance != .circle else {
            if videoNode.layer.mask === self.glassgramVideoMask {
                videoNode.layer.mask = nil
            }
            self.glassgramMaskedVideo = nil
            self.playbackStatusNode?.glassgramOutline = nil
            return
        }
        guard videoNode.bounds.width > 0.0, videoNode.bounds.height > 0.0 else { return }
        let outline = self.glassgramShapeAppearance.outline(elapsed: self.glassgramShapeElapsed)
        let size = videoNode.bounds.size
        let path = CGMutablePath()
        path.addLines(between: outline.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) })
        path.closeSubpath()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if videoNode.layer.mask !== self.glassgramVideoMask {
            if self.glassgramMaskedVideo?.layer.mask === self.glassgramVideoMask {
                self.glassgramMaskedVideo?.layer.mask = nil
            }
            videoNode.layer.mask = self.glassgramVideoMask
            self.glassgramMaskedVideo = videoNode
        }
        self.glassgramVideoMask.frame = videoNode.bounds
        self.glassgramVideoMask.path = path
        CATransaction.commit()
        self.playbackStatusNode?.glassgramOutline = outline
    }

    @objc private func tapLongTapOrDoubleTapGesture(_ recognizer: TapLongTapOrDoubleTapGestureRecognizer) {""",
    ),
    (
        "        }\n    }\n    \n    @objc private func updateGlassgramVideoShape() {",
        "        }\n        self.updateGlassgramVideoShape()\n    }\n\n    @objc private func updateGlassgramVideoShape() {",
    ),
])

radial = components / "InstantVideoRadialStatusNode/Sources/InstantVideoRadialStatusNode.swift"
patch(radial, [
    (
        "    let particles: [ContentParticle]\n",
        "    let particles: [ContentParticle]\n    let glassgramOutline: [CGPoint]?\n",
    ),
    (
        "sparks: Bool, particles: [ContentParticle]) {",
        "sparks: Bool, particles: [ContentParticle], glassgramOutline: [CGPoint]?) {",
    ),
    ("        self.particles = particles\n", "        self.particles = particles\n        self.glassgramOutline = glassgramOutline\n"),
    (
        "    public var seekTo: ((Double, Bool) -> Void)?\n",
        """    public var seekTo: ((Double, Bool) -> Void)?

    public var glassgramOutline: [CGPoint]? {
        didSet {
            if self.glassgramOutline != oldValue {
                self.setNeedsDisplay()
            }
        }
    }

    private static func glassgramTrack(_ outline: [CGPoint], in bounds: CGRect) -> [CGPoint] {
        let start = outline.count * 13 / 32
        let end = outline.count * 19 / 32
        return outline[start...end].reversed().map { point in
            return CGPoint(x: bounds.minX + point.x * bounds.width, y: bounds.minY + min(0.98, point.y + 0.035) * bounds.height)
        }
    }

    private func glassgramSeekFraction(at point: CGPoint, nearTrackOnly: Bool) -> Double? {
        guard let outline = self.glassgramOutline else { return nil }
        let track = Self.glassgramTrack(outline, in: self.bounds)
        guard let startX = track.first?.x, let endX = track.last?.x, endX > startX else { return nil }
        if nearTrackOnly && !track.contains(where: { hypot($0.x - point.x, $0.y - point.y) < 24.0 }) {
            return nil
        }
        return Double(min(1.0, max(0.0, (point.x - startX) / (endX - startX))))
    }
""",
    ),
    (
        "            let distanceFromCenter = sqrt(pow(location.x - center.x, 2.0) + pow(location.y - center.y, 2.0))",
        """            if self.glassgramOutline != nil {
                return self.glassgramSeekFraction(at: location, nearTrackOnly: true) != nil
            }
            let distanceFromCenter = sqrt(pow(location.x - center.x, 2.0) + pow(location.y - center.y, 2.0))""",
    ),
    (
        "        let fraction = max(0.0, min(1.0, Double(angle / (2.0 * CGFloat.pi))))\n        self.seekTo?",
        "        let fraction = self.glassgramSeekFraction(at: location, nearTrackOnly: false) ?? max(0.0, min(1.0, Double(angle / (2.0 * CGFloat.pi))))\n        self.seekTo?",
    ),
    (
        "        let fraction = max(0.0, min(1.0, Double(angle / (2.0 * CGFloat.pi))))\n\n        switch gestureRecognizer.state",
        "        let fraction = self.glassgramSeekFraction(at: location, nearTrackOnly: false) ?? max(0.0, min(1.0, Double(angle / (2.0 * CGFloat.pi))))\n\n        switch gestureRecognizer.state",
    ),
    (
        "sparks: self.sparks, particles: self.particles)",
        "sparks: self.sparks, particles: self.particles, glassgramOutline: self.glassgramOutline)",
    ),
    (
        "            context.addEllipse(in: bounds)\n            context.clip()",
        """            context.saveGState()
            if let outline = parameters.glassgramOutline {
                context.addLines(between: outline.map { CGPoint(x: bounds.minX + $0.x * bounds.width, y: bounds.minY + $0.y * bounds.height) })
                context.closePath()
            } else {
                context.addEllipse(in: bounds)
            }
            context.clip()""",
    ),
    (
        "                    context.fillEllipse(in: bounds)\n                } else {",
        """                    if parameters.glassgramOutline == nil {
                        context.fillEllipse(in: bounds)
                    } else {
                        context.fill(bounds)
                    }
                } else {""",
    ),
    (
        "                if parameters.blinkProgress > 0.0 {",
        "                if parameters.glassgramOutline == nil && parameters.blinkProgress > 0.0 {",
    ),
    (
        "                if parameters.hasSeek {\n                    var progress = parameters.dimProgress",
        "                if parameters.glassgramOutline == nil && parameters.hasSeek {\n                    var progress = parameters.dimProgress",
    ),
    (
        "            context.setStrokeColor(parameters.color.cgColor)\n            let path = UIBezierPath(arcCenter:",
        """            if let outline = parameters.glassgramOutline {
                context.restoreGState()
                let track = self.glassgramTrack(outline, in: bounds)
                guard let start = track.first, let end = track.last, end.x > start.x else { return }
                context.setBlendMode(.normal)
                context.setLineCap(.round)
                context.setLineWidth(4.0)
                context.setStrokeColor(parameters.color.withAlphaComponent(0.28).cgColor)
                context.addLines(between: track)
                context.strokePath()
                if progress > 0.0 {
                    let progressX = start.x + (end.x - start.x) * progress
                    context.setStrokeColor(UIColor.white.cgColor)
                    context.move(to: start)
                    var previous = start
                    for point in track.dropFirst() {
                        if point.x > progressX {
                            let fraction = (progressX - previous.x) / (point.x - previous.x)
                            context.addLine(to: CGPoint(x: progressX, y: previous.y + (point.y - previous.y) * fraction))
                            break
                        }
                        context.addLine(to: point)
                        previous = point
                    }
                    context.strokePath()
                }
                return
            }

            context.setStrokeColor(parameters.color.cgColor)
            let path = UIBezierPath(arcCenter:""",
    ),
    (
        "                context.fillEllipse(in: CGRect(origin: CGPoint(x: c.x + particle.position.x - size / 2.0, y: c.y + particle.position.y - size / 2.0), size: CGSize(width: size, height: size)))\n            }\n        }",
        "                context.fillEllipse(in: CGRect(origin: CGPoint(x: c.x + particle.position.x - size / 2.0, y: c.y + particle.position.y - size / 2.0), size: CGSize(width: size, height: size)))\n            }\n            context.restoreGState()\n        }",
    ),
])
