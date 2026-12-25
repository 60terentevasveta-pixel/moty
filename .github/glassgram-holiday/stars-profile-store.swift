public enum GlassgramLocalStarGiftStore {
    public static let figureId: Int64 = 6003477390536213997
    private static let sneakersId: Int64 = 6001229799790478558
    private static let longsleeveId: Int64 = 6001425315291727333
    private static let redoId: Int64 = 5832279504491381684

    private static let plushPepeId: Int64 = 5936013938331222567
    public static let figureSwordSlug = "lightsword-79292"

    public static let eternalCandleId: Int64 = 5821205665758053411

    public static var figureUsesCandle: Bool {
        return UserDefaults.standard.string(forKey: "glassgram.craft.figureResult") == "candle"
    }

    public static var figureIngredientCount: Int {
        return self.figureUsesCandle ? 2 : 3
    }

    public static var figureUsesPepe: Bool {
        return UserDefaults.standard.string(forKey: "glassgram.craft.figureResult") == "pepe"
    }

    public static var figureUsesRedo: Bool {
        return UserDefaults.standard.string(forKey: "glassgram.craft.figureResult") == "redo"
    }

    public static var figureIngredients: Set<Int64> {
        if self.figureUsesCandle { return [self.figureId, self.eternalCandleId] }
        if self.figureUsesPepe { return [self.figureId, self.plushPepeId] }
        return [self.figureId, self.sneakersId, self.figureUsesRedo ? self.redoId : self.longsleeveId]
    }

    public static func figurePart(_ gift: StarGift.Gift) -> StarGift.UniqueGift? {
        let figure = gift.id == self.figureId
        guard self.figureIngredients.contains(gift.id) else { return nil }
        let title: String
        switch gift.id {
        case self.figureId: title = "Durov Figure"
        case self.sneakersId: title = "Sneakers"
        case self.redoId: title = "Redo"
        case self.plushPepeId: title = "Plush Pepe"
        case self.eternalCandleId: title = "Eternal Candle"
        default: title = "Longsleeve"
        }
        return StarGift.UniqueGift(
            id: -gift.id, giftId: gift.id, title: title, number: figure ? 2481 : 1,
            slug: "glassgram-outfit-\(gift.id)", owner: nil,
            attributes: [.model(name: title, file: gift.file, rarity: .rare, crafted: false)],
            availability: .init(issued: gift.availability?.total ?? 4100, total: gift.availability?.total ?? 4100),
            giftAddress: nil, resellAmounts: nil, resellForTonOnly: false, releasedBy: gift.releasedBy,
            valueAmount: nil, valueCurrency: nil, valueUsdAmount: nil, flags: [],
            themePeerId: nil, peerColor: nil, hostPeerId: nil, minOfferStars: nil, craftChancePermille: 90
        )
    }

    public static func saveFigure(_ result: StarGift.UniqueGift, peerId: EnginePeer.Id, accountId: EnginePeer.Id) -> Bool {
        let inputIds = self.figureIngredients
        let regular = self.gifts(peerId: peerId, accountId: accountId)
        guard inputIds.isSubset(of: Set(regular.map { $0.id })) else { return false }
        let defaults = UserDefaults.standard
        let key = self.collectionKey(peerId: peerId, accountId: accountId)
        var previous: [StarGift.UniqueGift] = []
        if let data = defaults.data(forKey: key) {
            guard let decoded = try? JSONDecoder().decode([StarGift.UniqueGift].self, from: data) else { return false }
            previous = decoded
        }
        if self.figureUsesPepe {
            guard previous.contains(where: { $0.slug.lowercased() == self.figureSwordSlug }) else { return false }
            previous.removeAll { $0.slug.lowercased() == self.figureSwordSlug }
        }
        guard let output = try? JSONEncoder().encode([result] + previous),
              let remaining = try? JSONEncoder().encode(regular.filter { !inputIds.contains($0.id) }) else { return false }
        defaults.set(output, forKey: key)
        defaults.set(remaining, forKey: self.key(peerId, accountId: accountId))
        NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
        return true
    }

    private static func scope(peerId: EnginePeer.Id, accountId: EnginePeer.Id?) -> String {
        if let accountId, accountId != peerId {
            return "\(accountId.toInt64()).profile.\(peerId.toInt64())"
        }
        return "\(peerId.toInt64())"
    }

    private static func key(_ peerId: EnginePeer.Id, accountId: EnginePeer.Id?) -> String {
        return "glassgram.localStarGifts." + self.scope(peerId: peerId, accountId: accountId)
    }

    public static func collectionKey(peerId: EnginePeer.Id, accountId: EnginePeer.Id) -> String {
        return "glassgram.localGiftCollection." + self.scope(peerId: peerId, accountId: accountId)
    }

    public static func gifts(peerId: EnginePeer.Id, accountId: EnginePeer.Id? = nil) -> [StarGift.Gift] {
        guard let data = UserDefaults.standard.data(forKey: self.key(peerId, accountId: accountId)) else { return [] }
        return (try? JSONDecoder().decode([StarGift.Gift].self, from: data)) ?? []
    }

    @discardableResult
    public static func add(_ gift: StarGift.Gift, peerId: EnginePeer.Id, accountId: EnginePeer.Id? = nil) -> Bool {
        let previous = self.gifts(peerId: peerId, accountId: accountId)
        if previous.contains(where: { $0.id == gift.id }) { return true }
        guard let data = try? JSONEncoder().encode([gift] + previous) else { return false }
        UserDefaults.standard.set(data, forKey: self.key(peerId, accountId: accountId))
        NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
        return true
    }
}

extension GlassgramLocalStarGiftStore {
    public static func remove(_ gift: StarGift.Gift, peerId: EnginePeer.Id, accountId: EnginePeer.Id? = nil) -> Bool {
        let remaining = self.gifts(peerId: peerId, accountId: accountId).filter { $0.id != gift.id }
        guard let data = try? JSONEncoder().encode(remaining) else { return false }
        UserDefaults.standard.set(data, forKey: self.key(peerId, accountId: accountId))
        NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
        return true
    }

    public static func displayGift(_ gift: StarGift.UniqueGift, ownerId: EnginePeer.Id) -> StarGift.UniqueGift {
        return StarGift.UniqueGift(
            id: gift.id, giftId: gift.giftId, title: gift.title, number: gift.number, slug: gift.slug,
            owner: .peerId(ownerId), attributes: gift.attributes, availability: gift.availability,
            giftAddress: nil, resellAmounts: nil, resellForTonOnly: false, releasedBy: gift.releasedBy,
            valueAmount: nil, valueCurrency: nil, valueUsdAmount: nil, flags: [],
            themePeerId: nil, peerColor: nil, hostPeerId: nil, minOfferStars: nil,
            craftChancePermille: gift.craftChancePermille
        )
    }

    public static func heartAnimationData(account: Account, file: TelegramMediaFile) -> Signal<Data?, NoError> {
        return account.postbox.mediaBox.resourceData(file.resource)
        |> filter { $0.complete }
        |> take(1)
        |> map { try? Data(contentsOf: URL(fileURLWithPath: $0.path)) }
    }

    public static func heartMedia(account: Account, data: Data, name: String, ext: String, id: Int64) -> TelegramMediaFile {
        let resource = LocalFileMediaResource(fileId: id)
        account.postbox.mediaBox.storeResourceData(resource.id, data: data, synchronous: true)
        return TelegramMediaFile(
            fileId: MediaId(namespace: Namespaces.Media.LocalFile, id: id),
            partialReference: nil, resource: resource, previewRepresentations: [],
            videoThumbnails: [], immediateThumbnailData: nil,
            mimeType: ext == "webm" ? "video/webm" : "application/x-tgsticker",
            size: Int64(data.count),
            attributes: [.FileName(fileName: name), .Sticker(displayText: "❤️", packReference: nil, maskData: nil)],
            alternativeRepresentations: []
        )
    }

    public static func luckyHeartMedia(account: Account) -> TelegramMediaFile? {
        guard let url = Bundle.main.url(forResource: "GlassgramHeartModel", withExtension: "tgs"),
              let data = try? Data(contentsOf: url) else { return nil }
        return self.heartMedia(account: account, data: data, name: url.lastPathComponent, ext: "tgs", id: -915005)
    }

    public static func updatedHeart(_ gift: StarGift.UniqueGift, account: Account) -> StarGift.UniqueGift {
        guard gift.slug.hasPrefix("glassgram-upgrade-heart-"), gift.title != "Heart" || gift.attributes.contains(where: {
            if case let .model(name, _, _, _) = $0 { return name != "Lucky heart" }
            return false
        }), let model = self.luckyHeartMedia(account: account) else { return gift }
        let attributes: [StarGift.UniqueGift.Attribute] = gift.attributes.map { attribute in
            switch attribute {
            case .model:
                return .model(name: "Lucky heart", file: model, rarity: .permille(2), crafted: false)
            case let .backdrop(name, id, inner, outer, pattern, text, _):
                return .backdrop(name: name, id: id, innerColor: inner, outerColor: outer, patternColor: pattern, textColor: text, rarity: .permille(10))
            case let .pattern(name, file, _):
                return .pattern(name: name, file: file, rarity: .permille(5))
            default:
                return attribute
            }
        }
        return StarGift.UniqueGift(
            id: gift.id, giftId: gift.giftId, title: "Heart", number: gift.number, slug: gift.slug,
            owner: gift.owner, attributes: attributes, availability: gift.availability,
            giftAddress: nil, resellAmounts: nil, resellForTonOnly: false, releasedBy: gift.releasedBy,
            valueAmount: nil, valueCurrency: nil, valueUsdAmount: nil, flags: [],
            themePeerId: nil, peerColor: nil, hostPeerId: nil, minOfferStars: nil, craftChancePermille: nil
        )
    }

    public static func isChristmasBox(_ gift: StarGift.Gift) -> Bool {
        return gift.id == 5170250947678437525 && gift.price == 25
    }

    public static func isChampagne(_ gift: StarGift.Gift) -> Bool {
        return gift.id == 6028601630662853006 && gift.price == 50
    }

    public static let winterBearIngredientPrefix = "glassgram-seasonal-regular-bear-"
    public static let sundaeIngredientPrefix = "glassgram-seasonal-sundae-"
    public static let sundaeCraftPrefix = "glassgram-craft-sundae-"

    public static func fourGiftCraftIngredientPrefix(_ slug: String) -> String? {
        return [self.winterBearIngredientPrefix, self.sundaeIngredientPrefix].first { slug.hasPrefix($0) }
    }

    public static func isRegularBear(_ gift: StarGift.Gift) -> Bool {
        return gift.id == 5170233102089322756 && gift.price == 15
    }

    public static func isTelegramPin(_ gift: StarGift.Gift) -> Bool {
        return [gift.auctionSlug, gift.title].compactMap { $0 }.contains {
            $0.lowercased().filter { $0.isLetter } == "telegrampin"
        }
    }

    public static func hasCustomUpgrade(_ gift: StarGift.Gift, accountId: EnginePeer.Id? = nil) -> Bool {
        if let accountId, GlassgramGiftRecipe.recipe(.upgrade, giftId: gift.id, accountId: accountId) != nil { return true }
        return self.isCustomHeart(gift) || self.isChristmasBox(gift) || self.isChampagne(gift) || self.isTelegramPin(gift) || self.isIceCreamSundae(gift)
    }

    public static func archivedIceCreamSundae(account: Account) -> StarGift.Gift? {
        guard let url = Bundle.main.url(forResource: "GlassgramIceCreamSundae", withExtension: "tgs"),
              let data = try? Data(contentsOf: url) else { return nil }
        let file = GlassgramLocalStarGiftStore.heartMedia(account: account, data: data, name: url.lastPathComponent, ext: "tgs", id: -915376)
        return StarGift.Gift(
            id: GlassgramLocalStarGiftStore.iceCreamSundaeId, title: "Ice Cream Sundae", file: file, price: 150, convertStars: 128,
            availability: .init(remains: 0, total: 250_000, resale: 0, minResaleStars: nil), soldOut: nil, flags: [],
            upgradeStars: nil, releasedBy: nil, perUserLimit: nil, lockedUntilDate: nil, auctionSlug: nil,
            auctionGiftsPerRound: nil, auctionStartDate: nil, upgradeVariantsCount: nil, background: nil
        )
    }

    public static let angelBearId: Int64 = -915390
    public static let telegramAngelBearId: Int64 = 5868290979907241513

    public static func displayName(_ gift: StarGift.Gift) -> String? {
        if gift.id == self.angelBearId || gift.id == self.telegramAngelBearId { return "Мишка-ангел" }
        return [gift.title, GlassgramGiftAppearance.catalogue.first(where: { $0.id == gift.id })?.name, gift.auctionSlug]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    public static func collectibleName(_ gift: StarGift.Gift, account: Account) -> Signal<String?, NoError> {
        if let name = self.displayName(gift) { return .single(name) }
        guard gift.upgradeStars != nil else { return .single(nil) }
        return Signal { subscriber in
            let market = ResaleGiftsContext(account: account, giftId: gift.id, forCrafting: false)
            return (market.state
            |> filter { state in if case .ready = state.dataState { return true }; return false }
            |> take(1)).start(next: { state in
                withExtendedLifetime(market) {
                    let name = state.gifts.compactMap { item -> String? in
                        if case let .unique(gift) = item { return gift.title }
                        return nil
                    }.first
                    subscriber.putNext(name)
                    subscriber.putCompletion()
                }
            })
        }
    }

    private static func visualDateKey(_ accountId: EnginePeer.Id) -> String {
        return "glassgram.visualGiftDate." + String(accountId.toInt64())
    }

    public static func visualGiftDate(accountId: EnginePeer.Id) -> Date? {
        UserDefaults.standard.object(forKey: self.visualDateKey(accountId)) as? Date
    }

    public static func setVisualGiftDate(_ date: Date?, accountId: EnginePeer.Id) {
        UserDefaults.standard.set(date, forKey: self.visualDateKey(accountId))
    }

    public static func archivedAngelBear(account: Account) -> StarGift.Gift? {
        guard let url = Bundle.main.url(forResource: "GlassgramAngelBear", withExtension: "tgs"),
              let data = try? Data(contentsOf: url) else { return nil }
        let file = self.heartMedia(account: account, data: data, name: url.lastPathComponent, ext: "tgs", id: self.angelBearId)
        return StarGift.Gift(
            id: self.angelBearId, title: "Мишка-ангел", file: file, price: 50, convertStars: 43,
            availability: nil, soldOut: nil, flags: [], upgradeStars: nil, releasedBy: nil,
            perUserLimit: nil, lockedUntilDate: nil, auctionSlug: nil, auctionGiftsPerRound: nil,
            auctionStartDate: nil, upgradeVariantsCount: nil, background: nil
        )
    }

    public static let iceCreamSundaeId: Int64 = 5897607679345427347

    public static func isIceCreamSundae(_ gift: StarGift.Gift) -> Bool {
        return gift.id == self.iceCreamSundaeId
    }

    public static func isCustomHeart(_ gift: StarGift.Gift) -> Bool {
        return gift.id == 5170145012310081615 && gift.price == 15
    }

    public static func upgrade(
        _ gift: StarGift.Gift,
        peerId: EnginePeer.Id,
        accountId: EnginePeer.Id,
        attributes: [StarGift.UniqueGift.Attribute]
    ) -> ProfileGiftsContext.State.StarGift? {
        let regular = self.gifts(peerId: peerId, accountId: accountId)
        guard regular.contains(where: { $0.id == gift.id }), (gift.upgradeStars != nil || self.hasCustomUpgrade(gift, accountId: accountId)) else { return nil }

        let models = attributes.filter {
            if case let .model(_, _, _, crafted) = $0 { return !crafted }
            return false
        }
        let patterns = attributes.filter { if case .pattern = $0 { return true }; return false }
        let backgrounds = attributes.filter { if case .backdrop = $0 { return true }; return false }
        guard let model = models.randomElement(), let pattern = patterns.randomElement(),
              let background = backgrounds.randomElement() else { return nil }

        let defaults = UserDefaults.standard
        let collectibleKey = self.collectionKey(peerId: peerId, accountId: accountId)
        let oldData = defaults.data(forKey: collectibleKey)
        let previous = oldData.flatMap { try? JSONDecoder().decode([StarGift.UniqueGift].self, from: $0) } ?? []
        let id = Int64.random(in: Int64.min ... -1)
        let previousEdition = previous.filter { $0.giftId == gift.id }
        let usedNumbers = Set(previousEdition.map { $0.number })
        let isHeart = self.isCustomHeart(gift)
        let isPin = self.isTelegramPin(gift)
        let isSundae = self.isIceCreamSundae(gift)
        let recipe = GlassgramGiftRecipe.recipe(.upgrade, giftId: gift.id, accountId: accountId)
        let usesRecipe = recipe != nil
        let fixedNumber: Int32? = usesRecipe ? nil : (isSundae ? 1000 : (isHeart ? 1 : (self.isChampagne(gift) ? 2927 : nil)))
        let upperBound = isSundae ? 250_000 : (fixedNumber != nil ? 500_000 : max(1, gift.availability?.total ?? 10_000))
        if fixedNumber == nil, usedNumbers.filter({ (1...upperBound).contains($0) }).count >= Int(upperBound) {
            return nil
        }
        var number = fixedNumber ?? Int32.random(in: 1...upperBound)
        while fixedNumber == nil && usedNumbers.contains(number) {
            number = number == upperBound ? 1 : number + 1
        }
        let title: String
        if let recipe {
            title = recipe.displayGiftTitle
        } else if isHeart {
            title = "Heart"
        } else if isPin {
            title = "Telegram Pin"
        } else if isSundae {
            title = "Ice Cream Sundae"
        } else if let giftTitle = gift.title {
            title = giftTitle
        } else {
            title = self.isChristmasBox(gift) ? "Gift Box" : (self.isChampagne(gift) ? "Champagne" : "Подарок за звёзды")
        }
        var issued: Int32 = isHeart ? 1 : 0
        let slugPrefix: String
        if usesRecipe {
            issued = max(number, previousEdition.filter { $0.slug.hasPrefix("glassgram-upgrade-recipe-") }.map { $0.availability.issued }.max() ?? 0)
            slugPrefix = "glassgram-upgrade-recipe-"
        } else if isSundae {
            issued = number
            slugPrefix = "glassgram-upgrade-sundae-"
        } else if isPin {
            let previousIssued = previousEdition.map { $0.availability.issued }.max() ?? 0
            issued = min(upperBound, max(number, previousIssued))
            slugPrefix = "glassgram-upgrade-pin-"
        } else {
            slugPrefix = isHeart ? "glassgram-upgrade-heart-" : "glassgram-upgrade-"
        }
        let unique = StarGift.UniqueGift(
            id: id, giftId: gift.id, title: title, number: number,
            slug: slugPrefix + UUID().uuidString, owner: .peerId(peerId),
            attributes: [model, pattern, background],
            availability: .init(issued: issued, total: upperBound),
            giftAddress: nil, resellAmounts: nil, resellForTonOnly: false, releasedBy: gift.releasedBy,
            valueAmount: nil, valueCurrency: nil, valueUsdAmount: nil, flags: [],
            themePeerId: nil, peerColor: nil, hostPeerId: nil, minOfferStars: nil, craftChancePermille: nil
        )
        guard let remainingData = try? JSONEncoder().encode(regular.filter { $0.id != gift.id }),
              let collectibleData = try? JSONEncoder().encode([unique] + previous) else { return nil }
        defaults.set(collectibleData, forKey: collectibleKey)
        defaults.set(remainingData, forKey: self.key(peerId, accountId: accountId))
        NotificationCenter.default.post(name: Notification.Name("GlassgramLocalGiftCollectionChanged"), object: nil)
        return ProfileGiftsContext.State.StarGift(
            gift: .unique(unique), reference: nil, fromPeer: nil, date: 0,
            text: nil, entities: nil, nameHidden: false, savedToProfile: true,
            pinnedToTop: false, convertStars: nil, canUpgrade: false, canExportDate: nil,
            upgradeStars: nil, transferStars: nil, canTransferDate: nil, canResaleDate: nil,
            collectionIds: nil, prepaidUpgradeHash: nil, upgradeSeparate: false,
            dropOriginalDetailsStars: nil, number: number, isRefunded: false, canCraftAt: nil
        )
    }
}
