import re
import sys
from pathlib import Path


root = Path(sys.argv[1]) / "submodules/TelegramUI"


def patch(relative_path, replacements):
    source = root / relative_path
    content = source.read_text(encoding="utf-8")
    for before, after in replacements:
        pattern = re.escape(before).replace("\\\n\\\n", "\\n[ \\t]*\\n")
        matches = list(re.finditer(pattern, content))
        if len(matches) != 1:
            raise RuntimeError(f"{source}: expected exactly one occurrence of {before!r}")
        match = matches[0]
        content = content[:match.start()] + after + content[match.end():]
    source.write_text(content, encoding="utf-8", newline="\n")


patch("Sources/Chat/ChatControllerOpenMessageContextMenu.swift", [
    (
        """                case let .list(itemList):
                    if itemList.isEmpty {""",
        """                case let .list(itemList):
                    var itemList = itemList
                    if let post = messages.first,
                       post.id.namespace == Namespaces.Message.Cloud,
                       post.adAttribute == nil,
                       !post.media.contains(where: { $0 is TelegramMediaAction }),
                       mergedMessageReactions(attributes: post.attributes, isTags: false)?.reactions.contains(where: { $0.value == .stars }) != true,
                       let channel = post.peers[post.id.peerId] as? TelegramChannel,
                       case .broadcast = channel.info,
                       let peer {
                        itemList.insert(.action(ContextMenuActionItem(
                            text: "Звёзды на устройстве",
                            icon: { theme in
                                return generateTintedImage(image: UIImage(systemName: "star"), color: theme.contextMenu.primaryColor)
                            },
                            action: { [weak self] controller, _ in
                                controller?.dismiss(result: .dismissWithoutContent, completion: { [weak self] in
                                    self?.openGlassgramPostStars(message: EngineMessage(post), sender: peer, recipient: EnginePeer(channel))
                                })
                            }
                        )), at: 0)
                        actions.content = .list(itemList)
                    }
                    if itemList.isEmpty {""",
    ),
])

patch("Sources/ChatControllerOpenMessageReactionContextMenu.swift", [
    ("import ChatSendStarsScreen\n", "import ChatSendStarsScreen\nimport StarsTransactionsScreen\n"),
    (
        "    func openMessageSendStarsScreen(message: EngineMessage) {",
        """    func openGlassgramPostStars(message: EngineMessage, sender: EnginePeer, recipient: EnginePeer) {
        let accountId = self.context.account.peerId.toInt64()
        let postId = message.id
        let postKey = "\\(postId.peerId.toInt64()):\\(postId.namespace):\\(postId.id)"
        let destination = "\\(recipient.compactDisplayTitle) · #\\(postId.id)"
        let postState = GlassgramDemoStarsController.postState(accountId: accountId, postKey: postKey)
        let initialData = ChatSendStarsScreen.glassgramPostData(
            id: postId, sender: sender, recipient: recipient,
            balance: postState.balance, total: postState.total,
            topUp: { [weak self] in
                let wallet = GlassgramDemoStarsController(accountId: accountId, startWithPurchase: true)
                self?.present(UINavigationController(rootViewController: wallet), animated: true)
            },
            apply: { [weak self] amount in
                guard let self, GlassgramDemoStarsController.supportPost(accountId: accountId, postKey: postKey, destination: destination, amount: amount) else {
                    return false
                }
                self.chatDisplayNode.historyNode.requestMessageUpdate(postId)
                return true
            }
        )
        self.push(ChatSendStarsScreen(context: self.context, initialData: initialData))
    }

    func openMessageSendStarsScreen(message: EngineMessage) {""",
    ),
    (
        "topPeers: reactionsAttribute?.topPeers ?? [], completion: { [weak self] amount, privacy, isBecomingTop, transitionOut in",
        """topPeers: reactionsAttribute?.topPeers ?? [], openOnDevice: { [weak self] sender, recipient in
                self?.openGlassgramPostStars(message: message, sender: sender, recipient: recipient)
            }, completion: { [weak self] amount, privacy, isBecomingTop, transitionOut in""",
    ),
])

patch("Components/Stars/StarsBalanceOverlayComponent/Sources/StarsBalanceOverlayComponent.swift", [
    ("    private let action: () -> Void\n", "    private let action: () -> Void\n    private let onDeviceStars: Int64?\n"),
    (
        "        tonBalance: Signal<Int64, NoError>? = nil,\n        action:",
        "        tonBalance: Signal<Int64, NoError>? = nil,\n        onDeviceStars: Int64? = nil,\n        action:",
    ),
    (
        "        self.action = action\n",
        "        self.action = action\n        self.onDeviceStars = onDeviceStars\n",
    ),
    ("        if lhs.currency != rhs.currency {", "        if lhs.currency != rhs.currency || lhs.onDeviceStars != rhs.onDeviceStars {"),
    (
        "            if self.balanceDisposable == nil {\n                if component.peerId",
        "            if component.onDeviceStars != nil {\n                self.balanceDisposable?.dispose()\n                self.balanceDisposable = nil\n            } else if self.balanceDisposable == nil {\n                if component.peerId",
    ),
    (
        "            let balance = presentationStringsFormattedNumber(Int32(self.starsBalance), presentationData.dateTimeFormat.groupingSeparator)",
        """            let balance = component.onDeviceStars.map {
                NumberFormatter.localizedString(from: NSNumber(value: $0), number: .decimal)
            } ?? presentationStringsFormattedNumber(Int32(clamping: self.starsBalance), presentationData.dateTimeFormat.groupingSeparator)""",
    ),
    (
        "            if component.peerId == component.context.account.peerId {\n                let balanceString:",
        """            if component.onDeviceStars != nil {
                rawString = "На устройстве **⭐️\\(balance)**"
            } else if component.peerId == component.context.account.peerId {
                let balanceString:""",
    ),
    (
        "string: presentationData.strings.StarsBalance_GetMoreStars, font:",
        'string: component.onDeviceStars == nil ? presentationData.strings.StarsBalance_GetMoreStars : "Пополнить >", font:',
    ),
])

patch("Components/Chat/ChatSendStarsScreen/Sources/ChatSendStarsScreen.swift", [
    (
        "            if !isOnlyDisplay {\n                let balanceSize = self.balanceOverlay.update(",
        "            let isGlassgramPost = component.initialData.glassgramApply != nil\n"
        "            if !isOnlyDisplay {\n                let balanceSize = self.balanceOverlay.update(",
    ),
    (
        "                            currency: .stars,\n                            action: { [weak self] in",
        """                            currency: .stars,
                            onDeviceStars: component.initialData.glassgramBalance,
                            action: { [weak self] in
                                if let topUp = component.initialData.glassgramTopUp {
                                    self?.environment?.controller()?.dismiss(completion: topUp)
                                    return
                                }""",
    ),
    (
        "                    self.amount = Amount(realValue: max(reactData.minAmount, 50),",
        "                    let defaultAmount = component.initialData.glassgramBalance.map { Int(max(1, min(50, $0))) } ?? 50\n"
        "                    self.amount = Amount(realValue: max(reactData.minAmount, defaultAmount),",
    ),
    (
        "                    case .message:\n                        self.channelsForPublicReactionDisposable",
        "                    case .message where isGlassgramPost:\n                        break\n"
        "                    case .message:\n                        self.channelsForPublicReactionDisposable",
    ),
    (
        "                if let starsContext = component.context.starsContext {\n                    self.balanceDisposable",
        "                if !isGlassgramPost, let starsContext = component.context.starsContext {\n                    self.balanceDisposable",
    ),
    (
        "                titleText = environment.strings.SendStarReactions_Title\n",
        '                titleText = isGlassgramPost ? "Звёзды на устройстве" : environment.strings.SendStarReactions_Title\n',
    ),
    (
        "                    if let currentSentAmount = reactData.currentSentAmount {\n                        text = environment.strings.SendStarReactions_TextSentStars",
        """                    if let total = component.initialData.glassgramTotal {
                        let formatted = NumberFormatter.localizedString(from: NSNumber(value: total), number: .decimal)
                        text = "Добавлено на устройстве · **\\(formatted) ★**"
                    } else if let currentSentAmount = reactData.currentSentAmount {
                        text = environment.strings.SendStarReactions_TextSentStars""",
    ),
    (
        "string: environment.strings.SendStarReactions_SectionTop, font:",
        'string: isGlassgramPost ? "Предпросмотр реакции" : environment.strings.SendStarReactions_SectionTop, font:',
    ),
    (
        "                    if self.didChangeAmount {\n                        myCountAddition",
        "                    if self.didChangeAmount || isGlassgramPost {\n                        myCountAddition",
    ),
    (
        "                        let itemCountString = presentationStringsFormattedNumber(Int32(topPeer.count), environment.dateTimeFormat.groupingSeparator)",
        """                        let itemCountString = isGlassgramPost
                            ? NumberFormatter.localizedString(from: NSNumber(value: topPeer.count), number: .decimal)
                            : presentationStringsFormattedNumber(Int32(topPeer.count), environment.dateTimeFormat.groupingSeparator)""",
    ),
    (
        "                                    guard let self, let component = self.component, let peer = topPeer.peer else {",
        "                                    guard !isGlassgramPost, let self, let component = self.component, let peer = topPeer.peer else {",
    ),
    (
        "string: environment.strings.SendStarReactions_ShowMyselfInTop, font:",
        'string: isGlassgramPost ? "Показывать аватар в предпросмотре" : environment.strings.SendStarReactions_ShowMyselfInTop, font:',
    ),
    (
        "                                if reactData.myTopPeer != nil {",
        "                                if !isGlassgramPost && reactData.myTopPeer != nil {",
    ),
    (
        "                if isOnlyDisplay {\n                    buttonString",
        """                if isGlassgramPost {
                    buttonString = "Добавить #\\(self.amount.realValue)"
                } else if isOnlyDisplay {
                    buttonString""",
    ),
    (
        """                    isEnabled: true,
                    displaysProgress: false,
                    action: { [weak self] in
                        guard let self, let component = self.component else {
                            return
                        }

                        switch component.initialData.subjectInitialData {""",
        """                    isEnabled: !isGlassgramPost || Int64(self.amount.realValue) <= (component.initialData.glassgramBalance ?? 0),
                    displaysProgress: false,
                    action: { [weak self] in
                        guard let self, let component = self.component else {
                            return
                        }
                        if let apply = component.initialData.glassgramApply {
                            if apply(Int64(self.amount.realValue)) {
                                self.environment?.controller()?.dismiss()
                            }
                            return
                        }

                        switch component.initialData.subjectInitialData {""",
    ),
    (
        "text: .markdown(text: isOnlyDisplay ? environment.strings.SendStarReactions_OwnLiveStreamInfoText : environment.strings.SendStarReactions_TermsOfServiceFooter,",
        """text: .markdown(text: reactionFooterText,""",
    ),
    (
        """            var buttonDescriptionTextSize: CGSize?
            if case .react = component.initialData.subjectInitialData {""",
        """            var buttonDescriptionTextSize: CGSize?
            if case .react = component.initialData.subjectInitialData {
                let reactionFooterText: String
                if let balance = component.initialData.glassgramBalance {
                    reactionFooterText = balance > 0 ? "Реакция видна только на этом устройстве." : "Пополните баланс на устройстве."
                } else if component.initialData.glassgramOpenOnDevice != nil {
                    reactionFooterText = "[Звёзды на устройстве](glassgram-stars)\\n\\n" + environment.strings.SendStarReactions_TermsOfServiceFooter
                } else {
                    reactionFooterText = isOnlyDisplay ? environment.strings.SendStarReactions_OwnLiveStreamInfoText : environment.strings.SendStarReactions_TermsOfServiceFooter
                }""",
    ),
    (
        """                        tapAction: { [weak self] attributes, _ in
                            if let controller = self?.environment?.controller(),""",
        """                        tapAction: { [weak self] attributes, _ in
                            if let controller = self?.environment?.controller(),
                               attributes[NSAttributedString.Key(rawValue: TelegramTextAttributes.URL)] as? String == "glassgram-stars",
                               let open = component.initialData.glassgramOpenOnDevice {
                                controller.dismiss(completion: open)
                                return
                            }
                            if let controller = self?.environment?.controller(),""",
    ),
    (
        """        fileprivate let balance: StarsAmount?

        fileprivate init(
            subjectInitialData: SubjectInitialData,
            balance: StarsAmount?
        ) {
            self.subjectInitialData = subjectInitialData
            self.balance = balance
        }""",
        """        fileprivate let balance: StarsAmount?
        fileprivate let glassgramBalance: Int64?
        fileprivate let glassgramTotal: Int64?
        fileprivate let glassgramTopUp: (() -> Void)?
        fileprivate let glassgramApply: ((Int64) -> Bool)?
        fileprivate let glassgramOpenOnDevice: (() -> Void)?

        fileprivate init(
            subjectInitialData: SubjectInitialData,
            balance: StarsAmount?,
            glassgramBalance: Int64? = nil,
            glassgramTotal: Int64? = nil,
            glassgramTopUp: (() -> Void)? = nil,
            glassgramApply: ((Int64) -> Bool)? = nil,
            glassgramOpenOnDevice: (() -> Void)? = nil
        ) {
            self.subjectInitialData = subjectInitialData
            self.balance = balance
            self.glassgramBalance = glassgramBalance
            self.glassgramTotal = glassgramTotal
            self.glassgramTopUp = glassgramTopUp
            self.glassgramApply = glassgramApply
            self.glassgramOpenOnDevice = glassgramOpenOnDevice
        }""",
    ),
    (
        "    public static func initialData(context: AccountContext,",
        """    public static func glassgramPostData(id: EngineMessage.Id, sender: EnginePeer, recipient: EnginePeer, balance: Int64, total: Int64, topUp: @escaping () -> Void, apply: @escaping (Int64) -> Bool) -> InitialData {
        let maxAmount = 10_000
        let previewBase = min(Int(clamping: total), Int.max - maxAmount)
        let previewPeer = TopPeer(randomIndex: -1, peer: sender, isMy: true, count: previewBase)
        return InitialData(
            subjectInitialData: .react(SubjectInitialData.React(
                peer: recipient, myPeer: sender, defaultPrivacyPeer: .account, channelsForPublicReaction: [],
                reactSubject: .message(id), currentSentAmount: previewBase, topPeers: [previewPeer], myTopPeer: previewPeer,
                minAmount: 1, maxAmount: maxAmount, completion: { _, _, _, _ in }
            )),
            balance: nil, glassgramBalance: balance, glassgramTotal: total, glassgramTopUp: topUp, glassgramApply: apply
        )
    }

    public static func initialData(context: AccountContext,""",
    ),
    (
        "topPeers: [ReactionsMessageAttribute.TopPeer], completion: @escaping",
        "topPeers: [ReactionsMessageAttribute.TopPeer], openOnDevice: ((EnginePeer, EnginePeer) -> Void)? = nil, completion: @escaping",
    ),
    (
        """            let currentSentAmount = topPeers.first(where: { $0.isMy }).flatMap { Int($0.count) }""",
        """            let glassgramOpenOnDevice: (() -> Void)?
            if let openOnDevice, case let .message(id) = reactSubject, id.namespace == Namespaces.Message.Cloud,
               case let .channel(channel) = peer, case .broadcast = channel.info {
                glassgramOpenOnDevice = { openOnDevice(myPeer, peer) }
            } else {
                glassgramOpenOnDevice = nil
            }
            let currentSentAmount = topPeers.first(where: { $0.isMy }).flatMap { Int($0.count) }""",
    ),
    (
        "                balance: balance\n            )\n        }\n    }\n    \n    public static func initialDataLiveStreamMessage",
        "                balance: balance, glassgramOpenOnDevice: glassgramOpenOnDevice\n            )\n        }\n    }\n    \n    public static func initialDataLiveStreamMessage",
    ),
])

patch("Components/Chat/ChatMessageBubbleItemNode/Sources/ChatMessageBubbleItemNode.swift", [
    (
        "    // The last element reports unsupported content,",
        """    if !hideAllAdditionalInfo, GlassgramPostStarsContentNode.total(accountId: item.context.account.peerId, messageId: firstMessage.id) > 0 {
        let footer: (Message, AnyClass, ChatMessageEntryAttributes, BubbleItemAttributes) = (
            firstMessage, GlassgramPostStarsContentNode.self, ChatMessageEntryAttributes(),
            BubbleItemAttributes(isAttachment: true, neighborType: .footer, neighborSpacing: .default)
        )
        let index = result.last?.1 == ChatMessageCommentFooterContentNode.self ? result.count - 1 : result.count
        result.insert(footer, at: index)
    }

    // The last element reports unsupported content,""",
    ),
    (
        "private enum ContentNodeOperation {",
        """private final class GlassgramPostStarsContentNode: ChatMessageBubbleContentNode {
    private struct WalletPostTotals: Decodable {
        let postTotals: [String: Int64]?
    }

    static func total(accountId: PeerId, messageId: MessageId) -> Int64 {
        guard messageId.peerId.namespace == Namespaces.Peer.CloudChannel, messageId.namespace == Namespaces.Message.Cloud,
              let data = UserDefaults.standard.data(forKey: "glassgram.demoStars.wallet.\\(accountId.toInt64())"),
              let wallet = try? JSONDecoder().decode(WalletPostTotals.self, from: data) else {
            return 0
        }
        return wallet.postTotals?["\\(messageId.peerId.toInt64()):\\(messageId.namespace):\\(messageId.id)"] ?? 0
    }

    private let background = ASDisplayNode()
    private let label = TextNode()

    required init() {
        super.init()
        self.addSubnode(self.background)
        self.addSubnode(self.label)
        self.background.isUserInteractionEnabled = false
        self.background.cornerRadius = 11.0
        self.background.borderWidth = 1.0
        self.label.isUserInteractionEnabled = false
        self.label.isAccessibilityElement = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func asyncLayoutContent() -> (ChatMessageBubbleContentItem, ChatMessageItemLayoutConstants, ChatMessageBubblePreparePosition, Bool?, CGSize, CGFloat) -> (ChatMessageBubbleContentProperties, CGSize?, CGFloat, (CGSize, ChatMessageBubbleContentPosition) -> (CGFloat, (CGFloat) -> (CGSize, (ListViewItemUpdateAnimation, Bool, ListViewItemApply?) -> Void))) {
        let makeLabelLayout = TextNode.asyncLayout(self.label)
        return { [weak self] item, constants, _, _, _, _ in
            let count = Self.total(accountId: item.context.account.peerId, messageId: item.message.id)
            let formatted = NumberFormatter.localizedString(from: NSNumber(value: count), number: .decimal)
            let isDark = item.presentationData.theme.theme.overallDarkAppearance
            let color = isDark ? UIColor(rgb: 0xFFD787) : UIColor(rgb: 0x805000)
            let caption = NSAttributedString(string: "★ \\(formatted) · На устройстве", attributes: [
                .font: Font.semibold(13.0),
                .foregroundColor: color
            ])
            let properties = ChatMessageBubbleContentProperties(hidesSimpleAuthorHeader: false, headerSpacing: 0.0, hidesBackground: .never, forceFullCorners: false, forceAlignment: .none)
            let insets = constants.text.bubbleInsets
            let padding: CGFloat = 7.0
            let horizontal = insets.left + insets.right + padding * 2.0
            return (properties, nil, CGFloat.greatestFiniteMagnitude, { available, _ in
                let (layout, _) = makeLabelLayout(TextNodeLayoutArguments(attributedString: caption, maximumNumberOfLines: 1, truncationType: .end, constrainedSize: CGSize(width: max(1.0, available.width - horizontal), height: 24.0), alignment: .natural, cutout: nil, insets: .zero))
                return (layout.size.width + horizontal, { width in
                    let (layout, apply) = makeLabelLayout(TextNodeLayoutArguments(attributedString: caption, maximumNumberOfLines: 1, truncationType: .end, constrainedSize: CGSize(width: max(1.0, width - horizontal), height: 24.0), alignment: .natural, cutout: nil, insets: .zero))
                    return (CGSize(width: width, height: 28.0), { _, _, _ in
                        guard let self else { return }
                        self.item = item
                        self.background.frame = CGRect(x: insets.left, y: 3.0, width: layout.size.width + padding * 2.0, height: 22.0)
                        self.background.borderColor = color.withAlphaComponent(0.35).cgColor
                        self.background.backgroundColor = color.withAlphaComponent(0.10)
                        let label = apply()
                        label.frame = CGRect(origin: CGPoint(x: insets.left + padding, y: floor((28.0 - layout.size.height) * 0.5)), size: layout.size)
                        label.accessibilityLabel = caption.string
                    })
                })
            })
        }
    }
}

private enum ContentNodeOperation {""",
    ),
])
