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
replace("import TelegramPresentationData\n", "import TelegramPresentationData\nimport PresentationDataUtils\n")
build = source.parent.parent / "BUILD"
build_text = build.read_text(encoding="utf-8")
dependency = '        "//submodules/TelegramPresentationData",\n'
assert build_text.count(dependency) == 1
build.write_text(
    build_text.replace(dependency, dependency + '        "//submodules/PresentationDataUtils",\n', 1),
    encoding="utf-8", newline="\n"
)
gift_ids = re.findall(r'(\d+): "GlassgramHoliday(\d+)"', text)
assert len(gift_ids) == 11 and [int(index) for _, index in gift_ids] == list(range(1, 12))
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
