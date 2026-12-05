import re
import shutil
import sys
from pathlib import Path

checkout, assets = map(Path, sys.argv[1:3])
source = checkout / "submodules/TelegramUI/Components/Chat/ChatMessageGiftBubbleContentNode/Sources/ChatMessageGiftBubbleContentNode.swift"
text = source.read_text(encoding="utf-8")
def replace(before, after):
    global text
    if text.count(before) != 1:
        raise RuntimeError(f"{source}: expected exactly one occurrence of {before!r}")
    text = text.replace(before, after, 1)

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
    "                var animationFile: TelegramMediaFile?\n                var glassgramHolidayModel: String? = nil\n                var glassgramLocalGift = false\n"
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
                                if glassgramLocalGift || (incoming && !isChannelGift && !item.presentationData.isPreview && !isRefunded && isReceivedFromAnotherUser) {
                                    glassgramHolidayModel = holidayModel
                                }
                                if isSelfGift {
"""
)
replace(
    "                            if let displayedAnimationFile {\n",
    """                            if let glassgramHolidayModel {
                                animationSourceId = glassgramHolidayModel
                            } else if let displayedAnimationFile {
"""
)
replace(
    "                                if let file = displayedAnimationFile {\n",
    """                                if let glassgramHolidayModel {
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
    "    private let animationNode: AnimatedStickerNode\n    private var glassgramLocalGift = false\n"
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
            text: "Этот подарок показан в локальном режиме.",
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
                    if useSnow {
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
start = text.index(send)
intercept = """        let localGiftWords = textInputPanelNode.inputTextState.inputText.string.split(maxSplits: 2, whereSeparator: { $0.isWhitespace })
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


profile_sources = checkout / "submodules/TelegramUI/Components/PeerInfo/PeerInfoScreen/Sources"
source = profile_sources / "PeerInfoScreen.swift"
text = source.read_text(encoding="utf-8")
start = "            let items = self.isSettings ? settingsItems("
replace(start, start.replace("let items", "var items"))
start = text.index("            var items = self.isSettings ? settingsItems(")
end = text.index("\n", start)
profile_entry = """
            if self.isMyProfile && self.peerId == self.context.account.peerId {
                let collectionItem = PeerInfoScreenActionItem(id: "glassgramLocalGifts", text: "Добавить подарки по ссылке") { [weak self] in
                    guard let self, let controller = self.controller else { return }
                    let collection = GlassgramLocalGiftCollectionController(context: self.context)
                    let navigation = UINavigationController(rootViewController: collection)
                    navigation.modalPresentationStyle = .pageSheet
                    controller.present(navigation, animated: true)
                }
                items.insert((AnyHashable("glassgramLocalGifts"), [collectionItem]), at: 0)
            }
"""
text = text[:end + 1] + profile_entry + text[end + 1:]
source.write_text(text, encoding="utf-8", newline="\n")
(profile_sources / "GlassgramLocalGiftCollectionController.swift").write_text(
    (assets / "local-profile-gifts.swift").read_text(encoding="utf-8-sig"),
    encoding="utf-8", newline="\n"
)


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
        if peerId == context.account.peerId, !canSelect {
            self.addSubview(self.glassgramCraftBar)
            self.glassgramCraftBar.addArrangedSubview(self.glassgramCraftToggle)
            self.glassgramCraftBar.addArrangedSubview(self.glassgramCraftStart)
            self.glassgramCraftBar.spacing = 12
            self.glassgramCraftBar.distribution = .fillEqually
            self.glassgramCraftToggle.addTarget(self, action: #selector(self.glassgramToggleCraftSelection), for: .touchUpInside)
            self.glassgramCraftStart.addTarget(self, action: #selector(self.glassgramCraftSelectedGifts), for: .touchUpInside)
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

    private let glassgramCraftBar = UIStackView()
    private let glassgramCraftToggle = UIButton(type: .system)
    private let glassgramCraftStart = UIButton(type: .system)
    private var glassgramSelectingCraft = false
    private var glassgramSelectedSlugs = Set<String>()

    @objc private func glassgramToggleCraftSelection() {
        self.glassgramSelectingCraft.toggle()
        self.glassgramSelectedSlugs.removeAll()
        self.onContentUpdated()
    }

    @objc private func glassgramCraftSelectedGifts() {
        let inputs = self.glassgramLocalProfileGifts().compactMap { item -> StarGift.UniqueGift? in
            guard case let .unique(gift) = item.gift, self.glassgramSelectedSlugs.contains(gift.slug),
                  (gift.craftChancePermille ?? 0) > 0 else { return nil }
            return gift
        }
        guard (1...4).contains(inputs.count), Set(inputs.map { $0.giftId }).count == 1,
              let parent = self.parentController else { return }
        let controller = GlassgramProfileCraftController(context: self.context, inputs: inputs)
        controller.modalPresentationStyle = .pageSheet
        if let sheet = controller.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        self.glassgramSelectingCraft = false
        self.glassgramSelectedSlugs.removeAll()
        self.onContentUpdated()
        parent.present(controller, animated: true)
    }

    private func glassgramSelectCraftGift(_ gift: StarGift.UniqueGift) {
        guard (gift.craftChancePermille ?? 0) > 0 else {
            self.glassgramCraftNotice("Этот подарок недоступен для крафта.")
            return
        }
        if self.glassgramSelectedSlugs.contains(gift.slug) {
            self.glassgramSelectedSlugs.remove(gift.slug)
        } else {
            let selected = self.glassgramLocalProfileGifts().compactMap { item -> StarGift.UniqueGift? in
                guard case let .unique(value) = item.gift, self.glassgramSelectedSlugs.contains(value.slug) else { return nil }
                return value
            }
            guard selected.allSatisfy({ $0.giftId == gift.giftId }) else {
                self.glassgramCraftNotice("Выбери подарки из одной коллекции.")
                return
            }
            guard self.glassgramSelectedSlugs.count < 4 else {
                self.glassgramCraftNotice("За один раз можно выбрать до четырёх подарков.")
                return
            }
            self.glassgramSelectedSlugs.insert(gift.slug)
        }
        self.onContentUpdated()
    }

    private func glassgramCraftNotice(_ message: String) {
        let alert = UIAlertController(title: "Локальный крафт", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        self.parentController?.present(alert, animated: true)
    }

    @objc private func glassgramRefreshGiftGrid() {
        self.onContentUpdated()
    }

    private func glassgramLocalProfileGifts() -> [ProfileGiftsContext.State.StarGift] {
        guard self.peerId == self.context.account.peerId,
              !self.canSelect, !self.isCollection, !self.isReordering,
              self.profileGifts.currentState?.filter == .All,
              let data = UserDefaults.standard.data(forKey: "glassgram.localGiftCollection.\\(self.context.account.peerId.toInt64())"),
              let entries = try? JSONDecoder().decode([StarGift.UniqueGift].self, from: data) else {
            return []
        }
        return entries.map { gift in
            ProfileGiftsContext.State.StarGift(
                gift: .unique(gift), reference: nil, fromPeer: nil, date: 0,
                text: nil, entities: nil, nameHidden: false, savedToProfile: true,
                pinnedToTop: false, convertStars: nil, canUpgrade: false, canExportDate: nil,
                upgradeStars: nil, transferStars: nil, canTransferDate: nil, canResaleDate: nil,
                collectionIds: nil, prepaidUpgradeHash: nil, upgradeSeparate: false,
                dropOriginalDetailsStars: nil, number: gift.number, isRefunded: false, canCraftAt: nil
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
        let starsProducts = serverGifts + localGifts
        self.glassgramCraftBar.isHidden = localGifts.isEmpty
        self.glassgramCraftBar.frame = CGRect(x: 16, y: topInset, width: max(0, params.size.width - 32), height: 40)
        self.glassgramCraftToggle.setTitle(self.glassgramSelectingCraft ? "Отмена" : "Выбрать для крафта", for: .normal)
        self.glassgramCraftStart.isHidden = !self.glassgramSelectingCraft
        self.glassgramCraftStart.isEnabled = !self.glassgramSelectedSlugs.isEmpty
        self.glassgramCraftStart.setTitle("Крафт (\\(self.glassgramSelectedSlugs.count))", for: .normal)
        let glassgramCraftBarHeight: CGFloat = localGifts.isEmpty ? 0 : 44
"""
)
replace(
    """        for product in starsProducts {
            var isVisible = false
""",
    """        for product in starsProducts {
            let isLocalGift = Int(index) >= serverGifts.count
            var isVisible = false
"""
)
replace(
    '                let stableId = product.reference?.stringValue ?? "\\(index)"\n',
    '                let stableId = isLocalGift ? "glassgram-local" : (product.reference?.stringValue ?? "\\(index)")\n'
)
replace(
    """                                if self.canSelect {
                                    if self.selectedItemIds.contains(itemReferenceId) {
""",
    """                                if isLocalGift {
                                    if case let .unique(gift) = product.gift {
                                        if self.glassgramSelectingCraft {
                                            self.glassgramSelectCraftGift(gift)
                                            return
                                        }
                                        let alert = UIAlertController(
                                            title: "\\(gift.title) #\\(gift.number)", message: "Локальный подарок",
                                            preferredStyle: .alert
                                        )
                                        alert.addAction(UIAlertAction(title: "ОК", style: .default))
                                        self.parentController?.present(alert, animated: true)
                                    }
                                    return
                                }
                                if self.canSelect {
                                    if self.selectedItemIds.contains(itemReferenceId) {
"""
)
replace("contextAction: self.isReordering || self.canSelect ? nil", "contextAction: isLocalGift || self.isReordering || self.canSelect ? nil")
replace(
    "        var itemFrame = CGRect(origin: CGPoint(x: itemsSideInset, y: topInset), size: starsOptionSize)\n",
    "        var itemFrame = CGRect(origin: CGPoint(x: itemsSideInset, y: topInset + glassgramCraftBarHeight), size: starsOptionSize)\n"
)
replace("- optionSpacing + topInset + 16.0", "- optionSpacing + topInset + glassgramCraftBarHeight + 16.0")
replace(
    "                            isSelected: self.selectedItemIds.contains(itemReferenceId),\n",
    """                            isSelected: glassgramLocalSlug.map { self.glassgramSelectedSlugs.contains($0) } ?? self.selectedItemIds.contains(itemReferenceId),
"""
)
replace(
    '                let itemReferenceId = product.reference?.stringValue ?? ""\n',
    """                let itemReferenceId = product.reference?.stringValue ?? ""
                let glassgramLocalSlug: String?
                if isLocalGift, case let .unique(gift) = product.gift {
                    glassgramLocalSlug = gift.slug
                } else {
                    glassgramLocalSlug = nil
                }
"""
)
replace(
    "                            mode: self.canSelect && !isAdded ? .select : .profile,\n",
    "                            mode: (self.canSelect && !isAdded) || (isLocalGift && self.glassgramSelectingCraft) ? .select : .profile,\n"
)
source.write_text(text, encoding="utf-8", newline="\n")


visual_build = source.parent.parent / "BUILD"
build_text = visual_build.read_text(encoding="utf-8")
existing_dependency = '        "//submodules/TelegramUI/Components/Gifts/GiftItemComponent",\n'
assert build_text.count(existing_dependency) == 1
dependencies = [
    "//submodules/TelegramUI/Components/Gifts/GiftCraftScreen",
    "//submodules/TextFormat",
]
visual_build.write_text(
    build_text.replace(existing_dependency, existing_dependency + "".join(
        f'        "{dependency}",\n' for dependency in dependencies if f'"{dependency}"' not in build_text
    ), 1),
    encoding="utf-8", newline="\n"
)
(source.parent / "GlassgramProfileCraftController.swift").write_text(
    (assets / "profile-craft-controller.swift").read_text(encoding="utf-8-sig"),
    encoding="utf-8", newline="\n"
)
craft_sources = checkout / "submodules/TelegramUI/Components/Gifts/GiftCraftScreen/Sources"
(craft_sources / "GlassgramCraftCubeView.swift").write_text(
    (assets / "local-craft-cube.swift").read_text(encoding="utf-8-sig"),
    encoding="utf-8", newline="\n"
)
