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
    "                var animationFile: TelegramMediaFile?\n                var glassgramHolidayModel: String? = nil\n"
)
replace(
    """                                let isChannelGift = item.message.id.peerId.namespace == Namespaces.Peer.CloudChannel || channelPeerId != nil
                                if isSelfGift {
""",
    """                                let isChannelGift = item.message.id.peerId.namespace == Namespaces.Peer.CloudChannel || channelPeerId != nil
                                let accountId = item.context.account.peerId
                                let isReceivedFromAnotherUser = !isSelfGift || (toPeerId == accountId && senderPeerId != nil && senderPeerId != accountId)
                                if incoming && !isChannelGift && !item.presentationData.isPreview && !isRefunded && isReceivedFromAnotherUser {
                                    glassgramHolidayModel = ChatMessageGiftBubbleContentNode.glassgramHolidayModels[gift.id]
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
source.write_text(text, encoding="utf-8", newline="\n")
resources = checkout / "Telegram/Telegram-iOS/Resources"
resources.mkdir(parents=True, exist_ok=True)
for index in range(1, 12):
    name = f"GlassgramHoliday{index}.tgs"
    shutil.copyfile(assets / name, resources / name)
