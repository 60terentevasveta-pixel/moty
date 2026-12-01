    private func glassgramShowLocalGiftHelp(_ text: String) {
        guard let controller = self.controller else {
            return
        }
        let strings = self.chatPresentationInterfaceState.strings
        controller.present(textAlertController(
            context: self.context,
            title: "Локальные подарки",
            text: text,
            actions: [TextAlertAction(type: .defaultAction, title: strings.Common_OK, action: {})]
        ), in: .window(.root))
    }

    private func glassgramSendLocalGift(arguments: [Substring]) {
        let gifts: [(id: Int64, name: String, price: Int64)] = [
__GIFT_LIST__
        ]
        guard arguments.count == 1, let number = Int(arguments[0]), number > 0, number <= gifts.count else {
            let list = gifts.enumerated().map { index, gift in
                "\(index + 1). \(gift.name) · \(gift.price) ⭐"
            }.joined(separator: "\n")
            self.glassgramShowLocalGiftHelp("Напиши /gifts и номер, например /gifts 1.\n\n" + list)
            return
        }
        guard let peerId = self.chatLocation.peerId else {
            self.glassgramShowLocalGiftHelp("Открой чат, чтобы добавить подарок.")
            return
        }
        guard let url = Bundle.main.url(forResource: "GlassgramHoliday\(number)", withExtension: "tgs"),
              let data = try? Data(contentsOf: url) else {
            self.glassgramShowLocalGiftHelp("Анимация отсутствует в этой сборке.")
            return
        }

        let entry = gifts[number - 1]
        let resource = LocalFileMediaResource(fileId: -entry.id)
        self.context.account.postbox.mediaBox.storeResourceData(resource.id, data: data)
        let file = TelegramMediaFile(
            fileId: MediaId(namespace: Namespaces.Media.LocalFile, id: -entry.id),
            partialReference: nil,
            resource: resource,
            previewRepresentations: [],
            videoThumbnails: [],
            immediateThumbnailData: nil,
            mimeType: "application/x-tgsticker",
            size: Int64(data.count),
            attributes: [.FileName(fileName: url.lastPathComponent), .Sticker(displayText: "🎁", packReference: nil, maskData: nil)],
            alternativeRepresentations: []
        )
        let gift = StarGift.Gift(
            id: entry.id, title: nil, file: file, price: entry.price, convertStars: 0,
            availability: nil, soldOut: nil, flags: [], upgradeStars: nil, releasedBy: nil,
            perUserLimit: nil, lockedUntilDate: nil, auctionSlug: nil, auctionGiftsPerRound: nil,
            auctionStartDate: nil, upgradeVariantsCount: nil, background: nil
        )
        let myId = self.context.account.peerId
        let action = TelegramMediaAction(action: .starGift(
            gift: .generic(gift), convertStars: nil, text: nil, entities: nil, nameHidden: false,
            savedToProfile: false, converted: false, upgraded: false, canUpgrade: false, upgradeStars: nil,
            isRefunded: false, isPrepaidUpgrade: false, upgradeMessageId: nil, peerId: peerId,
            senderId: nil, savedId: nil, prepaidUpgradeHash: nil, giftMessageId: nil,
            upgradeSeparate: false, isAuctionAcquired: false, toPeerId: peerId, number: nil
        ))
        let message = StoreMessage(
            peerId: peerId, namespace: Namespaces.Message.Local, customStableId: nil, globallyUniqueId: nil,
            groupingKey: nil, threadId: self.chatLocation.threadId, timestamp: Int32(Date().timeIntervalSince1970),
            flags: [], tags: [], globalTags: [], localTags: [], forwardInfo: nil,
            authorId: myId, text: "", attributes: [], media: [action]
        )
        let _ = self.context.account.postbox.transaction { transaction -> Void in
            let _ = transaction.addMessages([message], location: .Random)
        }.startStandalone()
    }
