import re
import sys
from pathlib import Path
from textwrap import dedent, indent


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
            apply: { [weak self] amount, transitionOut in
                guard let self, GlassgramDemoStarsController.supportPost(accountId: accountId, postKey: postKey, destination: destination, amount: amount) else {
                    return false
                }
                self.animatePostStarsFlight(message: message, transitionOut: transitionOut, isBecomingTop: false, onDevice: true)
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

reaction_controller = root / "Sources/ChatControllerOpenMessageReactionContextMenu.swift"
reaction_source = reaction_controller.read_text(encoding="utf-8")
flight_start = "                var sourceItemNode: ChatMessageItemView?\n"
flight_end = "                let _ = self.context.engine.messages.sendStarsReaction(id: message.id, count: Int(amount), privacy: privacy)"
before_flight, flight_marker, remainder = reaction_source.partition(flight_start)
flight_body, send_marker, after_flight = remainder.partition(flight_end)
if not flight_marker or not send_marker:
    raise RuntimeError(f"{reaction_controller}: could not isolate the native real-Stars animation")

flight_body = indent(dedent(flight_marker + flight_body).rstrip(), "        ")
flight_body = flight_body.replace(
    "if itemNode.item?.message.id == message.id {",
    "if itemNode.item?.content.contains(where: { $0.0.id == message.id }) == true {",
    1,
)
flight_body = flight_body.replace(
    "let availableReactions = item.associatedData.availableReactions, let targetView = itemNode.targetReactionView(value: .stars) {",
    "let availableReactions = item.associatedData.availableReactions {",
    1,
).replace(
    "            if let reactionItem {",
    """            if let reactionItem, let window = self.view.window, transitionOut.sourceView.window != nil {
                let reactionTarget = itemNode.targetReactionView(value: .stars)
                let localAnchor: UIView?
                if onDevice {
                    let contentFrame = itemNode.contentFrame()
                    let anchorFrame = reactionTarget.map { $0.convert($0.bounds, to: itemNode.view) }
                        ?? CGRect(x: contentFrame.minX + 14.0, y: max(contentFrame.minY, contentFrame.maxY - 38.0), width: 28.0, height: 28.0)
                    let anchor = UIView(frame: anchorFrame)
                    anchor.isUserInteractionEnabled = false
                    itemNode.view.addSubview(anchor)
                    localAnchor = anchor
                } else {
                    localAnchor = nil
                }
                guard let targetView = localAnchor ?? reactionTarget else { return }""",
    1,
).replace(
    "self.view.window?.addSubview(standaloneReactionAnimation.view)",
    "window.addSubview(standaloneReactionAnimation.view)",
    1,
)
flight_body = flight_body.replace(
    "onHit: { [weak self, weak itemNode] in",
    "onHit: { [weak self, weak targetView] in",
    1,
).replace(
    "if let itemNode, let targetView = itemNode.targetReactionView(value: .stars),",
    "if let targetView,",
    1,
).replace(
    "standaloneReactionAnimation?.view.removeFromSuperview()",
    "standaloneReactionAnimation?.view.removeFromSuperview()\n                        localAnchor?.removeFromSuperview()",
    1,
)
if "let localAnchor: UIView?" not in flight_body or "localAnchor?.removeFromSuperview()" not in flight_body:
    raise RuntimeError(f"{reaction_controller}: could not adapt the native animation target")

flight_helper = (
    "    private func animatePostStarsFlight(message: EngineMessage, transitionOut: ChatSendStarsScreen.TransitionOut, isBecomingTop: Bool, onDevice: Bool = false) {\n"
    + flight_body + "\n    }\n\n"
)
reaction_source = (
    before_flight + "                self.animatePostStarsFlight(message: message, transitionOut: transitionOut, isBecomingTop: isBecomingTop)\n"
    + send_marker + after_flight
)
reaction_source = reaction_source.replace("    func openMessageSendStarsScreen(message: EngineMessage) {", flight_helper + "    func openMessageSendStarsScreen(message: EngineMessage) {", 1)
reaction_controller.write_text(reaction_source, encoding="utf-8", newline="\n")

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
                            guard let badge = self.badge.view as? BadgeComponent.View else { return }
                            let transitionOut = ChatSendStarsScreen.TransitionOut(sourceView: badge.badgeIcon)
                            if apply(Int64(self.amount.realValue), transitionOut) {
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
        fileprivate let glassgramApply: ((Int64, TransitionOut) -> Bool)?
        fileprivate let glassgramOpenOnDevice: (() -> Void)?

        fileprivate init(
            subjectInitialData: SubjectInitialData,
            balance: StarsAmount?,
            glassgramBalance: Int64? = nil,
            glassgramTotal: Int64? = nil,
            glassgramTopUp: (() -> Void)? = nil,
            glassgramApply: ((Int64, TransitionOut) -> Bool)? = nil,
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
        """    public static func glassgramPostData(id: EngineMessage.Id, sender: EnginePeer, recipient: EnginePeer, balance: Int64, total: Int64, topUp: @escaping () -> Void, apply: @escaping (Int64, TransitionOut) -> Bool) -> InitialData {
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
