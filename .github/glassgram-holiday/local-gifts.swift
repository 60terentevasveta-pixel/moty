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

    private func glassgramSendLocalGift(arguments: [Substring], showHelp: Bool = true) {
        let gifts: [(id: Int64, name: String, price: Int64)] = [
__GIFT_LIST__
        ]
        guard let first = arguments.first, let number = Int(first), number > 0, number <= gifts.count else {
            guard showHelp else { return }
            let list = gifts.enumerated().map { index, gift in
                "\(index + 1). \(gift.name) · \(gift.price) ⭐"
            }.joined(separator: "\n")
            self.glassgramShowLocalGiftHelp("Напиши /gifts и номер. Подпись можно добавить после номера, например /gifts 1 С Новым годом!\n\n" + list)
            return
        }
        guard let peerId = self.chatLocation.peerId, peerId.namespace == Namespaces.Peer.CloudUser, peerId != self.context.account.peerId else {
            if showHelp { self.glassgramShowLocalGiftHelp("Открой личный чат с собеседником.") }
            return
        }
        guard let url = Bundle.main.url(forResource: "GlassgramHoliday\(number)", withExtension: "tgs"),
              let data = try? Data(contentsOf: url) else {
            if showHelp { self.glassgramShowLocalGiftHelp("Анимация отсутствует в этой сборке.") }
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
        let comment = arguments.dropFirst().first.map { String($0) }?.trimmingCharacters(in: .whitespacesAndNewlines)
        let caption = comment.flatMap { $0.isEmpty ? nil : self.glassgramScenarioEmojiText($0) }
        let myId = self.context.account.peerId
        let convertStars = (entry.price * 85 + 50) / 100
        let action = TelegramMediaAction(action: .starGift(
            gift: .generic(gift), convertStars: convertStars, text: caption?.text, entities: caption?.entities, nameHidden: false,
            savedToProfile: false, converted: false, upgraded: false, canUpgrade: false, upgradeStars: nil,
            isRefunded: false, isPrepaidUpgrade: false, upgradeMessageId: nil, peerId: nil,
            senderId: peerId, savedId: nil, prepaidUpgradeHash: nil, giftMessageId: nil,
            upgradeSeparate: false, isAuctionAcquired: false, toPeerId: myId, number: nil
        ))
        let message = StoreMessage(
            peerId: peerId, namespace: Namespaces.Message.Local, customStableId: nil, globallyUniqueId: nil,
            groupingKey: nil, threadId: self.chatLocation.threadId, timestamp: Int32(Date().timeIntervalSince1970),
            flags: [.Incoming], tags: [], globalTags: [], localTags: [], forwardInfo: nil,
            authorId: peerId, text: "", attributes: [], media: [action]
        )
        let _ = self.context.account.postbox.transaction { transaction -> Void in
            let _ = transaction.addMessages([message], location: .Random)
        }.startStandalone()
    }
