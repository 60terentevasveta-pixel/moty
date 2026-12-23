import sys
from pathlib import Path


sources = Path(sys.argv[1]) / "submodules/TelegramUI/Components/Gifts/GiftCraftScreen/Sources"


def patch(name, replacements):
    source = sources / name
    text = source.read_text(encoding="utf-8")
    for before, after in replacements:
        if text.count(before) != 1:
            raise RuntimeError(f"{source}: expected exactly one occurrence of {before!r}")
        text = text.replace(before, after, 1)
    source.write_text(text, encoding="utf-8", newline="\n")


patch("CubeAnimationView.swift", [
    (
        "    var isSuccess = false\n",
        """    var isSuccess = false
    var holdsFinish = false
    private var isFinishPending = false
    private var holdSpinTimer: Timer?
    private var holdSpinDirection = SIMD2<Float>.zero

    deinit {
        self.holdSpinTimer?.invalidate()
    }

    func releaseFinish() {
        guard self.holdsFinish else { return }
        self.holdsFinish = false
        self.holdSpinTimer?.invalidate()
        self.holdSpinTimer = nil
        if self.isFinishPending {
            self.isFinishPending = false
            self.startFinishingAnimation()
        }
    }
""",
    ),
    (
        """            if willFinish {
                self.startFinishingAnimation()
            }
            self.startSpinLoopIfNeeded()""",
        """            if willFinish {
                if self.holdsFinish {
                    self.holdSpinDirection = direction
                    self.isFinishPending = true
                    self.startHoldSpin()
                } else {
                    self.startFinishingAnimation()
                }
            }
            self.startSpinLoopIfNeeded()""",
    ),
    (
        """    private func resetCube() {
        self.displayLink?.invalidate()""",
        """    private func resetCube() {
        self.holdSpinTimer?.invalidate()
        self.holdSpinTimer = nil
        self.holdsFinish = false
        self.isFinishPending = false
        self.displayLink?.invalidate()""",
    ),
    (
        "    private func startFinishingAnimation() {",
        """    private func startHoldSpin() {
        self.holdSpinTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, self.isFinishPending else { return }
            self.applyImpulse(direction: self.holdSpinDirection, emphasized: false, replace: false)
            self.startSpinLoopIfNeeded()
        }
        self.holdSpinTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func startFinishingAnimation() {""",
    ),
])

patch("CraftTableComponent.swift", [
    (
        "        private var didSetupFinishAnimation = false",
        "        private var didSetupFinishAnimation = false\n        private var didStartCraftSequence = false\n        private var craftSequenceRevision = 0",
    ),
    (
        """            if let previousComponent, previousComponent.isCrafting != component.isCrafting {
                var indices: [Int] = []
                for index in component.gifts.keys.sorted() {
                    indices.append(Int(index))
                }
\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20
                Queue.mainQueue().after(0.55) {
                    HapticFeedback().impact(.light)
                }
\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20
                self.anvilPlayOnce.invoke(Void())
                Queue.mainQueue().after(0.75, {
                    self.animationView.startStickerSequence(indices: indices)
\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20\x20
                    switch component.result {
                    case let .gift(gift):
                        if case let .unique(uniqueGift) = gift.gift {
                            self.setupSuccessAnimation(uniqueGift)
                        }
                    case .fail:
                        self.setupFailureAnimation()
                    default:
                        break
                    }
                })
            }""",
        """            if !component.isCrafting {
                if previousComponent?.isCrafting == true {
                    self.craftSequenceRevision += 1
                    self.didStartCraftSequence = false
                    self.didSetupFinishAnimation = false
                    self.animationView.resetAll()
                }
            } else if previousComponent?.isCrafting != true {
                let indices = component.gifts.keys.sorted().map(Int.init)
                self.craftSequenceRevision += 1
                let revision = self.craftSequenceRevision
                self.animationView.holdsFinish = component.result == nil
                Queue.mainQueue().after(0.55) { [weak self] in
                    guard let self, self.craftSequenceRevision == revision, self.component?.isCrafting == true else { return }
                    HapticFeedback().impact(.light)
                }
                self.anvilPlayOnce.invoke(Void())
                Queue.mainQueue().after(0.75) { [weak self] in
                    guard let self, self.craftSequenceRevision == revision, self.component?.isCrafting == true, !self.didStartCraftSequence else { return }
                    self.animationView.startStickerSequence(indices: indices)
                    self.didStartCraftSequence = true
                    self.applyCraftResult()
                }
            } else if self.didStartCraftSequence, previousComponent?.result == nil {
                self.applyCraftResult()
            }""",
    ),
    (
        "        func setupSuccessAnimation(",
        """        private func applyCraftResult() {
            guard let result = self.component?.result else { return }
            switch result {
            case let .gift(gift):
                if case let .unique(uniqueGift) = gift.gift {
                    self.setupSuccessAnimation(uniqueGift)
                }
            case .fail:
                self.setupFailureAnimation()
            }
            self.animationView.releaseFinish()
        }

        func setupSuccessAnimation(""",
    ),
])

patch("GiftCraftScreen.swift", [
    (
        """                                    state.inProgress = true
                                    state.updated(transition: .spring(duration: 0.3))""",
        """                                    guard !state.inProgress else { return }
                                    state.inProgress = true
                                    state.isCrafting = true
                                    state.result = nil
                                    state.updated(transition: .spring(duration: 0.3))""",
    ),
    (
        """                                        if craftContext.isLocal {
                                            state.inProgress = false
                                            state.updated(transition: .immediate)""",
        """                                        if craftContext.isLocal {
                                            state.inProgress = false
                                            state.isCrafting = false
                                            state.updated(transition: .immediate)""",
    ),
])
