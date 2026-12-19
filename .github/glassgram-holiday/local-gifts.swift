    private func glassgramShowLocalGiftHelp(_ text: String) {
        guard let controller = self.controller else {
            return
        }
        let strings = self.chatPresentationInterfaceState.strings
        controller.present(textAlertController(
            context: self.context,
            title: "Подарки",
            text: text,
            actions: [TextAlertAction(type: .defaultAction, title: strings.Common_OK, action: {})]
        ), in: .window(.root))
    }

    private func glassgramPreviewPremiumGift(arguments: [Substring], fromMe: Bool = true) {
        let prices: [Int32: Int64] = [3: 1_000, 6: 1_500, 12: 2_500]
        guard let term = arguments.first, let months = Int32(term), let price = prices[months] else {
            self.glassgramShowLocalGiftHelp("Выбери срок: /premium 3, /premium 6 или /premium 12.")
            return
        }
        let accountId = self.context.account.peerId
        guard let peerId = self.chatLocation.peerId, peerId.namespace == Namespaces.Peer.CloudUser, peerId != accountId else {
            self.glassgramShowLocalGiftHelp("Открой личный чат с получателем подарка.")
            return
        }

        let comment = arguments.dropFirst().first.map { String($0) } ?? ""
        let formattedPrice = NumberFormatter.localizedString(from: NSNumber(value: price), number: .decimal)
        let previewLabel = "Предпросмотр подарка Premium · \(formattedPrice) ⭐"
        let caption = self.glassgramScenarioEmojiText(comment.isEmpty ? previewLabel : previewLabel + "\n" + comment)
        let action = TelegramMediaAction(action: .giftPremium(
            currency: "XTR", amount: price, days: months * 30, cryptoCurrency: nil, cryptoAmount: nil,
            text: caption.text, entities: caption.entities
        ))
        let message = StoreMessage(
            peerId: peerId, namespace: Namespaces.Message.Local, customStableId: nil, globallyUniqueId: nil,
            groupingKey: nil, threadId: self.chatLocation.threadId, timestamp: Int32(Date().timeIntervalSince1970),
            flags: fromMe ? [] : [.Incoming], tags: [], globalTags: [], localTags: [], forwardInfo: nil,
            authorId: fromMe ? accountId : peerId, text: "", attributes: [], media: [action]
        )
        let _ = self.context.account.postbox.transaction { transaction -> Void in
            let _ = transaction.addMessages([message], location: .Random)
        }.startStandalone()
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
        let entry = gifts[number - 1]
        let comment = arguments.dropFirst().first.map { String($0) }?.trimmingCharacters(in: .whitespacesAndNewlines)
        let _ = (self.context.engine.payments.cachedStarGifts()
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] catalogue in
            guard let self else { return }
            if let catalogue {
                for item in catalogue {
                    if case let .generic(gift) = item, gift.id == entry.id {
                        self.glassgramInsertStarGift(gift, peerId: peerId, comment: comment)
                        return
                    }
                }
            }
            let winterModelsEnabled = UserDefaults.standard.object(forKey: "glassgram.gift.winterModels") as? Bool ?? true
            guard winterModelsEnabled else {
                if showHelp { self.glassgramShowLocalGiftHelp("Открой каталог подарков, чтобы загрузить обычную модель.") }
                return
            }
            self.glassgramInsertWinterGift(number: number, entry: entry, peerId: peerId, comment: comment, showHelp: showHelp)
        })
    }

    private func glassgramInsertWinterGift(number: Int, entry: (id: Int64, name: String, price: Int64), peerId: EnginePeer.Id, comment: String?, showHelp: Bool) {
        guard let url = Bundle.main.url(forResource: "GlassgramHoliday\(number)", withExtension: "tgs"),
              let data = try? Data(contentsOf: url) else {
            if showHelp { self.glassgramShowLocalGiftHelp("Анимация отсутствует в этой сборке.") }
            return
        }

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
        self.glassgramInsertStarGift(gift, peerId: peerId, comment: comment)
    }

    private func glassgramInsertStarGift(_ gift: StarGift.Gift, peerId: EnginePeer.Id, comment: String?) {
        let caption = comment.flatMap { $0.isEmpty ? nil : self.glassgramScenarioEmojiText($0) }
        let myId = self.context.account.peerId
        let convertStars = (gift.price * 85 + 50) / 100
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
