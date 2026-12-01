import sys
import shutil
from pathlib import Path

checkout, assets = map(Path, sys.argv[1:3])

def edit(filename, changes):
    path = checkout / "submodules/TelegramUI/Components/Gifts" / filename
    text = path.read_text(encoding="utf-8")
    for before, after in changes:
        if text.count(before) != 1:
            raise RuntimeError(f"{path}: expected exactly one occurrence of {before!r}")
        text = text.replace(before, after, 1)
    path.write_text(text, encoding="utf-8", newline="\n")

edit("GiftItemComponent/Sources/GiftItemComponent.swift", [
    ("    let subject: GiftItemComponent.Subject\n", "    let subject: GiftItemComponent.Subject\n    let localPreviewAnimation: String?\n"),
    ("        subject: GiftItemComponent.Subject,\n", "        subject: GiftItemComponent.Subject,\n        localPreviewAnimation: String? = nil,\n"),
    ("        self.subject = subject\n", "        self.subject = subject\n        self.localPreviewAnimation = localPreviewAnimation\n"),
    ("        if lhs.subject != rhs.subject {\n", "        if lhs.subject != rhs.subject || lhs.localPreviewAnimation != rhs.localPreviewAnimation {\n"),
    ("""            case let .starGift(gift, _):
                animationFile = gift.file
                emoji = ChatTextInputTextCustomEmojiAttribute(
                    interactivelySelectedFromPackId: nil,
                    fileId: gift.file.fileId.id,
                    file: gift.file
                )
                animationOffset = 16.0
""", """            case let .starGift(gift, _):
                if let name = component.localPreviewAnimation {
                    emoji = ChatTextInputTextCustomEmojiAttribute(
                        interactivelySelectedFromPackId: nil,
                        fileId: 0,
                        file: nil,
                        custom: .animation(name: name)
                    )
                } else {
                    animationFile = gift.file
                    emoji = ChatTextInputTextCustomEmojiAttribute(
                        interactivelySelectedFromPackId: nil,
                        fileId: gift.file.fileId.id,
                        file: gift.file
                    )
                }
                animationOffset = 16.0
"""),
    ("            let animationSourceUpdated = previousComponent?.context !== component.context\n",
     "            let animationSourceUpdated = previousComponent?.context !== component.context\n                || previousComponent?.localPreviewAnimation != component.localPreviewAnimation\n"),
])

edit("GiftOptionsScreen/Sources/GiftOptionsScreen.swift", [
    ("            let visibleBounds = self.scrollView.bounds.insetBy(dx: 0.0, dy: -10.0)\n            if let starGifts",
     """            // Map the regular store's unfiltered order, so tabs keep the same model for a gift.
            var holidayPreviews: [Int64: String] = [:]
            if self.starsFilter != .transfer, self.starsFilter != .resale, let catalog = self.state?.starGifts {
                for entry in catalog {
                    guard case let .generic(gift) = entry, gift.price > 0,
                          gift.availability == nil, !gift.flags.contains(.isAuction),
                          holidayPreviews[gift.id] == nil else {
                        continue
                    }
                    holidayPreviews[gift.id] = "GlassgramHoliday\\(holidayPreviews.count + 1)"
                    if holidayPreviews.count == 11 {
                        break
                    }
                }
            }
            let visibleBounds = self.scrollView.bounds.insetBy(dx: 0.0, dy: -10.0)
            if let starGifts"""),
    ("                        var lockedUntilDate: Int32?\n                        let subject: GiftItemComponent.Subject",
     """                        var lockedUntilDate: Int32?
                        var localPreviewAnimation: String? = nil
                        let subject: GiftItemComponent.Subject"""),
    ("                            lockedUntilDate = gift.lockedUntilDate\n", "                            lockedUntilDate = gift.lockedUntilDate\n                            localPreviewAnimation = holidayPreviews[gift.id]\n"),
    ("                                            subject: subject,\n                                            ribbon: ribbon,", "                                            subject: subject,\n                                            localPreviewAnimation: localPreviewAnimation,\n                                            ribbon: ribbon,"),
    ("                                        guard let self else {\n                                            return\n                                        }\n                                        self.openGift(gift: gift)\n",
     "                                        guard let self, localPreviewAnimation == nil else {\n                                            return\n                                        }\n                                        self.openGift(gift: gift)\n"),
])

resources = checkout / "Telegram/Telegram-iOS/Resources"
resources.mkdir(parents=True, exist_ok=True)
for index in range(1, 12):
    name = f"GlassgramHoliday{index}.tgs"
    shutil.copyfile(assets / name, resources / name)
