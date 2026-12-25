import re
import shutil
import sys
from pathlib import Path

checkout, assets = map(Path, sys.argv[1:3])
stars_sources = checkout / "submodules/TelegramUI/Components/Stars/StarsTransactionsScreen/Sources"
(stars_sources / "GlassgramDemoStarsController.swift").write_text(
    (assets / "stars-demo.swift").read_text(encoding="utf-8"),
    encoding="utf-8", newline="\n"
)
(checkout / "submodules/TelegramUI/Components/Gifts/GiftViewScreen/Sources/GlassgramGiftDuelController.swift").write_text(
    (assets / "gift-duel.swift").read_text(encoding="utf-8"),
    encoding="utf-8", newline="\n"
)
source = checkout / "submodules/TelegramUI/Components/Chat/ChatMessageGiftBubbleContentNode/Sources/ChatMessageGiftBubbleContentNode.swift"
text = source.read_text(encoding="utf-8")
def replace(before, after):
    global text
    if text.count(before) != 1:
        raise RuntimeError(f"{source}: expected exactly one occurrence of {before!r}")
    text = text.replace(before, after, 1)

gift_bubble = source
source = stars_sources / "StarsBalanceComponent.swift"
text = source.read_text(encoding="utf-8")
replace("    let count: StarsAmount\n", "    let count: StarsAmount\n    let glassgramVisualBalance: Bool\n")
replace("        count: StarsAmount,\n", "        count: StarsAmount,\n        glassgramVisualBalance: Bool = false,\n")
replace("        self.count = count\n", "        self.count = count\n        self.glassgramVisualBalance = glassgramVisualBalance\n")
replace("        if lhs.count != rhs.count {", "        if lhs.count != rhs.count || lhs.glassgramVisualBalance != rhs.glassgramVisualBalance {")
replace("                    subtitleText = component.strings.Stars_Intro_YourBalance", '                    subtitleText = component.glassgramVisualBalance ? "Визуальный баланс" : component.strings.Stars_Intro_YourBalance')
source.write_text(text, encoding="utf-8", newline="\n")

source = stars_sources / "StarsTransactionsScreen.swift"
text = source.read_text(encoding="utf-8")
replace("        private var previousBalance: StarsAmount?\n", """        private var previousBalance: StarsAmount?
        private var glassgramObservesWallet = false

        @objc private func glassgramWalletChanged() {
            self.state?.updated(transition: .immediate)
        }
""")
replace(
    "            self.subscriptionsStateDisposable?.dispose()",
    """            self.subscriptionsStateDisposable?.dispose()
            NotificationCenter.default.removeObserver(self, name: GlassgramDemoStarsController.changed, object: nil)"""
)
replace(
    "            var balanceUpdated = false",
    """            let accountId = component.context.account.peerId.toInt64()
            let demoBalance = component.starsContext.ton ? nil : GlassgramDemoStarsController.displayedBalance(accountId: accountId)
            let displayBalance = demoBalance.map { StarsAmount(value: $0, nanos: 0) } ?? self.starsState?.balance ?? .zero
            if !self.glassgramObservesWallet, !component.starsContext.ton {
                self.glassgramObservesWallet = true
                NotificationCenter.default.addObserver(self, selector: #selector(self.glassgramWalletChanged), name: GlassgramDemoStarsController.changed, object: nil)
            }
            var balanceUpdated = false"""
)
replace("string: environment.strings.Stars_Intro_Balance,", 'string: demoBalance == nil ? environment.strings.Stars_Intro_Balance : "Визуальный баланс",')
replace("formatStarsAmountText(self.starsState?.balance ?? StarsAmount.zero, dateTimeFormat: environment.dateTimeFormat)", "formatStarsAmountText(displayBalance, dateTimeFormat: environment.dateTimeFormat)")
replace("count: self.starsState?.balance ?? StarsAmount.zero,", "count: displayBalance,\n                            glassgramVisualBalance: demoBalance != nil,")
replace("actionAvailable: (!premiumConfiguration.areStarsDisabled", "actionAvailable: demoBalance != nil || (!premiumConfiguration.areStarsDisabled")
replace(
    "                                if component.starsContext.ton {\n                                    component.withdraw()",
    """                                if demoBalance != nil {
                                    guard let controller = self.controller?() else { return }
                                    let screen = GlassgramDemoStarsController(accountId: accountId, startWithPurchase: true)
                                    let navigation = UINavigationController(rootViewController: screen)
                                    controller.present(navigation, animated: true)
                                } else if component.starsContext.ton {
                                    component.withdraw()"""
)
replace("secondaryActionTitle: withdrawAvailable &&", "secondaryActionTitle: demoBalance == nil && withdrawAvailable &&")
replace("additionalAction: (premiumConfiguration.starsGiftsPurchaseAvailable", "additionalAction: (demoBalance == nil && premiumConfiguration.starsGiftsPurchaseAvailable")
source.write_text(text, encoding="utf-8", newline="\n")

source = gift_bubble
text = source.read_text(encoding="utf-8")

replace(
    "public class ChatMessageGiftBubbleContentNode: ChatMessageBubbleContentNode {\n",
    """public class ChatMessageGiftBubbleContentNode: ChatMessageBubbleContentNode {
    private static let glassgramHolidayModels: [Int64: String] = [
        5170145012310081615: "GlassgramHoliday1",
        5170233102089322756: "GlassgramHoliday2",
        5170250947678437525: "GlassgramHoliday3",
        5168103777563050263: "GlassgramHoliday4",
        5170144170496491616: "GlassgramHoliday5",
        5170314324215857265: "GlassgramHoliday6",
        5170564780938756245: "GlassgramHoliday7",
        5168043875654172773: "GlassgramHoliday8",
        5170690322832818290: "GlassgramHoliday9",
        5170521118301225164: "GlassgramHoliday10",
        6028601630662853006: "GlassgramHoliday11"
    ]
"""
)
replace(
    "                var animationFile: TelegramMediaFile?\n",
    "                var animationFile: TelegramMediaFile?\n                var glassgramHolidayModel: String? = nil\n                var glassgramCustomSticker: GlassgramGiftAppearance.Sticker? = nil\n                var glassgramLocalGift = false\n"
)
replace(
    "                        case let .giftPremium(_, _, daysValue, _, _, giftText, giftEntities):\n",
    """                        case let .giftPremium(_, _, daysValue, _, _, giftText, giftEntities):
                            glassgramLocalGift = item.message.id.namespace == Namespaces.Message.Local
"""
)
replace(
    """                                let isChannelGift = item.message.id.peerId.namespace == Namespaces.Peer.CloudChannel || channelPeerId != nil
                                if isSelfGift {
""",
    """                                let isChannelGift = item.message.id.peerId.namespace == Namespaces.Peer.CloudChannel || channelPeerId != nil
                                let accountId = item.context.account.peerId
                                let isReceivedFromAnotherUser = !isSelfGift || (toPeerId == accountId && senderPeerId != nil && senderPeerId != accountId)
                                let holidayModel = ChatMessageGiftBubbleContentNode.glassgramHolidayModels[gift.id]
                                glassgramLocalGift = item.message.id.namespace == Namespaces.Message.Local && holidayModel != nil
                                if holidayModel != nil && (glassgramLocalGift || (incoming && !isChannelGift && !item.presentationData.isPreview && !isRefunded && isReceivedFromAnotherUser)) {
                                    switch GlassgramGiftAppearance.style(giftId: gift.id, accountId: accountId.toInt64()) {
                                    case .original: break
                                    case .winter: glassgramHolidayModel = holidayModel
                                    case let .sticker(sticker): glassgramCustomSticker = sticker
                                    }
                                }
                                if isSelfGift {
"""
)
replace(
    "                            if let displayedAnimationFile {\n",
    """                            if let glassgramCustomSticker {
                                animationSourceId = "glassgram-sticker:\\(glassgramCustomSticker.id)"
                            } else if let glassgramHolidayModel {
                                animationSourceId = glassgramHolidayModel
                            } else if let displayedAnimationFile {
"""
)
replace(
    "                                if let file = displayedAnimationFile {\n",
    """                                if let sticker = glassgramCustomSticker {
                                    if sticker.mimeType == "image/webp" {
                                        strongSelf.glassgramStaticGiftNode.image = UIImage(data: sticker.data)
                                    } else {
                                        let isVideo = sticker.mimeType == "video/webm"
                                        let file = GlassgramLocalStarGiftStore.heartMedia(
                                            account: item.context.account, data: sticker.data,
                                            name: isVideo ? "gift.webm" : "gift.tgs",
                                            ext: isVideo ? "webm" : "tgs", id: sticker.id
                                        )
                                        strongSelf.animationNode.setup(
                                            source: AnimatedStickerResourceSource(account: item.context.account, resource: file.resource, isVideo: isVideo),
                                            width: 384, height: 384, playbackMode: .once, mode: .direct(cachePathPrefix: nil)
                                        )
                                    }
                                } else if let glassgramHolidayModel {
                                    strongSelf.animationNode.setup(
                                        source: AnimatedStickerNodeLocalFileSource(name: glassgramHolidayModel),
                                        width: 384,
                                        height: 384,
                                        playbackMode: .once,
                                        mode: .direct(cachePathPrefix: nil)
                                    )
                                } else if let file = displayedAnimationFile {
"""
)
replace(
    "    private let animationNode: AnimatedStickerNode\n",
    "    private let animationNode: AnimatedStickerNode\n    private let glassgramStaticGiftNode = ASImageNode()\n    private var glassgramLocalGift = false\n"
)
replace(
    "        self.addSubnode(self.animationNode)",
    """        self.addSubnode(self.animationNode)
        self.glassgramStaticGiftNode.contentMode = .scaleAspectFit
        self.glassgramStaticGiftNode.isUserInteractionEnabled = false
        self.glassgramStaticGiftNode.isHidden = true
        self.addSubnode(self.glassgramStaticGiftNode)"""
)
replace(
    """                            strongSelf.animationNode.isHidden = isStoryEntity || animationSourceId == nil
                            strongSelf.placeholderNode.isHidden = animationSourceId == nil""",
    """                            let hasStaticGift = glassgramCustomSticker?.mimeType == "image/webp" && !isStoryEntity
                            strongSelf.animationNode.isHidden = isStoryEntity || animationSourceId == nil || hasStaticGift
                            strongSelf.placeholderNode.isHidden = animationSourceId == nil || hasStaticGift
                            strongSelf.glassgramStaticGiftNode.isHidden = !hasStaticGift
                            strongSelf.glassgramStaticGiftNode.frame = animationFrame
                            if !hasStaticGift { strongSelf.glassgramStaticGiftNode.image = nil }"""
)
replace(
    "                            strongSelf.isStarGift = isStarGift\n",
    "                            strongSelf.isStarGift = isStarGift\n                            strongSelf.glassgramLocalGift = glassgramLocalGift\n"
)
replace(
    "    @objc private func buttonPressed() {\n",
    """    @objc private func buttonPressed() {
        if self.glassgramLocalGift {
            self.glassgramOpenLocalGiftDetails()
            return
        }
"""
)
replace(
    "    override public func tapActionAtPoint(_ point: CGPoint, gesture: TapLongTapOrDoubleTapGesture, isEstimating: Bool) -> ChatMessageBubbleContentTapAction {\n",
    """    override public func tapActionAtPoint(_ point: CGPoint, gesture: TapLongTapOrDoubleTapGesture, isEstimating: Bool) -> ChatMessageBubbleContentTapAction {
        if self.glassgramLocalGift && gesture == .tap {
            if !self.buttonNode.isHidden && self.buttonNode.frame.contains(point) {
                return ChatMessageBubbleContentTapAction(content: .ignore)
            }
            return ChatMessageBubbleContentTapAction(content: .custom({ [weak self] in
                self?.glassgramOpenLocalGiftDetails()
            }))
        }
"""
)
replace(
    "    private func expandPressed() {\n",
    """    private func glassgramOpenLocalGiftDetails() {
        guard let item = self.item else { return }
        let controller = textAlertController(
            context: item.context,
            title: item.presentationData.strings.Notification_StarGift_View,
            text: "Этот подарок виден только на этом устройстве.",
            actions: [TextAlertAction(type: .defaultAction, title: item.presentationData.strings.Common_OK, action: {})]
        )
        item.controllerInteraction.presentController(controller, nil)
    }

    private func expandPressed() {
"""
)
replace("import AnimatedStickerNode\n", "import AnimatedStickerNode\nimport ConfettiEffect\n")
replace(
    "            } else if item.message.flags.contains(.Incoming) {\n",
    """            } else if self.glassgramLocalGift && item.message.flags.contains(.Incoming) {
                alreadySeen = self.internalPlayedOnce || item.controllerInteraction.seenOneTimeAnimatedMedia.contains(item.message.id)
            } else if item.message.flags.contains(.Incoming) {
"""
)
replace(
    """                Queue.mainQueue().after(self.isStarGift ? 0.1 : 1.0) {
                    item.controllerInteraction.animateDiceSuccess(false, true)
                }
""",
    """                let useSnow = self.isStarGift && item.message.effectivelyIncoming(item.context.account.peerId)
                Queue.mainQueue().after(self.isStarGift ? 0.1 : 1.0) {
                    let snowEnabled = UserDefaults.standard.object(forKey: "glassgram.gift.receiptSnow") as? Bool ?? true
                    if useSnow && snowEnabled {
                        guard !UIAccessibility.isReduceMotionEnabled,
                              let view = item.controllerInteraction.chatControllerNode()?.view,
                              view.window != nil, view.bounds.width >= 1.0, view.bounds.height >= 1.0 else {
                            return
                        }
                        let effect = ConfettiView(frame: view.bounds, snow: true)
                        effect.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                        view.addSubview(effect)
                    } else {
                        item.controllerInteraction.animateDiceSuccess(false, true)
                    }
                }
"""
)
replace("import TelegramPresentationData\n", "import TelegramPresentationData\nimport PresentationDataUtils\n")
build = source.parent.parent / "BUILD"
build_text = build.read_text(encoding="utf-8")
dependency = '        "//submodules/TelegramPresentationData",\n'
assert build_text.count(dependency) == 1
build.write_text(
    build_text.replace(
        dependency,
        dependency + '        "//submodules/PresentationDataUtils",\n        "//submodules/ConfettiEffect",\n',
        1
    ),
    encoding="utf-8", newline="\n"
)
gift_ids = re.findall(r'(\d+): "GlassgramHoliday(\d+)"', text)
assert len(gift_ids) == 11 and [int(index) for _, index in gift_ids] == list(range(1, 12))
source.write_text(text, encoding="utf-8", newline="\n")
source = checkout / "submodules/ConfettiEffect/Sources/ConfettiView.swift"
text = source.read_text(encoding="utf-8")
replace(
    "    public init(frame: CGRect, customImage: UIImage? = nil) {\n",
    "    public init(frame: CGRect, customImage: UIImage? = nil, snow: Bool = false) {\n"
)
replace(
    "        if let customImage {\n",
    """        if snow {
            let flakeSize = CGSize(width: 14.0, height: 14.0)
            if let image = generateImage(flakeSize, opaque: false, rotatedContext: { size, context in
                context.clear(CGRect(origin: .zero, size: size))
                let center = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
                let path = CGMutablePath()
                for arm in 0 ..< 6 {
                    let angle = CGFloat(arm) * CGFloat.pi / 3.0
                    func point(_ distance: CGFloat, _ side: CGFloat = 0.0) -> CGPoint {
                        return CGPoint(
                            x: center.x + cos(angle) * distance - sin(angle) * side,
                            y: center.y + sin(angle) * distance + cos(angle) * side
                        )
                    }
                    path.move(to: center)
                    path.addLine(to: point(5.5))
                    path.move(to: point(4.5, -1.6))
                    path.addLine(to: point(3.0))
                    path.addLine(to: point(4.5, 1.6))
                }
                context.setLineCap(.round)
                context.setLineJoin(.round)
                context.addPath(path)
                context.setStrokeColor(UIColor(rgb: 0x81b7da).cgColor)
                context.setLineWidth(2.0)
                context.strokePath()
                context.addPath(path)
                context.setStrokeColor(UIColor.white.cgColor)
                context.setLineWidth(1.0)
                context.strokePath()
            })?.cgImage {
                images.append((image, flakeSize))
            }
            for color in [UIColor.white, UIColor(rgb: 0xcbebff), UIColor(rgb: 0xa2cde9)] {
                if let image = generateFilledCircleImage(diameter: 4.0, color: color)?.cgImage {
                    images.append((image, CGSize(width: 4.0, height: 4.0)))
                }
            }
        } else if let customImage {
"""
)
replace(
    "        let imageCount = images.count\n",
    "        let imageCount = images.count\n        guard imageCount > 0 else { return }\n"
)
source.write_text(text, encoding="utf-8", newline="\n")

resources = checkout / "Telegram/Telegram-iOS/Resources"
resources.mkdir(parents=True, exist_ok=True)
for index in range(1, 12):
    name = f"GlassgramHoliday{index}.tgs"
    shutil.copyfile(assets / name, resources / name)

for asset in [*assets.glob("GlassgramHeart*"), *assets.glob("GlassgramBear*.tgs"), *assets.glob("GlassgramDuckSticker*.tgs"), assets / "GlassgramDressedUp.tgs", assets / "GlassgramCandleDurov.tgs", assets / "GlassgramRedo.tgs", assets / "GlassgramDurovPepes.tgs", assets / "GlassgramPepePattern.tgs", assets / "GlassgramEye.tgs", assets / "GlassgramGrinch.tgs", assets / "GlassgramChristmasBox.tgs", assets / "GlassgramShampoLove.tgs", assets / "GlassgramBocal.tgs", assets / "GlassgramSantaHat.tgs", assets / "GlassgramRedoFlight.tgs", assets / "GlassgramWinterBear.tgs"]:
    shutil.copyfile(asset, resources / asset.name)

for name in ("GlassgramRocketMandarinBear.tgs", "GlassgramRocketGingerbreadBear.tgs", "GlassgramCosmicCream.tgs", "GlassgramIceCreamSundae.tgs", "GlassgramSundaeCraft.tgs", "GlassgramAngelBear.tgs"):
    shutil.copyfile(assets / name, resources / name)

gift_options = checkout / "submodules/TelegramUI/Components/Gifts/GiftOptionsScreen"
shutil.copyfile(assets / "rocket-gift-appearance.swift", gift_options / "Sources/GlassgramRocketGiftAppearance.swift")
source = gift_options / "Sources/GiftOptionsScreen.swift"
text = source.read_text(encoding="utf-8")
replace(
    "        private var starsItems: [AnyHashable: ComponentView<Empty>] = [:]\n",
    """        private var starsItems: [AnyHashable: ComponentView<Empty>] = [:]
        private var rocketAppearance: GlassgramRocketGiftAppearance = .original
        private var rocketArtwork: TelegramMediaFile?
        private var bouquetArtwork: TelegramMediaFile?
"""
)
replace(
    "                        let subject: GiftItemComponent.Subject\n",
    """                        var artworkOverride: TelegramMediaFile?
                        if case let .generic(standardGift) = gift {
                            switch standardGift.id {
                            case GlassgramRocketGiftAppearance.rocketId:
                                let appearance = GlassgramRocketGiftAppearance.current
                                if self.rocketAppearance != appearance {
                                    self.rocketAppearance = appearance
                                    self.rocketArtwork = appearance.animationFile(using: component.context.engine)
                                }
                                artworkOverride = self.rocketArtwork
                            case GlassgramGiftAppearance.bouquetId:
                                let accountId = component.context.account.peerId.toInt64()
                                if case let .sticker(sticker) = GlassgramGiftAppearance.style(giftId: standardGift.id, accountId: accountId) {
                                    if self.bouquetArtwork?.fileId.id != sticker.id {
                                        self.bouquetArtwork = sticker.catalogueFile(using: component.context.engine)
                                    }
                                    artworkOverride = self.bouquetArtwork
                                } else {
                                    self.bouquetArtwork = nil
                                }
                            default:
                                break
                            }
                        }
                        let subject: GiftItemComponent.Subject
"""
)
replace(
    "                                            subject: subject,\n",
    "                                            subject: subject,\n                                            artworkOverride: artworkOverride,\n"
)
source.write_text(text, encoding="utf-8", newline="\n")

source = checkout / "submodules/TelegramUI/Components/Gifts/GiftItemComponent/Sources/GiftItemComponent.swift"
text = source.read_text(encoding="utf-8")
replace("    let subject: GiftItemComponent.Subject\n", "    let subject: GiftItemComponent.Subject\n    let artworkOverride: TelegramMediaFile?\n")
replace("        subject: GiftItemComponent.Subject,\n", "        subject: GiftItemComponent.Subject,\n        artworkOverride: TelegramMediaFile? = nil,\n")
replace("        self.subject = subject\n", "        self.subject = subject\n        self.artworkOverride = artworkOverride\n")
replace("        if lhs.subject != rhs.subject {\n", "        if lhs.subject != rhs.subject || lhs.artworkOverride?.fileId != rhs.artworkOverride?.fileId {\n")
replace(
    """            case let .starGift(gift, _):
                animationFile = gift.file
                emoji = ChatTextInputTextCustomEmojiAttribute(
                    interactivelySelectedFromPackId: nil,
                    fileId: gift.file.fileId.id,
                    file: gift.file
""",
    """            case let .starGift(gift, _):
                let artwork = component.artworkOverride ?? gift.file
                animationFile = artwork
                emoji = ChatTextInputTextCustomEmojiAttribute(
                    interactivelySelectedFromPackId: nil,
                    fileId: artwork.fileId.id,
                    file: artwork
"""
)
source.write_text(text, encoding="utf-8", newline="\n")

source = checkout / "submodules/TelegramUI/Sources/ChatControllerNode.swift"
text = source.read_text(encoding="utf-8")
catalog = [
    ("Сердце", 15), ("Мишка", 15), ("Подарочная коробка", 25), ("Роза", 25),
    ("Торт", 50), ("Букет", 50), ("Ракета", 50), ("Кубок", 100), ("Кольцо", 100),
    ("Кристалл", 100), ("Шампанское", 50)
]
methods = (assets / "local-gifts.swift").read_text(encoding="utf-8-sig").replace(
    "__GIFT_LIST__",
    "\n".join(f'            ({identifier}, "{name}", {price}),' for (identifier, _), (name, price) in zip(gift_ids, catalog))
)
send = "    func sendCurrentMessage(silentPosting:"
assert text.count(send) == 1
text = text.replace(send, methods + "\n" + send, 1)
for module in ("AnimatedStickerNode", "TelegramAnimatedStickerNode"):
    if f"import {module}\n" not in text:
        text = f"import {module}\n" + text
replace(
    "    private var companionKey = \"\"",
    """    private var companionKey = ""
    private let glassgramStreakHistory = MetaDisposable()
    private let glassgramStreakBadge = GlassgramStreakBadge(frame: .zero)
    private let glassgramStreakDuck = GlassgramStreakDuckView(frame: .zero)
    private weak var glassgramStreakOverlay: GlassgramStreakCelebration?
    private var glassgramAppliedChatWallpaper: TelegramWallpaper?
    private let glassgramChatDecoration = GlassgramChatDecorationView(frame: .zero)"""
)
replace(
    "        self.companionKey = companionKey",
    """        self.companionKey = companionKey
        NotificationCenter.default.addObserver(self, selector: #selector(self.glassgramStreakSettingsChanged), name: Notification.Name("GlassgramStreakSettingsChanged"), object: nil)"""
)
replace(
    "        if self.isCompanionEligible && self.historyNode.rotated {",
    """        self.glassgramUpdateStreak(layout: layout, top: sidePanelTopInset)
        if self.isCompanionEligible && self.historyNode.rotated {"""
)
replace(
    "        self.companionKey = companionKey\n",
    "        self.companionKey = companionKey\n        self.glassgramTrackStreakMessages()\n"
)
replace(
    "        self.companionSettingsDisposable?.dispose()",
    "        self.companionSettingsDisposable?.dispose()\n        self.glassgramStreakHistory.dispose()"
)
replace(
    "        if self.ownsBackgroundNode {\n            transition.updateFrame(node: self.backgroundNode, frame: wallpaperBounds)",
    """        if self.ownsBackgroundNode {
            self.glassgramUpdateChatWallpaper(presentationState: self.chatPresentationInterfaceState, force: false, animated: false)
            transition.updateFrame(node: self.backgroundNode, frame: wallpaperBounds)"""
)
replace(
    "                self.backgroundNode.update(wallpaper: chatPresentationInterfaceState.chatWallpaper, starGift: chatPresentationInterfaceState.theme.starGift, animated: true)",
    "                self.glassgramUpdateChatWallpaper(presentationState: chatPresentationInterfaceState, force: true, animated: true)"
)
send_accepted = "                    if isAccepted {\n                        textInputPanelNode?.textMessageEnqueued()"
replace(send_accepted, send_accepted + """
                        if scheduleTime == nil, repeatPeriod == nil, !postpone, !isScheduledMessages {
                            self.glassgramStreakMessageSent()
                        }""")
text += "\n" + (assets / "streak-duck.swift").read_text(encoding="utf-8")
start = text.index(send)
intercept = """        let localGiftWords = textInputPanelNode.inputTextState.inputText.string.split(maxSplits: 2, whereSeparator: { $0.isWhitespace })
        if localGiftWords.first?.lowercased() == "/premium" {
            textInputPanelNode.text = ""
            self.glassgramPreviewPremiumGift(arguments: Array(localGiftWords.dropFirst()))
            completion()
            return
        }
        if localGiftWords.first?.lowercased() == "/gifts" {
            textInputPanelNode.text = ""
            self.glassgramSendLocalGift(arguments: Array(localGiftWords.dropFirst()))
            completion()
            return
        }
"""
anchor = "        guard let textInputPanelNode = self.inputPanelNode as? ChatTextInputPanelNode else {\n            return\n        }\n"
assert anchor in text[start:]
insert_at = text.index(anchor, start) + len(anchor)
text = text[:insert_at] + intercept + text[insert_at:]
source.write_text(text, encoding="utf-8", newline="\n")


title_source = checkout / "submodules/TelegramUI/Components/ChatTitleView/Sources/ChatTitleComponent.swift"
text = title_source.read_text(encoding="utf-8")
replace(
    "    public func lendGlassPillContent() -> UIView? {",
    """    public var glassgramStreakSlot: CGRect? {
        guard let titleView = self.title.view as? ChatTitleComponent.View,
              let slot = titleView.glassgramStreakSlot else { return nil }
        return titleView.convert(slot, to: self)
    }

    public func lendGlassPillContent() -> UIView? {"""
)
replace(
    "        private var expansionLayout: ExpansionLayout?",
    """        private var expansionLayout: ExpansionLayout?
        private var glassgramStreakSlotInContent: CGRect?

        var glassgramStreakSlot: CGRect? {
            guard let slot = self.glassgramStreakSlotInContent, self.contentContainer.isDescendant(of: self) else {
                return nil
            }
            return self.contentContainer.convert(slot, to: self)
        }"""
)
replace(
    "            if component.displayBackground {\n                let backgroundView: GlassBackgroundView",
    """            let streakLeft = max(nextRightIconX, subtitleFrame.maxX) + 3.0
            let streakRight = containerFrame.width - 6.0
            self.glassgramStreakSlotInContent = component.displayBackground && streakRight > streakLeft
                ? CGRect(x: streakLeft, y: 3.0, width: streakRight - streakLeft, height: containerFrame.height - 6.0)
                : nil

            if component.displayBackground {
                let backgroundView: GlassBackgroundView"""
)
title_source.write_text(text, encoding="utf-8", newline="\n")


profile_sources = checkout / "submodules/TelegramUI/Components/PeerInfo/PeerInfoScreen/Sources"
source = profile_sources / "PeerInfoScreen.swift"
text = source.read_text(encoding="utf-8")
replace('    var underHeaderContentsAlpha: CGFloat = 1.0', '    var underHeaderContentsAlpha: CGFloat = 1.0\n\n    private var glassgramProfileGiftPeerId: EnginePeer.Id?\n    private lazy var glassgramProfileGiftButton: UIButton = {\n        let button = UIButton(type: .system)\n        button.setTitle("Добавить подарки", for: .normal)\n        button.layer.cornerRadius = 12.0\n        button.addTarget(self, action: #selector(self.glassgramShowProfileGifts), for: .touchUpInside)\n        return button\n    }()\n\n    @objc private func glassgramShowProfileGifts() {\n        guard let controller = self.controller, let peerId = self.glassgramProfileGiftPeerId else { return }\n        let collection = GlassgramLocalGiftCollectionController(context: self.context, peerId: peerId)\n        let navigation = UINavigationController(rootViewController: collection)\n        navigation.modalPresentationStyle = .pageSheet\n        controller.present(navigation, animated: true)\n    }')
replace('            contentHeight += headerHeight\n            if !((self.isSettings || self.isMyProfile) && self.state.isEditing) {', '            contentHeight += headerHeight\n            if !self.state.isEditing, case let .user(user) = self.data?.peer {\n                let button = self.glassgramProfileGiftButton\n                if button.superview == nil {\n                    self.scrollNode.view.addSubview(button)\n                }\n                button.isHidden = false\n                button.frame = CGRect(x: insets.left, y: contentHeight + 8.0, width: layout.size.width - insets.left - insets.right, height: 44.0)\n                button.backgroundColor = self.presentationData.theme.list.itemBlocksBackgroundColor\n                button.setTitleColor(self.presentationData.theme.list.itemAccentColor, for: .normal)\n                self.scrollNode.view.bringSubviewToFront(button)\n                contentHeight += 52.0\n                self.glassgramProfileGiftPeerId = user.id\n            } else {\n                self.glassgramProfileGiftButton.isHidden = true\n            }\n            if !((self.isSettings || self.isMyProfile) && self.state.isEditing) {')
source.write_text(text, encoding="utf-8", newline="\n")
(profile_sources / "GlassgramLocalGiftCollectionController.swift").write_text(
    (assets / "local-profile-gifts.swift").read_text(encoding="utf-8-sig"),
    encoding="utf-8", newline="\n"
)

source = profile_sources.parent.parent / "PeerInfoData/Sources/PeerInfoData.swift"
if not source.is_file():
    source = profile_sources / "PeerInfoData.swift"
text = source.read_text(encoding="utf-8")
replace(
    """                    if availablePanes != nil, profileGiftsContext != nil, let cachedData = peerView.cachedData as? CachedUserData {
                        if let starGiftsCount = cachedData.starGiftsCount, starGiftsCount > 0 {
                            availablePanes?.insert(.gifts, at: 1)
                        }
                    }
""",
    """                    if profileGiftsContext != nil, availablePanes?.contains(.gifts) == false {
                        availablePanes?.insert(.gifts, at: 1)
                    }
"""
)
source.write_text(text, encoding="utf-8", newline="\n")

source = checkout / "submodules/TelegramUI/Components/PeerInfo/PeerInfoVisualMediaPaneNode/Sources/GiftsListView.swift"
text = source.read_text(encoding="utf-8")
replace(
    "        super.init(frame: .zero)\n",
    """        super.init(frame: .zero)
        if peerId.namespace == Namespaces.Peer.CloudUser, !canSelect {
            NotificationCenter.default.addObserver(
                self, selector: #selector(self.glassgramRefreshGiftGrid),
                name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil
            )
        }
"""
)
replace(
    """    deinit {
        self.dataDisposable?.dispose()
    }
""",
    """    deinit {
        self.dataDisposable?.dispose()
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func glassgramRefreshGiftGrid() {
        self.onContentUpdated()
    }

    private func glassgramLocalProfileGifts() -> [ProfileGiftsContext.State.StarGift] {
        guard self.peerId.namespace == Namespaces.Peer.CloudUser,
              !self.canSelect, !self.isCollection, !self.isReordering,
              self.profileGifts.currentState?.filter == .All else {
            return []
        }
        let storageKey = GlassgramLocalStarGiftStore.collectionKey(peerId: self.peerId, accountId: self.context.account.peerId)
        let stored = UserDefaults.standard.data(forKey: storageKey)
        let unique = stored.flatMap { try? JSONDecoder().decode([StarGift.UniqueGift].self, from: $0) } ?? []
        let generic = GlassgramLocalStarGiftStore.gifts(peerId: self.peerId, accountId: self.context.account.peerId)
        let entries: [StarGift] = unique.map { .unique(GlassgramLocalStarGiftStore.updatedHeart($0, account: self.context.account)) } + generic.map { .generic($0) }
        func glassgramCanUpgrade(_ gift: StarGift) -> Bool {
            if case let .generic(value) = gift { return value.upgradeStars != nil || GlassgramLocalStarGiftStore.hasCustomUpgrade(value, accountId: self.context.account.peerId) }
            return false
        }
        return entries.map { gift in
            let number: Int32?
            if case let .unique(item) = gift { number = item.number } else { number = nil }
            return ProfileGiftsContext.State.StarGift(
                gift: gift, reference: nil, fromPeer: nil,
                date: Int32(clamping: Int64((GlassgramLocalStarGiftStore.visualGiftDate(accountId: self.context.account.peerId) ?? Date()).timeIntervalSince1970)),
                text: nil, entities: nil, nameHidden: false, savedToProfile: true,
                pinnedToTop: false, convertStars: nil, canUpgrade: glassgramCanUpgrade(gift), canExportDate: nil,
                upgradeStars: nil, transferStars: nil, canTransferDate: nil, canResaleDate: nil,
                collectionIds: nil, prepaidUpgradeHash: nil, upgradeSeparate: false,
                dropOriginalDetailsStars: nil, number: number, isRefunded: false, canCraftAt: nil
            )
        }
    }
"""
)
replace(
    """        guard let starsProducts = self.starsProducts, let params = self.currentParams else {
            return 0.0
        }
""",
    """        guard let serverGifts = self.starsProducts, let params = self.currentParams else {
            return 0.0
        }
        let localGifts = self.glassgramLocalProfileGifts()
        let pinned = localGifts.isEmpty ? [] : serverGifts.filter { $0.pinnedToTop }
        let otherGifts = localGifts.isEmpty ? serverGifts : serverGifts.filter { !$0.pinnedToTop }
        let starsProducts = pinned + localGifts + otherGifts
        let localRange = pinned.count ..< (pinned.count + localGifts.count)
"""
)
replace(
    """        for product in starsProducts {
            var isVisible = false
""",
    """        for product in starsProducts {
            let isLocalGift = localRange.contains(Int(index))
            var isVisible = false
"""
)
replace(
    '                let stableId = product.reference?.stringValue ?? "\\(index)"\n',
    '                let stableId = isLocalGift ? "glassgram-local-\\(index)" : (product.reference?.stringValue ?? "\\(index)")\n'
)
replace(
    """                                if self.canSelect {
                                    if self.selectedItemIds.contains(itemReferenceId) {
""",
    """                                if isLocalGift {
                                    self.glassgramOpenLocalGift(product)
                                    return
                                }
                                if self.canSelect {
                                    if self.selectedItemIds.contains(itemReferenceId) {
"""
)
replace("contextAction: self.isReordering || self.canSelect ? nil", "contextAction: isLocalGift || self.isReordering || self.canSelect ? nil")
replace(
    "    @objc private func glassgramRefreshGiftGrid() {\n",
    """    private func glassgramOpenLocalGift(_ product: ProfileGiftsContext.State.StarGift) {
        let accountId = self.context.account.peerId
        let peerId = self.peerId
        guard let parent = self.parentController else { return }
        var displayed = product.gift
        if case let .generic(input) = displayed, input.id == GlassgramLocalStarGiftStore.figureId,
           let figure = GlassgramLocalStarGiftStore.figurePart(input) {
            displayed = .unique(figure)
        }
        switch displayed {
        case let .unique(gift):
            let shownGift = GlassgramLocalStarGiftStore.displayGift(gift, ownerId: peerId)
            let detail = GiftViewScreen(context: self.context, subject: .uniqueGift(shownGift, nil))
            detail.glassgramShowsProfileOwner = true
            let hasRecipe = !gift.slug.hasPrefix(GlassgramGiftRecipe.craftIngredientPrefix)
                || GlassgramGiftRecipe.recipe(.craft, giftId: gift.giftId, accountId: accountId) != nil
            let hasCollectibleRecipe = !gift.slug.hasPrefix("glassgram-seasonal-") && !gift.slug.hasPrefix("glassgram-outfit-")
                && GlassgramGiftRecipe.recipe(.collectibleCraft, giftId: gift.giftId, accountId: accountId) != nil
            if hasRecipe, gift.giftAddress == nil, gift.hostPeerId == nil, hasCollectibleRecipe || (gift.craftChancePermille ?? 1) > 0 {
                detail.glassgramCraftAction = { [weak self, weak detail, weak parent] in
                    guard let self, let parent else { return }
                    detail?.dismissAnimated()
                    parent.push(GiftCraftScreen(context: self.context, gift: gift, profileGiftsContext: nil, glassgramLocal: true, glassgramLocalPeerId: peerId))
                }
            }
            parent.push(detail)
        case let .generic(gift):
            let detail = GiftViewScreen(context: self.context, subject: .profileGift(peerId, product))
            detail.glassgramShowsProfileOwner = true
            if gift.upgradeStars != nil || GlassgramLocalStarGiftStore.hasCustomUpgrade(gift, accountId: accountId) {
                detail.glassgramLocalUpgrade = { attributes in
                    return GlassgramLocalStarGiftStore.upgrade(gift, peerId: peerId, accountId: accountId, attributes: attributes)
                }
            }
            parent.push(detail)
        }
    }

    @objc private func glassgramRefreshGiftGrid() {
"""
)
replace("import GiftItemComponent\n", "import GiftItemComponent\nimport GiftCraftScreen\n")
replace('                        ribbonText = "#\\(gift.number)"', '                        ribbonText = gift.slug.hasPrefix("glassgram-seasonal-") ? nil : "#\\(gift.number)"')
source.write_text(text, encoding="utf-8", newline="\n")


visual_build = source.parent.parent / "BUILD"
build_text = visual_build.read_text(encoding="utf-8")
existing_dependency = '        "//submodules/TelegramUI/Components/Gifts/GiftItemComponent",\n'
assert build_text.count(existing_dependency) == 1
dependency = "//submodules/TelegramUI/Components/Gifts/GiftCraftScreen"
visual_build.write_text(
    build_text.replace(existing_dependency, existing_dependency + f'        "{dependency}",\n', 1),
    encoding="utf-8", newline="\n"
)

craft_sources = checkout / "submodules/TelegramUI/Components/Gifts/GiftCraftScreen/Sources"
source = craft_sources / "GiftCraftScreen.swift"
text = source.read_text(encoding="utf-8")
text = text.replace("craftContext: CraftGiftsContext", "craftContext: any GlassgramGiftCraftDataSource")
replace(
    "        profileGiftsContext: ProfileGiftsContext?\n    ) {\n",
    "        profileGiftsContext: ProfileGiftsContext?,\n        glassgramLocal: Bool = false,\n        glassgramLocalPeerId: EnginePeer.Id? = nil\n    ) {\n"
)
replace(
    "        let craftContext = CraftGiftsContext(account: context.account, giftId: gift.giftId)\n",
    """        let craftContext: any GlassgramGiftCraftDataSource
        if glassgramLocal {
            craftContext = GlassgramLocalGiftCraftDataSource(context: context, collection: gift.giftId, peerId: glassgramLocalPeerId ?? context.account.peerId, startingSlug: gift.slug)
        } else {
            craftContext = CraftGiftsContext(account: context.account, giftId: gift.giftId)
        }
"""
)
replace(
    "let environment = self.environment, let genericGift = self.starGiftsMap[component.gift.giftId], let resaleContext = component.resaleContext() else {",
    "let environment = self.environment, let resaleContext = component.resaleContext() else {"
)
replace(
    "                                genericGift: genericGift,\n",
    "                                genericGift: self.starGiftsMap[component.gift.giftId],\n"
)
replace(
    "string: environment.strings.Gift_Craft_Craft(giftTitle).string,",
    'string: component.craftContext.isLocal ? "Изготовление подарка" : environment.strings.Gift_Craft_Craft(giftTitle).string,'
)
replace(
    "                let craftingSubtitleSize = self.craftingSubtitle.update(",
    """                let kind: GlassgramGiftRecipe.Kind = selectedMainGift.slug.hasPrefix(GlassgramGiftRecipe.craftIngredientPrefix) ? .craft : .collectibleCraft
                let craftDisplayTitle = component.craftContext.isLocal
                    ? GlassgramGiftRecipe.recipe(kind, giftId: selectedMainGift.giftId, accountId: component.context.account.peerId)?.displayGiftTitle ?? selectedMainGift.title
                    : selectedMainGift.title
                let craftingSubtitleSize = self.craftingSubtitle.update("""
)
replace(
    "string: giftTitle, font: Font.semibold(13.0), textColor: .white.withAlphaComponent(0.5)",
    'string: component.selectedGiftIds.isEmpty ? craftDisplayTitle : "\\(craftDisplayTitle) (\\(component.selectedGiftIds.count))", font: Font.semibold(13.0), textColor: .white.withAlphaComponent(0.5)'
)
replace(
    'let rawDescriptionString = environment.strings.Gift_Craft_Description(giftTitle).string',
    'let rawDescriptionString = component.gift.slug.hasPrefix(GlassgramGiftRecipe.craftIngredientPrefix) ? "Нужно подарков: \\(component.craftContext.requiredSelectionCount ?? 0)." : component.gift.slug.hasPrefix("glassgram-outfit-") ? (GlassgramLocalStarGiftStore.figureUsesCandle ? "Добавьте Eternal Candle из профиля." : GlassgramLocalStarGiftStore.figureUsesPepe ? "Добавьте Plush Pepe и Light Sword #79292 из профиля." : (GlassgramLocalStarGiftStore.figureUsesRedo ? "Добавьте Redo и кроссовки из профиля." : "Добавьте лонгслив и кроссовки из профиля.")) : component.gift.slug.hasPrefix(GlassgramLocalStarGiftStore.winterBearIngredientPrefix) ? "Добавьте 4 обычных мишек для изготовления." : component.gift.slug.hasPrefix(GlassgramLocalStarGiftStore.sundaeIngredientPrefix) ? "Добавьте 4 обычных мороженых для изготовления." : component.craftContext.isLocal ? "Добавьте до 4 подарков для изготовления." : environment.strings.Gift_Craft_Description(giftTitle).string'
)
replace(
    "string: environment.strings.Gift_Craft_Title,",
    'string: component.craftContext.isLocal ? "Создание подарка" : environment.strings.Gift_Craft_Title,'
)
replace(
    "            let craftAnotherGift = { [weak navigationController] in\n                guard let navigationController else {",
    "            let craftAnotherGift = { [weak navigationController] in\n                guard !component.craftContext.isLocal, let navigationController else {"
)
replace(
    "                                        customAction: .init(title: environment.strings.Gift_Craft_CraftingFailed_CraftAnotherGift",
    "                                        customAction: component.craftContext.isLocal ? nil : .init(title: environment.strings.Gift_Craft_CraftingFailed_CraftAnotherGift"
)
# Report an empty catalogue without entering the normal server failure route.
replace(
    "                                        switch error {\n                                        case .craftFailed:",
    """                                        if craftContext.isLocal {
                                            state.inProgress = false
                                            state.updated(transition: .immediate)
                                            if let controller = controller() {
                                                let alert = UIAlertController(title: "Создание подарка", message: "Telegram не вернул крафтовые модели этой коллекции. Подарки остались в профиле.", preferredStyle: .alert)
                                                alert.addAction(UIAlertAction(title: "ОК", style: .default))
                                                controller.present(alert, animated: true)
                                            }
                                            return
                                        }
                                        switch error {
                                        case .craftFailed:"""
)
replace('ribbon: GiftItemComponent.Ribbon(text: ribbonText, font: .monospaced, color: ribbonColor, outline: nil),', 'ribbon: gift.gift.slug.hasPrefix("glassgram-seasonal-") ? nil : GiftItemComponent.Ribbon(text: ribbonText, font: .monospaced, color: ribbonColor, outline: nil),')
replace(
    "isEnabled: state.displayInfo ? true : state.selectedGiftIds.count > 0,",
    'isEnabled: state.displayInfo || state.displayFailure || (craftContext.requiredSelectionCount.map { state.selectedGiftIds.count == $0 } ?? (component.gift.slug.hasPrefix("glassgram-outfit-") ? state.selectedGiftIds.count == GlassgramLocalStarGiftStore.figureIngredientCount : state.selectedGiftIds.count > 0)),'
)
source.write_text(text, encoding="utf-8", newline="\n")

source = craft_sources / "SelectCraftGiftScreen.swift"
text = source.read_text(encoding="utf-8")
text = text.replace("craftContext: CraftGiftsContext", "craftContext: any GlassgramGiftCraftDataSource")
text = text.replace("genericGift: StarGift.Gift", "genericGift: StarGift.Gift?")
replace(
    "            let resaleCount = component.genericGift.availability?.resale ?? 0\n",
    """            guard !component.craftContext.isLocal, let genericGift = component.genericGift else {
                return CGSize(width: availableSize.width, height: contentHeight + 20)
            }
            let resaleCount = genericGift.availability?.resale ?? 0
"""
)
replace("                        gift: component.genericGift,\n", "                        gift: genericGift,\n")
replace('ribbon: GiftItemComponent.Ribbon(text: ribbonText, font: .monospaced, color: ribbonColor, outline: nil),', 'ribbon: gift.gift.slug.hasPrefix("glassgram-seasonal-") ? nil : GiftItemComponent.Ribbon(text: ribbonText, font: .monospaced, color: ribbonColor, outline: nil),')
source.write_text(text, encoding="utf-8", newline="\n")
(craft_sources / "GlassgramLocalGiftCraftDataSource.swift").write_text(
    (assets / "native-craft-data.swift").read_text(encoding="utf-8-sig"),
    encoding="utf-8", newline="\n"
)

source = checkout / "submodules/TelegramCore/Sources/TelegramEngine/Payments/StarGifts.swift"
text = source.read_text(encoding="utf-8")
marker = "public final class CraftGiftsContext {"
assert text.count(marker) == 1
at = text.index(marker)
prefix, body = text[:at], text[at:]
state = "        public var dataState: ProfileGiftsContext.State.DataState\n"
assert state in body
body = body.replace(state, state + """
        public init(gifts: [ProfileGiftsContext.State.StarGift], count: Int32, dataState: ProfileGiftsContext.State.DataState) {
            self.gifts = gifts
            self.count = count
            self.dataState = dataState
        }
""", 1)
source.write_text(prefix + body, encoding="utf-8", newline="\n")


source = checkout / "submodules/TelegramUI/Components/Gifts/GiftViewScreen/Sources/GiftViewScreen.swift"
text = source.read_text(encoding="utf-8")
replace(
    "public class GiftViewScreen: ViewControllerComponentContainer {\n",
    "public class GiftViewScreen: ViewControllerComponentContainer {\n    public var glassgramCraftAction: (() -> Void)?\n"
)
replace(
    "        func craftGift() {\n",
    """        func craftGift() {
            if let action = (self.getController() as? GiftViewScreen)?.glassgramCraftAction {
                action()
                return
            }
"""
)
replace(
    '                if let _ = component.subject.arguments?.canCraftDate {\n                    rightControlItems.append',
    '                if component.subject.arguments?.canCraftDate != nil || (controller() as? GiftViewScreen)?.glassgramCraftAction != nil {\n                    rightControlItems.append'
)
source.write_text(text, encoding="utf-8", newline="\n")


source = checkout / "submodules/TelegramCore/Sources/TelegramEngine/Payments/StarGifts.swift"
with source.open("a", encoding="utf-8") as file:
    file.write("\n" + (assets / "stars-profile-store.swift").read_text(encoding="utf-8-sig"))
    file.write("\n" + (assets / "gift-recipes-store.swift").read_text(encoding="utf-8"))
    file.write("\n" + (assets / "gift-appearance-store.swift").read_text(encoding="utf-8").replace(
        "__GIFT_LIST__",
        "\n".join(f'        ({identifier}, "{name}", {price}),' for (identifier, _), (name, price) in zip(gift_ids, catalog))
    ))
shutil.copyfile(assets / "gift-recipes-ui.swift", checkout / "submodules/TelegramUI/Sources/GlassgramGiftRecipesController.swift")
source = checkout / "submodules/TelegramCore/Sources/TelegramEngine/Stickers/TelegramEngineStickers.swift"
text = source.read_text(encoding="utf-8")
replace(
    "        public func archivedStickerPacks(",
    """        public func glassgramRecipePacks() -> Signal<[(title: String, reference: StickerPackReference)], NoError> {
            return self.account.postbox.itemCollectionsView(
                orderedItemListCollectionIds: [],
                namespaces: [Namespaces.ItemCollection.CloudStickerPacks, Namespaces.ItemCollection.CloudEmojiPacks],
                aroundIndex: nil,
                count: 1
            )
            |> map { view -> [(title: String, reference: StickerPackReference)] in
                return view.collectionInfos.compactMap { entry in
                    guard let pack = entry.1 as? StickerPackCollectionInfo else { return nil }
                    return (title: pack.title, reference: .id(id: pack.id.id, accessHash: pack.accessHash))
                }
            }
        }

        public func archivedStickerPacks("""
)
source.write_text(text, encoding="utf-8", newline="\n")

(profile_sources / "GlassgramStarsCatalogController.swift").write_text(
    (assets / "stars-profile-catalog.swift").read_text(encoding="utf-8-sig"),
    encoding="utf-8", newline="\n"
)

source = checkout / "submodules/TelegramUI/Components/Gifts/GiftViewScreen/Sources/GiftViewScreen.swift"
text = source.read_text(encoding="utf-8")
replace(
    "} else if let peerId = subject.arguments?.fromPeerId, var peer = state.peerMap[peerId] {",
    "} else if let peerId = subject.arguments?.fromPeerId ?? ((controller() as? GiftViewScreen)?.glassgramShowsProfileOwner == true ? subject.arguments?.peerId : nil), var peer = state.peerMap[peerId] {"
)
replace(
    "            var rightControlItems: [GlassControlGroupComponent.Item] = []\n",
    """            var rightControlItems: [GlassControlGroupComponent.Item] = []
            if let arguments = component.subject.arguments, arguments.messageId != nil,
               case let .generic(gift) = arguments.gift {
                rightControlItems.append(GlassControlGroupComponent.Item(
                    id: AnyHashable("glassgramSaveLocalStarGift"),
                    content: .icon("Peer Info/Gifts/AddToCollection"),
                    action: {
                        guard let current = controller(), GlassgramLocalStarGiftStore.add(gift, peerId: component.context.account.peerId) else { return }
                        let alert = UIAlertController(title: "Добавлено в профиль", message: nil, preferredStyle: .alert)
                        alert.addAction(UIAlertAction(title: "ОК", style: .default))
                        current.present(alert, animated: true)
                    }
                ))
            }
"""
)
source.write_text(text, encoding="utf-8", newline="\n")


source = checkout / "submodules/TelegramUI/Components/Gifts/GiftViewScreen/Sources/GiftViewScreen.swift"
text = source.read_text(encoding="utf-8")
replace(
    "    public var glassgramCraftAction: (() -> Void)?\n",
    "    public var glassgramCraftAction: (() -> Void)?\n    public var glassgramShowsProfileOwner = false\n    public var glassgramLocalUpgrade: (([StarGift.UniqueGift.Attribute]) -> ProfileGiftsContext.State.StarGift?)?\n"
)
replace(
    '                items.append(.action(ContextMenuActionItem(text: presentationData.strings.Gift_View_Context_CopyLink,',
    """                if gift.owner?.peerId == self.context.account.peerId || arguments.peerId == self.context.account.peerId {
                    items.append(.action(ContextMenuActionItem(text: "Дуэль подарков", icon: { theme in
                        UIImage(systemName: "bolt.shield")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
                    }, action: { [weak controller, context = self.context] menu, _ in
                        menu?.dismiss(completion: { [weak controller] in
                            guard let controller, let duel = GlassgramGiftDuelController(context: context, gift: gift) else { return }
                            let navigation = UINavigationController(rootViewController: duel)
                            navigation.modalPresentationStyle = .pageSheet
                            controller.present(navigation, animated: true)
                        })
                    })))
                }
                items.append(.action(ContextMenuActionItem(text: presentationData.strings.Gift_View_Context_CopyLink,"""
)
replace(
    "            guard let reference = self.subject.arguments?.reference else {\n                return\n            }\n            self.upgradeForm = nil",
    "            guard (self.getController() as? GiftViewScreen)?.glassgramLocalUpgrade == nil, let reference = self.subject.arguments?.reference else {\n                return\n            }\n            self.upgradeForm = nil"
)
before = "            guard let arguments = self.subject.arguments, let peerId = arguments.peerId, let starsContext = self.context.starsContext, let starsState = starsContext.currentState else {"
replace(before, "            guard let arguments = self.subject.arguments, let peerId = arguments.peerId else {")
replace(
    "            let proceed: (Int64?) -> Void = { [weak self, starsContext] formId in",
    "            let starsContext = self.context.starsContext\n            let proceed: (Int64?) -> Void = { [weak self, starsContext] formId in"
)
replace(
    "                if let upgradeGift = controller.upgradeGift {",
    """                if let local = controller.glassgramLocalUpgrade {
                    upgradeGiftImpl = { _, _ in
                        guard let attributes = self.glassgramHeartResult ?? self.upgradePreview?.attributes, let result = local(attributes) else {
                            return .fail(.generic)
                        }
                        return .single(result)
                    }
                } else if let upgradeGift = controller.upgradeGift {"""
)
replace(
    "                    self.subject = .profileGift(peerId, result)\n                    self.updated(transition: .spring(duration: 0.4))\n                    \n                    Queue.mainQueue().after(2.5) {\n                        starsContext?.load(force: true)\n                    }",
    """                    let isLocalUpgrade = controller.glassgramLocalUpgrade != nil
                    controller.glassgramLocalUpgrade = nil
                    self.subject = .profileGift(peerId, result)
                    self.updated(transition: .spring(duration: 0.4))

                    if !isLocalUpgrade {
                        Queue.mainQueue().after(2.5) {
                            starsContext?.load(force: true)
                        }
                    }"""
)
replace(
    "            if let upgradeStars = arguments.upgradeStars, upgradeStars > 0 {\n                proceed(nil)",
    """            if (self.getController() as? GiftViewScreen)?.glassgramLocalUpgrade != nil {
                proceed(nil)
                return
            }
            guard let starsContext, let starsState = starsContext.currentState else { return }
            if let upgradeStars = arguments.upgradeStars, upgradeStars > 0 {
                proceed(nil)"""
)
replace(
    "            } else if (incoming && !converted && !upgraded && canUpgrade) || canGiftUpgrade {",
    "            } else if (controller() as? GiftViewScreen)?.glassgramLocalUpgrade != nil || (incoming && !converted && !upgraded && canUpgrade) || canGiftUpgrade {"
)
replace(
    "        let upgradePreviewDisposable = DisposableSet()",
    """        let upgradePreviewDisposable = DisposableSet()
        private var glassgramEditionCatalog: ResaleGiftsContext?
        var glassgramEdition: StarGift.UniqueGift.Availability?

        func glassgramLoadEdition(_ giftId: Int64) {
            let catalog = ResaleGiftsContext(account: self.context.account, giftId: giftId, forCrafting: false)
            self.glassgramEditionCatalog = catalog
            self.upgradePreviewDisposable.add((catalog.state
            |> filter { state in
                if case .ready = state.dataState { return true }
                return false
            }
            |> take(1)
            |> deliverOnMainQueue).start(next: { [weak self] state in
                guard let self else { return }
                self.glassgramEditionCatalog = nil
                for item in state.gifts {
                    if case let .unique(gift) = item, gift.giftId == giftId {
                        self.glassgramEdition = gift.availability
                        self.updated(transition: .immediate)
                        break
                    }
                }
            }))
        }"""
)
replace(
    "            if case let .unique(gift) = subject.arguments?.gift, gift.resellForTonOnly {",
    """            if case let .unique(gift) = subject.arguments?.gift, gift.slug.hasPrefix("glassgram-upgrade-") && !gift.slug.hasPrefix("glassgram-upgrade-heart-") && !gift.slug.hasPrefix("glassgram-upgrade-pin-") && !gift.slug.hasPrefix("glassgram-upgrade-sundae-") && !gift.slug.hasPrefix("glassgram-upgrade-recipe-") {
                self.glassgramLoadEdition(gift.giftId)
            }
            if case let .unique(gift) = subject.arguments?.gift, gift.resellForTonOnly {"""
)
replace(
    "                    let isLocalUpgrade = controller.glassgramLocalUpgrade != nil",
    """                    let isLocalUpgrade = controller.glassgramLocalUpgrade != nil
                    if isLocalUpgrade, case let .unique(gift) = result.gift, !gift.slug.hasPrefix("glassgram-upgrade-pin-"), !gift.slug.hasPrefix("glassgram-upgrade-sundae-"), !gift.slug.hasPrefix("glassgram-upgrade-recipe-") {
                        self.glassgramLoadEdition(gift.giftId)
                    }"""
)
replace(
    "                    let issuedString = presentationStringsFormattedNumber(uniqueGift.availability.issued, environment.dateTimeFormat.groupingSeparator)\n                    let totalString = presentationStringsFormattedNumber(uniqueGift.availability.total, environment.dateTimeFormat.groupingSeparator)",
    """                    let keepsLocalEdition = uniqueGift.slug.hasPrefix("glassgram-upgrade-heart-")
                        || uniqueGift.slug.hasPrefix("glassgram-upgrade-pin-") || uniqueGift.slug.hasPrefix("glassgram-upgrade-sundae-") || uniqueGift.slug.hasPrefix("glassgram-upgrade-recipe-") || uniqueGift.giftId == 6028601630662853006
                    let edition = uniqueGift.slug.hasPrefix("glassgram-upgrade-") && !keepsLocalEdition ? state.glassgramEdition : uniqueGift.availability
                    let issuedString = edition.map { presentationStringsFormattedNumber($0.issued, environment.dateTimeFormat.groupingSeparator) } ?? "—"
                    let totalString = presentationStringsFormattedNumber(edition?.total ?? uniqueGift.availability.total, environment.dateTimeFormat.groupingSeparator)"""
)

replace(
    "        func requestUpgradePreview() {",
    """        fileprivate var glassgramHeartResult: [StarGift.UniqueGift.Attribute]?
        fileprivate var glassgramPreviewIdBase: Int64 = -915030

        func requestUpgradePreview() {
            if let controller = self.getController() as? GiftViewScreen,
               controller.glassgramLocalUpgrade != nil,
               case let .generic(gift) = self.subject.arguments?.gift,
               GlassgramLocalStarGiftStore.hasCustomUpgrade(gift, accountId: self.context.account.peerId) {
                if self.glassgramHeartResult == nil {
                    guard !self.inProgress else { return }
                    self.inProgress = true
                    self.updated()
                    let account = self.context.account
                    self.upgradePreviewDisposable.add(freeMediaFileResourceInteractiveFetched(account: account, userLocation: .other, fileReference: .standalone(media: gift.file), resource: gift.file.resource).start())
                    self.upgradePreviewDisposable.add((GlassgramLocalStarGiftStore.heartAnimationData(account: account, file: gift.file)
                    |> deliverOnMainQueue).start(next: { [weak self] data in
                        guard let self else { return }
                        self.inProgress = false
                        let isBox = GlassgramLocalStarGiftStore.isChristmasBox(gift)
                        let isChampagne = GlassgramLocalStarGiftStore.isChampagne(gift)
                        let isPin = GlassgramLocalStarGiftStore.isTelegramPin(gift)
                        let isSundae = GlassgramLocalStarGiftStore.isIceCreamSundae(gift)
                        self.glassgramPreviewIdBase = isSundae ? -915370 : (isPin ? -915350 : (isChampagne ? -915060 : (isBox ? -915050 : -915030)))
                        let custom = GlassgramGiftRecipe.recipe(.upgrade, giftId: gift.id, accountId: account.peerId)
                        if let custom { self.glassgramPreviewIdBase = custom.mediaId - 1 }
                        guard let original = data ?? custom?.sticker,
                              let heart = self.glassgramMakeHeartUpgrade(original: original, isBox: isBox, isChampagne: isChampagne, isPin: isPin, isSundae: isSundae, custom: custom) else {
                            self.updated()
                            return
                        }
                        self.glassgramHeartResult = heart.result
                        self.upgradePreview = StarGiftUpgradePreview(attributes: heart.preview, prices: [], nextPrices: [])
                        self.requestUpgradePreview()
                    }))
                    return
                }
            }"""
)
replace(
    "        fileprivate var glassgramHeartResult: [StarGift.UniqueGift.Attribute]?",
    """        fileprivate var glassgramHeartResult: [StarGift.UniqueGift.Attribute]?

        private func glassgramMakeHeartUpgrade(original: Data, isBox: Bool, isChampagne: Bool, isPin: Bool, isSundae: Bool, custom: GlassgramGiftRecipe?) -> (preview: [StarGift.UniqueGift.Attribute], result: [StarGift.UniqueGift.Attribute])? {
            func file(_ name: String, _ ext: String, _ id: Int64) -> TelegramMediaFile? {
                guard let url = Bundle.main.url(forResource: name, withExtension: ext),
                      let data = try? Data(contentsOf: url) else { return nil }
                return GlassgramLocalStarGiftStore.heartMedia(account: self.context.account, data: data, name: url.lastPathComponent, ext: ext, id: id)
            }
            let modelFile: TelegramMediaFile?
            if isSundae {
                modelFile = file("GlassgramCosmicCream", "tgs", -915375)
            } else if isPin {
                modelFile = file("GlassgramRedoFlight", "tgs", -915355)
            } else if isChampagne {
                modelFile = file("GlassgramShampoLove", "tgs", -915055)
            } else if isBox {
                modelFile = file("GlassgramChristmasBox", "tgs", -915045)
            } else {
                modelFile = GlassgramLocalStarGiftStore.luckyHeartMedia(account: self.context.account)
            }
            guard let model = modelFile,
                  let pattern = file(isBox ? "GlassgramSantaHat" : "GlassgramHeart4", "tgs", isBox ? -915041 : -915002) else { return nil }
            let black: StarGift.UniqueGift.Attribute = .backdrop(name: isChampagne ? "Onyx Black" : "Black", id: isChampagne ? 915055 : 915001, innerColor: 0x191919, outerColor: 0x000000, patternColor: 0x494949, textColor: 0xffffff, rarity: .permille(isBox ? 5 : 10))
            let hearts: StarGift.UniqueGift.Attribute = .pattern(name: isBox ? "Santa Hat" : "Heart", file: pattern, rarity: .permille(isChampagne ? 3 : (isBox ? 2 : 5)))
            guard let diamond = file("GlassgramHeartDiamond", "tgs", -915003),
                  let spark = file("GlassgramHeartSpark", "tgs", -915004),
                  let json = TGGUnzipData(original, 5 * 1024 * 1024) ?? custom.flatMap({ TGGUnzipData($0.sticker, 5 * 1024 * 1024) }),
                  let animation = try? JSONSerialization.jsonObject(with: json) else { return nil }

            func recolor(_ value: Any, shift: CGFloat) -> Any {
                if let items = value as? [Any] {
                    return items.map { recolor($0, shift: shift) }
                }
                guard let item = value as? [String: Any] else { return value }
                var updated = item.mapValues { recolor($0, shift: shift) }
                func shiftRGB(_ channels: [Double]) -> [Double] {
                    guard channels.count >= 3, shift >= 0 else { return channels }
                    let color = UIColor(red: CGFloat(channels[0]), green: CGFloat(channels[1]), blue: CGFloat(channels[2]), alpha: 1)
                    var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
                    guard color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else { return channels }
                    let shifted: UIColor
                    if isPin || (custom != nil && saturation < 0.12) {
                        guard shift >= 0 else { return channels }
                        let tintStrength = 0.50 * (1.0 - brightness * 0.55)
                        shifted = UIColor(hue: shift, saturation: max(tintStrength, saturation * 0.65), brightness: brightness, alpha: 1)
                    } else {
                        guard saturation > 0.12 else { return channels }
                        shifted = UIColor(hue: (hue + shift).truncatingRemainder(dividingBy: 1), saturation: saturation, brightness: brightness, alpha: 1)
                    }
                    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
                    guard shifted.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return channels }
                    return [Double(red), Double(green), Double(blue)] + Array(channels.dropFirst(3))
                }
                if let type = item["ty"] as? String, ["fl", "st"].contains(type),
                   var property = item["c"] as? [String: Any], let channels = property["k"] as? [Double] {
                    property["k"] = shiftRGB(channels)
                    updated["c"] = property
                } else if let type = item["ty"] as? String, ["gf", "gs"].contains(type),
                          var gradient = item["g"] as? [String: Any], let count = gradient["p"] as? Int,
                          var property = gradient["k"] as? [String: Any], var stops = property["k"] as? [Double],
                          count <= stops.count / 4 {
                    for index in 0..<count {
                        let rgb = (index * 4 + 1)..<(index * 4 + 4)
                        stops.replaceSubrange(rgb, with: shiftRGB(Array(stops[rgb])))
                    }
                    property["k"] = stops
                    gradient["k"] = property
                    updated["g"] = gradient
                }
                return updated
            }

            let colors: [(String, CGFloat)]
            if custom != nil {
                colors = [("Оригинал", -1.0), ("Холодный", 0.55), ("Лиловый", 0.76), ("Золотой", 0.13)]
            } else if isSundae {
                colors = [("Gold", 0), ("Mint", 0.28), ("Sky Blue", 0.48), ("Violet", 0.66)]
            } else if isPin {
                colors = [("Silver", -1), ("Ice Blue", 0.56), ("Lilac", 0.75), ("Champagne Gold", 0.12)]
            } else {
                colors = [("Pink", 0), ("Blue", 0.65), ("Purple", 0.83), ("Gold", 0.22)]
            }
            let previewFileName = isSundae ? "IceCreamSundae.tgs" : (isPin ? "TelegramPin.tgs" : (isChampagne ? "Champagne.tgs" : (isBox ? "GiftBox.tgs" : "Heart.tgs")))
            let previews = colors.enumerated().compactMap { index, color -> StarGift.UniqueGift.Attribute? in
                guard let data = try? JSONSerialization.data(withJSONObject: recolor(animation, shift: color.1)) else { return nil }
                let id = self.glassgramPreviewIdBase - Int64(index)
                guard let instance = makeLottieInstance(data: data, fitzModifier: .none, colorReplacements: nil),
                      let drawing = DrawingContext(size: CGSize(width: 192, height: 192), scale: 1.0, opaque: false, clear: true) else { return nil }
                instance.renderFrame(with: instance.frameCount / 2, into: drawing.bytes.assumingMemoryBound(to: UInt8.self), width: Int32(drawing.scaledSize.width), height: Int32(drawing.scaledSize.height), bytesPerRow: Int32(drawing.bytesPerRow))
                if let image = drawing.generateImage() {
                    GiftCompositionComponent.glassgramSetHeartPreview(image, animationData: data, id: id)
                }
                let media = GlassgramLocalStarGiftStore.heartMedia(account: self.context.account, data: TGGZipData(data, 6), name: previewFileName, ext: "tgs", id: id)
                return .model(name: color.0, file: media, rarity: .permille(250), crafted: false)
            }
            guard previews.count == colors.count else { return nil }
            let patterns: [StarGift.UniqueGift.Attribute] = [hearts, .pattern(name: "Diamond", file: diamond, rarity: .permille(2)), .pattern(name: "Spark", file: spark, rarity: .permille(2))]
            let backdrops: [StarGift.UniqueGift.Attribute] = [
                .backdrop(name: "Rose", id: 915002, innerColor: 0xb95188, outerColor: 0x572a55, patternColor: 0xf3b5d6, textColor: 0xffffff, rarity: .permille(2)),
                .backdrop(name: "Blue", id: 915003, innerColor: 0x4f8ac3, outerColor: 0x22396f, patternColor: 0xa8d8ff, textColor: 0xffffff, rarity: .permille(2)),
                .backdrop(name: "Gold", id: 915004, innerColor: 0xac792d, outerColor: 0x563623, patternColor: 0xffdb9f, textColor: 0xffffff, rarity: .permille(2))
            ]
            if let custom {
                guard let result = custom.attributes(account: self.context.account) else { return nil }
                return (previews + patterns + backdrops, result)
            }
            if isSundae {
                let result: StarGift.UniqueGift.Attribute = .model(name: "Cosmic Cream", file: model, rarity: .permille(1), crafted: false)
                let symbol: StarGift.UniqueGift.Attribute = .pattern(name: "Spark", file: spark, rarity: .permille(2))
                return (previews + patterns + backdrops, [result, symbol, black])
            }
            if isPin {
                let modelAttribute: StarGift.UniqueGift.Attribute = .model(name: "Redo Flight", file: model, rarity: .permille(1), crafted: false)
                let symbol: StarGift.UniqueGift.Attribute = .pattern(name: "Spark", file: spark, rarity: .permille(5))
                let backdrop: StarGift.UniqueGift.Attribute = .backdrop(name: "Black", id: 915355, innerColor: 0x191919, outerColor: 0x000000, patternColor: 0x494949, textColor: 0xffffff, rarity: .permille(10))
                return (previews + patterns + backdrops, [modelAttribute, symbol, backdrop])
            }
            let result: StarGift.UniqueGift.Attribute = .model(name: isChampagne ? "Shampo Love" : (isBox ? "Christmas box" : "Lucky heart"), file: model, rarity: .permille(isChampagne ? 5 : (isBox ? 1 : 2)), crafted: false)
            return (previews + patterns + backdrops, [result, hearts, black])
        }"""
)
replace(
    "                    if arguments.canUpgrade || arguments.upgradeStars != nil || arguments.prepaidUpgradeHash != nil {",
    """                    let isLocalHeart = arguments.reference == nil && GlassgramLocalStarGiftStore.hasCustomUpgrade(gift, accountId: context.account.peerId)
                    if !isLocalHeart && (arguments.canUpgrade || arguments.upgradeStars != nil || arguments.prepaidUpgradeHash != nil) {"""
)
replace(
    "            self.giftVariantsDisposable.set((self.context.engine.payments.getStarGiftUpgradeAttributes(giftId: gift.giftId)",
    """            if let result = self.glassgramHeartResult, let preview = self.upgradePreview {
                let attributes = preview.attributes + result.filter { !preview.attributes.contains($0) }
                let variantsController = self.context.sharedContext.makeGiftUpgradeVariantsScreen(
                    context: self.context,
                    gift: gift,
                    crafted: false,
                    attributes: attributes,
                    selectedAttributes: selectedAttributes,
                    focusedAttribute: attribute
                )
                controller.push(variantsController)
                return
            }
            self.giftVariantsDisposable.set((self.context.engine.payments.getStarGiftUpgradeAttributes(giftId: gift.giftId)"""
)
replace(
    "public class GiftViewScreen: ViewControllerComponentContainer {",
    """private struct GlassgramHeartVariantIcon: Component {
    let image: UIImage

    static func == (lhs: Self, rhs: Self) -> Bool {
        return lhs.image === rhs.image
    }

    func makeView() -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        return view
    }

    func update(view: UIImageView, availableSize: CGSize, state: EmptyComponentState, environment: Environment<Empty>, transition: ComponentTransition) -> CGSize {
        view.image = self.image
        return CGSize(width: 19, height: 19)
    }
}

public class GiftViewScreen: ViewControllerComponentContainer {"""
)
for index in range(1, 4):
    old = f'AnyComponentWithIdentity(id: "icon{index}", component: AnyComponent('
    start = text.index(old)
    end = text.index('                                    )),', start)
    content = text[start:end]
    if f'subject: variant{index}' not in content:
        raise RuntimeError(f"{source}: expected gift variant {index}")
    content = content.replace(old, f'AnyComponentWithIdentity(id: "icon{index}", component: (state.glassgramHeartResult == nil ? nil : GiftCompositionComponent.glassgramHeartPreview(id: state.glassgramPreviewIdBase - {index - 1})).map {{ AnyComponent(GlassgramHeartVariantIcon(image: $0)) }} ?? AnyComponent(')
    text = text[:start] + content + text[end:]
replace("import TelegramCore\n", "import TelegramCore\nimport GZip\nimport LottieBinding\n")
replace('                        giftTitle = "\\(uniqueGift.title) #\\(formatCollectibleNumber(uniqueGift.number, dateTimeFormat: environment.dateTimeFormat))"', '                        giftTitle = uniqueGift.slug.hasPrefix("glassgram-seasonal-") ? uniqueGift.title : "\\(uniqueGift.title) #\\(formatCollectibleNumber(uniqueGift.number, dateTimeFormat: environment.dateTimeFormat))"')
replace('                    titleString = uniqueGift.title + " **#\\(formatCollectibleNumber(uniqueGift.number, dateTimeFormat: environment.dateTimeFormat))**"', '                    titleString = (uniqueGift.slug.hasPrefix("glassgram-seasonal-") || state.justUpgraded) ? uniqueGift.title : uniqueGift.title + " **#\\(formatCollectibleNumber(uniqueGift.number, dateTimeFormat: environment.dateTimeFormat))**"')
replace('                    tableItems.insert(.init(\n                        id: "availability",\n                        title: strings.Gift_Unique_Availability,\n                        component: AnyComponent(\n                            MultilineTextComponent(text: .plain(NSAttributedString(string: strings.Gift_Unique_Issued("\\(issuedString)/\\(totalString)").string, font: tableFont, textColor: tableTextColor)))\n                        )\n                    ), at: hasOriginalInfo ? tableItems.count - 1 : tableItems.count)', '                    if !uniqueGift.slug.hasPrefix("glassgram-seasonal-") && !uniqueGift.slug.hasPrefix(GlassgramLocalStarGiftStore.sundaeCraftPrefix) {\n                        tableItems.insert(.init(\n                            id: "availability",\n                            title: strings.Gift_Unique_Availability,\n                            component: AnyComponent(\n                                MultilineTextComponent(text: .plain(NSAttributedString(string: strings.Gift_Unique_Issued("\\(issuedString)/\\(totalString)").string, font: tableFont, textColor: tableTextColor)))\n                            )\n                        ), at: hasOriginalInfo ? tableItems.count - 1 : tableItems.count)\n                    }')
replace('                                if peer.id == component.context.account.peerId, peer.isPremium {', '                                let showsProfileStatus = (controller() as? GiftViewScreen)?.glassgramShowsProfileOwner == true\n                                    || uniqueGift.slug.hasPrefix("glassgram-craft-") || uniqueGift.slug.hasPrefix("glassgram-upgrade-")\n                                if peer.isPremium && (peer.id == component.context.account.peerId || (showsProfileStatus && peer.emojiStatus != nil)) {')
replace('                    if !"".isEmpty, state.justUpgraded {', '                    if state.justUpgraded, uniqueGift?.slug.hasPrefix("glassgram-seasonal-") == false {')
source.write_text(text, encoding="utf-8", newline="\n")

source = checkout / "submodules/TelegramUI/Components/Gifts/GiftViewScreen/BUILD"
text = source.read_text(encoding="utf-8")
replace('        "//submodules/TelegramCore",\n', '        "//submodules/TelegramCore",\n        "//submodules/GZip",\n        "//submodules/LottieBinding",\n')
source.write_text(text, encoding="utf-8", newline="\n")

source = checkout / "submodules/TelegramUI/Components/Gifts/GiftAnimationComponent/Sources/GiftCompositionComponent.swift"
text = source.read_text(encoding="utf-8")
for attribute in ("Pattern", "Backdrop"):
    old = f"while random{attribute}Index == previous{attribute}Index && !self.preview{attribute}s.isEmpty"
    if text.count(old) != 2:
        raise RuntimeError(f"{source}: expected two transitions for {attribute}")
    text = text.replace(old, f"while random{attribute}Index == previous{attribute}Index && self.preview{attribute}s.count > 1")
replace(
    "public final class GiftCompositionComponent: Component {",
    """public final class GiftCompositionComponent: Component {
    private final class GlassgramPreviewAsset {
        let image: UIImage
        let url: URL

        init?(image: UIImage, animationData: Data) {
            self.image = image
            self.url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("json")
            do {
                try animationData.write(to: self.url, options: .atomic)
            } catch {
                return nil
            }
        }

        deinit {
            try? FileManager.default.removeItem(at: self.url)
        }
    }

    private static let glassgramHeartPreviews = NSCache<NSNumber, GlassgramPreviewAsset>()

    public static func glassgramSetHeartPreview(_ image: UIImage, animationData: Data, id: Int64) {
        guard let asset = GlassgramPreviewAsset(image: image, animationData: animationData) else { return }
        self.glassgramHeartPreviews.setObject(asset, forKey: NSNumber(value: id))
    }

    public static func glassgramHeartPreview(id: Int64) -> UIImage? {
        return self.glassgramHeartPreviews.object(forKey: NSNumber(value: id))?.image
    }

    private static func glassgramPreviewSource(
        file: TelegramMediaFile, account: Account, node: AnimatedStickerNode, size: CGSize
    ) -> AnimatedStickerNodeSource {
        guard let asset = self.glassgramHeartPreviews.object(forKey: NSNumber(value: file.fileId.id)) else {
            return AnimatedStickerResourceSource(account: account, resource: file.resource, isVideo: file.isVideoSticker)
        }
        let fallback = UIImageView(image: asset.image)
        fallback.frame = CGRect(origin: .zero, size: size)
        fallback.contentMode = .scaleAspectFit
        fallback.isUserInteractionEnabled = false
        node.view.addSubview(fallback)
        node.started = { [weak fallback] in
            withExtendedLifetime(asset) {
                fallback?.removeFromSuperview()
            }
        }
        node.autoplay = true
        return AnimatedStickerNodeLocalFileSource(name: asset.url.path)
    }

"""
)
old_preview_source = "source: AnimatedStickerResourceSource(account: self.component!.context.account, resource: file.resource, isVideo: file.isVideoSticker),"
assert text.count(old_preview_source) == 2, source
text = text.replace(old_preview_source, "source: GiftCompositionComponent.glassgramPreviewSource(file: file, account: self.component!.context.account, node: node, size: iconSize),")
replace(
    "node: node, size: iconSize),\n                width: Int(geom.iconSize.width",
    "node: node, size: geom.iconSize),\n                width: Int(geom.iconSize.width"
)
replace(
    "node.setup(source: AnimatedStickerResourceSource(account: component.context.account, resource: file.resource, isVideo: file.isVideoSticker),",
    "node.setup(source: GiftCompositionComponent.glassgramPreviewSource(file: file, account: component.context.account, node: node, size: iconSize),"
)
replace(
    "            wrapper.addSubview(host)",
    "            wrapper.addSubview(host)\n            node.playbackMode = .loop\n            node.visibility = true\n            node.playLoop()"
)
replace(
    "                playbackMode: loop ? .loop : .once,",
    "                playbackMode: (loop || GiftCompositionComponent.glassgramHeartPreview(id: file.fileId.id) != nil) ? .loop : .once,"
)
replace(
    "if loop { node.playLoop() } else { node.playOnce() }",
    "if loop || GiftCompositionComponent.glassgramHeartPreview(id: file.fileId.id) != nil { node.playLoop() } else { node.playOnce() }"
)
replace(
    """                if i < 4 {
                    node.playOnce();
                }""",
    """                if GiftCompositionComponent.glassgramHeartPreview(id: file.fileId.id) != nil || (i == 0 && (file.fileId.id == -915005 || [-915045, -915055].contains(file.fileId.id))) {
                    node.playbackMode = .loop
                    node.playLoop()
                } else if i < 4 {
                    node.playOnce()
                }"""
)
replace(
    "            case let .unique(previewAttributesOpt, gift):",
    """            case let .unique(previewAttributesOpt, gift):
                loop = gift.slug.hasPrefix("glassgram-upgrade-heart-") || gift.attributes.contains {
                    if case let .model(_, file, _, _) = $0 { return [-915045, -915055, -915375].contains(file.fileId.id) }
                    return false
                }"""
)
source.write_text(text, encoding="utf-8", newline="\n")


source = craft_sources / "CraftTableComponent.swift"
text = source.read_text(encoding="utf-8")
replace(
    "            for index in 0 ..< 4 {",
    """            let isFigure = component.gifts[0]?.gift.slug.hasPrefix("glassgram-outfit-") == true
            for index in 0 ..< 4 {"""
)
replace(
    "                    stickerViews.append(itemView)",
    """                    itemView.isHidden = isFigure && index >= GlassgramLocalStarGiftStore.figureIngredientCount
                    stickerViews.append(itemView)"""
)
replace('transition.setAlpha(view: self.addIcon, alpha: component.isCrafting ? 0.0 : 1.0)', 'transition.setAlpha(view: self.addIcon, alpha: component.gift == nil && !component.isCrafting ? 1.0 : 0.0)')
source.write_text(text, encoding="utf-8", newline="\n")
